# Soft Mask and MSDF Text for Godot

Two small addons for Godot 4 UI. Use either one alone, or both together.

| Addon | What it does |
|---|---|
| [`zaffre_soft_mask`](addons/zaffre_soft_mask) | Cuts `Control` nodes to rounded rectangles, ellipses, holes or pictures, with smooth or blurred edges. Also draws liquid glass panels |
| [`zaffre_msdf_text`](addons/zaffre_msdf_text) | Draws text that stays sharp at any size, with outlines, shadows, moving light effects, rich text, inline pictures and links, and batches many texts into one draw call |

- **Smooth mask edges.** Godot cuts UI with `clip_contents`, an upright rectangle with hard edges, or with `clip_children`, which keeps children inside what their parent draws, costs a draw call more per parent, and softens the edge by 10 px at most. A soft mask draws its shape from a formula, so its edge is one screen pixel wide at any scale or rotation, or as blurred as you like, and moving the mask changes no material, so items under it still batch.
- **Many texts, one draw call.** Each letter is a textured rectangle, the draw command Godot batches for its own `Label`s. Colours, sizes, bold and italic ride in the letters, and each text's outline and shadow in instance uniforms, so texts in one font share one call however their styles differ: forty texts in ten outline styles take one call, where forty outlined `Label`s take eighty ([measured](#compared-with-godots-own-nodes)).
- **Soft mask integration.** Install both addons and the text is cut like everything else. There is nothing to set up: the text shader finds the mask addon at run time.
- **No font baking.** The atlas is Godot's own MSDF atlas, made on demand for the characters that are used, so nothing has to be baked and nothing goes stale when the text changes.
- **Shaping from Godot.** `TextServer` lays the text out, so Arabic letters join, marks sit where the font puts them, right to left mixes with left to right, and line breaks follow the Unicode rules. This addon only turns the result into quads.

Godot's own `Label` and `RichTextLabel` have an input field, auto-sizing, tables, text effects of their own and more tags. Use them where you need those; this is for text that is scaled, animated, outlined, glowing or cut by a soft mask.

Both addons pass their tests on all three renderers, but only on a software GPU, and neither has been run on a phone. [Test environment](#test-environment) lists what has been tested and what has not.

[한국어](README.ko.md)

## Install

You need Godot 4.8 or newer.

1. Download the zips from the [latest release](https://github.com/zaffre001/godot-softmask-msdf/releases/latest) and extract them into your project; the files go to `addons`. Take either one or both. Or copy `addons/zaffre_soft_mask` and `addons/zaffre_msdf_text` from this repository into the `addons` folder of your project.
2. In **Project > Project Settings > Plugins**, turn on the ones you added.

Keep the folder names. The text shader asks for `res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc` by that path, and finds no mask under another name.

### Skill for AI coding agents

[`skills/godot-softmask-msdf`](skills/godot-softmask-msdf) is an Agent Skill that helps AI coding agents such as Claude Code use both addons correctly. It holds every property with its default, the shapes of the API, the limit on outline widths, and what to reach for instead of `clip_contents`, `Label` or `RichTextLabel`. Copy the folder into `.claude/skills/` in your project, and Claude Code reads it when it needs it. For other agents that read skills, copy it into their skills folder.

## Soft Mask

![Eight soft masks over stripes and outlined words: a radius per corner, a blurred edge, an ellipse, a hole, a star picture, the same star blurred, an ellipse nested in a blurred square, and a turned mask](docs/softmask.png)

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

![A glass card with Korean text cut to its shape, a blurred lens that magnifies the words behind it and splits their colours, a frosted pill and three round glass buttons, over stripes, circles and large words](docs/liquid-glass.png)

A liquid glass panel bends what is behind it at its edges. It can also blur it and split its colours where it bends. Unlike the Unity version it reads the screen, so it bends whatever is behind it and you do not have to point it at a picture.

```gdscript
var glass := LiquidGlass.new()
glass.size = Vector2(360, 230)
glass.radius = LiquidGlass.PILL
glass.bevel = 44.0                            # width of the curved edge
glass.refraction = 80.0                       # how far what is behind is shifted at the border, in its own pixels
glass.blur = 3.0                              # in mip levels of the screen copy: each one doubles it
glass.dispersion = 0.4                        # how much the colours split in the bends
glass.tint = Color(1, 1, 1, 0.08)
add_child(glass)
```

- It copies the screen into the back buffer right before it draws. With `blur` at 0 only the rectangle it reaches for is copied; with a blur the whole viewport is copied, because the blur reads the smaller mipmaps of the copy and those are made from the whole buffer.
- It bends what was drawn before it, so put it after the background in the tree, and give it room: a panel at the very top of the screen has nothing above it to bend.
- To cut the content of a panel to the same shape, put that content under a `SoftMask` with the same radius, as the card in the picture does.
- Bevel, refraction and blur are all in the panel's own pixels, so a scaled panel, or one in a window stretched over a larger screen, bends and blurs as much for its size.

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

- After changing a parameter of that material, or giving the node another one, call `mask.notify_material_changed(node)`, so the copy follows.
- `duplicate()` on such a node takes the copy along, slots included: give the duplicate your own material again if it goes outside the mask. Nodes without a shader of their own need neither.

### Limits

- Masks nest two deep, and 63 can be on at once. Past that a mask stays off and says so in the console.
- Each item is cut on its own, so where an edge is half transparent an item lets the one behind it show through.
- Godot asks only the node under the pointer whether a point is in it, never its parents, so `raycast_filter` covers the mask's own node. For children, call `mask.is_point_visible(get_global_transform() * point)` from their own `_has_point`, or put a `Control` with that check over them.
- A `SubViewport` under a mask is not cut: it is drawn on its own and the mask never reaches inside it. The same goes for windows and popup menus, so the list of an `OptionButton` opens whole.

## MSDF Text

![Sharp at any size, outlined and shadowed, over four sizes from 14 to 40 px, a row of symbols and scripts, an outline, a shadow and turned text; on the right the word Rag scaled four times by Godot's Label and by MSDF Text, and Korean wrapped at words and anywhere](docs/msdf-text.png)

1. Make an **MsdfFont** resource (**Create Resource > MsdfFont**) and point `source` at a ttf or otf. A `FontVariation` or a `SystemFont` works too.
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
- Texts that use the same `MsdfFont` resource draw from one atlas and batch; [Draw calls](#draw-calls) says when they do.
- Godot imports a font with a distance range of 8 texels at `msdf_size` 48, which reaches 4 px at 48 px: enough for plain text and narrow for an outline. `MsdfFont` starts at 16, at `msdf_size` 64.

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

![Each tag above what it does: bold, italic, underlined and struck text, colours and opacity, three sizes in one line, tags inside tags across a line break, an outlined line in one material; on the right a coin, a gem and a heart in the lines of text, two links and a number from a style sheet](docs/rich-text.png)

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
- Bold and italic are made from the one baked font: the letters grow or lean. A font file of its own gives better shapes; use a second `MsdfFont` for that.

### The world's writing

![Arabic that joins, numbers and brackets inside Arabic, a Hebrew word inside an English line, Thai with its marks, Cyrillic and Greek, and Japanese wrapped in a panel](docs/world.png)

Godot shapes and orders the text, so this node draws whatever `TextServer` can lay out.

- **Shaping.** HarfBuzz reads the font's own tables: Arabic letters join, ligatures and kerning are applied, and marks sit where the font puts them. Set `language` (`"ar"`, `"ja"`, ...) where a script changes by language.
- **Right to left.** Paragraphs that start with Arabic or Hebrew run from the right, or set `writing_direction`. Digits, brackets and the isolates follow the Unicode Bidirectional Algorithm.
- **Line breaks.** `autowrap` breaks at the places Godot's own `Label` breaks at, so a line does not start with `。` or `」`, with one difference: Godot breaks Korean between any two syllables, and MSDF Text keeps a Korean word whole, as Korean is set in print. It puts an invisible word joiner (U+2060) between the syllables before Godot lays the text out. `break_anywhere` also breaks between characters, Korean ones included.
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

- A picture is as tall as a capital letter, and its middle sits halfway up one; `scale` and `middle` of the sheet change that. It keeps its own colours, or takes the colour of the text with `tint=1`.
- A text with a sheet draws with a material that also reads the sheet, so the pictures go in the batch of the text. One material per sheet.
- `MsdfLinks` takes clicks only where a link is, so a text inside a button is still the button. `link_at(point)` finds the link under any point, and `get_link_rects(id)` says where a link is. `hovered` gives the id of the link under the pointer, and `""` when the pointer leaves it. A picture inside a link is part of it.
- A style is a name and the tags that open it, such as `<b><color=#ff4a5e>`. Inside other tags it adds to their look, `</style>` closes whatever it opened, and a style can use other styles, up to eight deep. After changing a style sheet or a sprite sheet while texts are shown, call `MsdfText.refresh_all()`.

### Light effects

![The words aurora and hologram with their Korean names, filled with moving light and with a glow around them; hologram also has an outline](docs/effects.png)

```gdscript
text.effect = MsdfText.Effect.AURORA          # or MsdfText.Effect.HOLOGRAM
text.glow_width = 14.0                        # 0 fills only the inside of the letters
text.glow_strength = 0.85
```

Aurora has green, blue and violet bands that drift slowly. Hologram looks like a projection, with scan lines, shifting colours and a slight flicker. Both tint the colour of the text, so they show best on white text. Outlines and shadows still work.

- A wide glow needs a wide distance range: `pixel_range` of 24 or more for a glow of about a tenth of the font size.
- The effects share one clock, `MsdfText.effect_time`, in seconds. It moves with the tree's own time, so it follows `Engine.time_scale` and stops while the tree is paused. Set it to put the effects at any time, paused or not, and it goes on from there. To keep them moving while the tree is paused, add each frame's delta to it from a node whose `process_mode` is Always.

### Draw calls

Each letter is a textured rectangle, the draw command Godot batches for the letters of its own `Label`s, and an italic one is leaned by a transform, which doesn't split the call. Texts that come one after another in the tree go in one draw call when they

- use the same `MsdfFont` resource, so their letters come from one atlas (two `MsdfFont`s over one file bake two atlases), and their letters fit in its page. Godot bakes MSDF letters into pages of 8 x `msdf_size`, 512 x 512 at the defaults, which hold about thirty letters, and texts whose letters lie on two pages take turns between them, a draw call at every turn. So `MsdfFont` makes one page of `atlas_size`, 1024 by default, before any letter is baked: it holds 125 to 155 letters at range 16, all of ASCII, and 73 at range 30, for 4 MB in memory and 4 MB on the GPU. Raise it to 2048 for more letters. Only `source` gets this page, so put the font that most letters come from there: a hundred lines of Arabic took one draw call with the Arabic font as `source`, and 300 with it in `fallbacks`;
- draw with the same material: the same sprite sheet, effect, glow width and glow strength. Outline, shadow, colour, size, bold and italic may all differ. A text of pictures alone goes with the letters of its own `MsdfFont`;
- are under the same clip, or the same soft mask.

Anything else drawn between them, such as a panel's style box, starts a new call, as it does between `Label`s.

- The outline and the shadow of each text are instance uniforms, so changing `outline_width`, `outline_color`, `shadow_spread` or `shadow_blur` lays nothing out again, and they can be animated every frame. They are set on the rendering server and are not saved in the scene; the inspector still lists them under Instance Shader Parameters, where a change is written over by the next build. Godot gives every node that has them 16 of the 65,536 slots in `rendering/limits/global_shader_variables/buffer_size`, so about 4,000 texts can exist at once, fewer when 3D nodes use instance uniforms too. Raise that setting for more.
- A text hands its letters to the rendering server whenever it redraws, which is on a change and not every frame: about 0.7 ms for 3,500 characters with a shadow, on the test machine. Laying the same text out again after a change takes 1.2 to 1.4 ms, and a short line such as "Gold 1,250" about 14 µs for both, about what a `Label` takes; see [Speed](#compared-with-godots-own-nodes). The text server hands the letters over a line at a time, or a stretch at a time where a line has tags, letters from a fallback font, or letters on more than one atlas page. Such a line takes longer, 40 to 60 µs with a word from a fallback font. Some stretches it hands over letter by letter, which looks the same and takes longer again; [the benchmark notes](docs/benchmark.md) name them.

### Limits

- No input field, no auto-sizing, no ellipsis or page overflow, and no `<table>`, `<font>` or `<sup>`.
- No vertical text and no colour emoji. A bitmap font is drawn as a `Label` draws it, without a distance field, so it takes no outline, shadow or glow.
- Bold and italic grow and lean the one font rather than loading a bold or italic file.

## Compared with Godot's own nodes

![The letters R and k at 272 px: blurred when a 68 px Label is scaled four times, sharp in a Label set to 272 px, in a Label with Godot's own MSDF, and in MSDF Text](docs/comparison-text.png)

**Text.** A `Label` that is scaled enlarges a picture of its letters, so the edges blur. Set to the size it is drawn at, it is sharp, but every size is a bitmap of its own in the glyph cache. Godot's own MSDF (`multichannel_signed_distance_field` on the font) is sharp at any size from one atlas, as MSDF Text is. What MSDF Text adds is the rest of this page: outlines, shadows and glows in the same pass, rich text with pictures and links, light effects, and being cut by a soft mask.

![The same stripes and words cut four ways in three columns. clip_contents: an upright rectangle with hard edges in every row, the turned one included, and no hole. clip_children: rounded corners, an edge softened by 10 px, a turned shape, and a hole cut by a frame. SoftMask: rounded corners, a 30 px blurred edge, a turned shape, and a soft elliptical hole](docs/comparison-masks.png)

**Masks.** `clip_contents` cuts to the upright rectangle of the node, even when the node is turned. `clip_children` on a `Panel` keeps the children inside what the panel draws: rounded corners and turns work, the softest edge is the 10 px antialiasing of a `StyleBoxFlat`, and a hole is a frame with no middle, with hard edges. A `SoftMask` blurs its edge as far as you like, cuts ellipses, pictures and holes with soft edges, and costs no extra draw call.

![The same 48 lines of UI text, such as Gold 1,250 and Boss in 02:15, in ten outline styles, in four columns: Label takes 96 draw calls, Label with Godot's MSDF 1, RichTextLabel 96 and MSDF Text 1, on Compatibility](docs/comparison-batching.png)

**Batching.** Page 9 of the demo draws the same 48 lines of UI text four ways, in ten outline styles, each in a viewport of its own, and counts the draw calls of each as it runs. `Label` and `RichTextLabel` take two calls a text, one for the outline and one for the face. Godot's MSDF labels take one in all on Compatibility, as in the picture, and two a text on Forward+ and Mobile. MSDF Text takes one on all three. Without outlines (O) all four take one, and moving the texts (M) changes nothing. Godot's MSDF labels there and in the speed tables get one atlas page as large as `MsdfFont`'s, or they would take turns between Godot's small pages, a call at every turn: 439 calls for 200 plain labels.

Measured with [`tests/measure.gd`](tests/measure.gd), Godot 4.8 on a software GPU.

**Glyph cache.** The cache after drawing "The quick brown fox 0123456789" at ten sizes from 16 to 384 px:

| | Textures | Memory |
|---|---|---|
| `Label` | 11: one or two for each size, from 256 x 256 to 1024 x 1024 | 13.4 MB |
| `Label` with Godot's MSDF (`msdf_size` 128, range 14, as a `FontFile` loaded in code comes) | one, 1024 x 1024 | 4.0 MB |
| MSDF Text (`msdf_size` 64, range 16, the defaults of `MsdfFont`) | one, 1024 x 1024 (`atlas_size`) | 4.0 MB |

The two distance field atlases are not baked at the same size, and hold these letters with room to spare. MSDF Text's page is 1024 x 1024 so that texts with many different letters stay in one draw call (`atlas_size`); on Godot's own pages these letters took one of 512 x 512, 1.0 MB.

**Draw calls.** One frame, with nothing else on screen:

| | Compatibility | Forward+ and Mobile |
|---|---|---|
| 40 `Label`s | 1 | 1 |
| 40 `Label`s with Godot's MSDF | 1 | 1 |
| 40 MSDF Texts | 1 | 1 |
| 40 `Label`s in 10 outline styles | 80 | 80 |
| 40 `Label`s with Godot's MSDF, in 10 outline styles | 1 | 80 |
| 40 MSDF Texts in 10 outline styles | 1 | 1 |
| 12 panels cut by `clip_contents` | 24 | 24 |
| 12 panels cut by `clip_children` | 36 | 36 |
| 12 panels cut by `SoftMask`, with a sharp or a blurred edge | 24 | 24 |

Each panel holds a rectangle and a label. An outline splits a `Label` into two passes, one for the outline and one for the face, and Forward+ and Mobile keep the outline width of Godot's MSDF labels in the batch, so they split those as well. An MSDF Text draws its outline and face in one pass and carries its outline in an instance uniform, so outlines split nothing. The texts were in one `MsdfFont`; [Draw calls](#draw-calls) says what splits them.

**Speed.** [`tests/benchmark.tscn`](tests/benchmark.tscn) times 200 and 1,000 short lines of UI text four ways, plain and outlined, standing still, moving, and given a new text every frame. [docs/benchmark.md](docs/benchmark.md) has every table for the three renderers and says what each number means. For 1,000 texts, as the range over the three renderers:

| | `Label` | `Label`, Godot's MSDF | `RichTextLabel` | MSDF Text |
|---|---|---|---|---|
| Draw calls, outlined | 2,000 | 1 on Compatibility, 2,000 on Forward+ and Mobile | 2,000 | 1 |
| Main thread, standing still, ms | up to 0.2 | up to 0.2 | up to 0.2 | up to 0.2 |
| Main thread, moving, ms | 1.9 to 2.3 | 1.8 to 2.2 | 3.2 to 3.7 | 2.1 to 2.5 |
| Main thread, a new text every frame, ms | 31 to 38 | 32 to 37 | 56 to 67 | 35 to 40 |
| From making them to the first frame drawn, ms | 110 to 139 | 136 to 161 | 140 to 212 | 106 to 128 |
| The same, outlined, ms | 179 to 208 | 172 to 210 | 198 to 246 | 92 to 128 |
| Render CPU, outlined, Compatibility, ms | 41.2 | 13.1 | 37.9 | 8.8 |

Standing still or moving, the four cost the main thread about the same. Outlined, MSDF Text spends less of the rendering server's time than a `Label`, because it is one draw call where the `Label`s are two thousand. A change of text takes about as long as a `Label`'s, 14 µs for a short line, and so does making a new text. Tags add to that: about 35 µs for a line with one coloured word. Letters from a fallback font add more: 40 to 60 µs for a line with one word from there. The GPU was software, where a distance field costs more per pixel than a bitmap and an outlined MSDF Text costs no more than an outlined `Label`; those times say little about a real GPU.

Not measured: how far the drawn edges are from the outlines in the font, and speed on a real GPU. `tests/measure.gd` also times laying out and redrawing one long text on the CPU; [Draw calls](#draw-calls) gives the numbers.

## Test environment

- Godot 4.8-stable on Linux at 1280 x 720, on all three renderers: **Compatibility** (OpenGL 3.3), **Forward+** and **Mobile** (Vulkan 1.4).
- 156 checks in `tests/run_tests.gd` pass on each of the three. They render for real and read the pixels back:
  - **Masks:** shapes, nesting, edge blur, picture masks sharp and blurred, hit testing. Masks that follow their parents when those move, a picture or an atlas region changed later, children that come and go, popup menus left whole, materials taken and given back, and parameters of your own shader handed on.
  - **Glass:** bending, blur, a scaled panel, a panel under a moving camera, one over another, and one under a mask whose settings change.
  - **Text:** crispness at 1x and 6x, square corners at 20x, the greys an edge keeps at a given distance range, an edge as wide at any angle, outlines, shadows and `modulate`, rich text and style sheets, pictures, links, bidirectional text, wrapping, Korean words kept whole, and colours in a viewport with HDR 2D. Bitmap fonts come out as in a `Label`, and a `FontVariation` and a `SystemFont` reach as far as their settings say.
  - **The ways a text is drawn:** words come out the same whether the text server draws them a line at a time or this addon a letter at a time, in a mask, under a light effect, and with letters from several fonts and atlas pages. A text drawn after others looks as if it were the first.
  - **Batching and upkeep:** forty texts in ten outline styles in one draw call, forty of every kind of tag too, and still one when their letters would need more than one of Godot's atlas pages. A text without a light effect does no work per frame, outlines are restyled without a new layout, instance uniforms stay out of saved scenes, unused materials are dropped, and the clock of the effects stops while the tree is paused.
- The nine demo pages, drawn at 1600 x 900, come out the same on the three, with two exceptions. Elsewhere no pixel differs by more than 11 of 255 on any channel, apart from 7 single pixels on the edges of masks (up to 55); the light effects, at the same time on their clock, are within 2. Blurred glass differs on Forward+, by up to 89 of 255, inside the blurred panels and nowhere else: the blur reads the smaller mipmaps of the screen copy, and Forward+ makes those in its own way. Mobile matches Compatibility there to within 3. The batching page counts each renderer's own draw calls and names it, so its numbers and its last line differ; its texts match to within 2.
- The GPU was software throughout: Mesa llvmpipe for OpenGL, lavapipe for Vulkan, under Xvfb. A real driver has not been tried, and a software rasteriser is forgiving about precision and about the limits a driver of its own would have.
- Phones, the web export and XR have not been tested.
- Draw calls, glyph cache memory and speed are measured against Godot's own nodes [above](#compared-with-godots-own-nodes), speed only on this software GPU; edge accuracy is not.

## Development

This repository is a Godot project with both addons inside. Open it in Godot to work on them. Run it for the demo: the number keys 1 to 9, or the buttons at the top right, turn the pages.

```bash
godot --path . --headless --import
godot --path . --resolution 1280x720 --quit-after 3000 res://tests/run_tests.tscn
godot --path . --resolution 1280x720 --quit-after 3000 res://tests/run_tests.tscn -- --shots
godot --path . --resolution 3200x1800 --quit-after 600 res://demo/shots.tscn -- -o docs -w 1600
godot --path . --resolution 1280x720 --quit-after 600 res://tests/measure.tscn
godot --path . --resolution 1280x720 res://tests/benchmark.tscn -- --out benchmark.md
godot --path . --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x720 --quit-after 3000 res://tests/run_tests.tscn
```

The project is set to Compatibility, so the last line is how the other renderers are tried (`mobile` for the third). The tests and the pictures draw for real and read the pixels back, so they need a display; `--headless` will not do. On a machine without one, `xvfb-run -a` works. The suite exits with 1 when a check fails or when it is stopped before its end, and `--shots` makes it write a picture per test to `user://test-shots`. `demo/shots.tscn` writes the pictures above. It is run at twice the width it writes, and shrinks each picture to that width, so every pixel written holds four drawn samples; everything here is a shape or a distance field, so drawing larger really does add detail. `tests/measure.tscn` prints the numbers in the comparison. `tests/benchmark.tscn` makes the speed tables and also writes them as Markdown to `--out`; it takes a few minutes, and its times mean something only on the GPU they were taken on. The demo builds every page in code and draws its own art, so it needs no picture files.

## License

[MIT](LICENSE).

- The demo fonts are under the SIL Open Font License and are not part of the addons: LevelUp by Hada Type Foundry ([licence](demo/fonts/LevelUp-LICENSE.txt)), Inter by The Inter Project Authors ([licence](demo/fonts/Inter-LICENSE.txt)), and Noto Sans Arabic and Noto Sans Thai by The Noto Project Authors ([Arabic](demo/fonts/NotoSansArabic-LICENSE.txt), [Thai](demo/fonts/NotoSansThai-LICENSE.txt)).
- The distance fields come from Godot's own MSDF support, which uses [msdfgen](https://github.com/chlumsky/msdfgen) by Viktor Chlumsky. Nothing of it is copied here.
