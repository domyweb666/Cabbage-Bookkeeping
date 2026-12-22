# 共用帳本：Apple 後台要開的東西

程式寫好了，開關在 work/shared-ledger-1222 打開了，還沒出版。你把第一段和第二段做完跟我說，我再出一版 TestFlight，用兩支 iPhone 試。

## 一、你做，約 10 分鐘

都在 [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list)。選單的英文可能跟這裡差一兩個字，找不到就截圖給我。

1. 右上角的篩選從 App IDs 換成 **iCloud Containers**，按加號新增。
   - Description：`Baicai`
   - Identifier：`iCloud.org.domyweb.baicai`
   - 送出前再對一次拼字。容器建了就刪不掉，名字也不能改。
2. 篩選換回 **App IDs**，點 `org.domyweb.baicai`。小工具的 `org.domyweb.baicai.widget` 不用動。
3. 勾 **iCloud**，選 Include CloudKit support，按 Configure（或 Edit），勾剛才那個容器。
4. 往下找 **Push Notifications**，勾起來。憑證不用設，App 只用它收 iCloud 的無聲通知。
5. 按 Save。跳出說描述檔會失效，按確認。描述檔每次出版會重新申請，不用你處理。

## 二、你做，建資料欄位再發布，約 5 分鐘

一本共用帳本是主人 iCloud 裡的一區。裡面每一樣東西（一筆紀錄、一個預算）存成一列，欄位只有三個：

| 欄位 | 型別 | 放什麼 |
|---|---|---|
| `kind` | String | 哪一種：帳本、紀錄、預算、固定支出、存錢、分類 |
| `editedAt` | Date/Time | 最後改的時間，兩邊都改過時用來判斷聽誰的 |
| `payload` | Bytes | 內容，整包放一起 |

這種資料的名字叫 `Item`。發布到正式環境後就刪不掉，欄位只能再加。內容整包放在 `payload`，之後 App 多記一種東西，後台不用跟著改。

TestFlight 只連正式環境，這裡沒發布的話，邀請會失敗。

1. 打開 [CloudKit Console](https://icloud.developer.apple.com/)，進 CloudKit Database，上面的容器選 `iCloud.org.domyweb.baicai`。剛建好可能要等幾分鐘才看得到。
2. 確認上面寫的是 Development。左邊 Schema 底下點 **Record Types**，按加號，名字填 `Item`（I 大寫），按 **Create Record Type**。
3. 在 **Record Fields** 旁邊按 **Add**，加三個欄位，名字照抄，大小寫要一樣：
   - `kind`，型別 String
   - `editedAt`，型別 Date/Time
   - `payload`，型別 Bytes。選單裡有 Encrypted 開頭的，不要選那種
4. 按 **Save Changes**，再對一次三個名字和型別。
5. 左邊點 **Deploy Schema Changes**，清單裡應該只有 `Item` 和這三個欄位，按 **Deploy**。清單有別的東西就先停，截圖給我。

索引（Indexes）不用加。

## 三、還沒確定的一件事

除了 `Item`，「邀請」本身在後台也有一種資料，叫 `cloudkit.share`。[開發者論壇](https://developer.apple.com/forums/thread/751038)有人在正式版邀請時遇到錯誤，說正式環境裡沒有它；也有人說它不能手動建，要先用開發版成功邀請過一次才會出現。

我們沒有 Mac，TestFlight 又只連正式環境。真的碰到的話，要另外做一個連開發環境的版本裝到你手機，邀請一次，再發布。先照第一段做，出版後按一次邀請就知道會不會碰到。

## 四、兩支手機要試的

需要第二支 iPhone，登入另一個 Apple ID，兩支都裝 TestFlight 版。

1. 甲邀請、乙點連結加入。乙的帳本清單多出那本，舊的紀錄都在。
2. 兩邊各記一筆，等一下兩邊都看得到，對方那筆寫著誰記的。
3. 乙加入後，甲那邊的帳還在。論壇有人在這一步遇到主人的資料區消失。
4. 兩支都開飛航模式改同一筆，再連上線：晚改的留下。
5. 固定支出到期那天，兩支都打開過，只會有一筆。
6. 甲移出乙：乙的那本消失。再邀一次，舊的紀錄要回得來。
7. 甲按「不再一起記」：乙的消失，甲的還在。

## 五、打開功能時改了什麼

- `ios/project.yml`：`BaicaiCloudSharing`、`CKSharingSupported`、`UIBackgroundModes`，加上 entitlements 的 iCloud 和推播。
- `ios/ci/ExportOptions.plist`：指定連正式環境的 iCloud。
- `ios/ci/`：出版前會檢查 App ID 有沒有勾 iCloud 和推播、有沒有選到容器，漏了就停下來說漏哪個。
- `docs/PRIVACY_POLICY.md`：補了共用帳本那一段。
- 還沒做：App Store 的隱私標籤重新對一次。
