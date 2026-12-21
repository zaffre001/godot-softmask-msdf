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
| Main thread, moving, ms | 1.2 | 1.3 to 1.6 | 2.1 to 2.3 | 1.4 to 1.8 |
| Main thread, a new text every frame, ms | 21 to 24 | 23 to 27 | 33 to 43 | 156 to 172 |
| From making them to the first frame drawn, ms | 74 to 114 | 96 to 113 | 116 to 141 | 382 to 392 |

- **Draw calls.** Plain, all four batch. An outline splits a `Label` or a `RichTextLabel` into two passes, one for the outline and one for the face, so 1,000 outlined texts take 2,000 calls. Godot's MSDF labels batch with their outlines on Compatibility, and split like the others on Forward+ and Mobile, which keep the outline width in the batch. MSDF Text draws outline and face in one pass and carries the outline in an instance uniform, so it takes one call on all three.
- **Standing still and moving.** The four cost the main thread about the same. A text that does not change costs nothing on the main thread, and moving one costs about a microsecond. Before 0.1.5, every MSDF Text ran `_process` every frame for its light effect, effect or not. That cost 1,000 still texts 0.8 ms a frame, and they now take no more than the others.
- **Changing the text.** This is where MSDF Text is slow. A new text is laid out again, and the layout is GDScript: about 0.16 ms for a line such as "Gold 1,250", six to seven times what a `Label` takes. Making a text and drawing it the first time takes about 0.4 ms, against about 0.1 ms. So for hundreds of numbers that change every frame, `Label` is the cheaper node. MSDF Text suits texts that change now and then, and it costs nothing while they don't.
- **Render CPU.** On Compatibility, 1,000 outlined MSDF Texts took 9.0 ms against 32.1 ms for `Label`s, because they draw in one call rather than 2,000. Plain, MSDF Text took a little more than a `Label` (8.2 ms against 6.8 ms); its letters are four-point primitives, where a `Label`'s are rectangles. On Forward+ and Mobile this column is many times smaller, so it does not measure the same work there, but it shows the same pattern: plain, MSDF Text takes about twice what a `Label` does, and outlined, two thirds to three quarters. Do not compare this column across renderers.
- **GPU.** On the software GPU, a distance field costs more per pixel than a bitmap: plain, 1,000 MSDF Texts took 28 to 30 ms, Godot's MSDF labels 26 to 33, and `Label`s 11 to 17. Outlined, MSDF Text took 28 to 30 ms, no more than outlined `Label`s (28 to 40) and about half of what Godot's MSDF labels took (58 to 66), because it draws outline and face in one pass and they draw two. A real GPU spends far less on this shader arithmetic, so take only the comparison between kinds from this column, and even that loosely.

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
| 200, still | 7.68 | 11.37 | 7.70 | 10.80 |
| 200, moving | 7.51 | 12.40 | 7.36 | 11.36 |
| 200, changing | 12.73 | 16.98 | 14.94 | 45.57 |
| 200, outlined, still | 20.01 | 18.26 | 21.12 | 10.72 |
| 200, outlined, moving | 20.08 | 19.36 | 21.82 | 12.12 |
| 200, outlined, changing | 27.42 | 27.44 | 30.62 | 50.69 |
| 1000, still | 21.43 | 37.04 | 21.98 | 31.70 |
| 1000, moving | 21.89 | 38.94 | 22.49 | 32.85 |
| 1000, changing | 48.59 | 70.65 | 57.55 | 195.93 |
| 1000, outlined, still | 44.46 | 70.47 | 41.40 | 34.21 |
| 1000, outlined, moving | 45.62 | 69.55 | 44.53 | 35.36 |
| 1000, outlined, changing | 76.85 | 106.98 | 93.50 | 200.54 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.10 | 0.09 | 0.12 | 0.11 |
| 200, moving | 0.29 | 0.31 | 0.39 | 0.33 |
| 200, changing | 4.48 | 4.27 | 6.48 | 33.09 |
| 200, outlined, still | 0.13 | 0.10 | 0.12 | 0.10 |
| 200, outlined, moving | 0.38 | 0.38 | 0.60 | 0.35 |
| 200, outlined, changing | 5.22 | 5.12 | 7.75 | 37.22 |
| 1000, still | 0.10 | 0.10 | 0.11 | 0.10 |
| 1000, moving | 1.24 | 1.30 | 2.12 | 1.38 |
| 1000, changing | 23.94 | 23.45 | 34.08 | 155.67 |
| 1000, outlined, still | 0.13 | 0.11 | 0.11 | 0.11 |
| 1000, outlined, moving | 1.48 | 1.53 | 2.56 | 1.51 |
| 1000, outlined, changing | 27.16 | 24.90 | 44.25 | 158.74 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 1.23 | 1.19 | 1.30 | 2.04 |
| 200, moving | 1.17 | 1.37 | 1.21 | 2.12 |
| 200, changing | 1.35 | 1.42 | 1.50 | 2.59 |
| 200, outlined, still | 9.94 | 2.22 | 10.92 | 2.03 |
| 200, outlined, moving | 9.92 | 2.39 | 11.11 | 2.33 |
| 200, outlined, changing | 10.80 | 2.76 | 10.97 | 2.92 |
| 1000, still | 6.83 | 5.43 | 7.45 | 8.23 |
| 1000, moving | 6.57 | 5.59 | 6.85 | 8.09 |
| 1000, changing | 7.29 | 7.58 | 6.86 | 11.18 |
| 1000, outlined, still | 32.10 | 9.96 | 27.92 | 8.95 |
| 1000, outlined, moving | 31.85 | 9.33 | 28.85 | 8.79 |
| 1000, outlined, changing | 31.07 | 11.42 | 27.70 | 11.22 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 4.25 | 8.05 | 4.26 | 7.22 |
| 200, moving | 3.94 | 8.83 | 3.84 | 7.45 |
| 200, changing | 4.81 | 9.21 | 4.89 | 8.75 |
| 200, outlined, still | 15.89 | 14.66 | 16.81 | 7.38 |
| 200, outlined, moving | 15.55 | 15.44 | 16.92 | 8.09 |
| 200, outlined, changing | 17.90 | 18.30 | 18.05 | 9.38 |
| 1000, still | 17.09 | 33.03 | 17.64 | 27.84 |
| 1000, moving | 16.75 | 33.88 | 16.36 | 27.48 |
| 1000, changing | 20.28 | 42.73 | 19.30 | 35.68 |
| 1000, outlined, still | 40.49 | 65.72 | 37.07 | 29.94 |
| 1000, outlined, moving | 39.86 | 63.68 | 37.38 | 29.70 |
| 1000, outlined, changing | 45.30 | 77.74 | 44.70 | 37.22 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 30.8 | 25.8 | 41.3 | 113.3 |
| 200, outlined | 45.8 | 33.6 | 43.3 | 88.6 |
| 1000 | 114.0 | 108.6 | 141.1 | 381.8 |
| 1000, outlined | 109.7 | 134.1 | 152.5 | 295.1 |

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
| 200, still | 9.18 | 12.14 | 8.27 | 12.58 |
| 200, moving | 9.21 | 12.42 | 9.07 | 12.93 |
| 200, changing | 13.33 | 16.18 | 16.35 | 44.73 |
| 200, outlined, still | 17.26 | 22.66 | 17.36 | 12.90 |
| 200, outlined, moving | 17.75 | 26.30 | 18.16 | 13.29 |
| 200, outlined, changing | 23.74 | 31.43 | 26.68 | 46.62 |
| 1000, still | 18.48 | 37.40 | 18.29 | 38.28 |
| 1000, moving | 19.02 | 39.79 | 21.81 | 39.57 |
| 1000, changing | 45.11 | 69.65 | 66.39 | 215.99 |
| 1000, outlined, still | 40.66 | 71.49 | 38.69 | 35.76 |
| 1000, outlined, moving | 41.49 | 73.21 | 41.41 | 36.95 |
| 1000, outlined, changing | 76.84 | 105.95 | 90.22 | 187.02 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.11 | 0.10 | 0.10 | 0.11 |
| 200, moving | 0.31 | 0.30 | 0.45 | 0.33 |
| 200, changing | 4.17 | 3.76 | 6.53 | 30.45 |
| 200, outlined, still | 0.10 | 0.13 | 0.12 | 0.10 |
| 200, outlined, moving | 0.39 | 0.46 | 0.56 | 0.38 |
| 200, outlined, changing | 5.06 | 5.15 | 7.16 | 31.88 |
| 1000, still | 0.12 | 0.15 | 0.11 | 0.14 |
| 1000, moving | 1.17 | 1.62 | 2.34 | 1.78 |
| 1000, changing | 23.57 | 26.76 | 42.61 | 171.81 |
| 1000, outlined, still | 0.13 | 0.14 | 0.13 | 0.13 |
| 1000, outlined, moving | 1.63 | 1.66 | 2.52 | 1.52 |
| 1000, outlined, changing | 29.42 | 25.58 | 44.60 | 147.06 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.13 | 0.13 | 0.14 | 0.24 |
| 200, moving | 0.12 | 0.13 | 0.16 | 0.22 |
| 200, changing | 0.13 | 0.13 | 0.18 | 0.32 |
| 200, outlined, still | 0.30 | 0.30 | 0.38 | 0.22 |
| 200, outlined, moving | 0.31 | 0.34 | 0.39 | 0.23 |
| 200, outlined, changing | 0.31 | 0.33 | 0.37 | 0.32 |
| 1000, still | 0.64 | 0.92 | 0.92 | 1.42 |
| 1000, moving | 0.66 | 0.96 | 1.03 | 1.47 |
| 1000, changing | 0.75 | 1.04 | 1.29 | 1.83 |
| 1000, outlined, still | 1.81 | 1.71 | 2.04 | 1.18 |
| 1000, outlined, moving | 1.76 | 1.75 | 2.10 | 1.21 |
| 1000, outlined, changing | 1.84 | 1.57 | 2.05 | 1.54 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.25 | 6.48 | 2.83 | 6.49 |
| 200, moving | 3.11 | 6.67 | 3.01 | 6.73 |
| 200, changing | 3.35 | 6.71 | 3.67 | 7.72 |
| 200, outlined, still | 10.67 | 15.80 | 10.55 | 6.74 |
| 200, outlined, moving | 10.61 | 18.69 | 10.81 | 6.74 |
| 200, outlined, changing | 11.75 | 19.26 | 12.60 | 7.99 |
| 1000, still | 11.62 | 29.60 | 11.37 | 30.00 |
| 1000, moving | 11.23 | 30.29 | 12.02 | 29.52 |
| 1000, changing | 14.40 | 35.15 | 15.63 | 35.22 |
| 1000, outlined, still | 30.36 | 61.70 | 28.58 | 27.86 |
| 1000, outlined, moving | 29.77 | 61.71 | 28.75 | 27.87 |
| 1000, outlined, changing | 36.61 | 70.80 | 35.34 | 31.95 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 24.3 | 29.6 | 33.7 | 96.8 |
| 200, outlined | 45.2 | 47.0 | 38.6 | 62.9 |
| 1000 | 74.1 | 113.1 | 141.3 | 391.5 |
| 1000, outlined | 124.1 | 156.0 | 184.9 | 384.2 |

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
| 200, still | 7.77 | 12.11 | 8.16 | 13.30 |
| 200, moving | 8.39 | 12.35 | 8.54 | 12.91 |
| 200, changing | 12.98 | 16.33 | 14.64 | 44.23 |
| 200, outlined, still | 16.07 | 22.71 | 16.71 | 12.76 |
| 200, outlined, moving | 17.38 | 24.07 | 17.07 | 12.59 |
| 200, outlined, changing | 23.72 | 29.54 | 26.42 | 46.85 |
| 1000, still | 17.85 | 32.49 | 17.54 | 37.18 |
| 1000, moving | 18.72 | 33.51 | 20.52 | 37.62 |
| 1000, changing | 42.30 | 62.47 | 54.00 | 199.55 |
| 1000, outlined, still | 37.71 | 67.51 | 34.87 | 35.08 |
| 1000, outlined, moving | 39.12 | 71.79 | 37.11 | 35.74 |
| 1000, outlined, changing | 68.36 | 104.78 | 80.63 | 188.19 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.10 | 0.11 | 0.10 | 0.13 |
| 200, moving | 0.25 | 0.25 | 0.40 | 0.36 |
| 200, changing | 4.00 | 3.74 | 5.82 | 30.19 |
| 200, outlined, still | 0.11 | 0.12 | 0.11 | 0.11 |
| 200, outlined, moving | 0.35 | 0.40 | 0.48 | 0.35 |
| 200, outlined, changing | 5.16 | 4.60 | 7.30 | 31.86 |
| 1000, still | 0.11 | 0.10 | 0.12 | 0.17 |
| 1000, moving | 1.21 | 1.29 | 2.23 | 1.48 |
| 1000, changing | 21.42 | 22.53 | 32.75 | 156.45 |
| 1000, outlined, still | 0.12 | 0.13 | 0.11 | 0.12 |
| 1000, outlined, moving | 1.42 | 1.60 | 2.20 | 1.51 |
| 1000, outlined, changing | 25.05 | 25.44 | 38.09 | 148.29 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.12 | 0.13 | 0.16 | 0.24 |
| 200, moving | 0.12 | 0.13 | 0.16 | 0.23 |
| 200, changing | 0.13 | 0.13 | 0.17 | 0.32 |
| 200, outlined, still | 0.27 | 0.32 | 0.33 | 0.23 |
| 200, outlined, moving | 0.31 | 0.32 | 0.33 | 0.23 |
| 200, outlined, changing | 0.31 | 0.29 | 0.37 | 0.35 |
| 1000, still | 0.65 | 0.75 | 0.86 | 1.38 |
| 1000, moving | 0.65 | 0.78 | 1.06 | 1.28 |
| 1000, changing | 0.80 | 0.82 | 0.96 | 1.78 |
| 1000, outlined, still | 1.48 | 1.63 | 1.86 | 1.16 |
| 1000, outlined, moving | 1.54 | 1.64 | 1.88 | 1.15 |
| 1000, outlined, changing | 1.55 | 1.63 | 1.87 | 1.56 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 2.63 | 6.42 | 2.81 | 6.84 |
| 200, moving | 2.84 | 6.54 | 2.78 | 6.70 |
| 200, changing | 3.31 | 6.88 | 3.23 | 7.48 |
| 200, outlined, still | 9.85 | 15.98 | 10.32 | 6.56 |
| 200, outlined, moving | 10.49 | 17.14 | 10.14 | 6.46 |
| 200, outlined, changing | 11.78 | 18.49 | 12.29 | 7.92 |
| 1000, still | 11.01 | 25.82 | 10.88 | 29.38 |
| 1000, moving | 10.95 | 25.80 | 11.12 | 28.61 |
| 1000, changing | 13.95 | 32.75 | 14.07 | 34.57 |
| 1000, outlined, still | 28.46 | 58.29 | 25.79 | 27.51 |
| 1000, outlined, moving | 28.30 | 60.65 | 25.67 | 26.93 |
| 1000, outlined, changing | 33.67 | 69.64 | 32.39 | 31.91 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 22.5 | 23.5 | 28.2 | 76.8 |
| 200, outlined | 42.2 | 40.7 | 29.5 | 75.1 |
| 1000 | 75.9 | 95.9 | 116.4 | 388.1 |
| 1000, outlined | 115.5 | 132.8 | 165.4 | 466.5 |
