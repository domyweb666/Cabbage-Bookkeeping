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
};

/// 192 位元組。
struct MuseumItem {
    float4x4 model;
    float4 color;           // rgb 乘上去的顏色，w 透明度
    float4 a;               // rgb 第一個顏色（換色的是背），w 粗糙
    float4 b;               // rgb 第二個顏色（換色的是肚子），w 接不接影子
    float4 extra;           // xy 重複幾次，z 會不會搖，w 左右翻過來了
    float4 wave;            // 魚四組位移各用多少；人的 x 是骨頭從第幾個開始
    float4 fit;             // 位置還原：xyz 中心，w 一半多大
    float4 fin;             // 換色的鰭；看魚頁 w 是 1 表示不管點上的顏色
    float4 tip;             // 換色的鰭尖；看魚頁 w 是 1 表示不起霧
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

#endif
