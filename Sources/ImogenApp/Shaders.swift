let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct FSOut {
    float4 position [[position]];
    float2 uv;
};

vertex FSOut fullscreenVertex(uint vid [[vertex_id]]) {
    const float2 pos[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    FSOut o;
    o.position = float4(pos[vid], 0, 1);
    o.uv = pos[vid] * 0.5 + 0.5;
    o.uv.y = 1.0 - o.uv.y;
    return o;
}

struct LightUniforms {
    float4 countModeFlip;          // lightCount, mode (0 modern, 1 crt, 2 micro), flipX, 0
    float4 ambientAndSkylights;    // ambR, ambG, ambB, skyX0
    float4 skylightExtra;          // skyX1, time, 0, 0
    float4 lightPos[12];           // worldX, worldY (Y-up), radius, intensity
    float4 lightCol[12];           // r, g, b, flicker
};

struct SpriteInstance {
    float4 posSize;
    float4 uv;
    float4 color;
    float4 extra; // x=rot, y=emissive, z=specular, w=litMode (1 = 2.5D normal-mapped dynamic lighting)
};

struct SpriteOut {
    float4 position [[position]];
    float2 uv;
    float2 worldPos;
    float4 color;
    float4 extra; // x=signX (+1 or -1), y=emissive, z=specular, w=litMode
};

vertex SpriteOut spriteVertex(
    uint vid [[vertex_id]],
    uint iid [[instance_id]],
    const device SpriteInstance* inst [[buffer(0)]],
    constant float4& xform [[buffer(1)]]
) {
    const float2 corners[4] = { float2(-0.5, -0.5), float2(0.5, -0.5), float2(-0.5, 0.5), float2(0.5, 0.5) };
    SpriteInstance s = inst[iid];
    float2 local = corners[vid] * s.posSize.zw;
    float rot = s.extra.x;
    if (rot != 0.0) {
        float c = cos(rot), si = sin(rot);
        local = float2(local.x * c - local.y * si, local.x * si + local.y * c);
    }
    float2 world = s.posSize.xy + local;
    SpriteOut o;
    o.position = float4((world - xform.xy) * xform.zw, 0, 1);
    float2 uvs[4] = { s.uv.xw, s.uv.zw, s.uv.xy, s.uv.zy };
    o.uv = uvs[vid];
    o.worldPos = world;
    o.color = s.color;
    float signX = s.posSize.z < 0.0 ? -1.0 : 1.0;
    o.extra = float4(signX, s.extra.y, s.extra.z, s.extra.w);
    return o;
}

fragment float4 spriteFragment(
    SpriteOut in [[stage_in]],
    texture2d<float> albedoAtlas [[texture(0)]],
    texture2d<float> normalAtlas [[texture(1)]],
    sampler s [[sampler(0)]],
    constant LightUniforms& lu [[buffer(0)]]
) {
    float4 base = albedoAtlas.sample(s, in.uv) * in.color;
    if (base.a < 0.01) { return base; }

    int mode = int(lu.countModeFlip.y + 0.5);
    // Authentic 1986 BBC Micro Mode 4 output or unlit HUD/particles: bypass 2.5D shading
    if (mode == 2 || in.extra.w < 0.5) {
        return base;
    }

    float3 nSample = normalAtlas.sample(s, in.uv).xyz * 2.0 - 1.0;
    nSample.x *= in.extra.x;
    float3 N = normalize(float3(nSample.xy * 0.92, max(0.28, nSample.z)));

    // Warm-neutral museum/chamber key light so character colors (blue wizard robes, fur, leather) stay vivid
    float3 amb = lu.ambientAndSkylights.xyz;
    float3 keyDir = normalize(float3(-0.24, 0.86, 0.45));
    float keyDiff = max(dot(N, keyDir), 0.0);
    float3 lit = base.rgb * (amb + float3(0.22, 0.20, 0.18) * keyDiff);

    int nLights = min(12, int(lu.countModeFlip.x + 0.5));
    float3 viewDir = float3(0.0, 0.0, 1.0);
    float specAmt = in.extra.z;
    for (int i = 0; i < nLights; i++) {
        float4 lp = lu.lightPos[i];
        float3 lc = lu.lightCol[i].rgb * lp.w;
        float2 d2 = lp.xy - in.worldPos;
        float dist = length(d2);
        if (dist > lp.z) { continue; }
        float att = 1.0 - dist / lp.z;
        att = att * att;
        float3 L = normalize(float3(d2, 72.0));
        float wrap = clamp((dot(N, L) + 0.25) / 1.25, 0.0, 1.0);
        lit += base.rgb * lc * (wrap * 0.58 * att);
        float3 H = normalize(L + viewDir);
        float spec = pow(max(dot(N, H), 0.0), 32.0) * specAmt;
        lit += lc * spec * 0.75 * att * base.a;
    }

    // Gentle warm silhouette rim + HDR emissive magic/flame boost
    float rim = pow(1.0 - clamp(N.z, 0.0, 1.0), 2.8) * 0.14;
    lit += base.rgb * rim * float3(1.0, 0.88, 0.70);
    lit += base.rgb * in.extra.y;
    return float4(lit, base.a);
}

// ---------------------------------------------------------------- Gothic Cathedral Cavern Backdrop

struct DungeonUniforms {
    float4 cam;       // cx, cy, viewW, viewH
    float4 params;    // time, theme (0..4), mode (0 modern, 1 crt, 2 micro), 0
    float4 arenaUV;   // minU, minV, maxU, maxV
    float4 rockTint;
    float4 glowTint;
    LightUniforms lights;
};

float hash21(float2 p) {
    p = fract(p * float2(127.1, 311.7));
    p += dot(p, p + 34.43);
    return fract(p.x * p.y);
}

float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i), b = hash21(i + float2(1, 0)), c = hash21(i + float2(0, 1)), d = hash21(i + float2(1, 1));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(float2 p) {
    float v = 0.0, amp = 0.5;
    for (int i = 0; i < 4; i++) {
        v += amp * noise(p);
        p *= 2.05;
        amp *= 0.5;
    }
    return v;
}

fragment float4 dungeonFragment(FSOut in [[stage_in]], constant DungeonUniforms& u [[buffer(0)]]) {
    float2 ndc = float2(in.uv.x * 2.0 - 1.0, 1.0 - in.uv.y * 2.0);
    float2 w = u.cam.xy + ndc * (u.cam.zw * 0.5);
    int mode = int(u.params.z + 0.5);
    float t = u.params.x;

    bool outside = in.uv.x < u.arenaUV.x || in.uv.x > u.arenaUV.z || in.uv.y < u.arenaUV.y || in.uv.y > u.arenaUV.w;
    if (outside || w.x < 0.0 || w.x > 640.0 || w.y < 0.0 || w.y > 512.0) {
        if (mode == 2) {
            return float4(0.0, 0.0, 0.0, 1.0);
        }
        float2 guv = float2(in.uv.x * u.cam.z / 48.0, in.uv.y * u.cam.w / 48.0);
        float2 cell = abs(fract(guv) - 0.5);
        float line = 1.0 - smoothstep(0.48, 0.50, max(cell.x, cell.y));
        float3 surround = float3(0.014, 0.015, 0.020) + u.glowTint.rgb * (0.008 * (1.0 - line));
        return float4(surround, 1.0);
    }

    // Authentic 1986 BBC Micro Mode 4: iconic bright phosphor cyan playfield (#8BFDFF -> linear)
    if (mode == 2) {
        return float4(0.258, 0.982, 1.0, 1.0);
    }

    // Modern HD / CRT: Crystal-Clear Warm Carved Gothic Stonework (zero foggy streaks or mist)
    float2 bw = float2(w.x * 0.022, w.y * 0.044);
    float row = floor(bw.y);
    float shift = fmod(row, 2.0) * 0.5;
    float2 bcell = fract(float2(bw.x + shift, bw.y));
    float mortar = min(min(bcell.x, 1.0 - bcell.x), min(bcell.y, 1.0 - bcell.y));
    float stoneMask = smoothstep(0.018, 0.08, mortar);
    float tex = fbm(w * 0.038) * 0.65 + fbm(w * 0.12) * 0.35;

    float3 stoneBase = u.rockTint.rgb * (0.42 + 0.36 * tex) * mix(0.68, 1.0, stoneMask);
    // Subtle recessed gothic cathedral bays & pilasters every 160 px
    float rib = exp(-pow(abs(fmod(w.x + 80.0, 160.0) - 80.0) / 15.0, 2.0));
    stoneBase *= (1.0 - 0.24 * rib);

    // Subtle arched alcove depth around skylightX positions (recessed warm shadow, no blurry streaks)
    float alcove = 0.0;
    float sx[2] = { u.lights.ambientAndSkylights.w, u.lights.skylightExtra.x };
    for (int k = 0; k < 2; k++) {
        float wx = sx[k];
        float dx = abs(w.x - wx);
        float dy = w.y - 295.0;
        bool inArch = (dx < 34.0 && w.y > 210.0 && w.y < 340.0) ||
                      (dy > 0.0 && length(float2(dx, dy - 45.0)) < 34.0);
        if (inArch && dx < 34.0 && w.y < 385.0) {
            alcove = max(alcove, smoothstep(34.0, 12.0, dx));
        }
    }
    stoneBase *= (1.0 - 0.26 * alcove);

    // Crisp warm stone wall illumination from room torches (kept recessed behind heroes)
    float3 wallLit = stoneBase * float3(0.32, 0.30, 0.28);
    int nLights = min(12, int(u.lights.countModeFlip.x + 0.5));
    for (int i = 0; i < nLights; i++) {
        float4 lp = u.lights.lightPos[i];
        float3 lc = u.lights.lightCol[i].rgb * lp.w;
        float d = length(w - lp.xy);
        if (d < lp.z * 1.1) {
            float fall = pow(max(0.0, 1.0 - d / (lp.z * 1.1)), 2.2);
            wallLit += stoneBase * lc * fall * 0.65;
        }
    }

    return float4(wallLit, 1.0);
}

// ---------------------------------------------------------------- Bloom & Composite

fragment float4 bloomPrefilter(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]], sampler s [[sampler(0)]]) {
    float3 c = src.sample(s, in.uv).rgb;
    float l = dot(c, float3(0.2126, 0.7152, 0.0722));
    float soft = clamp((l - 1.20) / 0.55, 0.0, 1.0);
    return float4(c * soft * soft, 1.0);
}

fragment float4 bloomDown(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]], sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 o = p.xy * 1.3;
    float3 c = src.sample(s, in.uv).rgb * 0.25;
    c += (src.sample(s, in.uv + float2(-o.x, -o.y)).rgb + src.sample(s, in.uv + float2(o.x, -o.y)).rgb +
          src.sample(s, in.uv + float2(-o.x, o.y)).rgb  + src.sample(s, in.uv + float2(o.x, o.y)).rgb) * 0.1875;
    return float4(c, 1.0);
}

fragment float4 bloomUp(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]], sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 o = p.xy * 1.4;
    float3 c = (src.sample(s, in.uv + float2(-o.x, -o.y)).rgb + src.sample(s, in.uv + float2(o.x, -o.y)).rgb +
                src.sample(s, in.uv + float2(-o.x, o.y)).rgb  + src.sample(s, in.uv + float2(o.x, o.y)).rgb) * 0.25;
    return float4(c * p.z, 1.0);
}

float3 aces(float3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

struct CompositeU {
    float4 a;       // mode (0 modern, 1 crt, 2 micro), bloom, time, fade
    float4 res;     // w, h, 0, 0
    float4 flash;   // r, g, b, 0
    float4 arenaUV; // minU, minV, maxU, maxV
};

fragment float4 compositeFragment(FSOut in [[stage_in]],
                                  texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]],
                                  sampler s [[sampler(0)]],
                                  constant CompositeU& u [[buffer(0)]]) {
    float2 uv = in.uv;
    int mode = int(u.a.x + 0.5);
    bool inArena = uv.x >= u.arenaUV.x && uv.x <= u.arenaUV.z && uv.y >= u.arenaUV.y && uv.y <= u.arenaUV.w;

    if (mode == 2) {
        // Bypass ACES so authentic BBC Micro Yellow (#FEFB39) & Cyan (#8BFDFF) stay razor-pure
        float3 col = clamp(scene.sample(s, uv).rgb, 0.0, 1.0) * u.a.w;
        return float4(col, 1.0);
    }

    if (mode == 1 && inArena) {
        float2 c = (uv - 0.5) * 2.0;
        uv = 0.5 + (c * (1.0 + 0.024 * dot(c, c))) * 0.5;
    }

    float3 hdr = scene.sample(s, uv).rgb + bloom.sample(s, uv).rgb * u.a.y;
    hdr += u.flash.rgb;

    float3 col = aces(hdr);
    if (mode == 1 && inArena) {
        float scan = 0.84 + 0.16 * sin(uv.y * u.res.y * 3.14159);
        float px = fmod(floor(uv.x * u.res.x), 3.0);
        float3 mask = px < 1.0 ? float3(1.06, 0.90, 0.90) : (px < 2.0 ? float3(0.90, 1.06, 0.90) : float3(0.90, 0.90, 1.06));
        col *= scan * mask * 1.08;
    }

    float vig = smoothstep(1.40, 0.42, length(uv - 0.5) * 1.35);
    col *= mix(0.94, 1.0, vig);
    col *= u.a.w;
    return float4(col, 1.0);
}
"""
