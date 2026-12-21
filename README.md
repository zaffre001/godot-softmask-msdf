# Soft Mask and MSDF Text for Godot

Two small addons for Godot 4 UI. Use either one alone, or both together.

| Addon | What it does |
|---|---|
| [`zaffre_soft_mask`](addons/zaffre_soft_mask) | Cuts `Control` nodes to rounded rectangles, ellipses, holes or pictures, with smooth or blurred edges. Also draws liquid glass panels |
| [`zaffre_msdf_text`](addons/zaffre_msdf_text) | Draws text that stays sharp at any size, with outlines, shadows, moving light effects, rich text, inline pictures and links, in one draw call |

- **Smooth mask edges.** Godot cuts UI with `clip_contents`, which is an upright rectangle with hard edges. A soft mask draws its shape from a formula, so its edge is one screen pixel wide at any scale or rotation, and moving the mask changes no material, so items under it still batch.
- **One material, whatever the style.** Colours, sizes, outlines, shadows and glows ride in the vertices of one mesh, so a page of text in one font draws in one call however mixed its styles are.
- **Soft mask integration.** Install both addons and the text is cut like everything else. There is nothing to set up: the text shader finds the mask addon at run time.
- **No font baking.** The atlas is Godot's own MSDF atlas, made on demand for the characters that are used, so nothing has to be baked and nothing goes stale when the text changes.
- **Shaping from Godot.** `TextServer` lays the text out, so Arabic letters join, marks sit where the font puts them, right to left mixes with left to right, and line breaks follow the Unicode rules. This addon only turns the result into a mesh.

Godot's own `Label` and `RichTextLabel` have an input field, auto-sizing, tables, text effects of their own and more tags. Use them where you need those; this is for text that is scaled, animated, outlined, glowing or cut by a soft mask.

Both addons pass their tests on all three renderers, but only on a software GPU, and neither has been run on a phone. [Test environment](#test-environment) lists what has been tested and what has not.

[한국어](README.ko.md)

## Install

You need Godot 4.8 or newer.

1. Copy `addons/zaffre_soft_mask` and `addons/zaffre_msdf_text` into the `addons` folder of your project. Take either one or both.
2. In **Project > Project Settings > Plugins**, turn on the ones you copied.

Keep the folder names. The text shader asks for `res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc` by that path, and finds no mask under another name.

### Skill for AI coding agents

[`skills/godot-softmask-msdf`](skills/godot-softmask-msdf) is an Agent Skill that helps AI coding agents such as Claude Code use both addons correctly. It holds every property with its default, the shapes of the API, the limit on outline widths, and what to reach for instead of `clip_contents`, `Label` or `RichTextLabel`. Copy the folder into `.claude/skills/` in your project, and Claude Code reads it when it needs it. For other agents that read skills, copy it into their skills folder.

## Soft Mask

![Eight soft masks: a radius per corner, a blurred edge, an ellipse, a hole, a star picture, the same star blurred, two nested masks, a turned mask and a list that fades out at its edges](docs/softmask.png)

Add a **SoftMask** node and put the UI under it. Everything below it is cut to its shape, including nodes you add later.

```gdscript
var mask := SoftMask.new()
mask.size = Vector2(320, 200)
mask.radius = 40.0                            # SoftMask.PILL for a pill or a circle
mask.edge_blur = 24.0                         # fades in from the border
mask.per_corner = true
mask.corner_radii = Vector4(40, 40, 0, 0)     # top left, top right, bottom right, bottom left
mask.shape = SoftMask.MaskShape.ELLIPSE
mask.texture = star                           # multiplies the shape by a picture
mask.texture_blur = 12.0
mask.invert = true                            # keeps only what is outside
add_child(mask)
mask.add_child(panel)
```

- The shape is a formula, so its edge is one screen pixel wide at any scale or rotation.
- Items under the same pair of masks share one material, so they still batch. Moving a mask or changing its shape changes no material: only a small table texture is rewritten.
- A mask needs no extra viewport. Only a blurred picture gets a small one, baked once and again when the picture or its size changes.
- Masks nest two deep (the innermost two count), and 63 can be on at once.
- Nodes with no material of their own are cut as they are: `Panel`, `ColorRect`, `TextureRect`, `NinePatchRect`, `Sprite2D`, `Button`, `MsdfText` and the rest. A node that carries a shader of its own keeps it, and is cut once that shader includes the mask file (below).

### Liquid glass

![A glass card with text cut to its shape, a lens that splits the colours, a frosted pill and three round glass buttons, all bending the scenery behind them](docs/liquid-glass.png)

A liquid glass panel bends what is behind it at its edges. It can also blur it and split its colours where it bends. Unlike the Unity version it reads the screen, so it bends whatever is behind it and you do not have to point it at a picture.

```gdscript
var glass := LiquidGlass.new()
glass.size = Vector2(360, 230)
glass.radius = LiquidGlass.PILL
glass.bevel = 44.0                            # width of the curved edge
glass.refraction = 80.0                       # how far what is behind is shifted at the border
glass.blur = 3.0                              # in mip levels of the screen copy
glass.dispersion = 0.4                        # how much the colours split in the bends
glass.tint = Color(1, 1, 1, 0.08)
add_child(glass)
```

- It copies the screen into the back buffer right before it draws. With `blur` at 0 only the rectangle it reaches for is copied; with a blur the whole viewport is copied, because the blur reads the smaller mipmaps of the copy and those are made from the whole buffer.
- It bends what was drawn before it, so put it after the background in the tree, and give it room: a panel at the very top of the screen has nothing above it to bend.
- To cut the content of a panel to the same shape, put that content under a `SoftMask` with the same radius, as the card in the picture does.

### Masks in a shader of your own

A node that carries its own `ShaderMaterial` keeps it. To have it cut as well, add four lines, listed at the top of [`soft_mask.gdshaderinc`](addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc):

```glsl
#include "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"

varying vec4 zf_coords;

void vertex() {
	zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX);
}

void fragment() {
	// ... your own colour ...
	COLOR.a *= zf_mask_alpha(zf_coords);
}
```

The mask sees the `zf_mask_slots` uniform the file declares, and puts its slots on a copy of your material, one copy per pair of masks.

### Limits

- Masks nest two deep, and 63 can be on at once. Past that a mask stays off and says so in the console.
- Each item is cut on its own, so where an edge is half transparent an item lets the one behind it show through.
- Godot asks only the node under the pointer whether a point is in it, never its parents, so `raycast_filter` covers the mask's own node. For children, call `mask.is_point_visible(point)` from their own `_has_point`, or put a `Control` with that check over them.
- A `SubViewport` under a mask is not cut: it is drawn on its own and the mask never reaches inside it.

## MSDF Text

![The word Victory at 128 px, a row of small sizes, the same text scaled eight times beside Godot's own Label, an outline, a shadow and turned text](docs/msdf-text.png)

1. Make an **MsdfFont** resource (**Create Resource > MsdfFont**) and point `source` at a ttf or otf.
2. Add an **MsdfText** node and give it the font.

```gdscript
var font := MsdfFont.new()
font.source = load("res://fonts/Inter-Regular.otf")
font.pixel_range = 16                         # outlines and glows reach half of this

var text := MsdfText.new()
text.font = font
text.text = "Victory"
text.font_size = 96.0
text.outline_width = 6.0
text.outline_color = Color.BLACK
text.shadow_color = Color(1, 0, 0.2, 0.9)
text.shadow_offset = Vector2(0, 8)
text.shadow_blur = 4.0
text.writing_direction = MsdfText.Writing.AUTO
add_child(text)
```

- Godot bakes the atlas on demand, for the characters that are used, so there is no bake step and nothing to bake again when the text changes. One atlas serves every size.
- Outlines, shadows and glows reach at most half of the distance range. `font.reach(font_size)` says how far that is in pixels at a given size; widen `pixel_range` for more.
- Godot's own default distance range is 2 texels, which is enough for plain text and far too small for an outline, so `MsdfFont` starts at 16.

### The distance range

`pixel_range` is the one setting worth thinking about. It is the width of the distance field in texels, and it buys two things that pull against each other.

- **Reach.** An outline, a shadow blur or a glow goes at most `font.reach(font_size)` pixels, which is `font_size × pixel_range / 2 / msdf_size`. A glow starts at the outer edge of the outline, so the two add up. Past the reach an effect is cut back to what the font carries, and the node says so in the console.
- **Edge smoothness.** The field is 8 bits deep, so the whole range is kept in 255 steps. One step moves the edge by `font.edge_step(font_size)` pixels, which is `reach × 2 / 255` whatever `msdf_size` is. An edge fades over about one pixel, so that number is how many greys the edge gets to fade through.

Measured on an `O` at 110 px, `msdf_size` 64, counting the part-lit levels along its left side:

| `pixel_range` | reach | edge step | greys along the edge |
|---|---|---|---|
| 8 | 6.9 px | 0.054 px | 92 |
| 16 (the default) | 13.8 px | 0.108 px | 48 |
| 40 | 34.4 px | 0.27 px | 14 |

So **ask for the reach the effects need and no more.** Plain titles on one `MsdfFont` at range 8 and a glowing headline on a second one at range 24, both pointing at the same ttf, costs one more atlas and keeps every edge smooth; one wide range shared by both makes the plain titles stepped for nothing. `font.range_for(reach_px, font_size)` works out the narrowest range that still reaches that far.

The floor comes from the other side: the range has to cover the pixel the edge fades over, so keep `pixel_range` at or above `msdf_size / the smallest size you draw at`. At `msdf_size` 64, range 8 is good down to 8 px.

`msdf_size` is no way out — doubling it halves the reach at the same range, and widening the range to get the reach back puts the edge step exactly where it was. Raise it when small busy letters lose their shape, not for smoother edges.

### Rich text

![Bold, italic, underlined and struck text, colours, two sizes in one line, inline coins and gems, a heart that takes the colour of the text, two links, an unknown tag shown as it is, and a number from a style sheet](docs/rich-text.png)

| Tag | Does |
|---|---|
| `<b>` `<i>` `<u>` `<s>` | Bold, italic, underline, strikethrough |
| `<color=#3ddbb4>` `<#3ddbb4>` `<color=red>` | Colour of the face |
| `<alpha=#80>` | Opacity, until the next one or `</alpha>` |
| `<size=48>` `<size=+8>` `<size=150%>` | Font size in pixels, a change, or a part of the size of the node |
| `<br>` | Line break |
| `<noparse>` | Shows tags as plain text |
| `<sprite=coin>` `<sprite=3>` `<sprite name="coin" tint=1>` | A picture from the sprite sheet of the text |
| `<link=id>` | A part that can be clicked |
| `<style=Damage>` | The tags of a style in the style sheet |

- Anything else in angle brackets is shown as it is. Set `rich_text` to false for text that players type.
- Bold and italic are made from the one baked font: the letters grow or lean. A font file of its own gives better shapes; use `fallbacks` or a second `MsdfFont` for that.

### The world's writing

![Arabic that joins, Arabic with digits in the right order, Thai with its marks, Korean, Japanese, Greek and Cyrillic, a Hebrew word inside an English line, and the same line set to run from the right](docs/world.png)

Godot shapes and orders the text, so this node draws whatever `TextServer` can lay out.

- **Shaping.** HarfBuzz reads the font's own tables: Arabic letters join, ligatures and kerning are applied, and marks sit where the font puts them. Set `language` (`"ar"`, `"ja"`, ...) where a script changes by language.
- **Right to left.** Paragraphs that start with Arabic or Hebrew run from the right, or set `writing_direction`. Digits, brackets and the isolates follow the Unicode Bidirectional Algorithm.
- **Line breaks.** `autowrap` breaks at the places Godot's own `Label` breaks at, which keeps Korean words whole and does not start a line with `。` or `」`. `break_anywhere` also breaks between characters.
- **Characters the font lacks** come from `fallbacks`, each set up as a distance field in the same way. They are drawn in the same call when they land in the same atlas.

### Pictures, links and style sheets

```gdscript
var sheet := MsdfSpriteSheet.new()
sheet.texture = icons
sheet.regions = {"coin": Rect2(0, 0, 32, 32), "gem": Rect2(32, 0, 32, 32)}

text.sprites = sheet
text.style_sheet = styles                     # or leave it empty for MsdfStyleSheet.default_sheet
text.text = "Deals <style=Damage>120</style> damage. Costs <sprite=coin> 400. See <link=burn>Burn</link>."

var links := MsdfLinks.new()                  # a child of the text node
links.clicked.connect(func(id: String) -> void: open(id))
text.add_child(links)
```

- A picture is as tall as the text and sits where capital letters do; `scale` and `middle` of the sheet move it. It keeps its own colours, or takes the colour of the text with `tint=1`.
- A text with a sheet draws with a material that also reads the sheet, so the pictures go in the batch of the text. One material per sheet.
- `MsdfLinks` takes clicks only where a link is, so a text inside a button is still the button. `link_at(point)` finds the link under any point, and `get_link_rects(id)` says where a link is.
- A style is opening tags and closing tags. Left empty, the closing tags are those of the opening ones. After changing a style sheet or a sprite sheet while texts are shown, call `MsdfText.refresh_all()`.

### Light effects

![The words aurora and hologram, filled with moving light and then with a glow around them, and an outlined line that still glows](docs/effects.png)

```gdscript
text.effect = MsdfText.Effect.AURORA          # or MsdfText.Effect.HOLOGRAM
text.glow_width = 14.0                        # 0 fills only the inside of the letters
text.glow_strength = 0.85
```

Aurora has green, blue and violet bands that drift slowly. Hologram looks like a projection, with scan lines, shifting colours and a slight flicker. Both tint the colour of the text, so they show best on white text. Outlines and shadows still work.

- A wide glow needs a wide distance range: `pixel_range` of 24 or more for a glow of about a tenth of the font size.
- The effects follow the tree's own clock, so they stop while the tree is paused. To keep them moving, set `MsdfText.effect_time` every frame.

### Limits

- No input field, no auto-sizing, no ellipsis or page overflow, and no `<table>`, `<font>` or `<sup>`.
- No vertical text and no colour emoji. A bitmap font draws, but without a distance field, so it does not take an outline or a glow.
- Bold and italic grow and lean the one font rather than loading a bold or italic file.

## Test environment

- Godot 4.8-stable on Linux at 1280 x 720, on all three renderers: **Compatibility** (OpenGL 3.3), **Forward+** and **Mobile** (Vulkan 1.4).
- 69 checks in `tests/run_tests.gd` pass on each of the three. They render for real and read the pixels back: mask shapes, nesting, edge blur, picture masks sharp and blurred, hit testing, materials taken and given back, liquid glass, text crispness at 1x and 6x, outlines, shadows, rich text, bidirectional text, wrapping, inline pictures, links, style sheets, one mesh per atlas, text cut by a mask, how many greys an edge keeps at a given distance range, and that the edge fades over the same width at any angle.
- The six demo pages come out the same on the three. Away from the animated light effects, no pixel differs by more than 13 of 255 on any channel, and none by more than 24. The light effects follow the clock, so two runs on one renderer already differ by more than that.
- The GPU was software throughout: Mesa llvmpipe for OpenGL, lavapipe for Vulkan, under Xvfb. A real driver has not been tried, and a software rasteriser is forgiving about precision and about the limits a driver of its own would have.
- Phones, the web export and XR have not been tested.
- Accuracy and speed have not been measured against Godot's own `Label`, beyond the test that says MSDF Text is still sharp at eight times its size where `Label` is not.

## Development

This repository is a Godot project with both addons inside. Open it in Godot to work on them.

```bash
godot --path . --headless --import
godot --path . --resolution 1280x720 --quit-after 400 res://tests/run_tests.tscn
godot --path . --resolution 1280x720 --quit-after 400 res://tests/run_tests.tscn -- --shots
godot --path . --resolution 3200x1800 --quit-after 600 res://demo/shots.tscn -- -o docs -w 1600
godot --path . --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x720 --quit-after 900 res://tests/run_tests.tscn
```

The project is set to Compatibility, so the last line is how the other renderers are tried (`mobile` for the third). The tests and the pictures draw for real and read the pixels back, so they need a display; `--headless` will not do. On a machine without one, `xvfb-run -a` works. The suite exits with 1 when a check fails, and `--shots` makes it write a picture per test to `user://test-shots`. `demo/shots.tscn` writes the pictures above. It is run at twice the width it writes, and shrinks each picture to that width, so every pixel written holds four drawn samples; everything here is a shape or a distance field, so drawing larger really does add detail. The demo builds every page in code and draws its own art, so the repository carries no binary pictures.

## License

[MIT](LICENSE).

- The demo fonts are under the SIL Open Font License and are not part of the addons: LevelUp by Hada Type Foundry ([licence](demo/fonts/LevelUp-LICENSE.txt)), Inter by The Inter Project Authors ([licence](demo/fonts/Inter-LICENSE.txt)), and Noto Sans Arabic and Noto Sans Thai by The Noto Project Authors ([Arabic](demo/fonts/NotoSansArabic-LICENSE.txt), [Thai](demo/fonts/NotoSansThai-LICENSE.txt)).
- The distance fields come from Godot's own MSDF support, which uses [msdfgen](https://github.com/chlumsky/msdfgen) by Viktor Chlumsky. Nothing of it is copied here.
