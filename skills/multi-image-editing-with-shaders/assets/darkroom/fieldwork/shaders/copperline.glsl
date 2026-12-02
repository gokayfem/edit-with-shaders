// copperline.glsl — Single-image hero automotive burnished beaten copper operator
// Redesigned visual mechanism:
//   - Eliminates Voronoi digital glitter completely; replaces with broad hand-planished panel pillowing
//     and fine brushed/concentric burnishing microtexture
//   - Anisotropic contour-aligned specular streaks following body flow (hood, door shoulder, rear haunch)
//   - Selectively retains real warm showroom/garage light strips with copper-tinted brushed bloom
//   - True metallic copper Fresnel reflectance & deep bronze shadow contrast, protecting glass & chrome
//   - Single-image only: uses only plate(uv) and procedural math

const float CL_PI  = 3.14159265359;
const float CL_TAU = 6.28318530718;

// ---- Color space helpers ----
vec3 cl_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 cl_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float cl_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 cl_linearSrgbToOklab(vec3 c) {
    vec3 lms = c * mat3(0.4122214708, 0.5363325363, 0.0514459929,
                        0.2119034982, 0.6806995451, 0.1073969566,
                        0.0883024619, 0.2817188376, 0.6299787005);
    lms = sign(lms) * pow(abs(lms), vec3(1.0 / 3.0));
    return lms * mat3(0.2104542553, 0.7936177850, -0.0040720468,
                      1.9779984951, -2.4285922050, 0.4505937099,
                      0.0259040371, 0.7827717662, -0.8086757660);
}

// ---- Smooth analytic noise & broad planishing hollows (zero sharp facets / zero glitter) ----
float cl_hash12(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

vec2 cl_hash22(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

vec3 cl_noised(vec2 p) {
    vec2 base = floor(p);
    vec2 t = p - base;
    vec2 w = t * t * t * (10.0 + t * (6.0 * t - 15.0));
    vec2 b = t * (1.0 - t);
    vec2 dw = 30.0 * b * b;
    float a = cl_hash12(base);
    float c = cl_hash12(base + vec2(1.0, 0.0));
    float d = cl_hash12(base + vec2(0.0, 1.0));
    float e = cl_hash12(base + vec2(1.0, 1.0));
    float v = mix(mix(a, c, w.x), mix(d, e, w.x), w.y);
    float dx = mix(c - a, e - d, w.y) * dw.x;
    float dy = (mix(d, e, w.x) - mix(a, c, w.x)) * dw.y;
    return vec3(v, dx, dy);
}

float cl_fbm3(vec2 p) {
    float s = 0.0, a = 0.52;
    for (int i = 0; i < 3; i++) {
        s += a * cl_noised(p).x;
        p = mat2(1.6, 1.2, -1.2, 1.6) * p + vec2(3.7, 6.1);
        a *= 0.48;
    }
    return s;
}

// Smooth C1-continuous hand-planished beaten copper pillowing (soft weighted sum of broad bowls)
// Returns vec3(height, gradX, gradY) with zero sharp cell-boundary kinks
vec3 cl_beatenPlanish(vec2 p) {
    vec2 n = floor(p);
    vec2 f = p - n;
    float hSum = 0.0;
    vec2 gSum = vec2(0.0);
    float wSum = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 center = g + 0.5 + 0.58 * (cl_hash22(n + g) - 0.5);
            vec2 d = f - center;
            float r2 = dot(d, d);
            // Smooth quartic support kernel
            float w = max(0.0, 1.0 - r2 * 0.58);
            w = w * w;
            float depth = 0.65 + 0.70 * cl_hash12(n + g + vec2(17.3, 9.1));
            // Concave planished dimple bowl
            float bowl = r2 * depth;
            vec2 bowlGrad = 2.0 * d * depth;
            hSum += w * bowl;
            gSum += w * bowlGrad;
            wSum += w;
        }
    }
    float invW = 1.0 / max(wSum, 1e-4);
    return vec3(hSum * invW, gSum * invW);
}

// Concentric orbital burnishing swirls + longitudinal brushed copper microtexture
// Returns vec2(brushedIntensity, concentricSwirl)
vec2 cl_brushedConcentric(vec2 p, vec2 flowDir) {
    vec2 flowPerp = vec2(-flowDir.y, flowDir.x);
    float u = dot(p, flowDir);
    float v = dot(p, flowPerp);

    // Fine band-limited brushed grain aligned along panel flow
    float brush1 = cl_noised(vec2(u * 5.5, v * 72.0)).x;
    float brush2 = cl_noised(vec2(u * 11.0 + 4.3, v * 135.0 + 1.9)).x;
    float brushed = 0.62 * brush1 + 0.38 * brush2;

    // Soft overlapping concentric hand-burnishing arcs (orbital polishing marks)
    vec2 cellBase = floor(p * 3.8);
    vec2 cellFrac = fract(p * 3.8);
    float swirl = 0.0;
    float swWeight = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 id = cellBase + g;
            vec2 c = g + 0.5 + 0.45 * (cl_hash22(id + 5.7) - 0.5);
            vec2 d = cellFrac - c;
            float r = length(d);
            float env = exp(-r * r * 2.6);
            float phaseOff = cl_hash12(id + 13.1) * CL_TAU;
            float rings = 0.5 + 0.5 * sin(r * 28.0 + phaseOff);
            swirl += env * rings;
            swWeight += env;
        }
    }
    swirl /= max(swWeight, 1e-4);
    return vec2(brushed, swirl);
}

// ---- Metallic Anisotropic BRDF helpers ----
vec3 cl_fresnelSchlick(float u, vec3 f0) {
    float m = clamp(1.0 - u, 0.0, 1.0);
    float m2 = m * m;
    return f0 + (1.0 - f0) * (m2 * m2 * m);
}

// Anisotropic GGX specular lobe (Burley / Heitz formulation) for sleek contour-following streaks
vec3 cl_anisoGGX(vec3 N, vec3 T, vec3 B, vec3 V, vec3 L, float alphaT, float alphaB, vec3 f0) {
    vec3 H = normalize(V + L);
    float NoL = clamp(dot(N, L), 0.0, 1.0);
    float NoV = max(dot(N, V), 1e-3);
    float NoH = clamp(dot(N, H), 0.0, 1.0);
    float VoH = clamp(dot(V, H), 0.0, 1.0);
    float ToH = dot(T, H);
    float BoH = dot(B, H);

    float aT = max(alphaT, 0.06);
    float aB = max(alphaB, 0.06);
    float denom = (ToH * ToH) / (aT * aT) + (BoH * BoH) / (aB * aB) + NoH * NoH;
    float D = 1.0 / max(CL_PI * aT * aB * denom * denom, 1e-5);

    // Smooth Smith-approx visibility
    float avgA = 0.5 * (aT + aB);
    float a2 = avgA * avgA;
    float visV = NoL * sqrt(NoV * NoV * (1.0 - a2) + a2);
    float visL = NoV * sqrt(NoL * NoL * (1.0 - a2) + a2);
    float Vis = 0.5 / max(visV + visL, 1e-4);

    return min(CL_PI * D * Vis * NoL, 3.5) * cl_fresnelSchlick(VoH, f0);
}

// ---- Cobalt-blue car paint color key (protects glass, chrome, tires, asphalt) ----
float cl_cobaltKey(vec3 srgb, vec2 z) {
    vec3 lin = cl_srgbToLinear(srgb);
    vec3 lab = cl_linearSrgbToOklab(lin);
    float chroma = length(lab.yz);
    float hue = atan(lab.z, lab.y);
    float luma = cl_luminance(lin);

    // Cobalt/ultramarine blue hue window
    float hueGate = smoothstep(-2.32, -1.90, hue) * (1.0 - smoothstep(-1.10, -0.76, hue));

    // Blue-channel dominance over red & green
    float blueOverRed = (srgb.b - srgb.r) / max(srgb.b + 0.05, 0.05);
    float blueOverGreen = (srgb.b - srgb.g * 0.90) / max(srgb.b + 0.05, 0.05);
    float domGate = smoothstep(0.14, 0.34, blueOverRed) * smoothstep(0.05, 0.22, blueOverGreen);

    // Protect neutral chrome trim, desaturated glass, and black rubber tires
    float chromaGate = smoothstep(0.028, 0.085, chroma) * smoothstep(0.022, 0.068, -lab.z);
    float darkReject = smoothstep(0.006, 0.032, luma);
    float chromeReject = 1.0 - smoothstep(0.64, 0.88, lab.x) * (1.0 - smoothstep(0.045, 0.125, chroma));

    // Retain glossy twilight sky-highlight rolls on the cobalt paint
    float highlightCarry = smoothstep(0.48, 0.85, lab.x) * smoothstep(0.020, 0.062, -lab.z) * smoothstep(0.10, 0.26, blueOverRed);

    float raw = max(hueGate * domGate * chromaGate, highlightCarry * hueGate) * darkReject * chromeReject;

    // Shadowed cobalt in the lower rockers & rear valance (gated to lower bodywork so sky/tires stay untouched)
    float lowerBody = smoothstep(-0.15, 0.22, z.y) * (1.0 - smoothstep(0.68, 0.92, z.y));
    float shadowBlue = smoothstep(0.16, 0.38, blueOverRed) * smoothstep(0.06, 0.18, blueOverGreen)
                     * smoothstep(0.012, 0.042, srgb.b - srgb.r) * smoothstep(0.048, 0.135, srgb.b)
                     * (0.55 + 0.45 * lowerBody);

    return max(smoothstep(0.06, 0.56, raw), shadowBlue);
}

float selection(vec2 uv) {
    vec2 z = zone(uv);
    float boxGate = 1.0 - smoothstep(0.90, 1.03, max(abs(z.x), abs(z.y)));
    vec2 p = originalPosition(uv)*vec2(960.,540.);
    float door = smoothstep(411.,428.,p.x)*(1.-smoothstep(648.,660.,p.x))
               * smoothstep(257.,267.,p.y)*(1.-smoothstep(341.,352.,p.y));
    // The mixed amber/blue gradient immediately under the door reflection
    // belongs to the lacquer even where its chroma crosses through neutral.
    vec2 dy=vec2(0., 9.)/uSize;
    float neighbor=max(cl_cobaltKey(plate(uv-dy),z),cl_cobaltKey(plate(uv+dy),z));
    return boxGate * max(cl_cobaltKey(plate(uv), z), door*neighbor);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    float burnish = clamp(phase, 0.0, 1.0);
    vec2 z = zone(uv);
    vec2 aspect = vec2(max(uZone.z * uSize.x, 1.0), max(uZone.w * uSize.y, 1.0));
    vec2 p = z * vec2(aspect.x / max(aspect.y, 1.0), 1.0);
    vec2 invSize = 1.0 / max(uSize, vec2(1.0));

    // 1. Body-contour tangent direction (follows sleek horizontal GT coupe lines & fender curves)
    float contourSlope = clamp(-0.14 * z.x + 0.10 * z.y * sign(z.x + 0.08), -0.35, 0.35);
    vec2 flowDir = normalize(vec2(1.0, contourSlope));

    // 2. Smooth beaten planishing hollows + brushed & concentric burnishing microtexture
    vec3 planishLarge = cl_beatenPlanish(p * 11.5);
    vec3 planishMed   = cl_beatenPlanish(p * 22.0 + vec2(7.4, 3.1));
    vec3 sheetWave    = cl_noised(p * 4.2 + vec2(1.8, 5.2));
    vec2 microTex     = cl_brushedConcentric(p, flowDir);
    float brushed     = microTex.x;
    float concentric  = microTex.y;

    // Gentle, C1-smooth beaten surface tilt (no sharp spikes, completely free of digital glitter)
    float hammerAmp = mix(0.085, 0.038, burnish);
    vec2 beatenTilt = (planishLarge.yz * 0.72 + planishMed.yz * 0.28) * hammerAmp
                    + sheetWave.yz * 0.025;

    // 3. Smooth macro bodywork normal from low-pass filtered plate luminance gradient + coupe curvature
    float yL = cl_luminance(cl_srgbToLinear(plate(uv - vec2(4.0 * invSize.x, 0.0))));
    float yR = cl_luminance(cl_srgbToLinear(plate(uv + vec2(4.0 * invSize.x, 0.0))));
    float yU = cl_luminance(cl_srgbToLinear(plate(uv - vec2(0.0, 4.0 * invSize.y))));
    float yD = cl_luminance(cl_srgbToLinear(plate(uv + vec2(0.0, 4.0 * invSize.y))));
    vec2 formGrad = clamp(vec2(yR - yL, yD - yU) * 1.15, vec2(-0.35), vec2(0.35));

    vec3 nForm = normalize(vec3(
        clamp(z.x * 0.42 - formGrad.x * 0.55, -0.72, 0.72),
        clamp(z.y * 0.48 - formGrad.y * 0.55 - 0.10, -0.72, 0.72),
        1.0
    ));
    vec3 N = normalize(vec3(nForm.xy + beatenTilt, max(0.45, nForm.z)));
    vec3 V = vec3(0.0, 0.0, 1.0);
    float NoV = clamp(dot(N, V), 0.04, 1.0);

    // Orthonormal tangent frame aligned with car body contours + subtle orbital burnishing twist
    float swirlAngle = (concentric - 0.5) * 0.22;
    float ca = cos(swirlAngle), sa = sin(swirlAngle);
    vec2 t2 = vec2(flowDir.x * ca - flowDir.y * sa, flowDir.x * sa + flowDir.y * ca);
    vec3 T = normalize(vec3(t2, 0.0) - N * dot(vec3(t2, 0.0), N));
    vec3 B = normalize(cross(N, T));

    // 4. Gently warp real plate reflections across the beaten panels, guarding against edge bleed
    vec2 reflOffset = beatenTilt * mix(16.0, 8.0, burnish) * invSize;
    vec3 dispSrgb = plate(uv + reflOffset);
    float dispValid = smoothstep(0.15, 0.55, cl_cobaltKey(dispSrgb, z));
    vec3 linSrc  = cl_srgbToLinear(src);
    vec3 linDisp = mix(linSrc, cl_srgbToLinear(dispSrgb), dispValid);

    // 5. Selectively detect real showroom/garage light strips & separate real reflection energy
    float ySrc  = cl_luminance(linSrc);
    float yDisp = cl_luminance(linDisp);

    // Warm showroom light strips reflected along the door crease & rear haunch have strong R relative to B
    float warmRatio = linSrc.r / max(linSrc.b + 0.02, 0.02);
    float showroomStrip = smoothstep(0.11, 0.42, linSrc.r) * smoothstep(0.55, 1.10, warmRatio);

    // Horizontal brushed bloom of the real showroom light strips along the body contour
    vec2 stripStep = flowDir * 4.5 * invSize;
    vec3 linSlipL = cl_srgbToLinear(plate(uv - stripStep));
    vec3 linSlipR = cl_srgbToLinear(plate(uv + stripStep));
    float stripBloom = 0.5 * (
        smoothstep(0.14, 0.50, linSlipL.r) * smoothstep(0.60, 1.15, linSlipL.r / max(linSlipL.b + 0.02, 0.02)) +
        smoothstep(0.14, 0.50, linSlipR.r) * smoothstep(0.60, 1.15, linSlipR.r / max(linSlipR.b + 0.02, 0.02))
    );

    // Extract achromatic environment reflection from cobalt paint (R channel is free of blue lacquer dye)
    float clearcoatSignal = max(linDisp.r * 1.45, min(linDisp.r, linDisp.g) * 1.35);
    float rawEnv = mix(yDisp, max(yDisp, clearcoatSignal), 0.55);
    // High-contrast metallic curve: deep velvety bronze in shadowed folds, luminous reflections on crowns
    float metalContrast = pow(clamp(rawEnv * 1.28, 0.0, 1.4), 1.22);

    // 6. True physical burnished copper reflectance (rose-copper core, deep bronze lows, champagne grazing)
    float sheetVar = cl_fbm3(p * 2.8 + vec2(4.1, 2.3));
    float planishShade = 0.93 + 0.14 * clamp(planishLarge.x * 1.15, 0.0, 1.0);
    float microMod = 0.90 + 0.14 * brushed + 0.08 * concentric;

    vec3 copperF0      = vec3(0.955, 0.575, 0.425);
    vec3 copperDeep    = vec3(0.42, 0.145, 0.068);
    vec3 copperChamp   = vec3(0.99, 0.80, 0.67);
    vec3 copperBronze  = vec3(0.76, 0.36, 0.21);

    float grazing = pow(1.0 - NoV, 2.2);
    vec3 f0 = mix(mix(copperBronze, copperF0, 0.55 + 0.35 * burnish + 0.12 * (sheetVar - 0.5)),
                  copperChamp, grazing * (0.45 + 0.25 * burnish));
    vec3 F = cl_fresnelSchlick(NoV, f0);

    // 7. Metallic reflection reconstruction (cool twilight sky tint above, warm amber garage bounce right/below)
    float upperSkyBias = fwDescending(0.15, -0.65, z.y);
    float garageSide   = smoothstep(-0.35, 0.75, z.x);
    vec3 envTint = mix(vec3(1.06, 0.92, 0.82), vec3(0.95, 0.93, 1.00), upperSkyBias * 0.45);
    envTint = mix(envTint, vec3(1.14, 0.94, 0.72), garageSide * 0.35);

    vec3 metalRefl = F * envTint * metalContrast * mix(0.82, 1.12, burnish) * microMod * planishShade;

    // Deep burnished bronze-copper undertone in shadowed bodywork folds (never flat muddy brown)
    vec3 deepShadow = mix(copperDeep, copperBronze, 0.32 + 0.28 * burnish) * pow(clamp(ySrc, 0.0, 1.0), 1.15)
                    * (0.30 + 0.14 * (1.0 - burnish)) * planishShade;

    // 8. Smooth anisotropic streak highlights along body contours (garage strip + twilight sky ribbon)
    // Sleek satin-burnished anisotropy: stretched smoothly along contour, zero single-pixel glitter
    float roughBase = mix(0.32, 0.17, burnish) + 0.05 * (1.0 - brushed) + 0.03 * (1.0 - concentric);
    float alphaT = clamp(roughBase * 1.45, 0.18, 0.52);
    float alphaB = clamp(roughBase * 0.58, 0.085, 0.26);

    // Upper twilight sky ribbon & warm right-side garage ceiling strip light
    vec3 lSky    = normalize(vec3(-0.18, -0.78, 0.60));
    vec3 lGarage = normalize(vec3(0.58, -0.46, 0.67));

    float contourMask = smoothstep(0.05, 0.45, rawEnv + 0.12);
    vec3 skyStreak = cl_anisoGGX(N, T, B, V, lSky, alphaT, alphaB, f0)
                   * vec3(1.00, 0.90, 0.84) * (0.12 + 0.24 * upperSkyBias) * contourMask;
    vec3 garageStreak = cl_anisoGGX(N, T, B, V, lGarage, alphaT * 0.90, alphaB * 0.95, copperChamp)
                      * vec3(1.15, 0.88, 0.62) * (0.10 + 0.28 * garageSide) * contourMask;
    vec3 anisoStreaks = (skyStreak + garageStreak) * mix(0.58, 1.05, burnish) * (0.85 + 0.30 * brushed);

    // 9. Selectively retained real showroom light strips (molten warm champagne-copper ribbons)
    vec3 retainedStrip = mix(linSrc * vec3(1.08, 0.96, 0.84), copperChamp * max(linSrc.r, ySrc) * 1.35, 0.35);
    vec3 stripGlow = copperF0 * vec3(1.15, 0.90, 0.68) * stripBloom * (0.28 + 0.22 * brushed) * mix(0.65, 1.05, burnish);

    // Reconstruct the body-panel illumination recoverable from the cobalt's
    // high-signal blue channel, then reflect it with red copper's spectral bias.
    float panelEnergy=pow(clamp(linDisp.b*1.45,0.,1.),0.82)*planishShade;
    vec3 col = deepShadow + metalRefl + anisoStreaks + stripGlow
             + vec3(0.44,0.115,0.040)*panelEnergy*microMod;
    col = mix(col, max(col, retainedStrip), showroomStrip * 0.88);

    // Subtle grazing champagne-rose rim roll along curved panels
    col += F * copperChamp * grazing * (0.04 + 0.12 * metalContrast) * (0.75 + 0.25 * burnish);

    // Smooth filmic highlight shoulder so bright showroom strips & specular ribbons roll off cleanly
    vec3 shoulder = col / (1.0 + max(col - 0.85, 0.0) * 0.72);
    col = mix(col, shoulder, smoothstep(0.70, 1.35, max(col.r, max(col.g, col.b))));

    return cl_linearToSrgb(clamp(col, 0.0, 1.0));
}
