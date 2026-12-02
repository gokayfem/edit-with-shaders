// Nocturne — Structural Morpho Butterfly Scale Material Operator
// Transforms monarch orange/amber wing cells into luminous structural blue/turquoise
// morpho scales while preserving black veins, black borders, white spots, and source shading.
//
// Attributions & Adapted Routines:
// - glsl-studies (MIT, Copyright (c) 2026 Gökay Aydoğan):
//   * materials/lib/06_thinfilm.glsl: NOC_CMF (16-band CIE 1931 CMF integrated from
//     Wyman, Sloan & Shirley, JCGT 2(2) 2013, Eq. 4 / Table 1), noc_sinc,
//     noc_thinFilmIncoherent, noc_thinFilmReflectance, noc_thinFilmSpectrum.
//   * animal/lib/04_ridged_butterfly_wing_scales.glsl: noc_gauss, staggered chitin
//     scale envelope, scalloped tips, longitudinal ridges & cross-links in noc_evalScales
//     (informed by Giraldo & Stavenga, PMC4841846, 2016).
// - shader-skills (MIT, Copyright (c) 2026 gokayfem):
//   * skills/shader-art-coding/glsl/color.glsl: noc_srgbToLinear, noc_linearToSrgb,
//     noc_luminance, noc_linearSrgbToOklab (Bjorn Ottosson Oklab, public domain / MIT),
//     noc_braggPeakNm (Kinoshita et al., Forma 17, 2002).
//   * gallery/morpho.glsl: noc_rot2, noc_pcgHash, noc_uintToUnit, noc_hash12
//     (Jarzynski & Olano, JCGT 9(3), 2020), noc_tonemapNeutral (Khronos PBR Neutral,
//     Apache-2.0 constants), and Morpho Bragg reflectance/melanin response.

const float NOC_PI = 3.14159265359;
const float NOC_TAU = 6.28318530718;

// 16-band CIE 1931 CMF integrated to linear sRGB (D65, equal-energy normalized).
// Adapted from glsl-studies/materials/lib/06_thinfilm.glsl (SOAPFILM_CMF).
const vec3 NOC_CMF[16] = vec3[16](
    vec3(0.0013403, -0.0018440, 0.0188090),
    vec3(0.0186219, -0.0203736, 0.1554382),
    vec3(0.0357044, -0.0436914, 0.3714706),
    vec3(-0.0002627, -0.0181259, 0.3542494),
    vec3(-0.0464533, 0.0398033, 0.1769298),
    vec3(-0.0982306, 0.1251771, 0.0477178),
    vec3(-0.1364431, 0.2444673, -0.0089749),
    vec3(-0.0835323, 0.2948116, -0.0316863),
    vec3(0.0684274, 0.2485393, -0.0335970),
    vec3(0.2535542, 0.1459655, -0.0258438),
    vec3(0.3743944, 0.0353352, -0.0146618),
    vec3(0.3370869, -0.0221481, -0.0061251),
    vec3(0.1895257, -0.0214771, -0.0022593),
    vec3(0.0682722, -0.0068734, -0.0009272),
    vec3(0.0156683, -0.0002890, -0.0003820),
    vec3(0.0023263, 0.0007232, -0.0001573)
);

struct noc_ScaleSample {
    float ridge;
    float links;
    float seed;
    float tipRim;
    float overlapAO;
    vec2 slope;
};

float noc_sat(float x) {
    return clamp(x, 0.0, 1.0);
}

float noc_gauss(float x) {
    return exp(-x * x);
}

float noc_sinc(float x) {
    return abs(x) < 1e-3 ? 1.0 - x * x / 6.0 : sin(x) / x;
}

mat2 noc_rot2(float a) {
    vec2 cs = normalize(vec2(cos(a), sin(a)));
    return mat2(cs.x, cs.y, -cs.y, cs.x);
}

// PCG integer hash adapted from shader-skills/gallery/morpho.glsl.
uint noc_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float noc_uintToUnit(uint h) {
    return float(h >> 8u) * (1.0 / 16777216.0);
}

float noc_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return noc_uintToUnit(noc_pcgHash(q.x + noc_pcgHash(q.y)));
}

// Color transfer, luminance, and Oklab adapted from shader-skills/glsl/color.glsl.
vec3 noc_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow(max((c + 0.055) / 1.055, vec3(1e-6)), vec3(2.4)), step(0.04045, c));
}

vec3 noc_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(max(c, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float noc_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 noc_linearSrgbToOklab(vec3 c) {
    vec3 lms = c * mat3(
        0.4122214708, 0.5363325363, 0.0514459929,
        0.2119034982, 0.6806995451, 0.1073969566,
        0.0883024619, 0.2817188376, 0.6299787005
    );
    lms = sign(lms) * pow(max(abs(lms), vec3(1e-12)), vec3(1.0 / 3.0));
    return lms * mat3(
        0.2104542553,  0.7936177850, -0.0040720468,
        1.9779984951, -2.4285922050,  0.4505937099,
        0.0259040371,  0.7827717662, -0.8086757660
    );
}

// Khronos PBR Neutral tonemap adapted from shader-skills/gallery/morpho.glsl.
vec3 noc_tonemapNeutral(vec3 c) {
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
    c *= newPeak / peak;
    float g = 1.0 - 1.0 / (desaturation * (peak - newPeak) + 1.0);
    return mix(c, vec3(newPeak), g);
}

// First-order Bragg peak wavelength (nm) for periodic chitin/air stack.
// Adapted from shader-skills/glsl/color.glsl (braggPeakNm).
float noc_braggPeakNm(float periodNm, float n, float cosIncidence) {
    float c = clamp(abs(cosIncidence), 0.0, 1.0);
    return 2.0 * periodNm * sqrt(max(n * n - 1.0 + c * c, 0.0));
}

// Unpolarized two-beam Airy thin-film reflectance and incoherent limit.
// Adapted from glsl-studies/materials/lib/06_thinfilm.glsl.
float noc_thinFilmIncoherent(float cosi, float ior) {
    float ci = clamp(abs(cosi), 1e-4, 1.0);
    float n = max(ior, 1.0);
    float ct = sqrt(max(1.0 - (1.0 - ci * ci) / (n * n), 0.0));
    float rs = (ci - n * ct) / (ci + n * ct);
    float rp = (n * ci - ct) / (n * ci + ct);
    float s2 = rs * rs;
    float p2 = rp * rp;
    return 0.5 * (2.0 * s2 / (1.0 + s2) + 2.0 * p2 / (1.0 + p2));
}

vec3 noc_thinFilmReflectance(float nm, float cosi, float ior) {
    float ci = clamp(abs(cosi), 1e-4, 1.0);
    float n = max(ior, 1.0);
    float ct = sqrt(max(1.0 - (1.0 - ci * ci) / (n * n), 0.0));
    float rs = (ci - n * ct) / (ci + n * ct);
    float rp = (n * ci - ct) / (n * ci + ct);
    float s2 = rs * rs;
    float p2 = rp * rp;
    float opd = 4.0 * NOC_PI * n * max(nm, 0.0) * ct;
    vec3 R = vec3(0.0);
    for (int k = 0; k < 16; k++) {
        float lam = 400.0 + 20.0 * float(k);
        float delta = opd / lam;
        float c = cos(delta) * noc_sinc(0.5 * delta * 20.0 / lam);
        float Rs = 2.0 * s2 * (1.0 - c) / max(1.0 + s2 * s2 - 2.0 * s2 * c, 1e-6);
        float Rp = 2.0 * p2 * (1.0 - c) / max(1.0 + p2 * p2 - 2.0 * p2 * c, 1e-6);
        R += NOC_CMF[k] * (0.5 * (Rs + Rp));
    }
    return clamp(R, 0.0, 1.0);
}

vec3 noc_thinFilmSpectrum(float nm, float cosi, float ior) {
    float incoh = noc_thinFilmIncoherent(cosi, ior);
    return clamp(noc_thinFilmReflectance(nm, cosi, ior) / max(2.0 * incoh, 1e-6), 0.0, 1.0);
}

// Source-driven monarch orange/amber segmentation in Oklab.
// Isolates warm orange/amber/golden wing cells while rejecting black veins,
// dark borders, white spots, green foliage, reds/pinks, and blue sky.
float noc_orangeMask(vec3 linRgb, out vec3 lab) {
    lab = noc_linearSrgbToOklab(linRgb);
    if (uCustom == 1) return 1.0;
    float L = lab.x;
    float C = length(lab.yz);
    float safeA = abs(lab.y) < 1e-6 ? 1e-6 : lab.y;
    float h = atan(lab.z, safeA); // radians; monarch orange sits ~0.66..1.52 rad

    // Hue window: rejects pure red (<0.52 rad) and yellow-green (>1.72 rad)
    float hueLow = smoothstep(0.40, 0.62, h);
    float hueHigh = 1.0 - smoothstep(1.54, 1.78, h);
    float warmQuad = smoothstep(-0.005, 0.015, lab.y) * smoothstep(0.005, 0.030, lab.z);
    float hueMatch = hueLow * hueHigh * warmQuad;

    // Absolute + relative chroma reject black veins and warm-tinted white spots
    float absChroma = smoothstep(0.018, 0.052, C);
    float relChroma = smoothstep(0.075, 0.145, C / max(L, 0.16));

    // Lightness floor keeps black veins and dark wing borders untouched
    float lightFloor = smoothstep(0.15, 0.27, L);

    // Guard against near-white highlights with slight warm cast
    float notWhite = 1.0 - smoothstep(0.88, 0.96, L) * (1.0 - smoothstep(0.06, 0.12, C));

    return noc_sat(hueMatch * absChroma * relChroma * lightFloor * notWhite);
}

// Overlapping staggered chitin butterfly wing scales with longitudinal ridges & cross-links.
// Adapted from glsl-studies/animal/lib/04_ridged_butterfly_wing_scales.glsl (localScale, scaleShape).
noc_ScaleSample noc_evalScales(vec2 p) {
    const float rowStep = 0.78;
    const float colStep = 0.92;
    float baseRow = floor(p.y / rowStep + 0.5);

    float bestH = -10.0;
    float secondH = -10.0;
    vec4 bestData = vec4(0.5, 0.5, 0.5, 0.0); // ridge, links, seed, edge
    vec2 bestSlope = vec2(0.0);

    for (int j = -1; j <= 1; j++) {
        float row = baseRow + float(j);
        float stagger = 0.48 * mod(abs(row), 2.0);
        float baseCol = floor(p.x / colStep - stagger + 0.5);
        for (int i = -1; i <= 1; i++) {
            float col = baseCol + float(i);
            vec2 id = vec2(col, row);
            float k = noc_hash12(id);
            vec2 ctr = vec2((col + stagger) * colStep, row * rowStep);
            vec2 s = noc_rot2((k - 0.5) * 0.22 + 0.08 * sin(ctr.x * 0.35)) * (p - ctr);

            float x = s.x / 0.52;
            float t = s.y / 1.15 + 0.44;

            float w = 0.78 + 0.17 * sin(NOC_PI * noc_sat(t)) - 0.41 * smoothstep(0.70, 1.20, t);
            float scallop = 0.054 * cos(x * (12.0 + k) + 5.0 * k) + 0.021 * cos(22.0 * x + 0.8);
            float endTip = -0.155 + 0.16 * x * x + scallop - 0.035 * k;
            float edge = max((abs(x) - w) * 0.52, max((endTip - t) * 1.15, (t - 1.03) * 1.15));

            if (edge < 0.04) {
                float h = 0.031 + 0.148 * (1.0 - t) * (0.68 + 0.67 * k)
                        + 0.031 * (1.0 - x * x) + 0.023 * x * (k - 0.5);
                float ridgeFreq = 8.5 + 1.15 * k;
                float ridgePhase = x * ridgeFreq + 0.22 * sin(2.6 * t + k * 3.0) + 0.16 * x * t;
                float ridgeCos = cos(NOC_TAU * ridgePhase);
                float ridgeSin = sin(NOC_TAU * ridgePhase);
                h += 0.0024 * ridgeCos;

                // Softly lift winning scale above membrane and lower rows
                float cov = 1.0 - smoothstep(-0.02, 0.04, edge);
                float hEff = h * cov - (1.0 - cov) * 0.25;
                if (hEff > bestH) {
                    secondH = bestH;
                    bestH = hEff;
                    float ridge = 0.5 + 0.5 * ridgeCos;
                    float links = 0.5 + 0.5 * cos(t * 46.0 + 2.8 * x + 0.7 * ridgeSin);
                    bestData = vec4(ridge, links, k, edge);
                    // Analytic micro-slope: curved chitin blade + longitudinal diffraction ridges
                    bestSlope = vec2(
                        -0.16 * x - 0.26 * ridgeSin + 0.14 * (k - 0.5),
                        -0.22 * (0.68 + 0.67 * k)
                    );
                } else if (hEff > secondH) {
                    secondH = hEff;
                }
            }
        }
    }

    noc_ScaleSample res;
    res.ridge = bestData.x;
    res.links = bestData.y;
    res.seed = bestData.z;
    res.tipRim = noc_gauss((bestData.w + 0.015) / 0.025);
    res.overlapAO = smoothstep(0.0, 0.065, bestH - secondH);
    res.slope = bestSlope;
    return res;
}

vec3 material(vec2 uv, vec3 src, float phase) {
    vec3 srcSafe = clamp(src, 0.0, 1.0);
    vec3 srcLin = noc_srgbToLinear(srcSafe);

    vec3 centerLab;
    float centerMask = noc_orangeMask(srcLin, centerLab);
    if (centerMask <= 1e-4) {
        return srcSafe;
    }

    // Local neighborhood context from plate(uv) for vein proximity, structure gradient,
    // and high-frequency source detail preservation.
    const float e1 = 0.0022;
    const float e2 = 0.0068;

    vec3 labN, labS, labE, labW;
    float mN = noc_orangeMask(noc_srgbToLinear(clamp(plate(uv + vec2(0.0, -e1)), 0.0, 1.0)), labN);
    float mS = noc_orangeMask(noc_srgbToLinear(clamp(plate(uv + vec2(0.0,  e1)), 0.0, 1.0)), labS);
    float mE = noc_orangeMask(noc_srgbToLinear(clamp(plate(uv + vec2( e1, 0.0)), 0.0, 1.0)), labE);
    float mW = noc_orangeMask(noc_srgbToLinear(clamp(plate(uv + vec2(-e1, 0.0)), 0.0, 1.0)), labW);

    vec3 labNE, labNW, labSE, labSW;
    float mNE = noc_orangeMask(noc_srgbToLinear(clamp(plate(uv + vec2( e2, -e2)), 0.0, 1.0)), labNE);
    float mNW = noc_orangeMask(noc_srgbToLinear(clamp(plate(uv + vec2(-e2, -e2)), 0.0, 1.0)), labNW);
    float mSE = noc_orangeMask(noc_srgbToLinear(clamp(plate(uv + vec2( e2,  e2)), 0.0, 1.0)), labSE);
    float mSW = noc_orangeMask(noc_srgbToLinear(clamp(plate(uv + vec2(-e2,  e2)), 0.0, 1.0)), labSW);

    // Anti-aliased mask and vein/border proximity (0 inside orange cell, 1 near vein/border)
    float localAvgMask = 0.25 * (mN + mS + mE + mW);
    float wideAvgMask = 0.25 * (mNE + mNW + mSE + mSW);
    float veinProx = noc_sat(1.0 - min(localAvgMask, wideAvgMask));

    // Preserve high-frequency photographic scale shading & subtle vein relief
    float avgL = 0.25 * (labN.x + labS.x + labE.x + labW.x);
    float detailL = clamp(centerLab.x - avgL, -0.18, 0.18);

    // Luminance & mask gradients for wing cell curvature and anisotropic ridge alignment
    vec2 gradL = vec2(labE.x - labW.x, labS.x - labN.x);
    vec2 gradM = vec2((mE - mW) + 0.5 * (mNE + mSE - mNW - mSW),
                      (mS - mN) + 0.5 * (mSE + mSW - mNE - mNW));
    vec2 reliefGrad = gradL * 1.8 + gradM * 0.65;

    // Seam-free bilateral wing-fan coordinate for staggered morpho cover scales
    vec2 wp = vec2(abs(uv.x - 0.5), uv.y - 0.52);
    float wingR = length(wp);
    float wingA = atan(wp.y, wp.x + 0.002);
    vec2 scaleCoord = vec2(wingA * max(wingR, 0.08), wingR) * 148.0;
    // Gently conform scale rows to local wing-cell curvature without shearing
    scaleCoord += clamp(gradM * 0.45, -0.35, 0.35);

    noc_ScaleSample sc = noc_evalScales(scaleCoord);

    // Macro wing membrane normal + vein-cell pillowing + micro-scale ridge normal
    vec2 bow = (uv - vec2(0.5, 0.52)) * vec2(0.85, 0.72);
    vec2 wingDir = normalize(wp + vec2(0.002, 0.0));
    vec2 wingPerp = vec2(-wingDir.y, wingDir.x);
    vec2 microXY = sc.slope.x * wingPerp + sc.slope.y * wingDir;
    vec3 normal = normalize(vec3(
        -bow.x - reliefGrad.x * 1.4 + microXY.x * 0.62,
        -bow.y - reliefGrad.y * 1.4 + microXY.y * 0.62,
        1.0
    ));

    // Smooth iridescent view-angle & shimmer sweep driven by phase (0..1)
    float sweep = NOC_TAU * fract(phase);
    vec3 viewDir = normalize(vec3(
        0.38 * cos(sweep) + 0.14 * sin(sweep * 2.0),
        0.24 * sin(sweep) - 0.10 * cos(sweep),
        0.90
    ));
    vec3 keyLight = normalize(vec3(
        -0.36 * cos(sweep + 0.65),
        -0.28 * sin(sweep + 0.65) - 0.18,
        0.89
    ));

    // Physical incidence cosine with subtle per-scale tilt & macro shimmer wave
    float wavePhase = dot(uv - vec2(0.5), vec2(cos(sweep), sin(sweep))) * 2.2;
    float cosi = clamp(dot(normal, viewDir) + 0.07 * cos(wavePhase) + 0.06 * (sc.seed - 0.5), 0.18, 1.0);

    // 1. Lower-lamina two-beam Airy thin-film reflectance (chitin n = 1.56, d ~ 214..234 nm)
    // Naturally spans turquoise (high cosi) -> electric morpho blue -> cobalt -> violet-blue (grazing)
    float filmNm = 211.0 + 11.0 * (sc.seed - 0.5) + 7.5 * (centerLab.x - 0.55) - 6.0 * veinProx;
    vec3 filmSpec = noc_thinFilmSpectrum(filmNm, cosi, 1.56);

    // 2. Upper-lamina multilayer Bragg peak (Kinoshita et al., 2002; adapted from morpho.glsl)
    float braggAngle = acos(clamp(cosi, 0.18, 0.9999)) * 0.85 + 0.14 * (sc.seed - 0.5);
    float peakNm = noc_braggPeakNm(171.0 + 5.0 * (sc.seed - 0.5), 1.48, cos(braggAngle));
    float cyanShift = smoothstep(452.0, 502.0, peakNm);
    float violetShift = 1.0 - smoothstep(422.0, 456.0, peakNm);
    vec3 braggBlue = mix(vec3(0.016, 0.10, 0.86), vec3(0.014, 0.74, 0.90), cyanShift);
    braggBlue = mix(braggBlue, vec3(0.14, 0.05, 0.68), 0.55 * violetShift);

    // Combine physical thin-film spectrum and Bragg multilayer reflectance
    vec3 structuralBlue = mix(braggBlue, filmSpec * vec3(0.95, 1.06, 1.15), 0.52);

    // Directional iridescent flash + anisotropic ridge diffraction glint
    vec3 halfVec = normalize(viewDir + keyLight);
    float ndh = max(dot(normal, halfVec), 1e-6);
    float ndl = max(dot(normal, keyLight), 0.0);
    float braggFlash = exp(-2.6 * braggAngle * braggAngle) * (0.76 + 0.42 * sc.seed);
    float ridgeGlint = pow(ndh, 28.0) * (0.45 + 0.55 * sc.ridge) * (0.65 + 0.35 * sc.overlapAO);
    float oneMinusCosi = 1.0 - cosi;
    float grazingFresnel = oneMinusCosi * oneMinusCosi * oneMinusCosi;

    // Source-driven photographic shading: map Oklab lightness & high-frequency detail
    float cellLight = noc_sat((centerLab.x - 0.16) / 0.68);
    float shadeCurve = pow(max(cellLight, 1e-6), 1.18) * (1.0 + 2.1 * detailL);
    shadeCurve = clamp(shadeCurve, 0.06, 1.45);

    // Dark chitin melanin under-layer + vein-edge deepening (eliminates muddy orange fringes)
    vec3 melanin = vec3(0.012, 0.016, 0.032) * (0.75 + 0.5 * sc.seed);
    float veinDeepen = mix(1.0, 0.58, veinProx * 0.75);

    // Compose luminous structural morpho scale radiance in linear space
    float scaleRelief = (0.74 + 0.34 * sc.ridge) * (0.82 + 0.18 * sc.overlapAO);
    vec3 morphoLin = melanin * (0.6 + 0.4 * shadeCurve);
    morphoLin += structuralBlue * shadeCurve * veinDeepen * scaleRelief * (0.36 + 0.95 * braggFlash + 0.32 * ndl);
    // Crisp turquoise-silver specular highlight along scale ridges & scalloped tips
    morphoLin += mix(vec3(0.18, 0.72, 1.0), vec3(0.55, 0.88, 1.0), cyanShift)
               * (ridgeGlint * 0.62 + sc.tipRim * 0.055 * (0.5 + 0.5 * ndl)) * shadeCurve * veinDeepen;
    // Subtle violet-indigo grazing iridescence
    morphoLin += vec3(0.16, 0.07, 0.52) * grazingFresnel * shadeCurve * 0.45;
    // Fine transverse cross-link micro-detail
    morphoLin += vec3(0.010, 0.022, 0.032) * sc.links * (1.0 - sc.ridge) * shadeCurve;

    // Tonemap only the luminous morpho contribution to preserve rich hue without clipping
    // Preserve photographic contrast across the large wing cells. The lamellae
    // reflect a narrower cyan band on the high side and cobalt in the shadows.
    float wingTilt=clamp(0.35 + 0.78*(uv.x-0.35) - 0.52*(uv.y-0.52)
                         + 0.20*cos(sweep+wingR*7.0),0.0,1.0);
    vec3 structuralTint = mix(vec3(0.48,0.41,1.05),vec3(0.68,1.12,0.88),wingTilt);
    float illumination=0.20 + 0.94*pow(max(cellLight,0.0),1.8);
    vec3 morphoPost = noc_tonemapNeutral(morphoLin*structuralTint*illumination);

    // Blend in linear space using the clean anti-aliased monarch orange mask
    // The photograph supplies large-scale illumination and the actual wing
    // relief. Retain its exposure relationships under the spectral response.
    float plateY=noc_luminance(srcLin);
    vec3 spectrum=morphoPost/max(noc_luminance(morphoPost),0.0001);
    float reflectance=0.70+0.49*wingTilt+0.17*braggFlash;
    vec3 faithful=spectrum*plateY*reflectance;
    vec3 finalCell=mix(faithful,morphoPost,0.20);
    finalCell=mix(vec3(noc_luminance(finalCell)),finalCell,0.87);
    vec3 outLin = mix(srcLin, finalCell, centerMask);
    return clamp(noc_linearToSrgb(outLin), 0.0, 1.0);
}
