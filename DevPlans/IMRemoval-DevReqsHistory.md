# IMRemoval - DevPhases History Log.

> 本文件作為 KnowledgeMemo4LLM.md 的附件單獨維護。
> 最後更新：2026-12-21（Phase 05）
> AI Agent 得特別注意 KnowledgeMemo4LLM.md 所提到的「Response Pattern」。

---

## 七、開發階段歷史

| 階段 | 主要內容 |
|------|----------|
| Phase 01 | OR001-T1：修正 `trash()` 重複附加使用者域項目；`scan()` 切回主執行緒並啟動 `FolderMonitor`（含防抖）；以 URL 合併清單保留勾選狀態；過濾隱藏檔與非 bundle 項目；新增 `ScanState` 與空狀態／讀取失敗 UI（三語系同步）。 |
| Phase 02 | OR001-T2：分區標題區分兩種移除路徑；確認框列出勾選項目與數量；`trash(completion:)` 結構化結果與背景處理；Finder 引導橫幅／完成通知與待處理追蹤；忙碌狀態與防重入；三語系新增文案。 |
| Phase 03 | OR001-T3：`BundleItem.isRunning` 與掃描時執行中標記；確認框提前警告運行中項目；結果摘要與去重後運行中清單；提供結束程序（`terminateRunningItems`）與開啟鍵盤設定按鈕；三語系新增文案。 |
| Phase 04 | OR001-T6：新增 `FinderTrashHelper` 以 `NSAppleScript` 嘗試請 Finder 將卷宗根層級項目移至垃圾桶，失敗自動退回 Finder 選取引導；補 `NSAppleEventsUsageDescription`（Info.plist 與三語系 InfoPlist.strings）；真機 TCC 與 MAS 審查驗證待辦。 |
| Phase 05 | 跟進 `com.apple.ironwood.support` 沙盒訊息：以 `UserDefaults.register(defaults:)` 停用 AppKit 自動插入的 Start Dictation／Emoji & Symbols 選單項目（同步 Info.plist 宣告）；不改 entitlement。 |

---

## 附錄：Phase 制導入前之沿革（依 git 歷史摘要）

> 以下為知識庫建立前之重要脈絡，不佔 Phase 編號。

| 時期 | 主要內容 |
|------|----------|
| 2023-10 | 以 SwiftUI 從零重寫 v2.x（IMRemoval MK2）：加入 `ContentView`、`ViewModel`、資源與本地化；期間曾新增 `TISInputSourceExtension`。 |
| 2023-10 | 加入即時監聽輸入法目錄變化的能力（`FolderMonitor`）、納入 Sandbox entitlements（其後移除一項被禁止的 entitlement）。 |
| 2023-11 | 發佈 2.1 Build 110／112；修正畫面上的 i18n 文案；允許表格列雙擊在 Finder 顯示；主視窗關閉即結束 App。 |
| 2026-12 | 更新 SwiftLint／SwiftFormat 設定並以最新設定整體格式化程式碼；建立 `AGENTS.md` 與 `DevPlans/` 知識庫體系；建立 OR001 使用者體驗改良研究。 |
