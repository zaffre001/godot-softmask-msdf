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
| Main thread, moving, ms | 1.4 to 1.5 | 1.4 to 1.8 | 2.6 to 2.8 | 1.6 to 2.0 |
| Main thread, a new text every frame, ms | 23 to 29 | 28 | 45 to 48 | 29 to 31 |
| From making them to the first frame drawn, ms | 79 to 124 | 115 to 125 | 123 to 178 | 169 to 199 |

- **Draw calls.** Plain, all four batch. An outline splits a `Label` or a `RichTextLabel` into two passes, one for the outline and one for the face, so 1,000 outlined texts take 2,000 calls. Godot's MSDF labels batch with their outlines on Compatibility, and split like the others on Forward+ and Mobile, which keep the outline width in the batch. MSDF Text draws outline and face in one pass and carries the outline in an instance uniform, so it takes one call on all three.
- **Standing still and moving.** The four cost the main thread about the same. A text that does not change costs nothing on the main thread, and moving one costs about a microsecond. Before 0.1.5, every MSDF Text ran `_process` every frame for its light effect, effect or not. That cost 1,000 still texts 0.8 ms a frame, and they now take no more than the others.
- **Changing the text.** A new text is laid out again, and where that was three to four times as slow as a `Label` in 0.1.8 (83 to 97 ms for these 1,000 texts), it now takes about as long as Godot's MSDF labels and less than `RichTextLabel`. The addon no longer places each letter in GDScript: it works out where the lines go, and the text server hands the letters over a line at a time. On its own, a line such as "Gold 1,250" takes 14 to 21 µs to lay out and draw again.
- **Tags.** The texts in the tables have none. A line with tags is handed over in stretches of one look, so each tag costs a little: `<color=#ffcc00>Gold</color> 1,250` takes 27 to 41 µs, and a line with a bold and an underlined word 46 to 65 µs ([`tests/measure.gd`](../tests/measure.gd)). 1,000 texts with one coloured word each, all changing every frame, took 47 to 54 ms of the main thread in two runs, against 110 to 117 for 0.1.8 and 46 to 47 for `RichTextLabel`.
- **The slow way.** The addon still places each letter itself, at 60 to 90 µs for such a line, where a text has a character that comes from a fallback font, that no font has, or that found no room on the first page of the atlas (`atlas_size`), and where one letter belongs to two tags, as an accent coloured apart from its letter does. The picture is the same.
- **Making a text.** From making a text to its first frame takes 0.17 to 0.2 ms, against about 0.1 ms for a `Label`; 0.1.8 took 0.28 to 0.36 ms.
- **Render CPU.** On Compatibility, 1,000 outlined MSDF Texts took 7.4 ms against 33.9 ms for `Label`s, because they draw in one call rather than 2,000. Plain, MSDF Text took more than a `Label` (7.7 ms against 4.9 ms). On Forward+ and Mobile this column is many times smaller, so it does not measure the same work there, but it shows the same pattern: plain, MSDF Text takes about one and a half times what a `Label` does, and outlined, a half to three quarters. Do not compare this column across renderers.
- **GPU.** On the software GPU, a distance field costs more per pixel than a bitmap: plain, 1,000 MSDF Texts took 27 to 30 ms, Godot's MSDF labels 28 to 33, and `Label`s 12 to 15. Outlined, MSDF Text took 24 to 30 ms, no more than outlined `Label`s (29 to 43) and less than half of what Godot's MSDF labels took (63 to 66), because it draws outline and face in one pass and they draw two. A real GPU spends far less on this shader arithmetic, so take only the comparison between kinds from this column, and even that loosely.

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
| 200, still | 7.83 | 11.49 | 7.17 | 10.28 |
| 200, moving | 7.49 | 12.83 | 7.97 | 10.52 |
| 200, changing | 13.15 | 18.69 | 15.17 | 17.67 |
| 200, outlined, still | 21.20 | 17.92 | 20.80 | 10.63 |
| 200, outlined, moving | 21.52 | 19.03 | 20.99 | 10.60 |
| 200, outlined, changing | 29.51 | 29.34 | 27.40 | 16.54 |
| 1000, still | 18.49 | 37.43 | 23.33 | 35.00 |
| 1000, moving | 20.94 | 39.96 | 25.36 | 34.93 |
| 1000, changing | 46.39 | 81.63 | 71.01 | 70.88 |
| 1000, outlined, still | 47.34 | 69.94 | 47.18 | 34.23 |
| 1000, outlined, moving | 49.29 | 83.62 | 51.30 | 37.17 |
| 1000, outlined, changing | 81.21 | 122.64 | 107.31 | 72.88 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.10 | 0.10 | 0.09 | 0.10 |
| 200, moving | 0.29 | 0.36 | 0.47 | 0.34 |
| 200, changing | 4.63 | 5.10 | 6.66 | 5.51 |
| 200, outlined, still | 0.12 | 0.12 | 0.13 | 0.11 |
| 200, outlined, moving | 0.46 | 0.40 | 0.65 | 0.37 |
| 200, outlined, changing | 6.12 | 5.80 | 8.66 | 5.01 |
| 1000, still | 0.10 | 0.10 | 0.13 | 0.13 |
| 1000, moving | 1.44 | 1.42 | 2.77 | 1.64 |
| 1000, changing | 23.29 | 28.04 | 45.20 | 30.41 |
| 1000, outlined, still | 0.12 | 0.11 | 0.12 | 0.12 |
| 1000, outlined, moving | 1.73 | 1.88 | 3.00 | 1.62 |
| 1000, outlined, changing | 30.05 | 29.87 | 53.24 | 31.45 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 1.30 | 1.32 | 1.24 | 1.58 |
| 200, moving | 1.15 | 1.43 | 1.36 | 1.51 |
| 200, changing | 1.46 | 1.62 | 1.53 | 1.91 |
| 200, outlined, still | 10.67 | 2.14 | 10.71 | 1.56 |
| 200, outlined, moving | 10.54 | 2.12 | 10.35 | 1.45 |
| 200, outlined, changing | 11.20 | 2.88 | 7.43 | 1.69 |
| 1000, still | 4.85 | 5.25 | 8.15 | 7.68 |
| 1000, moving | 5.11 | 5.22 | 7.87 | 6.86 |
| 1000, changing | 6.55 | 8.57 | 7.79 | 9.50 |
| 1000, outlined, still | 33.91 | 9.98 | 32.73 | 7.39 |
| 1000, outlined, moving | 34.12 | 12.05 | 34.39 | 7.49 |
| 1000, outlined, changing | 29.08 | 14.29 | 31.25 | 9.39 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 4.32 | 8.08 | 3.98 | 6.90 |
| 200, moving | 4.00 | 8.90 | 4.09 | 6.76 |
| 200, changing | 4.88 | 9.81 | 4.86 | 8.48 |
| 200, outlined, still | 16.70 | 14.21 | 16.40 | 7.18 |
| 200, outlined, moving | 16.65 | 14.93 | 15.96 | 6.84 |
| 200, outlined, changing | 18.81 | 19.32 | 14.44 | 7.81 |
| 1000, still | 14.58 | 33.27 | 18.53 | 30.38 |
| 1000, moving | 15.51 | 34.06 | 17.68 | 28.84 |
| 1000, changing | 18.97 | 48.65 | 21.25 | 36.11 |
| 1000, outlined, still | 42.70 | 65.62 | 42.33 | 30.20 |
| 1000, outlined, moving | 42.82 | 76.59 | 43.56 | 31.14 |
| 1000, outlined, changing | 46.11 | 87.81 | 49.06 | 37.02 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 31.0 | 34.5 | 31.7 | 38.2 |
| 200, outlined | 45.0 | 42.9 | 44.2 | 43.7 |
| 1000 | 78.5 | 114.6 | 132.1 | 199.0 |
| 1000, outlined | 123.0 | 156.7 | 169.4 | 147.0 |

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
| 200, still | 10.11 | 12.50 | 9.77 | 12.74 |
| 200, moving | 9.82 | 13.84 | 11.33 | 12.68 |
| 200, changing | 15.78 | 20.08 | 19.34 | 20.51 |
| 200, outlined, still | 20.22 | 27.12 | 19.72 | 14.26 |
| 200, outlined, moving | 20.86 | 28.81 | 20.23 | 14.43 |
| 200, outlined, changing | 27.44 | 35.24 | 30.26 | 21.03 |
| 1000, still | 20.12 | 38.41 | 20.16 | 37.13 |
| 1000, moving | 22.50 | 39.80 | 22.65 | 37.61 |
| 1000, changing | 52.20 | 72.36 | 71.81 | 72.01 |
| 1000, outlined, still | 49.00 | 73.17 | 45.07 | 31.61 |
| 1000, outlined, moving | 46.03 | 81.94 | 44.76 | 37.86 |
| 1000, outlined, changing | 81.30 | 117.66 | 99.30 | 70.23 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.12 | 0.11 | 0.12 | 0.12 |
| 200, moving | 0.37 | 0.40 | 0.67 | 0.45 |
| 200, changing | 5.00 | 5.23 | 8.21 | 6.07 |
| 200, outlined, still | 0.19 | 0.17 | 0.14 | 0.18 |
| 200, outlined, moving | 0.53 | 0.53 | 0.70 | 0.55 |
| 200, outlined, changing | 6.40 | 6.42 | 9.31 | 6.35 |
| 1000, still | 0.14 | 0.14 | 0.12 | 0.18 |
| 1000, moving | 1.54 | 1.66 | 2.59 | 1.80 |
| 1000, changing | 28.83 | 27.73 | 47.19 | 31.25 |
| 1000, outlined, still | 0.17 | 0.14 | 0.14 | 0.15 |
| 1000, outlined, moving | 1.91 | 1.94 | 2.97 | 1.88 |
| 1000, outlined, changing | 31.92 | 31.04 | 49.90 | 30.68 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.18 | 0.17 | 0.22 | 0.23 |
| 200, moving | 0.17 | 0.19 | 0.29 | 0.25 |
| 200, changing | 0.19 | 0.20 | 0.27 | 0.24 |
| 200, outlined, still | 0.45 | 0.45 | 0.53 | 0.29 |
| 200, outlined, moving | 0.42 | 0.43 | 0.50 | 0.27 |
| 200, outlined, changing | 0.42 | 0.42 | 0.48 | 0.24 |
| 1000, still | 0.91 | 1.00 | 1.17 | 1.33 |
| 1000, moving | 0.91 | 1.04 | 1.19 | 1.36 |
| 1000, changing | 1.11 | 1.07 | 1.51 | 1.18 |
| 1000, outlined, still | 2.19 | 1.82 | 2.52 | 1.09 |
| 1000, outlined, moving | 2.02 | 2.01 | 2.34 | 1.20 |
| 1000, outlined, changing | 2.05 | 2.00 | 2.36 | 1.11 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.42 | 6.58 | 3.29 | 6.21 |
| 200, moving | 3.20 | 7.11 | 3.56 | 5.90 |
| 200, changing | 3.85 | 7.93 | 4.07 | 7.43 |
| 200, outlined, still | 11.99 | 18.67 | 11.84 | 6.80 |
| 200, outlined, moving | 12.15 | 20.00 | 11.84 | 6.64 |
| 200, outlined, changing | 13.05 | 20.96 | 13.25 | 7.59 |
| 1000, still | 12.39 | 30.36 | 12.41 | 28.45 |
| 1000, moving | 13.06 | 30.26 | 12.29 | 27.42 |
| 1000, changing | 15.39 | 36.59 | 16.00 | 32.57 |
| 1000, outlined, still | 36.08 | 62.95 | 32.94 | 24.04 |
| 1000, outlined, moving | 32.40 | 68.82 | 30.54 | 27.70 |
| 1000, outlined, changing | 37.62 | 75.33 | 36.92 | 31.35 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 35.4 | 21.3 | 39.7 | 32.4 |
| 200, outlined | 56.5 | 51.0 | 66.5 | 48.6 |
| 1000 | 123.6 | 124.5 | 178.1 | 196.6 |
| 1000, outlined | 154.4 | 184.4 | 146.6 | 167.2 |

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
| 200, still | 10.30 | 13.82 | 9.58 | 12.45 |
| 200, moving | 9.38 | 14.36 | 9.59 | 13.30 |
| 200, changing | 14.97 | 19.62 | 17.38 | 18.21 |
| 200, outlined, still | 20.19 | 25.83 | 18.44 | 12.36 |
| 200, outlined, moving | 19.24 | 26.47 | 18.27 | 12.20 |
| 200, outlined, changing | 26.68 | 33.37 | 27.55 | 19.18 |
| 1000, still | 20.28 | 36.12 | 20.43 | 35.70 |
| 1000, moving | 20.77 | 41.40 | 22.78 | 37.08 |
| 1000, changing | 47.61 | 72.70 | 72.84 | 69.76 |
| 1000, outlined, still | 39.84 | 75.75 | 43.86 | 38.98 |
| 1000, outlined, moving | 41.63 | 77.03 | 47.33 | 36.96 |
| 1000, outlined, changing | 77.19 | 117.93 | 106.20 | 68.50 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.13 | 0.12 | 0.11 | 0.12 |
| 200, moving | 0.34 | 0.44 | 0.50 | 0.47 |
| 200, changing | 4.90 | 4.83 | 6.97 | 4.98 |
| 200, outlined, still | 0.15 | 0.15 | 0.12 | 0.11 |
| 200, outlined, moving | 0.46 | 0.50 | 0.61 | 0.37 |
| 200, outlined, changing | 6.21 | 6.05 | 7.87 | 5.48 |
| 1000, still | 0.14 | 0.13 | 0.14 | 0.15 |
| 1000, moving | 1.47 | 1.75 | 2.71 | 1.96 |
| 1000, changing | 25.32 | 27.88 | 48.15 | 28.76 |
| 1000, outlined, still | 0.13 | 0.14 | 0.14 | 0.16 |
| 1000, outlined, moving | 1.66 | 1.75 | 2.98 | 1.73 |
| 1000, outlined, changing | 29.44 | 30.45 | 53.23 | 28.67 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.22 | 0.22 | 0.23 | 0.23 |
| 200, moving | 0.18 | 0.23 | 0.23 | 0.26 |
| 200, changing | 0.18 | 0.19 | 0.23 | 0.20 |
| 200, outlined, still | 0.44 | 0.42 | 0.47 | 0.20 |
| 200, outlined, moving | 0.40 | 0.40 | 0.46 | 0.19 |
| 200, outlined, changing | 0.41 | 0.40 | 0.42 | 0.21 |
| 1000, still | 0.82 | 0.96 | 1.26 | 1.32 |
| 1000, moving | 0.85 | 1.02 | 1.26 | 1.33 |
| 1000, changing | 0.96 | 1.16 | 1.47 | 1.11 |
| 1000, outlined, still | 1.77 | 1.90 | 2.33 | 1.31 |
| 1000, outlined, moving | 1.82 | 1.82 | 2.40 | 1.13 |
| 1000, outlined, changing | 1.91 | 1.96 | 2.47 | 0.99 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.35 | 7.19 | 3.18 | 6.01 |
| 200, moving | 2.99 | 7.40 | 3.01 | 6.26 |
| 200, changing | 3.66 | 7.89 | 3.78 | 6.90 |
| 200, outlined, still | 12.24 | 17.89 | 11.05 | 5.94 |
| 200, outlined, moving | 11.51 | 18.43 | 10.75 | 5.83 |
| 200, outlined, changing | 12.75 | 19.87 | 12.38 | 7.12 |
| 1000, still | 12.40 | 28.38 | 12.33 | 27.24 |
| 1000, moving | 11.88 | 31.56 | 12.19 | 26.92 |
| 1000, changing | 14.72 | 36.61 | 16.14 | 33.14 |
| 1000, outlined, still | 29.46 | 65.41 | 32.44 | 29.86 |
| 1000, outlined, moving | 29.54 | 65.20 | 32.77 | 27.03 |
| 1000, outlined, changing | 36.73 | 76.28 | 39.54 | 31.90 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 31.4 | 24.5 | 38.2 | 42.9 |
| 200, outlined | 49.6 | 42.2 | 35.9 | 36.6 |
| 1000 | 83.8 | 123.6 | 123.0 | 169.2 |
| 1000, outlined | 137.1 | 145.9 | 154.0 | 197.1 |
