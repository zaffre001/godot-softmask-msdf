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
| Main thread, moving, ms | 1.3 to 1.6 | 1.5 to 1.7 | 2.2 to 2.8 | 1.5 to 1.9 |
| Main thread, a new text every frame, ms | 23 to 26 | 21 to 28 | 35 to 44 | 98 to 102 |
| From making them to the first frame drawn, ms | 96 to 102 | 103 to 114 | 129 to 151 | 250 to 370 |

- **Draw calls.** Plain, all four batch. An outline splits a `Label` or a `RichTextLabel` into two passes, one for the outline and one for the face, so 1,000 outlined texts take 2,000 calls. Godot's MSDF labels batch with their outlines on Compatibility, and split like the others on Forward+ and Mobile, which keep the outline width in the batch. MSDF Text draws outline and face in one pass and carries the outline in an instance uniform, so it takes one call on all three.
- **Standing still and moving.** The four cost the main thread about the same. A text that does not change costs nothing on the main thread, and moving one costs about a microsecond. Before 0.1.5, every MSDF Text ran `_process` every frame for its light effect, effect or not. That cost 1,000 still texts 0.8 ms a frame, and they now take no more than the others.
- **Changing the text.** This is where MSDF Text is slow. A new text is laid out again, and the layout is GDScript: about 0.1 ms for a line such as "Gold 1,250", about four times what a `Label` takes. Before 0.1.7 it took 0.16 ms, six to seven times a `Label`: 1,000 texts took 156 to 172 ms a frame, and now take 98 to 102. Making a text and drawing it the first time takes about 0.3 ms, against about 0.1 ms. So for hundreds of numbers that change every frame, `Label` is still the cheaper node. MSDF Text suits texts that change now and then, and it costs nothing while they don't.
- **Render CPU.** On Compatibility, 1,000 outlined MSDF Texts took 10.2 ms against 32.5 ms for `Label`s, because they draw in one call rather than 2,000. Plain, MSDF Text took a little more than a `Label` (9.2 ms against 7.3 ms); its letters are four-point primitives, where a `Label`'s are rectangles. On Forward+ and Mobile this column is many times smaller, so it does not measure the same work there, but it shows the same pattern: plain, MSDF Text takes about twice what a `Label` does, and outlined, about three quarters. Do not compare this column across renderers.
- **GPU.** On the software GPU, a distance field costs more per pixel than a bitmap: plain, 1,000 MSDF Texts took 29 to 31 ms, Godot's MSDF labels 27 to 32, and `Label`s 11 to 18. Outlined, MSDF Text took 28 to 33 ms, no more than outlined `Label`s (30 to 41) and about half of what Godot's MSDF labels took (60 to 67), because it draws outline and face in one pass and they draw two. A real GPU spends far less on this shader arithmetic, so take only the comparison between kinds from this column, and even that loosely.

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
| 200, still | 7.32 | 10.24 | 8.06 | 11.15 |
| 200, moving | 7.01 | 10.65 | 8.37 | 12.48 |
| 200, changing | 11.52 | 16.26 | 16.32 | 31.03 |
| 200, outlined, still | 18.21 | 15.99 | 21.53 | 10.64 |
| 200, outlined, moving | 18.76 | 17.06 | 21.91 | 10.58 |
| 200, outlined, changing | 26.25 | 24.18 | 30.66 | 30.91 |
| 1000, still | 22.42 | 36.30 | 21.17 | 34.29 |
| 1000, moving | 22.23 | 39.81 | 22.94 | 33.20 |
| 1000, changing | 47.89 | 64.34 | 58.97 | 140.80 |
| 1000, outlined, still | 45.75 | 71.57 | 43.01 | 37.16 |
| 1000, outlined, moving | 45.45 | 71.45 | 44.04 | 37.62 |
| 1000, outlined, changing | 77.26 | 111.53 | 96.00 | 141.36 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.09 | 0.08 | 0.10 | 0.12 |
| 200, moving | 0.29 | 0.26 | 0.49 | 0.45 |
| 200, changing | 3.82 | 4.09 | 7.09 | 18.38 |
| 200, outlined, still | 0.09 | 0.08 | 0.15 | 0.10 |
| 200, outlined, moving | 0.38 | 0.34 | 0.67 | 0.30 |
| 200, outlined, changing | 5.33 | 4.56 | 8.12 | 18.29 |
| 1000, still | 0.13 | 0.10 | 0.11 | 0.12 |
| 1000, moving | 1.35 | 1.45 | 2.33 | 1.50 |
| 1000, changing | 23.49 | 21.02 | 35.27 | 98.46 |
| 1000, outlined, still | 0.11 | 0.10 | 0.11 | 0.12 |
| 1000, outlined, moving | 1.49 | 1.55 | 2.63 | 1.58 |
| 1000, outlined, changing | 28.75 | 25.27 | 45.63 | 99.15 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 1.28 | 1.03 | 1.32 | 2.12 |
| 200, moving | 1.07 | 1.18 | 1.32 | 2.38 |
| 200, changing | 1.19 | 1.31 | 1.59 | 2.55 |
| 200, outlined, still | 9.01 | 1.76 | 10.91 | 1.97 |
| 200, outlined, moving | 9.24 | 1.98 | 11.00 | 1.88 |
| 200, outlined, changing | 10.02 | 2.29 | 10.99 | 2.52 |
| 1000, still | 7.34 | 5.28 | 7.12 | 9.20 |
| 1000, moving | 6.74 | 5.70 | 7.16 | 8.28 |
| 1000, changing | 7.20 | 6.82 | 6.83 | 12.39 |
| 1000, outlined, still | 32.50 | 9.75 | 26.20 | 10.21 |
| 1000, outlined, moving | 31.43 | 9.84 | 25.80 | 9.72 |
| 1000, outlined, changing | 26.24 | 12.19 | 28.95 | 12.17 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 4.06 | 7.14 | 4.26 | 7.38 |
| 200, moving | 3.67 | 7.46 | 4.37 | 8.16 |
| 200, changing | 4.45 | 8.89 | 5.40 | 8.93 |
| 200, outlined, still | 14.25 | 12.60 | 16.91 | 7.16 |
| 200, outlined, moving | 14.62 | 13.33 | 16.64 | 6.94 |
| 200, outlined, changing | 16.58 | 15.87 | 17.97 | 8.84 |
| 1000, still | 17.89 | 32.45 | 17.17 | 29.99 |
| 1000, moving | 16.67 | 34.09 | 16.48 | 27.80 |
| 1000, changing | 20.38 | 39.35 | 19.37 | 37.86 |
| 1000, outlined, still | 40.93 | 66.84 | 38.23 | 33.05 |
| 1000, outlined, moving | 39.67 | 65.79 | 37.28 | 32.08 |
| 1000, outlined, changing | 44.18 | 82.61 | 45.80 | 38.18 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 25.2 | 21.5 | 41.9 | 47.4 |
| 200, outlined | 41.0 | 33.0 | 35.6 | 63.6 |
| 1000 | 96.3 | 103.1 | 128.5 | 249.9 |
| 1000, outlined | 110.9 | 153.3 | 132.3 | 363.5 |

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
| 200, still | 9.10 | 12.64 | 9.18 | 12.43 |
| 200, moving | 9.27 | 13.18 | 9.19 | 13.07 |
| 200, changing | 14.11 | 18.23 | 15.68 | 32.11 |
| 200, outlined, still | 17.33 | 23.84 | 17.87 | 12.14 |
| 200, outlined, moving | 18.23 | 26.25 | 18.55 | 13.01 |
| 200, outlined, changing | 23.80 | 32.43 | 28.11 | 31.98 |
| 1000, still | 17.88 | 33.92 | 17.23 | 36.47 |
| 1000, moving | 20.02 | 38.46 | 20.17 | 38.46 |
| 1000, changing | 46.42 | 68.38 | 60.95 | 141.47 |
| 1000, outlined, still | 40.20 | 68.90 | 43.75 | 36.52 |
| 1000, outlined, moving | 42.75 | 71.91 | 47.21 | 37.13 |
| 1000, outlined, changing | 76.94 | 116.72 | 98.48 | 136.53 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.11 | 0.11 | 0.11 | 0.10 |
| 200, moving | 0.31 | 0.36 | 0.43 | 0.37 |
| 200, changing | 4.44 | 4.36 | 6.23 | 18.22 |
| 200, outlined, still | 0.11 | 0.12 | 0.12 | 0.10 |
| 200, outlined, moving | 0.41 | 0.46 | 0.58 | 0.33 |
| 200, outlined, changing | 5.22 | 5.67 | 7.74 | 18.16 |
| 1000, still | 0.11 | 0.12 | 0.12 | 0.13 |
| 1000, moving | 1.30 | 1.65 | 2.18 | 1.66 |
| 1000, changing | 24.73 | 26.52 | 38.67 | 98.16 |
| 1000, outlined, still | 0.15 | 0.12 | 0.15 | 0.14 |
| 1000, outlined, moving | 1.61 | 1.67 | 3.11 | 1.58 |
| 1000, outlined, changing | 30.07 | 30.03 | 50.29 | 94.39 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.14 | 0.16 | 0.21 | 0.26 |
| 200, moving | 0.13 | 0.15 | 0.17 | 0.25 |
| 200, changing | 0.15 | 0.15 | 0.18 | 0.32 |
| 200, outlined, still | 0.35 | 0.37 | 0.39 | 0.22 |
| 200, outlined, moving | 0.34 | 0.36 | 0.42 | 0.23 |
| 200, outlined, changing | 0.33 | 0.34 | 0.41 | 0.31 |
| 1000, still | 0.66 | 0.82 | 0.88 | 1.48 |
| 1000, moving | 0.72 | 0.94 | 1.01 | 1.53 |
| 1000, changing | 0.89 | 0.98 | 1.21 | 1.68 |
| 1000, outlined, still | 1.79 | 1.71 | 2.52 | 1.38 |
| 1000, outlined, moving | 1.79 | 1.67 | 2.45 | 1.34 |
| 1000, outlined, changing | 1.85 | 1.91 | 2.38 | 1.46 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.16 | 6.62 | 3.17 | 6.40 |
| 200, moving | 3.02 | 6.96 | 3.01 | 6.67 |
| 200, changing | 3.53 | 7.65 | 3.47 | 7.43 |
| 200, outlined, still | 10.56 | 16.83 | 10.74 | 6.24 |
| 200, outlined, moving | 11.06 | 18.39 | 10.92 | 6.65 |
| 200, outlined, changing | 11.59 | 19.43 | 12.99 | 7.33 |
| 1000, still | 11.13 | 26.97 | 10.58 | 28.59 |
| 1000, moving | 11.82 | 29.37 | 11.01 | 28.81 |
| 1000, changing | 14.41 | 34.26 | 14.60 | 34.97 |
| 1000, outlined, still | 29.87 | 59.56 | 31.84 | 28.50 |
| 1000, outlined, moving | 30.84 | 60.47 | 32.14 | 27.93 |
| 1000, outlined, changing | 35.54 | 75.73 | 36.06 | 34.10 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 23.9 | 21.6 | 33.6 | 56.8 |
| 200, outlined | 42.8 | 41.1 | 35.9 | 62.6 |
| 1000 | 95.6 | 114.2 | 130.6 | 325.9 |
| 1000, outlined | 115.5 | 142.0 | 170.6 | 276.0 |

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
| 200, still | 8.78 | 13.14 | 9.11 | 13.57 |
| 200, moving | 9.55 | 13.63 | 9.28 | 13.82 |
| 200, changing | 13.61 | 17.29 | 17.43 | 34.08 |
| 200, outlined, still | 18.92 | 24.63 | 19.16 | 13.14 |
| 200, outlined, moving | 18.01 | 28.05 | 19.09 | 14.19 |
| 200, outlined, changing | 24.60 | 36.30 | 29.48 | 35.31 |
| 1000, still | 20.25 | 39.54 | 19.52 | 39.69 |
| 1000, moving | 22.02 | 39.74 | 23.02 | 43.93 |
| 1000, changing | 49.61 | 71.58 | 67.85 | 147.75 |
| 1000, outlined, still | 41.63 | 74.14 | 42.32 | 36.61 |
| 1000, outlined, moving | 44.80 | 77.46 | 45.10 | 38.22 |
| 1000, outlined, changing | 78.49 | 117.26 | 97.22 | 133.43 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.10 | 0.11 | 0.12 | 0.12 |
| 200, moving | 0.32 | 0.34 | 0.46 | 0.46 |
| 200, changing | 4.19 | 4.30 | 6.82 | 19.26 |
| 200, outlined, still | 0.13 | 0.13 | 0.13 | 0.11 |
| 200, outlined, moving | 0.41 | 0.53 | 0.67 | 0.42 |
| 200, outlined, changing | 5.34 | 6.63 | 8.59 | 20.02 |
| 1000, still | 0.16 | 0.15 | 0.13 | 0.14 |
| 1000, moving | 1.58 | 1.60 | 2.77 | 1.91 |
| 1000, changing | 26.39 | 27.79 | 44.34 | 102.23 |
| 1000, outlined, still | 0.15 | 0.15 | 0.15 | 0.14 |
| 1000, outlined, moving | 1.72 | 1.81 | 2.86 | 1.62 |
| 1000, outlined, changing | 30.17 | 29.15 | 48.76 | 91.68 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.14 | 0.16 | 0.18 | 0.29 |
| 200, moving | 0.14 | 0.16 | 0.17 | 0.31 |
| 200, changing | 0.14 | 0.15 | 0.21 | 0.38 |
| 200, outlined, still | 0.40 | 0.41 | 0.49 | 0.28 |
| 200, outlined, moving | 0.35 | 0.42 | 0.48 | 0.29 |
| 200, outlined, changing | 0.35 | 0.44 | 0.47 | 0.36 |
| 1000, still | 0.89 | 0.99 | 1.12 | 1.61 |
| 1000, moving | 0.94 | 0.98 | 1.32 | 1.71 |
| 1000, changing | 1.02 | 1.04 | 1.40 | 1.81 |
| 1000, outlined, still | 1.87 | 1.83 | 2.28 | 1.41 |
| 1000, outlined, moving | 1.89 | 1.92 | 2.30 | 1.40 |
| 1000, outlined, changing | 1.92 | 1.88 | 2.24 | 1.46 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.05 | 6.98 | 3.09 | 6.90 |
| 200, moving | 3.19 | 7.19 | 2.97 | 6.87 |
| 200, changing | 3.46 | 7.04 | 3.89 | 7.88 |
| 200, outlined, still | 11.56 | 17.13 | 11.64 | 6.75 |
| 200, outlined, moving | 10.90 | 19.46 | 11.23 | 7.20 |
| 200, outlined, changing | 12.05 | 21.30 | 13.38 | 8.15 |
| 1000, still | 12.50 | 31.49 | 11.90 | 30.97 |
| 1000, moving | 12.70 | 30.50 | 12.20 | 32.87 |
| 1000, changing | 15.38 | 35.73 | 15.29 | 36.77 |
| 1000, outlined, still | 30.73 | 64.10 | 31.24 | 28.47 |
| 1000, outlined, moving | 32.27 | 65.23 | 31.13 | 28.68 |
| 1000, outlined, changing | 37.15 | 77.45 | 36.13 | 33.80 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 26.0 | 25.3 | 41.8 | 73.1 |
| 200, outlined | 38.1 | 41.9 | 43.3 | 68.6 |
| 1000 | 101.7 | 113.8 | 150.7 | 370.4 |
| 1000, outlined | 117.2 | 175.2 | 156.9 | 341.3 |
