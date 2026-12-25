// 看魚：一缸的近看。照 design/aquarium/museum-app/look.js 一條一條搬過來，數字不要單獨改。
// 點用 MuseumShaders.metal 的那幾支，frame.view 換成有遠近的鏡頭，frame.sunView 換成上面那盞聚光燈。
#include "MuseumShared.h"

// ---------------------------------------------------------------- 跟 MuseumLookRenderer.swift 共用的排列，要一起改

struct MuseumShow {
    float4x4 mirror;        // 世界 → 倒影那張圖
    float4 camera;          // xyz 眼睛，w 不用
    float4 forward;         // xyz 看的方向，w 霧從多遠開始
    float4 spot;            // xyz 聚光燈的位置，w 霧到多遠全滿
    float4 aim;             // xyz 從照的地方往燈，w 光圈最外面的 cos
    float4 key;             // rgb 聚光燈，w 光圈裡面全亮的 cos
    float4 front;           // xyz 方向
    float4 frontColor;
    float4 rim;
    float4 rimColor;
    float4 sky;
    float4 ground;
    float4 fog;             // 這個是 sRGB
    float4 box;             // xyz 缸寬、高、深
    float4 lit;
    float4 glow;            // 地板上的水光
    float4 floorDark;
    float4 low;
    float4 top;
};

struct LookOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    uint item [[flat]];
};

/// 波光。
static float ripple(float2 p, float t) {
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        float f = float(i);
        p += float2(sin(p.y * 1.35 + t + f * 1.7), cos(p.x * 1.25 - t * 0.8 + f * 2.1)) * 0.55;
        v += abs(sin(p.x * 1.1 + p.y * 0.9));
    }
    return pow(max(1.0 - v / 4.0, 0.0), 3.0);
}

/// 越後面越像水的顏色。在 sRGB 上混，跟 three.js 一樣。
static float4 fogged(float4 color, float3 world, constant MuseumShow &show) {
    float deep = dot(world - show.camera.xyz, show.forward.xyz);
    return float4(mix(color.rgb, show.fog.rgb * color.a, smoothstep(show.forward.w, show.spot.w, deep)), color.a);
}

/// 加上去，不蓋掉後面。
static float4 added(float3 color, float alpha) {
    return float4(toSRGB(color) * alpha, 0.0);
}

// ---------------------------------------------------------------- 有模型的東西

static float3 lookLight(float3 base, MuseumOut in, bool front, constant MuseumFrame &frame,
                        constant MuseumShow &show, const device MuseumItem &item, depth2d<float> shadow) {
    float3 straight = normalize(in.normal);
    float3 n = front != (item.extra.w > 0.5) ? straight : -straight;
    float rough = roughness(straight, item.a.w);
    float3 v = normalize(show.camera.xyz - in.world);
    float3 l = normalize(show.spot.xyz - in.world);
    float cone = smoothstep(show.aim.w, show.key.w, dot(l, show.aim.xyz));
    float3 key = 0.0;
    if (cone > 0.0) {
        float4 q = frame.sunView * float4(in.world, 1.0);
        float2 u = q.xy / q.w * 0.5 + 0.5;
        float3 wave = float3(0.6, 0.62, 0.62)
            + float3(1.1, 1.2, 1.15) * smoothstep(0.12, 0.42, ripple(u * 11.0, frame.eye.w * 0.8));
        float sun = 1.0;
        if (item.b.w > 0.5) {
            float4 p = frame.sunView * float4(in.world + straight * 0.04, 1.0);
            sun = shaded(p.xyz / p.w, 0.002, 5.0 / 1024.0, shadow);
        }
        key = show.key.rgb * wave * cone * sun;
    }
    float3 around = mix(show.ground.rgb, show.sky.rgb, 0.5 * n.y + 0.5);
    return base / M_PI_F * around + beam(base, rough, n, v, l, key)
        + beam(base, rough, n, v, show.front.xyz, show.frontColor.rgb)
        + beam(base, rough, n, v, show.rim.xyz, show.rimColor.rgb);
}

fragment float4 lookLit(MuseumOut in [[stage_in]], bool front [[front_facing]],
                        constant MuseumFrame &frame [[buffer(1)]], const device MuseumItem *items [[buffer(2)]],
                        constant MuseumShow &show [[buffer(5)]], depth2d<float> shadow [[texture(0)]]) {
    const device MuseumItem &item = items[in.item];
    float3 base = item.fin.w > 0.5 ? item.color.rgb : in.color * item.color.rgb;
    float3 spark = in.color * item.glow.rgb;
    if (item.glow.w > 1.5) {
        base = wallColor(in.local, item);
        spark = wallDots(in.local) * item.glow.rgb;
    }
    float4 color = shown(lookLight(base, in, front, frame, show, item, shadow) + spark, 1.0);
    return item.tip.w > 0.5 ? color : fogged(color, in.world, show);
}

fragment float4 lookBed(MuseumOut in [[stage_in]], bool front [[front_facing]],
                        constant MuseumFrame &frame [[buffer(1)]], const device MuseumItem *items [[buffer(2)]],
                        constant MuseumShow &show [[buffer(5)]], depth2d<float> shadow [[texture(0)]]) {
    const device MuseumItem &item = items[in.item];
    float3 bed = lookLight(bedColor(in.uv, item), in, front, frame, show, item, shadow) + bedSpark(in.uv, item);
    float4 color = shown(bed, 1.0);
    return fogged(color, in.world, show);
}

fragment float4 lookFlat(MuseumOut in [[stage_in]], const device MuseumItem *items [[buffer(2)]],
                         constant MuseumShow &show [[buffer(5)]]) {
    const device MuseumItem &item = items[in.item];
    float4 color = shown(item.color.rgb, item.color.w);
    return item.tip.w > 0.5 ? color : fogged(color, in.world, show);
}

// ---------------------------------------------------------------- 遠處的館：圍一圈的圖

vertex LookOut lookRoomVertex(uint vid [[vertex_id]], constant MuseumFrame &frame [[buffer(1)]]) {
    const float2 corners[6] = { float2(0, 0), float2(1, 0), float2(0, 1), float2(1, 0), float2(1, 1), float2(0, 1) };
    float2 c = corners[vid % 6];
    float u = (float(vid / 6) + c.x) / 48.0;
    float angle = u * 2.0 * M_PI_F;
    LookOut out;
    out.world = float3(sin(angle) * 15.0, 2.0 - 7.5 + c.y * 15.0, cos(angle) * 15.0);
    out.position = frame.view * float4(out.world, 1.0);
    out.normal = 0.0;
    out.uv = float2(u * 2.0, 1.0 - c.y);
    out.item = 0;
    return out;
}

fragment float4 lookRoom(LookOut in [[stage_in]], texture2d<float> room [[texture(1)]]) {
    constexpr sampler around(coord::normalized, address::repeat, filter::linear);
    return float4(room.sample(around, in.uv).rgb, 1.0);
}

// ---------------------------------------------------------------- 平面：一單位的方塊，大小和方向在 model

vertex LookOut lookPlaneVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                               constant MuseumFrame &frame [[buffer(1)]],
                               const device MuseumItem *items [[buffer(2)]]) {
    const float2 corners[6] = { float2(0, 0), float2(1, 0), float2(0, 1), float2(1, 0), float2(1, 1), float2(0, 1) };
    float2 c = corners[vid % 6];
    float4x4 model = items[iid].model;
    LookOut out;
    out.world = (model * float4(c - 0.5, 0.0, 1.0)).xyz;
    out.position = frame.view * float4(out.world, 1.0);
    out.normal = model[2].xyz;
    out.uv = c;
    out.item = iid;
    return out;
}

/// 地板：一整片素色，映出缸的倒影，越遠越糊。
fragment float4 lookFloor(LookOut in [[stage_in]], constant MuseumFrame &frame [[buffer(1)]],
                          constant MuseumShow &show [[buffer(5)]], texture2d<float> mirror [[texture(1)]]) {
    constexpr sampler soft(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    float3 w = in.world;
    float wide = length(w.xz);
    if (wide > 14.9) { discard_fragment(); }
    float t = frame.eye.w;
    float4 q = show.mirror * float4(w, 1.0);
    float2 u = q.xy / q.w * 0.5 + 0.5;
    float d = length(max(abs(w.xz) - (show.box.xz / 2.0 + 0.1), 0.0));
    float s = 0.007 + d * 0.007;
    u.x += sin(w.z * 3.0 + w.x + t * 0.7) * 0.0025;
    float3 r = 0.0;
    for (int i = -3; i <= 3; i++) {
        float2 at = u + float2(0.0, float(i) * s);
        r += toLinear(mirror.sample(soft, float2(at.x, 1.0 - at.y), level(2.4 + d * 0.4)).rgb);
    }
    r /= 7.0;
    float3 c = show.floorDark.rgb
        + show.glow.rgb * (exp(-d * 1.9) * 0.42 + exp(-d * 0.6) * 0.1) * (0.85 + 0.5 * ripple(w.xz * 0.8, t * 0.5))
        + r * r * 0.5 * exp(-d * 0.2) + r * 0.8 * exp(-d * 0.2);
    return shown(mix(c, show.low.rgb, smoothstep(4.5, 13.0, wide)), 1.0);
}

/// 水面的波光。
fragment float4 lookTop(LookOut in [[stage_in]], constant MuseumFrame &frame [[buffer(1)]],
                        constant MuseumShow &show [[buffer(5)]]) {
    float r = smoothstep(0.12, 0.6, ripple(in.world.xz * 1.7, frame.eye.w * 0.7));
    return added(mix(show.lit.rgb, float3(1.0), r), 0.2 + r * 0.6);
}

/// 從水面斜斜照下來的光束。
fragment float4 lookBeam(LookOut in [[stage_in]], constant MuseumFrame &frame [[buffer(1)]],
                         constant MuseumShow &show [[buffer(5)]]) {
    float3 w = in.world;
    float t = frame.eye.w;
    if (abs(w.x) > show.box.x / 2.0 - 0.05 || abs(w.z) > show.box.z / 2.0 - 0.05) { discard_fragment(); }
    float y = saturate((w.y - 0.15) / (show.box.y - 0.25));
    float s = w.x * 0.9 + w.z * 0.7 - (1.0 - y) * 0.55;
    float a = sin(s * 3.7 + t * 0.2) * sin(s * 1.9 - t * 0.12 + 1.3) + 0.35 * sin(s * 7.3 - t * 0.26 + w.z * 2.0);
    a = smoothstep(0.1, 1.1, a);
    float much = a * 0.34 * pow(max(y, 0.0001), 0.8) * (1.0 - smoothstep(0.94, 1.0, y));
    return added(mix(show.lit.rgb, float3(1.0, 0.98, 0.88), 0.4), much);
}

/// 缸背後的一圈光。
fragment float4 lookHalo(LookOut in [[stage_in]], constant MuseumShow &show [[buffer(5)]]) {
    float2 u = in.uv * 2.0 - 1.0;
    float r = length(max(abs(u) - float2(0.36, 0.22), 0.0) / float2(0.64, 0.78));
    return added(show.lit.rgb, pow(max(0.0, 1.0 - r), 2.4) * 0.2);
}

/// 玻璃上的反光，只畫朝著鏡頭的那幾面。
fragment float4 lookPane(LookOut in [[stage_in]], constant MuseumShow &show [[buffer(5)]]) {
    float3 w = in.world;
    float3 n = normalize(in.normal);
    float3 e = normalize(show.camera.xyz - w);
    if (dot(e, n) <= 0.0) { discard_fragment(); }
    float2 along = float2(abs(n.z), -n.x);
    float tall = show.box.y;
    float s = dot(w.xz, along) + (w.y - tall * 0.5) * 0.55 - dot(show.camera.xz, along) * 0.16;
    float y = saturate(w.y / tall);
    float b = smoothstep(0.0, 0.16, s + 0.95) * (1.0 - smoothstep(0.36, 0.52, s + 0.95))
        + 0.6 * smoothstep(0.0, 0.06, s + 0.3) * (1.0 - smoothstep(0.1, 0.16, s + 0.3))
        + 0.8 * smoothstep(0.0, 0.1, s - 1.2) * (1.0 - smoothstep(0.3, 0.42, s - 1.2));
    float f = pow(max(0.0, 1.0 - abs(dot(e, n))), 3.0);
    return added(float3(0.78, 0.9, 1.0), b * 0.13 * smoothstep(0.05, 0.9, y) + f * 0.16);
}

/// 圓氣泡，左上角一點亮。
fragment float4 lookBubble(LookOut in [[stage_in]], const device MuseumItem *items [[buffer(2)]]) {
    float2 p = in.uv * 2.0 - 1.0;
    if (length(p) > 1.0) { discard_fragment(); }
    float bright = 1.0 - step(0.24, length(p - float2(-0.3, 0.34)));
    return shown(float3(1.0), mix(0.42, 0.95, bright) * items[in.item].color.w);
}

// ---------------------------------------------------------------- 四周壓暗

vertex LookOut lookVeilVertex(uint vid [[vertex_id]]) {
    LookOut out;
    out.uv = float2(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0);
    out.position = float4(out.uv, 0.0, 1.0);
    out.world = 0.0;
    out.normal = 0.0;
    out.item = 0;
    return out;
}

fragment float4 lookVeil(LookOut in [[stage_in]], constant MuseumShow &show [[buffer(5)]]) {
    float r = length((in.uv - float2(0.0, 0.02)) * float2(0.62, 0.86));
    return shown(show.top.rgb, smoothstep(0.45, 1.12, r) * 0.72);
}
