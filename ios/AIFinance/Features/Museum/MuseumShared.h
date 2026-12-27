// 水族館著色器共用的排列和算式。MuseumShaders.metal（館）和 MuseumLook.metal（看魚）都引用這份。
// 打光照 three.js r155 的 MeshStandardMaterial：在線性的顏色上算，最後轉成 sRGB 才寫出去，透明的也在 sRGB 上混。
#ifndef MUSEUM_SHARED_H
#define MUSEUM_SHARED_H
#include <metal_stdlib>
using namespace metal;

// ---------------------------------------------------------------- 跟 MuseumRenderer.swift 共用的排列，要一起改

/// 16 位元組。看 FinanceCore 的 Museum3DPack.swift。
struct MuseumVertex {
    packed_short3 position;
    ushort sway;
    packed_char4 normal;
    packed_uchar4 color;    // 有貼圖的平面把 uv 放在 color.xy；w 是第幾塊骨頭，254 是換色的
};

struct MuseumFrame {
    float4x4 view;          // 世界 → 畫面
    float4x4 sunView;       // 世界 → 影子圖
    float4 eye;             // xyz 朝鏡頭的方向，w 時間（秒）
    float4 sun;             // xyz 太陽的方向
    float4 sunColor;        // 都乘過強度了
    float4 fill;
    float4 fillColor;
    float4 sky;
    float4 ground;
    float4 sea;
    float4 foam;
    float4 glow;            // 館還舊的時候壓暗：x 亮度乘多少，y 顏色剩幾成。都是 1 就跟原本一樣
};

/// 224 位元組。
struct MuseumItem {
    float4x4 model;
    float4 color;           // rgb 乘上去的顏色，w 透明度
    float4 a;               // rgb 第一個顏色（換色的是背），w 粗糙
    float4 b;               // rgb 第二個顏色（換色的是肚子），w 接不接影子
    float4 extra;           // xy 重複幾次（museumFlat 的 x 是負的就畫水紋），z 會不會搖，w 左右翻過來了
    float4 wave;            // 魚四組位移各用多少；人的 x 是骨頭從第幾個開始
    float4 fit;             // 位置還原：xyz 中心，w 一半多大
    float4 fin;             // 換色的鰭；看魚頁 w 是 1 表示不管點上的顏色
    float4 tip;             // 換色的鰭尖；看魚頁 w 是 1 表示不起霧
    float4 glow;            // 魚缸主題：rgb 自己發多少光；w 是 1 魚換夜光配色、2 背板畫發光圓點。沒換主題整個是 0
    float4 cut;             // x 世界裡的高度，注水時高過這裡的不畫。沒在注水是很大的數；y 多破舊（0…1），玻璃照這個畫裂痕
};

struct MuseumOut {
    float4 position [[position]];
    float3 world;
    float3 local;
    float3 normal;
    float3 color;
    float2 uv;
    uint item [[flat]];
};

// ---------------------------------------------------------------- 小算式

static inline float3 toLinear(float3 c) {
    return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045);
}

static inline float3 toSRGB(float3 c) {
    c = saturate(c);
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
}

static inline float4 shown(float3 color, float alpha) {
    return float4(toSRGB(color) * alpha, alpha);
}

/// 一盞平行光：霧面加一點點反光（GGX）。
static inline float3 beam(float3 base, float rough, float3 n, float3 v, float3 l, float3 light) {
    float nl = saturate(dot(n, l));
    float nv = saturate(dot(n, v));
    float3 h = normalize(l + v);
    float nh = saturate(dot(n, h));
    float vh = saturate(dot(v, h));
    float a = rough * rough;
    float a2 = a * a;
    float fresnel = exp2((-5.55473 * vh - 6.98316) * vh);
    float f = 0.04 * (1.0 - fresnel) + fresnel;
    float gv = nl * sqrt(a2 + (1.0 - a2) * nv * nv);
    float gl = nv * sqrt(a2 + (1.0 - a2) * nl * nl);
    float d = nh * nh * (a2 - 1.0) + 1.0;
    float shine = f * 0.5 / max(gv + gl, 1e-6) * a2 / (M_PI_F * d * d);
    return nl * light * (base / M_PI_F + shine);
}

/// 影子圖上這一點有多亮。17 個點取平均，邊緣才會柔。p 是除過 w 的。
static inline float shaded(float3 p, float bias, float far, depth2d<float> shadow) {
    constexpr sampler nearby(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);
    float2 uv = p.xy * float2(0.5, -0.5) + 0.5;
    if (any(uv < 0.0) || any(uv > 1.0) || p.z > 1.0) { return 1.0; }
    float z = p.z - bias;
    float sum = shadow.sample_compare(nearby, uv, z);
    for (int ring = 1; ring <= 2; ring++) {
        float r = far * (ring == 1 ? 0.5 : 1.0);
        for (int x = -1; x <= 1; x++) {
            for (int y = -1; y <= 1; y++) {
                if (x != 0 || y != 0) { sum += shadow.sample_compare(nearby, uv + r * float2(x, y), z); }
            }
        }
    }
    return sum / 17.0;
}

/// 磨到剛好的粗糙：面轉得急的地方糊一點，才不會閃。
static inline float roughness(float3 straight, float rough) {
    float3 dxy = max(abs(dfdx(straight)), abs(dfdy(straight)));
    return min(max(rough, 0.0525) + max(max(dxy.x, dxy.y), dxy.z), 1.0);
}

/// 缸底：素色沙地撒幾個圓點。
static inline float3 bedColor(float2 uv, const device MuseumItem &item) {
    float2 p = uv * item.extra.xy * 512.0;
    float soft = max(length(fwidth(p)) * 0.7, 0.5);
    float2 q = fract(p / 512.0) * 512.0;
    q.y = 512.0 - q.y;
    float on = 0.0;
    for (int i = 0; i < 15; i++) {
        float2 c = fract(float(i) * float2(0.382, 0.618)) * 512.0 * 0.94 + 14.0;
        on = max(on, 1.0 - smoothstep(-soft, soft, distance(q, c) - (5.0 + float(i % 3) * 3.0)));
    }
    return mix(item.a.rgb, item.b.rgb, on) * item.color.rgb;
}

// ---------------------------------------------------------------- 魚缸主題（夜光）。item.glow 是 0 的時候，下面每一支加出來都是 0

/// 兩個數字換一個 0…1 的亂數，不用 sin，每台手機算出來一樣。
static inline float museumDice(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static inline float museumHue(float low, float high, float t) {
    t = t - floor(t);
    if (t < 1.0 / 6.0) { return low + (high - low) * 6.0 * t; }
    if (t < 0.5) { return high; }
    if (t < 2.0 / 3.0) { return low + (high - low) * 6.0 * (2.0 / 3.0 - t); }
    return low;
}

/// 魚的夜光配色：有顏色的地方把色相收進青到紫紅那一段、再鮮豔一點，白的黑的不動。照 three.js 的 getHSL、setHSL。
static inline float3 museumNightFish(float3 c) {
    float most = max(c.r, max(c.g, c.b));
    float least = min(c.r, min(c.g, c.b));
    float spread = most - least;
    if (spread <= 0.0) { return c; }
    float light = (most + least) * 0.5;
    float rich = spread / max(light <= 0.5 ? most + least : 2.0 - most - least, 1e-4);
    if (rich <= 0.25) { return c; }
    float hue;
    if (most == c.r) {
        hue = (c.g - c.b) / spread + (c.g < c.b ? 6.0 : 0.0);
    } else if (most == c.g) {
        hue = (c.b - c.r) / spread + 2.0;
    } else {
        hue = (c.r - c.g) / spread + 4.0;
    }
    hue /= 6.0;
    hue = 0.5 + 0.42 * (1.0 - abs(2.0 * hue - 1.0));
    rich = min(1.0, rich * 1.2);
    float high = light <= 0.5 ? light * (1.0 + rich) : light + rich - light * rich;
    float low = 2.0 * light - high;
    return float3(museumHue(low, high, hue + 1.0 / 3.0), museumHue(low, high, hue), museumHue(low, high, hue - 1.0 / 3.0));
}

/// 背板：下深上淺。local 是缸自己的座標。
static inline float3 wallColor(float3 local, const device MuseumItem &item) {
    return mix(item.a.rgb, item.b.rgb, saturate(local.y * 0.55));
}

/// 背板上發光的圓點有多亮：一格最多一顆，大小和位置每格不一樣。
static inline float wallDots(float3 local) {
    float2 g = local.xy * 5.5;
    float h = museumDice(floor(g));
    float h2 = fract(h * 91.7);
    float2 d = fract(g) - 0.5 - float2(h2 - 0.5, h - 0.5) * 0.5;
    return (h > 0.62 ? 1.0 : 0.0) * (1.0 - smoothstep(0.05 + 0.1 * h2, 0.1 + 0.14 * h2, length(d)));
}

/// 缸底自己發光的小點：一張圖切成 10×10 格，一格一顆，三種顏色。
static inline float3 bedSpark(float2 uv, const device MuseumItem &item) {
    float2 p = uv * item.extra.xy * 512.0;
    float soft = max(length(fwidth(p)) * 0.7, 0.5);
    float2 q = fract(p / 512.0) * 512.0;
    q.y = 512.0 - q.y;
    float2 cell = floor(q / 51.2);
    float h = museumDice(cell + 3.0);
    float2 at = (cell + 0.2 + 0.6 * float2(museumDice(cell + 17.0), museumDice(cell + 41.0))) * 51.2;
    float wide = 1.5 + 2.5 * h;
    float on = 1.0 - smoothstep(-soft, soft, distance(q, at) - wide);
    on *= museumDice(cell + 71.0) < 0.9 ? 1.0 : 0.0;
    // 遠看（館裡的小缸）一顆點比一個像素小：糊開的同時照比例變淡，整片缸底才不會亮起來。
    float keep = saturate(wide / soft);
    on *= keep * keep;
    float3 tone = h < 1.0 / 3.0 ? float3(0.1144, 0.8963, 1.0)
        : h < 2.0 / 3.0 ? float3(0.5841, 0.2582, 1.0) : float3(0.2051, 1.0, 0.4793);
    return tone * on * item.glow.rgb;
}

#endif
