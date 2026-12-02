# Afterglass Material Operators — Credits & Third-Party Attributions

This document records the adapted shader routines, reference repositories, source files, original authors, and licenses used across the three Afterglass GLSL material operators:

- `reliquary.glsl` — Polished black obsidian with irregular gold-leaf kintsugi fractures
- `perihelion.glsl` — Schwarzschild tilted accretion disk with secondary lensed arcs and gravitational lensing
- `nocturne.glsl` — Structural Morpho butterfly wing scales with thin-film & Bragg iridescence

## Reference Repositories

| Repository | Copyright & License | Reference Credit Files |
|---|---|---|
| `glsl-studies` (`github.com/gokayfem/glsl-studies`) | Copyright (c) 2026 Gökay Aydoğan — **MIT License** | `LICENSE`, `credit.md`, `THIRD_PARTY_NOTICES.md` |
| `shader-skills` (`github.com/gokayfem/shader-skills`) | Copyright (c) 2026 gokayfem — **MIT License** | `LICENSE`, `CREDITS.md` |

---

## 1. `reliquary.glsl`

| Adapted Symbol(s) | Source Repository & File | Original Routine(s) | Upstream Author(s), Method & License |
|---|---|---|---|
| `rel_hash12`, `rel_hash22` | `glsl-studies` — `materials/lib/00_common.glsl` | `hash12`, `hash22` | David Hoskins, *"Hash without Sine"* (Shadertoy `4djSRW`), **MIT License**, Copyright (c) 2014 David Hoskins. |
| `rel_vnoise`, `rel_noisePlaneSample`, `rel_noised` | `glsl-studies` — `materials/lib/00_common.glsl` | `vnoise`, `noisePlaneSample`, `noised` | Gökay Aydoğan (**MIT License**); analytic quintic value-noise derivatives informed by Inigo Quilez (*"Value noise derivatives"*). |
| `rel_voronoi2` | `glsl-studies` — `materials/lib/00_common.glsl` | `voronoi2` | Inigo Quilez, *"Voronoi edges"* (Shadertoy `ldl3W8`), **MIT License**, Copyright (c) 2013 Inigo Quilez (with two-shell pruned search from `glsl-studies`, MIT). |
| `rel_kintsugiField` | `glsl-studies` — `sculpt/lib/04_mudcrack.glsl` | `mudCrack_core` | Gökay Aydoğan (**MIT License**) — two-octave domain warp, re-seeded multi-generation Voronoi T-junction hierarchy, and width modulation. |
| `rel_srgbToLinear`, `rel_linearToSrgb`, `rel_luminance` | `shader-skills` — `skills/shader-art-coding/glsl/color.glsl` | `srgbToLinear`, `linearToSrgb`, `luminance` | gokayfem (**MIT License**); IEC 61966-2-1 sRGB transfer & Rec. 709 luminance coefficients. |
| `rel_fresnelSchlick`, `rel_distributionGGX`, `rel_visibilitySmithGGX`, `rel_specularGGX`, `rel_hemisphereLight` | `shader-skills` — `skills/shader-art-coding/glsl/shading.glsl` | `fresnelSchlick`, `distributionGGX`, `visibilitySmithGGX`, `specularGGX`, `hemisphereLight` | gokayfem (**MIT License**); PBR microfacet GGX, height-correlated Smith visibility, and Schlick Fresnel formulas after Google Filament (**Apache-2.0**). |
| `rel_envBRDFApprox` | `shader-skills` — `skills/shader-art-coding/glsl/shading.glsl` | `envBRDFApprox` | gokayfem (**MIT License**); analytic split-sum environment BRDF constants after Brian Karis, *"Physically Based Shading on Mobile"* (2014, after Lazarov). |
| `rel_tonemapNeutral` | `shader-skills` — `skills/shader-art-coding/glsl/tonemap.glsl` | `tonemapNeutral` | gokayfem (**MIT License**); Khronos Group PBR Neutral tone-mapping constants (`github.com/KhronosGroup/ToneMapping`, **Apache-2.0**). |

---

## 2. `perihelion.glsl`

| Adapted Symbol(s) | Source Repository & File | Original Routine(s) | Upstream Author(s), Method & License |
|---|---|---|---|
| `per_rot2` | `shader-skills` — `skills/shader-art-coding/glsl/common.glsl` | `rot2` | gokayfem (**MIT License**). |
| `per_pcgHash`, `per_uintToUnit`, `per_hash12` | `shader-skills` — `skills/shader-art-coding/glsl/hash.glsl` | `pcgHash`, `uintToUnit`, `hash12` | gokayfem (**MIT License**); PCG integer hash arithmetic reimplemented after Jarzynski & Olano, *"Hash Functions for GPU Rendering"*, JCGT 9(3), 2020 (paper CC BY-ND 3.0). |
| `per_quinticFade`, `per_latticeGradient`, `per_gradientNoise`, `per_fbm`, `per_ridgedFbm`, `per_warpedFbm` | `shader-skills` — `skills/shader-art-coding/glsl/noise.glsl` | `quinticFade`, `latticeGradient`, `gradientNoise`, `fbm`, `ridgedFbm`, `warpedFbm` | gokayfem (**MIT License**); gradient noise, fBm, ridged multifractal, and domain warping techniques reimplemented after Inigo Quilez (`iquilezles.org/articles`). |
| `per_nullOrbitRate`, `per_nullOrbitStep` | `shader-skills` — `skills/shader-art-coding/glsl/relativity.glsl` | `nullOrbitRate`, `nullOrbitStep` | gokayfem (**MIT License**); original RK4 integrator for the Schwarzschild null-geodesic ODE after Eric Bruneton, *"Real-time High-Quality Rendering of Non-Rotating Black Holes"* (`arXiv:2010.08735`). |
| `per_cameraMatrix`, `per_cameraRay` | `shader-skills` — `skills/shader-art-coding/glsl/camera.glsl` | `cameraMatrix`, `cameraRay` | gokayfem (**MIT License**). |
| `per_srgbToLinear`, `per_linearToSrgb`, `per_blackbody` | `shader-skills` — `skills/shader-art-coding/glsl/color.glsl` | `srgbToLinear`, `linearToSrgb`, `blackbody` | gokayfem (**MIT License**); blackbody chromaticity from Krystek (1985) Planckian-locus fit. |
| `per_tonemapAgX` | `shader-skills` — `skills/shader-art-coding/glsl/tonemap.glsl` | `tonemapAgX` | gokayfem (**MIT License**); Troy Sobotka (AgX) and Benjamin Wrensch / iolite (minimal polynomial fit, **MIT License**). |
| `per_sampleDiskPlasma`, `per_traceBlackHole` | `shader-skills` — `gallery/lensed-disk.glsl` | `diskLight`, `diskTransfer` | gokayfem (**MIT License**); Schwarzschild relativistic accretion disk, Doppler/gravitational shift, and higher-order geodesic plane crossings after Eric Bruneton (`arXiv:2010.08735`). |
| `per_segmentTransmission`, `per_gaussianProfile` | `glsl-studies` — `volumes/lib/00_common.glsl` | `segmentTransmission`, `gaussianProfile` | Gökay Aydoğan (**MIT License**); Beer–Lambert segment transmission and Gaussian profile helpers. |

---

## 3. `nocturne.glsl`

| Adapted Symbol(s) | Source Repository & File | Original Routine(s) | Upstream Author(s), Method & License |
|---|---|---|---|
| `NOC_CMF`, `noc_sinc`, `noc_thinFilmIncoherent`, `noc_thinFilmReflectance`, `noc_thinFilmSpectrum` | `glsl-studies` — `materials/lib/06_thinfilm.glsl` | `SOAPFILM_CMF`, `soapFilmSinc`, `soapFilmIncoherent`, `soapFilmReflectance`, `soapFilmSpectrum` | Gökay Aydoğan (**MIT License**); Airy thin-film reflectance & Snell's law with 16-band CIE 1931 CMF integrated from Chris Wyman, Peter-Pike Sloan, and Peter Shirley, *"Simple Analytic Approximations to the CIE XYZ Color Matching Functions"*, JCGT 2(2), 2013 (Eq. 4 & Table 1). |
| `noc_gauss`, `noc_evalScales` | `glsl-studies` — `animal/lib/04_ridged_butterfly_wing_scales.glsl` | `gauss`, `localScale`, `scaleShape`, `colorHit` (staggered chitin scale envelope, scalloped tips, longitudinal `ridgePhase` & `links`) | Gökay Aydoğan (**MIT License**); informed by M. A. Giraldo & D. G. Stavenga, *"Brilliant iridescence of Morpho butterfly wing scales is due to both a thin film lower lamina and a multilayered upper lamina"* (PMC4841846, 2016). |
| `noc_srgbToLinear`, `noc_linearToSrgb`, `noc_luminance`, `noc_linearSrgbToOklab`, `noc_braggPeakNm` | `shader-skills` — `skills/shader-art-coding/glsl/color.glsl` | `srgbToLinear`, `linearToSrgb`, `luminance`, `linearSrgbToOklab`, `braggPeakNm` | gokayfem (**MIT License**); Oklab color space by Björn Ottosson (`bottosson.github.io/posts/oklab`, **public domain / MIT**); Bragg structural peak model after Kinoshita et al., *Forma* 17 (2002), 103–121. |
| `noc_rot2`, `noc_pcgHash`, `noc_uintToUnit`, `noc_hash12`, `noc_tonemapNeutral`, Morpho Bragg/melanin shading structure | `shader-skills` — `gallery/morpho.glsl` | `rot2`, `pcgHash`, `uintToUnit`, `hash12`, `tonemapNeutral`, `wingColor` | gokayfem (**MIT License**); PCG hash after Jarzynski & Olano, JCGT 9(3), 2020 (paper CC BY-ND 3.0; arithmetic reimplemented); Khronos PBR Neutral tone-mapping constants (**Apache-2.0**); Morpho structural color after Kinoshita et al. (2002). |

---

## Retained Third-Party MIT Notices

Per `glsl-studies/THIRD_PARTY_NOTICES.md`, the following upstream MIT notices apply to adapted shader helpers in `reliquary.glsl`:

### David Hoskins — Hash without Sine (`rel_hash12`, `rel_hash22`)

```text
Copyright (c)2014 David Hoskins.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### Inigo Quilez — Voronoi Edges (`rel_voronoi2`)

```text
MIT License
Copyright(c) 2013 Inigo Quilez

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files(the Software), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is furnished
to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS
OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```
