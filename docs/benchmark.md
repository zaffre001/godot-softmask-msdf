# Speed: MSDF Text and Godot's own text nodes

[`tests/benchmark.tscn`](../tests/benchmark.tscn) draws short lines of UI text, such as "Gold 1,250" and "Boss in 02:15", four ways:

- `Label`, with Godot's usual bitmap glyphs;
- `Label` with Godot's own MSDF: `multichannel_signed_distance_field` on a copy of the font, at range 24 so that it can carry the outlines;
- `RichTextLabel`;
- MSDF Text.

Each way is drawn 200 and 1,000 times at once, plain and in ten outline styles, while the texts stand still, move every frame, or get a new text every frame. All four use LevelUp Bold at 16 px, and texts of one way share one font resource. The outlines reach equally far outside the letters in all four. The four ways come from [`demo/text_kinds.gd`](../demo/text_kinds.gd), which the batching page of the demo uses too.

Godot bakes MSDF letters into pages of 512 x 512 here, and they hold about thirty of these letters. The words use 58, so with Godot's own pages they lie on two, and labels take turns between them, a draw call at every turn. That came to 439 calls for 200 plain labels and 2,247 for 1,000. So the font of Godot's MSDF labels gets one page of 1024 x 1024 up front (`FontFile.set_texture_image`), as `MsdfFont` makes for itself with `atlas_size`. The tables compare how the nodes draw, not how the pages fill.

## Reading the numbers

Every number is a mean over 120 frames, after 20 to settle, with vsync off and no frame cap, so a frame takes as long as its work.

- **Draw calls:** the canvas draw calls of the frame, from the rendering server.
- **Frame:** the wall time from one drawn frame to the next.
- **Main thread:** from the start of the frame's process step until the rendering server starts to draw. It covers scripts, laying text out, and recording what to draw.
- **Render CPU:** the rendering server's CPU time for the frame, spent turning items into draw calls and handing them to the driver.
- **GPU:** the GPU's own time.
- **First frame:** from making the nodes until they are first drawn.

These runs were on a software GPU: Mesa llvmpipe for Compatibility and lavapipe for Forward+ and Mobile, under Xvfb, on 4 cores of a 2.1 GHz Xeon. There the GPU column is the CPU filling pixels. It is many times slower than any real GPU, and it charges a fragment shader with more arithmetic far more than a real GPU would. The frame time inherits all of that. The draw calls depend on the renderer and not on the machine. The main thread is plain CPU work and carries over to other machines roughly in proportion. Render CPU and GPU times carry over poorly. Two runs of the same nodes on this machine differed by up to 37 % in frame time, so read small differences as none. The tables are from 0.1.13. The machine changes speed from day to day, for all four ways alike: 1,000 `Label`s that got a new text took 31 to 38 ms a frame, 29 to 36 when 0.1.12 was measured, and 21 to 27 for 0.1.11. So do not compare the tables of two versions. Run in turn in one process on Compatibility, 0.1.13 laid out every kind of line we tried as fast as 0.1.12 or up to 8 % faster. The times for single lines below are from faster hours. To know what holds on the hardware you ship to, run the scene there:

```bash
godot --path . --resolution 1280x720 res://tests/benchmark.tscn -- --out benchmark.md
```

## What the tables show

For 1,000 texts, as the range over the three renderers:

| | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| Draw calls, plain | 1 | 1 | 1 | 1 |
| Draw calls, outlined | 2,000 | 1 on Compatibility, 2,000 on Forward+ and Mobile | 2,000 | 1 |
| Main thread, standing still, ms | up to 0.2 | up to 0.2 | up to 0.2 | up to 0.2 |
| Main thread, moving, ms | 1.9 to 2.3 | 1.8 to 2.2 | 3.2 to 3.7 | 2.1 to 2.5 |
| Main thread, a new text every frame, ms | 31 to 38 | 32 to 37 | 56 to 67 | 35 to 40 |
| From making them to the first frame drawn, ms | 110 to 139 | 136 to 161 | 140 to 212 | 106 to 128 |
| The same, outlined, ms | 179 to 208 | 172 to 210 | 198 to 246 | 92 to 128 |

- **Draw calls.** Plain, all four batch. An outline splits a `Label` or a `RichTextLabel` into two passes, one for the outline and one for the face, so 1,000 outlined texts take 2,000 calls. Godot's MSDF labels batch with their outlines on Compatibility, and split like the others on Forward+ and Mobile, which keep the outline width in the batch. MSDF Text draws outline and face in one pass and carries the outline in an instance uniform, so it takes one call on all three.
- **Standing still and moving.** The four cost the main thread about the same. A text that does not change costs nothing on the main thread, and moving one costs about two microseconds. Before 0.1.5, every MSDF Text ran `_process` every frame for its light effect, effect or not. That cost 1,000 still texts 0.8 ms a frame, and they now take no more than the others.
- **Changing the text.** A new text is laid out again, and where that was three to four times as slow as a `Label` in 0.1.8 (83 to 97 ms for these 1,000 texts), it now takes about as long, and less than a `RichTextLabel`. The addon no longer places each letter in GDScript: it works out where the lines go, and the text server hands the letters over a line at a time. On its own, a line such as "Gold 1,250" takes about 14 µs to lay out and draw again.
- **Tags.** The texts in the tables have none. A line with tags is handed over in stretches of one look, so each tag costs a little: `<color=#ffcc00>Gold</color> 1,250` takes about 35 µs, and a line with a bold and an underlined word about 60 µs ([`tests/measure.gd`](../tests/measure.gd)). 1,000 texts with one coloured word each, all changing every frame, took 47 to 54 ms of the main thread in two runs, against 110 to 117 for 0.1.8 and 46 to 47 for `RichTextLabel`.
- **Fallback fonts.** The texts in the tables have only letters of the source font. A line with letters from a fallback font, or with some that found no room on the first page of the atlas (`atlas_size`), is handed over in stretches that share a font and a page. `골드 1250`, with the Korean word from a fallback font, takes 40 to 60 µs to lay out and draw again, an Arabic word or a coloured one about the same, where 0.1.10 took 60 to 90. Each stretch starts a new draw call where the atlas page changes, as before.
- **Letter by letter.** The addon hands over the letters of a stretch one by one where the text server cannot draw it alone: one letter that belongs to two tags, as an accent coloured apart from its letter does, and Arabic, or other writing whose letters change shape or go from right to left, where one stretch has letters on several atlas pages. It remembers where the letters of a word go, so that a word it had before takes no more reading. `e<b>́</b> 1250` takes 80 to 90 µs to lay out and draw again where 0.1.11 took 105 to 135, and three Arabic words on several pages with a number 110 to 165 where it took 215 to 230. An icon from a bitmap font next to a number takes 50 to 70 µs. 0.1.11 took 600 to 750 for that and did not draw it. Handing the three words over is 9 to 15 µs of that since 0.1.13, and was 13 to 19 before. A game with much Arabic does better with the Arabic font as `source` and the Latin one in `fallbacks`: only the source font gets the page of `atlas_size`, and at the defaults that held every shape of the basic Arabic letters in Noto Sans Arabic. Letters that both fonts have then come from the Arabic one. The same hundred lines of three words then took one draw call instead of 300 and less than a third of the time. Only a few rare mixes, such as an accent with no letter under it, are read letter by letter at every change. The picture is the same.
- **Characters no font has.** Godot looks for these in the fonts of the system each time the text changes, which takes about half a millisecond a line, whatever draws them.
- **Making a text.** From making it to its first frame, a plain text takes about as long as a `Label`, and an outlined one less, because the `Label` is drawn in two passes. Before 0.1.10 a text worked out its material and outline again for every property that was set and was laid out again when it entered the tree: 1,000 plain texts took 169 to 199 ms in 0.1.9, and 283 to 362 in 0.1.8. Each number here is a single measurement, unlike the means over 120 frames in the other tables, so it moves more from run to run. In eight rounds a run and three runs of each on Compatibility, plain texts took 88 to 91 ms on average and `Label`s 100 to 110.
- **Render CPU.** On Compatibility, 1,000 outlined MSDF Texts took 8.8 ms against 41.2 ms for `Label`s, because they draw in one call rather than 2,000. Plain, MSDF Text took more than a `Label` (9.2 ms against 6.6 ms). On Forward+ and Mobile this column is many times smaller, so it does not measure the same work there, but it shows the same pattern: plain, MSDF Text takes 30 to 40 % more than a `Label`, and outlined, less than half. Do not compare this column across renderers.
- **GPU.** On the software GPU, a distance field costs more per pixel than a bitmap: plain, 1,000 MSDF Texts took 30 to 36 ms, Godot's MSDF labels 34 to 45, and `Label`s 14 to 19. Outlined, MSDF Text took 30 to 36 ms, no more than outlined `Label`s (36 to 51) and less than half of what Godot's MSDF labels took (72 to 83), because it draws outline and face in one pass and they draw two. A real GPU spends far less on this shader arithmetic, so take only the comparison between kinds from this column, and even that loosely.

## Compatibility (OpenGL 3.3)

Godot 4.8-stable (official), gl_compatibility renderer on opengl3 (llvmpipe (LLVM 20.1.2, 256 bits)), Intel(R) Xeon(R) Processor @ 2.10GHz, 4 logical cores, window (1280, 720).

**Draw calls** (the same whether the texts stand still, move or change)

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 1 | 1 | 1 | 1 |
| 200, outlined | 400 | 1 | 400 | 1 |
| 1000 | 1 | 1 | 1 | 1 |
| 1000, outlined | 2000 | 1 | 2000 | 1 |

**Frame, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 10.03 | 15.75 | 10.81 | 14.57 |
| 200, moving | 10.22 | 16.29 | 11.34 | 14.99 |
| 200, changing | 18.39 | 25.37 | 23.85 | 23.78 |
| 200, outlined, still | 26.80 | 23.32 | 25.31 | 13.66 |
| 200, outlined, moving | 27.27 | 23.75 | 26.74 | 14.45 |
| 200, outlined, changing | 35.26 | 36.10 | 35.07 | 23.20 |
| 1000, still | 23.70 | 49.93 | 29.38 | 41.93 |
| 1000, moving | 27.94 | 49.88 | 31.95 | 42.47 |
| 1000, changing | 59.98 | 88.57 | 89.85 | 85.58 |
| 1000, outlined, still | 56.47 | 87.85 | 52.85 | 41.10 |
| 1000, outlined, moving | 65.04 | 86.75 | 55.94 | 44.34 |
| 1000, outlined, changing | 99.44 | 142.22 | 121.40 | 85.44 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.15 | 0.15 | 0.14 | 0.15 |
| 200, moving | 0.54 | 0.55 | 0.91 | 0.65 |
| 200, changing | 7.31 | 7.71 | 12.11 | 8.27 |
| 200, outlined, still | 0.16 | 0.14 | 0.16 | 0.14 |
| 200, outlined, moving | 0.63 | 0.60 | 0.85 | 0.60 |
| 200, outlined, changing | 7.58 | 7.80 | 12.12 | 8.08 |
| 1000, still | 0.13 | 0.15 | 0.20 | 0.15 |
| 1000, moving | 2.03 | 1.84 | 3.68 | 2.06 |
| 1000, changing | 31.24 | 31.85 | 57.98 | 36.64 |
| 1000, outlined, still | 0.15 | 0.13 | 0.15 | 0.15 |
| 1000, outlined, moving | 2.28 | 1.99 | 3.21 | 2.06 |
| 1000, outlined, changing | 38.06 | 35.12 | 61.75 | 37.33 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 1.70 | 1.84 | 1.91 | 2.48 |
| 200, moving | 1.70 | 1.84 | 1.94 | 2.34 |
| 200, changing | 1.96 | 2.28 | 2.25 | 2.67 |
| 200, outlined, still | 13.41 | 3.12 | 12.84 | 2.10 |
| 200, outlined, moving | 13.46 | 3.27 | 13.29 | 2.14 |
| 200, outlined, changing | 13.77 | 3.80 | 9.24 | 2.53 |
| 1000, still | 6.60 | 7.47 | 10.26 | 9.21 |
| 1000, moving | 7.76 | 7.21 | 10.21 | 8.70 |
| 1000, changing | 9.12 | 9.80 | 10.51 | 11.63 |
| 1000, outlined, still | 41.20 | 13.08 | 37.94 | 8.81 |
| 1000, outlined, moving | 46.56 | 12.50 | 37.77 | 9.28 |
| 1000, outlined, changing | 35.64 | 16.72 | 35.25 | 11.38 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 5.12 | 10.78 | 5.55 | 9.35 |
| 200, moving | 4.99 | 10.87 | 5.44 | 9.29 |
| 200, changing | 6.12 | 12.37 | 6.49 | 10.45 |
| 200, outlined, still | 20.68 | 18.22 | 19.58 | 8.60 |
| 200, outlined, moving | 20.79 | 18.33 | 20.14 | 9.01 |
| 200, outlined, changing | 21.92 | 23.14 | 17.21 | 10.38 |
| 1000, still | 18.58 | 44.58 | 22.94 | 36.29 |
| 1000, moving | 20.71 | 42.99 | 22.26 | 35.37 |
| 1000, changing | 23.67 | 51.31 | 26.35 | 43.39 |
| 1000, outlined, still | 50.77 | 82.62 | 47.15 | 35.94 |
| 1000, outlined, moving | 56.70 | 79.66 | 47.34 | 37.14 |
| 1000, outlined, changing | 55.47 | 101.56 | 53.94 | 43.20 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 38.2 | 41.9 | 40.2 | 39.6 |
| 200, outlined | 64.3 | 38.5 | 57.1 | 32.8 |
| 1000 | 139.1 | 158.6 | 140.3 | 105.6 |
| 1000, outlined | 208.0 | 209.6 | 222.1 | 91.6 |

## Forward+ (Vulkan)

Godot 4.8-stable (official), forward_plus renderer on vulkan (llvmpipe (LLVM 20.1.2, 256 bits)), Intel(R) Xeon(R) Processor @ 2.10GHz, 4 logical cores, window (1280, 720).

**Draw calls** (the same whether the texts stand still, move or change)

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 1 | 1 | 1 | 1 |
| 200, outlined | 400 | 400 | 400 | 1 |
| 1000 | 1 | 1 | 1 | 1 |
| 1000, outlined | 2000 | 2000 | 2000 | 1 |

**Frame, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 12.35 | 16.03 | 11.89 | 16.24 |
| 200, moving | 12.90 | 17.19 | 13.21 | 17.71 |
| 200, changing | 19.19 | 23.29 | 23.55 | 24.00 |
| 200, outlined, still | 23.75 | 28.32 | 22.71 | 16.94 |
| 200, outlined, moving | 23.71 | 33.05 | 24.19 | 16.66 |
| 200, outlined, changing | 31.18 | 39.36 | 38.03 | 25.09 |
| 1000, still | 24.31 | 44.01 | 24.77 | 42.15 |
| 1000, moving | 25.87 | 47.57 | 27.08 | 45.14 |
| 1000, changing | 59.66 | 81.42 | 86.82 | 86.01 |
| 1000, outlined, still | 49.12 | 83.94 | 50.00 | 39.15 |
| 1000, outlined, moving | 49.43 | 85.67 | 52.77 | 40.48 |
| 1000, outlined, changing | 88.68 | 130.40 | 124.42 | 78.91 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.16 | 0.15 | 0.15 | 0.16 |
| 200, moving | 0.57 | 0.57 | 0.93 | 0.71 |
| 200, changing | 6.86 | 6.68 | 10.88 | 7.51 |
| 200, outlined, still | 0.19 | 0.18 | 0.16 | 0.19 |
| 200, outlined, moving | 0.60 | 0.67 | 0.88 | 0.64 |
| 200, outlined, changing | 7.74 | 7.38 | 12.13 | 8.09 |
| 1000, still | 0.18 | 0.18 | 0.17 | 0.18 |
| 1000, moving | 2.00 | 2.02 | 3.29 | 2.45 |
| 1000, changing | 33.12 | 31.50 | 59.06 | 38.09 |
| 1000, outlined, still | 0.17 | 0.18 | 0.17 | 0.18 |
| 1000, outlined, moving | 1.95 | 2.04 | 3.35 | 2.10 |
| 1000, outlined, changing | 33.32 | 34.35 | 66.16 | 34.73 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.34 | 0.33 | 0.40 | 0.40 |
| 200, moving | 0.31 | 0.31 | 0.42 | 0.42 |
| 200, changing | 0.32 | 0.30 | 0.38 | 0.33 |
| 200, outlined, still | 0.57 | 0.49 | 0.65 | 0.36 |
| 200, outlined, moving | 0.54 | 0.54 | 0.66 | 0.32 |
| 200, outlined, changing | 0.53 | 0.51 | 0.63 | 0.33 |
| 1000, still | 1.21 | 1.20 | 1.58 | 1.58 |
| 1000, moving | 1.18 | 1.23 | 1.65 | 1.60 |
| 1000, changing | 1.25 | 1.29 | 1.86 | 1.40 |
| 1000, outlined, still | 2.26 | 2.13 | 2.79 | 0.98 |
| 1000, outlined, moving | 2.17 | 2.10 | 2.70 | 1.02 |
| 1000, outlined, changing | 2.24 | 2.24 | 2.96 | 1.18 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.89 | 7.88 | 3.67 | 7.46 |
| 200, moving | 3.91 | 8.44 | 3.79 | 7.93 |
| 200, changing | 4.13 | 8.39 | 4.33 | 8.19 |
| 200, outlined, still | 13.89 | 19.15 | 13.37 | 7.75 |
| 200, outlined, moving | 13.80 | 22.73 | 13.66 | 7.44 |
| 200, outlined, changing | 14.21 | 22.90 | 16.30 | 8.54 |
| 1000, still | 14.84 | 34.48 | 14.90 | 32.10 |
| 1000, moving | 14.54 | 36.08 | 13.98 | 32.78 |
| 1000, changing | 17.27 | 40.58 | 17.73 | 38.06 |
| 1000, outlined, still | 36.16 | 71.97 | 36.35 | 29.92 |
| 1000, outlined, moving | 35.33 | 71.51 | 36.04 | 29.58 |
| 1000, outlined, changing | 42.24 | 82.62 | 41.93 | 34.91 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 36.7 | 28.7 | 33.3 | 32.2 |
| 200, outlined | 67.4 | 52.6 | 53.9 | 29.0 |
| 1000 | 136.3 | 136.1 | 159.4 | 128.4 |
| 1000, outlined | 195.6 | 175.1 | 197.7 | 103.3 |

## Mobile (Vulkan)

Godot 4.8-stable (official), mobile renderer on vulkan (llvmpipe (LLVM 20.1.2, 256 bits)), Intel(R) Xeon(R) Processor @ 2.10GHz, 4 logical cores, window (1280, 720).

**Draw calls** (the same whether the texts stand still, move or change)

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 1 | 1 | 1 | 1 |
| 200, outlined | 400 | 400 | 400 | 1 |
| 1000 | 1 | 1 | 1 | 1 |
| 1000, outlined | 2000 | 2000 | 2000 | 1 |

**Frame, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 11.68 | 16.52 | 12.36 | 15.57 |
| 200, moving | 12.13 | 17.12 | 13.29 | 16.10 |
| 200, changing | 18.27 | 23.68 | 24.22 | 25.77 |
| 200, outlined, still | 23.33 | 29.19 | 23.50 | 15.65 |
| 200, outlined, moving | 24.14 | 32.66 | 24.40 | 16.88 |
| 200, outlined, changing | 31.57 | 42.04 | 38.06 | 24.78 |
| 1000, still | 23.56 | 46.42 | 23.33 | 39.77 |
| 1000, moving | 26.12 | 47.45 | 27.80 | 46.03 |
| 1000, changing | 60.21 | 85.66 | 82.46 | 82.94 |
| 1000, outlined, still | 48.64 | 87.28 | 51.38 | 41.78 |
| 1000, outlined, moving | 54.33 | 88.71 | 53.77 | 45.34 |
| 1000, outlined, changing | 94.85 | 137.57 | 127.19 | 90.36 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.16 | 0.16 | 0.16 | 0.15 |
| 200, moving | 0.55 | 0.57 | 0.91 | 0.63 |
| 200, changing | 6.58 | 6.73 | 11.45 | 8.62 |
| 200, outlined, still | 0.18 | 0.17 | 0.19 | 0.15 |
| 200, outlined, moving | 0.65 | 0.62 | 0.94 | 0.63 |
| 200, outlined, changing | 7.80 | 7.82 | 12.75 | 7.79 |
| 1000, still | 0.19 | 0.19 | 0.16 | 0.17 |
| 1000, moving | 2.03 | 2.00 | 3.52 | 2.43 |
| 1000, changing | 32.78 | 34.23 | 55.74 | 36.42 |
| 1000, outlined, still | 0.17 | 0.16 | 0.18 | 0.20 |
| 1000, outlined, moving | 1.87 | 2.15 | 3.53 | 2.37 |
| 1000, outlined, changing | 36.16 | 37.33 | 67.29 | 40.03 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.32 | 0.33 | 0.39 | 0.39 |
| 200, moving | 0.34 | 0.32 | 0.41 | 0.39 |
| 200, changing | 0.31 | 0.30 | 0.41 | 0.36 |
| 200, outlined, still | 0.57 | 0.52 | 0.68 | 0.36 |
| 200, outlined, moving | 0.58 | 0.55 | 0.70 | 0.34 |
| 200, outlined, changing | 0.55 | 0.55 | 0.72 | 0.32 |
| 1000, still | 1.11 | 1.20 | 1.62 | 1.58 |
| 1000, moving | 1.21 | 1.18 | 1.68 | 1.65 |
| 1000, changing | 1.33 | 1.36 | 1.85 | 1.37 |
| 1000, outlined, still | 2.24 | 2.21 | 2.75 | 1.10 |
| 1000, outlined, moving | 2.08 | 2.18 | 2.83 | 1.11 |
| 1000, outlined, changing | 2.35 | 2.43 | 2.97 | 1.24 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.61 | 8.03 | 3.90 | 7.20 |
| 200, moving | 3.50 | 8.28 | 3.84 | 7.23 |
| 200, changing | 3.96 | 8.58 | 4.30 | 8.61 |
| 200, outlined, still | 13.83 | 19.96 | 13.67 | 7.05 |
| 200, outlined, moving | 13.94 | 22.30 | 13.93 | 7.65 |
| 200, outlined, changing | 14.31 | 24.34 | 15.53 | 8.61 |
| 1000, still | 13.92 | 36.59 | 13.67 | 29.99 |
| 1000, moving | 14.61 | 35.93 | 14.45 | 33.27 |
| 1000, changing | 17.88 | 41.58 | 17.08 | 37.05 |
| 1000, outlined, still | 35.78 | 74.89 | 37.70 | 31.89 |
| 1000, outlined, moving | 39.83 | 73.93 | 36.56 | 32.90 |
| 1000, outlined, changing | 44.85 | 86.77 | 43.72 | 39.44 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 33.1 | 28.6 | 42.0 | 29.8 |
| 200, outlined | 62.4 | 54.9 | 49.7 | 24.3 |
| 1000 | 110.3 | 160.5 | 211.9 | 115.0 |
| 1000, outlined | 178.6 | 171.5 | 245.5 | 128.2 |
