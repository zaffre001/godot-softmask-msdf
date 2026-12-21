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

These runs were on a software GPU: Mesa llvmpipe for Compatibility and lavapipe for Forward+ and Mobile, under Xvfb, on 4 cores of a 2.1 GHz Xeon. There the GPU column is the CPU filling pixels. It is many times slower than any real GPU, and it charges a fragment shader with more arithmetic far more than a real GPU would. The frame time inherits all of that. The draw calls depend on the renderer and not on the machine. The main thread is plain CPU work and carries over to other machines roughly in proportion. Render CPU and GPU times carry over poorly. Two runs of the same nodes on this machine differed by up to 37 % in frame time, so read small differences as none. To know what holds on the hardware you ship to, run the scene there:

```bash
godot --path . --resolution 1280x720 res://tests/benchmark.tscn -- --out benchmark.md
```

## What the tables show

For 1,000 texts, as the range over the three renderers:

| | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| Draw calls, plain | 1 | 1 | 1 | 1 |
| Draw calls, outlined | 2,000 | 1 on Compatibility, 2,000 on Forward+ and Mobile | 2,000 | 1 |
| Main thread, standing still, ms | under 0.2 | under 0.2 | under 0.2 | under 0.2 |
| Main thread, moving, ms | 0.9 to 1.6 | 1.1 to 1.6 | 2.2 to 2.7 | 1.2 to 1.8 |
| Main thread, a new text every frame, ms | 21 to 27 | 20 to 27 | 31 to 48 | 22 to 30 |
| From making them to the first frame drawn, ms | 71 to 93 | 93 to 109 | 106 to 155 | 66 to 112 |
| The same, outlined, ms | 127 to 156 | 125 to 143 | 118 to 177 | 74 to 84 |

- **Draw calls.** Plain, all four batch. An outline splits a `Label` or a `RichTextLabel` into two passes, one for the outline and one for the face, so 1,000 outlined texts take 2,000 calls. Godot's MSDF labels batch with their outlines on Compatibility, and split like the others on Forward+ and Mobile, which keep the outline width in the batch. MSDF Text draws outline and face in one pass and carries the outline in an instance uniform, so it takes one call on all three.
- **Standing still and moving.** The four cost the main thread about the same. A text that does not change costs nothing on the main thread, and moving one costs about a microsecond. Before 0.1.5, every MSDF Text ran `_process` every frame for its light effect, effect or not. That cost 1,000 still texts 0.8 ms a frame, and they now take no more than the others.
- **Changing the text.** A new text is laid out again, and where that was three to four times as slow as a `Label` in 0.1.8 (83 to 97 ms for these 1,000 texts), it now takes about as long, and less than a `RichTextLabel`. The addon no longer places each letter in GDScript: it works out where the lines go, and the text server hands the letters over a line at a time. On its own, a line such as "Gold 1,250" takes about 14 µs to lay out and draw again.
- **Tags.** The texts in the tables have none. A line with tags is handed over in stretches of one look, so each tag costs a little: `<color=#ffcc00>Gold</color> 1,250` takes about 35 µs, and a line with a bold and an underlined word about 60 µs ([`tests/measure.gd`](../tests/measure.gd)). 1,000 texts with one coloured word each, all changing every frame, took 47 to 54 ms of the main thread in two runs, against 110 to 117 for 0.1.8 and 46 to 47 for `RichTextLabel`.
- **Fallback fonts.** The texts in the tables have only letters of the source font. A line with letters from a fallback font, or with some that found no room on the first page of the atlas (`atlas_size`), is handed over in stretches that share a font and a page. `골드 1250`, with the Korean word from a fallback font, takes 40 to 60 µs to lay out and draw again, an Arabic word or a coloured one about the same, where 0.1.10 took 60 to 90. Each stretch starts a new draw call where the atlas page changes, as before.
- **Letter by letter.** The addon still places each letter itself, at the old speed, in a few texts: with a fallback font that is a bitmap; with one letter that belongs to two tags, as an accent coloured apart from its letter does; and with Arabic, or other writing whose letters change shape or go from right to left, where one stretch has letters on several atlas pages. The picture is the same.
- **Characters no font has.** Godot looks for these in the fonts of the system each time the text changes, which takes about half a millisecond a line, whatever draws them.
- **Making a text.** From making it to its first frame, a plain text takes about as long as a `Label`, and an outlined one less, because the `Label` is drawn in two passes. Before 0.1.10 a text worked out its material and outline again for every property that was set and was laid out again when it entered the tree: 1,000 plain texts took 169 to 199 ms in 0.1.9, and 283 to 362 in 0.1.8. Each number here is a single measurement, unlike the means over 120 frames in the other tables, so it moves more from run to run. In eight rounds a run and three runs of each on Compatibility, plain texts took 88 to 91 ms on average and `Label`s 100 to 110.
- **Render CPU.** On Compatibility, 1,000 outlined MSDF Texts took 5.4 ms against 32.1 ms for `Label`s, because they draw in one call rather than 2,000. Plain, MSDF Text took more than a `Label` (7.3 ms against 5.2 ms). On Forward+ and Mobile this column is many times smaller, so it does not measure the same work there, but it shows the same pattern: plain, MSDF Text takes about twice what a `Label` does, and outlined, less than half. Do not compare this column across renderers.
- **GPU.** On the software GPU, a distance field costs more per pixel than a bitmap: plain, 1,000 MSDF Texts took 22 to 29 ms, Godot's MSDF labels 24 to 33, and `Label`s 9 to 16. Outlined, MSDF Text took 22 to 25 ms, less than outlined `Label`s (28 to 43) and less than half of what Godot's MSDF labels took (52 to 61), because it draws outline and face in one pass and they draw two. A real GPU spends far less on this shader arithmetic, so take only the comparison between kinds from this column, and even that loosely.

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
| 200, still | 6.44 | 9.78 | 6.82 | 8.71 |
| 200, moving | 6.73 | 10.53 | 6.59 | 8.81 |
| 200, changing | 11.00 | 14.11 | 12.95 | 13.63 |
| 200, outlined, still | 19.33 | 16.18 | 20.02 | 11.68 |
| 200, outlined, moving | 18.92 | 17.80 | 20.30 | 11.38 |
| 200, outlined, changing | 25.20 | 24.31 | 26.95 | 19.51 |
| 1000, still | 19.66 | 36.21 | 20.28 | 33.32 |
| 1000, moving | 22.66 | 34.36 | 24.07 | 36.30 |
| 1000, changing | 51.18 | 73.35 | 75.72 | 71.16 |
| 1000, outlined, still | 46.96 | 64.19 | 39.02 | 28.11 |
| 1000, outlined, moving | 45.80 | 64.34 | 41.36 | 29.49 |
| 1000, outlined, changing | 74.71 | 103.40 | 83.19 | 57.87 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.09 | 0.09 | 0.09 | 0.08 |
| 200, moving | 0.25 | 0.24 | 0.34 | 0.25 |
| 200, changing | 3.77 | 3.39 | 5.39 | 3.89 |
| 200, outlined, still | 0.11 | 0.09 | 0.12 | 0.12 |
| 200, outlined, moving | 0.35 | 0.33 | 0.54 | 0.36 |
| 200, outlined, changing | 4.67 | 4.36 | 7.89 | 6.27 |
| 1000, still | 0.11 | 0.09 | 0.11 | 0.11 |
| 1000, moving | 1.47 | 1.05 | 2.56 | 1.75 |
| 1000, changing | 25.91 | 25.01 | 47.95 | 30.29 |
| 1000, outlined, still | 0.11 | 0.11 | 0.10 | 0.09 |
| 1000, outlined, moving | 1.55 | 1.43 | 2.28 | 1.25 |
| 1000, outlined, changing | 26.72 | 24.25 | 38.42 | 23.14 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 1.01 | 1.01 | 1.12 | 1.17 |
| 200, moving | 1.03 | 1.12 | 1.00 | 1.20 |
| 200, changing | 1.11 | 1.15 | 1.21 | 1.39 |
| 200, outlined, still | 9.40 | 1.82 | 10.33 | 1.77 |
| 200, outlined, moving | 9.22 | 2.06 | 10.22 | 1.57 |
| 200, outlined, changing | 9.83 | 2.36 | 7.34 | 2.23 |
| 1000, still | 5.15 | 4.82 | 6.05 | 7.34 |
| 1000, moving | 6.04 | 4.52 | 6.56 | 7.50 |
| 1000, changing | 7.27 | 7.45 | 9.17 | 9.30 |
| 1000, outlined, still | 32.12 | 9.03 | 26.67 | 5.42 |
| 1000, outlined, moving | 30.50 | 8.85 | 27.81 | 5.39 |
| 1000, outlined, changing | 26.74 | 11.49 | 25.29 | 6.98 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.53 | 6.79 | 3.68 | 5.66 |
| 200, moving | 3.60 | 7.31 | 3.37 | 5.74 |
| 200, changing | 4.14 | 7.57 | 4.27 | 6.76 |
| 200, outlined, still | 15.06 | 12.94 | 15.94 | 7.95 |
| 200, outlined, moving | 14.74 | 14.03 | 15.94 | 7.56 |
| 200, outlined, changing | 16.44 | 16.60 | 14.54 | 9.54 |
| 1000, still | 15.95 | 32.62 | 16.20 | 29.09 |
| 1000, moving | 17.16 | 29.96 | 17.02 | 30.10 |
| 1000, changing | 21.03 | 43.25 | 23.17 | 36.30 |
| 1000, outlined, still | 42.59 | 59.95 | 34.77 | 24.53 |
| 1000, outlined, moving | 39.74 | 58.96 | 35.12 | 24.84 |
| 1000, outlined, changing | 43.71 | 75.01 | 40.46 | 31.18 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 17.8 | 22.2 | 31.1 | 16.6 |
| 200, outlined | 36.2 | 29.4 | 35.9 | 33.3 |
| 1000 | 88.8 | 109.0 | 155.2 | 75.6 |
| 1000, outlined | 156.4 | 143.2 | 147.0 | 84.4 |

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
| 200, still | 7.71 | 11.56 | 7.92 | 12.02 |
| 200, moving | 7.78 | 11.87 | 8.77 | 11.04 |
| 200, changing | 12.44 | 14.72 | 15.31 | 16.51 |
| 200, outlined, still | 15.97 | 22.58 | 17.28 | 10.80 |
| 200, outlined, moving | 16.83 | 23.62 | 16.54 | 11.06 |
| 200, outlined, changing | 21.62 | 30.07 | 24.25 | 16.13 |
| 1000, still | 16.50 | 32.29 | 17.62 | 32.46 |
| 1000, moving | 17.71 | 34.37 | 20.20 | 34.82 |
| 1000, changing | 45.05 | 61.51 | 63.10 | 65.75 |
| 1000, outlined, still | 37.54 | 60.87 | 34.34 | 28.50 |
| 1000, outlined, moving | 40.84 | 62.38 | 37.14 | 28.99 |
| 1000, outlined, changing | 69.45 | 92.93 | 82.44 | 55.08 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.09 | 0.10 | 0.12 | 0.11 |
| 200, moving | 0.23 | 0.29 | 0.39 | 0.30 |
| 200, changing | 3.75 | 3.42 | 5.98 | 4.38 |
| 200, outlined, still | 0.10 | 0.12 | 0.11 | 0.10 |
| 200, outlined, moving | 0.35 | 0.39 | 0.51 | 0.28 |
| 200, outlined, changing | 4.57 | 5.08 | 6.53 | 4.24 |
| 1000, still | 0.10 | 0.11 | 0.12 | 0.14 |
| 1000, moving | 1.14 | 1.35 | 2.17 | 1.64 |
| 1000, changing | 23.73 | 22.05 | 40.05 | 26.91 |
| 1000, outlined, still | 0.13 | 0.12 | 0.11 | 0.12 |
| 1000, outlined, moving | 1.46 | 1.37 | 2.27 | 1.22 |
| 1000, outlined, changing | 25.76 | 22.78 | 40.01 | 21.97 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.13 | 0.13 | 0.15 | 0.20 |
| 200, moving | 0.11 | 0.13 | 0.16 | 0.16 |
| 200, changing | 0.12 | 0.12 | 0.18 | 0.16 |
| 200, outlined, still | 0.29 | 0.31 | 0.41 | 0.14 |
| 200, outlined, moving | 0.29 | 0.30 | 0.38 | 0.13 |
| 200, outlined, changing | 0.27 | 0.31 | 0.34 | 0.15 |
| 1000, still | 0.58 | 0.82 | 0.91 | 1.11 |
| 1000, moving | 0.67 | 0.84 | 1.01 | 1.16 |
| 1000, changing | 0.85 | 0.89 | 1.23 | 0.95 |
| 1000, outlined, still | 1.58 | 1.52 | 1.86 | 0.61 |
| 1000, outlined, moving | 1.63 | 1.51 | 1.90 | 0.58 |
| 1000, outlined, changing | 1.68 | 1.52 | 1.94 | 0.66 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 2.62 | 6.07 | 2.64 | 5.96 |
| 200, moving | 2.52 | 6.27 | 2.87 | 5.38 |
| 200, changing | 3.15 | 6.13 | 3.48 | 6.34 |
| 200, outlined, still | 9.80 | 15.94 | 10.42 | 5.39 |
| 200, outlined, moving | 10.18 | 16.77 | 9.85 | 5.50 |
| 200, outlined, changing | 10.69 | 18.30 | 11.49 | 6.36 |
| 1000, still | 10.36 | 25.51 | 10.92 | 25.11 |
| 1000, moving | 10.23 | 26.35 | 11.19 | 25.83 |
| 1000, changing | 14.19 | 32.34 | 15.26 | 31.54 |
| 1000, outlined, still | 28.05 | 52.22 | 25.15 | 22.04 |
| 1000, outlined, moving | 29.78 | 52.45 | 25.40 | 21.68 |
| 1000, outlined, changing | 33.74 | 61.14 | 31.77 | 26.68 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 22.7 | 21.6 | 24.5 | 21.6 |
| 200, outlined | 46.9 | 34.1 | 44.0 | 19.4 |
| 1000 | 93.1 | 105.6 | 120.9 | 112.4 |
| 1000, outlined | 126.6 | 128.0 | 117.9 | 74.3 |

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
| 200, still | 7.83 | 10.83 | 7.85 | 10.66 |
| 200, moving | 8.02 | 11.00 | 7.64 | 10.15 |
| 200, changing | 11.58 | 14.49 | 13.66 | 14.88 |
| 200, outlined, still | 15.55 | 20.88 | 15.51 | 10.22 |
| 200, outlined, moving | 16.25 | 23.31 | 15.10 | 10.44 |
| 200, outlined, changing | 20.87 | 28.22 | 23.91 | 14.88 |
| 1000, still | 14.97 | 30.60 | 17.16 | 29.09 |
| 1000, moving | 15.96 | 31.71 | 20.33 | 32.15 |
| 1000, changing | 40.12 | 57.04 | 50.83 | 64.05 |
| 1000, outlined, still | 37.28 | 71.15 | 39.49 | 31.32 |
| 1000, outlined, moving | 41.27 | 70.36 | 42.99 | 34.04 |
| 1000, outlined, changing | 66.84 | 111.80 | 93.19 | 63.82 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.11 | 0.09 | 0.10 | 0.10 |
| 200, moving | 0.27 | 0.24 | 0.34 | 0.25 |
| 200, changing | 3.50 | 3.41 | 5.28 | 3.85 |
| 200, outlined, still | 0.09 | 0.10 | 0.10 | 0.09 |
| 200, outlined, moving | 0.35 | 0.38 | 0.41 | 0.28 |
| 200, outlined, changing | 4.31 | 4.30 | 6.22 | 3.87 |
| 1000, still | 0.10 | 0.10 | 0.10 | 0.11 |
| 1000, moving | 0.94 | 1.23 | 2.18 | 1.53 |
| 1000, changing | 20.86 | 20.30 | 31.42 | 25.33 |
| 1000, outlined, still | 0.13 | 0.13 | 0.12 | 0.13 |
| 1000, outlined, moving | 1.56 | 1.61 | 2.73 | 1.62 |
| 1000, outlined, changing | 24.30 | 26.93 | 44.66 | 26.20 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.12 | 0.12 | 0.15 | 0.15 |
| 200, moving | 0.12 | 0.13 | 0.14 | 0.14 |
| 200, changing | 0.12 | 0.13 | 0.16 | 0.14 |
| 200, outlined, still | 0.27 | 0.28 | 0.34 | 0.13 |
| 200, outlined, moving | 0.28 | 0.31 | 0.30 | 0.13 |
| 200, outlined, changing | 0.28 | 0.28 | 0.35 | 0.13 |
| 1000, still | 0.46 | 0.73 | 0.86 | 1.01 |
| 1000, moving | 0.49 | 0.76 | 1.04 | 1.11 |
| 1000, changing | 0.74 | 0.83 | 1.07 | 0.95 |
| 1000, outlined, still | 1.66 | 1.74 | 2.08 | 0.74 |
| 1000, outlined, moving | 1.69 | 1.71 | 2.21 | 0.80 |
| 1000, outlined, changing | 1.60 | 1.73 | 2.18 | 0.87 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 2.60 | 5.69 | 2.58 | 5.21 |
| 200, moving | 2.56 | 5.60 | 2.47 | 4.90 |
| 200, changing | 2.88 | 5.85 | 3.04 | 5.77 |
| 200, outlined, still | 9.47 | 14.78 | 9.36 | 4.98 |
| 200, outlined, moving | 9.74 | 16.52 | 9.00 | 5.00 |
| 200, outlined, changing | 10.34 | 17.59 | 11.32 | 5.80 |
| 1000, still | 9.37 | 24.11 | 10.55 | 22.38 |
| 1000, moving | 9.43 | 24.24 | 11.20 | 23.57 |
| 1000, changing | 12.74 | 29.97 | 12.55 | 31.22 |
| 1000, outlined, still | 27.76 | 61.26 | 29.04 | 24.31 |
| 1000, outlined, moving | 29.79 | 59.50 | 29.71 | 25.20 |
| 1000, outlined, changing | 32.86 | 74.37 | 36.92 | 30.27 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 20.5 | 21.4 | 25.7 | 19.8 |
| 200, outlined | 43.2 | 36.2 | 37.6 | 20.3 |
| 1000 | 70.6 | 92.6 | 105.5 | 66.1 |
| 1000, outlined | 151.7 | 124.7 | 177.0 | 84.2 |
