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
| Main thread, moving, ms | 1.5 | 1.4 to 1.6 | 2.4 to 2.9 | 1.5 to 1.8 |
| Main thread, a new text every frame, ms | 24 to 27 | 22 to 28 | 37 to 47 | 24 to 29 |
| From making them to the first frame drawn, ms | 86 to 126 | 106 to 138 | 109 to 188 | 74 to 117 |
| The same, outlined, ms | 122 to 139 | 129 to 167 | 134 to 156 | 69 to 95 |

- **Draw calls.** Plain, all four batch. An outline splits a `Label` or a `RichTextLabel` into two passes, one for the outline and one for the face, so 1,000 outlined texts take 2,000 calls. Godot's MSDF labels batch with their outlines on Compatibility, and split like the others on Forward+ and Mobile, which keep the outline width in the batch. MSDF Text draws outline and face in one pass and carries the outline in an instance uniform, so it takes one call on all three.
- **Standing still and moving.** The four cost the main thread about the same. A text that does not change costs nothing on the main thread, and moving one costs about a microsecond. Before 0.1.5, every MSDF Text ran `_process` every frame for its light effect, effect or not. That cost 1,000 still texts 0.8 ms a frame, and they now take no more than the others.
- **Changing the text.** A new text is laid out again, and where that was three to four times as slow as a `Label` in 0.1.8 (83 to 97 ms for these 1,000 texts), it now takes about as long, and less than a `RichTextLabel`. The addon no longer places each letter in GDScript: it works out where the lines go, and the text server hands the letters over a line at a time. On its own, a line such as "Gold 1,250" takes about 14 µs to lay out and draw again.
- **Tags.** The texts in the tables have none. A line with tags is handed over in stretches of one look, so each tag costs a little: `<color=#ffcc00>Gold</color> 1,250` takes about 35 µs, and a line with a bold and an underlined word about 60 µs ([`tests/measure.gd`](../tests/measure.gd)). 1,000 texts with one coloured word each, all changing every frame, took 47 to 54 ms of the main thread in two runs, against 110 to 117 for 0.1.8 and 46 to 47 for `RichTextLabel`.
- **The slow way.** The addon still places each letter itself, at 60 to 90 µs for such a line, where a text has a character that comes from a fallback font, that no font has, or that found no room on the first page of the atlas (`atlas_size`), and where one letter belongs to two tags, as an accent coloured apart from its letter does. The picture is the same.
- **Making a text.** From making it to its first frame, a plain text takes about as long as a `Label`, and an outlined one less, because the `Label` is drawn in two passes. Before 0.1.10 a text worked out its material and outline again for every property that was set and was laid out again when it entered the tree: 1,000 plain texts took 169 to 199 ms in 0.1.9, and 283 to 362 in 0.1.8. Each number here is a single measurement, unlike the means over 120 frames in the other tables, so it moves more from run to run. In eight rounds a run and three runs of each on Compatibility, plain texts took 88 to 91 ms on average and `Label`s 100 to 110.
- **Render CPU.** On Compatibility, 1,000 outlined MSDF Texts took 6.2 ms against 35.4 ms for `Label`s, because they draw in one call rather than 2,000. Plain, MSDF Text took more than a `Label` (6.9 ms against 5.2 ms). On Forward+ and Mobile this column is many times smaller, so it does not measure the same work there, but it shows the same pattern: plain, MSDF Text takes about one and a half times what a `Label` does, and outlined, less than half. Do not compare this column across renderers.
- **GPU.** On the software GPU, a distance field costs more per pixel than a bitmap: plain, 1,000 MSDF Texts took 24 to 29 ms, Godot's MSDF labels 25 to 31, and `Label`s 12 to 16. Outlined, MSDF Text took 24 to 27 ms, no more than outlined `Label`s (26 to 45) and less than half of what Godot's MSDF labels took (54 to 70), because it draws outline and face in one pass and they draw two. A real GPU spends far less on this shader arithmetic, so take only the comparison between kinds from this column, and even that loosely.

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
| 200, still | 7.31 | 11.74 | 7.91 | 10.62 |
| 200, moving | 7.84 | 12.14 | 8.18 | 11.28 |
| 200, changing | 12.05 | 18.55 | 15.18 | 17.31 |
| 200, outlined, still | 21.17 | 19.19 | 21.11 | 9.84 |
| 200, outlined, moving | 20.58 | 18.96 | 20.90 | 10.98 |
| 200, outlined, changing | 29.08 | 26.85 | 24.08 | 16.17 |
| 1000, still | 19.81 | 35.13 | 25.52 | 33.17 |
| 1000, moving | 22.08 | 45.55 | 26.35 | 36.60 |
| 1000, changing | 47.07 | 80.37 | 74.02 | 67.41 |
| 1000, outlined, still | 48.77 | 75.03 | 43.38 | 31.41 |
| 1000, outlined, moving | 50.68 | 81.59 | 45.10 | 37.09 |
| 1000, outlined, changing | 81.46 | 116.08 | 95.70 | 71.56 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.11 | 0.09 | 0.13 | 0.10 |
| 200, moving | 0.29 | 0.31 | 0.45 | 0.39 |
| 200, changing | 4.30 | 4.74 | 6.85 | 5.25 |
| 200, outlined, still | 0.12 | 0.10 | 0.12 | 0.10 |
| 200, outlined, moving | 0.40 | 0.35 | 0.57 | 0.36 |
| 200, outlined, changing | 5.87 | 5.08 | 6.78 | 4.78 |
| 1000, still | 0.11 | 0.10 | 0.14 | 0.12 |
| 1000, moving | 1.50 | 1.62 | 2.73 | 1.78 |
| 1000, changing | 23.54 | 27.81 | 47.05 | 27.95 |
| 1000, outlined, still | 0.13 | 0.11 | 0.11 | 0.11 |
| 1000, outlined, moving | 1.67 | 1.66 | 2.38 | 1.67 |
| 1000, outlined, changing | 29.40 | 26.55 | 46.04 | 30.01 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 1.21 | 1.42 | 1.42 | 1.58 |
| 200, moving | 1.21 | 1.31 | 1.46 | 1.66 |
| 200, changing | 1.33 | 1.58 | 1.57 | 1.95 |
| 200, outlined, still | 10.79 | 2.33 | 10.64 | 1.39 |
| 200, outlined, moving | 10.34 | 2.23 | 10.57 | 1.61 |
| 200, outlined, changing | 11.49 | 2.61 | 6.79 | 1.73 |
| 1000, still | 5.23 | 4.86 | 8.92 | 6.86 |
| 1000, moving | 5.82 | 6.36 | 8.20 | 7.22 |
| 1000, changing | 6.66 | 8.32 | 8.42 | 8.61 |
| 1000, outlined, still | 35.37 | 10.14 | 29.73 | 6.21 |
| 1000, outlined, moving | 35.77 | 11.72 | 29.73 | 7.29 |
| 1000, outlined, changing | 29.68 | 12.10 | 26.41 | 9.08 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 4.12 | 8.35 | 4.42 | 7.23 |
| 200, moving | 4.18 | 8.69 | 4.28 | 7.26 |
| 200, changing | 4.48 | 9.99 | 4.87 | 8.44 |
| 200, outlined, still | 16.74 | 15.69 | 16.53 | 6.52 |
| 200, outlined, moving | 16.10 | 15.23 | 16.39 | 7.23 |
| 200, outlined, changing | 18.82 | 18.00 | 13.52 | 7.88 |
| 1000, still | 15.54 | 31.09 | 20.47 | 29.01 |
| 1000, moving | 16.84 | 39.18 | 18.78 | 30.34 |
| 1000, changing | 19.47 | 47.40 | 22.01 | 34.85 |
| 1000, outlined, still | 44.52 | 70.39 | 38.30 | 27.37 |
| 1000, outlined, moving | 44.55 | 75.75 | 38.67 | 31.09 |
| 1000, outlined, changing | 47.65 | 85.90 | 44.89 | 37.06 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 22.2 | 30.8 | 35.6 | 26.5 |
| 200, outlined | 48.9 | 33.1 | 42.0 | 21.8 |
| 1000 | 85.7 | 105.9 | 188.2 | 78.6 |
| 1000, outlined | 138.9 | 166.5 | 156.0 | 94.5 |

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
| 200, still | 10.43 | 13.14 | 9.16 | 12.57 |
| 200, moving | 9.86 | 13.96 | 10.14 | 14.61 |
| 200, changing | 15.26 | 18.18 | 17.05 | 18.97 |
| 200, outlined, still | 19.03 | 26.16 | 18.32 | 13.01 |
| 200, outlined, moving | 20.30 | 26.11 | 18.03 | 14.62 |
| 200, outlined, changing | 25.07 | 33.49 | 30.50 | 20.39 |
| 1000, still | 20.08 | 37.62 | 19.77 | 35.98 |
| 1000, moving | 21.44 | 41.05 | 24.30 | 37.19 |
| 1000, changing | 49.29 | 71.41 | 68.27 | 70.92 |
| 1000, outlined, still | 42.63 | 67.23 | 35.75 | 34.67 |
| 1000, outlined, moving | 43.91 | 63.35 | 38.68 | 35.49 |
| 1000, outlined, changing | 80.86 | 95.23 | 86.73 | 65.91 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.11 | 0.11 | 0.14 | 0.11 |
| 200, moving | 0.37 | 0.42 | 0.55 | 0.46 |
| 200, changing | 4.98 | 4.62 | 6.82 | 5.34 |
| 200, outlined, still | 0.12 | 0.14 | 0.12 | 0.12 |
| 200, outlined, moving | 0.51 | 0.47 | 0.61 | 0.49 |
| 200, outlined, changing | 5.63 | 5.97 | 8.96 | 5.68 |
| 1000, still | 0.12 | 0.13 | 0.13 | 0.14 |
| 1000, moving | 1.50 | 1.64 | 2.87 | 1.77 |
| 1000, changing | 26.59 | 27.25 | 44.68 | 29.15 |
| 1000, outlined, still | 0.14 | 0.12 | 0.12 | 0.14 |
| 1000, outlined, moving | 1.71 | 1.42 | 2.41 | 1.70 |
| 1000, outlined, changing | 30.74 | 22.89 | 41.81 | 26.67 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.18 | 0.18 | 0.21 | 0.21 |
| 200, moving | 0.16 | 0.20 | 0.22 | 0.24 |
| 200, changing | 0.18 | 0.18 | 0.21 | 0.20 |
| 200, outlined, still | 0.42 | 0.39 | 0.46 | 0.19 |
| 200, outlined, moving | 0.41 | 0.36 | 0.43 | 0.21 |
| 200, outlined, changing | 0.37 | 0.37 | 0.48 | 0.21 |
| 1000, still | 0.88 | 1.01 | 1.18 | 1.24 |
| 1000, moving | 0.87 | 0.99 | 1.31 | 1.25 |
| 1000, changing | 1.00 | 1.08 | 1.42 | 1.08 |
| 1000, outlined, still | 1.89 | 1.60 | 1.94 | 0.86 |
| 1000, outlined, moving | 1.87 | 1.54 | 2.00 | 0.84 |
| 1000, outlined, changing | 1.94 | 1.51 | 1.99 | 0.88 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.59 | 6.95 | 3.05 | 6.05 |
| 200, moving | 3.22 | 7.17 | 3.10 | 6.86 |
| 200, changing | 3.70 | 7.08 | 3.75 | 7.11 |
| 200, outlined, still | 11.59 | 18.25 | 11.10 | 6.26 |
| 200, outlined, moving | 12.04 | 18.42 | 10.65 | 7.01 |
| 200, outlined, changing | 12.19 | 19.96 | 13.72 | 7.59 |
| 1000, still | 12.58 | 29.75 | 12.01 | 27.80 |
| 1000, moving | 12.41 | 31.42 | 13.06 | 27.50 |
| 1000, changing | 15.05 | 35.93 | 15.44 | 33.70 |
| 1000, outlined, still | 31.94 | 58.21 | 26.23 | 26.84 |
| 1000, outlined, moving | 31.32 | 53.02 | 26.63 | 26.23 |
| 1000, outlined, changing | 38.73 | 63.17 | 33.80 | 31.50 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 22.8 | 29.9 | 29.9 | 29.5 |
| 200, outlined | 57.2 | 48.1 | 37.0 | 24.2 |
| 1000 | 107.5 | 137.5 | 117.7 | 117.1 |
| 1000, outlined | 126.5 | 163.5 | 137.4 | 86.6 |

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
| 200, still | 9.49 | 14.05 | 9.58 | 13.02 |
| 200, moving | 10.04 | 14.40 | 10.02 | 15.50 |
| 200, changing | 16.26 | 17.98 | 17.62 | 22.20 |
| 200, outlined, still | 20.08 | 25.40 | 18.99 | 13.55 |
| 200, outlined, moving | 19.73 | 27.75 | 18.28 | 13.21 |
| 200, outlined, changing | 25.36 | 31.31 | 28.44 | 19.36 |
| 1000, still | 18.98 | 31.97 | 17.19 | 31.50 |
| 1000, moving | 20.21 | 33.97 | 20.12 | 32.54 |
| 1000, changing | 49.80 | 59.40 | 58.27 | 59.68 |
| 1000, outlined, still | 35.33 | 62.84 | 34.74 | 30.32 |
| 1000, outlined, moving | 37.82 | 62.21 | 40.21 | 35.31 |
| 1000, outlined, changing | 66.81 | 94.69 | 85.08 | 59.75 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.12 | 0.12 | 0.11 | 0.12 |
| 200, moving | 0.36 | 0.45 | 0.55 | 0.56 |
| 200, changing | 5.40 | 4.60 | 7.11 | 6.60 |
| 200, outlined, still | 0.13 | 0.15 | 0.13 | 0.12 |
| 200, outlined, moving | 0.49 | 0.50 | 0.63 | 0.41 |
| 200, outlined, changing | 5.67 | 5.23 | 8.08 | 5.42 |
| 1000, still | 0.13 | 0.12 | 0.11 | 0.13 |
| 1000, moving | 1.46 | 1.41 | 2.40 | 1.49 |
| 1000, changing | 26.81 | 21.63 | 36.80 | 23.51 |
| 1000, outlined, still | 0.12 | 0.13 | 0.11 | 0.12 |
| 1000, outlined, moving | 1.45 | 1.33 | 2.42 | 1.60 |
| 1000, outlined, changing | 24.44 | 22.72 | 39.76 | 23.05 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.16 | 0.22 | 0.22 | 0.25 |
| 200, moving | 0.17 | 0.22 | 0.22 | 0.30 |
| 200, changing | 0.21 | 0.19 | 0.25 | 0.24 |
| 200, outlined, still | 0.42 | 0.42 | 0.47 | 0.21 |
| 200, outlined, moving | 0.44 | 0.41 | 0.49 | 0.19 |
| 200, outlined, changing | 0.38 | 0.35 | 0.43 | 0.20 |
| 1000, still | 0.79 | 0.89 | 1.00 | 1.17 |
| 1000, moving | 0.84 | 0.86 | 1.09 | 1.13 |
| 1000, changing | 1.02 | 0.94 | 1.23 | 0.91 |
| 1000, outlined, still | 1.57 | 1.52 | 1.79 | 0.66 |
| 1000, outlined, moving | 1.72 | 1.47 | 2.05 | 0.76 |
| 1000, outlined, changing | 1.62 | 1.48 | 1.94 | 0.74 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.25 | 7.37 | 3.17 | 6.40 |
| 200, moving | 3.23 | 7.29 | 3.12 | 7.31 |
| 200, changing | 3.88 | 7.17 | 3.73 | 8.10 |
| 200, outlined, still | 12.11 | 17.64 | 11.43 | 6.70 |
| 200, outlined, moving | 11.63 | 19.12 | 10.58 | 6.38 |
| 200, outlined, changing | 12.13 | 19.17 | 13.01 | 7.29 |
| 1000, still | 11.60 | 24.92 | 10.41 | 24.07 |
| 1000, moving | 11.46 | 25.76 | 10.67 | 24.04 |
| 1000, changing | 15.09 | 30.73 | 13.97 | 29.08 |
| 1000, outlined, still | 26.22 | 54.20 | 25.74 | 23.66 |
| 1000, outlined, moving | 26.88 | 52.57 | 27.79 | 26.53 |
| 1000, outlined, changing | 32.72 | 63.14 | 34.71 | 29.90 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 30.7 | 30.6 | 37.0 | 20.2 |
| 200, outlined | 50.0 | 49.1 | 41.5 | 27.3 |
| 1000 | 126.1 | 106.8 | 109.2 | 73.6 |
| 1000, outlined | 121.7 | 128.5 | 133.8 | 69.2 |
