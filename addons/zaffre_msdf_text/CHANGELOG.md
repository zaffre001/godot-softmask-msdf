# Changelog

## 0.1.1

- A glow is cut to what the distance field carries. A glow starts at the outer edge of the outline, and past the range the
  field is flat, so one that asked for more used to fill its whole quad with flat light instead of fading.
- `MsdfText` warns in the console, once per set of numbers, when an outline, shadow or glow asks to go further than the
  font can carry, and names the `pixel_range` that would cover it.
- `MsdfFont.edge_step(font_size)` and `MsdfFont.range_for(reach_px, font_size)`, so the trade between how far an effect
  reaches and how smooth an edge is can be read off rather than guessed at.

## 0.1.0

First release, ported from [unity-softmask-msdf](https://github.com/zaffre001/unity-softmask-msdf).

- `MsdfText`: one mesh per atlas, with the colour, size, outline, shadow and effect of every letter in its vertices, so mixed styles still draw in one call.
- `MsdfFont`: a ttf or otf set up as a distance field, with fallbacks. The Unity version had a baker of its own; here Godot bakes the atlas on demand, so there is no bake step.
- Rich text: `<b> <i> <u> <s>`, colours, `<alpha>`, `<size>`, `<br>`, `<noparse>`, `<sprite>`, `<link>` and `<style>`.
- `MsdfSpriteSheet`, `MsdfStyle`, `MsdfStyleSheet` and `MsdfLinks`.
- Aurora and hologram light effects, with or without a glow.
- Shaping, bidirectional ordering and line breaking come from Godot's `TextServer`, where the Unity version carried its own OpenType shaper and bidi tables.
- Cut by `zaffre_soft_mask` when that addon is installed; the shader is composed at run time, so it also works without it.
