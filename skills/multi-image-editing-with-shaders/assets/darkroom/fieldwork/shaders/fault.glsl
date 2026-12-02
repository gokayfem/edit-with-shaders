// fault.glsl — Asymmetric braided volcanic lava flow with fanning base lobes,
// dark cooling crust plates, cracked incandescent fissures, and relief-grounded scattering.
// Single-image operator: uses only plate(uv), zone(uv), uSize + procedural math.
// Sources for the original operator and its retained techniques:
// - _ref_shader-skills/skills/shader-art-coding/glsl/hash.glsl:
//     pcgHash, pcg3d, uintToUnit, hash12, hash22
// - _ref_shader-skills/skills/shader-art-coding/glsl/noise.glsl:
//     quinticFade, latticeGradient, gradientNoise, fbm, ridgedFbm, turbulence
// - _ref_shader-skills/skills/shader-art-coding/glsl/color.glsl:
//     srgbToLinear, linearToSrgb, luminance, blackbody (Krystek 1985 Planckian-locus fit)
// - _ref_glsl-studies/terrain/lib/13_scoria_breach.glsl:
//     cells (fast 2x2 jittered Voronoi for blocky aa basalt crust plates & glowing fissures),
//     lava (sinuous domain-warped flank flow), raised lateral levees
// - _ref_glsl-studies/terrain/lib/19_rift_front.glsl:
//     blocks braided distributary channels (downslope thread & bifurcating wash geometry)
// - _ref_glsl-studies/minerals/lib/10_branching_manganese_stains.glsl:
//     segment (branching channel segment distance)

const float FL_TAU = 6.28318530718;

float fl_sat(float x) { return clamp(x, 0.0, 1.0); }

// --- Deterministic PCG hashes ---
uint fl_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

uvec3 fl_pcg3d(uvec3 v) {
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    v ^= v >> 16u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    return v;
}

float fl_uintToUnit(uint h)   { return float(h >> 8u) * (1.0 / 16777216.0); }
vec2  fl_uintToUnit2(uvec2 h) { return vec2(h >> 8u) * (1.0 / 16777216.0); }

float fl_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return fl_uintToUnit(fl_pcgHash(q.x + fl_pcgHash(q.y)));
}

vec2 fl_hash22(vec2 p) {
    ivec2 q = ivec2(floor(p));
    return fl_uintToUnit2(fl_pcg3d(uvec3(uint(q.x), uint(q.y), 0x2545u)).xy);
}

// --- Noise family ---
vec2 fl_quinticFade(vec2 f) { return f * f * f * (f * (f * 6.0 - 15.0) + 10.0); }

vec2 fl_latticeGradient(vec2 cell) {
    float a = FL_TAU * fl_hash12(cell);
    return vec2(cos(a), sin(a));
}

float fl_gradientNoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = fl_quinticFade(f);
    float va = dot(fl_latticeGradient(i), f);
    float vb = dot(fl_latticeGradient(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
    float vc = dot(fl_latticeGradient(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
    float vd = dot(fl_latticeGradient(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
    return mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}

float fl_fbm(vec2 p, int octaves) {
    const mat2 R = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < 5; i++) {
        if (i >= octaves) break;
        sum += amp * fl_gradientNoise(p);
        norm += amp;
        amp *= 0.5;
        p = 2.02 * (R * p) + vec2(17.13, -3.71);
    }
    return 1.4 * sum / norm;
}

float fl_ridgedFbm(vec2 p, int octaves) {
    const mat2 R = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 0.5, weight = 1.0, norm = 0.0;
    for (int i = 0; i < 4; i++) {
        if (i >= octaves) break;
        float n = 1.0 - abs(fl_gradientNoise(p) * 1.4);
        n *= n;
        sum += amp * n * weight;
        norm += amp;
        weight = clamp(n * 2.0, 0.0, 1.0);
        amp *= 0.5;
        p = 2.01 * (R * p) + vec2(17.13, -3.71);
    }
    return sum / norm;
}

float fl_turbulence(vec2 p, int octaves) {
    const mat2 R = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < 4; i++) {
        if (i >= octaves) break;
        sum += amp * abs(fl_gradientNoise(p));
        norm += amp;
        amp *= 0.5;
        p = 2.01 * (R * p) + vec2(17.13, -3.71);
    }
    return 1.4 * sum / norm;
}

// --- Fast 2x2 jittered Voronoi for cooling basalt crust plates & sharp cracks ---
// Returns vec3(F1, F2 - F1 crack distance, cellHash).
vec3 fl_cells(vec2 p) {
    vec2 b = floor(p), f = fract(p);
    float a = 8.0, c = 9.0, k = 0.0;
    for (int j = 0; j <= 1; j++) {
        for (int i = 0; i <= 1; i++) {
            vec2 o = vec2(float(i), float(j)) - step(f, vec2(0.5));
            vec2 id = b + o;
            vec2 h = fl_hash22(id);
            vec2 v = o + 0.14 + 0.72 * h - f;
            float d = dot(v, v);
            if (d < a) {
                c = a;
                a = d;
                k = h.x;
            } else {
                c = min(c, d);
            }
        }
    }
    return vec3(sqrt(a), sqrt(c) - sqrt(a), k);
}

// --- Color & Volcanic Blackbody Incandescence ---
vec3 fl_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 fl_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float fl_luma709(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// Physically grounded volcanic basaltic lava incandescence (deep crimson -> red-orange -> tight hot gold core)
vec3 fl_lavaColor(float t) {
    float x = fl_sat(t);
    vec3 c0 = vec3(0.24, 0.008, 0.001); // dark cooling ember
    vec3 c1 = vec3(0.86, 0.065, 0.004); // deep crimson lava
    vec3 c2 = vec3(1.00, 0.240, 0.014); // vivid molten red-orange
    vec3 c3 = vec3(1.00, 0.365, 0.029); // bright orange core
    vec3 c4 = vec3(1.00, 0.615, 0.132); // concentrated white-gold throat
    vec3 col = mix(c0, c1, smoothstep(0.00, 0.28, x));
    col = mix(col, c2, smoothstep(0.28, 0.58, x));
    col = mix(col, c3, smoothstep(0.58, 0.82, x));
    col = mix(col, c4, smoothstep(0.82, 1.00, x));
    return col;
}

float fl_smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / max(k, 1e-5);
    return min(a, b) - h * h * k * 0.25;
}

// --- Mountain cone silhouette & sky-rejection guard ---
float fl_coneEnvelope(vec2 p, vec3 srcLin) {
    float yDown = max(p.y + 1.0, 0.0);
    float halfW = 0.09 + 0.58 * yDown;
    float sideMask = 1.0 - smoothstep(halfW - 0.08, halfW + 0.05, abs(p.x - 0.02 * yDown));
    float topMask  = smoothstep(-0.92, -0.82, p.y);
    float botMask  = 1.0 - smoothstep(0.89, 1.01, p.y);

    float luma = fl_luma709(srcLin);
    float blueExcess = srcLin.b - max(srcLin.r, srcLin.g) * 0.92;
    float isSky = smoothstep(0.055, 0.125, luma) * smoothstep(0.010, 0.035, blueExcess);
    float upperZone = 1.0 - smoothstep(-0.35, 0.15, p.y);
    float rockMask = 1.0 - isSky * upperZone;

    return fl_sat(sideMask * topMask * botMask * rockMask);
}

// --- Asymmetric Braided Lava Flow & Fanning Base Lobes ---
struct FlFlow {
    float dFlow;     // signed distance to irregular lava flow boundary (<= 0 inside)
    float heat;      // intrinsic thermal energy 0..1
    float coreAct;   // active open-core propensity (high in steep upper chute, low in crusted base lobes)
    float width;     // local flow half-width
    vec2  flowDir;   // local downslope tangent
};

// Evaluates a pinching/swelling sinuous braided channel with irregular craggy width modulation
void fl_addChannel(inout FlFlow net, vec2 pw, vec2 a, vec2 b, float w0, float w1,
                   float bend, float h0, float h1, float c0, float c1, float seed, float crag) {
    vec2 ab = b - a;
    float len2 = max(dot(ab, ab), 1e-5);
    float t = fl_sat(dot(pw - a, ab) / len2);
    vec2 dir = ab * inversesqrt(len2);
    vec2 perp = vec2(-dir.y, dir.x);

    float meander = bend * sin(t * 3.14159265) + 0.38 * bend * sin(t * 6.2831853 + seed);
    vec2 axisPt = a + ab * t + perp * meander;

    // Natural pinch-and-swell width variation (eliminates flat uniform-width tubes)
    float swell = 0.72 + 0.44 * sin(t * 9.4 + seed * 1.7) * 0.5 + 0.32 * crag;
    float w = mix(w0, w1, t) * clamp(swell, 0.48, 1.48);
    float d = length(pw - axisPt) - w;

    float dPrev = net.dFlow;
    net.dFlow = fl_smin(net.dFlow, d, 0.028);
    float blend = fwDescending(0.040, -0.022, d - dPrev);
    net.heat    = mix(net.heat, mix(h0, h1, t), blend);
    net.coreAct = mix(net.coreAct, mix(c0, c1, t), blend);
    net.width   = mix(net.width, w, blend);
    net.flowDir = normalize(mix(net.flowDir, dir, blend));
}

// Evaluates an irregular fanning lava lobe / breakout apron near the mountain base
void fl_addLobe(inout FlFlow net, vec2 pw, vec2 center, vec2 dir, vec2 radii,
                float heatVal, float coreVal, float crag) {
    vec2 perp = vec2(-dir.y, dir.x);
    vec2 rel = pw - center;
    float along  = dot(rel, dir);
    float across = dot(rel, perp);

    // Teardrop / fan widening downslope (narrower upslope neck, wider bulbous toe)
    float fanFlare = mix(0.68, 1.28, fl_sat((along / max(radii.y, 0.01)) * 0.5 + 0.5));
    vec2 q = vec2(across / (radii.x * fanFlare), along / radii.y);
    float dNorm = length(q) - (1.0 + 0.24 * (crag - 0.5));
    float d = dNorm * min(radii.x, radii.y);

    float dPrev = net.dFlow;
    net.dFlow = fl_smin(net.dFlow, d, 0.045);
    float blend = fwDescending(0.055, -0.025, d - dPrev);
    net.heat    = mix(net.heat, heatVal, blend);
    net.coreAct = mix(net.coreAct, coreVal, blend * 0.85);
    net.width   = mix(net.width, radii.x * fanFlare, blend);
    net.flowDir = normalize(mix(net.flowDir, dir, blend));
}

FlFlow fl_evalLavaFlow(vec2 p) {
    float yDown = fl_sat((p.y + 1.0) * 0.5);

    // Multi-scale volcanic terrain deflection warp (stronger on broader lower scree apron)
    vec2 warpFreq = p * vec2(3.8, 2.8);
    vec2 gullyWarp = vec2(
        fl_fbm(warpFreq + vec2(1.7, 3.1), 4),
        fl_fbm(warpFreq + vec2(7.3, -4.6), 4)
    ) * mix(0.020, 0.068, pow(yDown, 0.85));

    // Craggy rock-margin irregularity along flow edges
    float cragMacro = fl_fbm(p * vec2(9.5, 7.5) + vec2(4.2, -1.9), 3);
    float cragMicro = fl_ridgedFbm(p * vec2(22.0, 18.0) + vec2(-3.1, 6.4), 3);
    gullyWarp += vec2(
        fl_fbm(p * 16.5 + vec2(2.8, 9.2), 3),
        fl_fbm(p * 16.5 + vec2(-6.1, 1.4), 3)
    ) * mix(0.008, 0.016, yDown);

    vec2 pw = p + gullyWarp;
    float crag = 0.55 * cragMacro + 0.45 * (cragMicro * 2.0 - 1.0);

    FlFlow net;
    net.dFlow   = 10.0;
    net.heat    = 0.0;
    net.coreAct = 0.0;
    net.width   = 0.02;
    net.flowDir = normalize(vec2(0.32, 0.95));

    // 1. Steep summit breach & narrow incised upper throat (hottest, concentrated core)
    fl_addChannel(net, pw, vec2(0.02, -0.85), vec2(0.11, -0.48), 0.012, 0.024,  0.018, 1.00, 0.92, 0.95, 0.82, 1.1, crag);

    // 2. Dominant asymmetric braided main trunk sweeping down-right
    fl_addChannel(net, pw, vec2(0.11, -0.48), vec2(0.27, -0.08), 0.024, 0.036, -0.028, 0.92, 0.82, 0.82, 0.60, 2.5, crag);
    fl_addChannel(net, pw, vec2(0.27, -0.08), vec2(0.45,  0.34), 0.035, 0.052,  0.034, 0.82, 0.66, 0.60, 0.34, 4.1, crag);
    fl_addChannel(net, pw, vec2(0.45,  0.34), vec2(0.56,  0.68), 0.050, 0.064, -0.026, 0.66, 0.46, 0.34, 0.16, 5.8, crag);

    // 3. Asymmetric braided left-central thread (narrow, pinching, cooler, rejoins lower)
    fl_addChannel(net, pw, vec2(0.12, -0.42), vec2(0.09, -0.04), 0.010, 0.018, -0.024, 0.80, 0.62, 0.52, 0.28, 7.3, crag);
    fl_addChannel(net, pw, vec2(0.09, -0.04), vec2(0.20,  0.38), 0.017, 0.028,  0.028, 0.62, 0.44, 0.28, 0.14, 8.9, crag);
    // Braided cross-link wrapping around a dark volcanic kipuka island
    fl_addChannel(net, pw, vec2(0.18,  0.22), vec2(0.40,  0.46), 0.014, 0.024, -0.018, 0.56, 0.42, 0.24, 0.12, 10.4, crag);

    // 4. Outer-right sinuous breakout chute feeding the right apron
    fl_addChannel(net, pw, vec2(0.26, -0.10), vec2(0.50,  0.24), 0.015, 0.028,  0.026, 0.76, 0.58, 0.48, 0.24, 12.2, crag);
    fl_addChannel(net, pw, vec2(0.50,  0.24), vec2(0.69,  0.60), 0.026, 0.042, -0.024, 0.58, 0.38, 0.24, 0.12, 14.0, crag);

    // The secondary tongues cool gradually where they feed the alluvial apron.
    fl_addChannel(net,pw,vec2(0.20,0.37),vec2(0.24,0.57),0.022,0.032,-0.012,0.56,0.41,0.37,0.26,37.,crag);
    fl_addChannel(net,pw,vec2(0.43,0.33),vec2(0.38,0.72),0.017,0.028,0.018,0.57,0.40,0.33,0.19,39.,crag);

    // 5. Broad, irregular fanning lava lobes pooling near the base of the cone
    fl_addLobe(net, pw, vec2(0.54, 0.72), normalize(vec2( 0.28, 0.96)), vec2(0.088, 0.168), 0.48, 0.14, crag);
    fl_addLobe(net, pw, vec2(0.38, 0.74), normalize(vec2( 0.14, 0.99)), vec2(0.067, 0.134), 0.42, 0.11, crag);
    fl_addLobe(net, pw, vec2(0.71, 0.70), normalize(vec2( 0.44, 0.90)), vec2(0.064, 0.135), 0.38, 0.10, crag);
    fl_addLobe(net, pw, vec2(0.22, 0.56), normalize(vec2( 0.18, 0.98)), vec2(0.062, 0.130), 0.36, 0.10, crag);

    // Irregular toe breakouts at the advancing lower margin
    fl_addChannel(net, pw, vec2(0.56, 0.74), vec2(0.63, 0.92), 0.026, 0.015,  0.016, 0.44, 0.28, 0.22, 0.14, 16.7, crag);
    fl_addChannel(net, pw, vec2(0.39, 0.76), vec2(0.44, 0.91), 0.022, 0.013, -0.015, 0.38, 0.24, 0.18, 0.10, 18.4, crag);

    return net;
}

float selection(vec2 uv) {
    vec2 p = zone(uv);
    if (abs(p.x) > 1.08 || abs(p.y) > 1.08) return 0.0;

    vec3 srcLin = fl_srgbToLinear(plate(uv));
    float env = fl_coneEnvelope(p, srcLin);
    if (env <= 0.001) return 0.0;

    FlFlow net = fl_evalLavaFlow(p);
    // Generous soft matte covering braided flow, wide base lobes, terrain bounce, and rising heat haze
    float spillRadius = 0.28 + 0.18 * net.heat;
    float matte = 1.0 - smoothstep(0.01, spillRadius, net.dFlow);
    return fl_sat(matte * env);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    float heatCtrl = fl_sat(phase);
    if (heatCtrl <= 0.001) return src;

    vec2 p = zone(uv);
    vec3 srcLin = fl_srgbToLinear(src);
    float env = fl_coneEnvelope(p, srcLin);

    FlFlow net = fl_evalLavaFlow(p);

    // Lightweight 2-tap gradient of flow distance to get direction toward nearest molten channel
    const float dp = 0.012;
    float dx = fl_evalLavaFlow(p + vec2(dp, 0.0)).dFlow - net.dFlow;
    float dy = fl_evalLavaFlow(p + vec2(0.0, dp)).dFlow - net.dFlow;
    vec2 gradFlow = vec2(dx, dy);
    vec2 dirToLava = -gradFlow / max(length(gradFlow), 1e-4);

    // Unconditional multi-scale terrain relief taps from plate(uv) (real volcanic ridges & scree)
    vec2 tex1 = 1.6 / max(uSize, vec2(512.0));
    vec2 tex2 = 5.5 / max(uSize, vec2(512.0));
    float lL1 = fl_luma709(fl_srgbToLinear(plate(clamp(uv - vec2(tex1.x, 0.0), vec2(0.001), vec2(0.999)))));
    float lR1 = fl_luma709(fl_srgbToLinear(plate(clamp(uv + vec2(tex1.x, 0.0), vec2(0.001), vec2(0.999)))));
    float lU1 = fl_luma709(fl_srgbToLinear(plate(clamp(uv - vec2(0.0, tex1.y), vec2(0.001), vec2(0.999)))));
    float lD1 = fl_luma709(fl_srgbToLinear(plate(clamp(uv + vec2(0.0, tex1.y), vec2(0.001), vec2(0.999)))));

    float lL2 = fl_luma709(fl_srgbToLinear(plate(clamp(uv - vec2(tex2.x, 0.0), vec2(0.001), vec2(0.999)))));
    float lR2 = fl_luma709(fl_srgbToLinear(plate(clamp(uv + vec2(tex2.x, 0.0), vec2(0.001), vec2(0.999)))));
    float lU2 = fl_luma709(fl_srgbToLinear(plate(clamp(uv - vec2(0.0, tex2.y), vec2(0.001), vec2(0.999)))));
    float lD2 = fl_luma709(fl_srgbToLinear(plate(clamp(uv + vec2(0.0, tex2.y), vec2(0.001), vec2(0.999)))));

    vec2 rockGradFine  = vec2(lR1 - lL1, lD1 - lU1);
    vec2 rockGradMacro = vec2(lR2 - lL2, lD2 - lU2);
    vec2 rockSlope = rockGradFine * 14.0 + rockGradMacro * 18.0;

    // Terrain slopes facing the lava catch strong warm bounce; ridge backs stay in cool twilight shadow
    float reliefFacing = clamp(0.55 + 1.35 * dot(rockSlope, dirToLava), 0.12, 1.95);
    float rockCrevice  = clamp(1.0 - 5.0 * (lL2 + lR2 + lU2 + lD2 - 4.0 * fl_luma709(srcLin)), 0.55, 1.45);

    // Flow-aligned coordinates for sheared cooling crust plates & ropy pahoehoe skin
    vec2 fDir  = net.flowDir;
    vec2 fPerp = vec2(-fDir.y, fDir.x);
    vec2 flowUV = vec2(dot(p, fPerp), dot(p, fDir));

    float shear = fl_turbulence(flowUV * vec2(11.0, 5.0) + vec2(2.3, 4.1), 4);
    vec3 crustCoarse = fl_cells(flowUV * vec2(26.0, 12.0) + vec2(shear * 1.5, -shear * 1.0));
    vec3 crustFine   = fl_cells(flowUV * vec2(62.0, 30.0) + vec2(-shear * 1.2, shear * 1.4));
    float ropeyTex   = fl_ridgedFbm(flowUV * vec2(22.0, 10.5) + vec2(5.1, -2.8), 4);
    float clinkerTex = fl_fbm(p * vec2(85.0, 68.0) + shear * 1.4, 3) * 0.5 + 0.5;

    // Normalized signed distance relative to local flow half-width:
    //   u <= 0.0 : inside lava flow (cooling crust plates + cracked incandescent fissures + concentrated core)
    //   0.0..0.55: raised dark charred basalt levee / blocky aa-lava margin
    float u = net.dFlow / max(net.width, 0.010);
    // Irregular blocky boundary modulated by Voronoi crust & terrain crevices
    float edgeJitter = 0.24 * (crustCoarse.z - 0.5) + 0.14 * (clinkerTex - 0.5);
    float flowMask  = 1.0 - smoothstep(-0.14, 0.14, u + edgeJitter * 0.65);
    float leveeMask = 1.0 - smoothstep(0.08, 0.58 + 0.30 * (crustCoarse.z - 0.5), u);
    float leveeRidge = smoothstep(-0.12, 0.24, u) * (1.0 - smoothstep(0.24, 0.62, u));

    // --- Dark Cooling Crust Plates vs Cracked Thin Bright Gaps vs Concentrated Core ---
    // 1. Concentrated active core: strictly localized to steep upper chute & narrow primary channel spine
    float deepAxis = 1.0 - smoothstep(-0.88, -0.18, u);
    float coreNoise = fl_fbm(flowUV * vec2(16.0, 8.5) + vec2(3.7, -5.2), 3) * 0.5 + 0.5;
    float openCore = smoothstep(0.13, 0.76, deepAxis * (0.31+0.69*net.coreAct) * (0.45 + 0.75 * heatCtrl) * (0.58 + 0.68 * coreNoise));

    // 2. Thin sharp incandescent cracks between dark cooling basalt plates
    float plateHeatVar = 0.45 + 0.55 * smoothstep(0.18, 0.85, crustCoarse.z * 0.6 + shear * 0.4);
    float crackWidth1  = 0.030 + 0.067 * heatCtrl * (0.35 + 0.65 * net.heat);
    float crackWidth2  = 0.019 + 0.033 * heatCtrl * (0.35 + 0.65 * net.heat);
    float crackMain = (1.0 - smoothstep(0.005, crackWidth1, crustCoarse.y)) * plateHeatVar;
    float crackSub  = (1.0 - smoothstep(0.004, crackWidth2, crustFine.y))   * (0.45 + 0.55 * net.heat);
    // Active cracks stay strictly inside the flow & pinch tighter near cooling margins
    float insideCrackEnv = 1.0 - smoothstep(-0.08, 0.14, u + edgeJitter * 0.4);
    float cracks = max(crackMain, crackSub * 0.62) * insideCrackEnv;

    // 3. Dark solidifying crust rafts break up even the mid-slope core
    float crustCover = smoothstep(0.22 + 0.26 * net.coreAct, 0.70 + 0.20 * net.coreAct,
                                  0.50 * crustCoarse.z + 0.30 * ropeyTex + 0.20 * (1.0 - net.heat));
    float moltenExpose = fl_sat(max(openCore * (1.0 - 0.52 * crustCover), cracks * (0.78 + 0.39 * net.heat)));
    moltenExpose *= flowMask * smoothstep(0.02, 0.18, heatCtrl + 0.08 * net.heat);

    // Physical lava temperature: deep red-orange in cracks & lobes, concentrated bright core only at peak
    float tempNorm = fl_sat(
        moltenExpose * (0.34 + 0.66 * net.heat) * (0.40 + 0.66 * heatCtrl)
        + 0.18 * openCore * deepAxis * heatCtrl
        + 0.10 * (shear - 0.5) * moltenExpose
    );
    float flowStreak=fl_fbm(flowUV*vec2(67.0,19.0)+shear,3);
    tempNorm=clamp(0.22*cracks*heatCtrl + tempNorm*(0.84+0.42*flowStreak)+0.22*flowMask*deepAxis*net.heat,0.,0.94);
    vec3 lavaCol = fl_lavaColor(tempNorm);
    float radStrength = pow(tempNorm, 1.55) * mix(0.45, 2.18, heatCtrl) * (0.48 + 0.72 * net.heat);
    vec3 moltenLin = lavaCol * radStrength;

    // --- Dark Charred Volcanic Basalt Crust Plates (dominant on lobes & mid-flank) ---
    // Matte charcoal-black clinker grounded in the mountain's real twilight darkness
    vec3 basaltDark = mix(vec3(0.007, 0.007, 0.009), vec3(0.024, 0.022, 0.025), 0.55 * crustFine.x + 0.45 * ropeyTex);
    // Keep subtle twilight ambient + real mountain shadow modulation so crust never looks pasted on
    vec3 crustLin = mix(srcLin*0.87,basaltDark*(0.73+0.51*leveeRidge),0.40)+vec3(.15,.015,.002)*flowMask*net.heat*ropeyTex;
    // Deep crimson thermal under-glow strictly along the bevel of crust plates bordering hot cracks
    float rimEmber = (1.0 - smoothstep(0.02, 0.15, crustCoarse.y)) * flowMask * heatCtrl * (0.30 + 0.70 * net.heat);
    crustLin += vec3(0.72, 0.09, 0.008) * rimEmber * 0.38;
    // Subtle deep-red heat catch on inner raised levee faces
    crustLin += vec3(0.62, 0.08, 0.006) * leveeRidge * heatCtrl * net.heat * 0.24;

    // Composite sharp incandescent cracks & core over dark cooling crust plates
    vec3 lavaSurface = mix(crustLin, moltenLin, smoothstep(0.05, 0.34, moltenExpose));

    // --- Terrain-Grounded Bounce Illumination & Atmospheric Volcanic Scattering ---
    float dOut = max(net.dFlow, 0.0);
    // Directional relief bounce illuminating real volcanic gullies & scree ridges in plate(uv)
    float nearBounce = exp(-dOut * 16.5) * (0.45 + 0.55 * net.heat);
    float wideBounce = exp(-dOut * 6.2)  * (0.30 + 0.70 * net.heat) * 0.36;
    float bounceMask = (nearBounce + wideBounce) * pow(heatCtrl, 1.15) * env;

    // Deep volcanic red-orange bounce grounded in original rock albedo & directional relief
    vec3 bounceCol = vec3(1.00, 0.20, 0.022);
    vec3 rockLit = srcLin + (srcLin * 4.4 + vec3(0.024, 0.005, 0.001)) * bounceCol * bounceMask * reliefFacing * rockCrevice * 0.87;

    // Subtle rising atmospheric volcanic haze / heat-plume scatter over the hottest upper & mid flow
    vec2 plumeP = p + vec2(-0.015, 0.065); // shifted downward in sample coords => plume rises upslope (-y)
    float dPlume = max(fl_evalLavaFlow(plumeP).dFlow, 0.0);
    float hazeNoise = fl_fbm(p * vec2(5.8, 4.4) + vec2(1.9, -2.7), 3) * 0.5 + 0.5;
    float hazeEnv = exp(-dPlume * 9.0) * fwDescending(0.85, -0.65, p.y) * (0.35 + 0.65 * net.heat);
    vec3 atmoScatter = vec3(0.95, 0.18, 0.020) * hazeEnv * (0.45 + 0.55 * hazeNoise) * heatCtrl * 0.047 * env;
    rockLit += atmoScatter;

    // Blend crusted lava flow & levees cleanly into relief-lit volcanic slope
    vec3 outLin = mix(rockLit, lavaSurface, leveeMask * env);

    // Shoulder-only photographic highlight roll-off (exact identity <= 0.55 so outer spill matches src seamlessly)
    vec3 hi = max(outLin - vec3(0.55), vec3(0.0));
    outLin = min(outLin, vec3(0.55)) + hi / (1.0 + 0.58 * hi);
    return clamp(fl_linearToSrgb(outLin), 0.0, 1.0);
}
