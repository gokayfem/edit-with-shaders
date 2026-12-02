// nightpassage.glsl — Afterglass Quality Pass (base: rime.png, donor: aurora.png)
// Photographed double-pane sleeper-car window looking out onto the auroral fjord:
// - Nonuniform dark soda-lime double-pane glass transmission (oblique Beer-Lambert absorption,
//   subtle optical thickness & vertical wash-streak variation, bright-aurora internal pane ghost)
// - Real warm tungsten lamp ghost from the adjacent train cabin sconce (soft trapezoidal shade,
//   downward light pool, and double-glazed parallax ghost) plus warm re-glazed ceiling-lamp reflection
//   and faint mahogany/velvet interior reflection strongest over dark exterior areas
// - Rare asymmetric cold-edge condensation & discrete refracting droplets along the cold sill/corners
//   that bend the exterior aurora and catch warm sconce glints, while keeping the aurora dominant.

const float NP_TAU = 6.28318530718;

// --- Integer hash & 2D hash ---

uint np_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float np_uintToUnit(uint h) { return float(h >> 8u) * (1.0 / 16777216.0); }

float np_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return np_uintToUnit(np_pcgHash(q.x + np_pcgHash(q.y)));
}

vec2 np_hash22(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    uint h1 = np_pcgHash(q.x + np_pcgHash(q.y));
    uint h2 = np_pcgHash(h1 ^ 0x9e3779b9u);
    return vec2(np_uintToUnit(h1), np_uintToUnit(h2));
}

// --- Gradient noise & fBm ---

vec2 np_quinticFade(vec2 f) { return f * f * f * (f * (f * 6.0 - 15.0) + 10.0); }

vec2 np_latticeGradient(vec2 cell) {
    float a = NP_TAU * np_hash12(cell);
    return vec2(cos(a), sin(a));
}

float np_gradientNoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = np_quinticFade(f);
    float va = dot(np_latticeGradient(i), f);
    float vb = dot(np_latticeGradient(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
    float vc = dot(np_latticeGradient(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
    float vd = dot(np_latticeGradient(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
    return mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}

float np_fbm(vec2 p) {
    const mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < 4; i++) {
        sum += amp * np_gradientNoise(p);
        norm += amp;
        amp *= 0.5;
        p = 2.01 * (rot * p) + vec2(17.13, -3.71);
    }
    return 1.4 * sum / norm;
}

// --- Dielectric Fresnel & Beer-Lambert glass optics ---

float np_fresnelDielectric(float cosIncident, float etaIncident, float etaTransmitted) {
    float ci = clamp(abs(cosIncident), 0.0, 1.0);
    float ei = max(etaIncident, 1e-6), et = max(etaTransmitted, 1e-6);
    if (abs(ei - et) < 1e-7) return 0.0;
    float sinT2 = (ei * ei) / (et * et) * max(0.0, 1.0 - ci * ci);
    if (sinT2 >= 1.0) return 1.0;
    float ct = sqrt(max(0.0, 1.0 - sinT2));
    float rs = (ei * ci - et * ct) / max(ei * ci + et * ct, 1e-6);
    float rp = (et * ci - ei * ct) / max(et * ci + ei * ct, 1e-6);
    return clamp(0.5 * (rs * rs + rp * rp), 0.0, 1.0);
}

vec3 np_beerTransmittance(vec3 extinction, float pathLength) {
    return exp(-max(extinction, vec3(0.0)) * max(pathLength, 0.0));
}

// --- Color & Khronos PBR neutral tonemap ---

vec3 np_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow(max((c + 0.055) / 1.055, vec3(1e-6)), vec3(2.4)), step(0.04045, c));
}

vec3 np_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(max(c, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float np_luminance(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

vec3 np_tonemapNeutral(vec3 c) {
    const float startCompression = 0.78;
    const float desaturation = 0.14;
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

// --- Soft neighborhood sample of exterior aurora for mist scatter ---

vec3 np_donorBlur(vec2 duv, float radius) {
    vec2 o = vec2(radius, radius * 1.15);
    vec3 acc = np_srgbToLinear(donor(duv)) * 0.36;
    acc += np_srgbToLinear(donor(duv + vec2(o.x, 0.0))) * 0.16;
    acc += np_srgbToLinear(donor(duv - vec2(o.x, 0.0))) * 0.16;
    acc += np_srgbToLinear(donor(duv + vec2(0.0, o.y))) * 0.16;
    acc += np_srgbToLinear(donor(duv - vec2(0.0, o.y))) * 0.16;
    return acc;
}

// --- Rounded-pane SDF helper ---

float np_roundRectDist(vec2 q, float radius) {
    vec2 p = abs(q - 0.5) - (0.5 - radius);
    return length(max(p, 0.0)) + min(max(p.x, p.y), 0.0) - radius;
}

// --- Photographed warm tungsten sconce lamp ghost (double-pane reflection) ---

// Evaluates a single out-of-focus conical pleated sconce shade + warm downward light pool
vec3 np_sconceGhostSingle(vec2 qc, vec2 center, float scale) {
    vec2 p = (qc - center) / scale;
    // Slightly tilted/foreshortened conical lampshade profile (wider at bottom, narrower at top)
    float shadeH = 0.55;
    float tY = clamp((p.y + shadeH) / (2.0 * shadeH), 0.0, 1.0);
    float halfW = mix(0.22, 0.44, tY);

    // Soft out-of-focus silhouette of the glowing amber lampshade
    float dx = abs(p.x) - halfW;
    float dy = abs(p.y) - shadeH;
    float boxDist = length(max(vec2(dx, dy), 0.0)) + min(max(dx, dy), 0.0);
    float shadeCore = 1.0 - smoothstep(-0.08, 0.14, boxDist);

    // Subtle vertical pleat modulation inside the parchment shade + hotter filament core
    float pleats = 0.90 + 0.10 * cos(p.x * 26.0);
    float bulbCore = exp(-dot((p - vec2(0.0, 0.10)) * vec2(2.6, 2.2), (p - vec2(0.0, 0.10)) * vec2(2.6, 2.2)));
    float bottomRim = exp(-pow((p.y - shadeH * 0.85) * 7.5, 2.0)) * (1.0 - smoothstep(0.32, 0.56, abs(p.x)));

    // Soft downward cone of warm tungsten light spilling onto the reflected wood panel below
    float belowY = max(p.y - shadeH * 0.7, 0.0);
    float coneW = 0.44 + belowY * 0.65;
    float downPool = exp(-pow(p.x / coneW, 2.0) * 1.4) * exp(-belowY * 1.35) * smoothstep(-0.08, 0.18, p.y - shadeH * 0.55);

    // Broad warm halation halo around the reflected sconce
    float halo = exp(-dot(p * vec2(0.95, 0.72), p * vec2(0.95, 0.72)) * 1.25);

    // Warm tungsten blackbody palette (2400K-2900K)
    vec3 coreCol  = vec3(1.00, 0.74, 0.34);
    vec3 shadeCol = vec3(0.96, 0.54, 0.16);
    vec3 poolCol  = vec3(0.78, 0.32, 0.08);

    vec3 col = shadeCol * shadeCore * pleats * (0.68 + 0.42 * tY);
    col += coreCol * (bulbCore * 0.65 + bottomRim * 0.48);
    col += poolCol * (downPool * 0.28 + halo * 0.14);
    return col;
}

// --- Rare edge condensation droplets with hemispherical/teardrop refracting normals ---

// Returns vec4(dropMask, normal.x, normal.y, rimDark) for a single sparse Voronoi droplet layer
vec4 np_dropletLayer(vec2 q, vec2 gridScale, float density, float edgeMask, float seedOffset) {
    vec2 p = q * gridScale;
    vec2 cell = floor(p);
    vec2 f = fract(p);

    float bestMask = 0.0;
    vec2 bestNorm = vec2(0.0);
    float bestRim = 0.0;

    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 id = cell + g;
            float present = np_hash12(id + vec2(seedOffset, seedOffset * 1.7));
            if (present > density) continue;

            vec2 rnd = np_hash22(id + vec2(13.7 + seedOffset, 29.3));
            vec2 center = g + 0.18 + 0.64 * rnd;
            vec2 d = f - center;

            // Slight gravity elongation (teardrop aspect) on larger beads
            float sizeRand = np_hash12(id + vec2(71.1, seedOffset + 4.3));
            float radius = mix(0.11, 0.25, sizeRand * sizeRand) * (0.65 + 0.45 * edgeMask);
            vec2 dDrop = vec2(d.x, d.y * mix(0.95, 0.78, sizeRand));
            float dist = length(dDrop);

            if (dist < radius * 1.22) {
                float u = dist / max(radius, 1e-4);
                float mask = 1.0 - smoothstep(0.86, 1.02, u);
                // Subtle dark refraction rim right outside/inside droplet perimeter
                float rim = exp(-pow((u - 0.96) * 10.0, 2.0)) * 0.45;
                if (mask > bestMask) {
                    bestMask = mask;
                    // Smooth hemispherical lens normal inside the water bead
                    bestNorm = (dDrop / max(radius, 1e-4)) * mask;
                }
                bestRim = max(bestRim, rim);
            }
        }
    }
    return vec4(bestMask, bestNorm, bestRim);
}

// --- Host contract entry points ---

float selection(vec2 uv) {
    // Unconditional panelUV/panelMask evaluation (safe for host anti-aliasing)
    vec2 q = panelUV(uv);
    float baseMask = clamp(panelMask(q), 0.0, 1.0);

    // Protect rounded brass corner mullions and top-center brass pull-tab in rime.png
    vec3 lin = np_srgbToLinear(plate(uv));
    float luma = np_luminance(lin);
    float warmBrass = smoothstep(0.004, 0.035, lin.r - lin.b) * (1.0 - smoothstep(0.06, 0.20, luma));
    float darkGasket = 1.0 - smoothstep(0.008, 0.026, luma);

    float rDist = np_roundRectDist(q, 0.095);
    float inCorner = smoothstep(-0.008, 0.012, rDist);
    float cornerFrame = inCorner * max(warmBrass, darkGasket);

    float inLatch = (1.0 - smoothstep(0.035, 0.068, abs(q.x - 0.54))) * (1.0 - smoothstep(0.055, 0.092, q.y));
    float latchMask = inLatch * max(warmBrass, darkGasket);

    float keepGlass = 1.0 - clamp(max(cornerFrame, latchMask), 0.0, 1.0);
    return clamp(baseMask * keepGlass, 0.0, 1.0);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    float glazing = clamp(phase, 0.0, 1.0);
    vec2 q = panelUV(uv);
    vec2 qc = clamp(q, 0.0, 1.0);

    // Tempered double-pane roller-wave bow (subtle physical distortion)
    vec2 bow = sin(NP_TAU * qc) * 0.0024 + 0.0011 * vec2(
        np_fbm(qc * vec2(4.0, 7.2) + vec2(1.7, 3.3)),
        np_fbm(qc * vec2(4.0, 7.2) + vec2(9.1, -2.4))
    );

    vec2 donorUV = mix(vec2(0.020), vec2(0.980), qc) + bow * (0.40 + 0.60 * glazing);
    donorUV = clamp(donorUV, vec2(0.002), vec2(0.998));

    // --- 1. Nonuniform dark double-pane glass transmission (aurora stays dominant) ---
    vec2 centered = qc - 0.5;
    float oblique = length(centered * vec2(1.18, 0.78));
    // Perspective angle across the sleeper-car window: right & outer edges viewed more obliquely
    float cosTheta = clamp(0.84 - 0.34 * oblique - 0.14 * centered.x, 0.22, 0.96);
    float fresnel = np_fresnelDielectric(cosTheta, 1.0, 1.518);
    // Double-glazing effective reflectance R2 = 2R / (1 + R)
    float R2 = (2.0 * fresnel) / (1.0 + fresnel);

    // Nonuniform smoked/iron-tinted glass absorption + subtle vertical wash-streak attenuation
    float glassPatch = 0.5 + 0.5 * np_fbm(qc * vec2(2.6, 2.2) + vec2(-1.4, 2.8));
    float washStreak = 0.5 + 0.5 * np_fbm(qc * vec2(18.0, 1.8) + vec2(4.2, -0.7));
    float darkEdge = smoothstep(0.18, 0.72, oblique);
    float glassPath = (0.95 + 1.45 * glazing) / max(cosTheta, 0.34)
                    * (0.86 + 0.26 * glassPatch + 0.10 * washStreak + 0.32 * darkEdge);
    // Smoked soda-lime glass extinction (slightly greenish-neutral rail glass)
    vec3 glassTint = np_beerTransmittance(vec3(0.095, 0.042, 0.056), glassPath);

    // Exterior auroral fjord radiance (hero subject)
    vec3 extLin = np_srgbToLinear(donor(donorUV));
    vec3 extSoft = np_donorBlur(donorUV, 0.013);
    float extLuma = np_luminance(extLin);

    // Double-pane internal parallax ghost of only the brightest auroral curtains
    vec2 auroraGhostUV = clamp(donorUV + vec2(0.0068, -0.0038) * (0.55 + 0.65 * glazing), vec2(0.002), vec2(0.998));
    vec3 auroraGhostLin = np_srgbToLinear(donor(auroraGhostUV));
    float auroraGhostMask = smoothstep(0.16, 0.56, np_luminance(auroraGhostLin));
    vec3 doublePaneAurora = auroraGhostLin * auroraGhostMask * vec3(0.86, 1.04, 0.96) * (0.04 + 0.075 * glazing);

    // Slightly deepen exterior shadow toe behind the dark glass while preserving vibrant aurora mid/highs
    vec3 extGrounded = extLin * mix(0.82, 1.02, smoothstep(0.02, 0.24, extLuma));
    vec3 transmitted = (extGrounded + doublePaneAurora) * glassTint * (1.0 - R2 * (0.38 + 0.62 * glazing));

    // --- 2. Asymmetric rare edge condensation & refracting droplets ---
    float rDist = np_roundRectDist(qc, 0.088);
    float edgeD = max(-rDist, 0.0);
    // Cold condensation pools naturally along the bottom sill and lower/outer corners, leaving center crystal clear
    float cornerBias = smoothstep(0.32, 0.72, length(centered * vec2(1.22, 1.15)));
    float bottomBias = smoothstep(0.56, 0.97, qc.y);
    float coldBand = (1.0 - smoothstep(0.008, 0.145, edgeD)) * (0.45 + 0.55 * max(cornerBias, bottomBias));
    float mistFbm = clamp(0.5 + 0.5 * np_fbm(qc * vec2(12.0, 15.0) + vec2(2.3, -4.1)), 0.0, 1.0);
    float mistFine = clamp(0.5 + 0.5 * np_fbm(qc * vec2(36.0, 44.0) - vec2(5.7, 1.3)), 0.0, 1.0);
    float coldMist = coldBand * smoothstep(0.34, 0.80, 0.66 * mistFbm + 0.34 * mistFine)
                   * (0.06 + 0.30 * glazing);

    // Rare discrete water droplets concentrated in the cold corner/sill zone (two scales)
    float dropZone = (1.0 - smoothstep(0.012, 0.165, edgeD))
                   * smoothstep(0.28, 0.78, 0.55 * cornerBias + 0.55 * bottomBias + 0.25 * mistFbm);
    vec4 dLarge = np_dropletLayer(qc, vec2(26.0, 17.0), 0.17 * dropZone, dropZone, 11.0);
    vec4 dSmall = np_dropletLayer(qc, vec2(54.0, 36.0), 0.22 * dropZone, dropZone, 37.0);

    float dropMask = clamp(max(dLarge.x, dSmall.x * 0.85), 0.0, 1.0) * smoothstep(0.08, 0.35, glazing);
    vec2 dropNorm = dLarge.x >= dSmall.x ? dLarge.yz : dSmall.yz;
    float dropRimDark = clamp(max(dLarge.w, dSmall.w * 0.75), 0.0, 1.0) * smoothstep(0.08, 0.35, glazing);

    // Inside each droplet, refract the exterior aurora/fjord view strongly (mini convex lens)
    vec3 col = transmitted;
    if (dropMask > 0.01) {
        vec2 refractUV = clamp(donorUV - dropNorm * vec2(0.036, 0.048), vec2(0.002), vec2(0.998));
        vec3 refractedExt = np_srgbToLinear(donor(refractUV)) * glassTint * 1.12;

        vec3 nDrop = normalize(vec3(dropNorm, sqrt(max(0.08, 1.0 - dot(dropNorm, dropNorm)))));
        vec3 V = vec3(0.0, 0.0, 1.0);
        // Warm cabin sconce glint on the right/upper-right of each droplet
        vec3 L_lamp = normalize(vec3(0.76, -0.18, 0.62));
        vec3 H_lamp = normalize(V + L_lamp);
        float dropSpec = pow(max(dot(nDrop, H_lamp), 0.0), 42.0);
        // Cool aurora rim on the opposite side of the droplet
        float auroraRim = pow(clamp(1.0 - dot(nDrop, V), 0.0, 1.0), 2.5) * smoothstep(-0.2, 0.6, -nDrop.x);

        vec3 dropCol = refractedExt
                     + vec3(1.00, 0.68, 0.28) * dropSpec * (0.45 + 0.55 * glazing)
                     + vec3(0.28, 0.86, 0.62) * auroraRim * (0.14 + 0.22 * extLuma);
        col = mix(col, dropCol, dropMask);
    }
    col *= (1.0 - 0.32 * dropRimDark * (1.0 - dropMask));

    // Cold-edge condensation scatters soft exterior aurora + faint warm cabin light
    vec3 mistScatter = mix(extSoft * vec3(0.86, 1.06, 0.96), vec3(0.11, 0.065, 0.035), 0.26);
    col = mix(col, mistScatter, clamp(coldMist * (1.0 - 0.65 * dropMask), 0.0, 0.46));

    // --- 3. Real warm lamp ghost & sleeper-car interior reflections ---
    vec2 px = 1.0 / max(uSize, vec2(1.0));
    vec3 origLin = np_srgbToLinear(src);
    vec3 origBlur = 0.25 * (
        np_srgbToLinear(plate(uv + vec2(px.x * 5.0, 0.0))) +
        np_srgbToLinear(plate(uv - vec2(px.x * 5.0, 0.0))) +
        np_srgbToLinear(plate(uv + vec2(0.0, px.y * 5.0))) +
        np_srgbToLinear(plate(uv - vec2(0.0, px.y * 5.0)))
    );

    // Preserve ONLY genuinely warm reflections from rime.png (the right-edge sconce sliver & warm brass streaks)
    // and avoid copying the flat cool-gray dusk ceiling oval as a chalky sticker.
    float origWarm = smoothstep(0.008, 0.068, origLin.r - origLin.b * 0.98);
    vec3 nativeWarmRefl = origLin * origWarm * vec3(1.12, 0.92, 0.72) * (0.22 + 0.48 * glazing);

    // Re-glaze the original upper-pane ceiling lamp spot (rime.png qc ~ (0.36, 0.08)) into a soft warm double-pane ghost
    vec2 ceilP1 = (qc - vec2(0.365, 0.082)) / vec2(0.055, 0.022);
    vec2 ceilP2 = (qc - vec2(0.352, 0.088)) / vec2(0.058, 0.024);
    float ceilGhost = exp(-dot(ceilP1, ceilP1) * 1.45) * 0.65 + exp(-dot(ceilP2, ceilP2) * 1.25) * 0.35;
    vec3 warmCeilRefl = vec3(1.00, 0.70, 0.32) * ceilGhost * (0.04 + 0.12 * glazing) * (0.55 + 0.45 * R2);

    // Adjacent train-cabin warm sconce lamp ghost (primary inner-pane + displaced secondary outer-pane ghost)
    // Placed naturally on the right side of the pane opposite the right-wall sconce
    vec2 lampBow = bow * 1.8;
    vec3 lampPrimary   = np_sconceGhostSingle(qc + lampBow, vec2(0.835, 0.565), 0.145);
    vec3 lampSecondary = np_sconceGhostSingle(qc + lampBow, vec2(0.818, 0.572), 0.152);
    // Secondary outer-pane reflection is slightly cooler/dimmer from passing through glass twice
    vec3 sconceGhost = (lampPrimary * 0.72 + lampSecondary * 0.34 * vec3(0.92, 0.98, 0.94))
                     * (0.08 + 0.24 * glazing) * (0.62 + 0.72 * R2);

    // Faint warm mahogany wall & crimson-velvet seat-back reflection veil across oblique/lower dark glass
    // Naturally subtle so bright green aurora easily dominates, while dark fjord mountains reveal real glass depth
    float rightWoodGrad = smoothstep(0.25, 0.98, qc.x) * (0.45 + 0.55 * smoothstep(0.15, 0.85, qc.y));
    float seatVelvetGrad = smoothstep(0.58, 0.98, qc.y) * (0.55 + 0.45 * smoothstep(-0.4, 0.4, centered.x));
    vec3 cabinAmbRefl = (vec3(0.11, 0.055, 0.024) * rightWoodGrad + vec3(0.13, 0.028, 0.022) * seatVelvetGrad)
                      * (0.14 + 0.34 * glazing) * (0.55 + 0.90 * R2);

    // Faint blurred warm cabin trace from base plate (strictly warm-tinted and restrained)
    vec3 cabinVeil = origBlur * vec3(1.10, 0.82, 0.54) * (0.015 + 0.055 * glazing) * (0.45 + 0.75 * R2);

    // Combine: reflections are physically additive on glass, slightly softened inside heavy edge condensation
    float reflClear = 1.0 - 0.38 * coldMist;
    col += (nativeWarmRefl + warmCeilRefl + sconceGhost + cabinAmbRefl + cabinVeil) * reflClear;

    // --- 4. Recessed double-pane rubber-gasket & frame grounding shadow ---
    float sealAO = mix(0.38, 1.0, smoothstep(0.0, 0.036, edgeD));
    float topShadow = mix(0.68, 1.0, smoothstep(0.0, 0.082, qc.y));
    col *= mix(1.0, sealAO * topShadow, 0.55 + 0.45 * glazing);

    // Fine photographic sensor grain matching rime.png
    float grain = (np_hash12(floor(uv * max(uSize, vec2(1.0)))) - 0.5) * 0.008;
    vec3 mapped = np_tonemapNeutral(col);
    return clamp(np_linearToSrgb(mapped) + grain, 0.0, 1.0);
}
