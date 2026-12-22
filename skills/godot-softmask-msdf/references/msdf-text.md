# MsdfText and friends

`addons/zaffre_msdf_text`, Godot 4.8 or newer. `MsdfText` is a `@tool` script, so it draws in the editor.

Godot lays the text out (`TextParagraph`, HarfBuzz, the Unicode bidirectional algorithm) and bakes the MSDF atlas on demand. The result is one textured rectangle per letter, the command Godot batches across nodes as it does for `Label`. The text server hands them over a line at a time, or a stretch of one look, font and atlas page at a time where a line has several (`TextServer.shaped_text_draw`). Where a stretch cannot be drawn alone, GDScript hands over its letters one by one, the same picture but slower: one letter under two tags, or Arabic whose joined letters are on several atlas pages. There is no font to bake and no step to re-run when the text changes.

## MsdfFont

A resource that sets a font file up as a distance field. Make one with **Create Resource > MsdfFont**, or in code.

| Property | Type | Default | Does |
|---|---|---|---|
| `source` | `Font` | `null` | A ttf or otf, or a `FontVariation` or `SystemFont`. It is not changed; the settings go on a copy |
| `msdf_size` | `int` | `64` | Size in pixels the field is baked at. Larger keeps more of the shape of small, busy letters |
| `pixel_range` | `int` | `16` | Width of the field in texels. Outlines, shadows and glows reach half of it |
| `atlas_size` | `int` | `1024` | One atlas page of this size is made before any letter is baked. Godot's own pages are 8 x `msdf_size` (512 at the defaults) and hold 26 to 38 letters, and texts whose letters lie on two pages split their draw call at every change of page. 1024 holds 125 to 155 letters at range 16 and 73 at range 30, for 4 MB in memory and 4 MB on the GPU. 0 leaves the pages to Godot |
| `fallbacks` | `Array[Font]` | `[]` | Fonts to take characters from that `source` lacks, set up the same way but on Godot's own small pages. Put the font that most letters come from in `source`: a hundred lines of Arabic took 1 draw call that way and 300 with the Arabic font in here |

```gdscript
font.get_font()                 # the Font to hand to TextParagraph, built once and kept
font.reach(font_size)           # how far an outline, shadow blur or glow can go, in pixels
font.distance_range(font_size)  # the whole range at that size, in pixels
```

**The width limit.** `reach(font_size) == font_size * pixel_range / 2 / msdf_size`. With the defaults a 40 px text gets 5 px. Past it the effect is cut back to the reach and the node warns once. `range_for(width, font_size)` gives the narrowest range that reaches that far; it goes to 64.

A glow starts at the outer edge of the outline, so `outline_width + glow_width` is what has to fit. 

**What a wide range costs.** The field is 8 bits deep, so the whole range is kept in 255 steps, and an edge fades over about one pixel. `edge_step(font_size)` is how far one step moves the edge, and it is `reach * 2 / 255` whatever `msdf_size` is. Measured on an `O` at 110 px with `msdf_size` 64, counting part-lit levels along its left side:

| `pixel_range` | reach | edge step | greys along the edge |
|---|---|---|---|
| 8 | 6.9 px | 0.054 px | 92 |
| 16 (the default) | 13.8 px | 0.108 px | 48 |
| 40 | 34.4 px | 0.27 px | 14 |

So set the range to the reach the effects need and no further, and give big plain text its own `MsdfFont` at a narrow range — two resources on one ttf cost one more atlas and keep every edge smooth. The floor is `msdf_size / the smallest size drawn`, so the range still covers the pixel the edge fades over; at `msdf_size` 64, range 8 is good down to 8 px.

Godot imports a font at a distance range of 8 texels and `msdf_size` 48, which reaches 4 px at 48 px. That is enough for plain text and narrow for an outline, which is why this starts at 16. `msdf_size` is no way out of the trade: doubling it halves the reach at the same range, and widening the range to get the reach back puts the edge step exactly where it was. Raise it when small busy letters lose their shape.

One `MsdfFont` is one atlas, shared across every size it is drawn at, and two `MsdfFont`s over one file are two atlases. Texts next to each other in the tree share one draw call when they use the same `MsdfFont` resource and their letters fit in its one page (`atlas_size`), the same material (sprite sheet, effect, glow width, glow strength) and the same clip or soft mask; outline, shadow, colour, size, bold and italic may differ. 40 such texts in 10 outline styles take 1 call on every renderer, where 40 outlined `Label`s take 80. Anything drawn between them, such as a style box, starts a new call.

The outline and shadow of a text are instance uniforms (`msdf_shape`, `msdf_outline_color`, `msdf_shadow_blur`), set on the rendering server so they are not saved in scenes. The inspector still lists them under Instance Shader Parameters; the text writes them from `outline_width`, `outline_color`, `shadow_spread` and `shadow_blur` whenever those change, and in the editor at every build, so set those instead. Changing those four lays nothing out again, so they can be animated every frame. Changing `text` does lay it out again: about 14 µs for a short line such as "Gold 1,250", about as long as a `Label`, and about 35 µs with one coloured word. Making a text and drawing it the first time takes about as long as a `Label` too (about 0.1 ms). The material and the instance uniforms are worked out when the text is drawn, once however many properties were set, so `material` is still empty right after a text is made. What a tag means is remembered while the text changes, so keep the tags the same and change the words. A change of text, alignment, wrapping or direction redoes only the layout; a change of font, size, colour or shadow also checks the material and the instance uniforms again when the text is next drawn. What the text server says of each letter is kept on the `MsdfFont` and forgotten when the font is set up again. A text that does not change does no work per frame (only a light effect processes, internally, so `_process` is free for a script that extends the node). `tests/benchmark.tscn` times the four ways of drawing UI text against each other; `docs/benchmark.md` has the tables. Godot gives each node with instance uniforms 16 of the 65,536 slots of `rendering/limits/global_shader_variables/buffer_size`: about 4,000 texts at once by default.

## MsdfText

| Property | Type | Default | Does |
|---|---|---|---|
| `text` | `String` | `""` | Tags are read when `rich_text` is on |
| `font` | `MsdfFont` | `null` | |
| `font_size` | `float` | `32.0` | In pixels |
| `color` | `Color` | white | Colour of the face |
| `horizontal_alignment` | `HorizontalAlignment` | `LEFT` | |
| `vertical_alignment` | `VerticalAlignment` | `TOP` | Inside the node's rectangle |
| `autowrap` | `bool` | `true` | Break lines at the width of this node |
| `break_anywhere` | `bool` | `false` | Also break between characters |
| `line_spacing` | `float` | `0.0` | Added to the line height |
| `writing_direction` | `Writing` | `AUTO` | `AUTO`, `LTR`, `RTL`. Named apart because `Control` has a `TextDirection` of its own |
| `language` | `String` | `""` | `"ar"`, `"ja"`, ... where a script changes by language |
| `outline_width` | `float` | `0.0` | In pixels, at most `font.reach(font_size)` |
| `outline_color` | `Color` | black | |
| `shadow_color` | `Color` | clear | A shadow is drawn when its alpha is above 0 |
| `shadow_offset` | `Vector2` | `(0, 4)` | |
| `shadow_spread` | `float` | `0.0` | How far the shadow is spread beyond the letters |
| `shadow_blur` | `float` | `2.0` | |
| `rich_text` | `bool` | `true` | Turn it off for text that players type |
| `sprites` | `MsdfSpriteSheet` | `null` | |
| `style_sheet` | `MsdfStyleSheet` | `null` | Left empty, `MsdfStyleSheet.default_sheet` is used |
| `effect` | `Effect` | `NONE` | `NONE`, `AURORA`, `HOLOGRAM` |
| `glow_width` | `float` | `0.0` | How far the light reaches outside the letters. 0 fills only the inside |
| `glow_strength` | `float` | `0.8` | |

```gdscript
text.get_text_size()         # the size the text took, after the last build
text.get_link_rects(id)      # Array[Rect2] of where a link is; empty when there is no such link
text.link_at(point)          # the id of the link under a point in this node's space, or ""
MsdfText.refresh_all()       # build every text again
MsdfText.effect_time         # static float, the effects' clock in seconds: moves by each frame's delta, stops while the tree is paused, and can be set at any time
```

Shadow quads are drawn before the face quads, so a shadow never falls over a letter of the same text. `modulate` fades the face, the outline and the shadow alike.

## Rich text

| Tag | Does |
|---|---|
| `<b>` `<i>` `<u>` `<s>` | Bold, italic, underline, strikethrough |
| `<color=#3ddbb4>` `<#3ddbb4>` `<color=red>` | Colour of the face |
| `<alpha=#80>` | Opacity, until the next one or `</alpha>` |
| `<size=48>` `<size=+8>` `<size=150%>` | Font size in pixels, a change, or a part of the node's `font_size` |
| `<br>` | Line break |
| `<noparse>` | Shows tags as plain text until `</noparse>` |
| `<sprite=coin>` `<sprite=3>` `<sprite name="coin" tint=1>` | A picture from `sprites`, by name or index |
| `<link=id>` | A part that can be clicked |
| `<style=Damage>` | The tags of a style in the style sheet |

Anything else in angle brackets is shown as it is — `<notatag>` prints. Bold grows the letters and italic leans them, both out of the one baked font; for proper bold or italic shapes, point a second `MsdfFont` at the bold or italic file.

## Pictures, links and style sheets

```gdscript
var sheet := MsdfSpriteSheet.new()
sheet.texture = icons
sheet.regions = {"coin": Rect2(0, 0, 32, 32), "gem": Rect2(32, 0, 32, 32)}
sheet.scale = 1.0        # 1 is as tall as a capital letter
sheet.middle = 0.5       # where its middle sits, as a part of a capital's height above the baseline
sheet.names()            # PackedStringArray of the names
sheet.region_of("coin")  # a name or an index
```

A text with a sheet gets a material that also reads the sheet, so the pictures go in the batch of the text. One material per (sheet, effect, glow width, glow strength); texts that are drawn the same way share it.

```gdscript
var links := MsdfLinks.new()
links.clicked.connect(func(id: String) -> void: open(id))
links.hovered.connect(func(id: String) -> void: show_tip(id))
text.add_child(links)
```

`MsdfLinks` answers `_has_point` only where a link is, so clicks elsewhere go on to the parents and a text inside a button is still the button. `hovered` gives `""` when the pointer leaves a link. A picture inside a link is part of it. It finds the text by being its child, or set `text_node`.

```gdscript
var style := MsdfStyle.new()
style.name = &"Damage"
style.opening = "<b><color=#ff4a5e><size=+14>"
var styles := MsdfStyleSheet.new()
styles.styles = [style]
MsdfStyleSheet.default_sheet = styles    # or text.style_sheet = styles
```

A style adds to the look of the tags around it, and a percentage in it counts from the `font_size` of the node. `</style>` closes everything the style opened. A style can use other styles, up to eight deep.

After changing a shared sheet while texts are on screen, call `MsdfText.refresh_all()`.

## Light effects

```gdscript
text.effect = MsdfText.Effect.AURORA     # or HOLOGRAM
text.glow_width = 14.0                   # 0 fills only the inside of the letters
text.glow_strength = 0.85
```

Aurora drifts green, blue and violet bands through the letters; hologram adds scan lines, shifting colours and a flicker. Both tint the colour of the text, so they show best on white. A glow is drawn as a layer under the whole text, so it does not fall on the letter before. Outlines and shadows still work over it.

A wide glow needs a wide distance range — `pixel_range` 24 or more for a glow of about a tenth of the font size — and is clamped to `font.reach(font_size)` like an outline.

## Moving from Label and RichTextLabel

| Godot | MsdfText |
|---|---|
| `text` | `text` |
| `label_settings.font` | `font.source` on an `MsdfFont` |
| `label_settings.font_size` | `font_size` |
| `label_settings.font_color` | `color` |
| `label_settings.outline_size` / `outline_color` | `outline_width` / `outline_color` |
| `label_settings.shadow_color` / `shadow_offset` / `shadow_size` | `shadow_color` / `shadow_offset` / `shadow_blur` |
| `horizontal_alignment` / `vertical_alignment` | the same |
| `autowrap_mode` | `autowrap`, plus `break_anywhere` for `ARBITRARY` |
| `text_direction` | `writing_direction` (`Writing.AUTO` / `LTR` / `RTL`) |
| `language` | `language` |
| `[b] [i] [u] [s]` | `<b> <i> <u> <s>` |
| `[color=...]` | `<color=...>` or `<#rgb>` |
| `[font_size=...]` | `<size=...>` |
| `[img]` | `<sprite=...>` with an `MsdfSpriteSheet` |
| `[url=id]` + `meta_clicked` | `<link=id>` + `MsdfLinks.clicked` |
| `fit_content`, `[table]`, `[font]`, `scroll_active` | no equivalent — keep `RichTextLabel` |

`outline_size` and `outline_width` are both in pixels but are not drawn the same way, so set the new one by eye rather than copying the number. Whatever you pick, it is clamped to `font.reach(font_size)`.

## Limits

- No input field, no auto-sizing, no ellipsis or page overflow.
- No vertical text and no colour emoji.
- A bitmap font (`.fnt`, or a font imported from an image) is drawn as a `Label` draws it, as the source or as a fallback. It has no distance field, so it takes no outline, shadow or glow.

Line breaking is Godot's: its ICU build breaks Thai between words without U+200B. It breaks Korean between any two syllables, so MsdfText puts a word joiner (U+2060) between Hangul syllables before layout, unless `break_anywhere` is on; Korean words then stay whole.
