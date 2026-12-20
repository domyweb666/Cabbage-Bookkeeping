# Handoff: 白菜水族館（遊戲層）三段的程式大多寫好，剩接線、第一次編譯、修 CI

> 產出時間：2026-12-20 11:50｜分支 work/aquarium（從 work/update-notice 4551664 開出）
> 之前各段的紀錄（更新提示模組、手感層、支援對話、等多米真機的清單）在 .vibe/handoff/archive/HANDOFF-2026-12-20-1148-水族館前.md

## 這次完成了什麼

已提交、已 push（到 792c49a）：
- 純邏輯（b1fec2c、98bc1b7）：FinanceCore 的 `Reconcile.swift`、`Aquarium*.swift`，含一年模擬。單元測試在 CI 50574543208 上過了。
- 第一段 App 端（b284e0d）：選單「對帳」視窗、存檔兩張新表、設定頁水族館開關、手感「保險箱對上」。

寫好但**沒提交、沒編譯過**（都在工作目錄）：
- 圖鑑、孵化、造景：`FishDexView.swift`、`FishDexParts.swift`、`DecorShopView.swift`、`Words+AquariumDex.swift`、`AquariumDexTests.swift`
- 第三段：`LedgerModel+AquariumMonth.swift`、`AquariumMonthCards.swift`、`MonthCloseSheet.swift`、`VisitorCard.swift`、`Words+AquariumMonth.swift`、`AquariumMonthTests.swift`，和 `Features/Reconcile/`、`LedgerModel+Reconcile.swift` 的深度那一列
- 主畫面小魚缸與手感「遊戲層開著」：`HomeTanksStrip.swift`、`AquariumFeel.swift`、`Words+AquariumHome.swift`、`AquariumFeelTests.swift`，和 `Features/Ledger`、`Features/Entry`、`HomeBudgetCard.swift` 的小改
- 測試用示範資料「玩了一個多月」：FinanceCore `AquariumDemo.swift`＋`AquariumDemoTests.swift`，啟動參數 `-aquariumPlayed`（`AppConfig.swift`、`AIFinanceApp.swift`），畫面測試 `AquariumPlayedTests.swift`（截圖 265–274）
- 水族館頁、魚缸畫法、調缸（子代理 a7440a5e712080240，寫這份時**還在寫**）：`LedgerModel+Aquarium.swift`、`AquariumCenter.swift`、`AquariumView.swift`、`AquariumParts.swift`、`AquariumLooks.swift`、`AquariumArt.swift`、`TankView.swift`、`MoveSheet.swift`、`Theme.swift`、`Words+Aquarium.swift`、`Preferences.swift`。`SideMenu.swift`、`RootView.swift`、`AquariumTests.swift` 寫這份時還沒動。

## 關鍵決策（不用再爭論）

- 多米選：MVP 全做分三段、魚和缸先用程式畫（Assets 放 `Fish-代號`、`Decor-代號`、`Visitor-種類` 就換上）、加造景。
- 第二、三段合成一輪 CI 跑。
- 提交指定檔名，不准 commit -a。不併 main、不出 TestFlight，都要先問多米。不用 worktree。
- 子代理用 Agent 重開，不要用 SendMessage 叫醒 Fable 那幾個（會綁在原本的模型，額度到 12/26 14:00 才回來）。
- 自己定的，多米沒說、回報時要列：一本帳一個餘額；調缸真的改預算、下個月沿用、來源缸至少留 100；水族館是選單裡的一頁；飼料從開始那天起算；水族館進度讀不出來當成還沒開始，不擋記帳；D12 飛魚改成「回頭補記過 3 筆以前的帳」；河豚要那個月至少對過一次帳才留下；造景 8 種和價錢；小魚缸沒訂預算時不出現；大字時小魚缸一排兩缸。

## 下個會話最重要的檔案

- `C:\Users\fcharlie\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\side-session-notes\local_66123341-006c-46c8-a83b-28ceae6366f5\aquarium-spec.md`：整份規格和子代理守則（repo 外面）
- `docs/handoff/HANDOFF.md`（驗收清單、回報格式）、`docs/handoff/gamified-changes.md`
- `ios/AIFinance/Features/Aquarium/`、`ios/AIFinance/Data/LedgerModel+Aquarium*.swift`

## 下一步從哪繼續

1. `git status`，看 `RootView.swift`、`SideMenu.swift`、`AquariumTests.swift` 有沒有被動過，判斷水族館頁那包寫完沒有。沒寫完就照工作包 A 派新的子代理接。
2. 做工作包 B 接線，讀 diff，提交、push。
3. `gh workflow run ci.yml --ref work/aquarium`，等的時候 `gh run watch <編號> --interval 120`。觸發新的會取消同分支正在跑的那次。

## 剩下的工作

- [ ] A：水族館頁那包補完並檢查｜規格「第二段」的頁、缸、調缸、選單入口都在，逐行對過｜`Features/Aquarium/Aquarium{View,Parts,Looks,Art,Center}.swift`、`TankView.swift`、`MoveSheet.swift`、`LedgerModel+Aquarium.swift`、`Theme.swift`、`SideMenu.swift`、`RootView.swift`、`AquariumTests.swift`（截圖 220–234）｜無
- [ ] B：接線｜`RootView` 的 `LedgerView(...)` 加 `onAquarium: { route.append(.aquarium) }`；水族館頁出現時先 `startAquarium()` 再 `refreshAquariumMonth()`（順序反了第一次進去沒有訪客）；`AquariumMonthCards()` 放進 `AquariumExtras`，外面不要用條件包住（包住的話月結視窗會跟著卡片被收掉）｜依賴 A
- [ ] C：看第一段的 CI 50574543208（98bc1b7）｜紅的修掉，對帳截圖 210–219 看過，從 log 抓 `AQUASIM|` 開頭的一年模擬表（跑完才抓得到）｜無
- [ ] D：提交、push、跑整包 CI，看截圖 210–274，修到綠｜CI 全綠、間距和大字看過｜依賴 A、B
- [ ] E：README 補對帳和水族館；回報照 `docs/handoff/HANDOFF.md` 的格式，附模擬表和驗收清單每一項｜依賴 D

## 沒把握、看 CI 和截圖時先注意

- 第一次在這個專案用的寫法：自己畫的 `Shape`（`addCurve`）、`.position`、`.transition(.identity)`、`ToolbarItem` 裡放 `if`、sheet 的 `onDismiss` 裡開下一個 sheet、`AquariumState` 自己寫 `init(from:)`。
- `LedgerModel.swift` 已 693 行（lint 上限 700），新東西放 extension 檔。
- 魚從缸底 40 點游上來，清單的列可能切掉最下面一段；清單往下捲時看不到魚游進來。
- 系統音 1104（保險箱「咔」）要真機聽。
- `AquariumMonthTests` 寫死 12 月訪客是河豚、居住 9,000，是手算的。
