# DevResearch

存放調研、設計方案與審查報告（不強制每個 Phase 都建立）。本目錄依用途分為兩類，**不得混放**；完整判準見 `../IMRemoval-KnowledgeMemo4LLM.md`〈12.2.1〉。

## 1. Phase 研究稿

- 位置與命名：`Phase_XXXX/<主題>.md`（`XXXX` 為四位補零的 Phase 編號，例如 `Phase_0001/SandboxUXPlan.md`）。
- 用途：服務某個**單一 Phase** 的術前調研／設計方案／審查報告。
- 文首可作 `# Phase XX 研究稿：<標題>`。
- 判準：若調研只是為了推導「下一個 Phase 該怎麼下手」，就屬於這裡，不編 OR 號。

## 2. OR 研究報告（繼承 vChewing 之 OR 制）

- 位置與命名：`OtherResearchReports/OR{三位數}_{主題}.md`（`OR001` 起，連續編號，一檔一號、號不重用；例如 `OtherResearchReports/OR001_MASReviewHistory.md`）。
- 檔首 H1 一律作 `# OR{三位數} 研究報告：<標題>`。
- 用途：**非 Phase** 之研究報告——不設開發階段、不編 Phase 號、不佔 DevReqs 卷篇幅。

### 收錄判準

1. **結論跨 Phase**：單一 Phase 的術前調研不得列為 OR，除非其調研結論本身就是一條橫跨多個 Dev Phase 的開發階段鏈條（T1→T2→T3…各段獨立立案）。判據在結論之形狀，不在篇幅、不在是否觸碰生產碼。
2. **不為 Phase 服務**：事主單獨下發的調研（趣味調研、考證、沿革追查等）不與任何具體 Phase 綁死，同樣走 OR 制，不得因「沒有對應 Phase」而被硬塞進 `Phase_XXXX/` 或硬編 Phase 號。

兩條皆不成立者，即為單 Phase 術前調研，歸 `Phase_XXXX/`。

### 判不了的時候

立檔當下尚不能判定結論會不會長成跨 Phase 鏈條者，**先按 `Phase_XXXX/` 立檔**（當下所服務的 Phase 是已知的）。日後若證實結論確為跨 Phase 鏈條，改編為 OR；此為一次性、有據之改名，改名後須以 `grep -rn '<舊檔名>' DevPlans/` 掃描並同步更新全倉引用，不得只改檔名而留死引用；舊 commit 訊息不追溯。

### 其他規則

- 新增 OR 報告時續編下一號即可，不必請示。
- 一份 OR 報告若日後長成橫跨多個 Phase 之企劃，仍用同一號，不因 Phase 進展而換號或換檔。
- 各 Phase 之記錄以「見 OR{三位數}」引用即可，不必複述其內容。
- OR 報告不進 `IMRemoval-DevReqsHistory.md`、不入 DevReqs 卷。
- 文首建議註明：研究人員、研究性質（如「純研究，不設開發階段、不動任何生產碼」）、研究日期、資料來源、最後修訂日期與快照（如適用）。
- 本目錄文件一律以 zh-Hant-TW 書寫。
