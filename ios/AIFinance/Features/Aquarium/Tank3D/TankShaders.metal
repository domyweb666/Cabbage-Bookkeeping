// 主畫面 3D 轉盤魚缸的著色器。長相照 design/aquarium/home-3d/tank.js 的 ring 模式一條一條搬過來，數字不要單獨改。
// 顏色都直接在 sRGB 數值上算（畫布是 bgra8Unorm），輸出一律是乘過 alpha 的顏色。
#include <metal_stdlib>
using namespace metal;

// ---------------------------------------------------------------- 跟 TankRenderer.swift 共用的排列
// 兩邊只用 float4 和 float4x4，每一格都是 16 的倍數，不會有對不齊的空隙。改這裡就要一起改 Swift 那邊。

/// 頂點：Swift 的 Tank3DVertex 和 TankMeshes 做的盒子。float3 在這裡佔 16，一個頂點 48。
struct TankVertex {
    float3 position;
    float3 normal;
    float3 color;       // 水和玻璃的盒子把 uv 放在 color.xy
};

/// 整個畫面共用（96 位元組）。Swift：TankFrameUniforms
struct TankFrameUniforms {
    float4x4 viewProjection;
    float4 eye;         // xyz 眼睛的位置，w 時間（秒）
    float4 background;  // rgb 背景色，w 深色是 1
};

/// 一個方塊模型（96 位元組）。Swift：TankVoxelInstance
struct TankVoxelInstance {
    float4x4 model;
    float4 place;       // xyz 在缸裡的位置（算焦散用），w 水面高度
    float4 motion;      // x 擺尾幅度，y 相位，z 水草擺幅，w 往背景色淡多少
};

/// 一缸的水、泡泡、玻璃、影子（96 位元組）。Swift：TankWaterUniforms
struct TankWaterUniforms {
    float4x4 model;
    float4 water;       // x 水面高度，y 晃動，z 水花的波，w 往背景色淡多少
    float4 extra;       // xy 水花的位置（x、z），z 泡泡一個單位幾個像素，w 泡泡錯開多少
};

/// 一塊水花（16 位元組）。Swift：SIMD4<Float>，xyz 位置、w 大小。

// ---------------------------------------------------------------- 共用的小算式

/// 跟 smoothstep 一樣，但起點可以比終點大（Metal 內建的不保證）。
static float ramp(float from, float to, float x) {
    float t = saturate((x - from) / (to - from));
    return t * t * (3.0 - 2.0 * t);
}

/// 轉法線用：只拿旋轉，模型只有等比縮放。
static float3 turned(float4x4 model, float3 normal) {
    return normalize((model * float4(normal, 0.0)).xyz);
}

/// 混合前先夾在 0…1，再乘上 alpha。
static float4 blended(float3 color, float alpha) {
    float a = saturate(alpha);
    return float4(saturate(color) * a, a);
}

/// 水面的高低：兩道慢浪、晃動的斜面、水花往外的一圈。
static float wave(float2 p, float time, float slosh, float hit, float2 at) {
    float d = distance(p, at);
    return sin(p.x * 0.9 + time * 1.7) * 0.07
        + sin(p.y * 1.3 - time * 1.3 + p.x * 0.4) * 0.05
        + slosh * p.x * 0.16
        + hit * sin(d * 2.6 - time * 11.0) * exp(-d * 0.45);
}

/// 焦散：水底晃動的光紋。
static float caustics(float2 p, float time) {
    float2 i = p;
    float c = 0.0;
    for (int n = 0; n < 3; n++) {
        float t = time * 0.7 * (1.0 - 0.3 * float(n));
        i = p + float2(cos(t - i.x) + sin(t + i.y), sin(t - i.y) + cos(t + i.x));
        c += 1.0 / length(float2(p.x / (sin(i.x + t) / 0.05), p.y / (cos(i.y + t) / 0.05)));
    }
    c /= 3.0;
    c = 1.17 - pow(c, 1.4);
    return saturate(pow(abs(c), 8.0));
}

// ---------------------------------------------------------------- 方塊：佈景、魚、水草、底座

struct TankVoxelOut {
    float4 position [[position]];
    float3 color;
    float3 normal;
    float3 local;       // 在缸裡的位置
    float up;           // 朝上的面才有焦散
    float level [[flat]];
    float dim [[flat]];
};

vertex TankVoxelOut tankVoxelVertex(uint vid [[vertex_id]],
                                    uint iid [[instance_id]],
                                    const device TankVertex *vertices [[buffer(0)]],
                                    constant TankFrameUniforms &frame [[buffer(1)]],
                                    constant TankVoxelInstance *instances [[buffer(2)]]) {
    const TankVertex v = vertices[vid];
    constant TankVoxelInstance &one = instances[iid];
    float wag = one.motion.x;
    float phase = one.motion.y;
    float sway = one.motion.z;

    float3 p = v.position;
    // 魚尾：頭朝 +x，越後面甩得越開。
    float k = clamp(0.35 - p.x, 0.0, 3.0);
    p.z += sin(phase + p.x * 1.6) * k * k * wag;
    // 水草：越高擺得越開。
    float s = max(0.0, p.y);
    p.x += sin(phase + p.y * 0.8 + p.z) * s * s * sway;
    p.z += cos(phase * 0.8 + p.y * 0.7) * s * s * sway * 0.6;

    TankVoxelOut out;
    out.position = frame.viewProjection * (one.model * float4(p, 1.0));
    out.color = v.color;
    out.normal = turned(one.model, v.normal);
    out.local = p + one.place.xyz;
    out.up = v.normal.y;
    out.level = one.place.w;
    out.dim = one.motion.w;
    return out;
}

fragment float4 tankVoxelFragment(TankVoxelOut in [[stage_in]],
                                  constant TankFrameUniforms &frame [[buffer(1)]]) {
    const float3 sun = normalize(float3(-0.42, 0.8, 0.55));
    float d = max(dot(in.normal, sun), 0.0);
    float3 c = in.color * (0.70 + 0.46 * d + 0.10 * in.normal.y);
    c = mix(float3(dot(c, float3(0.3, 0.59, 0.11))), c, 1.16);
    if (in.local.y < in.level) {
        float q = caustics(in.local.xz * 0.55 + 20.0, frame.eye.w);
        c *= mix(float3(1.0), float3(0.80, 0.97, 1.03), saturate((in.level - in.local.y) / 9.0));
        c += in.color * q * max(in.up, 0.0) * 0.55;
    }
    c *= mix(1.0, 0.80, frame.background.w);
    return float4(saturate(mix(c, frame.background.rgb, in.dim)), 1.0);
}

// ---------------------------------------------------------------- 水：同一塊盒子畫兩次，先背面再正面

struct TankWaterOut {
    float4 position [[position]];
    float3 normal;
    float3 toEye;
    float3 local;
    float top;          // 頂面是 1
    float depth;        // 離水面多深
};

vertex TankWaterOut tankWaterVertex(uint vid [[vertex_id]],
                                    const device TankVertex *vertices [[buffer(0)]],
                                    constant TankFrameUniforms &frame [[buffer(1)]],
                                    constant TankWaterUniforms &tank [[buffer(2)]]) {
    const TankVertex v = vertices[vid];
    float time = frame.eye.w;
    float level = tank.water.x;
    float slosh = tank.water.y;
    float hit = tank.water.z;
    float2 at = tank.extra.xy;
    const float e = 0.05;

    float3 p = v.position;
    float3 n = v.normal;
    float2 spot = p.xz;
    float w = wave(spot, time, slosh, hit, at);
    // 盒子的 y 是 0…1：上面那圈跟著浪，下面貼著缸底。
    p.y = v.position.y > 0.5 ? level + w : 0.0;
    if (n.y > 0.5) {
        float dx = (wave(spot + float2(e, 0.0), time, slosh, hit, at) - w) / e;
        float dz = (wave(spot + float2(0.0, e), time, slosh, hit, at) - w) / e;
        n = normalize(float3(-dx, 1.0, -dz));
    }

    float4 world = tank.model * float4(p, 1.0);
    TankWaterOut out;
    out.position = frame.viewProjection * world;
    out.normal = turned(tank.model, n);
    out.toEye = normalize(frame.eye.xyz - world.xyz);
    out.local = p;
    out.top = step(0.5, v.normal.y);
    out.depth = level + w - p.y;
    return out;
}

static float4 waterColor(TankWaterOut in, constant TankFrameUniforms &frame, float dim, bool isBack) {
    float night = frame.background.w;
    float time = frame.eye.w;
    float3 hi = mix(float3(0.42, 0.86, 0.92), float3(0.13, 0.55, 0.66), night);
    float3 lo = mix(float3(0.05, 0.52, 0.74), float3(0.03, 0.20, 0.34), night);
    float d = saturate(in.depth / 7.0);
    float3 c = mix(hi, lo, pow(d, 0.75));
    float a = mix(0.07, 0.20, d);
    if (isBack) {
        // 背面幾乎不透明，帶一點從上面照下來的光柱。
        a = 0.92;
        float r = sin(in.local.x * 1.1 + sin(time * 0.3) * 2.0 + in.depth * 0.35) * 0.5 + 0.5;
        c += pow(r, 5.0) * 0.16 * (1.0 - d);
    }
    // 水面貼著玻璃的那條亮線。
    float line = ramp(0.13, 0.05, in.depth) * (1.0 - in.top);
    if (in.top > 0.5) {
        float f = pow(max(1.0 - abs(dot(in.normal, in.toEye)), 0.0), 2.0);
        c = mix(hi, float3(1.0), 0.18 + f * 0.45);
        a = 0.42 + f * 0.25;
        float3 sun = normalize(float3(-0.35, 0.75, -0.55));
        float s = pow(max(dot(reflect(-in.toEye, in.normal), sun), 0.0), 60.0);
        c += s * 0.9;
        a += s * 0.5;
    }
    c = mix(c, float3(1.0), line * 0.75);
    a = max(a, line * 0.85);
    return blended(mix(c, frame.background.rgb, dim), a);
}

fragment float4 tankWaterBackFragment(TankWaterOut in [[stage_in]],
                                      constant TankFrameUniforms &frame [[buffer(1)]],
                                      constant TankWaterUniforms &tank [[buffer(2)]]) {
    return waterColor(in, frame, tank.water.w, true);
}

fragment float4 tankWaterFrontFragment(TankWaterOut in [[stage_in]],
                                       constant TankFrameUniforms &frame [[buffer(1)]],
                                       constant TankWaterUniforms &tank [[buffer(2)]]) {
    return waterColor(in, frame, tank.water.w, false);
}

// ---------------------------------------------------------------- 玻璃：斜的反光條加四邊亮邊

struct TankGlassOut {
    float4 position [[position]];
    float3 normal;
    float3 toEye;
    float2 uv;
};

vertex TankGlassOut tankGlassVertex(uint vid [[vertex_id]],
                                    const device TankVertex *vertices [[buffer(0)]],
                                    constant TankFrameUniforms &frame [[buffer(1)]],
                                    constant TankWaterUniforms &tank [[buffer(2)]]) {
    const TankVertex v = vertices[vid];
    float4 world = tank.model * float4(v.position, 1.0);
    TankGlassOut out;
    out.position = frame.viewProjection * world;
    out.normal = turned(tank.model, v.normal);
    out.toEye = normalize(frame.eye.xyz - world.xyz);
    out.uv = v.color.xy;
    return out;
}

fragment float4 tankGlassFragment(TankGlassOut in [[stage_in]],
                                  constant TankFrameUniforms &frame [[buffer(1)]]) {
    float f = pow(max(1.0 - abs(dot(in.normal, in.toEye)), 0.0), 2.5);
    float s = in.uv.x * 0.8 + in.uv.y * 0.55;
    float k = ramp(0.30, 0.31, s) * ramp(0.42, 0.41, s) + 0.6 * ramp(0.45, 0.46, s) * ramp(0.49, 0.48, s);
    float2 e = min(in.uv, 1.0 - in.uv);
    float r = ramp(0.022, 0.0, min(e.x, e.y));
    float a = 0.015 + f * 0.26 + k * 0.10 * ramp(0.0, 0.5, in.uv.y) + r * 0.55;
    a *= mix(1.0, 0.6, frame.background.w);
    return blended(mix(float3(1.0), float3(0.75, 0.93, 1.0), r * 0.5), a);
}

// ---------------------------------------------------------------- 缸底下的軟影子

struct TankShadowOut {
    float4 position [[position]];
    float2 uv;          // 中心是 0，邊是 ±0.5
};

vertex TankShadowOut tankShadowVertex(uint vid [[vertex_id]],
                                      const device TankVertex *vertices [[buffer(0)]],
                                      constant TankFrameUniforms &frame [[buffer(1)]],
                                      constant TankWaterUniforms &tank [[buffer(2)]]) {
    const TankVertex v = vertices[vid];
    TankShadowOut out;
    out.position = frame.viewProjection * (tank.model * float4(v.position, 1.0));
    out.uv = v.color.xy;
    return out;
}

fragment float4 tankShadowFragment(TankShadowOut in [[stage_in]],
                                   constant TankFrameUniforms &frame [[buffer(1)]],
                                   constant TankWaterUniforms &tank [[buffer(2)]]) {
    float2 q = max(abs(in.uv) - float2(0.22, 0.20), float2(0.0));
    float a = ramp(0.27, 0.0, length(q));
    float3 c = mix(float3(0.10, 0.22, 0.30), float3(0.1, 0.5, 0.6), frame.background.w);
    return blended(c, a * a * 0.34 * (1.0 - tank.water.w));
}

// ---------------------------------------------------------------- 泡泡（點）

struct TankBubbleOut {
    float4 position [[position]];
    float size [[point_size]];
};

vertex TankBubbleOut tankBubbleVertex(uint vid [[vertex_id]],
                                      constant float4 *bubbles [[buffer(0)]],
                                      constant TankFrameUniforms &frame [[buffer(1)]],
                                      constant TankWaterUniforms &tank [[buffer(2)]]) {
    float3 p = bubbles[vid].xyz;    // y 是一開始在半路的哪裡
    float s = bubbles[vid].w;       // 大小
    float time = frame.eye.w;
    float k = fract(p.y + tank.extra.w + time * (0.10 + 0.05 * s));
    p.y = 0.8 + k * (tank.water.x - 0.9);
    p.x += sin(time * 2.0 + s * 20.0 + k * 9.0) * 0.12;
    TankBubbleOut out;
    out.position = frame.viewProjection * (tank.model * float4(p, 1.0));
    // 透視投影的 w 就是離鏡頭多遠。
    out.size = tank.extra.z * s * 0.30 * (0.5 + 0.5 * k) / max(out.position.w, 0.001);
    return out;
}

fragment float4 tankBubbleFragment(TankBubbleOut in [[stage_in]],
                                   float2 spot [[point_coord]],
                                   constant TankWaterUniforms &tank [[buffer(2)]]) {
    float2 p = spot - 0.5;
    float r = length(p) * 2.0;
    if (r > 1.0) {
        discard_fragment();
    }
    float a = ramp(0.55, 0.95, r) * 0.75 + 0.12;
    a += ramp(0.22, 0.1, length(p - float2(-0.16, -0.16))) * 0.9;
    return blended(float3(1.0), min(a, 1.0) * (1.0 - tank.water.w));
}

// ---------------------------------------------------------------- 掉魚濺起來的水花（小方塊，單一顏色）

struct TankSplashOut {
    float4 position [[position]];
};

vertex TankSplashOut tankSplashVertex(uint vid [[vertex_id]],
                                      uint iid [[instance_id]],
                                      const device TankVertex *vertices [[buffer(0)]],
                                      constant TankFrameUniforms &frame [[buffer(1)]],
                                      constant float4 *drops [[buffer(2)]]) {
    const TankVertex v = vertices[vid];
    float4 drop = drops[iid];
    TankSplashOut out;
    out.position = frame.viewProjection * float4(v.position * drop.w + drop.xyz, 1.0);
    return out;
}

fragment float4 tankSplashFragment() {
    return float4(0.788, 0.953, 0.980, 1.0);
}
