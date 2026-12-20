# Handoff: QC-0015 畫面六項與效能三項已併 main（PR #6），功能提議等多米選

> 更新：2026-11-26｜分支 main（7b92f47，PR #6 併進來的）
> 舊的交接檔備份在 .vibe/handoff/archive/（上一版 HANDOFF-2026-11-25-1740.md）

## 2026-12-20 晚上：白菜水族館（遊戲層）進行中，分支 work/aquarium（從 work/update-notice 4551664 開出，已 push，沒併 main、沒出 TestFlight）

多米說「我要做遊戲層」，選了：MVP 全做分三段、魚和缸先用程式畫（留圖檔位置，Assets 放 `Fish-代號`、`Decor-代號` 就換上）、加造景。

- 規格（魚表、造景表、參數、三段各做什麼、每個子代理要守的）：`C:\Users\fcharlie\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\side-session-notes\local_66123341-006c-46c8-a83b-28ceae6366f5\aquarium-spec.md`。這個資料夾在 repo 外面，找不到的話照這一段和程式裡的註解接。
- 純邏輯（b1fec2c）：`ios/Packages/FinanceCore/Sources/FinanceCore/` 的 `Reconcile.swift` 和 `Aquarium*.swift` 七個檔，三段要用的都在裡面。數值只改 `AquariumParams`、`Fish.all`、`Decor.all`。單元測試 `ReconcileTests`、`AquariumTests`、`AquariumYearSimTests`（一年模擬，CI log 裡 `AQUASIM|` 開頭的行就是數值表）。
- 第一段（b284e0d）：選單「對帳」彈出視窗（`Features/Reconcile/`）、存檔多兩張表（對帳紀錄、水族館進度）、設定頁「水族館」開關（`Data/GameLayer.swift`）、手感第六項「保險箱對上」（`Haptics.vaultMatched`、`Sounds.vaultClick` 系統音 1104 要真機聽）。畫面測試 `ReconcileTests.swift`，截圖 210–219。畫面測試預設不開水族館，要看帶 `-aquarium`。
- 第一段的 CI：50574543208（98bc1b7）。FinanceCore 單元測試（含一年模擬）已綠，畫面測試還在跑。重跑 `gh workflow run ci.yml --ref work/aquarium`，等的時候 `gh run watch <編號> --interval 120`。
- 第二段（子代理在寫，還沒提交）：水族館頁、魚缸畫法、調缸、選單「水族館」（`Features/Aquarium/`、`Data/LedgerModel+Aquarium.swift`），圖鑑、孵化、造景（`FishDexView.swift`、`DecorShopView.swift`）。之後還要做：主畫面一條小魚缸和手感「遊戲層開著」那一欄（記一筆魚游進缸、選分類亮缸的顏色、刪掉魚游走、超出那缸變擠），動 `LedgerView.swift`、`LedgerFeel.swift`、`EntryFeel.swift`、`HomeBudgetCard.swift`。截圖 220–244。
- 第三段（還沒開始）：儲蓄深海的深度、月結、每月訪客的畫面。算法都寫好了（`AquariumMonth.swift`、`AquariumVisitors.swift`），只差畫面和接線。對帳結果畫面要加「儲蓄深海 38% → 39%」。
- 收尾：README 補對帳和水族館、`docs/` 放數值模擬表和驗收結果、回報照 `docs/handoff/HANDOFF.md` 的「回報格式」。
- 自己定的（多米沒說，可以改）：一本帳一個餘額；調缸是真的改預算、下個月沿用、來源缸至少留 100；水族館是選單裡的一頁，主畫面還是明細；飼料從開始那天起算；對帳補的差額備註寫「對帳差額」；水族館進度讀不出來當成還沒開始，不擋記帳；飛魚（D12）的條件從「補過大概的數字」改成「回頭補記過 3 筆以前的帳」，不然從不中斷的人遇不到；河豚多一個條件，那個月至少對過一次帳才留下。

## 2026-12-20 下午：main 上 docs/handoff/ 的交接做了前兩項（分支 work/update-notice，從 main 83f96f6 開出，已 push，沒併 main、沒出 TestFlight）

多米說「我要做這個：main 上的新交接（12/20）」。三項裡做了兩項，第三項要先問。

**1. 更新提示模組（ec7f253）**
- 獨立套件 `ios/Packages/UpdateNotice/`，說明和「搬到別款 app」在裡面的 README.md。白菜的接法在 `App/UpdateNoticeSetup.swift`，每一版的新功能文字在 `App/WhatsNew.swift`。
- 每次發版多米要改兩個地方：`ios/project.yml` 的 `MARKETING_VERSION`、`App/WhatsNew.swift` 加這一版的幾條短句（不加就不跳新功能頁）。
- 設定頁「一般」多一列「產品更新」開關（預設開）；設定頁最下面「更新提示測試」三顆，只在 Debug 和 TestFlight 版出現（TestFlight 用收據檔名 sandboxReceipt 判斷）。
- 兩個視窗（有新版本、新功能）都是系統的彈出視窗，等記一筆這類視窗收了才升起來。開 app 照舊先是記一筆。
- 單元測試 `swift test --package-path ios/Packages/UpdateNotice`，ci.yml 和 testflight.yml 都加了這一步。CI 50561611624 跑到這一步是綠的（之後被下一次 CI 取消）。
- 畫面測試 `AIFinanceUITests/UpdateNoticeTests.swift` 三條，截圖 190–196。畫面測試預設不掛更新提示，要看帶 `-updateNotice`；一律不連 App Store。
- 自己定的：回到前景時今天還沒查過也會查（交接只寫啟動時）；查到的版本存起來，提示還沒出來就被關掉的話下次打開不用連網也會提示；`WhatsNew.swift` 先寫了 0.2.0 兩條（支援對話、更新提醒），多米可以改或刪；app 內隱私說明多一句查版本會連 App Store。
- 白菜還沒上架，iTunes 查詢會回 0 筆，真機上看不到真的提示，用測試區的「模擬有新版本」看。

**2. 手感層（第二筆提交）**：子代理寫的，主會話讀過 diff。
- 做了五項：點鈔鍵盤、分類糖果鍵、掉進今天、溫和的水位線、揉掉紙條。零件在 `Features/Entry/EntryFeel.swift`、`Features/Ledger/LedgerFeel.swift`，秒數和幅度在 Theme.swift 的 Motion（都是起始值，沒在真機定過）。
- 第六項「保險箱對上」沒做：app 沒有對帳功能，那是遊戲層的前置。
- 超出預算的顏色從警示紅改淡橘，改了三處（明細總額卡、分析頁分類預算卡、分析頁「還能花」大字），小工具沒動。截圖 141、148、150 會跟著變色。
- 左滑刪除拿掉 `role: .destructive` 改用 `.tint(Theme.destructive)`，不然系統自己把列滑走，看不到揉。
- 畫面測試 `FeelTests.swift` 三條，截圖 200–203。
- 沒把握的地方：`HomeBudgetCard.swift` 的 `Slosh: GeometryEffect` 是專案第一次用；`AmountText` 的 `.delay` 對數字滾動有沒有效不確定；左滑彈回和揉掉兩段動畫疊在一起的樣子要看真機。

**CI**：兩筆一起的那次是 50562408016，全綠（整包一次編過，畫面測試含新的六條都過）。截圖 190–196、200–203、141 看過：有新版本和新功能兩個視窗淺色、深色大字都放得下，設定頁「產品更新」那一列和測試區都在，超出預算是淡橘。動畫本身截圖看不到，要真機。重跑用 `gh workflow run ci.yml --ref work/update-notice`，同一個分支同時只會留一次。

**等多米**
- 遊戲層（白菜水族館）要不要做、做 MVP 哪幾項。文件寫要先做帳戶餘額與每週對帳，數值先用假資料模擬一年給多米看。對帳做了，「保險箱對上」才有地方放。
- CI 綠了之後要不要併 main 出 TestFlight（testflight.yml 只准 main）。
- 真機要看：按鍵震動的強度、糖果鍵壓扁的幅度、掉進今天的時間點、水位線晃的幅度、揉掉的樣子；減少動態和震動開關關掉時都只剩結果；設定頁「模擬有新版本」「模擬剛更新完」。
- 送審前要改的字又多一處原因：README.md:5、docs/上架指南.md:235、docs/PRIVACY_POLICY.md 寫「不連網路」，現在支援對話和查版本都會連網。這幾份沒動，等多米改。

## 2026-12-20 支援對話進 main（cc72816），TestFlight 0.2.0（13）已上傳（run 50549163155）

- 設定頁多一區「支援」→「支援對話」：我的回報清單 → 回報新問題或點舊的 → 對話頁。接官網 domyweb.org 的支援 API，app 代號 baicai。程式在 `ios/AIFinance/Features/SupportChat/`（跟豆鍵那份一致，不要單獨改），白菜的顏色字型在 `Features/Settings/SupportChatSetup.swift`。
- 雲端驗過（run 50545517154）：淺色、深色、最大字級截圖，導覽列和返回鍵都在。沒按過傳送。
- main 的完整 CI 50549105325：全綠（畫面測試、單元測試都過）。
- Apple 處理狀態沒查（testflight.yml 只做到上傳），看 App Store Connect 或手機 TestFlight 有沒有跳出 13。
- SwiftLint 現在 20 條（支援對話那包 11 條：no_network 10、no_raw_duration 1；其他 9 條是本來就有的），CI 照舊不擋。

真機要測（送出會寄通知信、開真工單）：
- [ ] 設定 → 支援對話 → 回報新問題，送一則字，標題變成「回報 #編號」
- [ ] 附一張截圖送出，縮圖點得開
- [ ] 官網後台回一則：對話頁開著幾秒內出現；關掉 app 再開，設定那一列顯示「1 則新回覆」，點進去看完會收掉
- [ ] 退回清單，再點進同一張接著寫，沒有多開一張
- [ ] 開飛航模式送一則，出現「沒送出去，點一下重試」；關掉飛航再點，送得出去而且只有一則
- [ ] 記一筆、分析、廣告照舊，退回主畫面時上面沒有多一條導覽列

送審前要改的字（都還沒改）：
- `docs/PRIVACY_POLICY.md`：「App 唯一會連網路的地方是…廣告」「我們自己不收集你的資料」「App 不會自己送出去」「沒有使用照片的功能」「我們自己不收集任何人的資料，包括兒童」都跟支援對話對不上；要補一段支援對話送什麼、存在哪、怎麼請我們刪。
- `README.md:5`：「App 也不連網路」。
- `docs/上架指南.md:235`：「也不連網路」；同一份的隱私標籤段落也要跟 `PrivacyInfo.xcprivacy` 新加的四項對一次。
- app 內隱私說明（`Words.swift` 的 privacyLines）：支援對話已補，還沒提到明細、分析頁的廣告會連網。

## 2026-12-16 work/feedback-1215 已快轉併 main（312e98f，已 push），TestFlight 0.2.0（12）已上傳（run 49786739160；第一次 49783624479 排不到 macOS 機器被取消）

- CI 49505093811 全綠（74 條畫面測試，約 48 分鐘）。testflight.yml 只准從 main 出版，多米說「併 main 出版」。
- 等多米真機：主畫面 B、選單、記一筆分類乙＋分頁、打備註版面不動、成就、分類預算、拖曳排序；選單開著時 VoiceOver 不念後面主畫面（XCUITest 驗不到）；有廣告時記一筆按得到。
- 還等多米：分析頁新版要不要做；深色模式「放進去」方塊說明那句；成就圖章要不要換貼紙。

## 2026-12-15 晚上：CI 49432260149 紅三條，修了，重跑 49446516470

- 紅的三條與修法（同一筆提交，已 push）：
  1. testMonthTitleOpensDayLookup：找「24」找到「預算 NT$24,000、改預算」那顆鈕 → 兩個測試的條件都多排除「預算」。
  2. testNoteSitsOnTopAndNothingMoves：金額 y 133 → -18。固定高度的內容比鍵盤上方空間高，系統把它置中往上推 → pinnedContent 改成 Color.clear 量外面高度、內容放 overlay(alignment: .top)。
  3. SideMenuTests.testScrimClosesMenu：選單開著 entryButton 還找得到 → accessibilityHidden(menuOpen) 從 NavigationStack 外面移到 LedgerView 上。
- 這次 CI 也是 fb3b5d6（分類乙＋分頁）第一次跑。截圖 120、121、99、173、136、138 看過都對（點點有、打備註上半部不動）。
- 49446516470 其實紅四條（console 只印最後 150 行，看漏兩條，要看 artifact 裡的 build.log）。選單兩條第二次改：讀屏隱藏放回原位、SideMenu 標 isModal、測試改驗「後面的記一筆按不到」（XCUITest 不吃 accessibilityHidden，讀屏要真機確認）。
- 49455534121 被 60 分鐘上限砍掉（74 條畫面測試要 48 分鐘），ci.yml 改 90 分鐘。
- 另外兩條：
  - testAdBannerOnLedgerAndAnalysis：廣告沒拿到時 AdSlot 高 0，但 Google 橫幅本身 780×122 置中在那條線上、往上蓋住記一筆（真機也可能擋）。改 allowsHitTesting(height > 0)、高 0 時讀屏不念、banner.clipsToBounds。
  - testBudgetFromLedger：錄影看到系統鍵盤一直開著，「固定支出」列壓在鍵盤下，點到鍵盤。測試改成先按「完成」收鍵盤再捲。
- 多米說：CI 綠了就從 work/feedback-1215 出 TestFlight（`gh workflow run testflight.yml --ref work/feedback-1215`），不併 main。

## 2026-12-15 傍晚：記一筆分類改乙＋分頁（已 push，CI 見上一段）

- 多米選：分類格乙（48 方塊、格高 72、排距 16，跟常用分類 A 一樣）、數字鍵 60、分類一頁兩排往右滑、下面要有點點提醒右邊還有（所以鍵盤要讓位置給點點）。
- 做法：新檔 Features/Entry/CategoryPager.swift（ScrollView 橫向 paging＋scrollPosition、非 Lazy HStack、量第一頁高度、小圓點 8）；CategoryCell 改乙樣式（固定支出也跟著）；Keypad 鍵高 44～60 伸縮、layoutPriority(1)，分類卡和日期中間 Spacer 吃多的；大字照舊上下捲。Theme.Part：cell 72、cellIcon 48、cellRowGap 16、cellsPerPage 8、twoRows、pageDot、key 60。測試 scrollCategories 改往左滑。
- 估算 852 高手機：分類卡兩排＋點點約 210，鍵約 58。
- 下一步：等 CI 49432260149 結果 → 修紅的 → push → `gh workflow run CI --ref work/feedback-1215` → 看記一筆截圖（點點、鍵高、第二頁）→ 給多米。對照圖在 .uiux/改版設計-2026-12-15/分類間距對照*.html。

## 2026-12-15 下午：多米選了常用分類 A、主畫面 B，已做完提交（同分支）

- 多米選：常用分類 A、記一筆更顯眼選 B（一個主畫面，左上選單）。分析頁新版沒回。
- 三個子代理做完、主會話整合提交（「主畫面 B…」那筆），CI 49432260149（結果看下一段更新）：
  - 主畫面 B：`Features/Home/`（RootView 從 AIFinanceApp 搬出、SideMenu 抽屜 304 寬、HomeChrome 上方一條＋底部記一筆膠囊）。EntryTabGuard.swift、TabBar.swift 刪掉。分析、設定改成被推進去的頁（拿掉自己的 NavigationStack）。選單：明細／分析／預算（彈視窗）／成就／固定支出／常用分類／存錢／設定。畫面測試導覽 helper 全改走選單，新 SideMenuTests 截圖 173–185，99 改「主畫面-記一筆醒目」。
  - 常用分類 A：`CategoryPickCell.swift`（48 方塊、格高 72）、CategoryBook.groups（＋單元測試）、Theme.tintSoft／tintText、contrast.py 多 13 組全過。新增分類移到右上「＋」，恢復預設放最下面，大字改三欄。記一筆共用的 CategoryCell 沒動。
  - 兩條紅測試：成就橫幅＝AchievementCenter.watch() 沒盯帳本清單（加盯 budgets、fixed、ledgerList、savingsGoal、savings）；備註往上跳 37＝iOS 26 sheet 裡 .ignoresSafeArea(.keyboard) 沒用，改成記下沒鍵盤時的高度、打備註時照那高度從上對齊（EntrySheet pinnedContent、onGeometryChange）。
- 等多米：記一筆分類格間距甲／乙／丙（`.uiux/改版設計-2026-12-15/分類間距對照.html`，我推薦丙 44 方塊、排距 12，改 CategoryCell 與 Theme.Part.cell*）；深色模式時「放進去」的方塊反而比較亮，說明寫「深色的」對不上，要不要另寫一句；分析頁新版要不要做。
- 子代理自己定的：選單標頭寫帳本名字；月份標題縮成「12 月」；成就有新的時選單小紅點；選單推頁不帶滑動動畫。
- 要看截圖：99、173–185（選單、深色、大字）、121、124、125、139（打備註版面）、常用分類頁、分析與設定頁上方會不會太空（DomyPage 固定上距 40）。

## 2026-12-15 多米真機回饋 12 項（分支 work/feedback-1215，從 main 9290911 開出，進行中）

- 多米貼 9 張截圖、12 項：記一筆彈出不順、拿掉一次性、連續記帳換位置、分類格太擠、備註搬到上面＋字典、成就系統（參考 E:\豆鍵\.claude\worktrees\achievements）、查某一天也能記、設定與分析拿掉大標、明細預算提醒＋點了改預算、分類預算、明細同一天拖曳排序；另外三件只畫設計稿（常用分類上色、分析頁重設計、記一筆怎麼更顯眼）。
- 主會話做完的（還沒 commit）：拖曳排序（Txn.order、Timeline.moved、Features/Ledger/LedgerReorder.swift、TimelineOrderTests）、設定與分析頁大標拿掉、LedgerModel.refreshToday 日子沒變就不重算、LedgerModel 幾個成員改 internal 給 `LedgerModel+*.swift` 用。
- 三個子代理平行寫（都不 commit，主會話整合）：記一筆改版（EntrySheet 拆檔、NoteBook 字典、DayLookup 記在這天、分頁列擋假選取、開 app 那次不做動畫）、分類預算（Budget.categoryId、Features/Budget/、明細總額卡）、成就（FinanceCore/Achievements.swift、Features/Achievements/；要主會話在 RootView 掛一行 modifier）。
- 畫布「白菜記帳 改版設計 2026-12-15」https://claude.ai/artifact/SB6X5cQBwv9FNp7D4P26UK ，原始檔在 `.uiux/改版設計-2026-12-15/canvas/project/`（gen_nav.py、gen_cat.py 產生畫板，addboard.py 更新 canvas.json）。11 張都上了（畫布版本 1797284670-0026）：主畫面 B＋選單（推薦）、A 中間大圓鈕、C 分頁列上多一條、常用分類 A／B、記一筆新版兩張、分析頁新版三張（gen_entry.py、gen_ana.py）。沒在畫布網頁上看過實際畫面，只用算的對過高度。要改：改產生器或 .dc.html，再 publish_files（slug cbdd4e1f-4d5e-4cb5-913f-5e7e62bc654c，base_version 用上一次回傳的）。
- 2026-12-15 早上：三個子代理都回來，整合完提交（cc98f94 程式、5edb373 設計稿、之後兩個測試小修），已 push。CI 第一次 49401572178 macOS 機器沒排到被取消；第二次 49404847127 只紅一條單元測試（schema 寫死 3，已改）；第三次 49405377166：**app 整包一次編過**，單元測試全綠，畫面測試只紅三條：
  1. `testMonthTitleOpensDayLookup`（AIFinanceUITests.swift:441）：找「含 24 的按鈕」找到明細總額卡（預算 NT$24,000）。已改成排除「本月支出」（EntryRedesignTests 同樣寫法也改了），已 commit、push，**還沒再跑 CI**。
  2. `AchievementsTests.testBannerShowsAfterSheetCloses`（:172）：視窗收了橫幅沒出來。沒查。看 Features/Achievements/AchievementBanner.swift 等視窗收的那段（每 0.4 秒看有沒有彈出的畫面）和 -achievementBanner 參數。
  3. `EntryRedesignTests.testNoteSitsOnTopAndNothingMoves`（:166）：點備註後金額的 y 從 133 變 96，往上跑 37 點。沒查。可能是 iOS 26 的 sheet 在鍵盤出來時自己往上貼滿，或 .ignoresSafeArea(.keyboard) 沒生效；先看截圖 120 和 124 比對。
- 截圖還沒看：第三次 CI 的截圖已下載、照名字改好檔名，在 scratchpad（重開機會不見，再用 `gh run download 49405377166 -n ios-screenshots` 抓，manifest.json 有 UUID 對名字）。要看的：120–140（記一筆）、140–152（預算）、160–172（成就）、設定與分析頁沒有大標的樣子、明細總額卡。成就圖章的 SF Symbol 名字有沒有空白看 161。
- 接下來：修 2、3 → `gh workflow run CI --ref work/feedback-1215`（watch 用 --interval 120）→ 看截圖、對間距 → 修到綠 → 報告多米。沒併 main、沒出 TestFlight（要多米說）。
- 等多米決定的：畫布三題（常用分類 A／B、分析頁新版要不要做、記一筆更顯眼 A／B／C，我推薦分類 A、導覽 B）；成就圖章要不要請人畫貼紙換上去；小工具超出時數字要不要變警示色（HomeFigures.isOver 已經有）。
- 還沒做的小尾巴：docs/DECISIONS.md 第 51 點過時（超過預算現在會顯示「超出」）、清除資料的確認文字沒提成就、Haptics.swift 事件表沒補成就、AppConfig 註解沒補 over／byCategory 示範、InvoiceLog 沒有公開張數（成就直接讀檔）。
- 子代理自己定的（多米沒說，可以改）：打備註對不上時建議列留空位不收；有記帳的日子看「哪天打開來記」不看紀錄日期；「剛剛好」那個月要記滿 10 筆；總額卡沿用 id monthTotal；預算視窗打開不自動跳鍵盤；不訂預算會先問一次。
- 自己定的小決定：記一筆分類格這次只放鬆間距、顏色等多米看畫布再做；成就圖章先用畫的（SF Symbol＋分類色），之後可換貼紙圖；沒訂總預算但有分類預算時，整個月的預算用分類加起來。

## 2026-12-09 TestFlight 0.2.0（9）已上傳（main 3b38384，run 48323819868）：只比（8）多提示條細線陰影，等多米真機

## 2026-12-09 晚上 TestFlight 0.2.0（8）已上傳：ledger-calendar 快轉併 main（e1bb477），run 48301974671，等多米真機

- 這版含：連續記帳、如果少花一點、分頁列醒目的記一筆、明細點月份跳月曆（後兩件是 11-28 做的，第一次出版）。
- 下一步：等多米真機回饋。之後出版一樣 `gh workflow run testflight.yml --ref main`。

## 2026-12-09 連續記帳做完（ledger-calendar，984095d，CI 48257352563 全綠）；財務模擬等多米選方向

- 多米兩件事：1. 想做財務模擬（方向沒定）2. 記一筆加「連續記帳」勾選，記下後不要彈回去。
- 連續記帳：勾選在備註欄右邊（`entryContinuous`），樣子跟「一次性」同一套，只有記新的才有。勾著時記下不收視窗，清成下一筆：日期和支出收入留著，金額、分類、備註、一次性清掉（規則在 `EntryForm.next()`，有單元測試）。剛記的那筆（含復原）蓋在金額卡上（`entrySavedText`、`entryUndo`），一開始填下一筆就讓開。記過之後左上角從「取消」變「關閉」。勾選存 UserDefaults `baicai.continuousEntry`，下次開還在。
- 畫面測試 `testContinuousEntry` 過了，截圖 103–105 看過（CI 那次的檔名還是 100–102，之後才改號，改號沒再跑 CI）。真機沒試。沒併 main、沒出 TestFlight。
- 自己定的小決定（多米沒說，可以改）：分類不留（怕忘了換記錯類）、勾選會記住、關閉的字用「關閉」。
- 財務模擬：多米選「少花一點會怎樣」，說先畫線框。名字定「如果少花一點」，從分析頁「還能花」那張卡進去，彈出視窗。只做加減和乘 12，結果不存，只有「存成每月預算」才留下；紀錄不到一個月入口不出現。
- 線框畫好了：畫布 https://claude.ai/artifact/RL9cpttAw4tvpt8aCRWWyk 七張（入口、A 拉桿、B 加減鍵、C 先選一個數字、A 還沒拉、A 最壞內容、44pt 校正方塊），原始檔在 `.uiux/03-線框/canvas/project/`，說明、看圖檢查、測試任務在 `.uiux/03-線框/如果少花一點.md`。畫板沒做渲染檢查，只用算的對過高度。
- 等多米：看畫布、找沒看過的人測三個方向、選一個（閘門 2，AI 不代選）。選完做 SwiftUI 灰盒子再寫正式的。還沒畫：C 點進一類自己改的那頁、存預算後的提示條。A 最壞內容那張長分類名會被截，要改兩行。
- 改畫板：改 `canvas/project/` 的檔，Artifact publish 帶 url、root=`.uiux/03-線框/canvas`。
- 2026-12-09 多米選 B 加減鍵（自己看畫布選，沒給人測，閘門紀錄寫「降級」）。已實作：FinanceCore `WhatIf.swift`（平常＝最近最多三個有自己記支出的完整月份月平均，不含一次性與固定支出自動記的，四捨五入到 100；前五類；每月固定支出開關；存錢那句；新預算）＋ `WhatIfTests.swift`；畫面 `Features/WhatIf/WhatIfSheet.swift`；入口在 `BudgetModeView` 還能花卡（`whatIfEntry`，只在看這個月、算得出來時出現）；`LedgerModel.whatIf`；畫面測試 `AIFinanceUITests/WhatIfTests.swift`（截圖 106–111）。
- CI：第一次編譯錯（WhatIf.swift 一長串推不出型別，已拆開）；第二次 48281520595 只剩大字那條紅（點入口點到浮在上面的分頁列），已改測試先捲離底部；第三次 48289877464 全綠（WhatIfTests 四條都過）。截圖 106–111 看過：一般字級、深色、大字都正常，大字時結果卡移到最上面、按鈕字折兩行放得下。
- 提示條白疊白（109 看起來像字疊在長條圖上）：多米說修，已在共用的 ToastSlot（LedgerView.swift）加細線（Theme.separator）和 Elevation.level2 陰影，每頁都跟著變。CI 48311895896 全綠，截圖 04、109 看過，看得出是浮起來的一張。還沒出版，下一次 TestFlight 才會有。
- 注意：gh run watch 輪詢太密會把 GitHub API 額度（每小時 5000）用光，watch 用 --interval 120。
- 都還沒上真機、沒併 main、沒出 TestFlight。
- 子代理自己定的：預算減到 0 不能存（setBudget(0) 等於不訂預算）、存錢目標過期不顯示那句、入口只在看這個月時出現、存預算後沒有復原。LedgerModel.swift 690 行，離 SwiftLint 700 的錯誤線剩 10 行。

## 2026-11-28 傍晚 Mobbin 改版研究：做完了，等多米看畫布選方向（沒動程式、沒 commit）

- 四份都寫好了：`.uiux/改版研究-2026-11-28/` 01-現況分析.md、02-Mobbin參考.md／.json（30 個參考）、03-改善方向.md（I1–I12，評審挑戰過）、04-改版提案報告.md（交付總表）。
- 畫布「白菜記帳 改版提案」https://claude.ai/artifact/2cKrDdggYkjD1AiDEda655 一共 17 張畫板：封面、明細 A／B、記一筆 A／B、記一筆可以點的原型、分析、設定、設計代號等。其中 A3-Ledger-Dark、B1-Entry-After、B4-Entry-Note、C2-Analysis-Daily、D3-Large-Text 第一次發布撞到同時存檔，已經重送成功（畫布第 14～18 版），17 張都在畫布上，跟 canvas.json 對得上。
- 要多米決定：明細 A／B、記一筆 A／B（B 版動到定案 5、6）；另外七件列在 04 報告「要多米選的」（隱私權政策網址、AI 自己定的三個細節、看法改名、改一筆刪除要不要問、房租轉固定支出、主色要不要往酒紅靠、最大字級備案）。
- I1（隱私說明寫「App 也不連網路」，但其實有廣告）是送審風險，建議先修。
- 已知瑕疵：畫板沒做渲染檢查，說明區可能超出畫板底部；分頁列選中色不一致；月曆四階和新分類色還沒過 contrast.py。
- 注意：ledger-calendar 分支把記一筆做成分頁列的一格，跟定案 1 對不上（只讀，沒動）。Mobbin 每次回傳都附用量提醒（beta 期間不限）。
- 下一步：多米看畫布選完 → 依 04 報告「下一步」切片實作（另開分支，先 commit 這四份研究檔，指定檔名）。

## （舊）2026-11-28 下午 Mobbin 改版研究（進行中，不動程式）

- 多米貼了任務：用 Mobbin MCP 研究、找 5～10 項改善、用 Claude Design 做改版原型，確認方向前不准改 SwiftUI。多米說「跑完直接做下去」。
- 產出都在 `.uiux/改版研究-2026-11-28/`：現況截圖/（CI 45972328181 的 90 張）、01-現況分析.md（工作流 wf_c213450b-4aa 寫）、02-Mobbin參考.md／.json（工作流 wf_c06fce6a-663 寫）、03-改善方向.md、04-改版提案報告.md（下一個工作流寫）。
- 新畫布「白菜記帳 改版提案」https://claude.ai/artifact/2cKrDdggYkjD1AiDEda655（25 張現況截圖已上傳，blob 對照在 scratchpad 的 canvas-assets.json）；舊的現況畫布 443tfNbnKAAcyP23k5uAw7 不動。
- 設計系統不套「Domy 桌面設計系統」（它寫明是桌面用），照 app 自己的 DomyTokens 畫。
- 接續：01 和 02 都寫好後，跑設計工作流 `Workflow({scriptPath: "<scratchpad>/baicai-redesign-design.js", args: {now: "<RFC3339>"}})`（排優先序＋評審、畫布索引與封面、各畫板平行製作發布、寫 04 報告）。Mobbin 回傳有 ai_usage_notice（用量偏高、beta 期間不限），要原文轉給多米。

## 2026-11-28 TestFlight 0.2.0（7）：sheet-entry 已快轉併 main（469c0aa），run 46117878811 上傳成功，等多米真機

## 2026-11-27 下午 sheet-entry

- 多米真機回饋四件：記一筆分頁打備註時版面跳（錄影）、換白菜錢包圖示（原檔 .uiux/圖示/）、分頁列改回原生、記一筆改回彈出且開 app 自動彈；另外分析頁底部被懸浮分頁列擋住。
- 做法：原生 TabView 三頁（設定、明細、分析，預設明細），EntrySheet 只剩 .new／.edit，RootView 開 app 自動彈、離開超過 5 分鐘回來也彈；明細底部恢復「記一筆」按鈕。自畫 TabBar、aboveTabBar、tabBarTop 全拿掉。畫面測試帶 -noAutoEntry 不自動彈。
- CI 45972328181 全綠，截圖看過：分析頁捲到底「開始存錢」整張露出、彈出視窗打備註版面正常。
- 2026-11-28 多米說併 main 出版，已出（7）。

## 2026-11-27 TestFlight 0.2.0（6）正式廣告

- 多米給了 AdMob 編號（App ID ca-app-pub-7643759977011671~4296546530、橫幅 ca-app-pub-7643759977011671/5226484829），寫進 ios/project.yml，CI 45934597130 全綠，TestFlight run 45940036643 上傳（6）。註冊步驟在 docs/AdMob註冊指南.md；上架後要連商店、放 app-ads.txt、Google 審過廣告才穩定。

## 2026-11-27 TestFlight 0.2.0（5）

- 多米說先出 TestFlight：entry-home 快轉併進 main（3cd434d，含 features-1126、整晚、記一筆主頁、廣告），run 45932556496 上傳成功。這版沒有正式 AdMob 編號，不出廣告。
- 畫布加 L 區（L1 記一筆沒廣告、L2 明細＋橫幅、L3 分析＋橫幅），沒在畫布上看過。
- 多米問 App ID：AdMob 不用等上架，新增 app 選「未上架」就拿得到；上架後再連商店，審過正式廣告才穩定。等他給編號。

## entry-home（2026-11-26 晚上）

- 多米：記一筆要自己一頁、開 app 就能記。分支 entry-home 從 overnight-20261126-1104 開出（含整晚的修正，都還沒併 features-1126／main）。
- 分頁改四個：設定－記一筆－明細－分析，預設停在記一筆。記下後留在原地清回空白，填了才有「清空」。明細頁拿掉「記一筆」按鈕，改一筆仍是彈出視窗。小工具、控制中心改成切到記一筆分頁。
- 坑：分頁內的 NavigationStack 拿不到分頁列讓出的空間，數字鍵最下排被蓋，用 aboveTabBar 墊；藏起來的分頁 XCUITest 還找得到（accessibilityHidden 沒用），記一筆切走時整頁換成 Color.clear。
- CI 45832457147 全綠，截圖 02、05 看過。代價：12 個分類時格子只露兩排半，要捲。
- 廣告（2026-11-27 多米說照推薦做）：明細、分析頁底部 AdMob 橫幅，只要非個人化（npa=1），不跳追蹤詢問。程式在 ios/AIFinance/Features/Ads/AdBanner.swift。Debug 用 Google 測試編號；Info.plist 的 GADApplicationIdentifier 現在是測試 App ID、BaicaiBannerUnitID 空的，所以正式版／TestFlight 不出廣告，等多米給 AdMob 編號（docs/上架指南.md 最後一節第 13、14 項）。畫面測試預設不放廣告，-showAds 才放（截圖 93、94）。隱私權政策、上架指南的隱私標籤已改。CI 45911240297 全綠。
- 坑：藏起來的分頁在開 app 時就先要廣告會拿不到，改成分頁看得到才要（isCurrentPage）。

## features-1126（2026-11-26 下午，進行中）

- qc-0015 已跟 perf-1126 一起由 PR #6 併進 main。多米回了 7 題（DECISIONS 第 54 點），說「開工」。分支 features-1126 從 main 0c8de9f 開出。
- 四個子代理同時在做，各管各的檔，規則在 C:\Users\fcharlie\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\side-session-notes\local_31ff1b8c-970b-4e50-9921-17f1dbc77d10\features-1126-共同規則.md：
  - 畫布：A–J 區分頁列換新（只動畫布）
  - P：改一筆收據照片＋記一筆掃發票 QR（EntrySheet、project.yml 相機權限、FinanceCore InvoiceQR、ReceiptInvoiceTests）
  - A：分析頁四種看法切換（一句話／還能花／月曆／圓餅）（Features/Analysis、Analysis.swift、AnalysisModesTests）
  - L：多帳本（K4 K5 標題旁切換、設定帳本清單）＋存錢目標自動算三處（資料層、LedgerView、Settings、小工具、LedgersSavingsTests）
- 2026-11-26 傍晚：四個都回來了，整合完提交、推上去，第一次 CI 是 45740455021（還沒編過，第一次一定會有編譯錯，照 log 修）。畫布第 14 版。各子代理「沒把握編過的地方」與待補清單記在共同規則檔尾的「整合待辦」。
- 原本的步驟：全部回來後：補共用檔（AnalysisView 插 SavingsCard 等，看各回報）、提交指定檔名、`git push -u origin features-1126`、`gh workflow run CI --ref features-1126`、看截圖 60、70、80 起。
- 之後：iCloud 共享帳本＋成員（資料層換 CKSyncEngine 或 Core Data，要多米在後台開 iCloud）。出 TestFlight 要多米說。

## QC-0015（2026-11-26）

- 改好、在 qc-0015：#115 常用分類拿掉排序（拖曳、編輯畫面的前後移都拿掉）；#116 #117 常用分類改四欄格子，點一下放進拿出，長按編輯；#123 #124 分頁列改自畫懸浮膠囊（DesignSystem/TabBar.swift，照豆帳），順序設定－記帳－分析；#126 備註欄筆圖示＋看分類問一句（Words.Entry.notePrompt）。
- 另一個會話看效能提的兩點已修：分析頁沒選中不建（切過去才算、onAppear 更新今天）。三頁常駐後藏起來那頁的提示條會重複，用環境值 isCurrentPage 關掉。
- CI：45725691549 紅（復原按鈕兩顆），修完重跑 45729408238，結果看下面「下一步」。截圖看過：常用分類淺色、深色、大字，記帳頁、記一筆備註。
- 功能與設計：.uiux/QC-0015-功能提議.md（#118 發票、#119 照片成員、#120 多帳本、#121 共享、#122 存錢目標、#125 分析頁），畫布第 13 版 K 區（K1–K17）。檔尾 7 個問題等多米。
- qc-0015 CI 45729408238 全綠。效能三項（分支 perf-1126，從 qc-0015 開出）CI 45730143189 全綠：LedgerModel 的 sections 改成紀錄變了才重排、report／recentMonths／monthlyRange／home 算過就記住，資料一變 changed() 清掉；記帳頁總額改用 homeFigures。效能清單第 4、5 項（開 app 在主執行緒解全部 JSON、publish 每次多讀一次 widget.json）沒做。
- 2026-11-26 多米說一起併：PR #6（perf-1126 → main）已併，main 是 7b92f47。還沒出 TestFlight、還沒真機試。
- 下一步：要出版就 `gh workflow run testflight.yml --ref main`（要多米說）；多米選完方案檔 7 題再動功能。畫布 A–J 區的分頁列還是舊樣子。

## ✅ 這次完成了什麼

- 多米貼的記帳研究對照：`.uiux/研究對照-2026-11-25.md`。多米回「三件都做」（A 固定支出與還能花、B 補大概的數字、C 小工具與控制中心）
- FinanceCore：Fixed.swift、Home.swift、FixedTests.swift；畫面、資料層、小工具（BaicaiWidget、Shared）、簽章（兩個 App ID 兩張描述檔）、上架指南都寫完
- CI 45543399265 全綠：單元測試全過、29 個畫面測試全過、小工具有包進 app、App Group 沒警告。截圖 02、05、07、08、10、22、26、29、33、37 到 51 看過，都對（還能花 8,511 對得上單元測試）
- 層級改版（PR #3 已由另一個會話併 main，a53a8f7）截圖抓到的 7 個問題在同一包改了，看過新圖
- 之後只多一行：點到露一半的分類格捲進來（圖 29 的問題），CI 45546805188 全綠

## 🧩 剩下的工作（工作包）

- [x] M：CI 45546805188 全綠（29 個畫面測試），圖 29 的「早餐」整格看得到
- [x] O：畫布第 12 版已同步（改 33 張、新增 J 區 21 張；沒在畫布網頁上看過；沒畫：分析頁「一年一次…」那句、固定支出左滑刪除、新增選「每年」、新畫面的大字深色），README 已提交
- [x] Q：README、交接檔已提交，收尾報告已給多米，等他決定下面這些

## 🚧 待決定（都要多米）

- TestFlight 0.2.0（4）2026-11-25 17:38 上傳成功（run 45586389270，main fa41da1）。PR #5：手感審查四條、驗金鑰補換行，紀錄在 `.uiux/審查紀錄.md`、DECISIONS 53。真機請裝（4），手感全部沒上真機驗過
- 第一版 TestFlight 0.2.0（3）2026-11-25 16:58 上傳成功（run 45580430436，main 4c26c5c）。第一次失敗是 API 金鑰貼上時換行不見，多米重放後過了。多米要在 App Store Connect 建內部測試群組、加自己（上架指南步驟 8），然後照 docs/TESTFLIGHT_CHECKLIST.md 在真機試
- `docs/不能改的字串.md` 過目（準則 7-4：Bundle ID、App Group、widget kind `org.domyweb.baicai.widget.left`、control kind `org.domyweb.baicai.control.add`、網址 `baicai://entry`）
- 準則 7-18 說鎖定畫面不放個人數值，這次照多米點的放了；鎖著時藏不藏要看真機與系統設定
- 研究對照第六段：第一個畫面的主角（建議「看」）、成功的感覺（多米自己寫）、候選表、付款方式（建議不做）、真人情境。閘門 1 沒過，A B C 是多米點名先做
- `.analytics/` 閘門 0、1、2；資料結構這次多了 fixed、estimate 兩欄，上 TestFlight 前確認
- 還有上架指南最後的 12 項

## 還沒驗證

- 小工具、鎖定畫面、控制中心沒有截圖，真機才看得到：控制中心冷啟動打不打得開記一筆、主畫面單色外觀、鎖定時遮不遮數字（都在 docs/TESTFLIGHT_CHECKLIST.md）
- 收入 4 類時分類白卡下面會空一塊（圖 05）：好處是切支出收入時日期不會跳，先維持
- 簽章整條已實際跑過（兩個 App ID、兩張描述檔、App Group、上傳都過）

## 📌 關鍵決策

- 全寫在 docs/DECISIONS.md 第 52 點。重點：還能花 = 預算 − 這個月記的（年度不算）− 還沒到的每月固定 − 年度的十二分之一；自動記的不算有在記帳；資料庫不搬，小工具讀快照
- 多米定過、不要再問：左滑刪一筆不用先問；supabase/ 和 eval/ 先留著；TestFlight 手動簽章＋手動觸發

## 📂 下個會話最重要的檔案

- docs/DECISIONS.md（51、52）、docs/上架指南.md 步驟 4、.uiux/研究對照-2026-11-25.md
- ios/Packages/FinanceCore/Sources/FinanceCore/Fixed.swift、Home.swift
- ios/AIFinance/Features/Fixed/、ios/BaicaiWidget/LeftWidget.swift、ios/Shared/

## ⏭️ 下一步從哪繼續

1. 等多米的真機回饋再改。之後出版一樣 `gh workflow run testflight.yml --ref main`，build 號用 run number 會自己加
2. testCategoriesInLargeText 偶爾會紅（點「常用分類」那一下沒反應），測試已改成還停在設定頁就再點一次。再紅就當真的查。併完的 main CI 是 45586383755，看一下綠不綠
3. 大字時設定頁 VeggieRow 的圖示（觸覺回饋、固定支出）比圖示欄寬，會貼到字，還沒改

## 🗑️ 雜訊

- 自己的型別撞系統名：Observation、Timeline（小工具要寫 WidgetKit.Timeline）
- Bash 單一指令超過 8KB 會壞，長內容用 Write；提交指定檔名，不准 commit -a
- 推分支不會自己跑 CI，要 `gh workflow run CI --ref 分支`；同分支新的會取消舊的
