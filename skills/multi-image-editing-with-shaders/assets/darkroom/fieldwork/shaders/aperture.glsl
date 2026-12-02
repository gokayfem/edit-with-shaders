// aperture.glsl — Afterglass II single-image operator (base: aperture.png)
// Phase parameter: iris opening (0..1, default 0.52)
//
// Redesigned visual mechanism:
// - Recessed optical iris mechanism placed convincingly BEHIND the curved wet cornea
//   via corneal dome refraction/magnification, dielectric Fresnel glaze, and limbal depth
// - 9 curved overlapping machined blades with real helical overlap seams, directional
//   contact shadows, and grazing brushed dark-bronze highlights (no yellow brass coin!)
// - Deeper anti-reflective optical-cavity black pupil with subtle multi-coated lens ghosting
// - Preserved native corneal window reflection, crisp catchlight, overhanging upper lid
//   shadow/lashes, and wet lower tear-film meniscus from plate(uv)
// - Single-image only, derivative-free, exact passthrough outside matte / uMix==0

const float AP_PI  = 3.14159265359;
const float AP_TAU = 6.28318530718;

// ---- Color space helpers ----
vec3 ap_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 ap_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float ap_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 ap_linearSrgbToOklab(vec3 c) {
    vec3 lms = c * mat3(0.4122214708, 0.5363325363, 0.0514459929,
                        0.2119034982, 0.6806995451, 0.1073969566,
                        0.0883024619, 0.2817188376, 0.6299787005);
    lms = sign(lms) * pow(abs(lms), vec3(1.0 / 3.0));
    return lms * mat3(0.2104542553, 0.7936177850, -0.0040720468,
                      1.9779984951, -2.4285922050, 0.4505937099,
                      0.0259040371, 0.7827717662, -0.8086757660);
}

// ---- Hashes, analytic noise, anisotropic brushed bronze micro-grain ----
float ap_hash12(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

mat2 ap_rot2(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, s, -s, c);
}

vec3 ap_noised(vec2 p) {
    vec2 base = floor(p);
    vec2 t = p - base;
    vec2 weight = t * t * t * (10.0 + t * (6.0 * t - 15.0));
    vec2 bell = t * (1.0 - t);
    vec4 corners = vec4(
        ap_hash12(base),
        ap_hash12(base + vec2(1.0, 0.0)),
        ap_hash12(base + vec2(0.0, 1.0)),
        ap_hash12(base + vec2(1.0, 1.0))
    );
    vec2 rows = mix(corners.xz, corners.yw, weight.x);
    float value = mix(rows.x, rows.y, weight.y);
    vec2 rowDiff = corners.yw - corners.xz;
    vec2 slope = 30.0 * bell * bell;
    return vec3(value, mix(rowDiff.x, rowDiff.y, weight.y) * slope.x, (rows.y - rows.x) * slope.y);
}

float ap_fbm(vec2 p) {
    float a = 0.5, s = 0.0;
    for (int i = 0; i < 4; i++) {
        s += a * ap_noised(p).x;
        p = mat2(1.6, 1.2, -1.2, 1.6) * p;
        a *= 0.5;
    }
    return s;
}

// Fine directional brushed-metal micro-streaks aligned to blade machining path
float ap_brushedGrain(vec2 p) {
    float s1 = ap_noised(p * vec2(7.0, 82.0)).x;
    float s2 = ap_noised(p * vec2(14.0, 175.0) + vec2(3.1, 7.4)).x;
    float s3 = 0.5 + 0.5 * sin(p.y * 190.0 + 2.4 * s1);
    return clamp(0.45 * s1 + 0.35 * s2 + 0.20 * s3, 0.0, 1.0);
}

// ---- Physically based anisotropic-tinted metallic BRDF ----
vec3 ap_fresnelSchlick(float u, vec3 f0) {
    float m = clamp(1.0 - u, 0.0, 1.0);
    float m2 = m * m;
    return f0 + (1.0 - f0) * (m2 * m2 * m);
}

float ap_distributionGGXAniso(vec3 h, vec3 n, vec3 t, vec3 b, float ax, float ay) {
    float NoH = max(dot(n, h), 0.0);
    float ToH = dot(t, h);
    float BoH = dot(b, h);
    float d = (ToH * ToH) / max(ax * ax, 1e-4) + (BoH * BoH) / max(ay * ay, 1e-4) + NoH * NoH;
    return 1.0 / max(AP_PI * ax * ay * d * d, 1e-5);
}

float ap_visibilitySmithGGX(float NoV, float NoL, float alpha) {
    float a2 = alpha * alpha;
    float gv = NoL * sqrt(NoV * NoV * (1.0 - a2) + a2);
    float gl = NoV * sqrt(NoL * NoL * (1.0 - a2) + a2);
    return 0.5 / max(gv + gl, 1e-6);
}

vec3 ap_specularAniso(vec3 n, vec3 t, vec3 b, vec3 v, vec3 l, float roughX, float roughY, vec3 f0) {
    vec3 h = normalize(v + l);
    float NoL = clamp(dot(n, l), 0.0, 1.0);
    float NoV = max(dot(n, v), 1e-4);
    float VoH = clamp(dot(v, h), 0.0, 1.0);
    float ax = max(roughX * roughX, 0.008);
    float ay = max(roughY * roughY, 0.008);
    float D = ap_distributionGGXAniso(h, n, t, b, ax, ay);
    float V = ap_visibilitySmithGGX(NoV, NoL, 0.5 * (ax + ay));
    vec3 F = ap_fresnelSchlick(VoH, f0);
    return AP_PI * D * V * F * NoL;
}

vec3 ap_envBRDFApprox(vec3 f0, float NoV, float roughness) {
    vec4 r = roughness * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
    float a = min(r.x * r.x, exp2(-9.28 * NoV)) * r.x + r.y;
    vec2 ab = vec2(-1.04, 1.04) * a + r.zw;
    return f0 * ab.x + ab.y;
}

// ---- Curved overlapping 9-blade optical iris kinematics ----
// Returns:
//   x = leafFrac (0 at raised overlapping blade lip, 1 where blade tucks under neighbor)
//   y = leafId   (integer blade index 0..8)
//   z = innerSd  (signed distance outside curved scalloped aperture: <0 pupil, >0 blades)
//   w = seamAngle (local tangent angle of the curved overlap seam for directional contact shadows)
vec4 ap_curvedIris(vec2 p, float open) {
    float r = length(p);
    float a = atan(p.y, p.x);
    float sector = AP_TAU / 9.0;
    float pivot = 0.22 + 0.82 * open;

    // Curved inner blade profile: gently bows each chord into a real optical sickle arc
    float angInSec = mod(a - pivot, sector) - 0.5 * sector;
    float arcCurv = 0.50; // 0 = harsh polygon, 1 = plain circle; 0.50 = classic curved 9-blade iris
    float rEdge = open / mix(cos(angInSec), 1.0, arcCurv);
    float innerSd = (r - rEdge) * mix(cos(angInSec), 1.0, 0.45);

    // Helical curved overlap seam sweeping outward from aperture corner to outer barrel
    float circum = open / mix(cos(0.5 * sector), 1.0, arcCurv);
    float dr = max(r - circum, 0.0);
    float turn = acos(clamp(open / max(r, circum), 0.0, 1.0)) - 0.5 * sector;
    float spiral = 0.34 * pow(dr + 1e-4, 1.15);
    float sweep = (a - pivot - turn - spiral) / sector;

    // Approximate local seam outward normal angle for directional contact shadows
    float seamAngle = a + 0.5 * AP_PI - 0.45 * dr;
    return vec4(fract(sweep), floor(sweep), innerSd, seamAngle);
}

// ---- Selection matte: iris ellipse respecting upper lid overhang & drooping lashes ----
float selection(vec2 uv) {
    vec2 z = zone(uv);
    float r = length(z);

    // Soft limbal disk boundary (leaves sclera & lid skin untouched)
    float irisDisk = 1.0 - smoothstep(0.94, 1.015, r);

    vec3 lin = ap_srgbToLinear(plate(uv));
    float y = ap_luminance(lin);

    // Protect dark overhanging upper eyelashes & upper eyelid skin margin
    float upperArc = fwDescending(-0.38, -0.78, z.y + 0.12 * z.x * z.x) * smoothstep(0.35, 0.62, r);
    float lashDark = (1.0 - smoothstep(0.0025, 0.013, y)) * fwDescending(-0.30, -0.60, z.y) * smoothstep(0.40, 0.66, r);
    float warmSkin = smoothstep(0.10, 0.23, lin.r) * smoothstep(0.045, 0.15, lin.r - lin.b) * fwDescending(-0.62, -0.86, z.y);

    float lidMask = 1.0 - clamp(lashDark * 0.88 + warmSkin * 0.92 + upperArc * (1.0 - smoothstep(0.002, 0.007, y)) * 0.55, 0.0, 1.0);
    return clamp(irisDisk * lidMask, 0.0, 1.0);
}

// ---- Recessed curved brushed-bronze iris behind living wet cornea ----
vec3 material(vec2 uv, vec3 src, float phase) {
    vec2 z = zone(uv);
    float r = length(z);

    // Pixel footprint in zone space (derivative-free AA)
    float px = max(1.0 / max(1.0, uZone.z * uSize.x), 1.0 / max(1.0, uZone.w * uSize.y));
    float aa = max(px * 1.35, 0.0022);

    // ---- 1. Corneal dome geometry & refractive recession ----
    // Cornea is a convex wet dome sitting ~3 mm in front of the iris plane.
    // Refracting view rays through the dome gives subtle radial magnification & recessed parallax.
    float r2 = dot(z, z);
    vec3 nCornea = normalize(vec3(z * 0.72, sqrt(max(0.08, 1.0 - 0.52 * min(r2, 1.0)))));
    vec2 zIris = z * (0.93 + 0.10 * r2) + vec2(0.012, 0.010) * max(1.0 - r2, 0.0);
    float rIris = length(zIris);

    // Aperture opening driven by phase (0.16 pinhole .. 0.58 wide open; default 0.52 -> ~0.38)
    float open = mix(0.16, 0.58, clamp(phase, 0.0, 1.0));
    vec4 iris = ap_curvedIris(zIris, open);
    float leafFrac  = iris.x;
    float leafId    = iris.y;
    float innerSd   = iris.z;
    float seamAngle = iris.w;

    // Mechanical layer masks (recessed behind cornea)
    float bladeZone   = smoothstep(-aa, aa, innerSd);
    float housingMask = smoothstep(0.825 - aa, 0.838 + aa, rIris);
    float limbalBlend = smoothstep(0.885, 0.995, r);

    // ---- 2. Curved machined blade micro-geometry & contact shadows ----
    float sector = AP_TAU / 9.0;
    float bladeAngle = leafId * sector + (0.22 + 0.82 * open);
    vec2 bladeLocal = ap_rot2(-bladeAngle) * zIris;

    // Curved anisotropic brushing aligned along each blade's sweep arc
    vec2 arcCoord = vec2(rIris * 1.4, (atan(bladeLocal.y, bladeLocal.x) + 0.35 * rIris));
    float brush = ap_brushedGrain(arcCoord + vec2(leafId * 0.37, leafId * 0.71));
    vec3 microN = ap_noised(bladeLocal * 22.0 + vec2(leafId * 4.3, 1.9));
    float oilPatina = ap_fbm(zIris * 7.5 + vec2(2.1, -3.4));

    // Per-blade subtle orientation variation so adjacent overlapping blades separate tonally
    float bladePhase = leafId * 0.698132 + 0.48;
    float bladeVar   = 0.5 + 0.5 * cos(bladePhase);
    float bladeVar2  = 0.5 + 0.5 * sin(bladePhase * 1.7 + 0.9);

    // Raised machined lip at leafFrac ~ 0 (overhanging edge) and recessed tuck at leafFrac ~ 1
    float lipWidth = max(0.014, aa * 2.2);
    float lipBevel = exp(-pow((leafFrac - 0.018) / lipWidth, 2.0));
    float innerKnife = exp(-pow((innerSd - 0.011) / max(0.011, aa * 1.7), 2.0)) * bladeZone;

    // Scene lighting directions matched to aperture.png (warm key from upper-left, soft rim)
    vec3 v     = vec3(0.0, 0.0, 1.0);
    vec3 lKey  = normalize(vec3(-0.68, -0.44, 0.58));
    vec3 lFill = normalize(vec3(-0.24,  0.32, 0.91));
    vec3 lRim  = normalize(vec3( 0.52,  0.38, 0.76));

    // Directional contact shadow cast by overlapping upper blade onto tucked lower blade:
    // Stronger when the overhanging blade sits toward the upper-left key light!
    vec2 seamOut = vec2(cos(seamAngle), sin(seamAngle));
    float keyCrossSeam = clamp(dot(seamOut, lKey.xy) * 0.5 + 0.5, 0.0, 1.0);
    float contactWidth = mix(0.11, 0.24, keyCrossSeam);
    float tuckAO = 1.0 - 0.82 * smoothstep(1.0 - contactWidth, 0.996, leafFrac);
    float underLipCrevice = 1.0 - 0.55 * (1.0 - smoothstep(0.0, 0.015, leafFrac));
    // Subtle dark recessed shadow under the outer lens barrel housing
    float housingDropShadow = 1.0 - 0.72 * smoothstep(0.74, 0.832, rIris);
    float contactShadow = tuckAO * underLipCrevice * housingDropShadow;

    // Blade surface normal with subtle physical camber, raised overlap bevel, & brush micro-relief
    vec2 radialDir = zIris / max(rIris, 1e-4);
    vec2 tangentDir = vec2(-radialDir.y, radialDir.x);
    vec2 bladeTilt = ap_rot2(bladeAngle) * vec2(
        0.13 * (leafFrac - 0.45) - 0.24 * lipBevel,
        0.075 * (bladeVar - 0.5)
    );
    vec2 knifeTilt = -radialDir * 0.34 * innerKnife;
    vec3 nBlade = normalize(vec3(
        bladeTilt + knifeTilt + microN.yz * 0.04 + tangentDir * (brush - 0.5) * 0.075,
        1.0
    ));

    // Anisotropic tangent frame aligned to curved blade brush strokes
    vec3 tBlade = normalize(vec3(ap_rot2(bladeAngle + 0.22) * vec2(0.0, 1.0), 0.0));
    tBlade = normalize(tBlade - nBlade * dot(nBlade, tBlade));
    vec3 bBlade = cross(nBlade, tBlade);

    // ---- 3. Dark smoked/oiled bronze shading (grazing brushed bronze highlights, NO yellow coin) ----
    vec3 bronzeDeep  = vec3(0.075, 0.052, 0.032);
    vec3 bronzeMid   = vec3(0.24,  0.148, 0.076);
    vec3 bronzeGraze = vec3(0.54,  0.345, 0.155);
    vec3 oilDark     = vec3(0.042, 0.036, 0.028);

    vec3 bladeF0 = mix(bronzeDeep, bronzeMid, 0.28 + 0.44 * bladeVar + 0.28 * brush);
    // Oil pooling along tucked overlap seams darkens & slightly lowers roughness
    float seamOil = clamp(0.45 * smoothstep(0.76, 1.0, leafFrac) + 0.28 * oilPatina, 0.0, 0.72);
    bladeF0 = mix(bladeF0, oilDark, seamOil * 0.52);

    // Anisotropic roughness: tighter across brush lines, stretched along brush streaks
    float roughAcross = clamp(0.24 + 0.10 * (1.0 - brush) - 0.05 * seamOil, 0.16, 0.38);
    float roughAlong  = clamp(roughAcross * 1.85, 0.28, 0.62);

    float NoV_b = max(dot(nBlade, v), 0.04);
    vec3 envB = ap_envBRDFApprox(bladeF0, NoV_b, 0.5 * (roughAcross + roughAlong));

    // Moody chiaroscuro eye-socket environment (warm amber-lit left, deep shadow right)
    float leftLight = fwDescending(0.55, -0.78, z.x + 0.32 * z.y);
    vec3 envColor = mix(vec3(0.024, 0.022, 0.020), vec3(0.24, 0.18, 0.12), leftLight);

    vec3 specKey  = ap_specularAniso(nBlade, tBlade, bBlade, v, lKey,  roughAcross, roughAlong, mix(bladeF0, bronzeGraze, 0.45));
    vec3 specFill = ap_specularAniso(nBlade, tBlade, bBlade, v, lFill, roughAcross * 1.3, roughAlong * 1.2, bladeF0);
    vec3 specRim  = ap_specularAniso(nBlade, tBlade, bBlade, v, lRim,  roughAcross * 1.4, roughAlong * 1.3, bladeF0);

    vec3 bladeCol = bladeF0 * 0.032
                  + envB * envColor * (0.62 + 0.42 * bladeVar2)
                  + specKey  * vec3(1.18, 0.94, 0.72) * 0.92
                  + specFill * vec3(0.40, 0.38, 0.36) * 0.28
                  + specRim  * vec3(0.32, 0.22, 0.14) * 0.22;

    bladeCol *= contactShadow;

    // Grazing brushed-bronze edge glints along raised overlap lips & inner aperture bevel
    float keyCatch = pow(max(dot(nBlade, lKey), 0.0), 1.6);
    float grazeHighlight = (lipBevel * 0.26 + innerKnife * 0.18) * (0.18 + 0.82 * keyCatch) * (0.55 + 0.45 * brush);
    bladeCol += bronzeGraze * grazeHighlight * housingDropShadow;

    // ---- 4. Recessed blackened-bronze internal lens housing (blends into dark limbus) ----
    float lathe = 0.5 + 0.5 * cos(rIris * 520.0);
    float innerStep = exp(-pow((rIris - 0.838) / 0.011, 2.0));
    vec3 nHousing = normalize(vec3(radialDir * (0.28 * innerStep + 0.04 * sin(rIris * 520.0)), 1.0));
    vec3 housingF0 = mix(vec3(0.032, 0.025, 0.019), vec3(0.11, 0.078, 0.046), 0.35 + 0.45 * lathe);
    vec3 housingCol = housingF0 * 0.04
                    + ap_envBRDFApprox(housingF0, max(dot(nHousing, v), 0.04), 0.36) * envColor * 0.65
                    + ap_specularAniso(nHousing, vec3(-radialDir.y, radialDir.x, 0.0), vec3(radialDir, 0.0),
                                       v, lKey, 0.28, 0.45, housingF0) * vec3(1.05, 0.85, 0.65) * 0.55;
    housingCol += bronzeMid * innerStep * 0.10 * max(dot(nHousing, lKey), 0.10);

    // ---- 5. Deeper black, subtly ghosted optical pupil cavity ----
    // Anti-reflective optical black interior with delicate multi-coated internal glass ghosts
    float pupilNormR = clamp(rIris / max(open, 0.08), 0.0, 1.0);
    float innerEdgeShadow = 1.0 - 0.72 * smoothstep(0.68, 1.0, pupilNormR);
    vec3 pupilCol = vec3(0.0014, 0.0017, 0.0024);

    // Subtle internal multi-coated lens ghost #1 (cool cyan-indigo arc opposite key light)
    vec2 g1Pos = (zIris - vec2(0.095, 0.065)) / max(open, 0.12);
    float g1Ring = exp(-pow((length(g1Pos) - 0.48) / 0.18, 2.0)) * smoothstep(-0.3, 0.7, dot(normalize(g1Pos + 1e-4), vec2(0.75, 0.55)));
    // Subtle internal ghost #2 (faint warm-emerald secondary element glint)
    vec2 g2Pos = (zIris - vec2(-0.07, -0.05)) / max(open, 0.12);
    float g2Dot = exp(-dot(g2Pos, g2Pos) * 5.2);
    // Faint optical barrel depth falloff inside the cavity
    float cavityGlow = fwDescending(1.0, 0.25, pupilNormR);
    pupilCol += (vec3(0.010, 0.022, 0.036) * g1Ring + vec3(0.007, 0.015, 0.014) * g2Dot + vec3(0.003, 0.005, 0.008) * cavityGlow) * innerEdgeShadow;

    // Assemble recessed optical mechanism: pupil -> curved blades -> dark internal housing
    vec3 mechCol = mix(pupilCol, bladeCol, bladeZone);
    mechCol = mix(mechCol, housingCol, housingMask);

    // ---- 6. Anatomical upper-eyelid cast shadow, lashes & eye-socket shading ----
    vec3 linSrc = ap_srgbToLinear(src);
    vec3 labSrc = ap_linearSrgbToOklab(linSrc);
    float ySrc = ap_luminance(linSrc);
    float chromaSrc = length(labSrc.yz);

    // Curved upper lid overhang shadow matching aperture.png's heavy top shadow
    float lidCurve = z.y + 0.16 * z.x * z.x;
    float upperLidShadow = mix(0.09, 1.0, smoothstep(-0.88, -0.06, lidCurve));
    // Soft side falloff into the shadowed temporal corner of the eye
    float socketShade = mix(0.44, 1.06, fwDescending(0.95, -0.75, z.x));
    // Preserve dark overhanging lash shadows from the original plate in the upper iris
    float upperLashZone = fwDescending(-0.18, -0.68, z.y);
    float plateLashShadow = mix(1.0, smoothstep(0.003, 0.028, ySrc), upperLashZone * 0.72);
    mechCol *= upperLidShadow * socketShade * plateLashShadow;

    // Smooth limbal integration: blend outer rim into the authentic dark limbal ring of plate(uv)
    // so the mechanism sits organically inside the living eye instead of looking pasted on
    vec3 limbalTint = linSrc * 0.78;
    mechCol = mix(mechCol, limbalTint, limbalBlend * 0.82);

    // ---- 7. Living wet cornea IN FRONT of the mechanism (reflection + Fresnel + tear film) ----
    // Extract native corneal surface reflection from plate(uv):
    // Natural iris beneath is warm amber/brown (r > g > b). Cool/neutral luminance on the upper-left
    // cornea is the window reflection & crisp pinpoint catchlight sitting ON the corneal surface.
    float pinpointCatch = smoothstep(0.11, 0.28, ySrc) * (1.0 - smoothstep(0.10, 0.30, chromaSrc));
    float superBright   = smoothstep(0.24, 0.56, ySrc);
    // Cool/neutral curved window reflection (distinct from warm brown iris because b is high vs r)
    float coolExcess    = max(linSrc.b - 0.34 * linSrc.r, 0.0);
    float windowRefl    = smoothstep(0.006, 0.042, coolExcess)
                        * smoothstep(0.014, 0.070, linSrc.b)
                        * fwDescending(0.38, -0.22, z.x)
                        * smoothstep(-0.85, -0.45, z.y);
    float nativeReflMask = clamp(max(max(pinpointCatch, superBright), windowRefl * 0.88), 0.0, 1.0);

    // Isolate the specular reflection color (strip warm brown iris base underneath the softer window area)
    vec3 windowTint = max(linSrc - vec3(0.028, 0.016, 0.006) * (1.0 - pinpointCatch), vec3(0.0));
    vec3 cornealOverlay = mix(windowTint, linSrc, max(pinpointCatch, superBright));

    // Composite native corneal reflection OVER both blades and deep black pupil
    vec3 col = mechCol * (1.0 - 0.45 * windowRefl * (1.0 - pinpointCatch));
    col = mix(col, max(col, cornealOverlay), nativeReflMask * 0.96);
    col += linSrc * max(pinpointCatch, superBright) * 0.22 * (1.0 - col);

    // Subtle dielectric corneal dome Fresnel glaze (wet living glass dome over recessed iris)
    float corneaFresnel = 0.022 + 0.14 * pow(1.0 - clamp(dot(nCornea, v), 0.0, 1.0), 4.0);
    vec3 roomGlaze = mix(vec3(0.03, 0.04, 0.055), vec3(0.13, 0.14, 0.155), leftLight);
    col += roomGlaze * corneaFresnel * smoothstep(-0.82, 0.05, lidCurve) * (1.0 - limbalBlend * 0.6);

    // Delicate wet lower tear-film meniscus sheen along the bottom corneal margin
    float tearBand = smoothstep(0.60, 0.86, z.y) * smoothstep(0.62, 0.92, r) * (1.0 - smoothstep(0.92, 1.01, r));
    float nativeTearGlint = smoothstep(0.04, 0.18, ySrc) * tearBand;
    col += mix(vec3(0.16, 0.14, 0.12), linSrc * 1.15, 0.65) * (0.28 * nativeTearGlint + 0.035 * tearBand * leftLight);

    // Gentle photographic highlight roll-off before sRGB encode
    float peak = max(col.r, max(col.g, col.b));
    vec3 shoulder = col / (1.0 + max(peak - 0.88, 0.0) * 0.65);
    col = mix(col, shoulder, smoothstep(0.75, 1.35, peak));

    return ap_linearToSrgb(clamp(col, 0.0, 1.0));
}
