// App Store Connect API 的共用小工具：讀環境變數、簽 JWT、打 API。零套件，只用 node 內建的。
// 環境變數：ASC_KEY_ID、ASC_ISSUER_ID、ASC_KEY_P8_PATH
// repo 公開，所以錯誤只印 Apple 回的代碼與說明，不印 JWT 和整包回應。
import { createPrivateKey, sign } from "node:crypto";
import { readFileSync } from "node:fs";

export const BUNDLE_ID = "org.domyweb.baicai";
export const APP_GROUP = "group.org.domyweb.baicai";
export const ICLOUD_CONTAINER = "iCloud.org.domyweb.baicai";
// 手錶記帳的開關，跟 testflight.yml 的 BAICAI_WATCH、XcodeGen 的 include 是同一個。不是 "1" 就完全不碰手錶。
export const WATCH_ENABLED = process.env.BAICAI_WATCH === "1";
// 手錶 app。它不用 App Group；後台沒有這個 App ID 時 appstore_profile.mjs 會自己建一個（registerAs 是後台顯示的名字）。
// 描述檔名跟 BaicaiWatch/watch.yml 的 PROVISIONING_PROFILE_SPECIFIER、testflight.yml 加進 ExportOptions 的那一項要一字不差
export const WATCH_TARGET = {
  bundleId: `${BUNDLE_ID}.watchkitapp`,
  profileName: "Baicai Watch CI App Store",
  appGroup: false,
  registerAs: "Baicai Watch",
};
// 要簽章的 target。描述檔名跟 project.yml 的 PROVISIONING_PROFILE_SPECIFIER、ExportOptions.plist 要一字不差
export const TARGETS = [
  { bundleId: BUNDLE_ID, profileName: "Baicai CI App Store", appGroup: true },
  { bundleId: `${BUNDLE_ID}.widget`, profileName: "Baicai Widget CI App Store", appGroup: true },
  ...(WATCH_ENABLED ? [WATCH_TARGET] : []),
];

const API = "https://api.appstoreconnect.apple.com";
const base64url = (input) => Buffer.from(input).toString("base64url");

/// 一次把缺的環境變數列完
export function requireEnv(...names) {
  const missing = names.filter((name) => !process.env[name]);
  if (missing.length > 0) throw new Error(`缺環境變數：${missing.join("、")}`);
  return names.map((name) => process.env[name]);
}

/// 把錯誤翻成看得懂的一行，並讓這一步變紅
export function reportFailure(error) {
  let hint = "";
  if (error.status === 401) {
    hint = "Apple 不認這把金鑰：Key ID、Issuer ID、.p8 三個不是同一組，或金鑰被撤銷了。";
  } else if (error.status === 403) {
    hint = "金鑰權限不夠（要 App 管理 App Manager 以上，而且能動描述檔），或帳號有合約沒同意。";
  }
  console.error(`::error::${hint}${error.message}`.replaceAll(/[\r\n]+/g, " "));
  process.exitCode = 1;
}

/// 回傳 call(method, path, body)。非 2xx 會丟錯，錯誤物件上帶 status。
export function ascClient() {
  const [keyId, issuerId, keyPath] = requireEnv("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8_PATH");
  const privateKey = createPrivateKey(readFileSync(keyPath, "utf8"));

  function token() {
    const now = Math.floor(Date.now() / 1000);
    const header = base64url(JSON.stringify({ alg: "ES256", kid: keyId, typ: "JWT" }));
    const payload = base64url(
      JSON.stringify({ iss: issuerId, iat: now, exp: now + 10 * 60, aud: "appstoreconnect-v1" }),
    );
    const signature = sign("sha256", Buffer.from(`${header}.${payload}`), {
      key: privateKey,
      dsaEncoding: "ieee-p1363",
    });
    return `${header}.${payload}.${signature.toString("base64url")}`;
  }

  return async function call(method, path, body) {
    const response = await fetch(API + path, {
      method,
      headers: { Authorization: `Bearer ${token()}`, "Content-Type": "application/json" },
      body: body ? JSON.stringify(body) : undefined,
    });
    const text = await response.text();
    if (!response.ok) {
      const error = new Error(
        `${method} ${path.split("?")[0]} 回 ${response.status}：${appleReason(text)}`,
      );
      error.status = response.status;
      throw error;
    }
    return text ? JSON.parse(text) : null;
  };
}

/// 找 App ID，並看 App Group 開了沒。缺的會把名字相近的列出來，多半是登記時打錯一個字。
/// target 有 registerAs（只有手錶）而且後台沒有：register 是 true 就建一個，不是就回 null（只讀的那一步用）。
export async function findBundleId(call, target, { register = false } = {}) {
  const identifier = target.bundleId;
  // filter[identifier] 是開頭比對，所以再比一次全名
  const found = await call(
    "GET",
    `/v1/bundleIds?filter[identifier]=${encodeURIComponent(identifier)}&limit=200`,
  );
  let bundleId = found.data.find((item) => item.attributes.identifier === identifier);
  if (!bundleId && target.registerAs) {
    if (!register) return null;
    bundleId = await registerBundleId(call, target);
  }
  if (!bundleId) {
    // 紀錄是公開的，別的 app 不列，列開頭一樣的就好
    const near = await call("GET", "/v1/bundleIds?filter[identifier]=org.domyweb.bai&limit=200");
    const listed = near.data.map((item) => item.attributes.identifier).join("、");
    throw new Error(
      `Apple 後台沒有 App ID ${identifier}。先做 docs/上架指南.md 步驟 4。` +
        `名字相近的有：${listed || "一個都沒有"}。`,
    );
  }
  if (!target.appGroup) return bundleId;
  const capabilities = await call("GET", `/v1/bundleIds/${bundleId.id}/bundleIdCapabilities`);
  if (!capabilities.data.some((item) => item.attributes.capabilityType === "APP_GROUPS")) {
    throw new Error(
      `App ID ${identifier} 還沒勾 App Groups。到 developer.apple.com → Identifiers → 點它 → 勾 App Groups → ` +
        `Configure 選 ${APP_GROUP} → Save。`,
    );
  }
  // 共用帳本只有 App 要，小工具和手錶不用
  if (identifier === BUNDLE_ID) {
    const missing = [
      ["ICLOUD", "iCloud"],
      ["PUSH_NOTIFICATIONS", "Push Notifications"],
    ].filter(([type]) => !capabilities.data.some((item) => item.attributes.capabilityType === type));
    if (missing.length > 0) {
      throw new Error(
        `App ID ${identifier} 還沒勾 ${missing.map(([, name]) => name).join("、")}。` +
          "照 docs/共用帳本-Apple後台步驟.md 第一段勾好再重跑。",
      );
    }
  }
  return bundleId;
}

/// 在後台登記一個不用任何能力的 App ID。只加不改，已經有的不會走到這裡。
async function registerBundleId(call, { bundleId, registerAs }) {
  try {
    const created = await call("POST", "/v1/bundleIds", {
      data: {
        type: "bundleIds",
        attributes: { identifier: bundleId, name: registerAs, platform: "IOS" },
      },
    });
    console.log(`後台原本沒有 App ID ${bundleId}，已經建好了（不用勾任何能力）。`);
    return created.data;
  } catch (error) {
    error.message =
      `後台沒有 App ID ${bundleId}，自動建立也沒成功。兩條路選一條：` +
      "到 developer.apple.com → Identifiers → 按＋ → App IDs → App，Bundle ID 填這一串，什麼能力都不用勾，存好再重跑；" +
      `或把 testflight.yml 的 BAICAI_WATCH 改成 "0"，這一版先不帶手錶。Apple 說的是：${error.message}`;
    throw error;
  }
}

function appleReason(text) {
  try {
    return JSON.parse(text)
      .errors.map((item) => `${item.code} ${item.title} ${item.detail ?? ""}`.trim())
      .join("；")
      .slice(0, 1000);
  } catch {
    return "（沒有附說明）";
  }
}
