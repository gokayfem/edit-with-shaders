// borrowedsky.glsl — Curved smoked-gold astronaut visor reflecting volcanic peak (donor: fault.png)
// Upstream routines adapted from:
//   - _ref_shader-skills/skills/shader-art-coding/glsl/color.glsl:
//       srgbToLinear, linearToSrgb, luminance, saturation
//   - _ref_shader-skills/skills/shader-art-coding/glsl/hash.glsl:
//       pcgHash, pcg3d, uintToUnit, hash12, hash22
//   - _ref_shader-skills/skills/shader-art-coding/glsl/noise.glsl:
//       quinticFade, latticeGradient, gradientNoise
//   - _ref_shader-skills/skills/shader-art-coding/glsl/shading.glsl:
//       fresnelSchlick, distributionGGX, visibilitySmithGGX, specularGGX
//   - _ref_shader-skills/skills/shader-art-coding/glsl/tonemap.glsl:
//       tonemapNeutral
//   - _ref_shader-skills/skills/shader-art-coding/glsl/post.glsl:
//       ditherTPDF
//   - _ref_glsl-studies/materials/lib/06_thinfilm.glsl:
//       SOAPFILM_CMF, soapFilmSinc, soapFilmReflectance (thin-film visor coating interference)

const float BS_PI  = 3.14159265359;
const float BS_TAU = 6.28318530718;

// CIE-1931 16-band color matching weights -> linear sRGB (from 06_thinfilm.glsl: SOAPFILM_CMF)
const vec3 BS_CMF[16] = vec3[16](
    vec3( 0.0013403, -0.0018440,  0.0188090),
    vec3( 0.0186219, -0.0203736,  0.1554382),
    vec3( 0.0357044, -0.0436914,  0.3714706),
    vec3(-0.0002627, -0.0181259,  0.3542494),
    vec3(-0.0464533,  0.0398033,  0.1769298),
    vec3(-0.0982306,  0.1251771,  0.0477178),
    vec3(-0.1364431,  0.2444673, -0.0089749),
    vec3(-0.0835323,  0.2948116, -0.0316863),
    vec3( 0.0684274,  0.2485393, -0.0335970),
    vec3( 0.2535542,  0.1459655, -0.0258438),
    vec3( 0.3743944,  0.0353352, -0.0146618),
    vec3( 0.3370869, -0.0221481, -0.0061251),
    vec3( 0.1895257, -0.0214771, -0.0022593),
    vec3( 0.0682722, -0.0068734, -0.0009272),
    vec3( 0.0156683, -0.0002890, -0.0003820),
    vec3( 0.0023263,  0.0007232, -0.0001573)
);

// --- color.glsl: srgbToLinear, linearToSrgb, luminance, saturation ---
vec3 bs_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 bs_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float bs_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 bs_saturation(vec3 c, float s) {
    return mix(vec3(bs_luminance(c)), c, s);
}

// --- hash.glsl: pcgHash, pcg3d, uintToUnit, hash12, hash22 ---
uint bs_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

uvec3 bs_pcg3d(uvec3 v) {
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

float bs_uintToUnit(uint h) { return float(h >> 8u) * (1.0 / 16777216.0); }
vec2 bs_uintToUnit2(uvec2 h) { return vec2(h >> 8u) * (1.0 / 16777216.0); }

float bs_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return bs_uintToUnit(bs_pcgHash(q.x + bs_pcgHash(q.y)));
}

vec2 bs_hash22(vec2 p) {
    ivec2 q = ivec2(floor(p));
    return bs_uintToUnit2(bs_pcg3d(uvec3(uint(q.x), uint(q.y), 0x2545u)).xy);
}

// --- noise.glsl: quinticFade, latticeGradient, gradientNoise ---
vec2 bs_quinticFade(vec2 f) {
    return f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
}

vec2 bs_latticeGradient(vec2 cell) {
    float a = BS_TAU * bs_hash12(cell);
    return vec2(cos(a), sin(a));
}

float bs_gradientNoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = bs_quinticFade(f);
    float va = dot(bs_latticeGradient(i), f);
    float vb = dot(bs_latticeGradient(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
    float vc = dot(bs_latticeGradient(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
    float vd = dot(bs_latticeGradient(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
    return mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}

// --- shading.glsl: fresnelSchlick, distributionGGX, visibilitySmithGGX, specularGGX ---
vec3 bs_fresnelSchlick(float u, vec3 f0) {
    float m = clamp(1.0 - u, 0.0, 1.0);
    float m2 = m * m;
    return f0 + (1.0 - f0) * (m2 * m2 * m);
}

float bs_distributionGGX(float NoH, float alpha) {
    float a2 = alpha * alpha;
    float d = NoH * NoH * (a2 - 1.0) + 1.0;
    return a2 / (BS_PI * d * d);
}

float bs_visibilitySmithGGX(float NoV, float NoL, float alpha) {
    float a2 = alpha * alpha;
    float gv = NoL * sqrt(NoV * NoV * (1.0 - a2) + a2);
    float gl = NoV * sqrt(NoL * NoL * (1.0 - a2) + a2);
    return 0.5 / max(gv + gl, 1e-6);
}

vec3 bs_specularGGX(vec3 n, vec3 v, vec3 l, float roughness, vec3 f0) {
    vec3 h = normalize(v + l);
    float NoL = clamp(dot(n, l), 0.0, 1.0);
    float NoV = max(dot(n, v), 1e-4);
    float NoH = clamp(dot(n, h), 0.0, 1.0);
    float VoH = clamp(dot(v, h), 0.0, 1.0);
    float alpha = max(roughness, 0.045);
    alpha *= alpha;
    return BS_PI * bs_distributionGGX(NoH, alpha) * bs_visibilitySmithGGX(NoV, NoL, alpha) * bs_fresnelSchlick(VoH, f0) * NoL;
}

// --- 06_thinfilm.glsl: soapFilmSinc, soapFilmReflectance ---
float bs_soapFilmSinc(float x) {
    return abs(x) < 1e-3 ? 1.0 - x * x / 6.0 : sin(x) / x;
}

vec3 bs_thinFilmReflectance(float nm, float cosi, float ior) {
    float ci = clamp(abs(cosi), 1e-4, 1.0);
    float n = max(ior, 1.0);
    float ct = sqrt(max(1.0 - (1.0 - ci * ci) / (n * n), 0.0));
    float rs = (ci - n * ct) / (ci + n * ct);
    float rp = (n * ci - ct) / (n * ci + ct);
    float s2 = rs * rs;
    float p2 = rp * rp;
    float opd = 4.0 * BS_PI * n * max(nm, 0.0) * ct;
    vec3 R = vec3(0.0);
    for (int k = 0; k < 16; k++) {
        float lam = 400.0 + 20.0 * float(k);
        float delta = opd / lam;
        float c = cos(delta) * bs_soapFilmSinc(0.5 * delta * 20.0 / lam);
        float Rs = 2.0 * s2 * (1.0 - c) / max(1.0 + s2 * s2 - 2.0 * s2 * c, 1e-6);
        float Rp = 2.0 * p2 * (1.0 - c) / max(1.0 + p2 * p2 - 2.0 * p2 * c, 1e-6);
        R += BS_CMF[k] * 0.5 * (Rs + Rp);
    }
    return clamp(R, 0.0, 1.0);
}

// --- tonemap.glsl: tonemapNeutral ---
vec3 bs_tonemapNeutral(vec3 c) {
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
    c *= newPeak / peak;
    float g = 1.0 - 1.0 / (desaturation * (peak - newPeak) + 1.0);
    return mix(c, vec3(newPeak), g);
}

// --- post.glsl: ditherTPDF ---
vec3 bs_ditherTPDF(vec2 fragCoord) {
    vec2 r = bs_hash22(floor(fragCoord));
    return vec3((r.x + r.y - 1.0) / 255.0);
}

// Curved visor silhouette distance in calibrated zone coordinates (<= 1 inside visor)
float bs_visorRadius(vec2 z) {
    vec2 q = vec2(z.x * (1.0 + 0.035 * max(z.y, 0.0)), z.y);
    return length(q);
}

// Singularity-free conformal reflection projection onto ordinary photograph (fault.png).
// Avoids atan/asin poles, longitude branch cuts, and grazing mip-fan artifacts completely.
vec2 bs_smoothVisorUV(vec3 R, float yaw) {
    float cy = cos(yaw), sy = sin(yaw);
    vec3 Rr = vec3(cy * R.x + sy * R.z, R.y, -sy * R.x + cy * R.z);
    // Perspective-stereographic projection from behind the dome: smooth C-infinity everywhere on visor
    float denom = 1.45 + max(Rr.z, -0.45);
    vec2 proj = Rr.xy / denom;
    // Bound the field of view smoothly at the edge of the source photograph.
    proj = tanh(proj * vec2(2.26, 2.75));
    // Frame volcanic peak + glowing moon in upper dome, flanks across horizon, river in lower curve
    return vec2(0.50 + proj.x * 0.49, 0.485 + proj.y * 0.49);
}

// Fine polycarbonate micro-scratches catching grazing cabin light
float bs_microScratches(vec2 z) {
    vec2 p1 = mat2(0.84, -0.54, 0.54, 0.84) * z;
    vec2 p2 = mat2(0.32,  0.95, -0.95, 0.32) * z;
    float s1 = abs(bs_gradientNoise(vec2(p1.x * 5.0, p1.y * 46.0) + vec2(1.3, 4.7)));
    float s2 = abs(bs_gradientNoise(vec2(p2.x * 6.5, p2.y * 54.0) + vec2(-3.1, 2.2)));
    float hair1 = (1.0 - smoothstep(0.0, 0.055, s1)) * smoothstep(0.15, 0.65, bs_gradientNoise(p1 * 4.5 + 7.1) + 0.5);
    float hair2 = (1.0 - smoothstep(0.0, 0.048, s2)) * smoothstep(0.20, 0.70, bs_gradientNoise(p2 * 5.2 - 3.4) + 0.5);
    return clamp(hair1 * 0.65 + hair2 * 0.55, 0.0, 1.0);
}

float selection(vec2 uv) {
    vec2 z = zone(uv);
    float r = bs_visorRadius(z);
    float px = 2.5 / max(min(uSize.x, uSize.y), 1.0);
    float edge = 1.0 - smoothstep(0.955 - px, 1.005 + px, r);

    // Protect bright matte helmet shell strictly in the outer rim band (keep interior visor glare selected)
    vec3 s = plate(uv);
    float luma = dot(s, vec3(0.2126, 0.7152, 0.0722));
    float chroma = max(s.r, max(s.g, s.b)) - min(s.r, min(s.g, s.b));
    float rimZone = smoothstep(0.85, 0.985, r);
    float brightShell = smoothstep(0.54, 0.76, luma) * (1.0 - smoothstep(0.12, 0.28, chroma));
    float rimProtect = 1.0 - rimZone * brightShell * 0.92;

    return clamp(edge * rimProtect, 0.0, 1.0);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    vec2 z = zone(uv);
    float r = bs_visorRadius(z);

    // Convex polycarbonate visor dome normal (+x right, +y down matching screen UV, +z toward viewer)
    vec2 dome = z * 0.74;
    float d2 = min(dot(dome, dome), 0.90);
    float nz = sqrt(max(1.0 - d2, 0.10));

    // Subtle thermoformed optical surface undulation
    float n1 = bs_gradientNoise(z * 3.2 + vec2(1.7, -2.3));
    float n2 = bs_gradientNoise(z * 6.4 + vec2(-4.1, 3.2));
    vec3 N = normalize(vec3(dome.x + 0.008 * n1, dome.y + 0.008 * n2, nz));
    vec3 V = normalize(vec3(-z.x * 0.12, -z.y * 0.12, 1.0));
    float NoV = clamp(dot(N, V), 0.02, 1.0);
    vec3 R = reflect(-V, N);

    // phase smoothly pans reflection angle across the curved visor while keeping the peak centered near default (0.61)
    float yaw = (phase - 0.61) * 0.45;
    vec2 rawEuv = bs_smoothVisorUV(R, yaw);
    vec2 euv = clamp(rawEuv, 0.003, 0.997);

    // Graceful edge vignette if extreme yaw nears donor frame border (zero clamped streaks)
    vec2 borderDist = min(rawEuv, 1.0 - rawEuv);
    float donorFade = smoothstep(-0.02, 0.06, min(borderDist.x, borderDist.y));

    // Restrained grazing chromatic dispersion across the curved polycarbonate
    vec2 dispDir = z / max(r, 0.001);
    float dispAmt = 0.0020 * pow(1.0 - NoV, 1.8);
    vec3 envSrgb = vec3(
        donor(clamp(euv + dispDir * dispAmt, 0.003, 0.997)).r,
        donor(euv).g,
        donor(clamp(euv - dispDir * dispAmt, 0.003, 0.997)).b
    );
    vec3 envLin = bs_srgbToLinear(envSrgb);

    // Subtle 4-tap optical curvature softening toward the extreme grazing limb
    float limbSoft = smoothstep(0.55, 0.98, r) * 0.38;
    vec2 eOff = vec2(0.0032, 0.0032);
    vec3 envBlur = 0.25 * (
        bs_srgbToLinear(donor(clamp(euv + vec2( eOff.x, 0.0), 0.003, 0.997))) +
        bs_srgbToLinear(donor(clamp(euv + vec2(-eOff.x, 0.0), 0.003, 0.997))) +
        bs_srgbToLinear(donor(clamp(euv + vec2(0.0,  eOff.y), 0.003, 0.997))) +
        bs_srgbToLinear(donor(clamp(euv + vec2(0.0, -eOff.y), 0.003, 0.997)))
    );
    envLin = mix(envLin, envBlur, limbSoft) * donorFade;
    // Compress photographed twilight into the shorter tonal range of smoked glass.
    envLin = 0.83 * pow(max(envLin, vec3(0.0)), vec3(0.83));

    // Ground the reflected twilight photograph in the smoked visor's exposure:
    // keep the volcanic silhouette dark and crisp, calm over-bright blue sky, preserve warm peak/moon glow
    float envLuma = bs_luminance(envLin);
    float warmEmber = smoothstep(0.02, 0.14, envLin.r - envLin.b);
    envLin = bs_saturation(envLin, mix(0.76, 1.08, warmEmber));
    envLin *= mix(0.78, 0.94, smoothstep(0.015, 0.22, envLuma));

    // Physical gold-dielectric visor coating: subtle warm thin-film shift + Schlick Fresnel
    float coatNm = 265.0 + 48.0 * (1.0 - NoV) + 14.0 * n1;
    vec3 thinFilm = bs_thinFilmReflectance(coatNm, NoV, 1.52);
    vec3 goldTint = vec3(1.00, 0.78, 0.44);
    vec3 deepGold = vec3(0.92, 0.62, 0.26);
    vec3 f0 = mix(vec3(0.045), goldTint * 0.24, 0.62);
    vec3 F = bs_fresnelSchlick(NoV, f0);

    // Gild grazing glass: center stays faithful to the volcanic photograph, edges warm into burnished gold
    float grazing = pow(1.0 - NoV, 2.2);
    vec3 coatColor = mix(
        vec3(0.99, 0.96, 0.91),
        mix(goldTint, 0.72 * deepGold + 0.42 * thinFilm, 0.45),
        0.22 + 0.68 * grazing
    );

    // Extract real photographed visor interior, specular catchlights, warm cabin practicals, and scratches
    vec3 srcLin = bs_srgbToLinear(src);
    float srcLuma = bs_luminance(srcLin);
    vec2 px = 2.2 / max(uSize, vec2(1.0));
    vec3 srcBlurLin = 0.25 * (
        bs_srgbToLinear(plate(clamp(uv + vec2( px.x, 0.0), 0.0, 1.0))) +
        bs_srgbToLinear(plate(clamp(uv + vec2(-px.x, 0.0), 0.0, 1.0))) +
        bs_srgbToLinear(plate(clamp(uv + vec2(0.0,  px.y), 0.0, 1.0))) +
        bs_srgbToLinear(plate(clamp(uv + vec2(0.0, -px.y), 0.0, 1.0)))
    );
    // High-frequency positive detail captures real visor micro-scratches, dust specks, and sharp glints
    vec3 plateScratches = max(srcLin - srcBlurLin, 0.0);

    // Real visor speculars (top-left cabin window, right-side amber console practical, lower suit glow)
    float srcHighlight = smoothstep(0.045, 0.36, srcLuma);
    float warmPractical = smoothstep(0.012, 0.08, srcLin.r - srcLin.b) * smoothstep(0.015, 0.14, srcLuma);

    // Deep smoked visor interior transmission (retains faint face/helmet depth inside the dark glass)
    vec3 interior = srcLin * mix(0.30, 0.76, NoV);

    // Darken reflection smoothly toward the curved smoked perimeter so it never reads as a bright blue screen
    float limbDark = mix(1.0, 0.44, smoothstep(0.42, 0.98, r));
    vec3 reflWeight = mix(vec3(0.56), vec3(0.92), F) * limbDark;

    // Combine smoked interior + curved volcanic reflection under gilded coating
    vec3 col = interior * (1.0 - 0.48 * reflWeight) + envLin * coatColor * reflWeight * 0.96;

    // Subtle gilded grazing rim sheen catching ambient twilight & cabin spill
    float rimSheen = pow(1.0 - NoV, 3.0) * (1.0 - smoothstep(0.86, 1.01, r));
    col += (0.012 + 0.075 * envLin) * mix(deepGold, goldTint, 0.5) * rimSheen;

    // Restore authentic cabin window catchlight, amber right-side practical, and real visor scratches ON TOP
    col += srcLin * (srcHighlight * 0.78 + warmPractical * 0.85);
    col += plateScratches * (1.15 + 1.40 * srcHighlight);

    // Subtle physical GGX glass sheen + delicate micro-scratch catch around the existing top-left key light
    vec3 keyLight = normalize(vec3(-0.58, -0.50, 0.64));
    vec3 ggxSpec = bs_specularGGX(N, V, keyLight, 0.09, vec3(0.045));
    float scratchMask = bs_microScratches(z) * smoothstep(0.025, 0.22, srcLuma);
    col += ggxSpec * vec3(1.0, 0.95, 0.88) * 0.075;
    col += vec3(0.95, 0.90, 0.82) * scratchMask * 0.085;

    // Deep helmet gasket bevel occlusion tucking the curved glass cleanly into the shell
    float rimAO = 1.0 - 0.56 * smoothstep(0.78, 1.005, r);
    col *= rimAO;

    col = bs_tonemapNeutral(col);
    vec3 outSrgb = bs_linearToSrgb(col) + bs_ditherTPDF(uv * uSize);
    return clamp(outSrgb, 0.0, 1.0);
}
