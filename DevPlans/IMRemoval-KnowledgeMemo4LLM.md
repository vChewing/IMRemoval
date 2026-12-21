# IMRemoval - 格物致知專用文件

> 本文檔供 AI Agent 在每次幹活前迅速了解專案全貌。
> 最後更新：2026-12-21（Phase 05：停用 dictation／emoji 選單項目）
> AI Agent 得特別注意本文所提到的「Response Pattern」。

---

## 一、專案概述

**IMRemoval**（v2.x）是一款 macOS 12 Monterey 以上適用的 SwiftUI 小工具，用來列出並協助卸除系統內安裝的第三方輸入法（Input Method，IME）。

- **開發者**：The vChewing Project（Shiki Suen）
- **授權**：MIT License
- **平台**：macOS 12+（Xcode 15.0+，建議 15.1+）
- **開發語言**：Swift 5（專案設定 `SWIFT_VERSION = 5.0`）
- **UI 框架**：SwiftUI（輔以 AppKit 的 `NSWorkspace`、`NSRunningApplication`、`NSImage`）
- **專案文書語種（Markdown）**：zh-Hant-TW
- **App Store 介紹語種**：English、Traditional Chinese（見 `MAS_PRODUCT_DESCRIPTION`）
- **UI 語種**：English（en）、Simplified Chinese（zh-Hans）、Traditional Chinese（zh-Hant）
- **Bundle ID**：`org.atelierInmu.IMRemoval`
- **沙盒**：啟用（`com.apple.security.app-sandbox`、`com.apple.security.automation.apple-events`）

### 核心行為

| 安裝位置 | 可執行的移除方式 |
| --- | --- |
| `~/Library/Input Methods`（使用者域） | App 直接以 `FileManager.default.trashItem` 移至垃圾桶。 |
| `/Library/Input Methods`（全域／卷宗根層級） | 受 App Sandbox 限制，無法直接移除；Phase 04 起先嘗試以 Finder Apple Events 請 Finder 移至垃圾桶（`FinderTrashHelper`），失敗時開啟 Finder 選取並引導使用者手動拖入垃圾桶。 |

移除後若被移除的輸入法仍在執行，App 會列出相關的執行中程序，提醒使用者可能需要重新登入才能清空垃圾桶，並提供結束程序或開啟鍵盤設定的動作。

> 本專案 v2.x（2023 起）與 Zonble 於 2008–2018 年間的 v1.x（PowerPC 時代）無關；本倉僅繼承舊版 README 內容與一個備份 fork。

---

## 二、專案架構

### 2.1 目錄結構

```
IMRemoval/
├── IMRemovalApp.swift             # @main App 入口
├── IMRemoval.xcodeproj/           # Xcode 專案設定
├── IMRemoval/                     # App 原始碼與資源
│   ├── IMRemoval.entitlements     # Sandbox 權限宣告
│   ├── Sources/
│   │   ├── Modules/
│   │   │   ├── ViewModel.swift    # ViewModel、BundleItem、ScanState、TrashOperationResult、擴充
│   │   │   └── FinderTrashHelper.swift # Phase 04：Finder Apple Events 移至垃圾桶與 fallback
│   │   └── Views/
│   │       └── ContentView.swift  # 主要 SwiftUI 介面
│   ├── Resources/
│   │   ├── Info.plist
│   │   ├── Assets.xcassets/       # App 圖示、AccentColor、Fallback 圖示
│   │   ├── en.lproj/
│   │   ├── zh-Hans.lproj/
│   │   └── zh-Hant.lproj/         # Localizable.strings、InfoPlist.strings
│   ├── RawIcons/                  # 原始圖示素材（heic，非執行期資源）
│   └── Preview Content/           # SwiftUI Preview 素材
├── Packages/
│   └── DanielGalasko_FolderMonitor/  # 本地 SwiftPM 套件 FolderMonitor（第三方）
├── docs/                          # GitHub Pages 與繁中版說明
├── DevPlans/                      # LLM 開發知識庫（本目錄）
│   ├── IMRemoval-KnowledgeMemo4LLM.md
│   ├── IMRemoval-DevReqsHistory.md
│   ├── DevReqs-Archives/
│   ├── DevResearch/
│   │   ├── Phase_XXXX/            # 單一 Phase 之術前調研／方案（各主題檔）
│   │   └── OtherResearchReports/  # 非 Phase 之 OR 編號研究報告（OR001_主題.md）
│   └── MemoForHumanDevs/          # 若日後有人工備忘再建立
├── Build/                         # 建置輸出（不納入版控）
├── makefile                       # lint／format 指令
├── .swiftlint.yml / .swiftformat / .swiftformat.json / .clang-format / .editorconfig
├── README.md / docs/README.md     # 英文／繁中說明
├── MAS_PRODUCT_DESCRIPTION        # Mac App Store 產品描述（英＋繁中）
├── PRIVACY_POLICY.md
└── LICENSE
```

### 2.2 技術架構

| 層級 | 組件 | 說明 |
| --- | --- | --- |
| **App 入口** | `IMRemovalApp` | `WindowGroup` 載入 `ContentView`；主視窗關閉時呼叫 `NSApplication.shared.terminate`；移除「新建視窗」命令。 |
| **UI 層** | `ContentView` | 兩個分區（卷宗根層級、當前使用者）、執行中標記、空／錯誤狀態、狀態橫幅、按鈕列、Alert 狀態機、排序比較器。 |
| **狀態／業務邏輯** | `ViewModel` | 單例 `ObservableObject`；主執行緒掃描兩個輸入法目錄、合併保留勾選狀態、監聽資料夾變化、非同步 `trash(completion:)`、運行中狀態與程序結束。 |
| **Finder 自動化** | `FinderTrashHelper` | Phase 04：以 `NSAppleScript` 請 Finder 將卷宗根層級勾選項目 `delete` 至垃圾桶；失敗時回報 `Outcome` 由 ViewModel 退回 Finder 引導。 |
| **資料模型** | `BundleItem` | 單一輸入法 bundle 的呈現資料（標題、路徑、圖示、識別碼、可執行檔名、勾選狀態、執行中狀態）。 |
| **目錄監視** | `FolderMonitor`（本地 SPM 套件） | 以 `DispatchSource.makeFileSystemObjectSource` 監聽目錄寫入事件，透過 `folderDidChange` 回呼；ViewModel 已啟動監視並以防抖回到主執行緒掃描。 |
| **國際化** | `Localizable.strings` × 3 語系 | 程式以 `"i18n:..."` 鍵查表；`String.i18n` 擴充呼叫 `NSLocalizedString`。 |
| **沙盒** | `IMRemoval.entitlements` | App Sandbox 與 Apple Events 自動化權限；`Info.plist` 含 `NSAppleEventsUsageDescription`；不要求管理員權限。 |
| **持久化** | 無 | 本 App 不儲存使用者偏好或資料；勾選狀態僅存在記憶體。 |

---

## 三、核心資料模型

### 3.1 BundleItem

位置：`IMRemoval/Sources/Modules/ViewModel.swift`

```swift
public struct BundleItem: Hashable, Identifiable {
    public init(
        ticked: Bool = false,
        title: String,
        url: URL,
        iconString: String,
        identifier: String?,
        executableName: String?,
        isRunning: Bool = false
    )

    public var ticked: Bool
    public var title: String
    public var url: URL
    public var path: String              // url.path，預先計算
    public var iconString: String        // 推導出的 .icns 路徑
    public var identifier: String?       // CFBundleIdentifier
    public var executableName: String?   // executableURL?.lastPathComponent
    public var isRunning: Bool           // Phase 03：掃描時比對執行中程序

    public var id: URL { url }           // 以 URL 作為 Identifiable 識別
    public var bundleIcon: some View     // 16×16 圖示，失敗時使用 AppIconFallback
}
```

### 3.2 ScanState

位置：`IMRemoval/Sources/Modules/ViewModel.swift`

```swift
public enum ScanState: Equatable {
    case idle
    case loaded
    case failed(String)   // 目錄讀取錯誤的 localizedDescription
}
```

`ViewModel.rootScanState` 與 `userScanState` 各自記錄對應目錄的掃描結果；`ContentView` 據此顯示載入中、空狀態或錯誤狀態。

### 3.3 StatusNotice

```swift
public enum StatusNotice: Equatable {
    case finderGuidanceCompleted
    case terminatedRunningApps(Int)
}
```

用於狀態橫幅：Finder 手動移除完成通知，以及請求結束輸入法程序後的提示。

### 3.4 TrashOperationResult

```swift
public struct TrashOperationResult {
    public let trashedItems: [BundleItem]              // 使用者域直接 trashItem 成功
    public let guidedItems: [BundleItem]               // 需 Finder 手動引導（root 自動化失敗 + 使用者域失敗）
    public let failedItems: [BundleItem]               // 使用者域 trashItem 失敗者
    public let runningItems: [BundleItem]              // 去重後的執行中輸入法
    public let finderAutomationMovedItems: [BundleItem] // Phase 04：Finder 自動化成功者
    public let finderAutomationErrorMessage: String?
    public var isEmpty: Bool
}
```

### 3.5 AlertState

位置：`IMRemoval/Sources/Views/ContentView.swift`（`ContentView` 內嵌 enum）

```swift
enum AlertState {
    case null
    case promptForRemoval   // 確認移除：列出直接移至垃圾桶與需 Finder 引導的項目
    case showingResult      // 移除結果：摘要數量、執行中程序與後續按鈕
}
```

實際 Alert message 由 `ContentView.promptMessage` 與 `resultMessage` 依 `tickedRootItems`／`tickedUserItems`／`lastResult` 動態組成，不再只是一個固定字串。

### 3.6 Bundle／NSRunningApplication 擴充

同一檔案內提供：

- `Bundle.asBundleItem`：把輸入法 bundle 轉成 `BundleItem`。
- `Bundle.bundleTitle`：優先取 `localizedInfoDictionary`／`infoDictionary` 的 `CFBundleName`，否則取 bundle 資料夾名稱。
- `Bundle.iconPath`：取 `CFBundleIconFile`（預設 `AppIcon`），不足 `.icns` 則補上，組出 `Contents/Resources/<icon>.icns`。
- `NSRunningApplication.asBundleItem`、`.bundleTitle`、`.iconPath`：從執行中程序的 bundle URL 推導；無法取得 bundle 時以 PID 作為標題、URL fallback 至 `/dev/null`；`asBundleItem` 會將 `isRunning` 設為 `true`。

---

## 四、核心組件詳解

### 4.1 ViewModel

位置：`IMRemoval/Sources/Modules/ViewModel.swift`

**Singleton**：`ViewModel.shared`

**主要屬性**：

```swift
@Published var rootBundles: [BundleItem] = []       // /Library/Input Methods
@Published var userBundles: [BundleItem] = []       // ~/Library/Input Methods
@Published public private(set) var rootScanState: ScanState = .idle
@Published public private(set) var userScanState: ScanState = .idle
@Published public private(set) var isProcessing = false
@Published public private(set) var pendingFinderURLs: [URL] = []
@Published public private(set) var statusNotice: StatusNotice?

private var folderMonitorRoot: FolderMonitor?
private var folderMonitorUser: FolderMonitor?
private var rootScanDebounce: DispatchWorkItem?
private var userScanDebounce: DispatchWorkItem?
```

**初始化流程**：

1. 取得全域與使用者輸入法目錄，分別建立 `FolderMonitor` 並設定 `folderDidChange` 回呼至 `scheduleScan(global:)`。
2. 建立後立即呼叫 `startMonitoring()`；`deinit` 呼叫 `stopMonitoring()`。
3. `FolderMonitor` 的背景佇列事件經 `scheduleScan` 轉到主執行緒並延遲 0.15 秒（`DispatchWorkItem` 可取消以達到防抖），再呼叫 `scan(global:)`。

**`scan(global:)` 與 `performScan(global:)`**：

1. `scan` 透過 `onMain` 確保在主執行緒執行 `performScan`（主執行緒直接執行；背景呼叫則 `DispatchQueue.main.async`）。
2. 以 `NSSearchPathForDirectoriesInDomains` 取得目錄後列出內容；忽略以 `.` 開頭的隱藏項目，只接受目錄且符合 `.app` 副檔名或存在 `Contents/Info.plist` 者，再以 `Bundle(url:)` 建立 `BundleItem`。
3. 目錄不存在（`NSFileReadNoSuchFileError`／`NSFileNoSuchFileError`）視為空目錄；其他錯誤記錄 `localizedDescription` 並將對應 `ScanState` 設為 `.failed`。
4. 依 URL 合併舊清單的 `ticked` 狀態，並以路徑排序（`localizedStandardCompare`）。
5. 掃描時以 `NSWorkspace.shared.runningApplications` 的 bundle identifier 集合標記每個 `BundleItem.isRunning`。
6. 更新清單後呼叫 `updatePendingFinderTracking()`：若 `pendingFinderURLs` 中的 URL 已全部不存在於清單，清空 pending 並設定 `statusNotice = .finderGuidanceCompleted`；部分消失則只保留仍存在者。

**`trash(completion:)`**：

1. 於主執行緒檢查 `isProcessing`（防重入），設為 `true`、清除 `statusNotice`。
2. 快照已勾選的 `rootTicked`、`userTicked`；在背景佇列對 `userTicked` 逐項呼叫 `FileManager.default.trashItem`，成功者列入 `trashedItems`，失敗者列入 `failedUserItems`。
3. 對 `rootTicked` 呼叫 `FinderTrashHelper.moveToTrash`（Phase 04）；成功者列入 `automationMoved`，失敗者列入 `automationFailed` 並記錄錯誤訊息。若 `FinderTrashHelper` 不可用／失敗，全部退回 Finder 引導。
4. 回到主執行緒後：`guidedItems = automationFailed + failedUserItems`；若有 guided URL 則設定 `pendingFinderURLs` 並以 `NSWorkspace.shared.activateFileViewerSelecting` 開啟 Finder 選取；否則清空 pending。
5. 重新掃描受影響的目錄；以 `runningItems(for:)` 查詢去重後的執行中輸入法（同一 bundle identifier 僅保留一筆）。
6. 建構 `TrashOperationResult` 並回呼 `completion`；`isProcessing` 設回 `false`。

**`terminateRunningItems(_:)`**：

- 取 `items` 的 bundle identifier 集合，對 `NSWorkspace.shared.runningApplications` 中符合者呼叫 `terminate()`（best-effort，回傳成功次數）。
- 成功時設定 `statusNotice = .terminatedRunningApps(count)`，並於 0.6 秒後重新掃描兩域更新執行中標記。

**其他公開方法**：`dismissPendingFinderGuidance()`、`dismissStatusNotice()`。

### 4.2 FolderMonitor（本地 SwiftPM 套件）

位置：`Packages/DanielGalasko_FolderMonitor/`

- 套件名：`FolderMonitor`，最低平台 macOS 11，Swift tools 5.3。
- 來源：Daniel Galasko（2018），參考 Medium 文章。
- 公開 API：
  - `init(url: URL)`
  - `let url: URL`
  - `var folderDidChange: (() -> ())?`
  - `startMonitoring()`：以 `open(url.path, O_EVTONLY)` 取得檔案描述子，建立 `DispatchSource.makeFileSystemObjectSource(..., eventMask: .write, queue: folderMonitorQueue)` 並設定事件／取消處理器。
  - `stopMonitoring()`：取消 dispatch source。
- 內部佇列為 concurrent queue（label `"FolderMonitorQueue"`）。
- Phase 01 起，`ViewModel` 建立監視器後會呼叫 `startMonitoring()`；回呼不直接改動 UI 狀態，而是透過 `scheduleScan` 切回主執行緒防抖後掃描。

### 4.3 ContentView

位置：`IMRemoval/Sources/Views/ContentView.swift`

- `@ObservedObject var viewModel = ViewModel.shared`
- 狀態：`highlightedRoot`／`highlightedUser`（選取列 URL）、`sortOrder`（預設依 `BundleItem.path` 排序）、`alertState`、`showAlert`、`lastResult: TrashOperationResult?`。
- 主體為 `VStack`：
  - 狀態橫幅 `statusBanner`：`pendingFinderURLs` 非空時顯示 Finder 引導提示與「知道了」按鈕；否則依 `statusNotice` 顯示 Finder 完成通知或程序結束提示。
  - `VSplitView` 內含兩個分區 `imeSection(global:)`，各有標題：
    - 上區：卷宗根層級目錄（`i18n:section.root.title`），資料為 `viewModel.rootBundles`。
    - 下區：當前使用者目錄（`i18n:section.user.title`），資料為 `viewModel.userBundles`。
    - 各區依 `ScanState` 顯示：`.idle` 載入中、`.failed` 錯誤訊息與開啟資料夾按鈕、`.loaded` 且空清單時顯示空狀態與開啟資料夾按鈕，否則顯示 `Table`。
    - 欄位：勾選框（含圖示，雙擊圖示在 Finder 顯示）、輸入法名稱（執行中時附「執行中」標記，雙擊在 Finder 顯示）、bundle 路徑（雙擊在 Finder 顯示）。欄寬固定 42／170／自動。
  - 底部按鈕列：開啟兩個安裝目錄、再次掃描（處理中停用）、處理中顯示 `ProgressView`、移除選中的輸入法（未勾選、處理中或有待處理 Finder 引導時停用）。
  - `.alert`：
    - `.promptForRemoval`：`promptMessage` 列出直接移至垃圾桶與需 Finder 引導的項目名稱、數量，以及已勾選且正在執行中的警告；按鈕為取消／確定。
    - `.showingResult`：`resultMessage` 顯示各類數量摘要、Finder fallback 說明與執行中清單；有執行中項目時提供「結束這些程序」與「開啟鍵盤設定」按鈕，以及「確定」；確定後清除 `lastResult`。
- `.onAppear` 觸發初始掃描（`scan()` 以 `withAnimation` 呼叫兩域掃描）。
- 內嵌 `BoolComparator: SortComparator` 用於 Boolean 欄位排序。
- 檔尾 `String.i18n`（`fileprivate`）呼叫 `NSLocalizedString(self, comment: "")`。
- 其他 helper：`revealInFinder(_:)`、`openFolder(global:)`、`openKeyboardSettings()`（macOS 13+ 用 `x-apple.systempreferences:com.apple.Keyboard-Settings.extension`，macOS 12 用 `x-apple.systempreferences:com.apple.preference.keyboard`）、`beginTrash()`。

### 4.4 IMRemovalApp

位置：`IMRemovalApp.swift`

```swift
@main
struct IMRemovalApp: App {
  init() {
    UserDefaults.standard.register(defaults: [
      "NSDisabledCharacterPaletteMenuItem": true,
      "NSDisabledDictationMenuItem": true,
    ])
  }

  var body: some Scene {
    WindowGroup {
      ContentView().onDisappear {
        NSApplication.shared.terminate(self)
      }
    }.commands {
      CommandGroup(replacing: CommandGroupPlacement.newItem) {}
    }
  }
}
```

- 只有單一主要視窗情境；主視窗消失即結束 App。
- 移除系統預設的「新建視窗」命令。
- Phase 05：以 `UserDefaults.register(defaults:)` 停用 AppKit 自動插入的「Start Dictation…／Emoji & Symbols」選單項目，避免沙盒下讀取私有偏好 `com.apple.ironwood.support`；`Info.plist` 同步宣告兩個 `NSDisabled*MenuItem` 鍵。

### 4.5 FinderTrashHelper（Phase 04）

位置：`IMRemoval/Sources/Modules/FinderTrashHelper.swift`

- `moveToTrash(_:completion:)`：URL 串列非空時在背景佇列執行；完成後於主執行緒回呼 `Outcome`。
- `executeMoveToTrash(_:)`：以 `NSAppleScript` 執行：
  ```applescript
  tell application "Finder"
    activate
    delete {POSIX file "<path>" as alias, ...}
  end tell
  ```
  成功回傳 `movedURLs = urls`；失敗回傳 `failedURLs = urls` 與 `NSAppleScript.errorMessage`。
- `escapeAppleScriptString(_:)`：跳脫反斜線與雙引號。
- 依賴 entitlement `com.apple.security.automation.apple-events` 與 `Info.plist` 的 `NSAppleEventsUsageDescription`。

### 4.4 IMRemovalApp

位置：`IMRemovalApp.swift`

```swift
@main
struct IMRemovalApp: App {
  init() {
    UserDefaults.standard.register(defaults: [
      "NSDisabledCharacterPaletteMenuItem": true,
      "NSDisabledDictationMenuItem": true,
    ])
  }

  var body: some Scene {
    WindowGroup {
      ContentView().onDisappear {
        NSApplication.shared.terminate(self)
      }
    }.commands {
      CommandGroup(replacing: CommandGroupPlacement.newItem) {}
    }
  }
}
```

- 只有單一主要視窗情境；主視窗消失即結束 App。
- 移除系統預設的「新建視窗」命令。
- Phase 05：以 `UserDefaults.register(defaults:)` 停用 AppKit 自動插入的「Start Dictation…／Emoji & Symbols」選單項目，避免沙盒下讀取私有偏好 `com.apple.ironwood.support`；`Info.plist` 同步宣告兩個 `NSDisabled*MenuItem` 鍵。

---

## 五、視圖架構

```
IMRemovalApp (WindowGroup)
└── ContentView
    ├── statusBanner（Finder 引導提示／完成通知／程序結束提示）
    ├── VSplitView
    │   ├── imeSection(global: true)  # 標題 + 空／錯誤狀態或 Table(rootBundles)
    │   └── imeSection(global: false) # 標題 + 空／錯誤狀態或 Table(userBundles)
    ├── HStack 底部按鈕列
    │   ├── Open Public IME Folder
    │   ├── Open Current User IME Folder
    │   ├── Re-Scan
    │   └── Remove Ticked IMEs（未勾選／處理中／待 Finder 引導時停用）
    └── Alert（promptForRemoval / showingResult）
```

---

## 六、已實作功能清單

### 6.1 核心功能

| 功能 | 狀態 | 說明 |
| --- | --- | --- |
| 列出全域域輸入法 | ✅ | 掃描 `/Library/Input Methods` 的 bundle。 |
| 列出使用者域輸入法 | ✅ | 掃描 `~/Library/Input Methods` 的 bundle。 |
| 勾選批量移除 | ✅ | 兩個清單共用勾選狀態集合與「移除」按鈕。 |
| 使用者域直接移至垃圾桶 | ✅ | `FileManager.trashItem`（背景執行，非同步回呼）。 |
| 全域域 Finder 自動化 | ⚠️ | Phase 04 以 `FinderTrashHelper` + `NSAppleScript` 嘗試；真機 TCC／MAS 審查驗證待辦。 |
| 全域域 Finder 引導 | ✅ | 自動化失敗或不可用時以 `activateFileViewerSelecting` 叫出 Finder 並選取，顯示待處理與完成通知。 |
| 執行中輸入法狀態 | ✅ | 掃描時以 bundle identifier 比對 `NSRunningApplication`；列表標記、確認警告、結果清單。 |
| 結束執行中程序 | ✅ | 結果 Alert 按鈕呼叫 `terminateRunningItems`（best-effort，需真機確認沙盒權限）。 |
| 開啟鍵盤設定 | ✅ | 結果 Alert 按鈕依系統版本開啟對應 System Preferences／Settings URL。 |
| 目錄監視自動刷新 | ✅ | `FolderMonitor` 已啟動，回呼經主執行緒防抖後重新掃描。 |
| 再次掃描 | ✅ | 按鈕手動重新掃描兩域；處理中停用。 |
| 勾選狀態保留 | ✅ | 重新掃描依 URL 合併，保留仍存在項目的勾選狀態。 |
| 空狀態／讀取失敗提示 | ✅ | 依 `ScanState` 顯示空狀態或錯誤訊息與開啟資料夾按鈕。 |

### 6.2 UI／UX 功能

| 功能 | 狀態 | 說明 |
| --- | --- | --- |
| 分區語義化 | ✅ | 兩個表格各有標題並標示是否可直接移至垃圾桶。 |
| 直接操作物件清單 | ✅ | 確認框列出實際勾選項目、分組數量與執行中警告。 |
| 移除結果摘要 | ✅ | 顯示直接移至垃圾桶、經 Finder 自動化移至垃圾桶、待手動移除、失敗與執行中數量。 |
| 狀態橫幅 | ✅ | Finder 引導待處理、Finder 手動完成、程序結束提示（可關閉）。 |
| 忙碌與防重入 | ✅ | `isProcessing` 期間停用按鈕並顯示進度；待 Finder 引導期間停用移除按鈕。 |
| 排序 | ✅ | 表頭排序；預設依路徑排序，勾選欄具 `BoolComparator`。 |
| 雙擊在 Finder 顯示 | ✅ | 雙擊圖示、名稱或路徑皆可。 |
| 開啟兩個安裝目錄 | ✅ | 底部按鈕與空／錯誤狀態按鈕以 `NSWorkspace.shared.open` 開啟。 |
| 三語系 UI | ✅ | en／zh-Hans／zh-Hant `Localizable.strings`（含 Phase 01–04 新增文案）。 |

### 6.3 本地化

- 語言：English（en）、Simplified Chinese（zh-Hans）、Traditional Chinese（zh-Hant）。
- 格式：`.lproj/Localizable.strings` 與 `InfoPlist.strings`。
- Key 格式：`i18n:Category.SubCategory.Key`（例如 `i18n:button.rescan`）。
- 程式用法：`"i18n:...".i18n`（`String.i18n` 擴充）；帶數量參數者以 `String(format:)` 搭配 `%ld`。
- `InfoPlist.strings` 含 `NSAppleEventsUsageDescription` 三語系文案（Phase 04）。

---

## 七、開發階段歷史

因該章節可能逐漸龐大，故挪至 [`IMRemoval-DevReqsHistory.md`](IMRemoval-DevReqsHistory.md) 單獨管理；各 Phase 的原始需求與實作記錄則存於 `DevReqs-Archives/`。

---

## 八、已知問題與注意事項

### 8.1 當前已知問題

1. **OR001-T4 暫時擱置**：工具列與快捷鍵、右鍵選單、批次操作（全選／僅選執行中）、可調整欄寬與視窗記憶、搜尋／篩選等尚未實作。
2. **OR001-T5 暫時擱置**：勾選框的 VoiceOver 無障礙標籤（目前仍以全形空白作標籤）、雙擊 tooltip、i18n 鍵整理（`i18n:notice.nothingSelected`、`i18n:notice.runningIMEs` 目前未使用等）、`String.i18n` 仍為 `fileprivate`、`BundleItem.bundleIcon` 仍把 SwiftUI 視圖放在資料模型中。
3. **OR001-T6 真機驗證待辦**：`FinderTrashHelper` 已實作並具 fallback，但尚未在真實沙盒 App 驗證 TCC Apple Events 授權提示、Finder 對卷宗根層級項目的管理員授權流程，以及 Mac App Store 審查對此用途的接受度。若最終不採用自動化，應移除相關程式碼、`NSAppleEventsUsageDescription` 並檢討 entitlement。
4. **`terminateRunningItems` 為 best-effort**：沙盒下對第三方執行中程序呼叫 `terminate()` 的實際權限與成功率需於真機確認；失敗時目前不會顯示個別原因。
5. **無自動化測試目標**：專案目前沒有 XCTest／Swift Test 目標，驗證以建置與手動測試為主。
6. **ViewModel 未標記 `@MainActor`**：目前以 `onMain` 與主執行緒呼叫約定保護 UI 狀態，非編譯器強制。

### 8.2 開發注意事項

1. **沙盒是核心約束**：不要隨意新增 entitlement 或移除 sandbox；任何直接操作 `/Library/Input Methods` 的嘗試都必須先在沙盒下實測，並注意 Mac App Store 審查要求。
2. **Finder 自動化與 fallback**：`FinderTrashHelper` 失敗時必須保持 `pendingFinderURLs` 與 Finder 選取引導的 fallback；不可讓失敗造成清單狀態不一致或重複開啟 Finder。
3. **UI 狀態更新主執行緒**：`FolderMonitor` 回呼在背景佇列，所有 `@Published` 更新須經 `onMain`／主執行緒排程；`trash(completion:)` 的背景工作完成後也必須回主執行緒。
4. **版權標頭**：新增 Swift 檔沿用既有標頭：
   ```swift
   // (c) 2023 and onwards The vChewing Project (MIT License).
   // ====================
   // This code is released under the MIT license (SPDX-License-Identifier: MIT)
   ```
5. **格式**：2 空格縮排、行寬 120、SwiftFormat `organizeDeclarations` 管理 `// MARK:` 分區與存取層級排序；不要手動破壞其分區順序，改由 `make lintFormat` 整理。
6. **i18n 同步**：新增或修改使用者可見字串，須同步三個 `.lproj/Localizable.strings`（含數量格式 `%ld`），鍵名保持 `i18n:` 前綴；涉及 Info.plist 用途說明者亦同步三個 `InfoPlist.strings`。
7. **建置產物**：`Build/`、`.build/`、`.DS_Store` 不納入版控。
8. **簽章**：Xcode 專案內建 `DEVELOPMENT_TEAM = WEY3MS268C`；本地無此身分時調整簽章或使用 `CODE_SIGNING_ALLOWED=NO`。
9. **語言**：所有對話回覆與開發文書一律 zh-Hant-TW。

---

## 九、關鍵檔案速查

| 檔案 | 說明 |
| --- | --- |
| `IMRemovalApp.swift` | App 進入點、視窗生命週期、選單命令。 |
| `IMRemoval/Sources/Modules/ViewModel.swift` | `ViewModel`、`BundleItem`、`ScanState`、`StatusNotice`、`TrashOperationResult`、`Bundle` 與 `NSRunningApplication` 擴充。 |
| `IMRemoval/Sources/Modules/FinderTrashHelper.swift` | Phase 04：以 `NSAppleScript` 請 Finder 移至垃圾桶，回傳 `Outcome` 供 fallback。 |
| `IMRemoval/Sources/Views/ContentView.swift` | 主畫面、分區表格、空／錯誤狀態、狀態橫幅、按鈕列、Alert 狀態機、`BoolComparator`、`String.i18n`。 |
| `IMRemoval/IMRemoval.entitlements` | Sandbox 權限：`app-sandbox`、`automation.apple-events`。 |
| `IMRemoval/Resources/Info.plist` | Bundle 基本資訊（名稱、執行檔、簽章 `INMU`）、`NSAppleEventsUsageDescription` 與 `NSDisabled*MenuItem`。 |
| `IMRemoval/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings` | 三語系 UI 字串。 |
| `Packages/DanielGalasko_FolderMonitor/Sources/FolderMonitor/FolderMonitor.swift` | 目錄監視第三方實作。 |
| `makefile` | `lint`、`format`、`lintFormat`、`lintFormatUncommitted`。 |
| `.swiftlint.yml` / `.swiftformat` | SwiftLint 與 SwiftFormat 設定。 |
| `README.md` / `docs/README.md` | 英／繁中專案說明與 GitHub Pages。 |
| `MAS_PRODUCT_DESCRIPTION` | Mac App Store 產品描述（英、繁中）。 |
| `DevPlans/` | 本知識庫；階段記錄與術前調研。 |

---

## 十、建置與開發

### 10.1 建置要求

- macOS 12+
- Xcode 15.0+（建議 15.1+）
- SwiftLint、SwiftFormat（`make lintFormat` 使用）

### 10.2 建置指令

```sh
# Xcode 開啟專案後 Run／Archive；本地無簽章身分時可嘗試：
xcodebuild -project IMRemoval.xcodeproj -scheme IMRemoval -configuration Debug \
  -destination 'platform=macOS' build CODE_SIGNING_ALLOWED=NO
```

### 10.3 格式化與 lint

於倉庫根目錄執行：

```sh
make lintFormat            # 先 lint 再 format，作用於所有 tracked Swift 檔
make lintFormatUncommitted # 僅作用於 tracked 且未提交的 Swift 檔
```

理由、鐵律與注意事項見〈12.6 工作細節附註〉第一條。

---

## 十一、參考資料

- 詳見 `[RepoRoot]/DevPlans` 目錄的其餘 Markdown 檔案。
- `[RepoRoot]/AGENTS.md`：AI Agent 協作指引與工作哲學。
- `[RepoRoot]/README.md`、`docs/README.md`、`MAS_PRODUCT_DESCRIPTION`、`PRIVACY_POLICY.md`。

---

> ⚠️ **注意**：本文檔需要定期更新以反映最新程式碼狀態。最後更新：2026-12-21（Phase 05：停用 dictation／emoji 選單項目）。

---

## 十二、AI Agent 反應模式（Response Pattern）

> 本節供 AI Agent 參考，當使用者提出新的 Phase 開發任務時，應遵循以下標準流程。

### 12.1 工作流程（Workflow）

```
┌─────────────────────────────────────────────────────────────────┐
│  Step 1: 讀取相關檔案                                            │
│  - 讀取使用者指定的 Phase 描述（DevReqs-Archives 現行卷）         │
│  - 讀取需要修改的原始碼檔案                                       │
│  - 確認現有實作與新需求的關聯                                     │
└─────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│  Step 2: 程式碼實作                                              │
│  - 根據需求實作功能                                              │
│  - 遵循專案現有程式碼風格（SwiftUI、2 空格、zh-Hant-TW）           │
│  - 複用既有組件與本地化機制                                       │
└─────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│  Step 3: 格式化與編譯驗證                                         │
│  - 新檔先 git add（如適用）                                       │
│  - 在倉根執行 make lintFormat                                    │
│  - 再 build 一次（xcodebuild／Xcode）確認編譯無誤                 │
└─────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│  Step 4: 文件同步                                                │
│  ├─ DevReqs-Archives 現行卷：新增 Phase 規格與實作記錄             │
│  ├─ IMRemoval-DevReqsHistory.md：新增 Phase 一列                  │
│  ├─ IMRemoval-KnowledgeMemo4LLM.md：更新架構／功能／已知問題       │
│  └─ README／docs：如影響使用者操作則同步更新（英繁對應）            │
└─────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│  Step 5: 彙總報告                                                │
│  - 列出所有變更的檔案                                            │
│  - 說明核心實作邏輯                                              │
│  - 確認編譯狀態、是否已提交（不 push）                             │
└─────────────────────────────────────────────────────────────────┘
```

### 12.2 文件更新規則

| 檔案 | 更新時機 | 內容格式 |
| --- | --- | --- |
| `DevPlans/DevReqs-Archives/DevReqs-0001_0100/DevReqs-0001_0010.md`（依此類推） | 每個 Phase 必須 | 以 `# Phase XX` 為題（兩位數），含需求規格、實作摘要與驗收結果；每卷最多 10 個 Phase，滿卷後於同一百位段目錄開下一卷（如 `DevReqs-0011_0020.md`）。 |
| `DevPlans/IMRemoval-DevReqsHistory.md` | 每個 Phase 必須 | 在「開發階段歷史」表格追加一行 `\| Phase XX \| 簡短描述 \|`。 |
| `DevPlans/IMRemoval-KnowledgeMemo4LLM.md` | 每個 Phase 必須（視影響範圍） | 架構、功能清單、已知問題、關鍵檔案速查等如有變動即更新；最後更新日期同步。 |
| `DevPlans/DevResearch/Phase_XXXX/<主題>.md` | 複雜 Phase 開工前 | 單一 Phase 之術前調研、設計方案、審查報告；不強制。 |
| `DevPlans/DevResearch/OtherResearchReports/OR{三位數}_{主題}.md` | 非 Phase 導向或跨 Phase 之調研 | 依〈12.2.1〉OR 制管理；不佔 Phase 編號、不進 `DevReqsHistory` 與 DevReqs 卷。 |
| `README.md`／`docs/README.md`／`MAS_PRODUCT_DESCRIPTION` | 影響使用者操作或描述時 | 英文與繁中版本保持對應。 |

**Phase 編號**：自 **Phase 01** 起連續編號，二位數補零；每 10 個 Phase 成一卷、每 100 個 Phase 成一桶（`DevReqs-0001_0100/`、`DevReqs-0101_0200/`……）。未經使用者明示，不跳號、不重用已用編號。

**現行卷之判定**：取 `DevReqs-Archives/**/DevReqs-*.md` 檔名排序最大者；若該卷已收滿 10 個 Phase 標題，則下一 Phase 於同目錄或下一卷新增檔案。Phase 制導入前之沿革記於 `IMRemoval-DevReqsHistory.md` 附錄，不佔 Phase 編號。

### 12.2.1 調研文件管理體系（繼承 vChewing 之 Phase 研究稿 vs OR 報告）

本倉 `DevPlans/DevResearch/` 分為兩類，**不得混放**：

| 類型 | 位置與命名 | 用途與歸屬 |
| --- | --- | --- |
| **Phase 研究稿** | `DevResearch/Phase_XXXX/<主題>.md`（`XXXX` 四位補零；文首可作 `# Phase XX 研究稿：<標題>`） | 服務某個單一 Phase 的術前調研／設計方案。屬該 Phase 的附件，不編 OR 號。 |
| **OR 研究報告** | `DevResearch/OtherResearchReports/OR{三位數}_{主題}.md`（`OR001` 起，連續編號，一檔一號、號不重用）；檔首 H1 一律作 `# OR{三位數} 研究報告：<標題>` | 非 Phase 之研究報告——不設開發階段、不編 Phase 號、不佔 DevReqs 卷篇幅。例如「某一輪調研」「對某專案的考證」。 |

**OR 分立之理由（事主說明）**：有些研究係橫跨數個 Phase 之企劃，而非某一 Phase 之附屬產物——以 Phase 號命名，會把「一份橫跨多 Phase 之文件」硬綁在其中一個 Phase 上；日後該 Phase 改號、合併或作廢時，檔名即成錯誤指涉，且難以在其他 Phase 的記錄裡穩定引用。`OR` 編號獨立於 Phase 序號，故一份報告可被多個 Phase 之記錄同時引用而不失真。此即目錄分立之目的，非僅為整潔。

**收錄判準（兩條為判準而非補充，違之即歸錯目錄）**：

1. **單一 Phase 之手術前調研（PreResearch／術前方案）不得列為 OR**，除非其調研結論**本身就是一條橫跨多個 Dev Phase 之開發階段鏈條**。判據在**結論之形狀**，不在篇幅、不在是否動生產碼：若調研只是為了推導「下一個 Phase 該怎麼下手」，那就是該 Phase 之術前方案，一律住 `DevResearch/Phase_XXXX/`；唯有結論會長成「T1→T2→T3…各段獨立立案」之鏈條時，方得立 OR。⇒ OR 之成立要件是**「結論跨越 Phase 邊界」**，不是「內容看起來像研究」。
2. **OR 亦可能由事主單獨下發**（如趣味調研、考證、沿革追查），**不與任何具體開發 Phase 綁死**——既不為某 Phase 鋪路，亦不預期產出施工案。此類同樣走 OR 制，且不得因「沒有對應 Phase」而被塞進 `Phase_XXXX/` 或硬編一個 Phase 號。

⇒ 兩條合觀：OR 之正當性來自「**與 Phase 序號解耦**」之任一情形——或**結論跨 Phase**（第 1 條）、或**本就不為 Phase 服務**（第 2 條）。二者皆不成立者，即為單 Phase 術前調研，歸 `DevResearch/Phase_XXXX/`。

**判不了的時候（第三情形）**：立檔當下尚不能判定結論會不會長成鏈條者，**先按 `Phase_XXXX/` 立檔**——它當下所服務的那個 Phase 是已知的，「會不會跨 Phase」是未知的，故以已知者命名。日後若證實結論確為跨 Phase 之鏈條，**改編為 OR**；此係一次性、有據之改名（屬「重組」而非「改號」），故**須同步更新全倉引用**——改名後以 `grep -rn '<舊檔名>' DevPlans/` 掃描（必要時掃全倉），把 `DevReqsHistory`、DevReqs 卷、其他研究稿內之指涉一併改掉，**不得只改檔名而留死引用**；舊 commit 訊息不追溯。

**其他規則**：

- 新增 OR 報告時續編下一號即可，不必請示；一號一檔，**一份 OR 報告若日後長成橫跨多個 Phase 之企劃，仍用同一號**，不因 Phase 進展而換號或換檔。
- 各 Phase 之記錄以「見 OR{三位數}」引用即可，不必複述其內容。
- OR 報告不進 `IMRemoval-DevReqsHistory.md`、不入 DevReqs 卷；Phase 研究稿與 OR 報告亦不互相取代。
- OR 報告文首建議註明：研究人員、研究性質（如「純研究，不設開發階段、不動任何生產碼」）、研究日期、資料來源、最後修訂日期與快照（如適用），體例可參 vChewing 之 OR 報告。
- 本目錄文件一律以 zh-Hant-TW 書寫。

### 12.3 程式碼實作原則

1. **最小變更原則**：只做必要的修改，不改動無關程式碼；但在修正已知 bug 前先確認需求範圍。
2. **風格一致性**：遵循現有 2 空格縮排、`// MARK:` 分區、存取層級與命名慣例；需要追溯時可以 `// Phase XX:` 標記新程式碼（非強制）。
3. **UI 狀態主執行緒**：涉及 `@Published` 或 SwiftUI 狀態的更新，必須在主執行緒執行（特別是 `FolderMonitor` 回呼）。
4. **沙盒相容**：任何檔案操作都要考慮 App Sandbox；全域目錄無法直接刪除，維持有關行為時須提供清楚的使用者引導。
5. **本地化**：任何使用者可見文字都不得硬編中文或英文，須加入三個 `.lproj/Localizable.strings` 並以 `i18n:` 鍵引用。
6. **資產與前置**：圖示 fallback 用 `Image(.appIconFallback)`；版本與套件資訊以 Xcode 專案設定為準。

### 12.4 常見任務類型

| 任務類型 | 典型檔案 | 注意事項 |
| --- | --- | --- |
| 主畫面 UI | `ContentView.swift` | 兩個表格共用 `BundleItem`；注意勾選狀態與 Alert 流程。 |
| 掃描／移除邏輯 | `ViewModel.swift` | 注意主執行緒、沙盒限制、`BundleItem` 的 `id` 為 URL。 |
| 目錄監視 | `Packages/DanielGalasko_FolderMonitor/…` | 第三方程式碼；改動時留意背景佇列回呼。 |
| 國際化 | 三個 `.lproj/Localizable.strings` | 鍵名同步、語意一致。 |
| App 生命週期／選單 | `IMRemovalApp.swift` | 單視窗行為；關閉即結束 App。 |
| 建置／格式 | `makefile`、`.swiftlint.yml`、`.swiftformat` | 完成後跑 `make lintFormat`，再 build 驗證。 |

### 12.5 回報格式範本

```markdown
## 變更總結

### 程式碼變更

**檔案名稱.swift**:
- 變更項目 1
- 變更項目 2

### 文件更新

| 檔案 | 更新內容 | 注意事項 |
|------|---------|---------|
| DevPlans/DevReqs-Archives/…/DevReqs-0001_0010.md | 新增 Phase XX 規格與實作記錄 | 每卷至多 10 個 Phase，滿卷另開新卷。 |
| DevPlans/IMRemoval-DevReqsHistory.md | 新增 Phase XX 到開發階段歷史 | 參考既往記錄之文書風格。 |
| DevPlans/IMRemoval-KnowledgeMemo4LLM.md | 依實際情況更新內容（如適用） | 最後更新日期同步。 |
| docs/README.md、README.md | 更新說明（如適用） | 英繁版本需對應。 |

### 驗證狀態

✅ 編譯通過、make lintFormat 已執行 / ❌ 有錯誤（說明）
```

### 12.6 工作細節附註

- **★ 每次工作完畢（以及每次 `git commit` 之前）必先在倉根跑 `make lintFormat`**：本規則與理由直接繼承自唯音（vChewing）專案的相同紀律。
  - 事主原文：「**我要的是 `make lint` 與 `make format` 緊挨著先後執行過的結果。前者的很多過多行為都會被後者糾偏。**」
  - `make lintFormat` ＝ `lint`（SwiftLint `--fix --autocorrect`）之後緊接 `format`（SwiftFormat）。`lint` 半依較嚴規則就地改動大量檔案，`format` 半隨即將其中絕大多數改回，淨變動唯有真正該格式化者。
  - **兩半不可拆**：`lint` 單獨跑完之樹不是判準；見到大量改動時的正確反應是**緊接著跑 `format`**，**絕非 `git checkout --` 回退**——回退會把該檔真正需要的格式一併丟掉。
  - **新檔先 `git add`**：`lint` 以 `git ls-files` 取檔、`lintFormatUncommitted` 以 `git diff --name-only HEAD` 取檔，未追蹤的新檔不在其列；新增 Swift 檔須先 `git add` 再跑，否則會漏格式化。
  - **跑完必再 build 一次**：SwiftLint 會把 `count == 0` 頑固地改成 `.isEmpty`，而該型未必有 `isEmpty`；遇此情況以 `.count * 1 == 0` 取代之。
  - **無例外、於倉根跑、兩半緊鄰不可拆**：不得以「只動幾檔」「方才跑過」為由省略。SwiftLint 之違規清單不是目標——不要逐條讀取違規、統計違規數，也不要為遷就規則而重構程式碼；只需跑完管線、接受結果，再做建置驗證。
- **`git push` 為事主專權**：AI Agent 可為者僅 `git add` 與 `git commit`；**不得**執行 `git push`、`--amend`、`rebase` 或任何以「已推送」為前提之操作。交付報告須明寫「已提交／未推送」之別，只寫 commit hash，不得推定。
- **Commit 標題格式**：沿用本倉既例 `ModuleName // WhatHasBeenFixed.`（例如 `App // Quit when main window gets dismissed.`、`Repo // Format the codebase using the latest config.`）。標題以 ASCII 句點 `.` 結尾，疑問句用 `?`；可用前綴如 `App //`、`ContentView //`、`i18n //`、`FolderMonitor //`、`Sandbox //`、`Repo //`、`[Version]`。本倉目前沒有 vChewing 式 `(Phase XXX - Task YYY)` 尾部要求；如日後使用者要求再納入。
- **語言**：所有對話回覆與文書正文一律 zh-Hant-TW（台澎金馬繁體中文）；不得以日文、英文或簡體書寫敘述體（程式碼、路徑、API 名與引用原文不在此限）。
- **不要中途停下來問**：使用者已經明示的步驟直接做完，不要做到一半停下問「要不要繼續下一步」。只有真正無法判定意圖的歧義，才停下來詢問。
- **tmp 目錄**：若需暫存檔，使用倉庫根目錄的 `tmp/` 或 `.tmp/`，而非系統 `/tmp/`。
- **交付前檢查**：`make lintFormat` → build 一次 → 確認三語系 l10n 同步（如有）→ 更新 DevPlans 文件（如有 Phase）→ 只 commit、不 push。
- **Mac App Store／沙盒**：任何涉及刪除檔案的行為都須考慮 Sandbox；別把「在開發機上可行」誤當成「在沙盒與 MAS 審查下可行」。

---

> ⚠️ **注意**：本文檔需要定期更新以反映最新程式碼狀態。如有發現過期內容，請及時修正。
