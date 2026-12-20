// swift-tools-version: 5.9
import PackageDescription

// 更新提示模組：App Store 有新版本時提示、更新後第一次打開顯示「新功能」頁。
// 自成一包，不用 app 自己的型別，整個資料夾可以複製到別款 app（見 README.md）。
// 邏輯只依賴 Foundation，單元測試在 macOS 上跑，不需要模擬器；畫面的檔只在有 UIKit 的平台編。
let package = Package(
    name: "UpdateNotice",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "UpdateNotice", targets: ["UpdateNotice"]),
    ],
    targets: [
        .target(name: "UpdateNotice"),
        .testTarget(name: "UpdateNoticeTests", dependencies: ["UpdateNotice"]),
    ]
)
