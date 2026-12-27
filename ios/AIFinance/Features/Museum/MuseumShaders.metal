// 水族館的館。長相照 design/aquarium/museum-app 的 world.js、parts.js 一條一條搬過來，數字不要單獨改。
// 畫布是 bgra8Unorm。輸出一律是乘過 alpha 的顏色。同一個零件一次畫好幾份，每一份的資料在 items。
#include "MuseumShared.h"

static float3 unpack(MuseumVertex v, const device MuseumItem &item) {
    return float3(short3(v.position)) / 32767.0 * item.fit.w + item.fit.xyz;
}

static float3 swayed(MuseumVertex v, constant MuseumFrame &frame, const device MuseumItem &item) {
    float3 p = unpack(v, item);
    if (item.extra.z > 0.5) {
        float t = frame.eye.w;
        float sway = float(v.sway) / 65536.0;
        float3 q = p;
        p.x += sin(t * 1.3 + q.x * 2.0 + q.y * 1.6) * sway;
        p.z += cos(t * 1.05 + q.z * 2.3 + q.y * 1.3) * sway * 0.7;
    }
    return p;
}

static float3 waved(MuseumVertex v, const device packed_short3 *waves, uint vid, const device MuseumItem &item) {
    float3 p = unpack(v, item);
    for (uint k = 0; k < 4; k++) { p += float3(short3(waves[vid * 4 + k])) / 16384.0 * item.wave[k]; }
    return p;
}

/// 人：點跟著自己那塊骨頭走。
static float4x4 boned(MuseumVertex v, const device float4x4 *bones, const device MuseumItem &item) {
    return item.model * bones[uint(item.wave.x) + uint(uchar4(v.color).w)];
}

static MuseumOut finish(MuseumVertex v, float3 p, float4x4 model, uint index, constant MuseumFrame &frame,
                        const device MuseumItem &item) {
    MuseumOut out;
    float4 world = model * float4(p, 1.0);
    out.position = frame.view * world;
    out.world = world.xyz;
    out.local = p;
    out.normal = (model * float4(float3(char4(v.normal).xyz) / 127.0, 0.0)).xyz;
    float4 raw = float4(uchar4(v.color)) / 255.0;
    out.color = toLinear(raw.xyz);
    if (uchar4(v.color).w == 254) {
        out.color = item.a.rgb * raw.x + item.b.rgb * raw.y + item.fin.rgb * raw.z
            + item.tip.rgb * saturate(1.0 - raw.x - raw.y - raw.z);
    }
    // 魚缸主題：只有夜光缸裡的魚會進來。
    if (item.glow.w > 0.5 && item.glow.w < 1.5) { out.color = museumNightFish(out.color); }
    out.uv = raw.xy;
    out.item = index;
    return out;
}

// ---------------------------------------------------------------- 點

#define MUSEUM_IN uint vid [[vertex_id]], uint iid [[instance_id]], \
    const device MuseumVertex *vertices [[buffer(0)]], constant MuseumFrame &frame [[buffer(1)]], \
    const device MuseumItem *items [[buffer(2)]]

vertex MuseumOut museumVertex(MUSEUM_IN) {
    MuseumVertex v = vertices[vid];
    return finish(v, swayed(v, frame, items[iid]), items[iid].model, iid, frame, items[iid]);
}

vertex MuseumOut museumFishVertex(MUSEUM_IN, const device packed_short3 *waves [[buffer(3)]]) {
    MuseumVertex v = vertices[vid];
    return finish(v, waved(v, waves, vid, items[iid]), items[iid].model, iid, frame, items[iid]);
}

vertex MuseumOut museumPersonVertex(MUSEUM_IN, const device float4x4 *bones [[buffer(4)]]) {
    MuseumVertex v = vertices[vid];
    return finish(v, unpack(v, items[iid]), boned(v, bones, items[iid]), iid, frame, items[iid]);
}

vertex float4 museumShadowVertex(MUSEUM_IN) {
    float4 world = items[iid].model * float4(swayed(vertices[vid], frame, items[iid]), 1.0);
    // 注水中的造景：還沒露出來的壓到水面，影子才不會先跑出來。
    world.y = min(world.y, items[iid].cut.x);
    return frame.sunView * world;
}

vertex float4 museumFishShadowVertex(MUSEUM_IN, const device packed_short3 *waves [[buffer(3)]]) {
    return frame.sunView * (items[iid].model * float4(waved(vertices[vid], waves, vid, items[iid]), 1.0));
}

vertex float4 museumPersonShadowVertex(MUSEUM_IN, const device float4x4 *bones [[buffer(4)]]) {
    MuseumVertex v = vertices[vid];
    return frame.sunView * (boned(v, bones, items[iid]) * float4(unpack(v, items[iid]), 1.0));
}

// ---------------------------------------------------------------- 光

/// 有多少太陽照得到。
static float sunlight(float3 world, float3 normal, constant MuseumFrame &frame, depth2d<float> shadow) {
    float4 p = frame.sunView * float4(world + normal * 0.03, 1.0);
    return shaded(p.xyz, 0.0006, 5.0 / float(shadow.get_width()), shadow);
}

static float3 lit(float3 base, MuseumOut in, bool front, constant MuseumFrame &frame, const device MuseumItem &item,
                  depth2d<float> shadow) {
    float3 straight = normalize(in.normal);
    float3 n = front != (item.extra.w > 0.5) ? straight : -straight;
    float rough = roughness(straight, item.a.w);
    float3 v = frame.eye.xyz;
    float sun = item.b.w > 0.5 ? sunlight(in.world, straight, frame, shadow) : 1.0;
    float3 around = mix(frame.ground.rgb, frame.sky.rgb, 0.5 * n.y + 0.5);
    return base / M_PI_F * around
        + beam(base, rough, n, v, frame.sun.xyz, frame.sunColor.rgb) * sun
        + beam(base, rough, n, v, frame.fill.xyz, frame.fillColor.rgb);
}

/// 館還舊的時候：轉成 sRGB 以後壓暗、退掉一些顏色再寫出去。frame.glow 是 (1, 1) 就跟 shown(color, 1.0) 一樣。
/// 只有吃光的三支（museumLit、museumTile、museumBed）走這裡，水和燈照舊，修好的缸在暗的館裡才顯得亮。
static float4 aged(float3 color, constant MuseumFrame &frame) {
    float3 c = toSRGB(color);
    float3 gray = float3(dot(c, float3(0.299, 0.587, 0.114)));
    return float4(mix(gray, c, frame.glow.y) * frame.glow.x, 1.0);
}

/// 玻璃上的裂痕：從一個點往外五條，中間彎一下。u 是玻璃自己的座標（-0.5…0.5），回傳 0…1。
static float cracks(float2 u, float seed) {
    float2 p = float2(u.x * 2.0, u.y);
    float soft = max(length(fwidth(p)) * 0.8, 0.003);
    float2 hit = float2(museumDice(float2(seed, 1.0)) - 0.5, (museumDice(float2(seed, 2.0)) - 0.5) * 0.4);
    float2 q = p - hit;
    float least = 10.0;
    for (int i = 0; i < 5; i++) {
        float2 roll = float2(seed + float(i) * 7.0, 3.0);
        float h = museumDice(roll);
        float angle = (float(i) + h * 0.7) * 1.2566;
        float2 way = float2(cos(angle), sin(angle));
        float reach = 0.3 + 0.5 * museumDice(roll + 5.0);
        float along = dot(q, way);
        float across = dot(q, float2(-way.y, way.x)) - (h - 0.5) * 0.1 * sin(along / reach * 6.2832);
        least = min(least, abs(across) + max(along - reach, 0.0) + max(-along, 0.0));
    }
    return 1.0 - smoothstep(0.011, 0.011 + soft, least);
}

static float4 litColor(MuseumOut in, bool front, constant MuseumFrame &frame, const device MuseumItem &item,
                       depth2d<float> shadow) {
    float3 base = in.color * item.color.rgb;
    float3 spark = in.color * item.glow.rgb;
    if (item.glow.w > 1.5) {
        base = wallColor(in.local, item);
        spark = wallDots(in.local) * item.glow.rgb;
    }
    return aged(lit(base, in, front, frame, item, shadow) + spark, frame);
}

fragment float4 museumLit(MuseumOut in [[stage_in]], bool front [[front_facing]],
                          constant MuseumFrame &frame [[buffer(1)]], const device MuseumItem *items [[buffer(2)]],
                          depth2d<float> shadow [[texture(0)]]) {
    return litColor(in, front, frame, items[in.item], shadow);
}

/// 注水中的造景：水面以上不畫。分開一支，平常的才不會因為 discard 變慢。
fragment float4 museumCutLit(MuseumOut in [[stage_in]], bool front [[front_facing]],
                             constant MuseumFrame &frame [[buffer(1)]], const device MuseumItem *items [[buffer(2)]],
                             depth2d<float> shadow [[texture(0)]]) {
    float4 color = litColor(in, front, frame, items[in.item], shadow);
    if (in.world.y > items[in.item].cut.x) { discard_fragment(); }
    return color;
}

/// 圓角磚配細縫。一張圖 256 點、四塊磚。
fragment float4 museumTile(MuseumOut in [[stage_in]], bool front [[front_facing]],
                           constant MuseumFrame &frame [[buffer(1)]], const device MuseumItem *items [[buffer(2)]],
                           depth2d<float> shadow [[texture(0)]]) {
    const device MuseumItem &item = items[in.item];
    float2 p = in.uv * item.extra.xy * 256.0;
    float soft = max(length(fwidth(p)) * 0.7, 0.5);
    float2 q = abs(fract(p / 128.0) * 128.0 - 64.0) - (61.0 - 15.36);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 15.36;
    float3 base = mix(item.a.rgb, item.b.rgb, smoothstep(-soft, soft, d)) * item.color.rgb;
    return aged(lit(base, in, front, frame, item, shadow), frame);
}

/// 缸底。
fragment float4 museumBed(MuseumOut in [[stage_in]], bool front [[front_facing]],
                          constant MuseumFrame &frame [[buffer(1)]], const device MuseumItem *items [[buffer(2)]],
                          depth2d<float> shadow [[texture(0)]]) {
    const device MuseumItem &item = items[in.item];
    return aged(lit(bedColor(in.uv, item), in, front, frame, item, shadow) + bedSpark(in.uv, item), frame);
}

// ---------------------------------------------------------------- 不吃光的

fragment float4 museumFlat(MuseumOut in [[stage_in]], const device MuseumItem *items [[buffer(2)]]) {
    const device MuseumItem &item = items[in.item];
    if (item.extra.x < 0.0) {
        // 水面的一圈水紋：借一片平面畫一個環。大小和濃淡在 Museum3DTankMoves.swift 算好了。
        float r = length(in.uv * 2.0 - 1.0);
        float soft = max(fwidth(r), 0.04);
        float ring = 1.0 - smoothstep(0.0, soft, abs(r - 0.86) - 0.06);
        return shown(item.color.rgb, ring * item.color.w);
    }
    if (item.cut.y > 0.0) {
        // 壞掉的缸的玻璃：蒙一層灰，上面幾條裂痕。每一片照自己的位置裂得不一樣，修的時候慢慢淡掉。
        float seed = dot(item.model[3].xyz, float3(1.3, 0.7, 2.1));
        float crack = cracks(in.local.xy, seed) * item.cut.y;
        return shown(mix(in.color * item.color.rgb, float3(0.72), crack), max(item.color.w, crack * 0.75));
    }
    return shown(in.color * item.color.rgb, item.color.w);
}

/// 玻璃左上角的一條白和一點白。圖是 256×128。
fragment float4 museumGlare(MuseumOut in [[stage_in]], const device MuseumItem *items [[buffer(2)]]) {
    const device MuseumItem &item = items[in.item];
    float2 p = float2(in.uv.x * 256.0, (1.0 - in.uv.y) * 128.0);
    float2 soft = max(fwidth(p) * 0.7, 0.5);
    float s = max(soft.x, soft.y);
    float2 q = p - float2(28.5, clamp(p.y, 22.5, 71.5));
    float line = 1.0 - smoothstep(-s, s, length(q) - 6.5);
    float point = 1.0 - smoothstep(-s, s, distance(p, float2(28.5, 94.0)) - 6.5);
    return shown(float3(1.0), max(line, point) * item.color.w);
}

/// 缸裡的水：上淺下深。盒子是一單位高。
fragment float4 museumWater(MuseumOut in [[stage_in]], const device MuseumItem *items [[buffer(2)]]) {
    const device MuseumItem &item = items[in.item];
    float k = smoothstep(0.0, 1.0, in.local.y + 0.5);
    return shown(mix(item.b.rgb, item.a.rgb, k), mix(0.26, 0.14, k));
}

/// 晚上缸透出來落在地上的光。加上去，不蓋掉地板。
fragment float4 museumPool(MuseumOut in [[stage_in]], const device MuseumItem *items [[buffer(2)]]) {
    const device MuseumItem &item = items[in.item];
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
