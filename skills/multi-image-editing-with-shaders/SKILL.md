---
name: multi-image-editing-with-shaders
description: Build localized, interactive photographic edits in GLSL and WebGL2. Use for combining photographs by transplanting a subject, replacing a view through glass, reflecting a landscape, making a double exposure or printing a donor onto a surface. Also supports procedural single-image material edits.
---

# Multi Image Editing with Shaders

Treat the base photograph as the locked camera. Use a second texture for the donor when the edit must preserve the identity of an object or the content of a scene. Ask for missing source images if their identity matters. When new originals are requested, generate the source plates separately, then perform the edit in GLSL.

## Choose the photographic operation

| Desired edit | Starting operator in `assets/darkroom/fieldwork/shaders/` | Calibrate on the new plate |
| --- | --- | --- |
| Move a subject into a scene | `stormfigure.glsl` | Donor alpha, foot/contact line, receiving plane and direction of the strongest light |
| Replace a view behind glass | `nightpassage.glsl` | Four inside corners, corner radii, mullions and reflections of existing practical lights |
| Reflect a landscape on curved glass | `borrowedsky.glsl` | Dome center and radius, view angle, existing gasket and catchlights |
| Expose a second image through a portrait | `double.glsl` | Shadow range, exposed facial landmarks and forest framing |
| Transfer a photograph onto paper | `cyanotype.glsl` | Paper homography, donor optical density and light falling across the sheet |

For a single photograph, use a source-derived selection and procedural shading. `copperline.glsl`, `rime.glsl`, `fault.glsl`, `tideline.glsl` and `aperture.glsl` demonstrate metal, ice, emission, surf and mechanical optics.

## Author the edit

1. Measure composition in normalized image coordinates. Keep an independent donor transform, explicit texture orientation and a feathered selection. The shipped guards and zones describe the example plates. Refit them for another composition.
2. Implement `float selection(vec2 uv)` and `vec3 material(vec2 uv, vec3 src, float phase)`. The host applies `mix(src, material, selection * strength)` once. `material` returns the fully processed color. See [the host contract](references/host.md) before adding an operator.
3. Match the scene’s exposure and optical cues in linear light. For an insertion, include a soft contact shadow at the foot and sample the environment for fill. For glass, preserve actual highlights from the base on top of the donor. Inspect the full composition and a crop at native resolution.
4. Verify zero strength reproduces the base, protected pixels are unchanged, and substituting a contrasting donor changes each two-image result. Inspect the exported PNG as well as the interactive preview. The [runnable darkroom](assets/darkroom/) includes the examples, sources and browser checks.
