# Edit with Shaders

A reusable agent skill for editing photographs with WebGL2 fragment shaders. Combine a base and a donor, calibrate their geometry, and change lighting, optics and material on the GPU. The included Afterglass darkroom contains five two-image studies, five single-image studies and three earlier experiments.

![Two input photographs and their shader-rendered results](examples/two-image-studies.jpg)

## Release film

[Watch Multi Image Editing with Shaders](release/multi-image-editing-with-shaders-1080p.mp4?raw=1) · [Download the thumbnail](release/multi-image-editing-with-shaders-thumbnail.jpg) · [View the poster](release/multi-image-editing-with-shaders-poster.jpg)

The 50-second film starts with a lightning-lit sculpture, breaks the scene into its two source photographs and shows the shader placing the bust on the wet plinth. Four more two-image edits and five single-image edits follow, captured directly from WebGL2.

## Use the skill

In Claude Code, an account with access to the private repository can install the plugin with these commands.

```text
/plugin marketplace add gokayfem/edit-with-shaders
/plugin install multi-image-editing-with-shaders@multi-image-editing-with-shaders
```

For a folder-based install, copy `skills/multi-image-editing-with-shaders` into your project’s `.claude/skills/` directory for Claude Code, or into `~/.codex/skills/` for Codex. The [skill](skills/multi-image-editing-with-shaders/SKILL.md) includes runnable GLSL and a guide to fitting each operator to a new composition.

Example request: “Use multi-image-editing-with-shaders to place this sculpture on the wet plinth, match the lightning, and export a full-resolution PNG.”

## Run the examples

From the repository root, run the two commands below with Python and Pillow. Open the resulting `Afterglass.html` in a WebGL2 browser. Compare **Base**, **Source B**, **Wipe** and **Edit** or replace an input locally.

```sh
cd skills/multi-image-editing-with-shaders/assets/darkroom
python3 tools/build.py
```

## Verify a change

From the darkroom directory, use Node with Playwright Core, Chromium, Python with Pillow and NumPy, and glslangValidator. Set `PLAYWRIGHT_CORE` to the module path when installed outside Node’s search path. Set `BROWSER_PATH` to your Chromium executable when using another browser installation.

```sh
python3 fieldwork/tools/compile.py
node fieldwork/tools/capture.cjs /tmp/shader-edit-check
node fieldwork/tools/controls.cjs /tmp/shader-edit-check
python3 fieldwork/tools/review.py /tmp/shader-edit-check
```

Source photographs were generated with Seedream 5.5 on fal. The examples adapt routines from [GLSL Studies](https://github.com/gokayfem/glsl-studies) and [Shader Skills](https://github.com/gokayfem/shader-skills). [Attribution and bundled licenses](skills/multi-image-editing-with-shaders/assets/darkroom/CREDITS.md).

## Citation

If you use this repository in your work, please cite it using the BibTeX below or the [citation metadata](CITATION.cff). Please also cite any third-party work you use.

Repository maintained by [Gökay Aydoğan](https://www.researchgate.net/profile/Goekay-Aydogan-2) at [fal.ai](https://fal.ai) ([ORCID](https://orcid.org/0000-0002-2343-9433) · [gokay@fal.ai](mailto:gokay@fal.ai)).

<details>
<summary>📚 <i>BibTeX</i></summary>

```bibtex
@misc{aydogan2026editwithshaders,
  author       = {Gökay Aydoğan},
  title        = {{Edit with Shaders}},
  year         = {2026},
  howpublished = {\url{https://github.com/gokayfem/edit-with-shaders}},
  note         = {GitHub repository, fal.ai},
  url          = {https://github.com/gokayfem/edit-with-shaders}
}
```

</details>
