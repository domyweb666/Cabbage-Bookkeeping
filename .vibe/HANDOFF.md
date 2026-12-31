# Handoff: 經營成本四段全部做完，TestFlight 0.2.0（29）已上傳，等多米真機

> 2026-12-31。分支 work/costs-1230。多米交代「一路做到完」「做完直接出 29 版到 TestFlight」，只到 TestFlight，送 App Store 審查要另外問。出版結果看這一節最下面。

第三段：員工
- 規則 71c42f5，畫面 adcc78e。開第二間館後能請售票員、飼育員、導覽員、採購員，各能培訓兩次；請他走不退門票，等級留著。數字在 docs/經營成本與設施-規劃-2026-12-30.md。
- 模擬：請對人快 0–5%，四個全請全培訓慢 1–23%。

第四段：後期設施
- 規則 30e2e89、6676703，模型 624eeff，畫面 8372d3f、0602973、3bbddd6。飼料間、導覽板、繁殖室、表演池。
- 特展日從每週六改成每週第一個開館日，週六不記帳的人才拿得到。
- 設施視窗六樣一樣一列，點進去是那一樣的詳情；館上面那一條直接開那一樣，旁邊小圓鈕開全部設施。
- 模擬：先顧開館的人第五間館 −5%～+7%，買得起就買的人最多慢 18%。
- 草稿沒進版控，備份在 E:\白菜記帳\design\aquarium\museum-app-backup-0101\。Museum3D.bin 11.4 MB，12 MB 是我們自己在 Museum3DTests 設的門檻。
- 測試檔拆成 MuseumCostsUITests、MuseumCostsLotsUITests、MuseumCostsStaffUITests，共用 MuseumCostsCase。截圖 470–562 在 design/costs-1230/。

出版（2026-12-31）
- work/costs-1230 快轉併進 main（cd4c8cd），上傳 run 52918278121 成功，手錶 app 有包進去；Apple 處理完沒有還沒看到。下一版 30 出版先問。
- 全部測試 run 52879645088（085e6c7）：手錶、規則、水族館綠；其他 149 條全過，但收尾撞 4 小時上限被算取消，已把設施那幾份拆成第五組；記帳四條是模擬器卡住。
- 新館紅一條是真的錯：大字時空地的標籤蓋住缸，點缸開到空地。改成館很擠時空地和設施的標籤不貼（9ee2349、cd4c8cd），補跑 run 52910362903 的 25 條全綠，含記帳那四條。改完沒有再跑一次全部測試。
- 真機清單在 docs/TESTFLIGHT_CHECKLIST.md 的「0.2.0（29）起」那一節。

知道但沒改的
- 繁殖室的標籤會蓋住繁殖室，飼料間的標籤壓在自己的矮櫃上。
- 飼料間升 3 級要 1,500 張，飼料少的時候取整數，畫面會寫「現在 1 張，升級後 1 張」。要不要改數字等多米玩過。
- 大字時館縮得很小；窄手機沒驗；蓋設施沒有過場動畫；繁殖室模型不隨小魚數變。
- 分析頁切看法偶爾凍住，原因沒找到，上架前要先確認。

---

# Handoff: 經營成本第二段做完（空地三選一、紀念品店、小吃部、休息區、補貨、三個模型），等多米看截圖或真機

> 2026-12-31。分支 work/costs-1230，已 push，沒併 main、沒出版。副本在 D:\claude-tmp\baicai-ui-replan-1225。規劃在 docs/經營成本與設施-規劃-2026-12-30.md（共四段，這是第二段）。規則的數字看下面那一節。

- 規則（ae0915d）：MuseumLots.swift，每館一塊空地，修好 3 個缸才能蓋。
- 畫面（e942f90、3466d51）：MuseumLotSheet.swift（三選一、補貨、升級、改蓋）、MuseumView+Lots.swift、Words+MuseumLots.swift；設施視窗多「空地」一區，結算單多「店和休息區多賣的」一行；館上面那一條改問 nextSide。
- 3D（af518b4、76661f9）：草稿 lots.js，匯出後 Museum3D.bin 11.2 MB；空地、三種建築各三級、過濾設備跟等級換款；點空地開空地視窗（MuseumStage.onLot）。E 槽草稿沒進版控，備份在 E:\白菜記帳\design\aquarium\museum-app-backup-1230\。
- 測試：Linux 規則 744 條全過；MuseumCostsUITests 12 條全過（run 52795202295 重跑那一份，Intel）；MuseumTodayTests、MuseumFlowTests/testOpenThirdHall 在 run 52781779333 過。截圖 483–511 在 design/costs-1230/。
- 模擬：配得好大致回到加開銷以前的速度；全蓋紀念品店的吃喝派會一直沒貨。

沒做、沒驗
- 空地 2026-12-31 已搬位置（588a1aa）：中心 x 8.025、z 0.2，縮成 0.75 倍（2.85×3.6），跨在前後場矮牆的缺口上，預設鏡頭五館都看得到；run 52810257399 全過，505、506 親眼看過。標籤會壓到紀念品店、休息區下半；還不能蓋時矮牆缺口是空的（沒截圖）；窄手機沒驗；只有淺海館、珊瑚館有截圖。
- E:\白菜記帳\ios\AIFinance\Resources\Museum3D.bin 是匯出工具預設路徑寫出的未追蹤檔，沒刪；草稿備份在 museum-app-backup-1231。
- 大字時館縮得很小（511）。
- 售票亭模型沒放進館；蓋好、升級沒有過場動畫；五館過濾設備同一套。
- SwiftLint、全部測試、真機、手錶沒跑。487–493、496–504、507–510 沒逐張細看。

下一步
- 多米看過再說要不要做第三段（員工、薪水、培訓）。併 main、出 29 版先問。

---

# Handoff: 經營成本第二段的規則寫完（空地三選一、紀念品店、小吃部、休息區、補貨），畫面和 3D 還沒接

> 2026-12-30 深夜。分支 work/costs-1230，沒併 main、沒出版。副本在 D:\claude-tmp\baicai-ui-replan-1225。只做規則，app 畫面一行沒動。

- 規則在 MuseumLots.swift（新檔）：每間館一塊空地，修好 3 個缸（開始有開銷）以後才能蓋。存檔多一欄 MuseumState.lots，舊存檔讀出來是都還沒蓋。
- 紀念品店賣貝殼：一份開 1 天、放 6 份，有貨那天每 100 張門票多賣 6／8／10 張（1、2、3 級）。
- 小吃部賣海藻：每 100 張多賣 4 張，一份開 2／3／4 天，放 4 份。自選材料兩種店都能當貨。
- 休息區不用貨：每間店多賣 5／10／15%，自己讓門票多 1／2／3%。
- 蓋：淺海館起 60／200／400／800／1500 張，材料 4／4／4／6／6 份。升 2 級 100／250／500／1000／2000，升 3 級 250／600／1200／2400／4500。三種同價。
- 改蓋：付蓋的時候一半的門票，等級留著，店裡剩的貨退回手上。
- 沒貨、休館都不扣東西，貨不會壞。開銷還是只扣到當天賣的為止。
- 結算單 MuseumBill 多 lots（每塊空地多賣幾張）、tickets、shop；gross 現在是門票加店賣的。每天的紀錄 MuseumDayLog 多 shop。
- 下一樣：MuseumGoal.nextSide（有空地沒蓋先提，不然拿設施和店升級裡最便宜的）。原本的 nextFacility 沒改，畫面那條還在問它，接畫面時換成 nextSide。
- 試玩網頁加了空地那張卡（蓋、補貨、升級、改蓋），golden 重出 1934 步。模擬 node design/takeover-proto-1227/sim-costs.js。

沒做、沒驗
- app 畫面：空地怎麼選、補貨、店的升級、結算單多一行、下一樣那條改問 nextSide。三個模型也還沒做。
- 模擬的代管是看到買得起就買，同一組數字換個配法會差十幾天，天數只能看大方向。
- 真機、畫面測試都沒跑，這次只跑 Linux 規則測試。

---

# Handoff: 經營成本與設施第一段做完（飼料、水電、售票亭、過濾機房），等多米看截圖或真機

> 2026-12-30 晚。分支 work/costs-1230，已 push，沒併 main、沒出版。副本在 D:\claude-tmp\baicai-ui-replan-1225。規劃在 docs/經營成本與設施-規劃-2026-12-30.md（共四段，這是第一段）。

- 起因：多米說經營要有成本、能加強的只有魚缸；看了兩部經營遊戲短片和 GamRef 之後定的方案。
- 規則（730ee1e）：修好第 3 個缸才有開銷；飼料看魚、水電看缸的大小和第幾館；只在開館日從當天門票裡扣，扣到 0 為止，存起來的門票不動。售票亭三級門票 +8／16／25%，過濾機房三級水電 −20／35／50%。新檔 MuseumCosts.swift、MuseumFacility.swift，模擬在 sim-costs.js，試玩網頁同步了。
- 畫面（bdb4ec2 起四筆）：今天卡改顯示實收；館上面第三排一條「下一樣設施」；按下去開設施視窗（今天的門票拆解、兩樣設施升級）；第一次有開銷跳一次說明；WhatsNew 補兩條。
- 測試：Linux 規則 712 條全過（run 52749540210）；畫面指定 21 條全過（run 52760115677，Intel）。截圖 13 張在 design/costs-1230/，淺色深色大字看過。
- Bitrise 額度用完，這次編譯是靠 GitHub 那輪驗的。

沒做、沒驗
- 3D 沒連動：後場過濾設備不會跟等級換款，售票亭模型沒放進館內。
- 完全不升設施的人開第 5 館會慢 44–80%（有升的慢 6–24%）。先留著當升設施的理由，多米嫌重再調。
- 大字時館的立體畫面被第三排擠得偏小（479）。
- 真機、全部測試、手錶沒跑。舊玩家更新後每天實收少兩三成，靠那則一次性說明交代。

要多米決定（都先照推薦做了）
1. 開銷只扣當天門票、扣到 0（已照做）。
2. 貨幣維持叫門票。
3. 要不要接著做第二段（空地三選一、紀念品店、小吃部、休息區、材料當貨，要新做三個模型）。

---

# Handoff: TestFlight 0.2.0（28）已上傳，等多米真機；先看分析頁會不會凍住

> 2026-12-30。main 由 work/stickers-1229 快轉併入（cad6c3c）。上傳 run 52595099022 成功，手錶 app 有包進去；Apple 處理結果還沒看到。凍住的原因沒抓到，多米 2026-12-30 知道，選擇先出 28。

- 全部測試 run 52496110096（a1402f0，Intel）：手錶、規則、新館、記帳綠。水族館紅 testMoveBudget，「其他」撞 4 小時上限、WhatIfTests 三條沒輪到；補跑 52549774539 這幾條都過了。
- 沒解的：分析頁切看法（一句話、還能花、月曆、圓餅）偶爾整個 app 凍住超過一分鐘。AnalysisModesTests/testFourModes 16 次凍 3 次（切到圓餅 2 次、切到月曆 1 次）。12/28 同機器同程式是過的。這個分支沒動分析頁，27 應該也有。
- 診斷分支 work/diag-pie-1230（不併）：第一輪 52558799206 凍 1 次但抓堆疊的腳本壞了；第二輪 52567394440 八次全過；第三輪 52575999898 用 testToggleModes 連切 480 下沒凍。所以沒有凍住當下的堆疊。
- 線索（推測，沒證實）：三次凍住都在 testFourModes，它每一步先截圖再切；連切那條不截圖，就沒凍。可能是模擬器截圖加上分段選擇器的動畫，不是 app。要再查就讓 testFourModes 跑多一點次、抓堆疊。

下一步
1. 等多米真機回饋，清單在 docs/TESTFLIGHT_CHECKLIST.md 的 28 那節。真機也會凍就照上面的線索查，正式上架前要修好；不會凍就刪掉診斷分支。
2. 下一版 29 出版先問。

---

# Handoff: 28 版的內容備好了（新 logo「存錢筒」、新貼紙、立體館外觀、送魚立體魚），等多米真機看 27、說要不要出 28

> 2026-12-29 下午。分支 work/stickers-1229，已 push，沒併 main、沒出版。副本在 D:\claude-tmp\baicai-ui-replan-1225。

- logo 又換了：整張就是存錢筒，多米 2026-12-29 給 full 和 solid 兩版叫我選，選 solid。淺色、深色、著色、手錶（魚往內收）、設定頁小圖都換了，重出跑 E:\白菜記帳\.icon\09-存錢筒\ship.py。貼紙的魚剪影一樣，不用重畫。這次只換圖，沒跑雲端。
- 館外觀圖（開場卡、開館布置）改成立體的：多米 2026-12-29 說手畫的很醜，要用 3D 模型。用館裡同一盒零件搭、拍成圖，0 到 6 樣各有白天晚上，共 14 張（Museum-building-0 到 6）。手畫的程式刪了。改樣子改 design/aquarium/museum-app/tools/building.js，在 E:\白菜記帳 的同一個資料夾跑 building-shoot.mjs（草稿的其他檔只在那裡），再縮成 1020×552 的 jpg。截圖在 design/stickers-1229/立體館外觀-app截圖.png，run 52474875327 指定 4 條全過。
- 存到了的送魚小卡從像素魚換成立體魚（MuseumFishImage，128 點），小卡高度 320 改 352。
- 指定的 7 條全過（run 52465994353，Intel），截圖看過：成就頁新貼紙淺色深色、開場卡、星等、送魚小卡淺色深色大字都沒破。總覽在 E:\白菜記帳\design\stickers-1229\app截圖-1 到 3.png。

沒驗的
- 真機全部。這個分支的全部測試、手錶編譯沒跑，出版前跑一次。

下一步從哪繼續
1. 等多米對 27 的真機回饋。清單在 docs/TESTFLIGHT_CHECKLIST.md。
2. 他說出 28：先跑全部測試，綠了併 main 出版。出版先問。
3. 沒改：只裝一樣時館的明暗幾乎看不出差別，等真機看過再調。

---

# Handoff: 成就貼紙換成新 logo 的魚，等多米看；TestFlight 27 等他真機

> 2026-12-29。分支 work/stickers-1229（從 main a6223fd 開），已 push，沒併 main、沒出版。副本在 D:\claude-tmp\baicai-ui-replan-1225。

- 多米 2026-12-29 看樣張選乙：畫面照舊，只換成新 logo 的魚。25 張連灰色版都重出，放進 app 的 Achievements。小豬公沒有魚，沒動；瓶中信只往右挪一點，原本貼邊。
- 深色底上的魚用金色（年票、滿月、月月報到、潛到海底），其他用深藍綠。
- 重排的五張：熟客改擺尾巴加對話泡泡，老主顧改魚在愛心前面，一片海改跳出水面，一塊錢改金幣接魚尾巴，存到了改趴在金幣上。
- 腳本 design/stickers/（魚在 lib.py 的 fish()）。各跑一次 base、days、records、setup_plan.py，出到 final/，再複製進 app。一覽圖在 E:\白菜記帳\design\stickers-1229\定稿一覽.png。
- 只換 png。app 裡的成就頁截圖已看過，見上一節。

下一步從哪繼續
1. 貼紙跟下一版 28 一起出，出版先問。出版前全測時看成就頁截圖。
2. 等多米對 27 的真機回饋，看下一節。

---

# Handoff: 「新開始」已併 main，TestFlight 0.2.0（27）已上傳，等多米真機

> 2026-12-29。main 由 work/fresh-start-1228 快轉併入（程式 9f19ad1）。多米 2026-12-29 說「全測後出版」。副本在 D:\claude-tmp\baicai-ui-replan-1225。

- 內容：開館布置取代欠款、空的缸、備註欄有自己的框、logo「金色的水」。細節看下一節。
- 全部測試 run 52402779303（Intel）：手錶、水族館、新館、其他全綠；記帳只紅 testHoldBackspace，是機器關不掉 app，單獨補跑 52440135348 過了。
- 上傳 run 52448110024 成功，手錶 app 有包進去。版號還是 0.2.0，所以不會跳「有什麼新東西」。
- 沒驗的：真機全部。清單在 docs/TESTFLIGHT_CHECKLIST.md「新開始、備註欄、新 logo」。

等多米決定
- 貼紙已定，看上一節。

下一步從哪繼續
1. 等多米真機回饋。下一版 28 出版先問。
2. 看到但沒改：深色時開場卡的館外觀圖還是淺色底；只裝一樣時館的明暗幾乎看不出差別。

---

# Handoff: 「新開始」、備註欄、新 logo 都編過看過，等多米決定貼紙和出版

> 2026-12-29 早上。分支 work/fresh-start-1228（從 main 14f0679 開），已 push，沒併 main、沒出版。副本在 D:\claude-tmp\baicai-ui-replan-1225。

## 做完的
- 備註欄：備註有自己的框（48 高），材料和喊價的提示縮成小字放到「分類」標題旁邊，黃色色帶拿掉。
- 記一筆畫到 Claude Design：https://claude.ai/artifact/2WbV9w5pDVytcPkb8tQvD6 （改之前、改好的三種狀態）。是照程式畫的，不是截圖。
- 「新開始」甲案（多米 2026-12-29 選的），規劃在 docs/新開始-規劃-2026-12-28.md：
  - 規則：MuseumTakeover.setup／installPiece，沒有每週一期，門票夠就能裝。存檔欄位 paid 沿用，不用遷移。
  - 字：欠款改開館布置，修缸改布置，壞掉的缸改空的缸，裝修改加碼布置，信改成「你的水族館，今天開始」。WhatsNew 0.3.0 也換了。
  - 畫面：館外觀圖改成淺色加虛線框；玻璃裂痕從 shader 拿掉；館的起始亮度 0.55 調到 0.76（晚上 0.74 到 0.82），起始彩度 0.5 到 0.8。這幾個數字是我定的。
- 規則測試（Linux）全過：run 52337725346。

- logo 定案「金色的水」（多米 2026-12-29 選「改 2」），淺色、深色、著色、手錶、設定頁小圖都換進 app。重出跑 E:\白菜記帳\.icon\08-金色的水\ship.py。

## 驗到哪（都在 Intel 機器，macos-15-intel）
- run 52367823486：編不過，EntryParts.swift 的 bidLine 漏接 hint.amount，507e3e7 修好。
- run 52372504328（507e3e7）：指定的 36 條過 34 條。紅的兩條是測試還在找舊字（可以修了、夠修一個缸），9f19ad1 改掉，MuseumFlowTests、MuseumLooksTests 同樣的舊字一起改。
- run 52386045245（9f19ad1）：6 條全過，含上面那兩條和開場卡、開館布置的截圖。
- 截圖看過：記一筆、開場卡、舊玩家說明、開館布置、加碼布置、館 700 到 706，淺色深色大字都沒有字被切。空缸是乾淨的玻璃框。放在 D:\claude-tmp\ci-logs\fresh-編號\named。

## 還沒驗的
- 真機、手錶 app 這版沒編、全部測試沒跑（出版前跑一次）。MuseumFlowTests 改過字以後沒跑過。
- 看到但沒改：深色時開場卡的館外觀圖還是淺色底；只裝一樣時館的明暗幾乎看不出差別。

## 等多米決定
- 成就貼紙要不要跟著新 logo 換。
- 要不要併 main、出 TestFlight 27。

## 下一步從哪繼續
1. 多米說出版：先跑一次全部測試（`gh workflow run ci.yml --ref work/fresh-start-1228 -f runner=macos-15-intel`，含手錶），綠了併 main 出 27。
2. 多米說貼紙要換：先畫一兩張樣張給他選，選定才全做。

---

# Handoff: 接手水族館已併 main，TestFlight 0.2.0（26）已上傳，等多米真機

> 2026-12-28。main 在 b601920（work/takeover-1227 快轉併入）。多米 2026-12-28 說「測試全綠後併 main 出 26」。副本在 D:\claude-tmp\baicai-ui-replan-1225。

這一版有什麼
- 接手快倒閉的水族館：開場信、修缸、每週還款（600 張分 6 期）、1 到 5 星、還完後三項裝修、專精稱號、3 換 1 換材料、館隨還款變亮、壞缸。鄰缸加減拿掉。
- 記一筆的分類改回一排四格、一頁兩排的格子。
- 查某一天在 iOS 26.5 一打開就當掉的修正（月曆格子不用 LazyVGrid）。

驗到哪
- 第 5 輪 52218284526（b601920，Intel 機器、Xcode 26.3）：Linux、手錶、記帳、水族館、新館、其他六組都實際跑過，全綠。
- 上一輪紅的 BudgetTests.testOverBudgetThenCategoryBudgets 是測試自己捲過頭，把分類預算那一列捲到標題列底下按不到。lift 改成只拖算好的距離（BudgetTests.swift:104），app 沒改。
- TestFlight run 52246921270 成功，build 26。
- 併 main 後自動開的那輪 52246923601（arm）當時還在跑，沒等它。

沒驗的
- 最後的程式沒有在 arm 的 Xcode 26.6／iOS 26.5 上整輪跑過。
- 真機全部沒看：開場信、舊玩家說明、還款那 0.8 秒補間、明暗六階、裂痕、修缸、換材料、記一筆格子好不好點、查某一天不再當。
- 後三館（洄游、夜行、深海）的節奏沒模擬過。

要知道的
- 更新說明掛在 0.3.0，版號還是 0.2.0，所以 26 不會跳「有什麼新東西」；舊玩家進館仍會看到改版說明。
- 替產品定的主意看 docs/接手水族館-實作計畫-2026-12-27.md 第七段。
- 下面那一節是併 main 前的驗證過程，留著備查。

---

# Handoff: 接手水族館畫面三包編得過、接手相關的畫面測試都綠；整輪還沒有一次全綠

> 2026-12-27 晚。分支 work/takeover-1227，程式最新 c485d40（之後只有交接檔），已 push，沒併 main、沒出 TestFlight。副本在 D:\claude-tmp\baicai-ui-replan-1225。

做了什麼
- 規則核心、畫面三包（信、欠款、星等、裝修、修缸、換材料、壞缸與明暗）在蘋果機器上第一次就編過，沒有編譯錯。
- 查某一天在 iOS 26.5 一打開就當掉（清單重排到系統喊停）。CI 機器 12/27 換成 Xcode 26.6、iOS 26.5 模擬器才出現，基底分支 work/entry-grid-1227 同一天也紅在這裡，main 上的 TestFlight 25 應該一樣。月曆格子 MonthGrid 從 LazyVGrid 改成一次排好，之後不再當。真機沒驗。
- 示範狀態 mid、veteran 手上補到 60 張門票（MuseumDemo.arrange）。原本還了四期剩 0 張，「可以修了」的缸位出不來，兩條測試紅。規則數值沒動。
- 每週喊價測試的等待改成自己每半秒看一次。兩輪各紅一條不同的，錄影裡畫面是對的。
- ci.yml 兩處：模擬器有 iPhone Air 就固定用它（機器換新版後第一台變成寬 390 的 iPhone 17e）；手動觸發多一個 tests 欄位，只開一台機器跑填的那幾條，例如 `gh workflow run ci.yml --ref 分支 -f tests="MuseumTakeoverUITests,MuseumFlowTests/testOpenThirdHall"`。畫面測試怎麼分搬到 plan 這個工作裡。

驗到哪
- 第 1 輪 52072786834（0b25c0d）：只排到記帳一份，編譯過，紅兩條（查某一天當掉、喊價一條）。
- 第 2 輪 52089703177（24eceb8）：水族館全綠；新館 86 條紅 2 條（mid 沒門票）；記帳 51 條紅 1 條（喊價）；其他和手錶排不到機器被 GitHub 取消。
- 指定測試 52106502883（0932e29）：MuseumTakeoverUITests 7 條、MuseumGlowUITests 4 條、MuseumSwapUITests 2 條、新館原本紅的 2 條都過。EntryRedesignTests.testAddFromDayLookup 不當了，但那次模擬器剛開機很慢，數字鍵沒按進去，紅在後面。
- 第 3 輪 52110650889（c28e424）：新館 86 條全綠，手錶 app 編過。其餘三份補跑兩次都排不到機器（arm 的 macos-26 整晚沒機器）。
- 記一筆頁數圓點往下挪（c485d40，Theme.Part.dotsGap 20）。截圖上第二排的字到圓點約 15 點，數字鍵和日期列都在畫面裡。
- 指定測試 52143600340（Intel）：EntryMaterialTests、EntryRedesignTests（含 testAddFromDayLookup）、WeeklyBidUITests 共 30 條全過。
- 第 4 輪 52153983217（c485d40，`-f runner=macos-15-intel`，Intel 上是 Xcode 26.3）：手錶、記帳、水族館、新館都綠（記帳和新館第一次是機器自己掛掉，補跑才綠）。
- 還紅一條：「其他」125 條裡的 BudgetTests.testOverBudgetThenCategoryBudgets（BudgetTests.swift:203），整份跑兩次都紅在同一行：往上捲之後分類預算那一列一直按不到，三次都沒點下去。單獨跑 BudgetTests（52191260536，Intel）是綠的；基底分支 12/27 在 arm 上這條也是綠的。這個分支沒動預算和分析頁。還沒查出原因。

沒驗的
- 上面那一條為什麼整份跑才紅。接手的人先看 D:\claude-tmp\ci-logs\frames\budget_pair.png（左邊是點之前的截圖，右邊是失敗時的畫面），再決定改測試的 lift 還是畫面。之後用 `gh workflow run ci.yml --ref work/takeover-1227 -f runner=macos-15-intel -f tests="BudgetTests"` 驗，整份再跑一次要三小時。
- 最後的程式（c485d40）沒有在 arm 的 Xcode 26.6／iOS 26.5 上整輪跑過；查某一天不再當掉是在第 2、3 輪的 arm 上驗的。
- 真機全部沒看：明暗六階的手感、裂痕、還款那 0.8 秒補間。
- arm 機器排超過一兩個小時會被取消（cancelled、0 步驟），用 `gh run rerun 編號 --failed` 補跑。Intel 比較排得到，但一條測試要兩三倍時間，偶爾機器自己掛掉。
- 已經跑了 4 輪全部（上限 6 輪）。

截圖
- 看過的十二張放在 E:\白菜記帳\design\takeover-proto-1227\screens\（沒進版控）。信、舊玩家說明、星等與欠款、裝修、壞缸淺色深色、還款前後、修缸、換材料、開館卡都沒有字被切或看不見的地方。
- 記一筆分類是一排四格、一頁兩排，圓點挪過以後不擠了（第 12 張已換新的）。

替產品定的主意
- 看 docs/接手水族館-實作計畫-2026-12-27.md 第七段「自己拿的主意」。這次多的只有上面那一條：示範狀態補 60 張門票。

等多米決定
- 查某一天當掉的修正要不要先單獨併 main 出一版（現在的 TestFlight 25 在 iOS 26.5 上可能一點就當）。

---

# Handoff: 水族館新玩法（晚上放飼料，隔天早上看誰來）接進 app，雲端全綠；等多米決定併 main 與出版

> 2026-12-22 晚。分支 work/aquarium-night-1222（從 work/shared-ledger-1222 的 ae84094 開，所以連帶有共用帳本，功能關著）。已 push，沒併 main、沒出 TestFlight。CI run 51072559725（5ad5b6d）全綠，畫面測試 131 個全過，截圖看過。

- 多米選 A 案，網頁試玩版（design/aquarium/play/，規則在 rules.js）玩過說好玩，叫做進 app。研究在 docs/水族館玩法研究-GamRef-2026-12-22.md。
- 玩法：有記帳的那天晚上自動有飼料（今天沒花錢按一下也算），預設放水最多的缸，可以換。隔天來一種條件符合的魚，沒有抽籤；每晚補一條圖鑑線索；來 5 次住下來。
- 規則：FinanceCore 的 AquariumNight.swift、AquariumCatalog.swift（21 種的條件，要調改這裡）。app 端 LedgerModel+AquariumNight.swift、NightCard.swift、NightRevealSheet.swift、FishDexView／Parts、Words+AquariumNight.swift。
- 換日一定先 settle 昨晚、再 feed 今天（tickAquarium）。造景現在影響誰會來，買的時候選缸、之後可以換。
- 水位翻過來：水是還剩的錢。舊玩家看一次說明（WaterNote，看 feedEarned > 0）。小標改成「水淺了」「退潮了」。
- 拿掉：孵化、飼料份數、每月訪客、訪客簿。舊存檔遇到過、孵出來、留下來的都算來過一次，孵出來的照樣住著。
- 記帳小魚 67 種移到自己一頁（圖鑑第一列點進去）。
- 我自己定的，多米沒看過：大造景可代替小造景、沒有那組分類的缸就免掉那條、沒訂預算當作水剩 30%、5 次住下來。
- 看截圖後又改：淺水的魚左右排開（TankView 的 shallowSpots）、缸內頁佈景畫在魚後面、深色魚影用 Theme.fishShadow、地圖魚影放水裡、捲到深海標題不變白字。
- ci.yml 多一個 Linux 工作：FinanceCore 測試與語法檢查，幾分鐘就有結果，但抓不到 app 本體的型別錯。蘋果機器排不到會顯示 failure、steps=0，重跑就好。
- 併 main 可以快轉；會連帶魚照金額、共用帳本（開關關著）。只想先出水族館要另外拆。
- 截圖：245–254、268、269（新），220–244、255–291（改過）。併 main、出 TestFlight 先問多米。
- 提交方式：同資料夾有別的會話，用暫存 index 寫這個分支，沒有切 HEAD；工作資料夾看起來會有一堆未提交，內容都在這個分支上。

---

# Handoff: 共用帳本第一、二段程式寫完，雲端測過；等多米開 Apple 後台

> 2026-12-22 傍晚。分支 work/shared-ledger-1222（從 work/fish-amount-1222 開，含魚照金額那兩筆），已 push，沒併 main、沒出 TestFlight。CI run 51020091372（5da3b79）：編譯過、FinanceCore 測試過、共用帳本畫面測試 3 個全過、截圖 300–303 看過。整輪標紅只因 AquariumFeelTests.testFishSwimsInAndAway 第 96 行，錄影裡畫面是對的（飲食缸有滿出來的記號），同樣資料的 testTanksInDark 有過，判斷是模擬器太慢讀不到字；沒重跑，看 work/aquarium-night-1222 那輪會不會再紅。

- 功能是關著的：ios/project.yml 的 `BaicaiCloudSharing: false`。沒有 iCloud 權限時碰 CKContainer 會當掉，所以關著時完全不碰。打開要改什麼寫在 docs/共用帳本-Apple後台步驟.md 第五節。
- 規則：FinanceCore 的 SharedItem.swift、SharedLedgerState.swift（跟雲端底稿比差異；晚改的算數；只有一邊改過的欄位不會被蓋掉）。測試 SharedLedgerTests（兩支假手機加假雲端）。
- 同步進度存在同一個 SwiftData（StoredSharedRow、StoredSharedInfo），一定要跟帳一次存。
- iCloud：Features/Shared/SharedCloud.swift（兩個 CKSyncEngine）；中間人 SharedLedgers.swift；邀請連結 SharedInvite.swift（AppDelegate、SceneDelegate）。
- 邀請改用蘋果內建畫面指定對方（公開連結不能單獨移出一個人）。跟原規劃的「丟 LINE 誰點誰加入」不同，已寫進規劃並跟多米說過。
- 固定支出自動記的編號改成固定算出；成就、水族館、圖鑑只算自己記的（model.myTransactions）。
- 畫面測試 SharedLedgerUITests（-sharedDemo 假資料），截圖 300 到 303。
- 還沒確定：正式環境可能缺 `cloudkit.share` 這種資料，要出一版邀請一次才知道（同一份文件第三節）。真的 iCloud 同步完全沒跑過。
- 下一步：多米做完後台再打開開關。打開時 docs/PRIVACY_POLICY.md 也要改。

---

# Handoff: 魚照金額畫大小、卡片拿掉還能花，等 CI；共用帳本規劃寫好等多米點頭

> 2026-12-22。分支 work/fish-amount-1222（從 main 125210a 開，已 push，沒併 main、沒出 TestFlight）。CI run 51014770514。

- 缸內頁上面卡片只剩預算、已經花（超出時才多一格）；還能花只寫在缸裡，空的那截不到 72 點高就改成缸頂一小條。
- 記帳小魚的大小改看那一筆的金額：不到 200 小、200 中、1,000 大、5,000 特大（1／1.5／2／2.5 倍，地圖上限 1.5），規則在 SmallFishGrowth.swift。取代原本「同類記越多越大」，圖鑑那一行改寫「記過 N 筆」。
- 新測試 testFishSizeFollowsAmount，截圖 291；另看 276、279、280、287、288、290。
- 共用帳本：docs/共用帳本規劃-2026-12-22.md，走 iCloud（2026-11-26 已定）。多米點頭後從第一段（同步規則）做起；第二段前他要在 Apple 後台開 iCloud。

---

# Handoff: 水族館像素版併進 main，TestFlight 0.2.0（17）已上傳，等多米真機

> 2026-12-22 深夜。main 在 4763e94（work/aquarium-pixel-1222 快轉併入，含 work/menu-entry-1222）。TestFlight run 50991285957 成功；15、16 兩次是 GitHub 的 macOS 機器排不到被取消，沒跑到。真機清單在 docs/TESTFLIGHT_CHECKLIST.md 的「水族館像素版」。

- CI 綠的範圍（b18fd90）：67 種記帳小魚一對一、小魚圖鑑、點魚資訊卡、魚會長大（同類 10 筆中、30 筆大）、稀有色（二十分之一，畫面測試要帶 -rareFish 才有）、首頁小魚缸換像素魚、缸內頁佈景與泡泡、水位以上寫「還能花」。
- 之後多一筆沒驗過：缸內頁礁石從 3 倍縮成 2 倍、往左移（TankInsideScenery.swift），原本佔半個缸寬、會擋魚。
- 截圖在 .uiux/水族館CI截圖-1222/（255、276、277、286–290 已傳給多米）。
- CI 時限改 150 分鐘（一輪測試約 75 分鐘以上）。testPeekAndInside 上上輪失敗一次、這輪過，當成偶發；openPeek 裡留著失敗時拍「除錯-點…缸沒升起小卡」的截圖。
- 等多米回：其餘「更有趣」提案（月結放生留紀念、日夜、漂流瓶、超支魚翻肚等）、自編魚名要不要換真魚名、偏弱的魚（7、115、136、132、120）要不要換種。
- 已知待補：買的造景擺進缸與地圖、訪客游進海、月結放生動畫；海葵／海星／寄居蟹不該游；擺尾只有單邊；從小卡調缸不預選那缸。

---

# Handoff: 水族館地圖頁 CI 綠；67 種小魚、小魚圖鑑、點魚反應已推，等 CI

> 產出時間：2026-12-22 07:30｜分支 work/aquarium-pixel-1222（2db4a57，已 push，沒併 main、沒出 TestFlight）

- CI run 50914559259（到 683c2a6：像素魚＋地圖頁 A）**全綠**，截圖 221、222、276 看過並傳給多米：海面小船燈塔、兩欄錯開的缸、固定缸礁石、深海都正常。缸內頁水位低時上半一大片空白，偏空。
- 之後多米追加（都已提交 push，**還沒編譯過**，CI run 50928974776 在跑）：
  - 每個支出分類一種記帳小魚，共 67 種（75155bc）：圖 `Fish-Small-<分類編號>`／`FishSheet-Small-<編號>`，腳本 `design/aquarium/make_small_fish.py`，魚名 `small_fish_species.json`，總覽 `small_fish_contact_1~3.png`。`AquariumArtMode.species(of:)` 挑圖；「這個月」那缸用 `model.monthSchool` 混養。
  - 67 種進圖鑑＋第一次記某類跳小卡（`SmallFishDex.swift`、`SmallFishViews.swift`、`Words+AquariumSmallFish.swift`，截圖 283–286）。
  - 缸內頁點魚轉一圈、缸下出資訊卡（`TankFishTap.swift`、`TankFishCard.swift`、`Words+AquariumTank.swift`、`LedgerModel.tankEntries(of:)`，截圖 279、280）。
- 下一步：看 50928974776，紅的修；看截圖 276–286。子代理列的風險在各自回報裡（VoiceOver 環境值、`tankInside` id 改成容器後測試找不找得到、小卡高度 360、示範資料第 0 條魚的假設）。
- 我提給多米「怎麼更有趣」的點子（還沒做、等他挑）：魚會長大、稀有色、月結放生加留一條紀念（最推這三個）；另有缸的狀態寫在魚身上、日夜、連續記帳漂流瓶、魚之間互動、超支魚翻肚。
- 多米還沒回的：67 種裡弱的幾種要不要重畫、自編魚名要不要換真魚名、年底飼料用不完。

---

# Handoff: 水族館第二段（地圖頁 A）寫完在本機，等第一段 CI 出來再推

> 產出時間：2026-12-22 07:10｜分支 work/aquarium-pixel-1222（從 work/menu-entry-1222 開）

- work/menu-entry-1222：CI run 50896130170 全綠，截圖看過（設定頁「記帳」只剩帳本、選單四項都在、存錢寫「還沒開始」）。沒併 main、沒出 TestFlight。
- 第一段（像素魚，a5dc831 已 push）：CI run 50900175709 最後看是 in_progress（編譯過了、畫面測試在跑），結果還沒看、截圖還沒看。
- 第二段（4e58de4，**只在本機、還沒 push、沒編譯過**）：`AquariumMapView.swift`、`AquariumMapParts.swift`、`TankPeekCard.swift`（點缸小卡，sheet 高 220）、`TankInsideView.swift`（缸內頁，新做的）、`Words+AquariumMap.swift`；`AquariumView.page` 換成地圖；`AquariumParts` 拿掉 TankCard／FixedTankCard／DeepTankCard 等；Theme 加 7 個 map 顏色；地圖素材 10 張 Map-*（`design/aquarium/make_map_assets.py`、總覽 `map_assets_contact.png`，海水 #6CCBDC、沙 #F1DCA6）。
- 第二段下一步：第一段 CI 出來後 push、`gh workflow run ci.yml --ref work/aquarium-pixel-1222`，看截圖 220–234、265、273–278。子代理自己列的風險：`.navigationDestination(item:)` 掛在被推進來的頁、缸內頁 scaleEffect 放大像素、海面海浪對齊、小卡高度 220 含不含安全區、測試 `openPeek` 可能要多捲。
- 第二段沒做：點魚跳出那一筆、金額大的魚大一號、從小卡調缸不會預選那一缸、Map-Bubble 沒用、地圖的清單式 VoiceOver。
- 第三段還沒動。出 TestFlight、併 main 都要先問多米。

---

# Handoff: 水族館改像素＋地圖，多米選 A；第一段（像素魚）做到一半

> 產出時間：2026-12-22 05:30｜分支 work/aquarium-pixel-1222（從 work/menu-entry-1222 開，還沒 push）

## 現在在哪

- 多米 2026-12-22 看畫布 https://claude.ai/artifact/6AJTUXTS4Lp548Rkj3Q87u 後選 **A 往下潛的海**。魚用程式算 24 方向、卡片清單版不留，這兩題他沒回，我照推薦走，回報時要講。
- 三段：1 像素魚＋缸內會游會掉頭；2 地圖頁 A；3 造景／訪客／月結動畫／首頁小魚缸。每段出 TestFlight 前先問。
- 第一段 Swift 已提交：`Features/Aquarium/PixelSprite.swift`（切轉身圖、SwimPose 算位置和朝向）、`TankView.swift`（有 FishSheet-Small 就整缸用像素魚，沒有就退回色塊）、圖一律 `.interpolation(.none)`、tankResident／tankDecor 改 32。**沒編譯過**，要等 CI。
- 第一段素材：子代理在做 `design/aquarium/make_assets.py`，輸出到 `ios/AIFinance/Resources/Assets.xcassets/Aquarium/`（52 個 imageset：Fish-代號、FishSheet-代號 768x64 兩列各 24 格、Visitor-*、VisitorSheet-*、Fish-Small、FishSheet-Small 384x32、Decor-G01~08），總覽圖 `design/aquarium/assets_contact.png`。回來後要自己看總覽圖、提交、push、`gh workflow run ci.yml --ref work/aquarium-pixel-1222`，看截圖 265–274。
- work/menu-entry-1222（選單／設定去重複、每次回來彈記一筆）的 CI run 50896130170 還沒看結果；第一次 50892973830 是排不到 macOS 機器被取消。
- 還沒做：固定缸卡、深海卡、訪客卡、首頁小魚缸條裡的魚還是靜止圖（有圖會自動換成像素圖但不會游）；海葵、海星這種不該游的還沒分開處理。

---

# Handoff: 選單／設定不重複、每次回來彈記一筆做完等 CI；水族館改地圖佈局與像素畫風等多米選

> 產出時間：2026-12-22 04:40｜分支 work/menu-entry-1222（從 main 1151847 開，已 push，沒併 main、沒出 TestFlight）

## 2026-12-22 這次

- 多米真機看 0.2.0（14）後五點回饋。
- 做完（0254ba2）：設定頁「記帳」區只留帳本，常用分類、固定支出、存錢、成就只從左上選單進（存錢右邊的小字搬到選單）；退到背景再回來一律彈記一筆（原本要離開 5 分鐘）。畫面測試改從選單進這四頁。CI run 50892973830（workflow_dispatch）結果還沒看。
- 自己定的、要回報：重複的四項留選單、拿掉設定頁的；「每次打開」解讀成每次從背景回來（拉通知中心不算，已有別的視窗開著不打斷）。
- 規劃：docs/水族館地圖佈局規劃-2026-12-22.md（遊戲化做到哪、GamRef 參考、地圖 A/B/C、像素畫風、分三段）。像素魚試作 design/aquarium/make_fish.py（照 E:\青蛙擺盪\tools\make_frog.py 的橢球算 24 方向），成品 fish_proto_x6.png，外形還粗。
- 等多米選：地圖排法（推 A 往下潛的海）、魚用程式算 24 方向、卡片清單版留不留。選完才動 app 裡的水族館。

---

（以下是 2026-12-20 的交接）

# Handoff: 白菜水族館併進 main，TestFlight 0.2.0（14）已上傳，等多米真機

> 產出時間：2026-12-20 22:50｜main（work/aquarium 已快轉併進去，02e6bb4；分支從 work/update-notice 4551664 開出）
> 之前各段的紀錄（更新提示模組、手感層、支援對話、等多米真機的清單）在 .vibe/handoff/archive/HANDOFF-2026-12-20-1148-水族館前.md

## 這次完成了什麼

- 純邏輯（b1fec2c、98bc1b7）、第一段 App 端（b284e0d）：已 push，CI 50574543208 全綠，對帳截圖 210–219 看過，沒問題。
- 第二、三段 App 端：CI 50581813619（e8871da）第一次編譯就過，單元測試 277 條全過，畫面測試只掛月結一條（測試點到蓋在上面的「記一筆」，App 沒壞）。截圖 218–274 看過，淺色、深色、大字都沒破版。
- 之後修在 bf1d700：孵出來的魚和小魚不再疊在一起、還沒孵的魚色塊不透出來、孔雀魚尾巴、並排兩張缸卡一樣高、測試捲動避開底部的鈕。CI 50590586874：水族館的測試和月結全過，截圖 265–267、235、236、245、273 看過沒問題；紅的是兩條記帳舊測試。
- 那兩條的原因：`testContinuousEntry` 是雲端機器卡住；`testCustomCategorySurvivesRelaunchAndDelete` 是被前一條留下的「連續記帳 ✓」連累。0f15377 修了：`-wipeStore` 也重設設定、`disappears` 等待 10 → 30 秒、CI log 印 600 行（以前切到 150 行，前面的失敗會看不到，要查就看截圖包裡的 build.log）。
- README 補了對帳和水族館；`design/contrast.py` 補了水族館的顏色，全過。
- 測試用示範資料「玩了一個多月」：FinanceCore `AquariumDemo.swift`，啟動參數 `-aquariumPlayed`，畫面測試 `AquariumPlayedTests.swift`（截圖 265–274）。

## 關鍵決策（不用再爭論）

- 多米選：MVP 全做分三段、魚和缸先用程式畫（Assets 放 `Fish-代號`、`Decor-代號`、`Visitor-種類` 就換上）、加造景。
- 第二、三段合成一輪 CI 跑。
- 提交指定檔名，不准 commit -a。下次併 main、出 TestFlight 一樣先問多米。不用 worktree。
- 子代理用 Agent 重開，不要用 SendMessage 叫醒 Fable 那幾個（會綁在原本的模型，額度到 12/26 14:00 才回來）。
- 自己定的，多米沒說、回報時要列：一本帳一個餘額；調缸真的改預算、下個月沿用、來源缸至少留 100；水族館是選單裡的一頁；飼料從開始那天起算；水族館進度讀不出來當成還沒開始，不擋記帳；D12 飛魚改成「回頭補記過 3 筆以前的帳」；河豚要那個月至少對過一次帳才留下；造景 8 種和價錢；小魚缸沒訂預算時不出現；大字時小魚缸一排兩缸。

## 下個會話最重要的檔案

- `C:\Users\fcharlie\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\side-session-notes\local_66123341-006c-46c8-a83b-28ceae6366f5\aquarium-spec.md`：整份規格和子代理守則（repo 外面）
- `docs/handoff/HANDOFF.md`（驗收清單、回報格式）、`docs/handoff/gamified-changes.md`
- `ios/AIFinance/Features/Aquarium/`、`ios/AIFinance/Data/LedgerModel+Aquarium*.swift`

## 下一步從哪繼續

1. TestFlight 0.2.0（14）run 50638527222 上傳成功（2026-12-20 22:44），含水族館、對帳、更新提示模組、手感層。等多米真機回饋，清單在 docs/TESTFLIGHT_CHECKLIST.md 的「對帳和水族館」。
2. 等他決定：年底用不完的飼料要不要調（一般剩 421 份）。
3. 還沒做：錄一段影片給多米看。送審前要改「不連網路」的字：README 第 5 行、docs/上架指南.md 第 235 行附近、隱私權政策。

## 剩下的工作

- [x] A：水族館頁那包
- [x] B：接線
- [x] C：看第一段的 CI 50574543208｜紅的修掉，截圖 210–219 看過，抓模擬表｜無
- [x] D：整包 CI 全綠（50597832285）
- [x] E：README 補好
- [x] F：回報多米

## 一年模擬（CI 50574543208 的 log，回報要附）

每格：累計飼料／累計珍珠／遇到／孵了／開缸／造景

| 誰 | 第 1 週 | 第 1 個月 | 第 3 個月 | 第 6 個月 | 第 12 個月 |
|---|---|---|---|---|---|
| 一般（每週記 5 天、每週對帳） | 15／5／2／2／0／0 | 66／20／5／4／0／0 | 198／85／11／11／2／1 | 384／170／16／16／2／5 | 801／360／18／18／2／8 |
| 懶人（每週記 2 天、每月對帳） | 6／0／1／1／0／0 | 27／5／4／3／0／0 | 78／25／5／4／0／0 | 156／60／8／8／1／2 | 294／120／10／10／1／4 |
| 認真（每天記） | 21／5／3／2／0／0 | 93／20／6／5／0／0 | 270／85／11／11／2／1 | 543／180／16／16／2／5 | 1095／370／18／18／2／8 |

- 每筆花十倍、每天記三倍筆數：飼料和珍珠跟「一般」一模一樣。
- 年底剩下的飼料：一般 421、懶人 129、認真 715。飼料只有孵魚用得到，18 種孵完就沒地方花，要不要調由多米決定。

## 沒把握、看 CI 和截圖時先注意

- `LedgerModel.swift` 已 693 行（lint 上限 700），新東西放 extension 檔。
- 魚從缸底 40 點游上來，清單的列可能切掉最下面一段；清單往下捲時看不到魚游進來。
- 魚游動（`repeatForever`）和 `Slider` 第一次用；游動在畫面測試關掉，要看真機。調缸的滑桿和 `Menu` 兩步測試在 CI 可能不穩。
- 水族館頁沒有月結卡也沒有訪客卡時，中間會多一格間距。
- 系統音 1104（保險箱「咔」）要真機聽。
- `AquariumMonthTests` 寫死 12 月訪客是河豚、居住 9,000，是手算的。
