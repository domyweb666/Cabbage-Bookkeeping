// 打包前先問 Apple：金鑰能不能用、兩個 App ID 和 App Group 好了沒、app 記錄建了沒、這個 build 號有沒有用過。只讀不寫。
// 有開手錶（BAICAI_WATCH=1）時多看手錶的 App ID 在不在；不在不算錯，下一步 appstore_profile.mjs 會建。
// 環境變數：ASC_KEY_ID、ASC_ISSUER_ID、ASC_KEY_P8_PATH、BUILD_NUMBER
import { ascClient, BUNDLE_ID, findBundleId, reportFailure, requireEnv, TARGETS, WATCH_ENABLED } from "./asc_api.mjs";

try {
  const [buildNumber] = requireEnv("BUILD_NUMBER");
  if (!/^[1-9][0-9]*$/.test(buildNumber)) throw new Error("BUILD_NUMBER 要是正整數");
  const call = ascClient();

  const missing = [];
  for (const target of TARGETS) {
    if (!(await findBundleId(call, target))) missing.push(target.bundleId);
  }

  const apps = await call(
    "GET",
    `/v1/apps?filter[bundleId]=${encodeURIComponent(BUNDLE_ID)}&fields[apps]=bundleId&limit=200`,
  );
  const app = apps.data.find((item) => item.attributes.bundleId === BUNDLE_ID);
  if (!app) {
    throw new Error(
      `App Store Connect 沒有 ${BUNDLE_ID} 這個 app。先做 docs/上架指南.md 步驟 5。`,
    );
  }

  const builds = await call(
    "GET",
    `/v1/builds?filter[app]=${app.id}&fields[builds]=version&sort=-uploadedDate&limit=200`,
  );
  const highest = builds.data
    .map((item) => Number.parseInt(item.attributes.version, 10))
    .filter(Number.isFinite)
    .reduce((max, number) => Math.max(max, number), 0);
  if (Number(buildNumber) <= highest) {
    throw new Error(
      `build ${buildNumber} 沒有比 Apple 那邊最大的 ${highest} 大。` +
        "重跑舊的那次會拿到舊號碼，請重新按一次 Run workflow。",
    );
  }
  console.log(
    `金鑰可用，兩個 App ID 都開了 App Groups，App 也開了 iCloud 和推播，app 記錄在。Apple 那邊最大的 build 是 ${highest}，這次是 ${buildNumber}。`,
  );
  if (WATCH_ENABLED) {
    console.log(
      missing.length > 0
        ? `這一版帶手錶 app。後台還沒有 App ID ${missing.join("、")}，下一步會自動建。`
        : "這一版帶手錶 app，手錶的 App ID 在。",
    );
  } else {
    console.log("這一版不帶手錶 app（BAICAI_WATCH 不是 1）。");
  }
} catch (error) {
  reportFailure(error);
}
