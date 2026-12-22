---
name: godot-softmask-msdf
description: Use the Godot 4 addons zaffre_soft_mask and zaffre_msdf_text. Soft masks cut Control nodes to rounded rectangles, pills, circles, ellipses, holes or picture shapes with smooth or blurred edges, and draw liquid glass panels. MSDF Text draws sharp text at any size, with outlines, shadows, animated glows, rich text, inline sprites, clickable links and style sheets, with many texts batched into one draw call. Use this skill whenever a Godot project uses SoftMask, LiquidGlass, MsdfText, MsdfFont, MsdfSpriteSheet or MsdfStyleSheet, or has addons/zaffre_soft_mask or addons/zaffre_msdf_text. Also use it when the user wants these addons, or wants rounded or soft-edged UI masks, faded scroll edges, a spotlight cutout, frosted or liquid glass UI, crisp scalable UI text, or text that a soft mask can cut, even if they do not name the addons.
---

# Soft Mask and MSDF Text for Godot

Two addons for Godot 4 UI, 4.8 or newer. Both register global classes, so no `preload` is needed for the node and resource types.

| Addon folder | Classes |
|---|---|
| `addons/zaffre_soft_mask` | `SoftMask`, `LiquidGlass` |
| `addons/zaffre_msdf_text` | `MsdfText`, `MsdfLinks`, `MsdfFont`, `MsdfSpriteSheet`, `MsdfStyle`, `MsdfStyleSheet` |

Read the reference that fits the task before writing code:
- [references/soft-mask.md](references/soft-mask.md) covers every `SoftMask` and `LiquidGlass` property with its default, the recipes, and how to add soft masks to a shader of the user's own.
- [references/msdf-text.md](references/msdf-text.md) covers every `MsdfText` property, fonts and the distance range, the outline width limit, rich text tags, sprites, links, style sheets, effects, and a table for moving from `Label` and `RichTextLabel`.

## First, look at the project

1. Check `addons/` for the folders. If one is missing and the user wants it, copy it in from the repository and add its `plugin.cfg` path to `editor_plugins/enabled` in `project.godot` — or tell the user to turn it on in **Project > Project Settings > Plugins**, which does the same.
2. Keep the folder names. `zaffre_msdf_text` composes its shader at run time and includes `res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc` by that exact path. Under any other name the text is simply not masked; nothing errors.
3. After copying an addon in, the global classes (`SoftMask`, `MsdfText`, ...) are only known once the editor has imported the project. From a terminal: `godot --path . --headless --import`.
4. Look for existing `MsdfFont` resources (`*.tres`) before making another. One per font file and distance range is enough; they are cheap to share.
5. Check what the UI already uses (`clip_contents`, `Label`, `RichTextLabel`, a `SubViewport` mask) before swapping anything.

## Choosing

**SoftMask instead of `clip_contents` or `clip_children`** when the edge must be smooth, rounded, elliptical, blurred, inverted (a hole) or shaped by a picture, or when it must survive rotation and scaling. `clip_contents` clips to an upright rectangle with a hard edge, even when the node is turned. `clip_children` on a `Panel` follows rounded corners and turns, but its edge softens by 10 px at most (`StyleBoxFlat.anti_aliasing_size`), a hole needs a frame with no middle, and it costs one more draw call per parent. They can be used together.

**SoftMask instead of a `SubViewport` mask** when the content must stay in the same draw calls and keep its own input handling. A soft mask adds no viewport (only a blurred *picture* mask bakes a small one, once).

**MsdfText instead of `Label` or `RichTextLabel`** when text is scaled up or animated in size, when many texts with different outlines and shadows should share one draw call (40 outlined `Label`s take 80 calls, 40 MsdfTexts in one `MsdfFont` take 1), or when text must be cut by a soft mask. Share one `MsdfFont` resource between texts that should batch. Making a text and changing one cost about what a `Label` does (14 µs to change a short line, about 35 with one coloured word), and one that does not change costs nothing per frame. A line with a word from a fallback font takes 40 to 60 µs.

**Keep `Label` / `RichTextLabel`** where the task needs what `MsdfText` lacks:
- `LineEdit` / `TextEdit` behaviour, auto-sizing (`autowrap` + `fit_content`), ellipsis or page overflow
- `<table>`, `<cell>`, `<font>`, `<sup>`, `<sub>`, `<img>` with its own sizing, `[url]` hover cursors
- vertical text, colour emoji
- a bold or italic *file* rather than the one font grown or leaned

## Soft mask in one minute

```gdscript
var mask := SoftMask.new()          # everything under it is cut, including children added later
mask.size = Vector2(320, 200)
mask.radius = 24.0                  # pixels; SoftMask.PILL for a pill or a circle
mask.edge_blur = 0.0                # > 0 fades in from the border, on every side
mask.shape = SoftMask.MaskShape.ELLIPSE   # RECTANGLE (default), ELLIPSE, or NONE (only the picture cuts)
mask.invert = true                  # keep only what is outside: a hole
add_child(mask)
mask.add_child(panel)
```

- **The shape comes from the mask's own rectangle.** Resize or move the `SoftMask` to change it. Children may extend past it; they are cut, not clipped.
- **The mask draws nothing itself.** It is a bare `Control`. Give it a `Panel` or `ColorRect` child for a background.
- **`raycast_filter` (on by default)** makes cut parts take no clicks — on the mask's own node. Godot never asks a parent whether a point is inside it, so for children call `mask.is_point_visible(get_global_transform() * point)` from their `_has_point`.
- **Never assign a material to a node to mask it.** The mask puts one on, and takes it back off when it leaves. Assigning one yourself makes the mask leave that node alone.

## MSDF Text in one minute

```gdscript
var font := MsdfFont.new()          # or load("res://fonts/title_msdf.tres")
font.source = load("res://fonts/LevelUp-Bold.ttf")
font.pixel_range = 16               # distance range in texels: this is what limits outlines and glows

var text := MsdfText.new()
text.font = font
text.text = "<b>Victory</b>"
text.font_size = 64.0
text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
text.outline_width = 3.0
text.outline_color = Color.BLACK
text.shadow_color = Color(0, 0, 0, 0.5)
text.shadow_offset = Vector2(0, 4)
text.shadow_blur = 2.0
add_child(text)
```

There is **no bake step**: Godot makes the MSDF atlas on demand for the characters that are used, and one atlas serves every size.

**`pixel_range` is the setting to get right, and it cuts both ways.**

*Reach.* An outline, a shadow blur and a glow go at most `font.reach(font_size)` pixels, which is `font_size × pixel_range / 2 / msdf_size`. A glow starts at the outer edge of the outline, so `outline_width + glow_width` is what has to fit. With the defaults (16, 64) a 40 px text gets 5 px. Past it the effect is cut back to what the font carries and the node warns once in the console; the outline looks clipped or square. `font.range_for(width, font_size)` gives the narrowest range that reaches that far; it goes to 64.

*Edge smoothness.* The field is 8 bits deep, so the whole range is kept in 255 steps, and an edge fades over about one pixel. `font.edge_step(font_size)` is how far one step moves the edge — always `reach × 2 / 255`. At `msdf_size` 64 an `O` at 110 px gets 92 greys along its edge at range 8, 48 at range 16 and 14 at range 40. At range 40 it looks stepped.

So **never raise `pixel_range` past what the effects on that font actually need**, and when a project has both big plain titles and a glowing headline, give them two `MsdfFont` resources on the same ttf rather than one wide range. The floor is `msdf_size / the smallest size drawn`, so the range still covers the pixel the edge fades over. Raising `msdf_size` is no way out: matching the old reach again puts the edge step back where it was. Raise it only when small busy letters lose their shape.

## Things that commonly go wrong

- **Text not cut by a soft mask.** The soft mask addon is missing, or its folder was renamed. `MsdfText` composes and caches its shader the first time it draws, so a project that is already running does not pick the addon up: restart it after adding the addon.
- **A mask does nothing.** Masks nest two deep (the innermost two count), and 63 can be on at once. Past that `is_masking` is false and the console warns.
- **A node under a mask is not cut.** It has a `ShaderMaterial` of its own, so the mask leaves it alone. Add the lines from `shaders/soft_mask.gdshaderinc` to that shader. A `SubViewport`, a window or a popup menu under a mask is never cut.
- **A changed shader parameter does not show under a mask.** The mask draws a node that has its own `ShaderMaterial` with a copy of it. Call `mask.notify_material_changed(node)` after the change.
- **A half transparent edge shows what is behind it.** Each item is cut on its own, so items that overlap under a blurred edge show through each other.
- **An outline or glow looks clipped or square.** It is past `font.reach(font_size)`. Raise `pixel_range`.
- **Letters look soft at small sizes.** Raise `msdf_size` so a small busy letter keeps more of its shape, or use a bitmap-hinted font for body text.
- **Edges look stepped on big text, with only a few greys in them.** `pixel_range` is wider than that font's effects need. Check `font.edge_step(font_size)`: under about 0.1 px is smooth, 0.25 px is visibly stepped.
- **Tags appear in player-typed text.** Set `rich_text = false`.
- **Effects freeze while the tree is paused.** Their clock, `MsdfText.effect_time`, moves only while texts process. To keep them moving, add the frame's delta to it from a node whose `process_mode` is `PROCESS_MODE_ALWAYS`; a time set while paused shows at once.
- **A style sheet edit does not show.** Call `MsdfText.refresh_all()` after changing a shared `MsdfStyleSheet` or `MsdfSpriteSheet` while texts are on screen.
- **Liquid glass is dark or streaked at one edge.** It bends what was drawn before it; at the edge of the screen there is nothing to bend, so it repeats the last row. Move it in, or put the background behind it further out.
- **`SoftMask` or `MsdfText` is "not declared in the current scope".** The project has not been imported since the addon was added. Run `godot --path . --headless --import`.

## Working style

- Set properties on the node, never on a material. Everything a text or a mask needs lives on the node and in the vertices.
- `SoftMask` and `MsdfText` are `@tool` scripts, so both show their result in the editor.
- When replacing a `RichTextLabel`, keep the text and the layout, map the properties and the tags with the tables in references/msdf-text.md, and point an `MsdfFont` at the same font file.
- Say which `pixel_range` you chose and why, so the user can widen it later for a bigger outline.
