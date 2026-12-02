// Perihelion — Schwarzschild accretion disk & gravitational lensing material operator.
//
// Attribution / adapted routines:
// - shader-skills (MIT, Copyright (c) 2026 gokayfem):
//   - skills/shader-art-coding/glsl/common.glsl: rot2 -> per_rot2
//   - skills/shader-art-coding/glsl/hash.glsl: pcgHash, uintToUnit, hash12 -> per_pcgHash, per_uintToUnit, per_hash12
//     (PCG integer hash after Jarzynski & Olano, JCGT 2020)
//   - skills/shader-art-coding/glsl/noise.glsl: quinticFade, latticeGradient, gradientNoise, fbm, ridgedFbm, warpedFbm
//     -> per_quinticFade, per_latticeGradient, per_gradientNoise, per_fbm, per_ridgedFbm, per_warpedFbm
//     (gradient noise, fBm, ridged multifractal, and domain warping techniques after Inigo Quilez)
//   - skills/shader-art-coding/glsl/relativity.glsl: nullOrbitRate, nullOrbitStep -> per_nullOrbitRate, per_nullOrbitStep
//     (Schwarzschild null-geodesic ODE after Eric Bruneton, arXiv:2010.08735; RK4 integrator)
//   - skills/shader-art-coding/glsl/camera.glsl: cameraMatrix, cameraRay -> per_cameraMatrix, per_cameraRay
//   - skills/shader-art-coding/glsl/color.glsl: srgbToLinear, linearToSrgb, blackbody
//     -> per_srgbToLinear, per_linearToSrgb, per_blackbody (Krystek 1985 Planckian-locus fit)
//   - skills/shader-art-coding/glsl/tonemap.glsl: tonemapAgX -> per_tonemapAgX
//     (Troy Sobotka's AgX & Benjamin Wrensch's polynomial fit, MIT)
//   - gallery/lensed-disk.glsl: diskLight, diskTransfer -> per_sampleDiskPlasma, per_traceBlackHole
//     (Schwarzschild relativistic disk, Keplerian shear, Doppler/gravitational shift, higher-order lensed crossings)
// - glsl-studies (MIT, Copyright (c) 2026 Gokay Aydogan):
//   - volumes/lib/00_common.glsl: segmentTransmission, gaussianProfile -> per_segmentTransmission, per_gaussianProfile

const float PER_PI            = 3.14159265358979;
const float PER_TAU           = 6.28318530717959;
const float PER_CAMERA_RADIUS = 22.0;
const float PER_INCLINATION   = 0.115;
const float PER_TILT          = -0.22;
const float PER_DISK_INNER    = 2.15;
const float PER_DISK_OUTER    = 12.5;
const float PER_ANGLE_STEP    = 0.056;
const float PER_SHADOW_SCALE  = 0.1209948; // maps length(lensCoord(uv)) ~= 0.96 to Schwarzschild shadow b_crit
const float PER_EXPOSURE      = 1.18;
const int   PER_MAX_STEPS     = 145;
const int   PER_FBM_MAX_OCT   = 6;

struct per_TraceResult {
    vec3  emission;
    float transmittance;
    vec2  lensOffsetP;
    float captured;
    float maxDeflection;
    float approachBias;
};

mat2 per_rot2(float a) {
    vec2 cs = normalize(vec2(cos(a), sin(a)));
    return mat2(cs.x, cs.y, -cs.y, cs.x);
}

uint per_pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

float per_uintToUnit(uint h) {
    return float(h >> 8u) * (1.0 / 16777216.0);
}

float per_hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return per_uintToUnit(per_pcgHash(q.x + per_pcgHash(q.y)));
}

vec2 per_quinticFade(vec2 f) {
    return f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
}

vec2 per_latticeGradient(vec2 cell) {
    float a = PER_TAU * per_hash12(cell);
    return vec2(cos(a), sin(a));
}

float per_gradientNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = per_quinticFade(f);
    vec2 ga = per_latticeGradient(i);
    vec2 gb = per_latticeGradient(i + vec2(1.0, 0.0));
    vec2 gc = per_latticeGradient(i + vec2(0.0, 1.0));
    vec2 gd = per_latticeGradient(i + vec2(1.0, 1.0));
    float va = dot(ga, f);
    float vb = dot(gb, f - vec2(1.0, 0.0));
    float vc = dot(gc, f - vec2(0.0, 1.0));
    float vd = dot(gd, f - vec2(1.0, 1.0));
    return va + u.x * (vb - va) + u.y * (vc - va) + u.x * u.y * (va - vb - vc + vd);
}

float per_fbm(vec2 p, int octaves) {
    const mat2 octaveRot = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0;
    float amp = 1.0;
    float norm = 0.0;
    for (int i = 0; i < PER_FBM_MAX_OCT; i++) {
        if (i >= octaves) break;
        sum += amp * per_gradientNoise(p);
        norm += amp;
        amp *= 0.5;
        p = 2.01 * (octaveRot * p) + vec2(17.13, -3.71);
    }
    return 1.4 * sum / max(norm, 1e-6);
}

float per_ridgedFbm(vec2 p, int octaves) {
    const mat2 octaveRot = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0;
    float amp = 0.5;
    float weight = 1.0;
    float norm = 0.0;
    for (int i = 0; i < PER_FBM_MAX_OCT; i++) {
        if (i >= octaves) break;
        float n = 1.0 - abs(per_gradientNoise(p) * 1.4);
        n = clamp(n, 0.0, 1.0);
        n *= n;
        sum += amp * n * weight;
        norm += amp;
        weight = clamp(n * 2.0, 0.0, 1.0);
        amp *= 0.5;
        p = 2.01 * (octaveRot * p) + vec2(17.13, -3.71);
    }
    return sum / max(norm, 1e-6);
}

float per_warpedFbm(vec2 p, float strength, int octaves, out vec2 q) {
    q = vec2(per_fbm(p, octaves), per_fbm(p + vec2(3.1, 7.4), octaves));
    vec2 r = vec2(per_fbm(p + strength * q + vec2(9.7, 2.6), octaves),
                  per_fbm(p + strength * q + vec2(6.3, 1.9), octaves));
    return per_fbm(p + strength * r, octaves);
}

vec2 per_nullOrbitRate(vec2 state) {
    return vec2(state.y, 1.5 * state.x * state.x - state.x);
}

vec2 per_nullOrbitStep(vec2 state, float angle) {
    vec2 a = per_nullOrbitRate(state);
    vec2 b = per_nullOrbitRate(state + 0.5 * angle * a);
    vec2 c = per_nullOrbitRate(state + 0.5 * angle * b);
    vec2 d = per_nullOrbitRate(state + angle * c);
    return state + (angle / 6.0) * (a + 2.0 * b + 2.0 * c + d);
}

mat3 per_cameraMatrix(vec3 ro, vec3 ta, float roll) {
    vec3 w = normalize(ta - ro);
    vec3 up = vec3(sin(roll), cos(roll), 0.0);
    vec3 u = normalize(cross(w, up));
    vec3 v = cross(u, w);
    return mat3(u, v, w);
}

vec3 per_cameraRay(mat3 cam, vec2 q, float focal) {
    return normalize(cam * vec3(q, focal));
}

float per_segmentTransmission(float extinctionCoeff, float dist) {
    return exp(-max(extinctionCoeff, 0.0) * max(dist, 0.0));
}

float per_gaussianProfile(float offset) {
    return exp(-offset * offset);
}

vec3 per_srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 per_linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

vec3 per_blackbody(float kelvin) {
    float T = clamp(kelvin, 1000.0, 15000.0);
    float u = (0.860117757 + 1.54118254e-4 * T + 1.28641212e-7 * T * T)
            / (1.0 + 8.42420235e-4 * T + 7.08145163e-7 * T * T);
    float v = (0.317398726 + 4.22806245e-5 * T + 4.20481691e-8 * T * T)
            / (1.0 - 2.89741816e-5 * T + 1.61456053e-7 * T * T);
    float denom = max(2.0 * u - 8.0 * v + 4.0, 1e-5);
    float x = 3.0 * u / denom;
    float y = max(2.0 * v / denom, 1e-5);
    vec3 xyz = vec3(x / y, 1.0, (1.0 - x - y) / y);
    vec3 rgb = xyz * mat3(3.2406, -1.5372, -0.4986,
                          -0.9689, 1.8758, 0.0415,
                          0.0557, -0.2040, 1.0570);
    rgb = max(rgb, 0.0);
    return rgb / max(max(rgb.r, rgb.g), max(rgb.b, 1e-6));
}

vec3 per_tonemapAgX(vec3 c) {
    const mat3 inset = mat3(0.842479062253094, 0.0423282422610123, 0.0423756549057051,
                            0.0784335999999992, 0.878468636469772, 0.0784336,
                            0.0792237451477643, 0.0791661274605434, 0.879142973793104);
    const mat3 outset = mat3(1.19687900512017, -0.0528968517574562, -0.0529716355144438,
                             -0.0980208811401368, 1.15190312990417, -0.0980434501171241,
                             -0.0990297440797205, -0.0989611768448433, 1.15107367264116);
    const float minEv = -12.47393;
    const float maxEv = 4.026069;
    c = inset * max(c, 0.0);
    c = clamp((log2(max(c, 1e-10)) - minEv) / (maxEv - minEv), 0.0, 1.0);
    vec3 x2 = c * c;
    vec3 x4 = x2 * x2;
    c = 15.5 * x4 * x2 - 40.14 * x4 * c + 31.96 * x4 - 6.868 * x2 * c + 0.4298 * x2 + 0.1191 * c - 0.00232;
    c = outset * c;
    return pow(max(c, 0.0), vec3(2.2));
}

// Evaluate one sheared spiral plasma layer at cycle offset t in [0, 1) (seam-free in azimuth).
vec2 per_spiralPlasmaLayer(float r, float az, float t) {
    float keplerRate = 2.4 / pow(max(r / 3.0, 0.45), 1.35);
    float spiralWind = 3.1 / sqrt(max(r * 0.35, 0.25));
    float phi = az + spiralWind - t * keplerRate * PER_TAU;
    vec2 orbit = vec2(cos(phi), sin(phi));
    // Cartesian orbital coordinates prevent any branch-cut seam at az = +-PI.
    vec2 samplePos = orbit * (0.85 + 0.42 * r) + vec2(r * 0.55, -r * 0.28);
    vec2 warpQ;
    float warped = per_warpedFbm(samplePos * 0.72, 0.65, 3, warpQ);
    float ridges = per_ridgedFbm(samplePos * 1.45 + 0.85 * warpQ, 3);
    vec2 stream=vec2(r*2.8 + 0.70*warped, 2.5*orbit.y + 1.3*orbit.x + 0.23*r);
    float wisps=per_fbm(stream + 0.28*warpQ,4);
    float spiralBands=0.50 + 0.50*sin(8.7*r + 8.0*wisps + 2.7*sin(phi+0.64*r));
    float hotStreak=clamp(0.38 + 0.54*wisps + 0.21*ridges,0.0,1.0);
    float density=clamp(0.25+0.55*spiralBands+0.32*ridges+0.50*wisps,0.08,1.7);
    return vec2(density, hotStreak);
}

// Relativistic accretion disk plasma emission (RGB) and optical depth (A) at disk point p.
vec4 per_sampleDiskPlasma(vec3 p, float shift, float phase, int order) {
    float r = length(p);
    float az = atan(p.z, p.x);

    // Two-phase flow crossfade for seamless periodic animation across phase in [0, 1].
    float t0 = fract(phase);
    float t1 = fract(phase + 0.5);
    float blend = 1.0 - abs(2.0 * t0 - 1.0);
    vec2 layer0 = per_spiralPlasmaLayer(r, az, t0);
    vec2 layer1 = per_spiralPlasmaLayer(r, az, t1);
    vec2 plasma = mix(layer1, layer0, blend);

    // Radial profile: plunging inner tail (2.15..3.0), bright ISCO ridge (3.0..5.2), soft outer taper (..12.5).
    float innerPlunge = smoothstep(PER_DISK_INNER, 3.05, r);
    float outerFade = 1.0 - smoothstep(6.2, PER_DISK_OUTER, r);
    float iscoBoost = 1.0 + 0.85 * per_gaussianProfile((r - 3.35) / 1.15);
    float radial = innerPlunge * outerFade * iscoBoost;

    // Effective blackbody temperature modulated by Doppler/gravitational shift and filament heat.
    float tempBase = 5150.0 * pow(3.0 / max(r, 1.5), 0.72);
    float temperature = tempBase * pow(max(shift, 0.25), 1.05) * (0.78 + 0.38 * plasma.y + 0.20 * plasma.x);
    vec3 bbColor = per_blackbody(temperature);

    // Enrich receding crimson/amber glow and approaching incandescent white-gold brilliance.
    vec3 emberTint = mix(vec3(1.18, 0.62, 0.30), vec3(1.02, 1.04, 1.12), smoothstep(0.75, 1.38, shift));
    vec3 color = bbColor * emberTint;

    // Relativistic beaming intensity I_obs ~ shift^3.2 (moderated from 4.0 so receding arcs remain richly legible).
    float beaming = pow(clamp(shift, 0.28, 2.35), 3.2);
    float orderGain = (order == 0) ? 1.0 : ((order == 1) ? 0.92 : 1.15);
    float filament = pow(max(plasma.x, 0.0), 1.85);
    float intensity = radial * (0.14 + 3.05 * filament) * beaming * orderGain / sqrt(max(r, 1.5));

    float opticalDepth = radial * (0.38 + 4.3 * filament) * ((order == 0) ? 1.15 : 0.85);
    // The near-side disk is viewed nearly edge-on. Increase the emitting
    // column depth so the same filament crosses the dark core and bright sky.
    float nearSide = smoothstep(0.04,0.64,p.z / r);
    float column = nearSide * (1.0-smoothstep(8.5,PER_DISK_OUTER,r));
    opticalDepth += 5.4 * column * radial;
    vec3 radiance = color * intensity * (1.0 + 1.85*column);
    radiance += vec3(0.92,0.42,0.14) * column * radial * (0.06+0.62*filament);
    return vec4(radiance, opticalDepth);
}

per_TraceResult per_traceBlackHole(vec2 p, float phase) {
    per_TraceResult res;
    res.emission = vec3(0.0);
    res.transmittance = 1.0;
    res.lensOffsetP = vec2(0.0);
    res.captured = 0.0;
    res.maxDeflection = 0.0;
    res.approachBias = 0.0;

    // Flip y for top-left UV convention and apply accretion disk roll tilt.
    mat2 tiltMat = per_rot2(PER_TILT);
    mat2 invTiltMat = per_rot2(-PER_TILT);
    vec2 pTilted = tiltMat * vec2(p.x, -p.y);
    vec2 q = pTilted * PER_SHADOW_SCALE;

    vec3 radial = vec3(0.0, sin(PER_INCLINATION), cos(PER_INCLINATION));
    vec3 ro = PER_CAMERA_RADIUS * radial;
    mat3 cam = per_cameraMatrix(ro, vec3(0.0), 0.0);
    vec3 rd = per_cameraRay(cam, q, 1.0);

    vec3 side = rd - dot(rd, radial) * radial;
    float sine = length(side);
    float totalPhi = 0.0;
    bool escaped = false;
    vec3 escDir = rd;

    if (sine < 1e-5) {
        res.captured = 1.0;
    } else {
        side /= sine;
        float u0 = 1.0 / PER_CAMERA_RADIUS;
        vec2 orbit = vec2(u0, -dot(rd, radial) * u0 * sqrt(max(1.0 - u0, 1e-4)) / sine);

        // Disk plane crossings repeat every pi radians in the ray's orbital plane.
        float crossing = atan(-radial.y, side.y);
        crossing = mod(crossing, PER_PI);
        int hitCount = 0;

        for (int i = 0; i < PER_MAX_STEPS; ++i) {
            float phi = float(i) * PER_ANGLE_STEP;
            vec2 next = per_nullOrbitStep(orbit, PER_ANGLE_STEP);
            totalPhi = phi + PER_ANGLE_STEP;

            if (phi + PER_ANGLE_STEP >= crossing && hitCount < 3) {
                float dt = clamp(crossing - phi, 0.0, PER_ANGLE_STEP);
                vec2 atDisk = per_nullOrbitStep(orbit, dt);
                if (atDisk.x > 1.0 / PER_DISK_OUTER && atDisk.x < 1.0 / PER_DISK_INNER) {
                    vec3 er = cos(crossing) * radial + sin(crossing) * side;
                    vec3 ep = -sin(crossing) * radial + cos(crossing) * side;
                    vec3 rawView = atDisk.y * er - atDisk.x * sqrt(max(1.0 - atDisk.x, 1e-4)) * ep;
                    vec3 view = rawView / max(length(rawView), 1e-6);
                    vec3 hitP = er / max(atDisk.x, 1e-5);
                    float r = max(length(hitP), PER_DISK_INNER);
                    float speed = inversesqrt(max(2.0 * (r - 1.0), 0.35));
                    vec3 tangent = vec3(-hitP.z, 0.0, hitP.x) / r;
                    float lapse = max(1.0 - 1.0 / max(r, 1.05), 0.02);
                    float gammaInv = sqrt(max(1.0 - speed * speed, 0.04));
                    float shift = sqrt(lapse) * gammaInv / max(1.0 - speed * dot(tangent, view), 0.25);

                    vec4 sampleVal = per_sampleDiskPlasma(hitP, shift, phase, hitCount);
                    float stepTrans = per_segmentTransmission(sampleVal.w, 1.0);
                    res.emission += res.transmittance * sampleVal.rgb;
                    res.transmittance *= stepTrans;
                    hitCount++;
                }
                crossing += PER_PI;
            }

            if (next.x >= 1.0) {
                res.captured = 1.0;
                break;
            }
            if (next.x <= 0.0) {
                float denom = max(orbit.x - next.x, 1e-6);
                float escapePhi = phi + PER_ANGLE_STEP * clamp(orbit.x / denom, 0.0, 1.0);
                escDir = normalize(cos(escapePhi) * radial + sin(escapePhi) * side);
                totalPhi = escapePhi;
                escaped = true;
                break;
            }
            orbit = next;
        }
    }

    // Photon ring / Einstein ring enhancement right along the critical shadow rim (b -> b_crit+).
    float rP = length(p);
    float rimProfile = per_gaussianProfile((rP - 0.995) / 0.012);
    float subRing = per_gaussianProfile((rP - 1.045) / 0.025) * 0.18;
    // Doppler asymmetry around the photon ring aligned with the tilted disk's approaching (+x) side.
    float approachSide = clamp(pTilted.x / max(rP, 0.25), -1.0, 1.0);
    res.approachBias = approachSide;
    float ringDoppler = mix(0.55, 1.85, 0.5 + 0.5 * approachSide);
    float ringTemp = mix(3400.0, 9800.0, 0.5 + 0.5 * approachSide);
    float ringAngle = (rP > 1e-5) ? atan(pTilted.y, pTilted.x) : 0.0;
    float ringFlicker = 0.88 + 0.12 * sin(ringAngle * 3.0 - phase * PER_TAU * 2.0);
    vec3 photonRingCol = per_blackbody(ringTemp) * (rimProfile * 0.65 + subRing) * ringDoppler * ringFlicker;
    res.emission += res.transmittance * photonRingCol;

    // Event horizon shadow core: rays captured without front-disk occlusion are deep relativistic black.
    if (res.captured > 0.5) {
        res.transmittance = 0.0;
    }

    // Compute gravitational lensing deflection of the background plate in lensCoord space.
    if (escaped) {
        vec3 escCam = vec3(dot(escDir, cam[0]), dot(escDir, cam[1]), dot(escDir, cam[2]));
        vec2 qLensed = escCam.xy / max(escCam.z, 0.22);
        vec2 deltaQTilted = qLensed - q;
        vec2 deltaPTilted = deltaQTilted / PER_SHADOW_SCALE;
        // Softly compress extreme deflection right at the Einstein ring to prevent UV tearing.
        float defMag = length(deltaPTilted);
        deltaPTilted *= 1.0 / (1.0 + 0.45 * defMag);
        vec2 deltaP = invTiltMat * deltaPTilted;
        res.lensOffsetP = vec2(deltaP.x, -deltaP.y);
        res.maxDeflection = clamp((totalPhi - PER_PI) * 0.6, 0.0, 1.0);
    }

    return res;
}

vec3 material(vec2 uv, vec3 src, float phase) {
    vec2 p = lensCoord(uv);
    float rP = length(p);

    // Local Jacobian of lensCoord(uv) so lensing offsets in p-space map accurately into plate UV space.
    const float eps = 0.002;
    vec2 dPdu = (lensCoord(uv + vec2(eps, 0.0)) - p) / eps;
    vec2 dPdv = (lensCoord(uv + vec2(0.0, eps)) - p) / eps;
    float detJ = dPdu.x * dPdv.y - dPdu.y * dPdv.x;

    vec3 srcLinear = per_srgbToLinear(src);
    per_TraceResult trace = per_traceBlackHole(p, phase);

    // Sample gravitationally lensed background plate outside the event-horizon shadow.
    vec3 bgLinear = srcLinear;
    if (trace.captured < 0.5 && abs(detJ) > 1e-7) {
        vec2 deltaUV = vec2( dPdv.y * trace.lensOffsetP.x - dPdv.x * trace.lensOffsetP.y,
                            -dPdu.y * trace.lensOffsetP.x + dPdu.x * trace.lensOffsetP.y) / detJ;
        // Fade gravitational distortion smoothly at large distances from the sphere.
        float lensWeight = 0.31 * (1.0 - smoothstep(1.12, 2.7, rP));
        deltaUV = clamp(deltaUV * lensWeight, vec2(-0.18), vec2(0.18));
        vec2 lensedUV = clamp(uv + deltaUV, vec2(0.001), vec2(0.999));
        // Sample clear sky at the same height when a bent ray would see
        // the original sphere a second time.
        vec2 sampleP = lensCoord(lensedUV);
        vec2 rimUV = vec2(uLensRadius*uSize.y/uSize.x, 0.0);
        vec3 clearSky = mix(plate(vec2(uLensCenter.x, lensedUV.y)-1.16*rimUV),
                            plate(vec2(uLensCenter.x, lensedUV.y)+1.16*rimUV),
                            clamp(0.5+0.43*sampleP.x,0.0,1.0));
        bgLinear = per_srgbToLinear(mix(clearSky,plate(lensedUV),smoothstep(1.02,1.16,length(sampleP))));
        // Subtle Einstein-ring magnification brightening on grazed background light.
        float einsteinSheen = per_gaussianProfile((rP - 1.06) / 0.14) * (0.28 + 0.35 * trace.maxDeflection);
        bgLinear *= (1.0 + einsteinSheen);
    }

    // Warm atmospheric spill / optical halation around the accretion disk (zero bleed inside shadow core).
    vec2 pTilted = per_rot2(PER_TILT) * vec2(p.x, -p.y);
    float diskGlowDist = length(vec2(pTilted.x * 0.42, pTilted.y * 1.15));
    float haloOuter = exp(-diskGlowDist * 1.35) * smoothstep(0.88, 1.18, rP);
    float haloInner = exp(-max(rP - 1.0, 0.0) * 2.1) * smoothstep(0.90, 1.08, rP);
    float haloAsym = mix(0.65, 1.45, 0.5 + 0.5 * trace.approachBias);
    vec3 warmSpill = (vec3(0.42, 0.19, 0.06) * haloOuter + vec3(0.55, 0.32, 0.14) * haloInner) * haloAsym * 0.062;

    // Tone-map HDR relativistic plasma emission with AgX while preserving faithful plate color outside the disk.
    vec3 emissionMapped = per_tonemapAgX(trace.emission * PER_EXPOSURE * vec3(1.12,0.87,0.74));
    vec3 spillMapped = per_tonemapAgX(warmSpill * PER_EXPOSURE);

    // Composite: attenuated lensed plate + filmic disk emission + subtle atmospheric spill.
    vec3 attenuatedBg = bgLinear * trace.transmittance;
    vec3 combined = attenuatedBg + emissionMapped + spillMapped * (0.35 + 0.65 * trace.transmittance);
    combined += vec3(0.0038,0.0033,0.0050) * trace.captured;
    float grain = per_hash12(floor(uv*uSize)) - 0.5;
    combined += grain * 0.006 * smoothstep(0.02,0.25,length(emissionMapped));

    // Gentle highlight rolloff when bright disk plasma overlays a bright background plate.
    float peak = max(combined.r, max(combined.g, combined.b));
    if (peak > 0.85) {
        float compressed = 0.85 + 0.15 * tanh((peak - 0.85) / 0.35);
        combined *= compressed / max(peak, 1e-6);
    }

    return clamp(per_linearToSrgb(combined), 0.0, 1.0);
}
