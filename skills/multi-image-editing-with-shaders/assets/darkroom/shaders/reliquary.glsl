// Reliquary — Polished Black Obsidian with Irregular Gold-Leaf Kintsugi
// Self-contained GLSL ES 3.00 / GLSL 330 core material operator.
// Entry point: vec3 material(vec2 uv, vec3 src, float phase)
//
// Attributions & Adapted Routines:
// - Hash without Sine (rel_hash12, rel_hash22):
//     Adapted from _ref_glsl-studies/materials/lib/00_common.glsl
//     Original author: David Hoskins, "Hash without Sine" (Shadertoy 4djSRW), MIT License.
// - Exact 2D Voronoi Border Distance (rel_voronoi2) & Quintic Analytic Noise (rel_noised):
//     Adapted from _ref_glsl-studies/materials/lib/00_common.glsl (MIT, Gökay Aydoğan).
//     Voronoi edge search after Inigo Quilez, "Voronoi edges" (Shadertoy ldl3W8), MIT License.
// - Multi-generation Domain-Warped T-Junction Cracks (rel_kintsugiField):
//     Adapted from _ref_glsl-studies/sculpt/lib/04_mudcrack.glsl (MIT, Gökay Aydoğan).
// - sRGB EOTF/OETF & Rec.709 Luminance (rel_srgbToLinear, rel_linearToSrgb, rel_luminance):
//     Adapted from _ref_shader-skills/skills/shader-art-coding/glsl/color.glsl (MIT, gokayfem).
// - GGX Microfacet BRDF, Schlick Fresnel, Hemisphere Light & Split-Sum Env BRDF
//   (rel_fresnelSchlick, rel_distributionGGX, rel_visibilitySmithGGX, rel_specularGGX,
//    rel_envBRDFApprox, rel_hemisphereLight):
//     Adapted from _ref_shader-skills/skills/shader-art-coding/glsl/shading.glsl (MIT, gokayfem).
//     PBR formulas after Google Filament (Apache-2.0) and Brian Karis (2014).
// - Khronos PBR Neutral Tone Mapping (rel_tonemapNeutral):
//     Adapted from _ref_shader-skills/skills/shader-art-coding/glsl/tonemap.glsl (MIT, gokayfem).
//     Tone mapping constants after Khronos Group ToneMapping (Apache-2.0).

const float REL_PI  = 3.14159265359;
const float REL_TAU = 6.28318530718;

// ------------------------------------------------------------------ utilities

float rel_sat(float x) {
    return clamp(x, 0.0, 1.0);
}

vec3 rel_sat3(vec3 x) {
    return clamp(x, 0.0, 1.0);
}

// Adapted from _ref_shader-skills/skills/shader-art-coding/glsl/color.glsl
vec3 rel_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 rel_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float rel_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Adapted from _ref_shader-skills/skills/shader-art-coding/glsl/tonemap.glsl
vec3 rel_tonemapNeutral(vec3 c) {
    const float startCompression = 0.76;
    const float desaturation = 0.15;
    c = max(c, 0.0);
    float x = min(c.r, min(c.g, c.b));
    float offset = x < 0.08 ? x - 6.25 * x * x : 0.04;
    c -= offset;
    float peak = max(c.r, max(c.g, c.b));
    if (peak < startCompression) return c;
    const float d = 1.0 - startCompression;
    float newPeak = 1.0 - d * d / (peak + d - startCompression);
    c *= newPeak / max(peak, 1e-6);
    float g = 1.0 - 1.0 / (desaturation * (peak - newPeak) + 1.0);
    return mix(c, vec3(newPeak), g);
}

// ------------------------------------------------------------------ hashes, noise & Voronoi

// Adapted from _ref_glsl-studies/materials/lib/00_common.glsl (David Hoskins, MIT)
float rel_hash12(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

vec2 rel_hash22(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

// Adapted from _ref_glsl-studies/materials/lib/00_common.glsl
float rel_vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(rel_hash12(i), rel_hash12(i + vec2(1.0, 0.0)), f.x),
               mix(rel_hash12(i + vec2(0.0, 1.0)), rel_hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 rel_noisePlaneSample(vec4 corners, vec2 weight, vec2 slope) {
    vec2 rows = mix(corners.xz, corners.yw, weight.x);
    float value = mix(rows.x, rows.y, weight.y);
    vec2 rowDiff = corners.yw - corners.xz;
    float dx = mix(rowDiff.x, rowDiff.y, weight.y) * slope.x;
    return vec3(value, dx, (rows.y - rows.x) * slope.y);
}

vec3 rel_noised(vec2 p) {
    vec2 base = floor(p);
    vec2 t = p - base;
    vec2 weight = t * t * t * (10.0 + t * (6.0 * t - 15.0));
    vec2 bell = t * (1.0 - t);
    vec4 samples = vec4(rel_hash12(base), rel_hash12(base + vec2(1.0, 0.0)),
                        rel_hash12(base + vec2(0.0, 1.0)), rel_hash12(base + vec2(1.0, 1.0)));
    return rel_noisePlaneSample(samples, weight, 30.0 * bell * bell);
}

// 2D Voronoi with exact border distance. Returns vec3(borderDist, F1, cellId).
// Adapted from _ref_glsl-studies/materials/lib/00_common.glsl (after Inigo Quilez, MIT).
vec3 rel_voronoi2(vec2 x, float jitter) {
    vec2 n = floor(x);
    vec2 f = x - n;
    vec2 mg = vec2(0.0);
    vec2 mr = vec2(0.0);
    float md = 8.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 r = g + 0.5 + jitter * (rel_hash22(n + g) - 0.5) - f;
            float d = dot(r, r);
            if (d < md) {
                md = d;
                mr = r;
                mg = g;
            }
        }
    }
    float me = 8.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            if (i == 0 && j == 0) continue;
            vec2 g = mg + vec2(float(i), float(j));
            vec2 r = g + 0.5 + jitter * (rel_hash22(n + g) - 0.5) - f;
            vec2 dr = r - mr;
            float dr2 = dot(dr, dr);
            if (dr2 > 1e-5) {
                me = min(me, 0.5 * (dot(r, r) - md) * inversesqrt(dr2));
            }
        }
    }
    float rmr = sqrt(max(md, 0.0));
    float hj = 0.5 * abs(jitter);
    float thr = rmr + 2.0 * me;
    float t2 = thr * thr;
    vec2 c0 = mg + 0.5 - f;
    for (int j = -2; j <= 2; j++) {
        float dy = max(abs(c0.y + float(j)) - hj, 0.0);
        float dy2 = dy * dy;
        if (dy2 >= t2) continue;
        for (int i = -2; i <= 2; i++) {
            if (abs(i) <= 1 && abs(j) <= 1) continue;
            float dx = max(abs(c0.x + float(i)) - hj, 0.0);
            if (dx * dx + dy2 >= t2) continue;
            vec2 g = mg + vec2(float(i), float(j));
            vec2 r = g + 0.5 + jitter * (rel_hash22(n + g) - 0.5) - f;
            vec2 dr = r - mr;
            float dr2 = dot(dr, dr);
            if (dr2 > 1e-5) {
                float cand = 0.5 * (dot(r, r) - md) * inversesqrt(dr2);
                if (cand < me) {
                    me = cand;
                    thr = rmr + 2.0 * me;
                    t2 = thr * thr;
                }
            }
        }
    }
    return vec3(me, rmr, rel_hash12(n + mg));
}

// ------------------------------------------------------------------ PBR shading

// Adapted from _ref_shader-skills/skills/shader-art-coding/glsl/shading.glsl
vec3 rel_fresnelSchlick(float u, vec3 f0) {
    float m = clamp(1.0 - u, 0.0, 1.0);
    float m2 = m * m;
    return f0 + (1.0 - f0) * (m2 * m2 * m);
}

float rel_distributionGGX(float NoH, float alpha) {
    float a2 = alpha * alpha;
    float d = NoH * NoH * (a2 - 1.0) + 1.0;
    return a2 / max(REL_PI * d * d, 1e-6);
}

float rel_visibilitySmithGGX(float NoV, float NoL, float alpha) {
    float a2 = alpha * alpha;
    float gv = NoL * sqrt(max(NoV * NoV * (1.0 - a2) + a2, 1e-6));
    float gl = NoV * sqrt(max(NoL * NoL * (1.0 - a2) + a2, 1e-6));
    return 0.5 / max(gv + gl, 1e-6);
}

vec3 rel_specularGGX(vec3 n, vec3 v, vec3 l, float roughness, vec3 f0) {
    vec3 h = normalize(v + l);
    float NoL = clamp(dot(n, l), 0.0, 1.0);
    float NoV = max(dot(n, v), 1e-4);
    float NoH = clamp(dot(n, h), 0.0, 1.0);
    float VoH = clamp(dot(v, h), 0.0, 1.0);
    float alpha = max(roughness, 0.045);
    alpha *= alpha;
    return REL_PI * rel_distributionGGX(NoH, alpha)
         * rel_visibilitySmithGGX(NoV, NoL, alpha)
         * rel_fresnelSchlick(VoH, f0) * NoL;
}

vec3 rel_envBRDFApprox(vec3 f0, float NoV, float roughness) {
    vec4 r = roughness * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
    float a = min(r.x * r.x, exp2(-9.28 * max(NoV, 0.0))) * r.x + r.y;
    vec2 ab = vec2(-1.04, 1.04) * a + r.zw;
    return max(f0 * ab.x + ab.y, 0.0);
}

vec3 rel_hemisphereLight(vec3 n, vec3 skyColor, vec3 groundColor) {
    return mix(groundColor, skyColor, 0.5 + 0.5 * n.y);
}

// Procedural studio reflection dome (softboxes + cool gallery rim + subtle warm bounce).
vec3 rel_studioEnv(vec3 r) {
    vec3 base = rel_hemisphereLight(r, vec3(0.11, 0.13, 0.17), vec3(0.025, 0.022, 0.020));
    // Overhead-left primary softbox strip
    vec3 keyBoxDir = normalize(vec3(-0.38, 0.68, 0.62));
    float keyBox = smoothstep(0.68, 0.96, dot(r, keyBoxDir));
    // Cool right-edge rim strip (accentuates obsidian silhouette & bevels)
    vec3 rimBoxDir = normalize(vec3(0.76, 0.24, 0.60));
    float rimBox = smoothstep(0.74, 0.97, dot(r, rimBoxDir));
    // Subtle warm gallery bounce from lower front-left
    vec3 warmDir = normalize(vec3(-0.45, -0.30, 0.84));
    float warmBounce = smoothstep(0.45, 0.92, dot(r, warmDir));
    return base
         + vec3(0.95, 0.96, 1.00) * keyBox * 1.15
         + vec3(0.55, 0.68, 0.88) * rimBox * 0.72
         + vec3(0.28, 0.21, 0.12) * warmBounce * 0.22;
}

// ------------------------------------------------------------------ source-driven relief

struct rel_Surface {
    vec3  srcLin;
    float luma;
    float lumaBroad;
    float curvature;
    float ao;
    float subjectMask;
    vec2  grad;
    vec3  normal;
};

float rel_sampleLuma(vec2 uv) {
    vec3 c = rel_srgbToLinear(clamp(plate(clamp(uv, vec2(0.0005), vec2(0.9995))), 0.0, 1.0));
    return rel_luminance(c);
}

rel_Surface rel_analyzePlate(vec2 uv, vec3 src) {
    rel_Surface s;
    s.srcLin = rel_srgbToLinear(clamp(src, 0.0, 1.0));
    s.luma = rel_luminance(s.srcLin);

    const float e1 = 0.0018;
    const float e2 = 0.0052;
    const float e3 = 0.0155;

    // Fine cross (carved micro-features: eyelids, hair locks, lip edges)
    float lR1 = rel_sampleLuma(uv + vec2( e1, 0.0));
    float lL1 = rel_sampleLuma(uv + vec2(-e1, 0.0));
    float lD1 = rel_sampleLuma(uv + vec2(0.0,  e1));
    float lU1 = rel_sampleLuma(uv + vec2(0.0, -e1));

    // Medium diagonals (cheekbones, brow ridge, nose bridge, drapery)
    float lDR = rel_sampleLuma(uv + vec2( e2,  e2));
    float lDL = rel_sampleLuma(uv + vec2(-e2,  e2));
    float lUR = rel_sampleLuma(uv + vec2( e2, -e2));
    float lUL = rel_sampleLuma(uv + vec2(-e2, -e2));

    // Broad cross (macro form & studio AO envelope)
    float lR3 = rel_sampleLuma(uv + vec2( e3, 0.0));
    float lL3 = rel_sampleLuma(uv + vec2(-e3, 0.0));
    float lD3 = rel_sampleLuma(uv + vec2(0.0,  e3));
    float lU3 = rel_sampleLuma(uv + vec2(0.0, -e3));

    float lumaMed = 0.25 * (lDR + lDL + lUR + lUL);
    s.lumaBroad = 0.25 * (lR3 + lL3 + lD3 + lU3);

    vec2 g1 = vec2(lR1 - lL1, lD1 - lU1) / (2.0 * e1);
    vec2 g2 = vec2((lDR + lUR) - (lDL + lUL), (lDR + lDL) - (lUR + lUL)) / (4.0 * e2);
    vec2 g3 = vec2(lR3 - lL3, lD3 - lU3) / (2.0 * e3);

    // Weighted multi-scale slope with smooth soft-clipping to avoid silhouette blowup
    vec2 gRaw = g1 * 0.048 + g2 * 0.072 + g3 * 0.095;
    float gLen = length(gRaw);
    vec2 gSoft = gRaw / (1.0 + gLen * 0.55);
    s.grad = gSoft;

    // UV origin is top-left (+y down), so view-space normal (+y up, +z viewer) is (-gx, +gy, 1)
    s.normal = normalize(vec3(-gSoft.x * 1.45, gSoft.y * 1.45, 1.0));

    // Curvature: positive on convex ridges, negative in carved crevices
    s.curvature = clamp((s.luma - lumaMed) * 2.4 + (s.luma - s.lumaBroad) * 1.2, -1.0, 1.0);

    // Source-derived cavity ambient occlusion
    float crevice = rel_sat((s.lumaBroad - s.luma) / max(s.lumaBroad + 0.06, 0.06));
    float toneDepth = mix(0.42, 1.0, smoothstep(0.008, 0.24, s.luma));
    s.ao = clamp((1.0 - 0.72 * crevice) * toneDepth, 0.20, 1.0);

    // Softly suppress cracks in pitch-black empty studio void while keeping dark bust shadows
    s.subjectMask = smoothstep(0.006, 0.038, max(s.luma, s.lumaBroad));
    return s;
}

// ------------------------------------------------------------------ kintsugi fractures

struct rel_CrackSample {
    float sd;        // signed distance to gold boundary (< 0 inside gold)
    float crown;     // 0..1 crowned meniscus profile across the gold seam
    float shardId;   // 0..1 per-shard identifier
    float activeW;   // local dominant crack half-width
};

// Multi-generation domain-warped Voronoi fracture field (T-junction hierarchy).
// Adapted from _ref_glsl-studies/sculpt/lib/04_mudcrack.glsl (mudCrack_core).
rel_CrackSample rel_kintsugiField(vec2 uv, vec2 reliefWarp, float phase) {
    vec2 p = uv * vec2(4.95,3.00) + vec2(0.62, 0.61);

    // Two-octave domain warp + subtle relief deflection from bust contours
    vec2 w = p + 0.25 * (vec2(rel_vnoise(p * 1.22 + 2.3), rel_vnoise(p * 1.22 + 19.1)) - 0.5) * 2.0;
    w += 0.044 * (vec2(rel_vnoise(p * 5.3 + 3.7), rel_vnoise(p * 5.3 + 11.9)) - 0.5) * 2.0;
    w += 0.016 * (vec2(rel_vnoise(p*13.1+5.0),rel_vnoise(p*12.3+7.4))-0.5);
    w += reliefWarp * 0.017;

    // Along-crack organic width modulation
    float pulse = 0.52 + 0.78 * rel_vnoise(p * 4.2 + 5.7);

    // Generation 1: primary tectonic obsidian fracture veins
    vec3 v1 = rel_voronoi2(w, 0.88);
    float e1 = v1.x;
    float p1 = smoothstep(0.04, 0.60, phase);
    float w1 = 0.0110 * pulse * p1;
    float sd1 = e1 - w1 + (1.0 - smoothstep(0.0, 0.08, p1)) * 0.30;

    // Generation 2: secondary cracks re-seeded per Gen-1 shard (clean T-junctions)
    const float g2 = 2.15;
    vec2 w2 = w * g2 + vec2(v1.z * 31.7, fract(v1.z * 17.3) * 23.1);
    vec3 v2 = rel_voronoi2(w2, 0.90);
    float e2 = v2.x / g2;
    float act2 = smoothstep(0.30, 0.72, rel_vnoise(p * 1.85 + 14.2)) * smoothstep(0.24, 0.82, phase);
    float w2h = 0.0064 * pulse * act2;
    float sd2 = e2 - w2h + (1.0 - smoothstep(0.0, 0.14, act2)) * 0.30;

    // Generation 3: delicate hairline gold fissures branching near major seams
    const float g3 = 2.05;
    vec2 w3 = w2 * g3 + vec2(v2.z * 19.3, fract(v2.z * 29.1) * 13.7);
    vec3 v3 = rel_voronoi2(w3, 0.92);
    float e3 = v3.x / (g2 * g3);
    float nearMain = mix(0.22, 1.0, exp(-min(e1, e2) * 5.2));
    float act3 = smoothstep(0.36, 0.76, rel_vnoise(p * 3.4 + 27.4)) * nearMain * smoothstep(0.42, 1.0, phase);
    float w3h = 0.0034 * (0.62 + 0.58 * rel_vnoise(p * 8.7 + 1.9)) * act3;
    float sd3 = e3 - w3h + (1.0 - smoothstep(0.0, 0.14, act3)) * 0.30;

    rel_CrackSample cs;
    cs.sd = sd1;
    cs.activeW = w1;
    float domE = e1;
    if (sd2 < cs.sd) {
        cs.sd = sd2;
        cs.activeW = w2h;
        domE = e2;
    }
    if (sd3 < cs.sd) {
        cs.sd = sd3;
        cs.activeW = w3h;
        domE = e3;
    }

    cs.crown = cs.activeW > 1e-5 ? rel_sat(1.0 - domE / max(cs.activeW, 1e-5)) : 0.0;
    cs.shardId = fract(v1.z * 0.65 + v2.z * 0.35);
    return cs;
}

// ------------------------------------------------------------------ material entry point

vec3 material(vec2 uv, vec3 src, float phase) {
    float ph = rel_sat(phase);
    vec3 srcClamped = rel_sat3(src);
    if (ph <= 1e-4) {
        return srcClamped;
    }

    rel_Surface surf = rel_analyzePlate(uv, srcClamped);
    vec3 V = vec3(0.0, 0.0, 1.0);

    // Evaluate multi-scale kintsugi fracture network
    rel_CrackSample ck = rel_kintsugiField(uv, surf.grad, ph);

    // Compute crack-normal gradient only inside the narrow seam/bevel neighborhood
    vec2 crackGrad = vec2(0.0);
    if (ck.sd < 0.042) {
        const float de = 0.00075;
        float sdx = rel_kintsugiField(uv + vec2(de, 0.0), surf.grad, ph).sd;
        float sdy = rel_kintsugiField(uv + vec2(0.0, de), surf.grad, ph).sd;
        vec2 rawG = vec2(sdx - ck.sd, sdy - ck.sd);
        float gLen = length(rawG);
        if (gLen > 1e-6) {
            crackGrad = rawG / gLen;
        }
    }

    // Gold fill mask, recessed dark obsidian shoulder, and bevel highlight band
    float goldMask = 1.0 - smoothstep(-0.0012, 0.0014, ck.sd);
    float bevelBand = smoothstep(0.0, 0.0032, ck.sd) * (1.0 - smoothstep(0.0045, 0.0175, ck.sd));
    float recessAO = 1.0 - smoothstep(0.0, 0.014, max(ck.sd, 0.0));
    float seamGate = surf.subjectMask * smoothstep(0.03, 0.22, ph);
    goldMask *= seamGate;
    bevelBand *= seamGate;
    recessAO *= seamGate;

    // Subtle per-shard micro-tilt so neighboring obsidian pieces catch light differently
    vec2 shardTilt = (rel_hash22(vec2(ck.shardId * 71.3, ck.shardId * 29.7)) - 0.5) * (0.075 * ph * seamGate);

    // Subtle volcanic obsidian flow-band micro-undulation
    vec3 flowN = rel_noised(vec2(uv.x * 16.0 + surf.grad.x * 0.5, uv.y * 28.0 + surf.grad.y * 0.5));
    vec3 fineN = rel_noised(uv * 64.0 + flowN.x * 1.4);
    vec2 obsMicro = flowN.yz * 0.014 + fineN.yz * 0.007;

    // Obsidian normal: sculptural normal + shard tilt + chipped crack bevel + volcanic flow
    vec2 bevelTilt = vec2(crackGrad.x, -crackGrad.y) * (-0.52 * bevelBand);
    vec3 N_obs = normalize(surf.normal + vec3(shardTilt.x + bevelTilt.x + obsMicro.x,
                                              shardTilt.y + bevelTilt.y - obsMicro.y,
                                              0.0));

    // Studio 3-point lighting directions (aligned with classical bust studio lighting)
    vec3 L_key = normalize(vec3(-0.40, 0.62, 0.67));
    vec3 L_rim = normalize(vec3(0.72, 0.30, 0.63));
    vec3 L_top = normalize(vec3(0.06, 0.84, 0.54));

    vec3 keyCol = vec3(1.18, 1.14, 1.08);
    vec3 rimCol = vec3(0.58, 0.72, 0.96);
    vec3 topCol = vec3(0.62, 0.65, 0.72);

    // Source-driven lighting envelope so speculars respect the bust's real studio shadows
    float srcLightEnv = mix(0.20, 1.25, smoothstep(0.03, 0.70, surf.luma));
    float ridgeBoost = 1.0 + 0.35 * max(surf.curvature, 0.0);

    // -------------------- Polished Black Obsidian --------------------
    float NoV_obs = clamp(dot(N_obs, V), 1e-4, 1.0);
    vec3 R_obs = reflect(-V, N_obs);

    // Deep volcanic glass body with subtle cool smoky-indigo depth
    float flowBand = 0.5 + 0.5 * sin(flowN.x * 6.0 + uv.y * 12.0);
    vec3 obsAlbedo = mix(vec3(0.008, 0.010, 0.015), vec3(0.017, 0.020, 0.027), flowBand * 0.65);
    vec3 obsF0 = vec3(0.048, 0.052, 0.060); // volcanic glass IOR ~1.53, subtle cool sheen
    float obsRough = clamp(0.072 + 0.038 * fineN.x + 0.030 * bevelBand, 0.055, 0.18);

    // Sculptural dark-glass body shading driven by source tonal hierarchy & AO
    float bodyTone = pow(rel_sat(surf.luma), 1.32);
    vec3 obsDiffuse = obsAlbedo * (0.35 + 2.45 * bodyTone) * surf.ao;
    // Subtle smoky translucent internal scatter on thin/convex illuminated ridges
    obsDiffuse += vec3(0.010, 0.014, 0.022) * pow(rel_sat(surf.luma), 2.1) * max(surf.curvature, 0.0) * surf.ao;

    // Crisp GGX direct specular highlights
    vec3 obsSpecDirect = rel_specularGGX(N_obs, V, L_key, obsRough, obsF0) * keyCol * srcLightEnv
                       + rel_specularGGX(N_obs, V, L_rim, obsRough + 0.025, obsF0) * rimCol * (0.45 + 0.55 * srcLightEnv)
                       + rel_specularGGX(N_obs, V, L_top, obsRough + 0.04, obsF0) * topCol * srcLightEnv;
    obsSpecDirect *= (0.45 + 0.55 * surf.ao) * ridgeBoost;

    // Sharp Fresnel grazing reflections from studio dome
    vec3 obsEnv = rel_studioEnv(R_obs) * rel_envBRDFApprox(obsF0, NoV_obs, obsRough);
    vec3 obsFresnelRim = rel_fresnelSchlick(NoV_obs, obsF0) * vec3(0.32, 0.39, 0.52)
                       * pow(max(1.0 - NoV_obs, 0.0), 1.35) * (0.35 + 0.65 * surf.lumaBroad);

    vec3 obsidianCol = obsDiffuse + obsSpecDirect + obsEnv * (0.55 + 0.45 * surf.ao) + obsFresnelRim;

    // Recessed dark seam edge where the fractured glass drops into the urushi lacquer
    // The atelier window is the real key light. Preserve its broad reflection
    // through the forehead, nose and drapery and let shadowed glass go quiet.
    float windowLight = pow(surf.luma, 2.25);
    float sculpt = pow(surf.luma, 0.74);
    obsidianCol *= 0.52 + 0.48 * smoothstep(0.02,0.5,surf.lumaBroad);
    obsidianCol += vec3(0.32,0.27,0.224)*windowLight + vec3(0.065,0.060,0.054)*sculpt;
    obsidianCol *= mix(1.0, 0.36, recessAO * (1.0 - goldMask));

    // -------------------- Hammered Gold-Leaf Kintsugi --------------------
    vec3 goldCol = vec3(0.0);
    if (goldMask > 0.001) {
        // Hammered/burnished micro-facets + gold-leaf flake sparkle
        vec3 hammerN = rel_noised(uv * 115.0 + vec2(ck.shardId * 7.1, 3.3));
        vec3 burnishN = rel_noised(uv * 280.0 + hammerN.x * 2.1);
        vec3 flakeCell = rel_voronoi2(uv * 155.0 + vec2(4.7, 9.2), 0.85);
        vec2 flakeJitter = (rel_hash22(vec2(flakeCell.z * 53.1, flakeCell.z * 97.7)) - 0.5) * 0.28;

        // Meniscus crown tilts outward from the vein centerline for cylindrical gold highlight
        float meniscusSlope = (1.0 - ck.crown) * 0.48;
        vec2 goldPerturb = vec2(crackGrad.x, -crackGrad.y) * meniscusSlope
                         + hammerN.yz * 0.065 + burnishN.yz * 0.032 + flakeJitter;
        vec3 N_gold = normalize(surf.normal + vec3(goldPerturb.x, goldPerturb.y, 0.0));
        float NoV_gold = clamp(dot(N_gold, V), 1e-4, 1.0);
        vec3 R_gold = reflect(-V, N_gold);

        // Rich 24k burnished gold crown fading to slightly deeper antique lacquer-gold at edges
        vec3 goldBright = vec3(1.00, 0.79, 0.32);
        vec3 goldDeep   = vec3(0.76, 0.49, 0.14);
        float leafVar = rel_sat(0.55 * ck.crown + 0.25 * hammerN.x + 0.20 * flakeCell.z);
        vec3 goldF0 = mix(goldDeep, goldBright, leafVar);
        float goldRough = clamp(mix(0.30, 0.14, ck.crown) + 0.07 * (burnishN.x - 0.5), 0.11, 0.36);

        // Direct metallic GGX highlights
        vec3 goldSpecDirect = rel_specularGGX(N_gold, V, L_key, goldRough, goldF0) * keyCol * (0.45 + 0.95 * srcLightEnv)
                            + rel_specularGGX(N_gold, V, L_rim, goldRough + 0.04, goldF0) * rimCol * (0.50 + 0.50 * srcLightEnv)
                            + rel_specularGGX(N_gold, V, L_top, goldRough + 0.05, goldF0) * topCol * (0.40 + 0.70 * srcLightEnv);

        // Warm studio environment reflection + micro-flake glint shimmer
        vec3 goldEnv = (rel_studioEnv(R_gold) * 1.35 + vec3(0.14, 0.10, 0.04))
                     * rel_envBRDFApprox(goldF0, NoV_gold, goldRough);
        float flakeGlint = pow(rel_sat(dot(N_gold, normalize(V + L_key))), 52.0) * smoothstep(0.62, 0.96, flakeCell.z);
        vec3 goldGlintCol = vec3(1.45, 1.18, 0.58) * flakeGlint * (0.45 + 0.75 * srcLightEnv);

        // Subtle recessed darkening right at the outer border of the gold meniscus
        float goldEdgeAO = mix(0.68, 1.0, smoothstep(0.0, 0.35, ck.crown));
        goldCol = (goldSpecDirect + goldEnv + goldGlintCol) * goldEdgeAO * mix(0.45, 1.05, surf.ao);
    }

    // -------------------- Final Composite & Output --------------------
    float plateExposure = smoothstep(0.015,0.40,surf.lumaBroad);
    goldCol *= mix(vec3(0.78,0.59,0.45),vec3(1.22,1.13,1.02),plateExposure);
    vec3 relLinear = mix(obsidianCol, goldCol, goldMask);
    vec3 relSrgb = rel_sat3(rel_linearToSrgb(rel_tonemapNeutral(relLinear)));

    // Smooth vitrification ramp from original src at phase=0 to full Reliquary
    float obsidianBlend = smoothstep(0.0, 0.55, ph);
    return rel_sat3(mix(srcClamped, relSrgb, obsidianBlend));
}
