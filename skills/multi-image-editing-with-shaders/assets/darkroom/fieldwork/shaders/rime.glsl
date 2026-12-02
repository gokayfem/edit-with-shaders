// rime.glsl — Asymmetric 6-axis crystalline fern ice growing organically from the cold train sash.
// Single-image operator: uses only plate(uv), panelUV(uv), panelMask(q), uSize + procedural math.
// Sources for the original operator and its retained techniques:
// - _ref_shader-skills/skills/shader-art-coding/glsl/hash.glsl:
//     pcgHash, pcg3d, uintToUnit, hash12, hash22
// - _ref_shader-skills/skills/shader-art-coding/glsl/noise.glsl:
//     quinticFade, quinticFadeDeriv, latticeGradient, gradientNoiseD, gradientNoise, fbm, curlNoise
// - _ref_shader-skills/skills/shader-art-coding/glsl/color.glsl:
//     srgbToLinear, linearToSrgb, luminance
// - _ref_shader-skills/skills/shader-art-coding/glsl/shading.glsl:
//     translucency
// - _ref_glsl-studies/materials/lib/09_frost.glsl:
//     frostDendrite_hex, frostDendrite_bar, frostDendrite (60-deg faceted dendritic crystals & ridged roof height),
//     frostDendriteRime, frostDendriteFresnel
// - _ref_glsl-studies/leaves/lib/07_fern_frond.glsl:
//     evalPinnaSide (O(1) periodic cell-folded staggered pinnae with lanceolate envelope & sweep)
// - _ref_glsl-studies/ice/lib/02_windward_rime_accretion.glsl:
//     granular folded frost facet shading & rime grain
// - _ref_glsl-studies/optics/lib/05_frosted_transmissive_diffuser.glsl:
//     frosted glass transmissive scatter & refracted background sampling

const float RM_PI   = 3.14159265359;
const float RM_TAU  = 6.28318530718;
const float RM_S60  = 0.86602540378;
const float RM_IT60 = 0.57735026919;

float rm_sat(float x) { return clamp(x, 0.0, 1.0); }
mat2  rm_rot2(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }

// --- Deterministic PCG hashes ---
uint rm_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float rm_uintToUnit(uint h) { return float(h >> 8u) * (1.0 / 16777216.0); }

float rm_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return rm_uintToUnit(rm_pcgHash(q.x + rm_pcgHash(q.y)));
}

// --- Smooth gradient noise & FBM ---
vec2 rm_quinticFade(vec2 f) { return f * f * f * (f * (f * 6.0 - 15.0) + 10.0); }

vec2 rm_latticeGradient(vec2 cell) {
    float a = RM_TAU * rm_hash12(cell);
    return vec2(cos(a), sin(a));
}

float rm_gradientNoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = rm_quinticFade(f);
    float va = dot(rm_latticeGradient(i), f);
    float vb = dot(rm_latticeGradient(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
    float vc = dot(rm_latticeGradient(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
    float vd = dot(rm_latticeGradient(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
    return mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}

float rm_fbm(vec2 p, int octaves) {
    const mat2 R = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < 5; i++) {
        if (i >= octaves) break;
        sum += amp * rm_gradientNoise(p);
        norm += amp;
        amp *= 0.5;
        p = 2.03 * (R * p) + vec2(17.13, -3.71);
    }
    return 1.4 * sum / norm;
}

// --- Color & optical utilities ---
vec3 rm_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 rm_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float rm_luminance(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

float rm_iceFresnel(float cosi, float eta) {
    float c = clamp(cosi, 0.0, 1.0);
    float g2 = eta * eta - 1.0 + c * c;
    if (g2 <= 0.0) return 1.0;
    float g = sqrt(g2);
    float a = (g - c) / max(g + c, 1e-5);
    float b = (c * (g + c) - 1.0) / (c * (g - c) + 1.0);
    return rm_sat(0.5 * a * a * (1.0 + b * b));
}

// --- 6-axis hexagonal crystal micro-striation field ---
// Evaluates sharp anisotropic crystalline needle ridges aligned to 3 hexagonal axes (0, 60, 120 deg).
float rm_hexCrystalGrain(vec2 p, float angle, float freq) {
    vec2 pr = rm_rot2(angle) * p * freq;
    vec2 a0 = vec2(1.0, 0.0);
    vec2 a1 = vec2(0.5, RM_S60);
    vec2 a2 = vec2(-0.5, RM_S60);

    float w0 = 1.0 - abs(fract(dot(pr, a0) + 0.35 * rm_gradientNoise(pr * 0.22)) - 0.5) * 2.0;
    float w1 = 1.0 - abs(fract(dot(pr, a1) + 0.35 * rm_gradientNoise(pr * 0.22 + 5.7)) - 0.5) * 2.0;
    float w2 = 1.0 - abs(fract(dot(pr, a2) + 0.35 * rm_gradientNoise(pr * 0.22 + 11.3)) - 0.5) * 2.0;

    float g0 = pow(rm_sat(w0), 2.4);
    float g1 = pow(rm_sat(w1), 2.4);
    float g2 = pow(rm_sat(w2), 2.4);
    return max(g0, max(g1, g2));
}

// --- Tapered 60-degree faceted crystal blade SDF ---
// Returns vec2(signedDist, |v| offset from crystal ridge axis).
vec2 rm_crystalBlade(vec2 q, vec2 a, vec2 dir, float len, float w0, float w1) {
    vec2 r = q - a;
    float u = dot(r, dir);
    float v = abs(dir.x * r.y - dir.y * r.x);
    float k = (w0 - w1) / max(len, 1e-4);
    float side = (v - w0 + k * u) / sqrt(1.0 + k * k);
    float tip  = RM_S60 * (u - len) + 0.5 * v;
    float root = -u;
    return vec2(max(side, max(tip, root)), v);
}

// --- Asymmetric 6-axis Fern-Ice Plume ---
// Sweeping crystalline fern frond with:
//   - smooth architectural primary spine (no seaweed curl wiggle)
//   - asymmetric 60-deg secondary feather barbs with fine parallel crystal striations
//   - tertiary 60-deg micro-needles and translucent striated crystal vanes
// Returns vec4(coverage, height, facetSparkle, thickness).
vec4 rm_fernIcePlume(vec2 qa, vec2 origin, vec2 dir, float maxLen, float curveAmt,
                     float sideBias, float growth, float seed, float aa) {
    float effLen = maxLen * growth;
    if (effLen < 0.015) return vec4(0.0);

    vec2 rel = qa - origin;
    float maxReach = effLen * 1.24 + 0.05;
    if (dot(rel, rel) > maxReach * maxReach) return vec4(0.0);

    vec2 sideVec = vec2(-dir.y, dir.x);
    float s = dot(rel, dir);
    float w = dot(rel, sideVec);

    // Smooth calligraphic ice-stress sweep (clean arc, no high-frequency wiggle)
    float u = clamp(s / max(effLen, 1e-4), 0.0, 1.15);
    float bend = curveAmt * effLen * (0.64 * u * u + 0.16 * u * u * u);
    w -= bend;

    if (s < -0.025 || s > effLen + 0.045 || abs(w) > effLen * 0.54 + 0.03) return vec4(0.0);

    float uClamped = rm_sat(s / max(effLen, 1e-4));

    // 1. Primary crystalline rachis (sharp, delicate, pitched prism spine)
    float rachisW = mix(0.0068, 0.0012, pow(uClamped, 0.72)) * (0.72 + 0.28 * growth);
    vec2 rBar = rm_crystalBlade(vec2(s, abs(w)), vec2(-0.012, 0.0), vec2(1.0, 0.0),
                                effLen + 0.012, rachisW, rachisW * 0.16);
    float cov   = 1.0 - smoothstep(-aa * 0.9, aa * 0.9, rBar.x);
    float hBest = clamp(-rBar.x / max(rachisW, 1e-4), 0.0, 1.0) * mix(0.95, 0.30, uClamped) * cov;
    float spark = (1.0 - smoothstep(0.0, rachisW * 0.55, rBar.y)) * cov * 0.95;
    float thick = cov * mix(0.92, 0.38, uClamped);

    // 2. Asymmetric 60-degree secondary feather barbs (O(1) cell-folded along spine)
    float sgn = (w >= 0.0) ? 1.0 : -1.0;
    float aw  = abs(w);
    // Asymmetric reach: one side of the swept plume grows fuller, the other tighter
    float asymScale = clamp(1.0 + sgn * sideBias, 0.55, 1.45);
    float pitch = max(effLen * 0.033, 0.0073);
    float stagger = (sgn > 0.0) ? 0.0 : 0.45 * pitch;

    // Crystalline ~60 deg sweep forward toward apex
    float sweepAng = mix(1.047, 0.80, pow(uClamped, 0.9)); // 60 deg near base -> 46 deg at tip
    float cSw = cos(sweepAng), sSw = sin(sweepAng);
    float baseS = s - aw * (cSw / max(sSw, 0.30));
    float kCenter = floor((baseS - stagger) / pitch + 0.5);

    for (int dk = -1; dk <= 1; dk++) {
        float k = kCenter + float(dk);
        float sAttach = stagger + k * pitch;
        if (sAttach < -0.008 || sAttach > effLen * 0.97) continue;

        sAttach += 0.48*pitch*(rm_hash12(vec2(k+seed, 61.3+sgn))-0.5);
        float uPin = rm_sat(sAttach / max(effLen, 1e-4));
        float h1 = rm_hash12(vec2(k * 7.13 + sgn * 3.7, seed));
        float h2 = rm_hash12(vec2(k * 13.31 + sgn * 5.3, seed + 17.0));
        // Occasional natural crystal gaps / shorter barbs for organic rhythm
        float rhythm = mix(0.27, 1.30, smoothstep(0.10, 0.92, h1));

        // Feather-plume silhouette envelope: fuller in lower/mid third, tapering to needle apex
        float env = sin(pow(uPin, 0.62) * RM_PI) * mix(0.78, 1.0, smoothstep(0.0, 0.14, uPin));
        env = max(env, 0.18 * (1.0 - uPin));
        float pinLen = effLen * 0.34 * asymScale * env * rhythm;
        if (pinLen < 0.006) continue;

        // Strict crystalline 60-deg alignment with tiny natural facet variance
        float pSweep = mix(1.06, 0.78, uPin) + (h2 - 0.5) * 0.19;
        vec2 pDir = vec2(cos(pSweep), sin(pSweep));
        vec2 pRel = vec2(s - sAttach, aw);
        float pAlong  = dot(pRel, pDir);
        float pAcross = pDir.x * pRel.y - pDir.y * pRel.x;
        float pu = rm_sat(pAlong / max(pinLen, 1e-4));
        // Gentle crystal-feather forward arc
        pAcross -= (0.044 + 0.11*h1) * pinLen * pu * pu;

        // Sharp secondary barb rib
        float pw0 = mix(0.0046, 0.0018, uPin) * (0.76 + 0.36 * h2);
        vec2 pinBar = rm_crystalBlade(vec2(pAlong, abs(pAcross)), vec2(-0.002, 0.0), vec2(1.0, 0.0),
                                      pinLen + 0.002, pw0, pw0 * 0.14);
        float pCov = 1.0 - smoothstep(-aa * 0.85, aa * 0.85, pinBar.x);
        if (pCov > 0.001) {
            float hPin = clamp(-pinBar.x / max(pw0, 1e-4), 0.0, 1.0) * mix(0.76, 0.24, pu) * (1.0 - 0.32 * uPin);
            float pSpk = (1.0 - smoothstep(0.0, pw0 * 0.55, pinBar.y)) * pCov * 0.88;
            cov   = max(cov, pCov * 0.94);
            hBest = max(hBest, hPin * pCov);
            spark = max(spark, pSpk);
            thick = max(thick, pCov * mix(0.72, 0.25, pu));
        }

        // 3. Translucent striated crystalline feather vane + tertiary 60-deg micro-needles
        if (pinLen > 0.016 && pAlong > -0.003 && pAlong < pinLen * 1.02) {
            float vaneW = pinLen * 0.25 * sin(pow(pu, 0.7) * RM_PI) * (0.75 + 0.40 * h1);
            float aAcross = abs(pAcross);
            if (aAcross < vaneW + 0.008) {
                // Fine parallel 60-degree crystal striations radiating off the barb
                float coord60 = (pAlong - aAcross * RM_IT60) * 230.0 + seed * 3.1;
                float stria1 = 1.0 - abs(fract(coord60) - 0.5) * 2.0;
                float stria2 = 1.0 - abs(fract(coord60 * 2.0 + 0.37) - 0.5) * 2.0;
                float stria = pow(rm_sat(stria1), 1.8) * 0.72 + pow(rm_sat(stria2), 2.2) * 0.28;

                // Feathery tapered boundary for the striated crystal sheet
                float edgeEnv = 1.0 - smoothstep(vaneW * 0.22, max(vaneW, 0.002) + aa * 2.0, aAcross);
                float tipEnv  = smoothstep(-0.002, 0.012, pAlong) * (1.0 - smoothstep(pinLen * 0.78, pinLen * 1.01, pAlong));
                float vaneMask = edgeEnv * tipEnv;

                float vCov = vaneMask * (0.16 + 0.62 * stria) * (0.85 - 0.28 * uPin);
                float vH   = vaneMask * (0.12 + 0.36 * stria) * (1.0 - 0.35 * pu);
                float vSpk = vaneMask * pow(stria, 2.0) * 0.68;

                cov   = max(cov, vCov);
                hBest = max(hBest, vH);
                spark = max(spark, vSpk);
                thick = max(thick, vCov * 0.42);
            }

            // Crisp tertiary 60-deg crystal needles sprouting along longer barbs
            if (pinLen > 0.032 && aAcross < pinLen * 0.34) {
                float tPitch = max(pinLen * 0.14, 0.0065);
                float tBase = pAlong - aAcross * RM_IT60;
                float tkC = floor(tBase / tPitch + 0.5);
                const vec2 tDir = vec2(0.5, RM_S60);
                for (int tm = -1; tm <= 0; tm++) {
                    float tk = tkC + float(tm);
                    float tAttach = tk * tPitch;
                    if (tAttach < pinLen * 0.08 || tAttach > pinLen * 0.90) continue;
                    float tu = tAttach / pinLen;
                    float ht = rm_hash12(vec2(tk * 5.7 + k * 17.0, seed + 29.0));
                    float tLen = pinLen * 0.30 * (1.0 - 0.62 * tu) * smoothstep(0.04, 0.22, tu) * (0.62 + 0.68 * ht);
                    float tw = pw0 * 0.48;
                    vec2 tBar = rm_crystalBlade(vec2(pAlong, aAcross), vec2(tAttach, 0.0), tDir, tLen, tw, tw * 0.15);
                    float tCov = 1.0 - smoothstep(-aa * 0.85, aa * 0.85, tBar.x);
                    if (tCov > 0.001) {
                        cov   = max(cov, tCov * 0.84);
                        hBest = max(hBest, clamp(-tBar.x / max(tw, 1e-4), 0.0, 1.0) * 0.44 * tCov);
                        spark = max(spark, (1.0 - smoothstep(0.0, tw * 0.60, tBar.y)) * tCov * 0.65);
                        thick = max(thick, tCov * 0.34);
                    }
                }
            }
        }
    }

    return vec4(rm_sat(cov), hBest, rm_sat(spark), rm_sat(thick));
}

void rm_mergePlume(inout vec4 acc, vec4 p) {
    acc.x = max(acc.x, p.x);
    acc.y = max(acc.y, p.y);
    acc.z = max(acc.z, p.z);
    acc.w = max(acc.w, p.w);
}

// Evaluates the asymmetric window fern-ice field on pane q in [0,1]^2.
// Returns vec4(coverage, height, facetSparkle, thickness).
vec4 rm_evalFrostField(vec2 q, float phase, float aa) {
    float g = rm_sat(phase);
    if (g <= 0.001) return vec4(0.0);

    const vec2 PANE_ASPECT = vec2(1.55, 1.0);
    float W = PANE_ASPECT.x;
    vec2 qa = q * PANE_ASPECT;

    // Very gentle low-frequency thermal drift (preserves crisp crystal geometry, zero seaweed wiggle)
    vec2 drift = vec2(
        rm_fbm(qa * 2.2 + vec2(1.3, 4.7), 2),
        rm_fbm(qa * 2.2 + vec2(8.1, 2.4), 2)
    ) * 0.085;
    drift += 0.006 * vec2(rm_fbm(qa*30.+2.,2), rm_fbm(qa*29.-6.,2));
    vec2 qc = qa + drift;

    // Asymmetric growth progression: cold bottom-left grows earliest & deepest,
    // warm right side (near interior sconce lamp) grows later & more delicately.
    float growLeft  = smoothstep(0.02, 0.94, g);
    float growMid   = smoothstep(0.08, 0.98, g);
    float growRight = smoothstep(0.14, 1.00, g) * 0.88;

    vec4 frost = vec4(0.0);

    // --- 1. Dominant Cold Bottom-Left & Left Sash Colony (deep asymmetric sweep) ---
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.00, 0.99), normalize(vec2( 0.72, -0.69)), 0.86, -0.26,  0.34, growLeft,  1.7, aa));
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.00, 0.72), normalize(vec2( 0.91, -0.41)), 0.62,  0.22, -0.26, growLeft,  3.4, aa));
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.24 * W, 1.00), normalize(vec2( 0.44, -0.90)), 0.56,  0.24,  0.30, growMid,   5.2, aa));
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.09 * W, 1.00), normalize(vec2( 0.22, -0.97)), 0.44, -0.18, -0.28, growLeft,  7.9, aa));

    // --- 2. Upper-Left Sash Sweeping Colony ---
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.00, 0.03), normalize(vec2( 0.83,  0.56)), 0.64,  0.24, -0.32, growLeft, 10.3, aa));
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.20 * W, 0.00), normalize(vec2( 0.45,  0.89)), 0.40, -0.20,  0.26, growMid,  12.6, aa));
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.00, 0.36), normalize(vec2( 0.96, -0.28)), 0.40, -0.18,  0.24, growMid,  14.8, aa));

    // --- 3. Lower-Center Asymmetric Creeping Plume (leaves center-right & upper-center clear) ---
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.46 * W, 1.00), normalize(vec2(-0.28, -0.96)), 0.34,  0.22, -0.25, growMid,  17.1, aa));

    // --- 4. Localized Right & Bottom-Right Colony (delicate, catches warm sconce practical) ---
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(W,    0.98), normalize(vec2(-0.78, -0.62)), 0.54,  0.24, -0.30, growRight, 19.5, aa));
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(0.78 * W, 1.00), normalize(vec2(-0.34, -0.94)), 0.36, -0.20,  0.28, growRight, 22.3, aa));
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(W,    0.64), normalize(vec2(-0.94,  0.34)), 0.34,  0.18, -0.24, growRight, 25.1, aa));
    rm_mergePlume(frost, rm_fernIcePlume(qc, vec2(W,    0.04), normalize(vec2(-0.86,  0.51)), 0.32, -0.18,  0.28, growRight, 28.4, aa));

    // --- 5. Tight Crystalline Sash Seal Rim (strictly hugging the cold frame, NO all-over fog) ---
    float edgeX = min(q.x, 1.0 - q.x) * W;
    float edgeY = min(q.y, 1.0 - q.y);
    float edgeDist = min(edgeX, edgeY);

    // Stronger crystal rim on cold left & bottom rails; minimal near warm right rail & top-center latch
    float coldBias = 1.0 + 0.55 * (1.0 - smoothstep(0.0, 0.65, q.x)) + 0.45 * smoothstep(0.55, 1.0, q.y);
    float latchClear = 1.0 - 0.72 * exp(-pow((q.x - 0.52) / 0.14, 2.0)) * (1.0 - smoothstep(0.0, 0.22, q.y));
    float rimNoise = rm_fbm(qc * 11.0 + vec2(4.2, 9.1), 3) * 0.5 + 0.5;
    float rimReach = (0.018 + 0.048 * g) * coldBias * latchClear;
    float rimMask = (1.0 - smoothstep(rimReach * 0.25, rimReach + 0.025 * rimNoise, edgeDist))
                  * smoothstep(0.02, 0.30, g);

    if (rimMask > 0.005) {
        vec2 nucleation=qc+0.014*vec2(rm_gradientNoise(qc*117.),rm_gradientNoise(qc*103.+7.));
        float hexGrain = rm_hexCrystalGrain(nucleation, 0.42, 129.0);
        float hexFine  = rm_hexCrystalGrain(nucleation, -0.62, 203.0);
        float rCryst = rimMask * (0.34 + 0.66 * max(hexGrain, hexFine * 0.75));
        float rH = rimMask * (0.22 + 0.52 * hexGrain + 0.24 * hexFine);
        float rSpk = rimMask * pow(max(hexGrain, hexFine), 2.0) * 0.78;
        rm_mergePlume(frost, vec4(rCryst * 0.92, rH, rSpk, rCryst * 0.78));
    }

    // Add fine 6-axis hexagonal micro-striation texture onto existing crystal surfaces only
    if (frost.x > 0.01) {
        float microHex = rm_hexCrystalGrain(qc, 0.28, 165.0);
        frost.y += frost.x * microHex * 0.14;
        frost.z = rm_sat(frost.z + frost.x * pow(microHex, 2.4) * 0.34);
    }

    return frost;
}

float selection(vec2 uv) {
    vec2 q = panelUV(uv);
    return panelMask(q);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    float g = rm_sat(phase);
    if (g <= 0.001) return src;

    vec2 q = panelUV(uv);
    float px = 1.0 / max(min(uSize.x, uSize.y), 512.0);
    float aa = clamp(px * 1.35, 0.0006, 0.0028);

    // Evaluate crystal field & finite-difference facet normal
    vec4 f0 = rm_evalFrostField(q, g, aa);
    float eps = max(aa * 0.90, 0.0009);
    float hx = rm_evalFrostField(q + vec2(eps, 0.0), g, aa).y;
    float hy = rm_evalFrostField(q + vec2(0.0, eps), g, aa).y;
    vec2 grad = vec2(hx - f0.y, hy - f0.y) / eps;
    vec3 N = normalize(vec3(-grad.x * 0.022, -grad.y * 0.022, 1.0));

    float cov   = f0.x;
    float h     = f0.y;
    float spark = f0.z;
    float thick = f0.w;

    // Unconditional refracted/diffused background taps (no derivatives in nonuniform branches)
    vec2 refractOff = N.xy * (0.0052 * cov);
    float blurRad = px * mix(0.8, 6.5, rm_sat(cov * 0.75 + thick * 0.45));
    vec2 uvR = clamp(uv + refractOff, vec2(0.001), vec2(0.999));

    vec3 bg0 = rm_srgbToLinear(plate(uvR));
    vec3 bg1 = rm_srgbToLinear(plate(clamp(uvR + vec2( blurRad,  0.4 * blurRad), vec2(0.001), vec2(0.999))));
    vec3 bg2 = rm_srgbToLinear(plate(clamp(uvR + vec2(-blurRad, -0.4 * blurRad), vec2(0.001), vec2(0.999))));
    vec3 bg3 = rm_srgbToLinear(plate(clamp(uvR + vec2(-0.4 * blurRad,  blurRad), vec2(0.001), vec2(0.999))));
    vec3 bg4 = rm_srgbToLinear(plate(clamp(uvR + vec2( 0.4 * blurRad, -blurRad), vec2(0.001), vec2(0.999))));
    vec3 bgFrost = (bg0 * 2.0 + bg1 + bg2 + bg3 + bg4) / 6.0;

    // Exact passthrough in crystal-clear negative spaces (zero all-over gray fog!)
    if (cov <= 0.001) return src;

    vec3 srcLin = rm_srgbToLinear(src);
    float sceneLum = rm_luminance(bgFrost);

    // Physical lighting matching plates/rime.png:
    // - Cool twilight skylight from outside upper-left
    // - Localized warm brass compartment sconce on camera right
    vec3 V = vec3(0.0, 0.0, 1.0);
    vec3 Lsky  = normalize(vec3(-0.42, -0.68, 0.60));
    vec3 Llamp = normalize(vec3( 0.88,  0.14, 0.45));

    float ndlSky  = max(dot(N, Lsky), 0.0);
    float ndlLamp = max(dot(N, Llamp), 0.0);
    float ndv     = max(dot(N, V), 0.05);
    float fresIce = rm_iceFresnel(ndv, 1.31);

    vec3 Hsky  = normalize(Lsky + V);
    vec3 Hlamp = normalize(Llamp + V);
    float specSky  = pow(max(dot(N, Hsky), 0.0), 44.0) * (0.35 + 0.65 * spark);
    float specLamp = pow(max(dot(N, Hlamp), 0.0), 32.0) * (0.40 + 0.60 * spark);

    // Localized warm sconce falloff: strictly concentrated on the right-hand crystals near the lamp
    float lampReach = smoothstep(0.46, 0.98, q.x) * (0.45 + 0.55 * smoothstep(0.18, 0.88, q.y));
    // Facets facing right catch the warm practical glint
    float lampFacet = smoothstep(-0.08, 0.55, N.x) * (0.40 + 0.60 * spark);

    // Cooler edge light on thin crystal silhouettes & twilight-backlit striations
    float edgeLight = (1.0 - smoothstep(0.25, 0.85, thick)) * (0.35 + 0.65 * spark);
    vec3 coolRimCol = vec3(0.66, 0.82, 0.99);

    // Crystal body: refracted dark twilight glass tinted with crisp silver-blue ice scatter
    float ambLift = mix(0.32, 0.85, sqrt(rm_sat(sceneLum * 2.4 + 0.03)));
    vec3 iceShadow = mix(bgFrost * 0.85, vec3(0.18, 0.28, 0.42) * ambLift, 0.62);
    vec3 iceBright = vec3(0.84, 0.91, 0.99) * mix(0.62, 1.04, rm_sat(sceneLum * 1.9 + 0.16));

    // High micro-contrast between shadowed crystal troughs and luminous 6-axis ridges
    float litFactor = rm_sat(0.20 + 0.52 * ndlSky + 0.42 * spark);
    vec3 frostLin = mix(iceShadow, iceBright, litFactor);

    // Translucent twilight transmission through thin feathery ice vanes
    frostLin = mix(bgFrost * (0.95 + 0.35 * spark), frostLin, rm_sat(0.38 + 0.62 * thick));

    // Cool twilight edge refraction & specular sparkle
    frostLin += coolRimCol * (0.28 * edgeLight + 0.24 * fresIce + 0.46 * specSky) * (0.45 + 0.55 * ambLift);

    // Localized warm golden-amber practical glint from the interior brass lamp on the right
    vec3 warmGold = vec3(1.00, 0.68, 0.30);
    frostLin += warmGold * lampReach * (0.28 * ndlLamp * (0.4 + 0.6 * h) + 0.68 * specLamp + 0.38 * lampFacet);

    // Blend cleanly: delicate striated vanes remain translucent, crisp spines & sash frost read solid
    float frostVariation = rm_fbm(q*vec2(16.,11.)+vec2(6.,8.),3);
    float frostDepth = mix(0.30, 1.0, smoothstep(-0.31,0.25,frostVariation));
    float alpha = cov * rm_sat(0.36 + 0.58 * thick + 0.26 * spark) * frostDepth;
    vec3 outLin = mix(srcLin, frostLin, alpha);

    // Gentle highlight shoulder compression
    outLin = outLin / (1.0 + 0.14 * max(outLin - vec3(0.86), vec3(0.0)));
    return clamp(rm_linearToSrgb(outLin), 0.0, 1.0);
}
