# Changelog

## 0.1.0

First release, ported from [unity-softmask-msdf](https://github.com/zaffre001/unity-softmask-msdf).

- `MsdfText`: one mesh per atlas, with the colour, size, outline, shadow and effect of every letter in its vertices, so mixed styles still draw in one call.
- `MsdfFont`: a ttf or otf set up as a distance field, with fallbacks. The Unity version had a baker of its own; here Godot bakes the atlas on demand, so there is no bake step.
- Rich text: `<b> <i> <u> <s>`, colours, `<alpha>`, `<size>`, `<br>`, `<noparse>`, `<sprite>`, `<link>` and `<style>`.
- `MsdfSpriteSheet`, `MsdfStyle`, `MsdfStyleSheet` and `MsdfLinks`.
- Aurora and hologram light effects, with or without a glow.
- Shaping, bidirectional ordering and line breaking come from Godot's `TextServer`, where the Unity version carried its own OpenType shaper and bidi tables.
- Cut by `zaffre_soft_mask` when that addon is installed; the shader is composed at run time, so it also works without it.
