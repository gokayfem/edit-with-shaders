// tideline.glsl — Single-image bioluminescent surf operator (base: tideline.png)
// Phase parameter: emission (0..1, default 0.75)
//
// Redesigned visual mechanism:
// - Localized archipelago of stimulated dinoflagellate islands with genuine dark gaps
//   where breaking foam remains natural twilight whitewater
// - Rich deep cobalt/sapphire subsurface scatter halo hugging near-breaker forms
//   while preserving dark surrounding ocean water
// - Curl-advected turbulent cyan-blue filaments linked to real foam webbing & shear lips
// - Luminous green-white pinpoint crests restricted to highest-shear stimulated tips
// - Sparse multi-scale motes strictly anchored to real foam/swash boundaries
// - Zero donor() calls, derivative-free, exact passthrough outside matte / uMix==0

const float TL_TAU = 6.28318530718;

// --- Integer hashes ---
uint tl_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

uvec3 tl_pcg3d(uvec3 v) {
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

float tl_uintToUnit(uint h) { return float(h >> 8u) * (1.0 / 16777216.0); }
vec2 tl_uintToUnit(uvec2 h) { return vec2(h >> 8u) * (1.0 / 16777216.0); }

float tl_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return tl_uintToUnit(tl_pcgHash(q.x + tl_pcgHash(q.y)));
}

vec2 tl_hash22(vec2 p) {
    ivec2 q = ivec2(floor(p));
    return tl_uintToUnit(tl_pcg3d(uvec3(uint(q.x), uint(q.y), 0x2545u)).xy);
}

// --- Gradient noise, fBm, and ridged turbulent filaments ---
vec2 tl_quinticFade(vec2 f) { return f * f * f * (f * (f * 6.0 - 15.0) + 10.0); }

vec2 tl_latticeGradient(vec2 cell) {
    float a = TL_TAU * tl_hash12(cell);
    return vec2(cos(a), sin(a));
}

float tl_gradientNoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = tl_quinticFade(f);
    float va = dot(tl_latticeGradient(i), f);
    float vb = dot(tl_latticeGradient(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
    float vc = dot(tl_latticeGradient(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
    float vd = dot(tl_latticeGradient(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
    return mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}

float tl_fbm(vec2 p) {
    const mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < 4; i++) {
        sum += amp * tl_gradientNoise(p);
        norm += amp;
        amp *= 0.5;
        p = 2.02 * (rot * p) + vec2(17.13, -3.71);
    }
    return 1.35 * sum / norm;
}

float tl_ridgedFbm(vec2 p) {
    const mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 0.55, weight = 1.0;
    for (int i = 0; i < 4; i++) {
        float n = 1.0 - abs(tl_gradientNoise(p));
        n = n * n * weight;
        weight = clamp(n * 1.8, 0.15, 1.0);
        sum += n * amp;
        amp *= 0.5;
        p = 2.08 * (rot * p) + vec2(-11.4, 7.9);
    }
    return clamp(sum, 0.0, 1.0);
}

// --- Fine Voronoi foam cell walls (used selectively inside active crests) ---
float tl_bubbleWalls(vec2 p) {
    vec2 cell = floor(p), f = fract(p);
    float d1 = 5.0, d2 = 5.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 id = vec2(float(i), float(j));
            vec2 q = id + 0.14 + 0.72 * tl_hash22(cell + id) - f;
            float d = dot(q, q);
            if (d < d1) {
                d2 = d1;
                d1 = d;
            } else {
                d2 = min(d2, d);
            }
        }
    }
    return sqrt(d2) - sqrt(d1);
}

// --- Color, water optics & tonemapping ---
vec3 tl_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 tl_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float tl_luminance(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

vec3 tl_beerTransmittance(vec3 extinction, float pathLength) {
    return exp(-max(extinction, vec3(0.0)) * max(pathLength, 0.0));
}

vec3 tl_tonemapFilmic(vec3 c) {
    c = max(c, 0.0);
    // Highlight-preserving soft knee that keeps saturated deep cobalt & green-white pinpoints clean
    vec3 a = c * (c + 0.0245786) - 0.000090537;
    vec3 b = c * (0.983729 * c + 0.4329510) + 0.238081;
    // Blend linear preservation in shadows/midtones with smooth shoulder in highlights
    float peak = max(c.r, max(c.g, c.b));
    float knee = smoothstep(0.55, 1.65, peak);
    vec3 film = clamp(a / max(b, vec3(1e-4)), 0.0, 1.0);
    // Slight chroma-preserving shoulder so electric cobalt never turns grey
    vec3 reinhard = c / (1.0 + max(peak - 0.72, 0.0) * 0.65);
    return mix(c, mix(reinhard, film, 0.35), knee);
}

// --- Sparse pinpoint bioluminescent motes ---
float tl_motes(vec2 p, float density, float sparsity, float sharpness, vec2 seedOffset) {
    vec2 g = p * density;
    vec2 cell = floor(g);
    vec2 f = fract(g);
    vec2 rnd = tl_hash22(cell + seedOffset);
    float gate = smoothstep(sparsity, 0.995, tl_hash12(cell + seedOffset + vec2(37.1, 19.7)));
    vec2 center = 0.18 + 0.64 * rnd;
    vec2 d = f - center;
    float r2 = dot(d, d);
    return gate * exp(-r2 * sharpness);
}

// --- Multi-scale surf, crest-lip, and halo analysis (derivative-free) ---
struct tl_SurfInfo {
    float zoneMask;
    float skyReject;
    float luma;
    float lFine;
    float lMed;
    float lWide;
    float grad;
    float highPass;
    float foam;
    float boundary;
    float halo;
    float depthWeight;
};

tl_SurfInfo tl_analyzeSurf(vec2 uv) {
    tl_SurfInfo s;
    vec2 z = zone(uv);
    // Clean zone envelope covering surf & wet swash; strict top guard below horizon
    float zx = fwDescending(1.02, 0.90, abs(z.x));
    float zyTop = smoothstep(-0.98, -0.70, z.y);
    float zyBot = fwDescending(1.02, 0.90, z.y);
    s.zoneMask = zx * zyTop * zyBot;

    vec2 px = 1.0 / max(uSize, vec2(1.0));
    vec3 c0 = tl_srgbToLinear(plate(uv));
    float l0 = tl_luminance(c0);

    // 1) Fine 4-tap neighborhood (~2.0 px) for crisp foam lace & breaking crest lips
    vec2 r1 = px * 2.0;
    float lL = tl_luminance(tl_srgbToLinear(plate(uv - vec2(r1.x, 0.0))));
    float lR = tl_luminance(tl_srgbToLinear(plate(uv + vec2(r1.x, 0.0))));
    float lU = tl_luminance(tl_srgbToLinear(plate(uv - vec2(0.0, r1.y))));
    float lD = tl_luminance(tl_srgbToLinear(plate(uv + vec2(0.0, r1.y))));
    s.lFine = 0.25 * (lL + lR + lU + lD);
    s.grad = length(vec2(lR - lL, lD - lU));

    // 2) Medium 4-tap diagonal (~6.0 px) for local foam thickness & crest high-pass
    vec2 rM = px * 6.0;
    float mSum = 0.0;
    mSum += tl_luminance(tl_srgbToLinear(plate(uv + vec2( rM.x,  rM.y))));
    mSum += tl_luminance(tl_srgbToLinear(plate(uv + vec2(-rM.x,  rM.y))));
    mSum += tl_luminance(tl_srgbToLinear(plate(uv + vec2( rM.x, -rM.y))));
    mSum += tl_luminance(tl_srgbToLinear(plate(uv + vec2(-rM.x, -rM.y))));
    s.lMed = mSum * 0.25;

    // 3) Wide 8-tap ring (~14.0 px) for deep cobalt subsurface water scatter around breaking forms
    vec2 r2 = px * 14.0;
    vec2 r2d = r2 * 0.7071;
    float wSum = 0.0;
    wSum += tl_luminance(tl_srgbToLinear(plate(uv + vec2(r2.x, 0.0))));
    wSum += tl_luminance(tl_srgbToLinear(plate(uv - vec2(r2.x, 0.0))));
    wSum += tl_luminance(tl_srgbToLinear(plate(uv + vec2(0.0, r2.y))));
    wSum += tl_luminance(tl_srgbToLinear(plate(uv - vec2(0.0, r2.y))));
    wSum += tl_luminance(tl_srgbToLinear(plate(uv + r2d)));
    wSum += tl_luminance(tl_srgbToLinear(plate(uv - r2d)));
    wSum += tl_luminance(tl_srgbToLinear(plate(uv + vec2(r2d.x, -r2d.y))));
    wSum += tl_luminance(tl_srgbToLinear(plate(uv + vec2(-r2d.x, r2d.y))));
    s.lWide = wSum * 0.125;
    s.luma = l0;

    // Sky, headland, and open-dark-ocean rejection
    float maxC = max(c0.r, max(c0.g, c0.b));
    float minC = min(c0.r, min(c0.g, c0.b));
    float chroma = (maxC - minC) / max(maxC, 0.012);
    float blueBias = (c0.b - c0.r) / max(c0.b, 0.015);
    float warmReject = 1.0 - smoothstep(0.15, 0.36, (c0.r - max(c0.g, c0.b)) / max(maxC, 0.02));

    float smoothSky = smoothstep(0.56, 0.82, blueBias)
                    * (1.0 - smoothstep(0.010, 0.048, s.grad))
                    * (1.0 - smoothstep(0.075, 0.20, l0));
    float chromaGate = (1.0 - smoothstep(0.60, 0.90, chroma)) * warmReject * (1.0 - smoothSky);

    // Keep dark open water & headland strictly dark unless directly bordering active foam
    float localEnergy = max(l0, max(s.lFine * 0.95, s.lWide * 0.82));
    float lumaGate = smoothstep(0.020, 0.072, localEnergy);
    float horizonGuard = smoothstep(-0.88, -0.48, z.y);
    s.skyReject = clamp(lumaGate * mix(0.20, 1.0, chromaGate) * mix(0.28, 1.0, horizonGuard), 0.0, 1.0);

    // Real aerated foam core
    float lowSat = 1.0 - smoothstep(0.26, 0.68, chroma);
    s.foam = smoothstep(0.085, 0.35, l0) * mix(0.45, 1.0, lowSat);

    // High-pass crest ridges & lacy swash edges (strongest at breaking tips & foam filaments)
    s.highPass = clamp((l0 - s.lMed) * 5.2 + max(l0 - s.lFine, 0.0) * 4.0, 0.0, 1.0);
    float edgeSlope = smoothstep(0.016, 0.125, s.grad);
    float lipContrast = smoothstep(0.008, 0.068, abs(s.lFine - l0) + 0.70 * max(l0 - s.lFine, 0.0));
    float nearFoam = smoothstep(0.028, 0.14, max(l0, s.lFine));
    s.boundary = clamp((0.75 * edgeSlope + 0.58 * lipContrast) * nearFoam, 0.0, 1.0);

    // Subsurface scatter halo immediately bordering breaking foam (stronger in darker water next to bright surf)
    float darkAdjacent = 1.0 - 0.65 * s.foam;
    s.halo = smoothstep(0.036, 0.20, max(s.lWide, s.lMed * 0.92)) * darkAdjacent;

    // Perspective / near-breaker emphasis: luminous near-breaker forms & foreground swash,
    // while far background breaker stays more restrained and sparse
    s.depthWeight = mix(0.34, 1.0, smoothstep(-0.62, 0.22, z.y));
    return s;
}

// --- Localized plankton colony islands (true dark gaps between stimulated patches) ---
struct tl_ColonyField {
    float island;       // Main stimulated patch envelope (0 in dark gaps, 1 in active islands)
    float islandHalo;   // Slightly wider cobalt subsurface scatter footprint around islands
    float islandCore;   // Concentrated stimulation cores for green-white pinpoint crests
    float filaments;    // Curl-advected turbulent fluid filaments
    float foamLace;     // Fine reticulated foam texture inside crests
    vec2  warp;
};

tl_ColonyField tl_evalColony(vec2 uv, float em) {
    tl_ColonyField cf;
    float aspect = uSize.x / max(uSize.y, 1.0);
    vec2 pIso = vec2(uv.x * aspect, uv.y);

    // Align colony coordinates with the diagonal wave-crest geometry of tideline.png
    // Waves run roughly along (0.97, 0.24), with wave-normal across (-0.24, 0.97)
    vec2 along  = vec2(0.970, 0.243);
    vec2 across = vec2(-0.243, 0.970);
    vec2 pWave  = vec2(dot(pIso, along), dot(pIso, across));

    // Domain warp for organic turbulent advection
    vec2 w1 = vec2(
        tl_fbm(pIso * 5.5 + vec2(2.3, -4.1)),
        tl_fbm(pIso * 5.5 + vec2(-6.7, 3.8))
    );
    vec2 w2 = vec2(
        tl_fbm(pIso * 14.5 + 1.4 * w1 + vec2(9.1, -1.5)),
        tl_fbm(pIso * 14.5 + 1.4 * w1 + vec2(-3.2, 11.4))
    );
    cf.warp = 0.022 * w1 + 0.009 * w2;

    // Macro & meso archipelago of stimulated plankton patches:
    // Stretched slightly along wave lines so islands break each wave into lit pockets & dark gaps
    vec2 pArch = vec2(pWave.x * 2.85, pWave.y * 5.60) + 0.52 * w1;
    float macroN = 0.5 + 0.5 * tl_fbm(pArch + vec2(1.4, -2.2));
    float mesoN  = 0.5 + 0.5 * tl_fbm(vec2(pWave.x * 6.4, pWave.y * 10.5) + 0.85 * w1 + vec2(-4.8, 6.1));

    // Combine into distinct organic islands with genuine dark gaps between them
    float rawPatch = 0.5 + 1.65 * (0.64 * macroN + 0.36 * mesoN - 0.5);

    // Phase slightly expands island coverage while always preserving dark gaps
    float threshLo = mix(0.57, 0.39, em);
    float threshHi = mix(0.74, 0.57, em);
    cf.island     = smoothstep(threshLo, threshHi, rawPatch);
    cf.islandHalo = smoothstep(threshLo - 0.11, threshHi - 0.04, rawPatch);
    cf.islandCore = smoothstep(threshLo + 0.055, threshHi + 0.04, rawPatch);

    // Turbulent fluid filaments (ridged fBm advected along the surf shear)
    vec2 pFil = vec2(pWave.x * 9.5, pWave.y * 15.5) + 1.35 * w1 + 0.55 * w2;
    float filA = tl_ridgedFbm(pFil);
    float filB = tl_ridgedFbm(pFil * 1.95 - 0.7 * w2 + vec2(4.7, -8.3));
    cf.filaments = pow(clamp(0.62 * filA + 0.48 * filB, 0.0, 1.0), 2.1);

    // Reticulated foam cell walls for fine aerated structure inside bright crests
    vec2 flowP = pIso + cf.warp;
    float cellsCoarse = tl_bubbleWalls(flowP * 44.0);
    float cellsFine   = tl_bubbleWalls(flowP * 104.0 - 0.25 * w2);
    float laceCoarse  = 1.0 - smoothstep(0.035, 0.22, cellsCoarse);
    float laceFine    = 1.0 - smoothstep(0.045, 0.18, cellsFine);
    cf.foamLace       = clamp(0.58 * laceCoarse + 0.48 * laceFine, 0.0, 1.0);
    return cf;
}

float selection(vec2 uv) {
    tl_SurfInfo s = tl_analyzeSurf(uv);
    // Matte strictly follows real breaking foam, lacy swash edges, and immediate subsurface halo;
    // keeps twilight sky, dark headland, and open dark water untouched (0.0)
    float surfPresence = max(max(s.foam * 0.94, s.boundary * 1.15), s.halo * 0.88);
    float matte = s.zoneMask * s.skyReject * smoothstep(0.055, 0.36, surfPresence);
    return clamp(matte, 0.0, 1.0);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    float em = clamp(phase, 0.0, 1.0);
    tl_SurfInfo s = tl_analyzeSurf(uv);
    tl_ColonyField cf = tl_evalColony(uv, em);
    vec2 z = zone(uv);

    float aspect = uSize.x / max(uSize.y, 1.0);
    vec2 pIso = vec2(uv.x * aspect, uv.y);

    // Physical emission gain driven by phase (0..1, default 0.75)
    float gain = mix(0.10, 1.85, pow(em, 1.15));

    // Depth-weighted stimulation masks:
    // Near-breaker forms and active swash glow richly; far breaker has sparse localized pockets
    float islandActive = cf.island * s.depthWeight;
    float haloActive   = cf.islandHalo * mix(0.45, 1.0, s.depthWeight);
    float coreActive   = cf.islandCore * s.depthWeight;

    // --- Spectral dinoflagellate palette (linear light) ---
    // 1) Rich deep cobalt/sapphire subsurface scatter (460-475 nm attenuated through dark water)
    vec3 colCobalt   = vec3(0.002, 0.14, 0.49);
    // 2) Electric blue-cyan stimulated shear filaments (475-488 nm peak)
    vec3 colElectric = vec3(0.012, 0.46, 0.98);
    vec3 colTurq     = vec3(0.04, 0.82, 0.92);
    // 3) Luminous green-white pinpoint crests (dense aerated bioluminescent core)
    vec3 colPinpoint = vec3(0.58, 1.00, 0.88);
    vec3 colHotCore  = vec3(0.86, 1.00, 0.95);

    // Beer-Lambert seawater spectral absorption on subsurface halo
    float scatterPath = mix(1.85, 0.22, clamp(s.foam + 0.55 * s.boundary, 0.0, 1.0));
    vec3 waterAbsorb = tl_beerTransmittance(vec3(0.85, 0.22, 0.05), scatterPath);

    // --- Layer 1: Rich deep cobalt subsurface halo around stimulated breakers ---
    // Hugs the water immediately beneath/around lit breakers; drops to 0 in dark gaps & open water
    float haloEnergy = s.halo * haloActive * (0.48 + 0.52 * cf.filaments);
    vec3 haloEmit = colCobalt * waterAbsorb * haloEnergy * (1.25 * gain);

    // --- Layer 2: Turbulent filaments along real foam boundaries & swash webbing ---
    float filStruct = 0.28 + 0.95 * cf.filaments * (0.60 + 0.40 * cf.foamLace);
    float shearRibbon = (s.boundary * 0.92 + s.foam * 0.34) * islandActive * filStruct;
    vec3 filColor = mix(colCobalt * 1.45, mix(colElectric, colTurq, cf.filaments), smoothstep(0.06, 0.57, shearRibbon + 0.15 * islandActive));
    vec3 filamentEmit = filColor * shearRibbon * (1.35 * gain);

    // --- Layer 3: Luminous near-breaker forms & green-white pinpoint crests ---
    // Restrict green-white brilliance strictly to high-shear breaking crest tips & dense foam ridges
    float crestBody = s.foam * (0.35 + 0.65 * cf.foamLace) * islandActive * (0.50 + 0.50 * s.boundary);
    float pinpointMask = pow(clamp(s.highPass * 0.75 + s.boundary * 0.55, 0.0, 1.0), 1.8)
                       * smoothstep(0.14, 0.58, s.foam)
                       * (0.35 + 0.65 * cf.foamLace)
                       * coreActive;
    vec3 crestEmit = mix(colElectric, colTurq, 0.55) * crestBody * (0.78 * gain)
                   + mix(colPinpoint, colHotCore, smoothstep(0.25, 0.85, pinpointMask * em)) * pinpointMask * (2.65 * gain);

    // --- Layer 4: Sparse pinpoint motes linked strictly to actual foam & receding swash edges ---
    float moteA = tl_motes(pIso + 0.35 * cf.warp, 135.0, 0.84, 58.0, vec2(11.3, 4.7));
    float moteB = tl_motes(pIso * 1.17 - 0.28 * cf.warp, 260.0, 0.80, 74.0, vec2(53.9, 29.1));
    // Motes only exist where actual foam lace or swash edge exists, strongest in foreground/mid swash
    float foamAnchor = smoothstep(0.08, 0.42, s.boundary * 0.95 + s.foam * 0.45) * s.skyReject;
    float swashProximity = smoothstep(-0.35, 0.55, z.y);
    float moteGate = foamAnchor * mix(0.22, 1.0, cf.islandHalo) * mix(0.35, 1.0, swashProximity);
    vec3 moteEmit = mix(colTurq, colHotCore, 0.68) * (0.90 * moteA + 0.75 * moteB) * moteGate * (2.40 * gain);

    // --- Layer 5: Subtle deep cobalt reflection on wet sand right below active foreground swash ---
    float wetSand = smoothstep(0.22, 0.82, z.y) * smoothstep(0.014, 0.085, s.luma) * (1.0 - s.foam);
    vec3 sandBounce = colCobalt * wetSand * s.halo * cf.islandHalo * (0.38 * gain);

    // --- Linear-light composition ---
    // In dark gaps (islandActive ~ 0), baseLin stays natural twilight surf — NO uniform cyan tint!
    // Inside lit islands, gently deepen/cool the local foam substrate so the bioluminescence pops
    // with photographic contrast against dark surrounding water.
    vec3 baseLin = tl_srgbToLinear(src);
    float localStim = clamp(islandActive * (s.foam + 0.6 * s.boundary) * em, 0.0, 1.0);
    vec3 substrate = mix(baseLin, baseLin * vec3(0.52, 0.76, 1.02), localStim * 0.58);

    vec3 radiance = substrate + haloEmit + filamentEmit + crestEmit + moteEmit + sandBounce;

    vec3 mapped = tl_tonemapFilmic(radiance);
    return clamp(tl_linearToSrgb(mapped), 0.0, 1.0);
}
