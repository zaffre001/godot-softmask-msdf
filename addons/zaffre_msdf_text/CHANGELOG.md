# Changelog

## 0.1.14

Fixes from a review of the whole addon.

- In a viewport with HDR 2D, outlines, pictures in the text and the colours of the light effects are as asked for. They were
  too pale there.
- A `FontVariation` works as the source font, outlines and shadows included; it was drawn as a plain bitmap font. With a
  `SystemFont`, `pixel_range` and `msdf_size` reach the text server, so outlines are as wide as asked for.
- `<style=...>` adds to the tags around it, where it used to drop bold, italic, underline, strikethrough and opacity, and a
  percentage in it counts from the size of the node. `</style>` closes everything the style opened, tags left open inside it
  too, so `MsdfStyle.closing` is no longer needed; sheets that have it still load. A style that uses itself stops after eight
  levels, where it overflowed the stack.
- A stray `<` no longer swallows the tag after it: `HP < 10 <b>low</b>` shows a bold word.
- `MsdfLinks` sends `hovered("")` when the pointer leaves a link, and a picture inside a link can be clicked.
- Materials that no text uses any more are dropped. An animated `glow_width` left one behind for every step.

## 0.1.13

- Arabic whose joined letters are on several atlas pages is handed to the rendering server faster: 9 to 15 µs for three
  words with a number where it took 13 to 19, 18 to 25 with a shadow where it took 25 to 33, and 19 to 35 for two lines
  of seven words where it took 28 to 44, in runs of each side by side. One word takes 8 to 16 µs where it took 9 to 18.
  The node went over all the pieces of the text once for every page, and now goes straight to those of the page.
- Laying a text out takes 3 to 8 % less in most cases, plain texts and tags included. The lists of the pieces of a text
  are kept for its next one: emptying and filling them again took more time than what is written to them.
- Everything is drawn as before, in as many draw calls: the demo pages came out the same as in 0.1.12, pixel by pixel, and
  random mixes of fonts, tags and directions still match the same texts drawn letter by letter, apart from the few pixels
  where half clear letters from two pages overlap.

## 0.1.12

- Bitmap fonts are drawn: `.fnt` files and fonts imported from an image, as the source font or as a fallback. They never
  were, though the README said so: Godot dropped their letters when they were set up as distance fields. A text in one was
  empty, and an icon from one was a box with the number of its character. They now come out as a `Label` draws them, at their
  own size or scaled as the font says (`fixed_size_scale_mode`), with no outline and no shadow.
- The texts that were still placed letter by letter are laid out faster. With what Godot itself takes and with handing the
  letters over, an accent under another tag than its letter takes 80 to 90 µs a line where it took 105 to 135, and three
  Arabic words with letters on several atlas pages 110 to 165 where they took 215 to 230, in runs of each side by side. The
  rest of such a line is drawn in stretches, and where the letters of a word go is remembered. Laying out got faster; handing
  the letters over takes longer than it did for these texts, by less than that. A lam-alef with a tag on one of its two
  letters takes as long as before.
- Arabic in a source font with more than one page of letters takes one draw call for each page that a text uses. It could
  take several more, because the shapes that letters take next to others were not looked up.
- Other texts take 1 to 4 % longer a line in most cases, 21 µs instead of 20 for a plain one before it is handed over. That is
  less than two runs of the same version differ by.
- Everything else is drawn as before: the demo pages came out the same as in 0.1.11, pixel by pixel, and thousands of random
  mixes of fonts, tags and directions came out the same drawn in stretches as letter by letter, on all three renderers, apart
  from a few pixels where half clear letters from two pages overlap.

## 0.1.11

- A text with letters from a fallback font is laid out in a half to two thirds of the time. With what Godot itself takes
  and with handing the letters over, a line with one Korean or Arabic word from a fallback font takes 40 to 60 µs after
  a change where it took 60 to 90, in runs of each side by side. So does a text with letters that found no room on the
  first page of the atlas (`atlas_size`), and one with characters that no font has, apart from Godot's own search for
  those. The text server draws each stretch that shares a font, a page and a look, as it did for tags; the draw calls
  are as many as before. A line with one coloured word and no fallback letters takes 28 µs instead of 27.
- Texts are still placed letter by letter, at the old speed, in a bitmap font, when one letter belongs to two tags, and in
  Arabic and other writing whose letters change shape or go from right to left, when one stretch of it has letters on several
  pages.
- An accent, or a dot that an Arabic font keeps apart from its letter, is drawn once where the tag changes next to it. 0.1.9
  and 0.1.10 drew it with both neighbours, so it showed too dark in half clear texts, or in the other colour.
- Everything else is drawn as before: 58 texts of every kind and the demo pages came out the same as in 0.1.10, pixel by
  pixel, apart from one of those dots, and thousands of random mixes of fonts, tags and directions came out the same drawn
  in stretches as letter by letter, on all three renderers.

## 0.1.10

- A new text is drawn sooner. On Compatibility, 1,000 short texts take 88 to 91 ms from making them to their first frame,
  where 0.1.9 took 157 to 162, in three runs of each side by side; `Label`s took 100 to 110. With outlines it is 84 to 98
  ms, from 153 to 187, and 133 to 146 for `Label`s. A text no longer works out its material and its outline again for every
  property that is set, but once, when it is first drawn, and it sends the rendering server only what differs from the
  shader's defaults. Entering the tree no longer lays it out again or searches a list of all texts, and an empty text is
  not laid out at all.
- A text that leaves the tree and comes back is not laid out again, unless its size changed or `MsdfText.refresh_all` was
  called meanwhile.
- `material` is set when a text is first drawn. It was set as soon as the text was laid out, which could be before it was in
  the tree.
- `get_text_size`, `get_link_rects` and `link_at` answer for the node's present size outside the tree too. They answered for
  the size before it.
- The clock of the light effects runs on internal processing rather than `_process`. A script that extends `MsdfText` can
  have a `_process` of its own, which was turned off before.
- Everything is drawn as before: 58 texts of every kind and the demo pages came out the same as in 0.1.9, pixel by pixel,
  apart from the light effects, which move.

## 0.1.9

- A change of text is much faster. 1,000 short texts that each got a new text every frame took 91 to 102 ms of the main
  thread in 0.1.8 and take 28 to 30 ms now, in three runs of each side by side; `Label`s took 27. One line of a text
  without tags takes 12 to 13 µs to lay out and draw where it took 60 to 67, and a text of 3,500 characters with a shadow
  1.0 to 1.4 ms to lay out where it took 15 to 20. The addon placed every letter itself; now the text server hands the
  letters over a line at a time.
- So is a change of text with tags: a line with one coloured word takes 27 to 34 µs where it took 83 to 97, and 1,000 of
  them changing every frame 47 to 54 ms where they took 110 to 117. The text server draws each stretch of one look, bold and
  italic too, and a text remembers what its tags mean while only its words change.
- Texts are still placed letter by letter, at the old speed, when a character comes from a fallback font, is in no font, or
  found no room on the first page of the atlas, and when one letter belongs to two tags.
- A new text is drawn sooner, because its first layout is one of these: 1,000 short texts took 157 to 189 ms from making
  them to their first frame, where they took 218 to 296.
- In a viewport with HDR 2D on Forward+ and Mobile, texts are drawn in their colours. They all but vanished in 0.1.8, because
  Godot read the atlas as colours and converted it.
- `get_link_rects` returns one rectangle for each stretch of a link on a line, not one for each letter. They cover the same
  place.
- Everything else is drawn as before: 58 texts of every kind, compared with 0.1.8 picture by picture, differ by at most 10 of
  255 at the edges of a few bold letters, and in 4 pixels where two Arabic letters of different colours overlap.

## 0.1.8

- Handing a text's letters to the rendering server takes less than half the time: 0.4 to 0.6 ms for 3,500 characters with
  a shadow, where 0.1.7 took 1.6 to 2.3, in three runs of each side by side. Each letter is now a textured rectangle
  rather than a four-point primitive, so a text keeps two rectangles and a colour for each letter where it kept three
  arrays. Laying the same text out took 15 to 23 ms in those runs, against 24 to 35; short texts are laid out no faster.
  Rectangles batch across nodes as the primitives did. An italic letter is leaned by a transform, which Godot keeps with
  each rectangle, so upright and italic letters still share a draw call.
- A text of pictures or underlines alone is drawn with the atlas of its own `MsdfFont`, so it shares a draw call with other
  texts in that font. It took the atlas of whichever text was laid out last, and split the batch when that one had another
  font.
- On italic letters, the bands of a light effect lean with the letter. Everything else is drawn as before: the demo pages
  differ from 0.1.7 in a handful of pixels, apart from the light effects, which move.

## 0.1.7

- A new text is laid out faster. 1,000 short texts that each got a new text every frame took 156 to 172 ms of the main
  thread on the test machine, and now take 98 to 102 ms, about four times what `Label`s take rather than six to seven; a
  text of 3,500 characters with a shadow took 45 to 50 ms to lay out again, and now takes about 25. What the text server
  says of each letter, its size, its place in the atlas and its offset, is kept on the `MsdfFont` and asked once, and is
  forgotten when the font is set up again. A text keeps its paragraph from build to build. A text with no `<` is not
  read for tags. A letter's corners are its glyph's, moved and leaned by one transform. A change of text, alignment,
  wrapping or direction no longer works out the material, the instance uniforms or the look of untagged text again; a
  change of font, size, colour or shadow still does. The quads drawn are the same as before in every case they were
  compared in. Handing them to the rendering server takes a little longer, about 1.5 ms instead of 1.1 for the 3,500
  characters measured side by side, most likely because the arrays of a text built in one pass lie further apart in
  memory.
- A text that does not wrap but is centred or right-aligned is aligned again when the node is resized, and so is one
  centred or set at the bottom when it grows taller. It kept its old place until something else laid it out again. A
  wrapped text that only grows taller is laid out again only when it is centred or set at the bottom.

## 0.1.6

- Setting `MsdfText.effect_time` while the tree is paused moves the light effects, as the documentation said it would. The
  time reached the shader only from `_process`, which does not run while the tree is paused, so a time set then was never
  drawn. Now setting it hands it to the material of every text with an effect at once, inside a soft mask too.
- The effects' clock moves by each frame's delta instead of following the wall clock, so it follows `Engine.time_scale`,
  and after a pause or a time set by the game it goes on from where it was rather than jumping ahead. It moves once a
  frame however many texts have an effect, and a time the game sets in a frame stands for that frame.
- A text that takes a new material, such as one with an effect made while the tree is paused, starts at the current
  time rather than at 0.

## 0.1.5

- `MsdfFont.atlas_size`, 1024 by default: the font gets one atlas page of that size before any letter is baked. Godot
  opens a page of 8 x `msdf_size` whenever one is full, 512 x 512 at the defaults, which holds 26 to 38 letters, and
  texts whose letters lay on two pages took turns between them, a draw call at every turn: 40 texts using 80 different
  letters took 60 calls. One page of 1024 holds 125 to 155 letters at the defaults, all of ASCII, and they take one
  call. It costs 4 MB in memory and 4 MB on the GPU from the start. Fallback fonts keep Godot's own pages. 0 goes back
  to Godot's pages.
- A text without a light effect no longer runs `_process`. Every text ran it every frame, to keep the effect's clock,
  and returned at once without an effect: 1,000 texts standing still took 0.8 ms of the main thread a frame on the test
  machine, and now take no more than `Label`s.

## 0.1.4

- Texts batch. Each letter is now a four-point primitive, the draw command Godot batches across nodes for its own labels,
  where it used to be part of one mesh per text, which Godot never batches. Forty texts in one font take one draw call
  instead of forty, on all three renderers, and still one when their outlines and shadows differ: the outline and the
  shadow of a text are instance uniforms, set on the rendering server so they are not saved in the scene. What a quad is
  and whether it is bold ride in the whole part of its atlas coordinate, and the size a letter is drawn at is read off
  the quad in the shader. Texts still split where their material, atlas or clip differs.
- Changing `outline_width`, `outline_color`, `shadow_spread` or `shadow_blur` no longer lays the text out again, so they
  can be animated every frame.
- `modulate` fades the outline too. The outline's alpha was baked when the text was built, so a text faded with
  `modulate` kept its outline at full strength.
- Building a text no longer makes a mesh. A redraw now hands each letter to the rendering server instead: 1.2 ms for
  3,500 characters with a shadow on the test machine, on a change and not every frame.

## 0.1.3

- Corners stay square when a letter is enlarged. The face of a letter now comes from the three colour channels alone, as
  in msdfgen and in Godot's own text. It used to take the smaller of those and the plain distance in the fourth channel,
  which a texture lookup rounds off to about a texel: 3 px inside the corner of an `H` drawn at 320 px from a 16 px atlas,
  the letter covered 4% of the pixel, and now covers all of it. Outlines, shadows and glows still take the smaller of the
  two, which keeps the spikes the three channels leave at sharp corners out of them.
- Inline pictures on the second line and below were drawn one line too low, because the rect `TextParagraph` gives for
  them already counts the lines above. They now come from the rect of their own line.
- A picture is placed from the baseline, so `MsdfSpriteSheet.middle` does what it says: the middle of the picture sits
  that part of a capital's height above the baseline. It was placed from the top of the line, which put pictures 8 px
  low at 96 px in Inter.
- Korean words stay whole when a line wraps. Godot breaks Hangul between any two syllables, even when it breaks at words,
  so `MsdfText` puts a word joiner (U+2060) between Hangul syllables before layout, unless `break_anywhere` is on.

## 0.1.2

- The edge of a letter now fades over one screen pixel whichever way it runs. It was measured with `fwidth`, which is
  |dFdx| + |dFdy|: one pixel across an upright edge but 1.41 across a diagonal one. Stems came out crisp and curves and
  slopes came out soft, which read as a haze over the text. Measured on `WAV` at 300 px, the grey along the edge fell by
  18% and the number of distinct greys rose from 45 to 69, with the weight of the letters unchanged.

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
