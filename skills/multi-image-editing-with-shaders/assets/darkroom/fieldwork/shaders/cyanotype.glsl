// cyanotype.glsl — Chemically printed botanical cyanotype (donor: fern.png) on sunlit cotton rag paper (base: paper.png)
// Redesigned visual mechanism:
//   - Translucent botanical optical density & high-pass vein structure from donor()
//   - Multi-radius directional UV contact-print pale-blue penumbra
//   - Organic asymmetric hand-coated hake-brush margin (no repeating scissor-stroke edges)
//   - Subtle tidal sensitizer wash, irregular capillary drying tides, and fine cotton rag paper tooth
//   - Physically anchored Prussian blue Beer-Lambert absorption preserving desk sunlight & shadows

// --- Color space helpers ---
vec3 cy_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 cy_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float cy_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// --- Hash & TPDF dither ---
uvec3 cy_pcg3d(uvec3 v) {
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.z;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    v ^= v >> 16u;
    v.x += v.y * v.z;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    return v;
}

vec2 cy_hash22(vec2 p) {
    ivec2 q = ivec2(floor(p));
    return vec2(cy_pcg3d(uvec3(uint(q.x), uint(q.y), 0x2545u)).xy >> 8u) * (1.0 / 16777216.0);
}

vec3 cy_ditherTPDF(vec2 fragCoord) {
    vec2 r = cy_hash22(floor(fragCoord));
    return vec3((r.x + r.y - 1.0) / 255.0);
}

// --- Smooth value noise & FBM ---
float cy_hashCell(ivec2 p) {
    uint h = uint(p.x) * 2246822519u + uint(p.y) * 3266489917u + 1597334677u;
    h ^= h >> 16u;
    h *= 2246822519u;
    return float(h ^ (h >> 13u)) / 4294967295.0;
}

float cy_noise2(vec2 p) {
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(
        mix(cy_hashCell(i), cy_hashCell(i + ivec2(1, 0)), f.x),
        mix(cy_hashCell(i + ivec2(0, 1)), cy_hashCell(i + ivec2(1, 1)), f.x),
        f.y
    );
}

float cy_fbm4(vec2 p) {
    float n = 0.0, w = 0.52;
    for (int i = 0; i < 4; i++) {
        n += w * cy_noise2(p);
        p = mat2(1.62, 1.18, -1.18, 1.62) * p + vec2(4.7, 8.3);
        w *= 0.48;
    }
    return n;
}

// Fine cold-press cotton rag paper tooth (micro-pebbled grain, no artificial spiderweb fibers)
float cy_paperTooth(vec2 q) {
    vec2 warp = (vec2(cy_noise2(q * 36.0 + 1.3), cy_noise2(q * 34.0 + 7.9)) - 0.5) * 0.008;
    vec2 p = q + warp;
    float coarse = cy_noise2(p * 115.0);
    float medium = cy_noise2(mat2(0.84, 0.54, -0.54, 0.84) * p * 265.0 + 3.1);
    float fine   = cy_noise2(mat2(0.62, -0.78, 0.78, 0.62) * p * 520.0 + 9.4);
    return 0.42 * coarse + 0.36 * medium + 0.22 * fine;
}

// Organic hand-coated hake-brush sensitizer boundary in panel coordinates q in [0, 1]^2.
// Models 5 broad overlapping horizontal brush passes with asymmetric, non-repeating lift-off edges.
// Returns vec2(signedDist, liftFeather) where signedDist < 0 is inside the coated area.
vec2 cy_brushBoundary(vec2 q, float tooth) {
    // Broad overlapping hake-brush stroke bands (asymmetric left starts & right lift-offs)
    float sL1 = exp(-pow((q.y - 0.19) / 0.13, 2.0)) * 0.024;
    float sL2 = exp(-pow((q.y - 0.46) / 0.15, 2.0)) * -0.014;
    float sL3 = exp(-pow((q.y - 0.73) / 0.14, 2.0)) * 0.028;

    float sR1 = exp(-pow((q.y - 0.24) / 0.14, 2.0)) * -0.018;
    float sR2 = exp(-pow((q.y - 0.54) / 0.16, 2.0)) * 0.030;
    float sR3 = exp(-pow((q.y - 0.80) / 0.13, 2.0)) * 0.016;

    // Slow organic hand wander along each edge (independent seeds so no symmetry or repetition)
    float wanderL = (cy_fbm4(vec2(q.y * 3.4 + 1.1, 2.7)) - 0.5) * 0.055;
    float wanderR = (cy_fbm4(vec2(q.y * 3.1 + 9.4, 6.3)) - 0.5) * 0.062;
    float wanderT = (cy_fbm4(vec2(q.x * 2.9 + 4.2, 1.9)) - 0.5) * 0.044;
    float wanderB = (cy_fbm4(vec2(q.x * 3.3 + 7.8, 5.5)) - 0.5) * 0.048;

    // Subtle hand-brushed skew and natural margin inside the deckled sheet
    float xLeft  = 0.098 + wanderL - sL1 - sL2 - sL3 + 0.010 * (q.y - 0.5);
    float xRight = 0.896 + wanderR + sR1 + sR2 + sR3 - 0.008 * (q.y - 0.5);
    float yTop   = 0.088 + wanderT - 0.009 * (q.x - 0.5);
    float yBot   = 0.908 + wanderB + 0.007 * (q.x - 0.5);

    // Occasional localized dry-brush lift-off wisps on horizontal stroke ends (never a uniform comb)
    float liftZoneL = smoothstep(0.56, 0.86, cy_noise2(vec2(q.y * 6.5 + 2.1, 3.3)));
    float liftZoneR = smoothstep(0.52, 0.84, cy_noise2(vec2(q.y * 5.8 + 8.7, 7.1)));
    float wispL = (cy_noise2(vec2(q.x * 5.0, q.y * 34.0 + 1.4)) - 0.45) * 0.026 * liftZoneL;
    float wispR = (cy_noise2(vec2(q.x * 5.0, q.y * 31.0 + 6.2)) - 0.45) * 0.032 * liftZoneR;

    xLeft  -= wispL;
    xRight += wispR;

    // Soft rounded-rect signed distance from the four irregular brush edges
    float dL = xLeft - q.x;
    float dR = q.x - xRight;
    float dT = yTop - q.y;
    float dB = q.y - yBot;

    float rCorner = 0.022;
    vec2 dPair = vec2(max(dL, dR), max(dT, dB)) + rCorner;
    float sd = length(max(dPair, 0.0)) + min(max(dPair.x, dPair.y), 0.0) - rCorner;

    // Fine cotton paper tooth softly feathers the wet/dry boundary
    sd += (tooth - 0.5) * 0.0065;

    // Feather width varies organically: crisper wet-on-dry edges vs softer lifted dry-brush tails
    float endWeight = smoothstep(0.28, 0.46, abs(q.x - 0.5));
    float liftMask = mix(liftZoneL, liftZoneR, step(0.5, q.x)) * endWeight;
    float feather = mix(0.0075, 0.026, liftMask);

    return vec2(sd, feather);
}

// Evaluate donor specimen silhouette & internal tonal luminance at fuv
// Returns vec3(silhouetteMask, rawLuma, stemWarmth)
vec3 cy_sampleDonor(vec2 fuv, vec3 bgSrgb, float bgLuma) {
    float inFrame = smoothstep(0.004, 0.020, fuv.x) * (1.0 - smoothstep(0.980, 0.996, fuv.x))
                  * smoothstep(0.004, 0.020, fuv.y) * (1.0 - smoothstep(0.980, 0.996, fuv.y));
    vec3 cSrgb = donor(clamp(fuv, 0.001, 0.999));
    float cLuma = cy_luminance(cSrgb);

    float colDist = length(cSrgb - bgSrgb);
    float lumaDiff = (bgLuma > 0.5) ? max(bgLuma - cLuma, 0.0) : max(cLuma - bgLuma, 0.0);
    float chroma = max(cSrgb.r, max(cSrgb.g, cSrgb.b)) - min(cSrgb.r, min(cSrgb.g, cSrgb.b));

    float keySig = max(colDist, max(lumaDiff * 1.1, chroma * 1.15));
    float sil = clamp(smoothstep(0.032, 0.145, keySig) * inFrame, 0.0, 1.0);

    // Relative optical contrast of specimen above background (0..1)
    float relTone = clamp(max(lumaDiff * 1.85, colDist * 1.25), 0.0, 1.0) * inFrame;
    // Woody rachis / thick midribs tend slightly warmer (higher R relative to G) than green lamina
    float stemWarmth = smoothstep(-0.02, 0.09, cSrgb.r - cSrgb.g * 0.86) * sil;

    return vec3(sil, relTone, stemWarmth);
}

float selection(vec2 uv) {
    vec2 q = panelUV(uv);
    float pMask = panelMask(q);
    float tooth = cy_paperTooth(q);
    vec2 bf = cy_brushBoundary(q, tooth);

    // Smooth hand-coated wash mask with organic feathered brush lift-off
    float coat = 1.0 - smoothstep(-bf.y * 0.45, bf.y, bf.x);

    // Subtle dry-brush sensitizer wisps trailing gently from stroke ends
    float endMask = smoothstep(0.32, 0.48, abs(q.x - 0.5));
    float wispNoise = cy_noise2(vec2(q.x * 6.0, q.y * 42.0 + 3.7)) * 0.65 + tooth * 0.35;
    float dryTail = (1.0 - smoothstep(0.0, 0.038, bf.x)) * smoothstep(0.60, 0.88, wispNoise) * endMask;
    coat = max(coat, dryTail * 0.58);

    return clamp(pMask * coat, 0.0, 1.0);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    vec2 q = panelUV(uv);
    vec3 paperLin = cy_srgbToLinear(src);
    vec2 invSize = 1.0 / max(uSize, vec2(1.0));

    // 1. Fine cotton rag tooth coupled with real plate micro-grain
    float tooth = cy_paperTooth(q);
    float plateLuma = cy_luminance(paperLin);
    float avgPlateLuma = 0.25 * (
        cy_luminance(cy_srgbToLinear(plate(uv + vec2( 1.5 * invSize.x, 0.0)))) +
        cy_luminance(cy_srgbToLinear(plate(uv + vec2(-1.5 * invSize.x, 0.0)))) +
        cy_luminance(cy_srgbToLinear(plate(uv + vec2(0.0,  1.5 * invSize.y)))) +
        cy_luminance(cy_srgbToLinear(plate(uv + vec2(0.0, -1.5 * invSize.y))))
    );
    float realGrain = clamp((plateLuma - avgPlateLuma) * 9.0, -0.25, 0.25);

    // 2. Hand-coated brush boundary & subtle tidal sensitizer wash
    vec2 bf = cy_brushBoundary(q, tooth);
    float sd = bf.x;

    vec2 washWarp = (vec2(cy_fbm4(q * 3.2 + 1.5), cy_fbm4(q * 3.0 + 6.8)) - 0.5) * 0.14;
    float tidalWash = cy_fbm4((q + washWarp) * 3.8 + vec2(2.1, 4.4));
    float brushPass = cy_noise2(vec2(q.x * 2.4 + washWarp.x * 2.0, q.y * 13.5 + 1.7));

    // Irregular capillary drying tide along wetter sections of the brush perimeter
    float tidePresence = smoothstep(0.42, 0.78, cy_fbm4(q * 5.2 + vec2(8.3, 1.9)));
    float dryingTide = exp(-pow((sd + 0.011) / (0.010 + 0.012 * tidalWash), 2.0)) * tidePresence;

    // Sensitizer thins smoothly toward the very outer feathered brush tips
    float edgeThin = smoothstep(bf.y * 0.75, -0.022, sd);

    // 3. Auto-sample donor corners so both fern.png and donor swaps key cleanly
    vec3 bgSrgb = 0.25 * (
        donor(vec2(0.02, 0.02)) +
        donor(vec2(0.98, 0.02)) +
        donor(vec2(0.02, 0.98)) +
        donor(vec2(0.98, 0.98))
    );
    float bgLuma = cy_luminance(bgSrgb);

    // Frame the botanical specimen harmoniously inside the hand-coated wash
    vec2 fuv = (q - vec2(0.50, 0.515)) / vec2(0.89, 0.90) + 0.5;
    vec3 center = cy_sampleDonor(fuv, bgSrgb, bgLuma);
    float sil = center.x;
    float relTone = center.y;
    float stemWarmth = center.z;

    // High-pass vein & ridge extraction from donor (reveals internal fern ribs & pinnule structure)
    vec2 vOff = vec2(0.0024, 0.0024);
    float toneN = 0.25 * (
        cy_sampleDonor(fuv + vec2( vOff.x, 0.0), bgSrgb, bgLuma).y +
        cy_sampleDonor(fuv + vec2(-vOff.x, 0.0), bgSrgb, bgLuma).y +
        cy_sampleDonor(fuv + vec2(0.0,  vOff.y), bgSrgb, bgLuma).y +
        cy_sampleDonor(fuv + vec2(0.0, -vOff.y), bgSrgb, bgLuma).y
    );
    float veinRidge = clamp((relTone - toneN) * 5.2, -0.30, 0.45);

    // Multi-radius UV contact-print penumbra (tight undercut + wider directional sun-angle halo)
    vec2 sunBias = vec2(0.0020, 0.0014);
    vec2 pTight = vec2(0.0036, 0.0036);
    float silTight = 0.25 * (
        cy_sampleDonor(fuv + sunBias * 0.4 + vec2( pTight.x,  pTight.y * 0.4), bgSrgb, bgLuma).x +
        cy_sampleDonor(fuv + sunBias * 0.4 + vec2(-pTight.x, -pTight.y * 0.4), bgSrgb, bgLuma).x +
        cy_sampleDonor(fuv + sunBias * 0.4 + vec2(-pTight.x * 0.4,  pTight.y), bgSrgb, bgLuma).x +
        cy_sampleDonor(fuv + sunBias * 0.4 + vec2( pTight.x * 0.4, -pTight.y), bgSrgb, bgLuma).x
    );

    vec2 pWide = vec2(0.0095, 0.0095);
    float silWide = 0.25 * (
        cy_sampleDonor(fuv + sunBias + vec2( pWide.x, 0.0), bgSrgb, bgLuma).x +
        cy_sampleDonor(fuv + sunBias + vec2(-pWide.x, 0.0), bgSrgb, bgLuma).x +
        cy_sampleDonor(fuv + sunBias + vec2(0.0,  pWide.y), bgSrgb, bgLuma).x +
        cy_sampleDonor(fuv + sunBias + vec2(0.0, -pWide.y), bgSrgb, bgLuma).x
    );

    // Translucent botanical optical density:
    //   - Thin leaf lamina transmits partial UV -> delicate pale-to-mid Prussian blue inside leaflets
    //   - Thick veins, midribs & woody rachis block UV strongly -> luminous cream/ice-blue highlights
    //   - Frond edges & tips taper softly via silTight/silWide -> authentic pale blue penumbra
    float coreInterior = sil * smoothstep(0.15, 0.92, silTight);
    float laminaBlock = mix(0.46, 0.78, smoothstep(0.14, 0.62, relTone));
    float veinBoost = clamp(veinRidge * 0.68 + stemWarmth * 0.24, -0.16, 0.30);
    float directBlock = clamp(laminaBlock + veinBoost, 0.24, 0.95) * sil;

    // Slight UV undercut at thin leaflet margins (lifted tips let a soft blue veil creep inward)
    float marginUndercut = sil * (1.0 - coreInterior) * 0.22;
    float penumbraBlock = silTight * 0.34 + silWide * 0.18;

    float uvBlock = clamp(max(directBlock - marginUndercut, penumbraBlock), 0.0, 0.96);
    float uvExposure = clamp(1.0 - uvBlock, 0.0, 1.0);
    // Natural photographic H&D toe/shoulder curve for cyanotype exposure
    uvExposure = smoothstep(0.0, 1.0, pow(uvExposure, 1.18));

    // 4. Chemical Prussian blue density
    float dev = clamp(phase, 0.0, 1.0);
    float devDensity = mix(0.36, 1.82, dev);

    // Pigment settles in cotton paper micro-valleys & follows tidal sensitizer wash
    float paperMod = (0.88 + 0.22 * (1.0 - tooth)) * (1.0 - 0.14 * realGrain);
    float washMod = (0.82 + 0.34 * tidalWash) * (0.93 + 0.14 * brushPass);

    // Tiny residual iron stain even in rinsed paper highlights; irregular tide pools at wet borders
    float baseDensity = devDensity * (0.022 + 0.978 * uvExposure) * paperMod * washMod;
    float tideDensity = dryingTide * (0.28 + 0.55 * uvExposure) * devDensity * 0.38;
    float density = (baseDensity + tideDensity) * mix(0.28, 1.0, edgeThin);

    // Authentic ferric ferrocyanide (Prussian blue) Beer-Lambert absorption:
    // Rich cyan-indigo midtones and velvety dark Prussian shadows, never neon marker blue
    vec3 sigmaPrussian = vec3(3.45, 1.80, 0.91);
    vec3 transmittance = exp(-density * sigmaPrussian);
    vec3 col = paperLin * transmittance;

    // Velvety matte pigment scatter strictly proportional to real desk illumination (paperLin)
    // so shadowed corners and foliage shadows on the desk remain physically anchored
    float deepMask = smoothstep(0.65, 1.75, density);
    vec3 velvetScatter = paperLin * vec3(0.010, 0.032, 0.064) * deepMask * (0.86 + 0.28 * tooth);
    col += velvetScatter;

    vec3 outSrgb = cy_linearToSrgb(col) + cy_ditherTPDF(uv * uSize);
    return clamp(outSrgb, 0.0, 1.0);
}
