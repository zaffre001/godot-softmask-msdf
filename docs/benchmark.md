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
| Main thread, moving, ms | 1.2 to 1.4 | 1.4 to 1.6 | 1.8 to 2.7 | 1.6 |
| Main thread, a new text every frame, ms | 22 to 29 | 23 to 28 | 35 to 46 | 83 to 97 |
| From making them to the first frame drawn, ms | 73 to 93 | 97 to 147 | 128 to 172 | 283 to 362 |

- **Draw calls.** Plain, all four batch. An outline splits a `Label` or a `RichTextLabel` into two passes, one for the outline and one for the face, so 1,000 outlined texts take 2,000 calls. Godot's MSDF labels batch with their outlines on Compatibility, and split like the others on Forward+ and Mobile, which keep the outline width in the batch. MSDF Text draws outline and face in one pass and carries the outline in an instance uniform, so it takes one call on all three.
- **Standing still and moving.** The four cost the main thread about the same. A text that does not change costs nothing on the main thread, and moving one costs about a microsecond. Before 0.1.5, every MSDF Text ran `_process` every frame for its light effect, effect or not. That cost 1,000 still texts 0.8 ms a frame, and they now take no more than the others.
- **Changing the text.** This is where MSDF Text is slow. A new text is laid out again, and the layout is GDScript: about 0.1 ms for a line such as "Gold 1,250", three to four times what a `Label` takes. Before 0.1.7 it took 0.16 ms, six to seven times a `Label`: 1,000 texts took 156 to 172 ms a frame, and now take 83 to 97. (0.1.7 took 98 to 102 when it was measured; run side by side, 0.1.8 is no faster on texts this short, so that difference is the machine.) Making a text and drawing it the first time takes about 0.3 ms, against about 0.1 ms. So for hundreds of numbers that change every frame, `Label` is still the cheaper node. MSDF Text suits texts that change now and then, and it costs nothing while they don't.
- **Render CPU.** On Compatibility, 1,000 outlined MSDF Texts took 6.6 ms against 33.7 ms for `Label`s, because they draw in one call rather than 2,000. Plain, MSDF Text took a little more than a `Label` (7.2 ms against 5.8 ms). On Forward+ and Mobile this column is many times smaller, so it does not measure the same work there, but it shows the same pattern: plain, MSDF Text takes about one and a half times what a `Label` does, and outlined, about half. Do not compare this column across renderers.
- **GPU.** On the software GPU, a distance field costs more per pixel than a bitmap: plain, 1,000 MSDF Texts took 24 to 29 ms, Godot's MSDF labels 27 to 38, and `Label`s 11 to 17. Outlined, MSDF Text took 24 to 29 ms, no more than outlined `Label`s (27 to 42) and less than half of what Godot's MSDF labels took (60 to 69), because it draws outline and face in one pass and they draw two. A real GPU spends far less on this shader arithmetic, so take only the comparison between kinds from this column, and even that loosely.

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
| 200, still | 8.31 | 13.01 | 8.32 | 10.26 |
| 200, moving | 8.38 | 13.09 | 8.14 | 9.84 |
| 200, changing | 13.96 | 18.05 | 16.19 | 29.78 |
| 200, outlined, still | 20.49 | 19.42 | 20.90 | 11.30 |
| 200, outlined, moving | 21.85 | 19.80 | 22.68 | 10.62 |
| 200, outlined, changing | 29.07 | 27.98 | 27.32 | 32.29 |
| 1000, still | 20.86 | 42.40 | 22.62 | 33.51 |
| 1000, moving | 21.66 | 43.55 | 25.12 | 34.94 |
| 1000, changing | 54.66 | 79.11 | 72.81 | 136.85 |
| 1000, outlined, still | 47.25 | 72.46 | 45.21 | 32.87 |
| 1000, outlined, moving | 47.61 | 78.39 | 50.51 | 35.12 |
| 1000, outlined, changing | 80.58 | 122.06 | 95.37 | 121.76 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.11 | 0.12 | 0.12 | 0.10 |
| 200, moving | 0.35 | 0.42 | 0.49 | 0.31 |
| 200, changing | 5.09 | 4.80 | 7.25 | 18.13 |
| 200, outlined, still | 0.12 | 0.11 | 0.12 | 0.10 |
| 200, outlined, moving | 0.46 | 0.42 | 0.67 | 0.34 |
| 200, outlined, changing | 5.90 | 5.66 | 8.33 | 19.88 |
| 1000, still | 0.12 | 0.13 | 0.12 | 0.12 |
| 1000, moving | 1.43 | 1.61 | 2.68 | 1.64 |
| 1000, changing | 28.69 | 28.29 | 45.85 | 97.05 |
| 1000, outlined, still | 0.12 | 0.12 | 0.10 | 0.11 |
| 1000, outlined, moving | 1.61 | 1.67 | 2.76 | 1.60 |
| 1000, outlined, changing | 30.40 | 29.18 | 45.62 | 83.73 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 1.40 | 1.42 | 1.49 | 1.52 |
| 200, moving | 1.33 | 1.41 | 1.37 | 1.33 |
| 200, changing | 1.54 | 1.52 | 1.59 | 1.90 |
| 200, outlined, still | 10.23 | 2.34 | 10.81 | 1.65 |
| 200, outlined, moving | 10.78 | 2.40 | 11.64 | 1.58 |
| 200, outlined, changing | 11.13 | 2.73 | 7.79 | 2.06 |
| 1000, still | 5.81 | 6.19 | 7.72 | 7.20 |
| 1000, moving | 5.54 | 6.23 | 7.82 | 6.87 |
| 1000, changing | 8.09 | 8.59 | 8.81 | 9.39 |
| 1000, outlined, still | 33.65 | 10.78 | 32.63 | 6.59 |
| 1000, outlined, moving | 33.41 | 10.99 | 34.73 | 6.77 |
| 1000, outlined, changing | 28.71 | 13.80 | 27.00 | 8.39 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 4.59 | 9.06 | 4.69 | 6.83 |
| 200, moving | 4.27 | 9.03 | 4.26 | 6.46 |
| 200, changing | 5.11 | 9.53 | 5.28 | 7.92 |
| 200, outlined, still | 16.08 | 15.65 | 16.52 | 7.29 |
| 200, outlined, moving | 16.88 | 15.56 | 17.57 | 6.84 |
| 200, outlined, changing | 18.57 | 18.50 | 14.86 | 8.44 |
| 1000, still | 16.79 | 37.83 | 18.10 | 29.14 |
| 1000, moving | 15.92 | 37.48 | 17.80 | 28.86 |
| 1000, changing | 21.47 | 46.37 | 22.07 | 35.40 |
| 1000, outlined, still | 42.26 | 68.63 | 40.72 | 28.65 |
| 1000, outlined, moving | 41.57 | 71.95 | 43.06 | 29.50 |
| 1000, outlined, changing | 45.95 | 88.42 | 45.02 | 34.19 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 24.4 | 35.5 | 41.0 | 64.3 |
| 200, outlined | 50.1 | 42.4 | 45.1 | 59.6 |
| 1000 | 93.4 | 146.9 | 168.1 | 362.4 |
| 1000, outlined | 119.9 | 186.3 | 148.7 | 290.2 |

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
| 200, still | 9.59 | 12.18 | 7.99 | 10.61 |
| 200, moving | 9.03 | 12.31 | 8.72 | 11.01 |
| 200, changing | 12.37 | 15.45 | 14.65 | 28.32 |
| 200, outlined, still | 15.48 | 21.64 | 16.76 | 10.72 |
| 200, outlined, moving | 16.49 | 23.24 | 15.83 | 10.94 |
| 200, outlined, changing | 21.88 | 29.37 | 24.72 | 26.90 |
| 1000, still | 17.30 | 34.35 | 17.86 | 30.85 |
| 1000, moving | 19.27 | 35.77 | 19.21 | 34.05 |
| 1000, changing | 43.31 | 63.51 | 56.72 | 126.02 |
| 1000, outlined, still | 41.13 | 70.12 | 40.53 | 30.82 |
| 1000, outlined, moving | 42.09 | 68.99 | 41.14 | 33.34 |
| 1000, outlined, changing | 73.88 | 101.34 | 90.44 | 114.84 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.12 | 0.10 | 0.11 | 0.10 |
| 200, moving | 0.29 | 0.33 | 0.40 | 0.28 |
| 200, changing | 3.74 | 3.56 | 5.72 | 15.75 |
| 200, outlined, still | 0.10 | 0.10 | 0.10 | 0.10 |
| 200, outlined, moving | 0.34 | 0.39 | 0.47 | 0.28 |
| 200, outlined, changing | 4.50 | 4.68 | 6.51 | 14.89 |
| 1000, still | 0.11 | 0.13 | 0.12 | 0.11 |
| 1000, moving | 1.21 | 1.43 | 1.83 | 1.55 |
| 1000, changing | 22.19 | 23.18 | 34.96 | 86.69 |
| 1000, outlined, still | 0.14 | 0.13 | 0.14 | 0.12 |
| 1000, outlined, moving | 1.68 | 1.62 | 2.60 | 1.53 |
| 1000, outlined, changing | 27.87 | 23.90 | 45.31 | 78.83 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.15 | 0.14 | 0.14 | 0.14 |
| 200, moving | 0.13 | 0.14 | 0.16 | 0.14 |
| 200, changing | 0.13 | 0.13 | 0.17 | 0.18 |
| 200, outlined, still | 0.26 | 0.27 | 0.38 | 0.13 |
| 200, outlined, moving | 0.28 | 0.29 | 0.30 | 0.13 |
| 200, outlined, changing | 0.28 | 0.28 | 0.31 | 0.16 |
| 1000, still | 0.56 | 0.85 | 0.79 | 0.85 |
| 1000, moving | 0.61 | 0.88 | 0.93 | 0.99 |
| 1000, changing | 0.75 | 0.89 | 1.03 | 1.13 |
| 1000, outlined, still | 1.77 | 1.70 | 2.13 | 0.87 |
| 1000, outlined, moving | 1.77 | 1.66 | 2.05 | 0.92 |
| 1000, outlined, changing | 1.77 | 1.52 | 2.07 | 1.02 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 3.33 | 6.40 | 2.74 | 5.29 |
| 200, moving | 2.92 | 6.35 | 2.81 | 5.44 |
| 200, changing | 3.15 | 6.40 | 3.32 | 6.66 |
| 200, outlined, still | 9.43 | 15.43 | 10.33 | 5.35 |
| 200, outlined, moving | 9.93 | 16.49 | 9.43 | 5.43 |
| 200, outlined, changing | 10.87 | 18.13 | 11.80 | 6.31 |
| 1000, still | 10.90 | 27.19 | 11.20 | 23.91 |
| 1000, moving | 11.49 | 27.37 | 10.66 | 25.57 |
| 1000, changing | 14.17 | 33.11 | 14.35 | 31.60 |
| 1000, outlined, still | 30.70 | 60.52 | 29.96 | 23.75 |
| 1000, outlined, moving | 30.14 | 58.07 | 28.34 | 24.63 |
| 1000, outlined, changing | 35.51 | 67.83 | 34.84 | 28.54 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 27.7 | 20.9 | 27.3 | 58.8 |
| 200, outlined | 42.0 | 36.5 | 35.7 | 52.2 |
| 1000 | 73.2 | 97.0 | 128.0 | 305.0 |
| 1000, outlined | 164.6 | 173.6 | 152.7 | 355.2 |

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
| 200, still | 7.89 | 12.11 | 9.23 | 12.09 |
| 200, moving | 8.35 | 13.23 | 9.55 | 11.97 |
| 200, changing | 13.05 | 18.99 | 16.28 | 30.17 |
| 200, outlined, still | 16.93 | 22.93 | 15.08 | 10.85 |
| 200, outlined, moving | 17.83 | 23.69 | 15.39 | 12.02 |
| 200, outlined, changing | 21.72 | 28.08 | 23.99 | 29.17 |
| 1000, still | 17.04 | 36.38 | 17.93 | 31.35 |
| 1000, moving | 18.22 | 37.38 | 20.17 | 33.30 |
| 1000, changing | 46.99 | 66.55 | 62.70 | 120.73 |
| 1000, outlined, still | 36.23 | 69.22 | 38.05 | 30.69 |
| 1000, outlined, moving | 36.85 | 72.27 | 38.69 | 30.88 |
| 1000, outlined, changing | 69.00 | 105.79 | 91.74 | 119.83 |

**Main thread, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.09 | 0.12 | 0.11 | 0.11 |
| 200, moving | 0.27 | 0.38 | 0.51 | 0.34 |
| 200, changing | 4.03 | 4.83 | 6.38 | 16.70 |
| 200, outlined, still | 0.11 | 0.11 | 0.09 | 0.10 |
| 200, outlined, moving | 0.40 | 0.41 | 0.41 | 0.34 |
| 200, outlined, changing | 4.41 | 4.37 | 6.32 | 16.08 |
| 1000, still | 0.11 | 0.15 | 0.11 | 0.11 |
| 1000, moving | 1.20 | 1.58 | 2.27 | 1.56 |
| 1000, changing | 25.17 | 24.49 | 40.19 | 82.87 |
| 1000, outlined, still | 0.12 | 0.13 | 0.12 | 0.13 |
| 1000, outlined, moving | 1.38 | 1.64 | 2.35 | 1.44 |
| 1000, outlined, changing | 25.75 | 26.74 | 45.58 | 82.69 |

**Render CPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 0.12 | 0.17 | 0.20 | 0.18 |
| 200, moving | 0.12 | 0.19 | 0.20 | 0.17 |
| 200, changing | 0.15 | 0.19 | 0.21 | 0.24 |
| 200, outlined, still | 0.33 | 0.33 | 0.28 | 0.14 |
| 200, outlined, moving | 0.32 | 0.32 | 0.28 | 0.18 |
| 200, outlined, changing | 0.28 | 0.28 | 0.33 | 0.20 |
| 1000, still | 0.61 | 1.01 | 1.01 | 1.01 |
| 1000, moving | 0.65 | 0.98 | 1.09 | 1.06 |
| 1000, changing | 0.89 | 0.98 | 1.25 | 1.10 |
| 1000, outlined, still | 1.57 | 1.75 | 1.99 | 0.88 |
| 1000, outlined, moving | 1.56 | 1.68 | 1.98 | 0.91 |
| 1000, outlined, changing | 1.64 | 1.69 | 2.09 | 0.97 |

**GPU, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200, still | 2.68 | 6.18 | 3.05 | 5.87 |
| 200, moving | 2.65 | 6.70 | 2.94 | 5.83 |
| 200, changing | 3.18 | 7.51 | 3.51 | 6.74 |
| 200, outlined, still | 10.34 | 16.05 | 9.24 | 5.26 |
| 200, outlined, moving | 10.71 | 16.71 | 9.19 | 5.86 |
| 200, outlined, changing | 10.87 | 17.38 | 11.28 | 6.76 |
| 1000, still | 10.58 | 28.72 | 10.96 | 24.21 |
| 1000, moving | 10.48 | 28.34 | 10.90 | 24.55 |
| 1000, changing | 14.38 | 34.19 | 14.64 | 30.35 |
| 1000, outlined, still | 26.90 | 59.56 | 28.09 | 23.67 |
| 1000, outlined, moving | 26.60 | 61.02 | 26.71 | 22.70 |
| 1000, outlined, changing | 33.21 | 69.22 | 34.98 | 29.70 |

**From making the nodes to their first frame drawn, ms**

| Texts | Label | Label, Godot's MSDF | RichTextLabel | MSDF Text |
|---|---|---|---|---|
| 200 | 21.5 | 25.9 | 33.6 | 73.1 |
| 200, outlined | 41.1 | 38.4 | 36.1 | 40.9 |
| 1000 | 79.6 | 100.2 | 171.7 | 282.8 |
| 1000, outlined | 127.8 | 151.3 | 145.2 | 247.0 |
