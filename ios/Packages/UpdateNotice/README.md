# 更新提示（UpdateNotice）

App Store 上有新版本時，app 裡升起一張可以關掉的小視窗，按「前往 App Store」開 App Store 的頁面。更新完第一次打開，顯示「新功能」頁。設定頁有一個「產品更新」開關，關掉就不查、不提醒。

這個資料夾是一個 Swift 套件，自成一包，不用 app 自己的型別。bundle id、國家、存檔鍵的前綴、顏色、字型都由外面傳進來，所以可以整個資料夾複製到別款 app。

## 每次發版要改哪裡

1. `ios/project.yml` 的 `MARKETING_VERSION` 改成新版本號。
2. `ios/AIFinance/App/WhatsNew.swift` 加一段這一版的新功能，版本號要跟上一步一樣，內容寫幾條短句。這一版不想跳「新功能」頁就不要加。

套件裡的檔案發版時都不用動。

## 行為

- **什麼時候查**：主畫面出來時在背景查，回到前景時今天還沒查過也會查。一天最多連出去一次，成功失敗都算。逾時 10 秒。
- **查什麼**：`https://itunes.apple.com/lookup?bundleId=<bundle id>&country=<國家>`。只送 bundle id 和國家，沒有使用者的資料。
- **查不到**：沒網路、逾時、回應看不懂、app 還沒上架（`resultCount` 是 0），都什麼都不顯示，今天也不再試。
- **版本比較**：用「.」切開，每段當整數比，缺的段當 0。1.10 大於 1.9，1.2 等於 1.2.0。有一段不是數字就不提示。
- **同一版只提示一次**：視窗升起來那一刻記下這一版提示過了，之後按更新或關掉都不再跳。出了更新的版本才再跳一次。
- **查到了但還沒顯示就被關掉**：查到的版本和網址會存著，下次打開不用連網也會提示。
- **新功能頁**：現在的版本比「上次打開的版本」新，而且這一版有寫文字，才顯示一次。
- **全新安裝**：沒有「上次打開的版本」紀錄、app 裡也沒有資料，不顯示，只把現在的版本記下來。
- **從沒有這個模組的舊版更新上來**：沒有紀錄但 app 裡已經有資料，照樣顯示這一版的新功能。有沒有資料由 app 告訴套件（`hasExistingData`）。
- **不打斷**：兩個視窗都等「沒有別的視窗開著」才升起來。白菜記帳開 app 會自動彈記一筆，視窗會等記一筆收了才出現。兩張都要顯示時，先新功能頁，關掉後才是有新版本。
- **「產品更新」關掉**：不查、不跳「有新版本」，完全不連網。新功能頁照常顯示，它不連網。

## 存了什麼

都在 `UserDefaults.standard`，鍵的前綴由 app 給（白菜是 `baicai.updateNotice`）：

| 鍵 | 內容 |
|---|---|
| `<前綴>.enabled` | 「產品更新」開關，沒存過算開著 |
| `<前綴>.lastCheckDay` | 上次查詢是哪一天（使用者所在時區的日曆日） |
| `<前綴>.promptedVersion` | 已經提示過的最新版本號 |
| `<前綴>.latestVersion`、`<前綴>.latestURL` | 上次查到的 App Store 版本和頁面網址 |
| `<前綴>.lastOpenedVersion` | 上次打開時的版本 |

## 檔案

| 檔案 | 內容 |
|---|---|
| `AppVersion.swift` | 版本號逐段比較 |
| `UpdateNoticeConfig.swift` | 設定（bundle id、國家、app 名、鍵的前綴、新功能文字）、畫面上的字 |
| `UpdateNoticeStore.swift` | 存在 UserDefaults 的幾個值 |
| `UpdateNoticeLookup.swift` | 組查詢網址、讀回應、連出去的那一下 |
| `UpdateNoticeLogic.swift` | 要不要查、要不要提示、要不要顯示新功能（只看傳進來的值） |
| `UpdateNoticeCenter.swift` | 狀態：排著哪些要顯示、什麼時候查、測試開關的三個動作 |
| `UpdateNoticeStyle.swift` | 顏色字型（app 傳進來）、這包自己的間距、主要按鈕 |
| `UpdatePromptView.swift` | 「有新版本」小視窗 |
| `WhatsNewView.swift` | 「新功能」頁 |
| `UpdateNoticeHost.swift` | 掛在主畫面上的那一層：呼叫查詢、等別的視窗收了再顯示 |

畫面的四個檔包在 `#if canImport(UIKit)` 裡，單元測試在 macOS 上跑（`swift test --package-path ios/Packages/UpdateNotice`），不用模擬器。

## 測試開關

只在 Debug 版和 TestFlight 版出現，App Store 下載的版本看不到。白菜記帳放在設定頁最下面「更新提示測試」。

- **模擬有新版本**：假裝 App Store 的版本比現在高一版，馬上顯示。不管今天查過沒、這一版提示過沒，也不留紀錄。
- **模擬剛更新完**：馬上顯示新功能頁。這一版還沒寫文字就用示範文字。不留紀錄。
- **清除更新提示紀錄**：清掉「今天查過了」「這一版提示過了」和上次查到的版本，下次打開會重新查。

TestFlight 用 `Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"` 判斷；Debug 版由 app 用 `#if DEBUG` 判斷。

## 搬到別款 app

1. 把整個 `UpdateNotice/` 資料夾複製到那款 app 的 `Packages/`。
2. `project.yml` 的 `packages` 加 `UpdateNotice: { path: Packages/UpdateNotice }`，主 app 的 target 的 `dependencies` 加 `- package: UpdateNotice`。只給主 app，不要給小工具、鍵盤這類擴充。
3. 照白菜的 `App/UpdateNoticeSetup.swift` 寫一個檔，要改的是：
   - `UpdateNoticeConfig` 的 `bundleID`、`appName`、`keyPrefix`（例如 `suanrizi.updateNotice`）。
   - `UpdateNoticeStyle` 的顏色、字型、圓角、按鈕高度，從那款 app 自己的設計代號接。
4. 照白菜的 `App/WhatsNew.swift` 放一個新功能文字檔。
5. 主畫面最外層掛 `.updateNoticeHost(center, style:hasExistingData:)`，一個 app 掛一次。`hasExistingData` 回 app 裡是不是已經有使用者的資料。
6. 設定頁放一列開關，用 `@AppStorage(UpdateNoticeStore.enabledKey(prefix:))` 讀寫，預設 `true`，標題用 `UpdateNoticeText.settingsTitle`。
7. 設定頁最下面放測試區，三顆按鈕各呼叫 `center.simulateUpdate()`、`center.simulateWhatsNew()`、`center.clearRecords()`。只在 `#if DEBUG` 或 `UpdateNoticeEnvironment.isTestFlight` 時顯示。
8. 那款 app 有「清除所有資料」的話，清的時候呼叫 `center.reset()`。
9. CI 加一步 `swift test --package-path <路徑>/Packages/UpdateNotice`。
10. 那款 app 的隱私說明如果寫了「不連網」，要改。這個查詢只連 Apple 的伺服器，不帶使用者資料，App Store 的隱私標籤不用加項目。
