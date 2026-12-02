// double.glsl — Analog film double exposure of misty spruce forest (donor: forest.png) with portrait (profile.png)
// Upstream routines adapted from:
//   - _ref_shader-skills/skills/shader-art-coding/glsl/color.glsl:
//       srgbToLinear, linearToSrgb, luminance, saturation
//   - _ref_shader-skills/skills/shader-art-coding/glsl/hash.glsl:
//       pcgHash, pcg3d, uintToUnit, hash12, hash22
//   - _ref_shader-skills/skills/shader-art-coding/glsl/post.glsl:
//       filmGrain, ditherTPDF
//   - _ref_shader-skills/skills/shader-art-coding/glsl/tonemap.glsl:
//       tonemapNeutral
//   - _ref_glsl-studies/print/lib/09_graphite_catching_on_paper_tooth.glsl:
//       hashCell, noise2, cloud, pulpHeight (subtle ivory stock paper tooth)

// --- color.glsl: srgbToLinear, linearToSrgb, luminance, saturation ---
vec3 db_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 db_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

float db_luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 db_saturation(vec3 c, float s) {
    return mix(vec3(db_luminance(c)), c, s);
}

// --- hash.glsl: pcgHash, pcg3d, uintToUnit, hash12, hash22 ---
uint db_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

uvec3 db_pcg3d(uvec3 v) {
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

float db_uintToUnit(uint h) { return float(h >> 8u) * (1.0 / 16777216.0); }
vec2 db_uintToUnit2(uvec2 h) { return vec2(h >> 8u) * (1.0 / 16777216.0); }

float db_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return db_uintToUnit(db_pcgHash(q.x + db_pcgHash(q.y)));
}

vec2 db_hash22(vec2 p) {
    ivec2 q = ivec2(floor(p));
    return db_uintToUnit2(db_pcg3d(uvec3(uint(q.x), uint(q.y), 0x2545u)).xy);
}

// --- 09_graphite_catching_on_paper_tooth.glsl: hashCell, noise2, cloud, pulpHeight ---
float db_hashCell(ivec2 p) {
    uint h = uint(p.x) * 2246822519u + uint(p.y) * 3266489917u + 1597334677u;
    h ^= h >> 16u;
    h *= 2246822519u;
    return float(h ^ (h >> 13u)) / 4294967295.0;
}

float db_noise2(vec2 p) {
    ivec2 i = ivec2(floor(p));
    vec2 f = fract(p);
    f *= f * (3.0 - 2.0 * f);
    return mix(mix(db_hashCell(i), db_hashCell(i + ivec2(1, 0)), f.x),
               mix(db_hashCell(i + ivec2(0, 1)), db_hashCell(i + ivec2(1, 1)), f.x), f.y);
}

float db_cloud(vec2 p) {
    float n = 0.0, weight = 0.53;
    for (int i = 0; i < 4; i++) {
        n += weight * db_noise2(p);
        p = mat2(1.67, 1.21, -1.21, 1.67) * p + vec2(5.1, 7.6);
        weight *= 0.48;
    }
    return n;
}

float db_pulpHeight(vec2 p) {
    vec2 warp = vec2(db_noise2(p * 45.0), db_noise2(p * 43.0 + 4.0)) * 0.007;
    mat2 rot = mat2(0.87274, 0.48818, -0.48818, 0.87274);
    vec2 q = rot * (p + warp);
    float pits = db_noise2(q * vec2(148.0, 213.0));
    float hills = db_cloud((p + warp) * 63.0);
    return 0.49 * hills + 0.31 * pits + 0.20 * db_noise2(q * vec2(326.0, 558.0));
}

// --- post.glsl: filmGrain, ditherTPDF ---
vec3 db_filmGrain(vec3 col, float amount, float n) {
    return col + amount * sqrt(max(col, 0.0)) * n;
}

vec3 db_ditherTPDF(vec2 fragCoord) {
    vec2 r = db_hash22(floor(fragCoord));
    return vec3((r.x + r.y - 1.0) / 255.0);
}

// --- tonemap.glsl: tonemapNeutral ---
vec3 db_tonemapNeutral(vec3 c) {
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

// Sample bright-ivory backdrop proximity on an 8-tap ring to feather the contour internally
float db_backdropRing(vec2 uv, vec2 radiusUV) {
    const vec2 dirs[8] = vec2[8](
        vec2( 1.0,  0.0), vec2(-1.0,  0.0), vec2( 0.0,  1.0), vec2( 0.0, -1.0),
        vec2( 0.7071,  0.7071), vec2(-0.7071,  0.7071),
        vec2( 0.7071, -0.7071), vec2(-0.7071, -0.7071)
    );
    float acc = 0.0;
    for (int i = 0; i < 8; i++) {
        vec3 s = plate(clamp(uv + dirs[i] * radiusUV, 0.0, 1.0));
        float l = dot(s, vec3(0.2126, 0.7152, 0.0722));
        acc += smoothstep(0.48, 0.76, l);
    }
    return acc * 0.125;
}

float selection(vec2 uv) {
    vec3 s = plate(uv);
    float sLuma = dot(s, vec3(0.2126, 0.7152, 0.0722));
    // Smooth tone key: cleanly rejects ivory paper backdrop while preserving delicate hairline wisps
    float toneKey = 1.0 - smoothstep(0.32, 0.72, sLuma);

    // Wide zone guard keeps far frame borders untouched without clipping shoulders
    vec2 z = zone(uv);
    float boxDist = max(abs(z.x), abs(z.y));
    float zoneGuard = 1.0 - smoothstep(1.08, 1.38, boxDist);

    return clamp(toneKey * zoneGuard, 0.0, 1.0);
}

vec3 material(vec2 uv, vec3 src, float phase) {
    vec2 z = zone(uv);
    vec3 srcLin = db_srgbToLinear(src);
    float srcSrgbLuma = dot(src, vec3(0.2126, 0.7152, 0.0722));
    float srcLinLuma = db_luminance(srcLin);

    // Measure internal distance from the bright ivory silhouette boundary at two scales:
    // eliminates any hard cutout sticker edge and lets real hair wisps & profile rim breathe naturally
    vec2 invSize = 1.0 / max(uSize, vec2(1.0));
    float nearBg = db_backdropRing(uv, invSize * 4.5);
    float midBg  = db_backdropRing(uv, invSize * 15.0);
    float inwardFeather = (1.0 - smoothstep(0.06, 0.52, nearBg)) * (1.0 - 0.55 * smoothstep(0.04, 0.58, midBg));

    // Frame forest.png cleanly inside [0.015, 0.985] so shoulders never hit horizontal clamp streaks:
    // sunlit alpine mist drapes upper head, misty midtone spruces cross face, strong foreground trees rise from torso
    vec2 fuv = clamp(vec2(0.50 + z.x * 0.37, 0.47 + z.y * 0.43), 0.015, 0.985);
    vec3 forLin = db_srgbToLinear(donor(fuv));

    // Subtle analog halation / mist bloom strictly from sunlit forest mist
    vec2 hOff = vec2(0.005, 0.005);
    vec3 forSoft = 0.25 * (
        db_srgbToLinear(donor(clamp(fuv + vec2( hOff.x, 0.0), 0.015, 0.985))) +
        db_srgbToLinear(donor(clamp(fuv + vec2(-hOff.x, 0.0), 0.015, 0.985))) +
        db_srgbToLinear(donor(clamp(fuv + vec2(0.0,  hOff.y), 0.015, 0.985))) +
        db_srgbToLinear(donor(clamp(fuv + vec2(0.0, -hOff.y), 0.015, 0.985)))
    );
    float mistGlow = smoothstep(0.24, 0.78, db_luminance(forSoft));
    forLin = mix(forLin, forSoft, 0.24 * mistGlow);

    // Darkroom print contrast on forest negative: keep foreground spruces bold/purposeful and mist airy/layered
    float rawForLuma = db_luminance(forLin);
    float treeDark = 1.0 - smoothstep(0.025, 0.14, rawForLuma);
    vec3 shapedForest = pow(max(forLin, 0.0), vec3(1.16)) * mix(0.86, 1.18, smoothstep(0.06, 0.42, rawForLuma));
    // Harmonize forest palette with warm ivory paper highlights and deep silver-evergreen shadows
    vec3 tonedForest = db_saturation(shapedForest, mix(0.46, 0.72, smoothstep(0.02, 0.28, rawForLuma)));
    vec3 warmIvory = vec3(1.04, 0.97, 0.87);
    vec3 coolPine  = vec3(0.86, 0.94, 0.90);
    tonedForest *= mix(coolPine, warmIvory, smoothstep(0.10, 0.55, rawForLuma));

    // phase controls second-exposure density (0 = whisper-subtle, 0.72 = balanced analog print, 1 = airy mist)
    float exposure = mix(0.28, 1.38, phase);
    vec3 forExp = tonedForest * exposure;

    // Intimate shadow/exposure rolls to reintroduce real brow, eyelash, nose, cheek, ear, and hairline:
    // 1) Facial profile zone (brow/eye/nose/lips/cheek) keeps warm portrait relief overlapping the misty midtones
    vec2 faceDelta = (z - vec2(-0.30, -0.24)) * vec2(2.05, 1.95);
    float faceZone = exp(-dot(faceDelta, faceDelta));
    // 2) Crown & hair bun rim keeps organic dark hair presence instead of filling the outer head flat
    vec2 hairDelta = (z - vec2(0.08, -0.58)) * vec2(1.45, 1.75);
    float crownZone = exp(-dot(hairDelta, hairDelta));
    float hairEdgeHold = (0.38 + 0.62 * crownZone) * smoothstep(0.02, 0.45, midBg + nearBg * 0.8);

    // Gently lift latent warm portrait modeling in the face/collarbone shadows without flattening deep blacks
    float shadowLift = smoothstep(0.008, 0.12, srcLinLuma) * (1.0 - smoothstep(0.12, 0.45, srcLinLuma));
    vec3 portraitPlane = srcLin * (1.0 + 0.42 * shadowLift * (0.35 + 0.65 * faceZone));

    // Real film Hurter-Driffield emulsion headroom: bright rim-lit profile (eyelash/brow/nose/lips/shoulder)
    // has already exposed the silver halide, naturally rolling off the second exposure without any cutout edge
    float emulsionHeadroom = pow(1.0 - smoothstep(0.08, 0.76, srcSrgbLuma), 1.45);

    // Combine intimate exposure rolls:
    // - Strongest forest exposure through the deep interior of neck/shoulders/torso (purposeful strong trees)
    // - Softly veiled misty overlap across brow/eye/nose/cheek (two photographic planes coexisting)
    // - Internally feathered along the outer head, bun, and wispy hairline (zero sticker outline)
    float torsoBoost = smoothstep(-0.15, 0.45, z.y);
    float faceRoll = mix(1.0, 0.46 + 0.24 * (1.0 - smoothstep(0.04, 0.24, srcSrgbLuma)), faceZone * 0.82);
    float crownRoll = 1.0 - 0.48 * hairEdgeHold;
    float forestWeight = emulsionHeadroom * mix(0.22, 1.0, inwardFeather) * faceRoll * crownRoll;
    forestWeight *= mix(0.84, 1.12, torsoBoost);

    // Optical double-exposure emulsion addition (linear light + film shoulder roll-off)
    // A darkroom dodge follows the portrait plane. The backlit face in this
    // photograph only spans a few shadow stops; expand those stops before
    // printing the second negative so brow, eyelash, nostril and lip survive.
    vec2 facePoint=(originalPosition(uv)*vec2(960.,540.)-vec2(411.,203.))/vec2(132.,127.);
    float faceDodge=(1.-smoothstep(0.47,1.28,length(facePoint)));
    float shadowStops=log2(max(srcLinLuma,0.00095)/0.0054);
    float faceReflectance=clamp(0.034+0.081*shadowStops,0.006,0.49);
    vec3 faceLatent=faceReflectance*mix(vec3(1.22,0.93,0.76),vec3(1.04,1.,0.98),0.30);
    portraitPlane=mix(portraitPlane,faceLatent,faceDodge*0.94);
    vec3 forestPrint = forExp * forestWeight * mix(1.0,0.029,faceDodge);
    vec3 col = portraitPlane + forestPrint * (1.0 - clamp(portraitPlane * 0.90, 0.0, 0.94));

    // Subtle dark-spruce density anchor in lower torso/neck so foreground trees read crisp and purposeful
    float treePresence = treeDark * torsoBoost * inwardFeather * emulsionHeadroom * (0.25 + 0.45 * phase);
    col = mix(col, col * vec3(0.68, 0.76, 0.72), treePresence * 0.42);

    // Gentle silver-halide shadow floor strictly in deepest interior (never lifting outer hairline edge)
    vec3 silverToe = vec3(0.011, 0.013, 0.014);
    col = max(col, silverToe * emulsionHeadroom * inwardFeather);

    // Subtle multi-scale analog silver film grain
    vec2 fc = uv * uSize;
    float gFine  = db_hash12(floor(fc)) * 2.0 - 1.0;
    float gClump = db_noise2(fc * 0.55) * 2.0 - 1.0;
    float grainNoise = 0.62 * gFine + 0.38 * gClump;
    float grainAmt = mix(0.018, 0.036, smoothstep(0.04, 0.42, db_luminance(col))) * (0.4 + 0.6 * inwardFeather);
    col = db_filmGrain(col, grainAmt, grainNoise);

    // Delicate warm ivory cotton-rag paper tooth integration
    float tooth = db_pulpHeight(uv * 1.4);
    col *= 0.975 + 0.05 * (tooth - 0.48) * (0.35 + 0.65 * inwardFeather);

    col = db_tonemapNeutral(col);
    vec3 outSrgb = db_linearToSrgb(col) + db_ditherTPDF(fc);
    return clamp(outSrgb, 0.0, 1.0);
}
