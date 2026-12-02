# WebGL2 host contract

All paths below are relative to `assets/darkroom/`. `tools/build.py` bundles the shaders, photographs and fonts into one offline `Afterglass.html`.

- `shaders/common.glsl` exposes `plate(uv)`, source dimensions and the selection texture. Working UVs start at the top left. The host flips the framebuffer-produced matte once during sampling.
- `fieldwork/host.glsl` adds `donor(uv)`, `zone(uv)`, `panelUV(uv)`, `panelMask(q)` and the donor alpha helpers. The panel homography maps the measured base quadrilateral to the donor square. For curved glass, project a finite photograph smoothly over the dome and fade its edges.
- `editor/fieldwork.js` binds separate base and donor textures. The procedural cutout in the storm example is calibrated to the included marble bust. A transparent PNG supplies alpha for a different sculpture. The other paired studies accept ordinary photographs.
- `fieldwork/tools/catalog.py` defines each study, base, donor, defaults and measured geometry. Add the original plate to `fieldwork/originals/` and rebuild `catalog.json` after a change. Update `fieldwork/tools/guards.py` if an occluding frame needs a protective contour.
- `shaders/composite.glsl` applies strength and matte exactly once and returns the original sample on zero strength or zero selection. Keep color conversion inside the material. Leave untouched source pixels on the direct path.

For GPU validation, compile the composite and matte programs, capture the base, edit, matte and an alternate donor at the same dimensions, and compare decoded RGB values. See the repository README for runnable commands.
