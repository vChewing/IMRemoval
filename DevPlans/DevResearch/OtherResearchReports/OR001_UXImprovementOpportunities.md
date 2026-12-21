# OR001 研究報告：沙盒約束下 IMRemoval 的使用者體驗改良空間

> 研究人員：AI Agent（DeepSeek）。
> 研究性質：方案調研；不設開發階段、不編 Phase 號、不動任何生產碼。
> 研究日期：2026-12-21。
> 資料來源：本倉現行程式碼（`IMRemoval/Sources/Modules/ViewModel.swift`、`IMRemoval/Sources/Views/ContentView.swift`、`IMRemovalApp.swift`、`IMRemoval/IMRemoval.entitlements`、`Packages/DanielGalasko_FolderMonitor/`、`makefile`、三語系 `Localizable.strings`）與 README／`MAS_PRODUCT_DESCRIPTION`。
> 最後修訂：2026-12-21（初稿）。
> 快照：`8b4ba1f`（Repo // Format the codebase using the latest config.）其後之未提交知識庫變更不影響生產碼。

---

## 一、研究目的與範圍

IMRemoval 是一款 Mac App Store 上的沙盒化 SwiftUI 小工具，用來列出並移除 macOS 系統內的第三方輸入法。本次研究不討論是否要打破沙盒，而是在**維持 App Sandbox 與 Mac App Store 上架前提**下，檢討目前從「開啟 App → 找到輸入法 → 勾選 → 確認 → 真正清除 → 確認完成」整條流程中還有哪些體驗摩擦，以及哪些可以在不改動核心定位的情況下明顯改善。

研究範圍包含：

- 使用者介面與互動流程（`ContentView`、`IMRemovalApp`）。
- 狀態管理與檔案操作（`ViewModel`、`FolderMonitor`）。
- 既有行為中的穩定性與資料一致性問題（會直接影響使用者信任感者）。
- 沙盒限制下可行的替代引導或其他技術路徑（僅作可行性評估，不在本報告實作）。

---

## 二、現況流程與體驗節點

### 2.1 目前的 Happy Path

1. `IMRemovalApp` 啟動單一視窗，載入 `ContentView`。
2. `ContentView.onAppear` 呼叫 `scan()`，依序掃描全域域（`/Library/Input Methods`）與使用者域（`~/Library/Input Methods`）。
3. `ViewModel.scan(global:)` 清空對應陣列後，對目錄內每個項目建立 `Bundle(url:)` 並轉為 `BundleItem`。
4. 使用者在上下兩個 `Table` 中勾選項目，按「移除選中的輸入法」。
5. 跳出第一段 Alert（`.promptForRemoval`），說明沙盒限制與後續步驟；使用者按確定。
6. `ViewModel.trash()`：
   - 對已勾選項目呼叫 `FileManager.default.trashItem`；
   - 失敗者收集 URL，最後以 `NSWorkspace.shared.activateFileViewerSelecting` 開啟 Finder 並選取；
   - 以 `NSRunningApplication.runningApplications(withBundleIdentifier:)` 找仍在運行的程序；
   - 重新 `scan()`。
7. 若回傳的運行中程序非空，Alert 切到 `.listingRunningIMEsThatRemoved` 列出 `title -> path`；否則關閉。
8. 主視窗關閉即 `NSApplication.shared.terminate`。

### 2.2 目前體驗上的斷點

| 環節 | 使用者實際感受 |
| --- | --- |
| 兩個表格外觀一致 | 看不出哪些項目按了確定之後會直接消失、哪些只是打開 Finder，差異要到 Alert 文字才得知。 |
| Alert 內容為通用免責說明 | 使用者無法在確認前看到「這次會處理哪幾個項目、各走哪條路徑」。 |
| 按下確定後開啟 Finder | App 切到背景或被 Finder 遮住；完成拖移後沒有一個明確的「已完成」回饋。 |
| 使用者域項目偶發仍跳出 Finder | 因 `trash()` 重複附加使用者域項目，第二次刪除失敗而被當成失敗路徑送進 Finder。 |
| 清單無故重整 | `scan()` 以 `removeAll()` 重建，勾選狀態與選取列遺失；`@Published` 若從背景佇列更新，SwiftUI 也可能出現不一致或警告。 |
| 空清單或目錄讀取失敗 | 只有空白表格，無任何說明或下一步動作。 |
| 運行中狀態 | 只有在移除後才告知；移除前完全無法預期。 |
| 執行目錄監視 | `FolderMonitor` 被建立但未見 `startMonitoring()` 呼叫，即時更新實際上可能不會發生。 |

---

## 三、程式碼層面的現況發現

以下依影響程度排列。**前三項同時是體驗問題與可靠性問題**，建議列為最高優先。

### 3.1 `trash()` 重複附加使用者域項目（明確 bug）

位置：`ViewModel.swift` 的 `trash()`。

```swift
var toTrash: [BundleItem] = toTrashA + toTrashB
toTrash.append(contentsOf: userBundles.filter(\.ticked))
```

`toTrashB` 已是 `userBundles.filter(\.ticked)`，其後又附加一次。結果：

1. 每個使用者域項目會被 `trashItem` 嘗試兩次；第一次成功，第二次必然失敗。
2. 失敗的 URL 被加入 `urls`，觸發 `NSWorkspace.shared.activateFileViewerSelecting(urls)`，使用者明明勾選的是「可直接移除」的使用者域輸入法，卻仍被叫出 Finder 選取已不存在的路徑。
3. 運行中程序查詢可能對同一個 bundle 重複加入，導致提示清單重複。

**建議**：直接移除多餘的 `append(contentsOf:)`；同時可考慮對 `toTrashA + toTrashB` 去重，並讓 Finder 只在確實有「全域域待引導」或「刪除失敗」時開啟。

### 3.2 `scan()` 在背景佇列修改 `@Published`

`FolderMonitor.folderDidChange` 於內部的 concurrent `DispatchQueue(label: "FolderMonitorQueue")` 觸發。`ViewModel.init` 直接設定：

```swift
folderMonitorRoot?.folderDidChange = { [weak self] in
  guard let self = self else { return }
  self.scan(global: true)
}
```

`scan()` 會修改 `@Published var rootBundles`／`userBundles`，等同於從非主執行緒驅動 SwiftUI。除了執行緒安全風險，也會讓動畫與選取狀態不穩定。

**建議**：將 UI 狀態更新切回主執行緒（`@MainActor` 或 `DispatchQueue.main.async`），並對高頻檔案事件做必要的防抖／合併。

### 3.3 `FolderMonitor` 未啟動

`ViewModel.init` 建立 `FolderMonitor(url:)` 並設定 `folderDidChange`，但全倉未見 `startMonitoring()` 呼叫。依套件實作，必須呼叫 `startMonitoring()` 才會開啟檔案描述子與 dispatch source。若此為遺漏，則「即時監測目錄變化」目前並未生效；若補上，須同時處理 3.2 的執行緒切換，並確認取消監聽（`stopMonitoring()`）與生命週期管理。

### 3.4 `scan()` 重建清單導致勾選與選取遺失

`scan(global:)` 先 `removeAll()` 再重新 append。每次目錄事件、按下再次掃描或移除後，使用者已勾選的項目全部重置，高亮列也可能參照到不存在的 URL。對需要一次勾選多個輸入法的使用者而言，這是明顯摩擦。

**建議**：以 URL 為鍵合併新舊清單，保留仍存在項目的 `ticked` 狀態；刪除已消失項目、加入新項目。`BundleItem` 的 `id` 已是 URL，適合做合併鍵。

### 3.5 錯誤與空狀態被靜默吞掉

`scan(global:)` 使用 `(try? FileManager.default.contentsOfDirectory(atPath:)) ?? [String]()`，且空目錄直接 `return`。因此「目錄不存在」「沒有權限」「真的沒有任何輸入法」在 UI 上完全無法區分。

此外 `ViewModel.trash()` 以 `try?` 風格的 do/catch 收集失敗 URL，但未告訴使用者哪些項目失敗或為何失敗。

**建議**：建立掃描狀態（成功／空／失敗與錯誤訊息），在空清單時顯示說明與「開啟資料夾」動作；移除失敗時區分「沙盒限制需 Finder 引導」與「真正失敗」。

### 3.6 未過濾非輸入法項目

`scan` 對目錄內所有項目嘗試 `Bundle(url:)`。隱藏檔（如 `.DS_Store`）或非 bundle 目錄可能被嘗試載入，雖大多會失敗而被忽略，但沒有明確的過濾規則也不利於錯誤診斷與未來一致性。

**建議**：只接受目錄且具備輸入法 bundle 特徵（例如 `.app` 副檔名或存在 `Contents/Info.plist`）的項目；忽略隱藏檔。

### 3.7 運行中狀態僅在移除後呈現

目前只有在 `trash()` 之後才查詢 `NSRunningApplication.runningApplications(withBundleIdentifier:)`。使用者無法在勾選前知道該輸入法正在使用中，也不知道為何垃圾桶清空不了。

**建議**：掃描時一併查詢並在列上標示「執行中」；確認框可提前警告，並提供後續操作（結束程序或說明需切換輸入來源／重新登入）。

### 3.8 無障礙與可發現性

- 勾選欄的 `Toggle("　", ...)` 使用全形空白作標籤，VoiceOver 無法理解其語義。
- 雙擊在 Finder 顯示是實用功能，但沒有任何提示；可加 tooltip 或右鍵選單。
- 路徑欄固定寬度（170）在小視窗下容易截斷，且沒有完整路徑提示。
- 按鈕列與主要危險動作缺乏明確視覺層級；沒有鍵盤快捷鍵。
- `i18n:notice.nothingSelected` 等既有字串未被使用，Alert 訊息部分狀態為空。

### 3.9 檔案素材與資訊一致性

`ContentView.swift` 的 `String.i18n` 為 `fileprivate`，僅該檔可用；若未來新增其他視圖要共用 i18n 查表，需提取到共用位置。`BundleItem.bundleIcon` 直接回傳 `some View`，把 SwiftUI 視圖塞進資料模型，未來若要單元測試或重用會受限，可考慮只存 `NSImage` 或於 View 層解析圖示。此項屬技術債，非立即體驗問題。

---

## 四、改良方案提案

提案依「影響 ÷ 成本」與風險排序，所有方案皆以維持現有沙盒定位為前提。此處的 T1–T5 僅為研究報告內的建議分組，**不構成 Phase 立案**。

### T1（P0）：先修正信任感與資料一致性

1. **移除 `trash()` 的重複附加**，並確保 Finder 只在真正需要人工處理時開啟（例如全域域項目或 `trashItem` 確實失敗者）。
2. **`scan()` 切回主執行緒更新 UI**；若啟用 `FolderMonitor.startMonitoring()`，在回呼中以主執行緒排程掃描並做防抖。
3. **保留勾選狀態的增量合併**：依 URL 比對新舊清單，保留仍存在者的 `ticked` 與選取狀態。
4. **過濾非 bundle 項目**與隱藏檔。
5. **錯誤與空狀態**：掃描失敗與目錄為空給出不同文案與動作；移除失敗逐項提示原因。

**預期效果**：消除「說直接移除卻跳 Finder」「勾選被重置」「介面閃動」「目錄變化沒反應」等最傷信任感的問題。

### T2（P0–P1）：讓兩種移除路徑不再混淆

1. **表格分區語義化**：明確區分「當前使用者目錄（可直接移至垃圾桶）」與「卷宗根目錄（需在 Finder 手動移除）」，或在列上加上能力標記。
2. **確認框列出實際勾選項目與數量**，分開說明：
   - 直接移入垃圾桶的項目數／名稱；
   - 需要開啟 Finder 引導的項目數／名稱。
   取代目前通用免責文字，讓使用者按下確定前就能預期結果。
3. **Finder 引導的完成回饋**：按下確定後顯示非模態提示（例如橫幅／狀態列）「Finder 已開啟並選取 N 項，完成後清單會自動更新」；依賴目錄監視或手動重新掃描，在使用者完成拖移後自動移除該列、刷新「待處理」狀態。
4. **移除按鈕的忙碌狀態與防重入**：操作期間停用按鈕或顯示進度，避免使用者對仍在 Finder 中的項目重複觸發。

**預期效果**：使用者對「按了會發生什麼」有正確預期，且能分辨 App 已完成與自己尚未完成的部分。

### T3（P1）：狀態前置與後續引導

1. **掃描時查詢執行中狀態**並在列表顯示，確認框提前警告。
2. **運行中清單提供可操作動作**：例如「結束該程序」（`NSRunningApplication.terminate()`，需先驗證沙盒下可行性）、「開啟鍵盤設定」；文案說明可能需要重新登入才能清空垃圾桶。
3. **移除後的完成摘要**：成功項目數、需 Finder 引導項目數、失敗項目與原因，而不是只有運行中清單或直接關閉 Alert。
4. **鍵盤設定引導**：若移除後系統仍殘留已啟用的輸入來源，可提供開啟「鍵盤」設定面板的按鈕與簡短步驟說明；可評估以 TISInputSource 唯讀查詢殘留項目（需驗證沙盒可用性）。

**預期效果**：把「移除後才發現問題」轉成「事前知道、事後有下一步」。

### T4（P1–P2）：符合 macOS 習慣的操作面

1. **工具列（Toolbar）與快捷鍵**：把「再次掃描」等常用動作放進工具列並提供 `⌘R`；移除動作使用 destructive 樣式。
2. **右鍵選單**：在 Finder 中顯示、複製路徑、單項移除。
3. **批次操作**：全選／取消全選、僅選取執行中項目，並顯示「已選取 N 項」。
4. **可調整欄寬與視窗記憶**：路徑過長時可用 tooltip 顯示完整路徑，記住視窗尺寸與欄寬。
5. **搜尋／篩選**：輸入法數量多時可快速定位（優先度較低，可視需求）。

### T5（P2）：可發現性、無障礙、在地化整理

1. 勾選框補上正確的 `accessibilityLabel`（例如「選取 <輸入法名稱>」）。
2. 雙擊手勢加上 tooltip「按兩下以在 Finder 中顯示」。
3. 檢視三語系是否一致、補齊未使用或缺失的 Alert／空狀態字串；移除失效鍵前先確認無程式引用。
4. 將 i18n 查表由 `fileprivate` 提升為共用擴充（視未來視圖數量再決定）。
5. 考慮把 `BundleItem.bundleIcon` 的視圖建構移回 View 層，保持資料模型純粹。

### T6（沙盒可行性 spike，非承諾）：以 Finder Apple Events 減少手動拖移

`IMRemoval.entitlements` 目前已包含 `com.apple.security.automation.apple-events`。值得做原型驗證：透過 AppleScript／Apple Events 請 Finder 將使用者勾選的全域域項目移至垃圾桶。Finder 可觸發系統管理員授權對話框，若沙盒與 Mac App Store 審查允許，使用者體驗可由「自己去 Finder 拖曳」簡化為「輸入管理員密碼確認」。

需驗證之風險：

- 沙盒下對 Finder 發送 Apple Events 的權限提示與授權流程。
- Mac App Store 審查指南對此類自動化的接受度。
- 失敗時（使用者拒絕、Finder 未回應）的 fallback 必須仍回到現行「開啟 Finder 並選取」流程。
- 若最終不採用，應重新檢討 `automation.apple-events` entitlement 是否仍必要，以降低不必要的權限面。

### T7（可選）：其他資訊呈現

- 列上可補充版本號、開發者／bundle identifier、安裝域別等資訊（需注意資訊密度與欄寬）。
- 空狀態可顯示兩個目錄的實際路徑與「開啟資料夾」按鈕。
- 若未來有偏好設定，再考慮記住排序方向或上次視窗大小（目前無持久化機制）。

---

## 五、沙盒與平台可行性對照

| 能力 | 目前狀態 | 沙盒／MAS 可行性評估 |
| --- | --- | --- |
| 列出 `~/Library/Input Methods` | 已實作 | 可行。 |
| 列出 `/Library/Input Methods` | 已實作 | 可行（讀取／建立 Bundle 資訊已在沙盒下運作）。 |
| 直接 `trashItem` 使用者域項目 | 已實作 | 可行；需修正重複附加問題。 |
| 直接 `trashItem` 全域域項目 | 未實作 | 不應期待可行；沙盒限制下應維持 Finder 引導。 |
| 開啟 Finder 並選取 URL | 已實作 | 可行（`activateFileViewerSelecting`）。 |
| 透過 Finder Apple Events 移至垃圾桶 | 未實作 | **待原型驗證**；entitlement 已具備，但沙盒授權與 MAS 審查仍需實測。 |
| 以 `NSRunningApplication` 查詢／結束程序 | 查詢已實作，結束未實作 | 查詢可行；`terminate()` 在沙盒下對第三方 App 的可行性與使用者體驗需驗證。 |
| 目錄即時監視 | 程式已建立監視器但未啟動 | 技術可行；需修正執行緒與生命週期。 |
| 讀取目前啟用的輸入來源（TISInputSource） | 未實作 | 需以沙盒實測唯讀查詢是否可用；僅作引導用途。 |

---

## 六、建議施工順序（僅供相位規劃參考）

若日後要拆分為多個 Phase，建議依以下順序，且每個 Phase 都應獨立可驗收：

1. **T1 核心可靠性修正**：`trash()` 重複附加、`scan()` 主執行緒、增量合併保留勾選、監視器啟動與防抖、非 bundle 過濾、空／錯誤狀態。
2. **T2 雙路徑流程重構**：分區標籤／能力提示、確認框具體清單、Finder 引導的待處理與完成回饋、按鈕忙碌狀態。
3. **T3 執行中狀態與後續引導**：前置狀態標示、可操作按鈕、完成摘要、鍵盤設定引導。
4. **T4 macOS 原生操作面**：工具列與快捷鍵、右鍵選單、批次操作、欄寬與視窗記憶。
5. **T5 可發現性與無障礙／i18n 整理**。
6. **T6 沙盒自動化 spike**：確認 Finder Apple Events 路徑是否合法可用；不成立則回退現行引導並檢討 entitlement。

此順序的理由是 T1 是其他體驗改良的地基（若勾選狀態與清單更新仍不穩定，任何新 UI 都會被基礎缺陷拖累）；T2 直接回應本次研究最核心的「兩種移除路徑混淆」問題，投報率最高；T6 風險最高且需外部條件驗證，適合單獨評估。

---

## 七、驗收情境草案

供未來實作時手動驗證：

1. 使用者域勾選 1 項並移除 → 該項直接消失、不開啟 Finder、垃圾桶可見該項目。
2. 全域域勾選 1 項並移除 → Alert 明確說明將開啟 Finder 引導；Finder 開啟並選中該項；使用者拖入垃圾桶後清單自動或重掃後更新。
3. 同時勾選使用者域與全域域項目 → 使用者域項目直接移除，僅全域域項目被送往 Finder 引導；不重複觸發 Finder。
4. 勾選後觸發目錄變化 → 未消失項目的勾選狀態保留，清單不出現重複項目。
5. 兩個輸入法目錄皆空 → 顯示空狀態說明與開啟資料夾按鈕，而非純空表格。
6. 目錄無權限或路徑異常 → 顯示可理解的錯誤訊息（可重試）。
7. 被移除的輸入法仍在執行 → 移除前有執行中標記（若 T3 完成），移除後列出可操作提示且不重複列出同一程序。
8. 在 Finder 引導期間再次點擊移除 → 按鈕處於忙碌／停用狀態，不重複開啟 Finder。
9. 開啟 VoiceOver → 勾選框可讀出名稱與勾選狀態。
10. 三語系切換 → 所有新增或修改文案皆有對應翻譯。

---

## 八、風險與取捨

- **沙盒自動化路徑不確定**：不應把 T6 當作必然可交付的功能；應先做最小原型並準備 fallback。
- **過度改動 Alert 結構的風險**：SwiftUI Alert 同時用於確認與結果呈現，狀態機切換需測試不會在 Alert 顯示期間丟失更新或關閉異常；若需要更豐富互動，可考慮改以 sheet 或浮層呈現結果，但須尊重既有 SwiftUI 架構與 macOS 12 相容性。
- **清單合併的邊界情況**：同一輸入法可能以不同路徑存在於兩個域（應視為不同項目，URL 為鍵已可區分）；重新命名或搬移會被視為新項目，屬合理行為。
- **i18n 與無障礙**：新增按鈕／提示皆須同步三語系；VoiceOver 標籤需避免與可見文字重複朗讀，需實際以 VoiceOver 驗證。
- **不要為了格式規則重構既有程式碼**：本專案有 `make lintFormat` 管線，修改時仍須維持 2 空格、MARK 分區等既有風格（見 KnowledgeMemo〈8.2〉）。

---

## 九、結論

IMRemoval 目前已具備清楚且克制的核心功能，最大的體驗缺口不在功能多寡，而在於**沙盒限制造成的兩種移除路徑沒有被清楚表達、操作完成缺少回饋，以及幾個既有資料流／執行緒問題削弱了信任感**。

建議先處理 T1 與 T2：修正 `trash()` 重複附加、讓掃描回主執行緒並保留勾選狀態、啟動並正確使用 `FolderMonitor`、區分空狀態與錯誤、把兩種移除路徑在 UI 與確認框中說清楚，並在 Finder 引導後給出可追蹤的完成回饋。這些改動大多不需新增 entitlement，也不改變 App 的沙盒定位，卻能讓現有流程從「能用」提升到「讓使用者放心」。T6 的 Finder 自動化若能通過沙盒與審查驗證，會是額外的大幅加分，但應以獨立 spike 先行確認，不建議與主體重整混為一談。
