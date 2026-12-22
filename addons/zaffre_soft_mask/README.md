# Soft Mask

Cuts `Control` nodes to rounded rectangles, ellipses, holes or pictures, with smooth or blurred edges. Also draws liquid glass panels.

Godot 4.8 or newer. Copy this folder into your project's `addons`, then turn **Soft Mask** on in **Project > Project Settings > Plugins**.

It adds two nodes:

- `SoftMask` — everything under it is cut to its shape.
- `LiquidGlass` — a panel that bends what is behind it at its edges.

## SoftMask

| Property | Default | Does |
|---|---|---|
| `shape` | `RECTANGLE` | `RECTANGLE`, `ELLIPSE` or `NONE`. With `NONE` only the picture cuts |
| `radius` | `24.0` | Corner radius in pixels. `SoftMask.PILL` makes a pill or a circle |
| `per_corner` | `false` | Use `corner_radii` instead of `radius` |
| `corner_radii` | `(24, 24, 24, 24)` | Top left, top right, bottom right, bottom left, as CSS writes them |
| `inset` | `0.0` | Moves the shape inwards on every side. Negative makes it larger |
| `edge_blur` | `0.0` | Width in pixels of a fade that rises from the border inwards |
| `invert` | `false` | Keeps only what is outside the shape: a hole |
| `texture` | `null` | A picture to multiply the shape by. An `AtlasTexture` is read from its region alone |
| `uv_rect` | `(0, 0, 1, 1)` | Which part of the picture fills the rectangle of the mask |
| `channel` | `ALPHA` | `ALPHA`, `RED`, `GREEN` or `BLUE` |
| `texture_blur` | `0.0` | Blurs the picture over about this width, baked once into a small texture |
| `raycast_filter` | `true` | Parts of this node that are cut away take no clicks |

```gdscript
is_masking           # is it masking now? With too many masks on, one that found no slot stays off
slot                 # the slot it writes to, or -1
is_point_visible_local(point)   # true where the mask leaves something, in this node's space
is_point_visible(point)         # the same in global (canvas) space
```

- The shape is a distance field, not a picture, so the edge stays one screen pixel wide at any scale or rotation, and no extra viewport is drawn.
- Masks nest two deep: the innermost two count. Up to 63 can be on at once; past that a mask stays off and says so in the console.
- Items under the same pair of masks share one material, so they still batch. Moving a mask rewrites only a small table texture.
- A node that carries a `ShaderMaterial` of its own keeps it, and is cut too once that shader includes `shaders/soft_mask.gdshaderinc`. The file's own header says what to add. The mask draws it with a copy of its material: after changing a parameter, call `mask.notify_material_changed(node)`.
- A `SubViewport`, a window or a popup menu under a mask is not cut; it is drawn on its own.

## LiquidGlass

| Property | Default | Does |
|---|---|---|
| `radius`, `per_corner`, `corner_radii` | `32.0` | The shape, as for `SoftMask` |
| `bevel` | `28.0` | Width in pixels of the curved edge. The glass bends most here |
| `refraction` | `40.0` | How far what is behind is shifted at the border, in the panel's own pixels. Negative bends the other way |
| `blur` | `0.0` | Blur of what shows through, in mip levels of the screen copy; each one doubles it, and it grows with the panel's scale |
| `dispersion` | `0.0` | How much the colours split where the glass bends |
| `tint` | `(1, 1, 1, 0)` | Colour laid over what shows through; its alpha is how much |
| `rim` | `0.35` | A light edge along the rim, as a part of the bevel |

`get_panel()` hands back the `ColorRect` the glass shader draws on, which a `SoftMask` above cuts like anything else.

- The panel copies the screen into the back buffer right before it draws. With `blur` at 0 only the rectangle it reaches for is copied; with a blur the whole viewport is copied, because the blur reads the smaller mipmaps of the copy.
- It bends what was drawn before it, another glass panel included, so give it something behind and above to bend.
- To cut the content of a panel to the same shape, put that content under a `SoftMask` with the same radius.

[Full documentation and pictures](https://github.com/zaffre001/godot-softmask-msdf) · MIT
