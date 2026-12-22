# MSDF Text

Draws text that stays sharp at any size, with outlines, shadows, moving light effects, rich text, inline pictures and links. Texts in one font batch into one draw call, as Godot's own `Label`s do, even when their outlines and shadows differ.

Godot 4.8 or newer. Copy this folder into your project's `addons`, then turn **MSDF Text** on in **Project > Project Settings > Plugins**.

It builds on Godot's own MSDF atlas and `TextServer`, so there is no font to bake and the shaping, bidirectional ordering and line breaking are Godot's.

Install [`zaffre_soft_mask`](../zaffre_soft_mask) beside it and the text is cut by soft masks too. The shader looks for it at run time; nothing has to be set up.

## Nodes and resources

| | Is |
|---|---|
| `MsdfText` | The text node |
| `MsdfLinks` | A child of a text node that reports `clicked` and `hovered` for `<link=id>`; `hovered` gives `""` when the pointer leaves |
| `MsdfFont` | A font set up as a distance field |
| `MsdfSpriteSheet` | Pictures that `<sprite=...>` can put in a line |
| `MsdfStyle`, `MsdfStyleSheet` | Named sets of tags that `<style=...>` stands for |

## MsdfText

| Property | Default | Does |
|---|---|---|
| `text` | `""` | The text. Tags are read when `rich_text` is on |
| `font` | `null` | An `MsdfFont` |
| `font_size` | `32.0` | In pixels |
| `color` | white | Colour of the face |
| `horizontal_alignment`, `vertical_alignment` | left, top | Inside the node's rectangle |
| `autowrap` | `true` | Break lines at the width of this node |
| `break_anywhere` | `false` | Also break between characters. Off, a Korean word is kept whole, where Godot alone would break it between any two syllables |
| `line_spacing` | `0.0` | Added to the line height |
| `writing_direction` | `AUTO` | `AUTO`, `LTR` or `RTL` |
| `language` | `""` | `"ar"`, `"ja"`, ... where a script changes by language |
| `outline_width` | `0.0` | In pixels, at most half the font's distance range |
| `outline_color` | black | |
| `shadow_color` | clear | A shadow is drawn when its alpha is above 0 |
| `shadow_offset` | `(0, 4)` | |
| `shadow_spread` | `0.0` | How far the shadow is spread beyond the letters |
| `shadow_blur` | `2.0` | |
| `rich_text` | `true` | Turn it off for text that players type |
| `sprites` | `null` | An `MsdfSpriteSheet` |
| `style_sheet` | `null` | Left empty, `MsdfStyleSheet.default_sheet` is used |
| `effect` | `NONE` | `NONE`, `AURORA` or `HOLOGRAM` |
| `glow_width` | `0.0` | How far the light reaches outside the letters. 0 fills only the inside |
| `glow_strength` | `0.8` | |

```gdscript
get_text_size()              # the size the text took, after the last build
get_link_rects(id)           # where a link is, as rectangles
link_at(point)               # the id of the link under a point, or ""
MsdfText.refresh_all()       # build every text again, after changing a shared sheet
MsdfText.effect_time         # the effects' clock in seconds; stops while the tree is paused, and can be set at any time
```

## Tags

| Tag | Does |
|---|---|
| `<b>` `<i>` `<u>` `<s>` | Bold, italic, underline, strikethrough |
| `<color=#3ddbb4>` `<#3ddbb4>` `<color=red>` | Colour of the face |
| `<alpha=#80>` | Opacity, until the next one or `</alpha>` |
| `<size=48>` `<size=+8>` `<size=150%>` | Font size in pixels, a change, or a part of the node's size |
| `<br>` | Line break |
| `<noparse>` | Shows tags as plain text |
| `<sprite=coin>` `<sprite=3>` `<sprite name="coin" tint=1>` | A picture from the sprite sheet |
| `<link=id>` | A part that can be clicked |
| `<style=Damage>` | The tags of a style in the style sheet, on top of the tags around it; `</style>` closes them all |

Anything else in angle brackets is shown as it is.

## MsdfFont

| Property | Default | Does |
|---|---|---|
| `source` | `null` | A ttf or otf, or a `FontVariation` or `SystemFont`. Nothing about it is changed; the settings go on a copy |
| `msdf_size` | `64` | Size the distance field is baked at |
| `pixel_range` | `16` | Width of the distance field in texels. Outlines, shadows and glows reach half of it |
| `atlas_size` | `1024` | The one atlas page letters are baked into. 1024 holds 125 to 155 letters at the defaults and keeps texts in one draw call; 0 leaves the pages to Godot (512 x 512, about 30 letters each) |
| `fallbacks` | `[]` | Fonts to take characters from that `source` lacks, set up the same way but on Godot's own small pages. Put the font that most letters come from in `source` |

```gdscript
font.reach(font_size)            # how far an outline, shadow blur or glow can go, in pixels
font.distance_range(font_size)   # the whole range at that size
font.edge_step(font_size)        # the smallest step the edge can take: reach * 2 / 255
font.range_for(reach_px, size)   # the narrowest pixel_range that still reaches that far
```

Godot imports a font at a range of 8 texels and `msdf_size` 48, which reaches 4 px at 48 px: enough for plain text and narrow for an outline, so this starts at 16.

A glow starts at the outer edge of the outline, so `outline_width + glow_width` is what has to fit in the reach. An effect that asks for more is cut back to what the font carries, and the node warns once in the console.

**A wide range costs edge smoothness.** The field is 8 bits deep, so the whole range is kept in 255 steps, and an edge fades over about one pixel. At `msdf_size` 64 an `O` at 110 px gets 92 greys along its edge at range 8, 48 at range 16 and 14 at range 40. Ask for the reach the effects need and no more, and give big plain text its own `MsdfFont` with a narrow range. Raising `msdf_size` is no way out: matching the old reach again puts the edge step back where it was.

## Limits

- No input field, no auto-sizing, no ellipsis or page overflow, and no `<table>`, `<font>` or `<sup>`.
- No vertical text and no colour emoji. A bitmap font is drawn as a `Label` draws it, without a distance field, so it takes no outline, shadow or glow.
- Bold and italic grow and lean the one font rather than loading a bold or italic file.

[Full documentation and pictures](https://github.com/zaffre001/godot-softmask-msdf) · MIT
