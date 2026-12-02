// stormfigure.glsl — Afterglass Quality Pass (base: storm.png, donor: reliquary.png)
// Carves the Reliquary bust from rain-polished veined Carrara marble on the wet storm plinth:
// - Organic domain-warped calcite veining wrapping sculptural contours
// - Materially distinct rain-runoff wet streaks (porous wet-stone diffuse darkening + sharp water clearcoat)
// - Multi-scale donor relief normals preserving authentic face/curl/drapery detail without ball-glint artifacts
// - Cinematic chiaroscuro: deep midnight-indigo shadow side, intense narrow electric-violet bolt facets,
//   selective overhead storm-sky reflection on wet upward-facing planes, and subtle calcite edge translucency
// - Grounded plinth contact occlusion following the carved base curve, directional bolt-cast diffuse shadow
//   across the pale marble plinth, and rain-rippled wet base reflection.

const float SF_PI = 3.14159265359;

// --- Hash & analytic value noise ---

uint sf_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float sf_uintToUnit(uint h) {
    return float(h >> 8u) * (1.0 / 16777216.0);
}

float sf_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return sf_uintToUnit(sf_pcgHash(q.x + sf_pcgHash(q.y)));
}

vec2 sf_quinticFade(vec2 f) {
    return f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
}

vec2 sf_quinticFadeDeriv(vec2 f) {
    return 30.0 * f * f * (f * (f - 2.0) + 1.0);
}

vec3 sf_valueNoiseD(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = sf_quinticFade(f);
    vec2 du = sf_quinticFadeDeriv(f);
    float a = sf_hash12(i);
    float b = sf_hash12(i + vec2(1.0, 0.0));
    float c = sf_hash12(i + vec2(0.0, 1.0));
    float d = sf_hash12(i + vec2(1.0, 1.0));
    float k1 = b - a;
    float k2 = c - a;
    float k3 = a - b - c + d;
    return vec3(a + k1 * u.x + k2 * u.y + k3 * u.x * u.y,
                du * vec2(k1 + k3 * u.y, k2 + k3 * u.x));
}

float sf_fbm(vec2 p) {
    const mat2 oct = mat2(1.68, 1.18, -1.18, 1.68);
    float val = 0.0;
    float w = 0.52;
    for (int i = 0; i < 4; i++) {
        val += w * sf_valueNoiseD(p).x;
        p = oct * p + vec2(11.3, 17.7);
        w *= 0.50;
    }
    return val;
}

float sf_gauss(float v) {
    return exp(-v * v);
}

// --- Color & Khronos PBR neutral tonemap ---

vec3 sf_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow(max((c + 0.055) / 1.055, vec3(1e-6)), vec3(2.4)), step(0.04045, c));
}

vec3 sf_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(max(c, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float sf_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 sf_saturation(vec3 c, float s) {
    return mix(vec3(sf_luminance(c)), c, s);
}

vec3 sf_blackbody(float kelvin) {
    float T = clamp(kelvin, 1000.0, 15000.0);
    float u = (0.860117757 + 1.54118254e-4 * T + 1.28641212e-7 * T * T) /
              (1.0 + 8.42420235e-4 * T + 7.08145163e-7 * T * T);
    float v = (0.317398726 + 4.22806245e-5 * T + 4.20481691e-8 * T * T) /
              (1.0 - 2.89741816e-5 * T + 1.61456053e-7 * T * T);
    float x = 3.0 * u / (2.0 * u - 8.0 * v + 4.0);
    float y = 2.0 * v / (2.0 * u - 8.0 * v + 4.0);
    vec3 xyz = vec3(x / y, 1.0, (1.0 - x - y) / y);
    vec3 rgb = xyz * mat3(3.2406, -1.5372, -0.4986,
                         -0.9689,  1.8758,  0.0415,
                          0.0557, -0.2040,  1.0570);
    rgb = max(rgb, 0.0);
    return rgb / max(max(rgb.r, rgb.g), max(rgb.b, 1e-6));
}

vec3 sf_tonemapNeutral(vec3 c) {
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

// --- Microfacet BRDF & marble optics ---

vec3 sf_fresnelSchlick(float u, vec3 f0) {
    float m = clamp(1.0 - u, 0.0, 1.0);
    float m2 = m * m;
    return f0 + (1.0 - f0) * (m2 * m2 * m);
}

float sf_distributionGGX(float NoH, float alpha) {
    float a2 = alpha * alpha;
    float d = NoH * NoH * (a2 - 1.0) + 1.0;
    return a2 / (SF_PI * d * d);
}

float sf_visibilitySmithGGX(float NoV, float NoL, float alpha) {
    float a2 = alpha * alpha;
    float gv = NoL * sqrt(NoV * NoV * (1.0 - a2) + a2);
    float gl = NoV * sqrt(NoL * NoL * (1.0 - a2) + a2);
    return 0.5 / max(gv + gl, 1e-6);
}

vec3 sf_specularGGX(vec3 n, vec3 v, vec3 l, float roughness, vec3 f0) {
    vec3 h = normalize(v + l);
    float NoL = clamp(dot(n, l), 0.0, 1.0);
    float NoV = max(dot(n, v), 1e-4);
    float NoH = clamp(dot(n, h), 0.0, 1.0);
    float VoH = clamp(dot(v, h), 0.0, 1.0);
    float alpha = max(roughness, 0.035);
    alpha *= alpha;
    return SF_PI * sf_distributionGGX(NoH, alpha) * sf_visibilitySmithGGX(NoV, NoL, alpha) *
           sf_fresnelSchlick(VoH, f0) * NoL;
}

vec3 sf_envBRDFApprox(vec3 f0, float NoV, float roughness) {
    vec4 r = roughness * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
    float a = min(r.x * r.x, exp2(-9.28 * NoV)) * r.x + r.y;
    vec2 ab = vec2(-1.04, 1.04) * a + r.zw;
    return f0 * ab.x + ab.y;
}

float sf_wrapDiffuse(vec3 n, vec3 l, float w) {
    return max((dot(n, l) + w) / ((1.0 + w) * (1.0 + w)), 0.0);
}

vec3 sf_hemisphereLight(vec3 n, vec3 skyColor, vec3 groundColor) {
    return mix(groundColor, skyColor, 0.5 + 0.5 * n.y);
}

float sf_translucency(vec3 n, vec3 v, vec3 l, float distortion, float power, float thickness) {
    vec3 h = normalize(l + n * distortion);
    return pow(clamp(dot(v, -h), 0.0, 1.0), power) * (1.0 - thickness);
}

// --- Marble veining & rain-runoff wet streaks ---

// Carrara/Statuario mineral veining warped along sculptural contours (returns primary & fine vein density)
vec2 sf_marbleVeins(vec2 z, vec2 contourShift) {
    // Diagonal mineral strata tilted across the carved block
    vec2 p = vec2(z.x * 2.1 + z.y * 1.45, -z.x * 1.15 + z.y * 2.45) + contourShift * 0.42;
    vec2 warp1 = vec2(sf_fbm(p * 1.35 + vec2(3.1, 7.4)), sf_fbm(p * 1.35 + vec2(11.7, 2.3)));
    vec2 q = p + (warp1 - 0.5) * 1.65;
    float f1 = sf_fbm(q * 1.85 + vec2(0.8, -2.1));
    float f2 = sf_fbm(q * 3.90 + (warp1 - 0.5) * 1.10 + vec2(6.2, 4.9));

    // Narrow dark calcite veins along zero-crossings of the warped field
    float primary = exp(-pow(abs(f1 - 0.50) * 13.5, 1.6));
    float branch  = exp(-pow(abs(f2 - 0.48) * 18.0, 1.5)) * smoothstep(0.32, 0.68, f1);
    // Subtle mineral clouding around primary veins
    float cloud   = exp(-pow(abs(f1 - 0.50) * 4.5, 1.4));
    return vec2(clamp(primary * 0.85 + branch * 0.55, 0.0, 1.0), cloud);
}

// Distinct rain-runoff wet streaks with meniscus slope (returns vec3(wetFilm, meniscusDx, meniscusDy))
vec3 sf_rainRunoff(vec2 z, vec3 nSurf) {
    // Gravitational water tracks meandering down the bust, subtly deflected by surface X slope
    float streakMask = 0.0;
    float meniscusDx = 0.0;
    float meniscusDy = 0.0;
    for (int i = -1; i <= 1; i++) {
        float col = floor(z.x * 4.6 + 0.5) + float(i);
        float h1 = sf_hash12(vec2(col, 19.0));
        float h2 = sf_hash12(vec2(col, 47.0));
        float h3 = sf_hash12(vec2(col, 83.0));
        // Sparse natural spacing: not every column carries a strong rivulet
        float presence = smoothstep(0.24, 0.72, h3);
        float seed = 6.28318 * h1;
        float cx = (col + 0.42 * (h2 - 0.5)) / 4.6;
        float meander = 0.042 * sin(3.8 * z.y + seed)
                      + 0.020 * sin(8.9 * z.y + 0.5 * seed)
                      + 0.011 * sin(15.4 * z.y + 1.3 * seed)
                      + nSurf.x * 0.028;
        float dist = z.x - (cx + meander);
        float width = mix(0.014, 0.030, h2);
        // Streaks break up and pool intermittently down the vertical height
        float verticalFlow = smoothstep(0.18, 0.62, sf_fbm(vec2(col * 1.7, z.y * 2.8 + h1 * 5.0)));
        float profile = sf_gauss(dist / width) * presence * (0.45 + 0.55 * verticalFlow);
        if (profile > streakMask) {
            streakMask = profile;
            // Raised water-bead meniscus edge derivative
            float edgeSlope = -(dist / max(width * width, 1e-4)) * profile;
            meniscusDx = clamp(edgeSlope * 0.012, -0.35, 0.35);
            meniscusDy = -0.04 * profile;
        }
    }

    // Rain-exposed upward-facing planes (crown, brow ridge, nose bridge, shoulder drapery) stay glossy wet
    float rainExposure = smoothstep(-0.08, 0.58, nSurf.y) * 0.72 + smoothstep(-0.10, 0.55, -nSurf.x) * 0.22;
    // Broad damp patches vs sheltered drier stone
    float dampPatch = smoothstep(0.26, 0.76, sf_fbm(z * vec2(3.6, 2.2) + vec2(2.7, -1.3)));
    float wetFilm = clamp(0.18 + 0.34 * dampPatch + 0.42 * rainExposure + 0.62 * streakMask, 0.0, 1.0);
    return vec3(wetFilm, meniscusDx, meniscusDy);
}

// --- Plinth geometry & shadow envelope ---

// Carved base curve in zone coordinates (matches reliquary.png bust base)
float sf_baseCurveY(float zx) {
    return 0.985 - 0.042 * zx * zx - 0.010 * zx;
}

// Plinth top mask covering contact seam, directional right-cast shadow, and wet reflection apron
float sf_plinthEnvelope(vec2 z) {
    float by = sf_baseCurveY(clamp(z.x, -0.85, 0.85));
    // Tight contact collar directly under the curved base
    float contactX = 1.0 - smoothstep(0.68, 0.98, abs(z.x));
    float contactY = smoothstep(by - 0.06, by + 0.01, z.y) * (1.0 - smoothstep(by + 0.04, by + 0.16, z.y));
    float contactEnv = contactX * contactY;

    // Directional cast shadow stretching toward camera-right across the pale plinth top
    float castR = length((z - vec2(0.58, 1.005)) / vec2(0.98, 0.165));
    float castEnv = 1.0 - smoothstep(0.45, 1.0, castR);
    float onPlinthX = smoothstep(-0.92, -0.68, z.x) * (1.0 - smoothstep(1.28, 1.58, z.x));
    float onPlinthY = smoothstep(0.84, 0.94, z.y) * (1.0 - smoothstep(1.14, 1.32, z.y));
    castEnv *= onPlinthX * onPlinthY;

    // Wet reflection apron immediately below the base on the pale plinth top
    float reflX = 1.0 - smoothstep(0.64, 0.94, abs(z.x));
    float reflY = smoothstep(by - 0.02, by + 0.03, z.y) * (1.0 - smoothstep(1.16, 1.34, z.y));
    float reflEnv = reflX * reflY;

    return clamp(max(contactEnv, max(castEnv, reflEnv)), 0.0, 1.0);
}

// Restrained macro half-width profile for subtle global orientation (avoiding ball-glint dominance)
float sf_bustHalfWidth(float zy) {
    float head = mix(0.54, 0.38, smoothstep(-0.65, 0.05, zy));
    float shoulders = mix(head, 0.88, smoothstep(0.05, 0.48, zy));
    return mix(shoulders, 0.76, smoothstep(0.75, 1.00, zy));
}

// --- Rain-polished veined marble relighting ---

vec3 sf_shadeWetMarble(
    vec3 donorLin,
    vec2 z,
    vec3 n,
    vec3 nMacro,
    vec2 reliefGrad,
    float silRim,
    float cavity,
    vec3 skyTopCol,
    vec3 skyRightCol,
    float flash
) {
    vec3 V = vec3(0.0, 0.0, 1.0);
    float dLuma = sf_luminance(donorLin);

    // Authentic camera-left lighting key from reliquary.png (preserves real nose/brow/chin cast shadows)
    float keySignal = smoothstep(0.035, 0.68, dLuma);
    float deepCrevice = 1.0 - smoothstep(0.015, 0.16, dLuma);

    // Organic Carrara marble veining warped over the sculptural relief
    vec2 veins = sf_marbleVeins(z, reliefGrad * 0.35 + nMacro.xy * 0.25);
    float veinStrength = veins.x;
    float veinCloud = veins.y;

    // Rain-runoff wet streaks & surface water film
    vec3 runoff = sf_rainRunoff(z, n);
    float wetFilm = runoff.x;
    // Perturb normal slightly along water-streak menisci so rivulet edges catch sharp specular ticks
    vec3 nWet = normalize(vec3(n.xy + runoff.yz * 0.48, max(n.z, 0.15)));

    // Calcite base albedo: cool-neutral Carrara marble with slate-violet veins
    // Wet-stone darkening physics: water fills micro-pores, lowering diffuse albedo ~38% in wet streaks
    vec3 neutralStone = sf_saturation(donorLin, 0.14);
    vec3 baseStone = clamp(mix(vec3(0.11, 0.12, 0.14), neutralStone * 0.82, 0.72) * vec3(0.92, 0.94, 1.00),
                           vec3(0.025), vec3(0.54));
    vec3 veinTint = mix(vec3(1.0), vec3(0.58, 0.62, 0.72), veinCloud * 0.28);
    veinTint = mix(veinTint, vec3(0.30, 0.34, 0.45), veinStrength * 0.62);
    float wetDarken = mix(1.0, 0.60, smoothstep(0.28, 0.92, wetFilm));
    vec3 albedo = baseStone * veinTint * wetDarken;

    // Distinct dual roughness: mirror-wet rivulets (0.04..0.09) vs satin damp marble (0.24..0.40)
    float coatRough  = mix(0.24, 0.042, smoothstep(0.22, 0.92, wetFilm));
    float stoneRough = mix(0.42, 0.20, wetFilm) + 0.04 * veinStrength;

    // Directional lightning bolt at camera-left (elevated back-left bolt in storm.png)
    vec3 L_bolt  = normalize(vec3(-0.90, 0.30, 0.31));
    vec3 L_facet = normalize(vec3(-0.95, 0.24, 0.20));
    vec3 L_rim   = normalize(vec3(-0.96, 0.20, -0.19));
    vec3 L_sky   = normalize(vec3(-0.12, 0.94, 0.32));

    // Electric lavender-white lightning core & cool violet corona matching storm.png
    vec3 boltCol  = mix(sf_blackbody(14000.0), vec3(0.90, 0.82, 1.00), 0.52);
    vec3 facetCol = vec3(0.95, 0.89, 1.00);
    vec3 rimCol   = vec3(0.92, 0.84, 1.00);

    float flashCurve = pow(flash, 1.08);
    float boltPower  = 0.24 + 2.65 * flashCurve;
    float rimPower   = 0.22 + 3.10 * flashCurve;

    // Cinematic chiaroscuro ambient: deep midnight-indigo on shadow side, storm-violet sky overhead
    vec3 skyAmb    = mix(vec3(0.028, 0.044, 0.110), skyTopCol * 0.42 + vec3(0.045, 0.055, 0.135), flash);
    vec3 rightAmb  = mix(vec3(0.010, 0.016, 0.042), skyRightCol * 0.22 + vec3(0.014, 0.022, 0.055), flash);
    vec3 groundAmb = mix(vec3(0.014, 0.018, 0.036), vec3(0.036, 0.040, 0.068), flash);

    float rightFacing = smoothstep(-0.15, 0.72, n.x);
    vec3 envSky = mix(skyAmb, rightAmb, rightFacing * 0.78);
    vec3 hemi = sf_hemisphereLight(n, envSky, groundAmb);

    // Sculptural cavity AO & deep base contact self-occlusion
    float by = sf_baseCurveY(clamp(z.x, -0.85, 0.85));
    float baseAO = 1.0 - 0.68 * smoothstep(by - 0.14, by + 0.01, z.y);
    float ao = clamp(cavity * baseAO * (1.0 - 0.25 * deepCrevice), 0.16, 1.05);

    // Chiaroscuro diffuse key: let real donor key/shadows drive the terminator sharply
    float wrapKey = sf_wrapDiffuse(n, L_bolt, 0.08);
    float boltTerm = smoothstep(-0.18, 0.72, dot(n, L_bolt));
    float combinedKey = mix(wrapKey * (0.20 + 0.80 * keySignal), keySignal * (0.35 + 0.65 * boltTerm), 0.62);
    // Keep the shadow side genuinely dark and indigo-cooled
    float shadowSide = clamp(1.0 - combinedKey * 1.35, 0.0, 1.0);
    vec3 shadowTint = mix(vec3(1.0), vec3(0.36, 0.50, 1.15), shadowSide * 0.78);

    vec3 diffBolt = albedo * boltCol * combinedKey * boltPower;
    vec3 diffAmb  = albedo * hemi * shadowTint * (0.78 + 0.24 * flash);

    // Subtle cool calcite subsurface transmission along thin bolt-lit edges (nose tip, curls, drapery)
    float thinEdge = clamp(0.18 + 0.75 * silRim + 0.35 * smoothstep(0.35, 0.85, -n.x), 0.0, 1.0);
    float sss = sf_translucency(n, V, L_bolt, 0.32, 3.8, 1.0 - thinEdge) * (0.35 + 0.65 * keySignal);
    vec3 sssCol = vec3(0.56, 0.62, 0.98) * albedo * sss * (0.10 + 0.42 * flashCurve);

    // Dual-lobe wet marble specular:
    // 1) Satin stone lobe (restrained so it never reads as a generic plastic ball glint)
    float specGate = smoothstep(0.02, 0.45, keySignal) * (0.30 + 0.70 * smoothstep(-0.20, 0.55, -n.x));
    vec3 specStone = sf_specularGGX(n, V, L_bolt, stoneRough, vec3(0.042))
                   * boltCol * boltPower * 0.34 * specGate;

    // 2) Intense narrow bolt-side wet facets (tight GGX driven by relief + wet rivulet normal)
    float wetBoost = smoothstep(0.28, 0.92, wetFilm);
    vec3 specBoltFacet = sf_specularGGX(nWet, V, L_facet, coatRough, vec3(0.036))
                       * facetCol * boltPower * (0.45 + 1.55 * wetBoost) * specGate;

    // 3) Selective storm-sky reflection on wet upward-facing planes (crown, brow, hair waves, shoulders)
    vec3 R = reflect(-V, nWet);
    float NoV = max(dot(nWet, V), 0.0);
    float upMask = smoothstep(-0.05, 0.62, R.y) * (0.28 + 0.72 * wetBoost);
    vec3 skyReflCol = mix(skyRightCol, skyTopCol, smoothstep(-0.35, 0.45, -R.x));
    vec3 specSky = sf_specularGGX(nWet, V, L_sky, mix(0.26, 0.085, wetBoost), vec3(0.028))
                 * (skyReflCol * 1.45 + vec3(0.14, 0.18, 0.36) * flash) * (0.45 + 0.85 * wetBoost);
    vec3 envSpec = sf_envBRDFApprox(vec3(0.036), NoV, coatRough)
                 * sf_hemisphereLight(R, skyReflCol * (1.15 + 0.65 * flash), groundAmb * 0.65)
                 * (0.30 + 0.95 * upMask);

    // 4) Crisp narrow camera-left silhouette & grazing ridge rim from the lightning bolt
    float leftFacing = smoothstep(0.08, 0.78, -nWet.x);
    float fresGrazing = pow(clamp(1.0 - NoV, 0.0, 1.0), 3.6);
    float boltRim = max(dot(nWet, L_rim), 0.0) * pow(clamp(1.0 - NoV, 0.0, 1.0), 2.4);
    float rimMask = clamp(silRim * 0.42 + fresGrazing * leftFacing * 0.68 + boltRim * 0.55, 0.0, 1.45)
                  * (0.28 + 0.72 * keySignal);
    vec3 rimLightCol = rimCol * rimMask * rimPower * (0.45 + 0.75 * wetBoost);

    // Faint cool wet-curl rim on the shadow side so carved hair/drapery stays legible against dark clouds
    float rightCurlRim = pow(clamp(1.0 - NoV, 0.0, 1.0), 3.2) * smoothstep(0.25, 0.85, nWet.x)
                       * (0.25 + 0.75 * wetBoost);
    vec3 shadowEdgeGlint = (skyRightCol * 0.55 + vec3(0.06, 0.09, 0.18)) * rightCurlRim * (0.35 + 0.35 * flash);

    vec3 lin = (diffAmb + diffBolt + sssCol) * ao
             + (specStone + specBoltFacet + specSky + envSpec) * (0.42 + 0.58 * ao)
             + rimLightCol
             + shadowEdgeGlint;

    return sf_tonemapNeutral(lin);
}


// Sparse hanging rain beads have a dark refracted core, a bright meniscus
// facing the bolt and a softer inversion of the bright sky at the bottom.
vec3 sf_waterBeads(vec2 q, vec3 stone, float flash, float relief) {
    vec2 tile = q / vec2(21., 26.);
    vec2 id = floor(tile);
    if(sf_hash12(id+vec2(31.,59.)) < 0.67) return stone;
    vec2 center=vec2(sf_hash12(id+74.),sf_hash12(id-19.))*0.58+0.21;
    vec2 delta=(fract(tile)-center)*vec2(21.,26.);
    float seed=sf_hash12(id+vec2(132.,24.));
    float radius=mix(0.92,2.35,seed*seed);
    delta.y/=1.0+0.68*seed;
    float r=length(delta)/radius;
    float coverage=1.-smoothstep(0.71,1.17,r);
    vec2 disc=delta/radius;
    float key=exp(-dot(disc+vec2(.36,.49),disc+vec2(.36,.49))*13.0);
    float caustic=exp(-dot(disc-vec2(.13,.48),disc-vec2(.13,.48))*9.5);
    float gate=coverage*(0.49+0.51*smoothstep(0.02,0.58,relief));
    vec3 bead=stone*(0.74+0.12*r)+vec3(.72,.73,.95)*(key*(0.11+0.31*flash)+0.085*caustic);
    return mix(stone,bead,gate);
}

float sf_side(vec2 p, vec2 a, vec2 b) {
    vec2 e = normalize(b-a);
    return e.x*(p.y-a.y) - e.y*(p.x-a.x);
}
float sf_receiver(vec2 uv) {
    if (uCustom == 1) return 1.0;
    vec2 p=uv*vec2(960.,540.);
    vec2 a=vec2(298.,403.), b=vec2(521.,367.), c=vec2(697.,391.), d=vec2(468.,439.);
    return smoothstep(-0.5,0.8,min(min(sf_side(p,a,b),sf_side(p,b,c)),min(sf_side(p,c,d),sf_side(p,d,a))));
}
// Project the actual donor silhouette onto the horizontal wet stone from the bolt.
float sf_castOnStone(vec2 z){
    float h=(z.y-0.966)/0.139;
    if(h < 0.0 || h > 2.01 || z.x < -0.96 || z.x > 2.35) return 0.0;
    vec2 foot=vec2(z.x-0.73*h,0.972-h);
    vec2 uv=uZone.xy+foot*uZone.zw;
    vec2 pen=(0.045+0.12*h)*uZone.zw;
    float a=0.40*bustAlpha(bustUV(uv));
    a+=0.15*(bustAlpha(bustUV(uv+vec2(pen.x,0.)))+bustAlpha(bustUV(uv-vec2(pen.x,0.))));
    a+=0.15*(bustAlpha(bustUV(uv+vec2(0.,pen.y)))+bustAlpha(bustUV(uv-vec2(0.,pen.y))));
    return a*exp(-0.79*h)*(1.0-smoothstep(1.78,2.01,h));
}

// --- Host contract entry points ---

float selection(vec2 uv) {
    vec2 z = zone(uv);
    if (z.x < -1.12 || z.x > 2.35 || z.y < -1.08 || z.y > 1.38) {
        return 0.0;
    }

    float bustA = 0.0;
    if (abs(z.x) <= 1.06 && abs(z.y) <= 1.06) {
        bustA = clamp(bustAlpha(bustUV(uv)), 0.0, 1.0);
    }

    float castSilhouette=sf_castOnStone(z);
    float plinthEnv = max(sf_plinthEnvelope(z),castSilhouette)*sf_receiver(uv);
    return clamp(bustA + plinthEnv - bustA * plinthEnv, 0.0, 1.0);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    vec2 z = zone(uv);
    if (z.x < -1.12 || z.x > 2.35 || z.y < -1.08 || z.y > 1.38) {
        return src;
    }

    float flash = clamp(phase, 0.0, 1.0);
    vec2 invSize = 1.0 / max(uSize, vec2(1.0));

    float bustA = 0.0;
    vec2 dUV = vec2(0.0);
    if (abs(z.x) <= 1.06 && abs(z.y) <= 1.06) {
        dUV = bustUV(uv);
        bustA = clamp(bustAlpha(dUV), 0.0, 1.0);
    }

    float castSilhouette=sf_castOnStone(z);
    float plinthEnv = max(sf_plinthEnvelope(z),castSilhouette)*sf_receiver(uv);
    float unionM = clamp(bustA + plinthEnv - bustA * plinthEnv, 0.0, 1.0);
    if (unionM <= 1e-4) {
        return src;
    }

    // --- 1. Carved rain-polished veined marble bust ---
    vec3 bustSrgb = src;
    if (bustA > 1e-4) {
        vec3 donorLin = sf_srgbToLinear(donor(dUV));
        float lC = sf_luminance(donorLin);

        // Two-scale donor luminance relief gradients (fine curls/features + medium facial planes)
        // Zero extra bustAlpha calls.
        vec2 s1 = invSize * 1.4;
        float lL1 = sf_luminance(sf_srgbToLinear(donor(bustUV(uv - vec2(s1.x, 0.0)))));
        float lR1 = sf_luminance(sf_srgbToLinear(donor(bustUV(uv + vec2(s1.x, 0.0)))));
        float lU1 = sf_luminance(sf_srgbToLinear(donor(bustUV(uv - vec2(0.0, s1.y)))));
        float lD1 = sf_luminance(sf_srgbToLinear(donor(bustUV(uv + vec2(0.0, s1.y)))));

        vec2 s2 = invSize * 4.5;
        float lL2 = sf_luminance(sf_srgbToLinear(donor(bustUV(uv - vec2(s2.x, 0.0)))));
        float lR2 = sf_luminance(sf_srgbToLinear(donor(bustUV(uv + vec2(s2.x, 0.0)))));
        float lU2 = sf_luminance(sf_srgbToLinear(donor(bustUV(uv - vec2(0.0, s2.y)))));
        float lD2 = sf_luminance(sf_srgbToLinear(donor(bustUV(uv + vec2(0.0, s2.y)))));

        // Multi-scale local cavity AO from donor sculptural creases
        float lAvg1 = 0.25 * (lL1 + lR1 + lU1 + lD1);
        float lAvg2 = 0.25 * (lL2 + lR2 + lU2 + lD2);
        float cavity = clamp(0.88 + 1.45 * (lC - lAvg1) + 0.95 * (lC - lAvg2), 0.42, 1.08);

        // Restrained macro orientation (avoids generic pseudo-3D ball highlight)
        float hw = sf_bustHalfWidth(z.y);
        float hx = clamp(z.x / hw, -0.94, 0.94);
        float hy = clamp(-z.y * 0.36, -0.34, 0.48);
        float hz = sqrt(max(0.18, 1.0 - 0.52 * hx * hx - 0.18 * hy * hy));
        vec3 nMacro = normalize(vec3(hx * 0.62, hy * 0.42, hz));

        // Combine authentic carved relief with fine wet-marble micro-ripple
        vec2 fineGrad = vec2(lL1 - lR1, lD1 - lU1) * 1.95;
        vec2 medGrad  = vec2(lL2 - lR2, lD2 - lU2) * 1.15;
        vec2 reliefGrad = clamp(fineGrad + medGrad, vec2(-0.85), vec2(0.85));
        vec3 microD = sf_valueNoiseD(z * vec2(18.0, 13.0));
        vec3 n = normalize(vec3(nMacro.xy + reliefGrad + microD.yz * 0.022, max(nMacro.z, 0.22)));

        // Single left-shifted bustAlpha tap for exact camera-left silhouette rim
        float silRim = 0.0;
        if (bustA > 0.02) {
            vec2 rimOff = vec2(uZone.z * 0.008, uZone.w * 0.002);
            float leftA = clamp(bustAlpha(bustUV(uv - rimOff)), 0.0, 1.0);
            silRim = clamp((bustA - leftA) * 1.35, 0.0, 1.0);
        }

        // Sample actual storm sky above and to the right of the bust for physically grounded reflections
        vec3 skyTopCol   = sf_srgbToLinear(plate(clamp(uZone.xy + vec2(-0.35 * uZone.z, -1.25 * uZone.w), 0.0, 1.0)));
        vec3 skyRightCol = sf_srgbToLinear(plate(clamp(uZone.xy + vec2(1.45 * uZone.z, -0.45 * uZone.w), 0.0, 1.0)));

        vec3 bustLin = sf_shadeWetMarble(
            donorLin, z, n, nMacro, reliefGrad, silRim, cavity, skyTopCol, skyRightCol, flash
        );
        // Diffuse sky fill reflected from the terrace reaches the shadowed face
        // and drapery. Preserve their photographed low-contrast relief.
        vec3 terrace = sf_srgbToLinear(plate(vec2(0.39, 0.74)));
        vec3 fill = mix(vec3(0.105, 0.098, 0.135), terrace, 0.33);
        bustLin += fill * (0.050 + 0.64 * sqrt(max(lC, 0.0))) * (0.72 + 0.28*cavity);
        bustLin = sf_waterBeads(dUV*uDonorSize*vec2(0.67,0.69), bustLin, flash, lC);
        bustSrgb = clamp(sf_linearToSrgb(bustLin), 0.0, 1.0);
    }

    // --- 2. Grounded plinth contact occlusion, bolt-cast diffuse shadow & wet reflection ---
    vec3 plinthSrgb = src;
    if (plinthEnv > 1e-4 && bustA < 0.999) {
        vec3 srcLin = sf_srgbToLinear(src);
        float srcLuma = sf_luminance(srcLin);
        // Gate cast shadow to the pale marble plinth top (prevents spilling onto dark flagstones off-plinth)
        float plinthSurface = smoothstep(0.035, 0.125, srcLuma);

        float by = sf_baseCurveY(clamp(z.x, -0.85, 0.85));
        float dyBase = z.y - by;

        // 2a. Tight contact ambient occlusion seam faithfully following the curved carved base
        float baseSpan = 1.0 - smoothstep(0.66, 0.90, abs(z.x));
        float seamTight = exp(-abs(dyBase) * 44.0) * baseSpan;
        float seamSoft  = exp(-pow(max(dyBase + 0.006, 0.0) / 0.052, 1.6)) * smoothstep(-0.045, 0.005, dyBase) * baseSpan;
        float contactOcc = clamp(seamTight * 0.82 + seamSoft * 0.54, 0.0, 0.88);

        // 2b. Directional diffuse cast shadow from the camera-left lightning bolt onto the right plinth top
        // Penumbra softens naturally with distance from the bust base
        float distRight = max(z.x - 0.10, 0.0);
        float ySpread = 0.072 + 0.068 * distRight;
        float castCenterY = by + 0.015 + 0.032 * distRight;
        float castY = sf_gauss((z.y - castCenterY) / ySpread);
        float castX = smoothstep(-0.18, 0.30, z.x) * (1.0 - smoothstep(0.65, 1.48, z.x));
        float castShadow = max(castX * castY * (0.36 + 0.44 * flash), castSilhouette*(0.77+0.22*flash))*plinthSurface;

        float totalOcc = clamp(max(contactOcc, castShadow * 0.78) + contactOcc * castShadow * 0.16, 0.0, 0.90);
        // Deep storm-indigo shadow multiply preserving the plinth's real marble veins underneath
        vec3 occTint = mix(vec3(1.0), vec3(0.07, 0.10, 0.22), totalOcc);
        vec3 plinthLin = srcLin * occTint;

        // 2c. Rain-rippled wet reflection of the bust's lower drapery on the pale plinth top
        if (z.y > by - 0.01 && z.y < 1.32 && abs(z.x) < 0.88) {
            float yBaseUV = uZone.y + uZone.w * by;
            float distBelow = max(dyBase, 0.0);
            float ripple = sf_fbm(z * vec2(22.0, 38.0)) - 0.5;
            vec2 reflUV = vec2(
                uv.x + ripple * uZone.z * (0.016 + 0.030 * distBelow),
                2.0 * yBaseUV - uv.y + ripple * uZone.w * 0.012
            );
            vec2 reflDUV = bustUV(reflUV);
            float reflA = clamp(bustAlpha(reflDUV), 0.0, 1.0);

            if (reflA > 0.01) {
                vec3 reflDonor = sf_srgbToLinear(donor(reflDUV));
                float rLuma = sf_luminance(reflDonor);
                float leftLit = fwDescending(0.45, -0.68, z.x);
                vec3 reflLight = mix(
                    vec3(0.04, 0.06, 0.15),
                    vec3(0.72, 0.68, 1.00) * (0.28 + 1.25 * flash),
                    leftLit
                );
                vec3 reflCol = sf_tonemapNeutral(vec3(rLuma * 0.75) * reflLight);
                float wetFade = exp(-distBelow * 8.5) * smoothstep(0.0, 0.032, distBelow);
                float reflStrength = reflA * wetFade * (0.16 + 0.16 * flash)
                                   * (1.0 - 0.62 * seamTight) * plinthSurface;
                plinthLin = mix(plinthLin, reflCol, clamp(reflStrength, 0.0, 0.30));
            }
        }

        plinthSrgb = clamp(sf_linearToSrgb(plinthLin), 0.0, 1.0);
    }

    float wBust = clamp(bustA / max(unionM, 1e-4), 0.0, 1.0);
    return mix(plinthSrgb, bustSrgb, wBust);
}
