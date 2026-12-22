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

These runs were on a software GPU: Mesa llvmpipe for Compatibility and lavapipe for Forward+ and Mobile, under Xvfb, on 4 cores of a 2.1 GHz Xeon. There the GPU column is the CPU filling pixels. It is many times slower than any real GPU, and it charges a fragment shader with more arithmetic far more than a real GPU would. The frame time inherits all of that. The draw calls depend on the renderer and not on the machine. The main thread is plain CPU work and carries over to other machines roughly in proportion. Render CPU and GPU times carry over poorly. Two runs of the same nodes on this machine differed by up to 37 % in frame time, so read small differences as none. The tables are from 0.1.12. The machine was slower that day than when 0.1.11 was measured, for all four ways: 1,000 `Label`s that got a new text took 29 to 36 ms a frame, and had taken 21 to 27. Run in turn on Compatibility, three times each, 0.1.11 and 0.1.12 took as long as each other. The times for single lines below are from faster hours. To know what holds on the hardware you ship to, run the scene there:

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
| Main thread, moving, ms | 1.8 to 2.0 | 1.8 to 2.0 | 3.0 to 3.3 | 2.0 to 2.2 |
| Main thread, a new text every frame, ms | 29 to 36 | 31 to 34 | 54 to 61 | 33 to 39 |
| From making them to the first frame drawn, ms | 100 to 129 | 116 to 146 | 139 to 183 | 99 to 108 |
| The same, outlined, ms | 139 to 184 | 152 to 237 | 172 to 244 | 98 to 122 |

- **Draw calls.** Plain, all four batch. An outline splits a `Label` or a `RichTextLabel` into two passes, one for the outline and one for the face, so 1,000 outlined texts take 2,000 calls. Godot's MSDF labels batch with their outlines on Compatibility, and split like the others on Forward+ and Mobile, which keep the outline width in the batch. MSDF Text draws outline and face in one pass and carries the outline in an instance uniform, so it takes one call on all three.
- **Standing still and moving.** The four cost the main thread about the same. A text that does not change costs nothing on the main thread, and moving one costs about two microseconds. Before 0.1.5, every MSDF Text ran `_process` every frame for its light effect, effect or not. That cost 1,000 still texts 0.8 ms a frame, and they now take no more than the others.
- **Changing the text.** A new text is laid out again, and where that was three to four times as slow as a `Label` in 0.1.8 (83 to 97 ms for these 1,000 texts), it now takes about as long, and less than a `RichTextLabel`. The addon no longer places each letter in GDScript: it works out where the lines go, and the text server hands the letters over a line at a time. On its own, a line such as "Gold 1,250" takes about 14 µs to lay out and draw again.
- **Tags.** The texts in the tables have none. A line with tags is handed over in stretches of one look, so each tag costs a little: `<color=#ffcc00>Gold</color> 1,250` takes about 35 µs, and a line with a bold and an underlined word about 60 µs ([`tests/measure.gd`](../tests/measure.gd)). 1,000 texts with one coloured word each, all changing every frame, took 47 to 54 ms of the main thread in two runs, against 110 to 117 for 0.1.8 and 46 to 47 for `RichTextLabel`.
- **Fallback fonts.** The texts in the tables have only letters of the source font. A line with letters from a fallback font, or with some that found no room on the first page of the atlas (`atlas_size`), is handed over in stretches that share a font and a page. `골드 1250`, with the Korean word from a fallback font, takes 40 to 60 µs to lay out and draw again, an Arabic word or a coloured one about the same, where 0.1.10 took 60 to 90. Each stretch starts a new draw call where the atlas page changes, as before.
- **Letter by letter.** The addon hands over the letters of a stretch one by one where the text server cannot draw it alone: one letter that belongs to two tags, as an accent coloured apart from its letter does, and Arabic, or other writing whose letters change shape or go from right to left, where one stretch has letters on several atlas pages. It remembers where the letters of a word go, so that a word it had before takes no more reading. `e<b>́</b> 1250` takes 80 to 90 µs to lay out and draw again where 0.1.11 took 105 to 135, and three Arabic words on several pages with a number 110 to 165 where it took 215 to 230. An icon from a bitmap font next to a number takes 50 to 70 µs. 0.1.11 took 600 to 750 for that and did not draw it. Only a few rare mixes, such as an accent with no letter under it, are read letter by letter at every change. The picture is the same.
- **Characters no font has.** Godot looks for these in the fonts of the system each time the text changes, which takes about half a millisecond a line, whatever draws them.
- **Making a text.** From making it to its first frame, a plain text takes about as long as a `Label`, and an outlined one less, because the `Label` is drawn in two passes. Before 0.1.10 a text worked out its material and outline again for every property that was set and was laid out again when it entered the tree: 1,000 plain texts took 169 to 199 ms in 0.1.9, and 283 to 362 in 0.1.8. Each number here is a single measurement, unlike the means over 120 frames in the other tables, so it moves more from run to run. In eight rounds a run and three runs of each on Compatibility, plain texts took 88 to 91 ms on average and `Label`s 100 to 110.
- **Render CPU.** On Compatibility, 1,000 outlined MSDF Texts took 8.3 ms against 40.8 ms for `Label`s, because they draw in one call rather than 2,000. Plain, MSDF Text took more than a `Label` (9.0 ms against 6.6 ms). On Forward+ and Mobile this column is many times smaller, so it does not measure the same work there, but it shows the same pattern: plain, MSDF Text takes about a third more than a `Label`, and outlined, less than half. Do not compare this column across renderers.
- **GPU.** On the software GPU, a distance field costs more per pixel than a bitmap: plain, 1,000 MSDF Texts took 31 to 35 ms, Godot's MSDF labels 33 to 44, and `Label`s 14 to 18. Outlined, MSDF Text took 29 to 34 ms, less than outlined `Label`s (38 to 50) and less than half of what Godot's MSDF labels took (73 to 85), because it draws outline and face in one pass and they draw two. A real GPU spends far less on this shader arithmetic, so take only the comparison between kinds from this column, and even that loosely.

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
| 200, still | 10.02 | 15.61 | 10.38 | 13.96 |
| 200, moving | 10.45 | 15.82 | 10.63 | 15.45 |
| 200, changing | 17.34 | 24.25 | 22.59 | 22.42 |
| 200, outlined, still | 25.61 | 24.64 | 25.48 | 13.67 |
| 200, outlined, moving | 26.62 | 24.54 | 25.62 | 14.86 |
| 200, outlined, changing | 35.30 | 36.86 | 34.94 | 23.24 |
| 1000, still | 23.76 | 49.15 | 27.26 | 40.63 |
| 1000, moving | 24.60 | 49.31 | 28.27 | 40.10 |
| 1000, changing | 60.13 | 89.69 | 84.92 | 82.24 |
| 1000, outlined, still | 55.71 | 89.67 | 57.35 | 39.63 |
| 1000, outlined, moving | 59.46 | 87.73 | 60.01 | 44.19 |
| 1000, outlined, changing | 96.03 | 138.81 | 118.40 | 80.59 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.13 | 0.15 | 0.14 | 0.14 |
| 200, moving | 0.53 | 0.51 | 0.80 | 0.65 |
| 200, changing | 6.60 | 7.30 | 11.22 | 7.62 |
| 200, outlined, still | 0.15 | 0.15 | 0.14 | 0.14 |
| 200, outlined, moving | 0.58 | 0.59 | 0.79 | 0.58 |
| 200, outlined, changing | 7.83 | 7.90 | 11.65 | 7.92 |
| 1000, still | 0.15 | 0.14 | 0.16 | 0.15 |
| 1000, moving | 1.85 | 1.78 | 3.20 | 1.98 |
| 1000, changing | 30.46 | 31.57 | 54.20 | 34.60 |
| 1000, outlined, still | 0.14 | 0.14 | 0.18 | 0.15 |
| 1000, outlined, moving | 1.97 | 1.84 | 3.20 | 2.03 |
| 1000, outlined, changing | 34.34 | 33.65 | 59.23 | 33.70 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 1.67 | 1.83 | 1.93 | 2.23 |
| 200, moving | 1.69 | 1.77 | 1.74 | 2.35 |
| 200, changing | 1.91 | 2.20 | 2.13 | 2.54 |
| 200, outlined, still | 12.85 | 3.26 | 13.20 | 2.16 |
| 200, outlined, moving | 13.05 | 3.26 | 12.99 | 2.25 |
| 200, outlined, changing | 13.71 | 3.94 | 9.32 | 2.49 |
| 1000, still | 6.56 | 7.39 | 8.35 | 9.02 |
| 1000, moving | 6.64 | 7.03 | 7.87 | 8.13 |
| 1000, changing | 9.35 | 9.89 | 9.94 | 10.66 |
| 1000, outlined, still | 40.83 | 13.71 | 41.82 | 8.25 |
| 1000, outlined, moving | 42.30 | 12.73 | 42.39 | 8.44 |
| 1000, outlined, changing | 37.90 | 16.56 | 34.90 | 10.30 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 5.30 | 10.56 | 5.60 | 8.84 |
| 200, moving | 5.17 | 10.48 | 5.15 | 9.49 |
| 200, changing | 5.89 | 11.93 | 6.33 | 10.07 |
| 200, outlined, still | 19.86 | 19.25 | 20.17 | 8.96 |
| 200, outlined, moving | 20.13 | 18.75 | 19.52 | 9.47 |
| 200, outlined, changing | 21.84 | 23.71 | 17.69 | 10.20 |
| 1000, still | 18.41 | 43.92 | 21.42 | 35.20 |
| 1000, moving | 17.63 | 42.33 | 20.01 | 33.25 |
| 1000, changing | 24.59 | 53.07 | 25.24 | 42.32 |
| 1000, outlined, still | 50.28 | 85.27 | 51.62 | 34.39 |
| 1000, outlined, moving | 51.94 | 80.43 | 51.66 | 36.75 |
| 1000, outlined, changing | 56.28 | 100.46 | 53.49 | 41.85 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 35.3 | 40.9 | 48.0 | 34.0 |
| 200, outlined | 61.2 | 47.8 | 60.9 | 25.6 |
| 1000 | 129.1 | 115.6 | 138.8 | 98.8 |
| 1000, outlined | 139.0 | 237.0 | 172.4 | 121.7 |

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
| 200, still | 9.71 | 15.08 | 11.99 | 15.60 |
| 200, moving | 10.73 | 15.74 | 12.05 | 16.15 |
| 200, changing | 18.27 | 24.47 | 22.90 | 24.05 |
| 200, outlined, still | 21.41 | 26.96 | 22.36 | 16.17 |
| 200, outlined, moving | 22.79 | 32.48 | 23.41 | 16.02 |
| 200, outlined, changing | 29.93 | 39.24 | 34.83 | 23.16 |
| 1000, still | 23.42 | 42.19 | 24.58 | 40.21 |
| 1000, moving | 24.48 | 47.79 | 26.06 | 43.37 |
| 1000, changing | 54.18 | 80.31 | 80.48 | 87.18 |
| 1000, outlined, still | 50.04 | 88.82 | 51.50 | 41.20 |
| 1000, outlined, moving | 51.55 | 85.67 | 51.63 | 45.85 |
| 1000, outlined, changing | 87.54 | 135.22 | 111.19 | 81.48 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.12 | 0.17 | 0.16 | 0.18 |
| 200, moving | 0.53 | 0.50 | 0.78 | 0.61 |
| 200, changing | 6.16 | 7.13 | 10.45 | 7.56 |
| 200, outlined, still | 0.16 | 0.15 | 0.16 | 0.20 |
| 200, outlined, moving | 0.54 | 0.60 | 0.82 | 0.64 |
| 200, outlined, changing | 7.00 | 7.09 | 10.52 | 7.14 |
| 1000, still | 0.18 | 0.17 | 0.17 | 0.17 |
| 1000, moving | 1.82 | 1.93 | 2.99 | 2.11 |
| 1000, changing | 28.50 | 31.18 | 54.07 | 38.54 |
| 1000, outlined, still | 0.15 | 0.19 | 0.19 | 0.19 |
| 1000, outlined, moving | 1.89 | 1.96 | 3.08 | 2.12 |
| 1000, outlined, changing | 32.55 | 33.69 | 56.03 | 35.70 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.25 | 0.30 | 0.38 | 0.36 |
| 200, moving | 0.25 | 0.29 | 0.36 | 0.36 |
| 200, changing | 0.27 | 0.31 | 0.35 | 0.31 |
| 200, outlined, still | 0.50 | 0.45 | 0.62 | 0.32 |
| 200, outlined, moving | 0.49 | 0.51 | 0.61 | 0.31 |
| 200, outlined, changing | 0.48 | 0.49 | 0.57 | 0.29 |
| 1000, still | 1.11 | 1.14 | 1.52 | 1.46 |
| 1000, moving | 1.08 | 1.13 | 1.49 | 1.48 |
| 1000, changing | 1.15 | 1.20 | 1.70 | 1.43 |
| 1000, outlined, still | 2.08 | 2.18 | 2.70 | 0.98 |
| 1000, outlined, moving | 2.10 | 2.02 | 2.56 | 1.00 |
| 1000, outlined, changing | 2.18 | 2.23 | 2.58 | 1.35 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.02 | 7.32 | 3.67 | 6.97 |
| 200, moving | 3.17 | 7.53 | 3.55 | 7.34 |
| 200, changing | 4.12 | 8.76 | 4.27 | 8.34 |
| 200, outlined, still | 12.54 | 18.53 | 13.20 | 7.55 |
| 200, outlined, moving | 13.49 | 22.17 | 13.44 | 7.22 |
| 200, outlined, changing | 13.93 | 23.17 | 14.90 | 8.07 |
| 1000, still | 13.98 | 32.99 | 14.72 | 30.60 |
| 1000, moving | 13.64 | 35.79 | 13.71 | 31.45 |
| 1000, changing | 16.79 | 39.88 | 16.66 | 38.76 |
| 1000, outlined, still | 37.81 | 76.18 | 37.66 | 31.42 |
| 1000, outlined, moving | 37.11 | 72.07 | 35.17 | 33.87 |
| 1000, outlined, changing | 42.06 | 88.07 | 40.97 | 36.24 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 26.4 | 26.9 | 51.3 | 24.1 |
| 200, outlined | 51.1 | 51.0 | 57.8 | 25.8 |
| 1000 | 100.1 | 129.2 | 182.8 | 101.9 |
| 1000, outlined | 183.9 | 178.8 | 244.0 | 97.9 |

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
| 200, still | 11.41 | 16.73 | 11.17 | 17.24 |
| 200, moving | 12.02 | 17.32 | 12.69 | 16.55 |
| 200, changing | 19.64 | 24.74 | 24.55 | 24.53 |
| 200, outlined, still | 23.42 | 31.32 | 24.19 | 15.72 |
| 200, outlined, moving | 25.28 | 33.54 | 24.19 | 16.90 |
| 200, outlined, changing | 32.48 | 41.18 | 37.53 | 24.97 |
| 1000, still | 25.35 | 46.70 | 25.64 | 44.71 |
| 1000, moving | 26.34 | 47.74 | 27.41 | 45.43 |
| 1000, changing | 58.10 | 82.79 | 82.01 | 79.74 |
| 1000, outlined, still | 52.35 | 85.76 | 49.12 | 38.18 |
| 1000, outlined, moving | 51.75 | 88.20 | 52.17 | 42.21 |
| 1000, outlined, changing | 91.89 | 132.35 | 117.07 | 79.14 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.14 | 0.16 | 0.14 | 0.24 |
| 200, moving | 0.54 | 0.58 | 0.84 | 0.63 |
| 200, changing | 7.09 | 7.07 | 11.20 | 7.63 |
| 200, outlined, still | 0.17 | 0.18 | 0.18 | 0.15 |
| 200, outlined, moving | 0.65 | 0.62 | 0.86 | 0.61 |
| 200, outlined, changing | 7.63 | 7.56 | 12.07 | 7.66 |
| 1000, still | 0.19 | 0.18 | 0.19 | 0.20 |
| 1000, moving | 1.95 | 1.91 | 3.32 | 2.15 |
| 1000, changing | 31.82 | 31.42 | 54.14 | 33.07 |
| 1000, outlined, still | 0.18 | 0.19 | 0.18 | 0.16 |
| 1000, outlined, moving | 1.95 | 2.04 | 3.11 | 2.05 |
| 1000, outlined, changing | 35.61 | 34.04 | 60.51 | 33.91 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.30 | 0.32 | 0.38 | 0.40 |
| 200, moving | 0.31 | 0.32 | 0.39 | 0.38 |
| 200, changing | 0.32 | 0.32 | 0.40 | 0.35 |
| 200, outlined, still | 0.58 | 0.52 | 0.65 | 0.32 |
| 200, outlined, moving | 0.55 | 0.53 | 0.63 | 0.33 |
| 200, outlined, changing | 0.55 | 0.53 | 0.64 | 0.32 |
| 1000, still | 1.26 | 1.20 | 1.59 | 1.57 |
| 1000, moving | 1.16 | 1.18 | 1.54 | 1.53 |
| 1000, changing | 1.21 | 1.25 | 1.75 | 1.27 |
| 1000, outlined, still | 2.28 | 2.23 | 2.58 | 0.93 |
| 1000, outlined, moving | 2.16 | 2.10 | 2.62 | 1.02 |
| 1000, outlined, changing | 2.27 | 2.14 | 2.74 | 1.13 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.58 | 8.40 | 3.46 | 7.93 |
| 200, moving | 3.63 | 8.49 | 3.57 | 7.62 |
| 200, changing | 4.19 | 9.09 | 4.50 | 8.49 |
| 200, outlined, still | 13.82 | 21.61 | 14.29 | 7.39 |
| 200, outlined, moving | 14.67 | 23.05 | 13.73 | 7.84 |
| 200, outlined, changing | 15.23 | 23.99 | 15.88 | 8.93 |
| 1000, still | 15.23 | 37.31 | 15.26 | 34.21 |
| 1000, moving | 14.63 | 36.60 | 14.12 | 33.44 |
| 1000, changing | 17.04 | 41.81 | 17.82 | 37.33 |
| 1000, outlined, still | 39.30 | 72.97 | 36.00 | 29.35 |
| 1000, outlined, moving | 36.72 | 73.71 | 35.64 | 30.96 |
| 1000, outlined, changing | 42.87 | 85.65 | 41.68 | 36.01 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 33.4 | 32.5 | 38.4 | 28.5 |
| 200, outlined | 66.1 | 55.6 | 57.7 | 31.7 |
| 1000 | 119.6 | 146.1 | 154.5 | 107.9 |
| 1000, outlined | 164.3 | 152.3 | 212.2 | 105.4 |
