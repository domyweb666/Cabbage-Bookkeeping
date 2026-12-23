// 水族館的館。長相照 design/aquarium/museum-app 的 world.js、parts.js 一條一條搬過來，數字不要單獨改。
// 打光照 three.js r155 的 MeshStandardMaterial：在線性的顏色上算，最後轉成 sRGB 才寫出去，透明的也在 sRGB 上混。
// 畫布是 bgra8Unorm。輸出一律是乘過 alpha 的顏色。
#include <metal_stdlib>
using namespace metal;

// ---------------------------------------------------------------- 跟 MuseumRenderer.swift 共用的排列，要一起改

struct MuseumVertex {
    packed_float3 position;
    packed_char4 normal;
    packed_uchar4 color;    // 有貼圖的平面把 uv 放在 color.xy
    float sway;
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

struct MuseumItem {
    float4x4 model;
    float4 color;           // rgb 乘上去的顏色，w 透明度
    float4 a;               // rgb 第一個顏色，w 粗糙
    float4 b;               // rgb 第二個顏色，w 接不接影子
    float4 extra;           // xy 重複幾次（水是水深），z 會不會搖
    float4 wave;            // 魚四組位移各用多少
};

struct MuseumOut {
    float4 position [[position]];
    float3 world;
    float3 local;
    float3 normal;
    float3 color;
    float2 uv;
};

// ---------------------------------------------------------------- 小算式

static float3 toLinear(float3 c) {
    return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045);
}

static float3 toSRGB(float3 c) {
    c = saturate(c);
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
}

static float4 shown(float3 color, float alpha) {
    return float4(toSRGB(color) * alpha, alpha);
}

static float3 swayed(float3 p, float sway, constant MuseumFrame &frame, constant MuseumItem &item) {
    if (item.extra.z > 0.5) {
        float t = frame.eye.w;
        float3 q = p;
        p.x += sin(t * 1.3 + q.x * 2.0 + q.y * 1.6) * sway;
        p.z += cos(t * 1.05 + q.z * 2.3 + q.y * 1.3) * sway * 0.7;
    }
    return p;
}

static float3 waved(float3 p, const device packed_float3 *waves, uint vid, float4 much) {
    for (uint k = 0; k < 4; k++) { p += float3(waves[vid * 4 + k]) * much[k]; }
    return p;
}

static MuseumOut finish(MuseumVertex v, float3 p, constant MuseumFrame &frame, constant MuseumItem &item) {
    MuseumOut out;
    float4 world = item.model * float4(p, 1.0);
    out.position = frame.view * world;
    out.world = world.xyz;
    out.local = p;
    out.normal = (item.model * float4(float3(char4(v.normal).xyz) / 127.0, 0.0)).xyz;
    float3 raw = float3(uchar4(v.color).xyz) / 255.0;
    out.color = toLinear(raw);
    out.uv = raw.xy;
    return out;
}

// ---------------------------------------------------------------- 點

vertex MuseumOut museumVertex(uint vid [[vertex_id]],
                              const device MuseumVertex *vertices [[buffer(0)]],
                              constant MuseumFrame &frame [[buffer(1)]],
                              constant MuseumItem &item [[buffer(2)]]) {
    MuseumVertex v = vertices[vid];
    return finish(v, swayed(float3(v.position), v.sway, frame, item), frame, item);
}

vertex MuseumOut museumFishVertex(uint vid [[vertex_id]],
                                  const device MuseumVertex *vertices [[buffer(0)]],
                                  constant MuseumFrame &frame [[buffer(1)]],
                                  constant MuseumItem &item [[buffer(2)]],
                                  const device packed_float3 *waves [[buffer(3)]]) {
    MuseumVertex v = vertices[vid];
    return finish(v, waved(float3(v.position), waves, vid, item.wave), frame, item);
}

vertex float4 museumShadowVertex(uint vid [[vertex_id]],
                                 const device MuseumVertex *vertices [[buffer(0)]],
                                 constant MuseumFrame &frame [[buffer(1)]],
                                 constant MuseumItem &item [[buffer(2)]]) {
    MuseumVertex v = vertices[vid];
    return frame.sunView * (item.model * float4(swayed(float3(v.position), v.sway, frame, item), 1.0));
}

vertex float4 museumFishShadowVertex(uint vid [[vertex_id]],
                                     const device MuseumVertex *vertices [[buffer(0)]],
                                     constant MuseumFrame &frame [[buffer(1)]],
                                     constant MuseumItem &item [[buffer(2)]],
                                     const device packed_float3 *waves [[buffer(3)]]) {
    return frame.sunView * (item.model * float4(waved(float3(vertices[vid].position), waves, vid, item.wave), 1.0));
}

// ---------------------------------------------------------------- 光

/// 有多少太陽照得到。17 個點取平均，邊緣才會柔。
static float sunlight(float3 world, float3 normal, constant MuseumFrame &frame, depth2d<float> shadow) {
    constexpr sampler nearby(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);
    float4 p = frame.sunView * float4(world + normal * 0.03, 1.0);
    float2 uv = p.xy * float2(0.5, -0.5) + 0.5;
    if (any(uv < 0.0) || any(uv > 1.0) || p.z > 1.0) { return 1.0; }
    float z = p.z - 0.0006;
    float2 far = 5.0 / float2(shadow.get_width(), shadow.get_height());
    float sum = shadow.sample_compare(nearby, uv, z);
    for (int ring = 1; ring <= 2; ring++) {
        float2 r = far * (ring == 1 ? 0.5 : 1.0);
        for (int x = -1; x <= 1; x++) {
            for (int y = -1; y <= 1; y++) {
                if (x != 0 || y != 0) { sum += shadow.sample_compare(nearby, uv + r * float2(x, y), z); }
            }
        }
    }
    return sum / 17.0;
}

/// 一盞平行光：霧面加一點點反光（GGX）。
static float3 beam(float3 base, float rough, float3 n, float3 v, float3 l, float3 light) {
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

static float3 lit(float3 base, MuseumOut in, bool front, constant MuseumFrame &frame, constant MuseumItem &item,
                  depth2d<float> shadow) {
    float3 straight = normalize(in.normal);
    float3 n = front ? straight : -straight;
    float3 dxy = max(abs(dfdx(straight)), abs(dfdy(straight)));
    float rough = min(max(item.a.w, 0.0525) + max(max(dxy.x, dxy.y), dxy.z), 1.0);
    float3 v = frame.eye.xyz;
    float sun = item.b.w > 0.5 ? sunlight(in.world, straight, frame, shadow) : 1.0;
    float3 around = mix(frame.ground.rgb, frame.sky.rgb, 0.5 * n.y + 0.5);
    return base / M_PI_F * around
        + beam(base, rough, n, v, frame.sun.xyz, frame.sunColor.rgb) * sun
        + beam(base, rough, n, v, frame.fill.xyz, frame.fillColor.rgb);
}

fragment float4 museumLit(MuseumOut in [[stage_in]], bool front [[front_facing]],
                          constant MuseumFrame &frame [[buffer(1)]], constant MuseumItem &item [[buffer(2)]],
                          depth2d<float> shadow [[texture(0)]]) {
    return shown(lit(in.color * item.color.rgb, in, front, frame, item, shadow), 1.0);
}

/// 圓角磚配細縫。一張圖 256 點、四塊磚。
fragment float4 museumTile(MuseumOut in [[stage_in]], bool front [[front_facing]],
                           constant MuseumFrame &frame [[buffer(1)]], constant MuseumItem &item [[buffer(2)]],
                           depth2d<float> shadow [[texture(0)]]) {
    float2 p = in.uv * item.extra.xy * 256.0;
    float soft = max(length(fwidth(p)) * 0.7, 0.5);
    float2 q = abs(fract(p / 128.0) * 128.0 - 64.0) - (61.0 - 15.36);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 15.36;
    float3 base = mix(item.a.rgb, item.b.rgb, smoothstep(-soft, soft, d)) * item.color.rgb;
    return shown(lit(base, in, front, frame, item, shadow), 1.0);
}

/// 缸底：素色沙地撒幾個圓點。
fragment float4 museumBed(MuseumOut in [[stage_in]], bool front [[front_facing]],
                          constant MuseumFrame &frame [[buffer(1)]], constant MuseumItem &item [[buffer(2)]],
                          depth2d<float> shadow [[texture(0)]]) {
    float2 p = in.uv * item.extra.xy * 512.0;
    float soft = max(length(fwidth(p)) * 0.7, 0.5);
    float2 q = fract(p / 512.0) * 512.0;
    q.y = 512.0 - q.y;
    float on = 0.0;
    for (int i = 0; i < 15; i++) {
        float2 c = fract(float(i) * float2(0.382, 0.618)) * 512.0 * 0.94 + 14.0;
        on = max(on, 1.0 - smoothstep(-soft, soft, distance(q, c) - (5.0 + float(i % 3) * 3.0)));
    }
    float3 base = mix(item.a.rgb, item.b.rgb, on) * item.color.rgb;
    return shown(lit(base, in, front, frame, item, shadow), 1.0);
}

// ---------------------------------------------------------------- 不吃光的

fragment float4 museumFlat(MuseumOut in [[stage_in]], constant MuseumItem &item [[buffer(2)]]) {
    return shown(in.color * item.color.rgb, item.color.w);
}

/// 玻璃左上角的一條白和一點白。圖是 256×128。
fragment float4 museumGlare(MuseumOut in [[stage_in]], constant MuseumItem &item [[buffer(2)]]) {
    float2 p = float2(in.uv.x * 256.0, (1.0 - in.uv.y) * 128.0);
    float2 soft = max(fwidth(p) * 0.7, 0.5);
    float s = max(soft.x, soft.y);
    float2 q = p - float2(28.5, clamp(p.y, 22.5, 71.5));
    float line = 1.0 - smoothstep(-s, s, length(q) - 6.5);
    float point = 1.0 - smoothstep(-s, s, distance(p, float2(28.5, 94.0)) - 6.5);
    return shown(float3(1.0), max(line, point) * item.color.w);
}

/// 缸裡的水：上淺下深。
fragment float4 museumWater(MuseumOut in [[stage_in]], constant MuseumItem &item [[buffer(2)]]) {
    float k = smoothstep(0.0, 1.0, in.local.y / item.extra.x + 0.5);
    return shown(mix(item.b.rgb, item.a.rgb, k), mix(0.26, 0.14, k));
}

/// 晚上缸透出來落在地上的光。加上去，不蓋掉地板。
fragment float4 museumPool(MuseumOut in [[stage_in]], constant MuseumItem &item [[buffer(2)]]) {
    float2 u = in.uv * 2.0 - 1.0;
    float r = length(max(abs(u) - 0.5, 0.0) / 0.5);
    float4 out = shown(item.a.rgb, pow(max(0.0, 1.0 - r), 2.0) * 0.55);
    out.a = 0.0;
    return out;
}

fragment float4 museumSea(MuseumOut in [[stage_in]], constant MuseumFrame &frame [[buffer(1)]]) {
    float3 w = in.world;
    float2 p = float2(w.x - w.z, (w.x + w.z) * 2.1) * 0.36;
    float row = floor(p.y);
    float x = p.x + row * 0.37 + sin(frame.eye.w * 0.35 + row * 1.7) * 0.16;
    float k = fract(x) - 0.5;
    float l = 0.2 + 0.1 * sin(row * 4.1 + floor(x) * 2.3);
    float2 q = float2(max(abs(k) - l, 0.0) * 2.0, fract(p.y) - 0.5);
    float on = step(0.45, fract(sin(row * 12.9 + floor(x) * 7.7) * 43.7));
    return shown(mix(frame.sea.rgb, frame.foam.rgb, on * (1.0 - smoothstep(0.1, 0.13, length(q)))), 1.0);
}
