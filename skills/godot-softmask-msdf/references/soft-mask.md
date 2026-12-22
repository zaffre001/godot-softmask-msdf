# SoftMask and LiquidGlass

`addons/zaffre_soft_mask`, Godot 4.8 or newer. Both are `@tool` scripts, so what they do shows in the editor.

## SoftMask

A bare `Control`. It draws nothing of its own; everything under it in the tree is cut to its shape, children added later included.

```gdscript
var mask := SoftMask.new()
mask.position = Vector2(40, 40)
mask.size = Vector2(320, 200)
mask.radius = 24.0
add_child(mask)
mask.add_child(panel)       # panel and everything under it is cut
```

### Shape

| Property | Type | Default | Does |
|---|---|---|---|
| `shape` | `MaskShape` | `RECTANGLE` | `RECTANGLE`, `ELLIPSE`, `NONE`. `NONE` leaves only `texture` to cut |
| `radius` | `float` | `24.0` | Corner radius in pixels. Past half the shorter side it becomes a pill or circle |
| `per_corner` | `bool` | `false` | Use `corner_radii` instead of `radius` |
| `corner_radii` | `Vector4` | `(24, 24, 24, 24)` | Top left, top right, bottom right, bottom left — the order CSS `border-radius` uses |
| `inset` | `float` | `0.0` | Moves the shape inwards on every side. Negative makes it larger |
| `edge_blur` | `float` | `0.0` | Width in pixels of a fade that rises from the border inwards, on every side |
| `invert` | `bool` | `false` | Keeps only what is outside the shape: a hole |

`SoftMask.PILL` (`1e5`) as a radius always gives a pill or a circle, whatever the size.

### Picture

| Property | Type | Default | Does |
|---|---|---|---|
| `texture` | `Texture2D` | `null` | Multiplied on top of the shape, stretched to the mask's rectangle. An `AtlasTexture` is read from its region alone |
| `uv_rect` | `Rect2` | `(0, 0, 1, 1)` | Which part of the picture fills the rectangle. Outside the picture nothing is left |
| `channel` | `MaskChannel` | `ALPHA` | `ALPHA`, `RED`, `GREEN`, `BLUE` |
| `texture_blur` | `float` | `0.0` | Blurs the picture over about this width in pixels |

A blur above about one texel is baked once into a small texture with two passes in a `SubViewport`, and again only when the picture, the channel, the blur or the mask's size changes. It is ready one or two frames later; until then the picture is used sharp.

### Input

| Property | Type | Default | Does |
|---|---|---|---|
| `raycast_filter` | `bool` | `true` | Parts of this node that are cut away take no clicks |

Godot asks only the node under the pointer whether a point is inside it, never its ancestors. So `raycast_filter` covers the `SoftMask` node itself. For children, do it by hand:

```gdscript
func _has_point(point: Vector2) -> bool:
    return Rect2(Vector2.ZERO, size).has_point(point) and mask.is_point_visible(get_global_transform() * point)
```

### Read-only and methods

```gdscript
mask.is_masking                       # false when no slot was free
mask.slot                             # the slot it writes to, or -1
mask.is_point_visible_local(point)    # true where the mask leaves something, in this node's space
mask.is_point_visible(point)          # the same, in global (canvas) space
mask.notify_material_changed(item)    # after giving a node under it another ShaderMaterial, or changing a parameter of the one it has
```

### How it draws

- The shape is a distance field, so the edge is one screen pixel wide at any scale or rotation, and no viewport is needed.
- Per-mask values (transform, rectangle, radii, blur, channel) live in a small table texture, one column per slot. Moving a mask rewrites that texture and touches no material, so batches hold.
- Items under the same pair of masks share one `ShaderMaterial`. One material per (inner slot, outer slot, inner picture, outer picture).
- Masks nest two deep: the innermost two apply. 63 can be on at once; past that `is_masking` is false and a warning is pushed.
- A mask takes its material off a node when the node leaves it or the mask leaves the tree.

### Recipes

```gdscript
# A list that fades out at its edges
mask.radius = 12.0
mask.edge_blur = 34.0

# A spotlight: a hole over a dark panel, and clicks pass through the hole
mask.shape = SoftMask.MaskShape.ELLIPSE
mask.invert = true
mask.inset = 40.0

# An avatar cut to a circle
mask.radius = SoftMask.PILL

# A shape from art
mask.shape = SoftMask.MaskShape.NONE
mask.texture = badge
mask.channel = SoftMask.MaskChannel.ALPHA
```

## LiquidGlass

A `Control` that bends what is behind it at its edges. It reads the screen, so it bends whatever happens to be behind it; there is no background to point it at.

| Property | Type | Default | Does |
|---|---|---|---|
| `radius`, `per_corner`, `corner_radii` | | `32.0` | The shape, as for `SoftMask` |
| `bevel` | `float` | `28.0` | Width in pixels of the curved edge. The glass bends most here |
| `refraction` | `float` | `40.0` | How far what is behind is shifted at the border, in the panel's own pixels. Negative bends the other way |
| `blur` | `float` | `0.0` | Blur of what shows through, in mip levels of the screen copy (0 to 8); each one doubles it, and it grows with the panel's scale |
| `dispersion` | `float` | `0.0` | How much the colours split where the glass bends (0 to 1) |
| `tint` | `Color` | `(1, 1, 1, 0)` | Laid over what shows through; its alpha is how much |
| `rim` | `float` | `0.35` | A light edge along the rim, as a part of the bevel |

`glass.get_panel()` hands back the internal `ColorRect` the shader draws on. A `SoftMask` above the glass cuts it like anything else.

- It puts a `BackBufferCopy` in front of its panel. With `blur` at 0 only the rectangle it reaches for is copied; with a blur the whole viewport is copied, because the blur reads the smaller mipmaps of the copy and those are made from the whole buffer. So a blurred panel costs a full-screen copy.
- It bends what was drawn before it, other glass panels included: put it after the background in the tree, and leave room around it. At the edge of the screen there is nothing to bend, so the last row of pixels is repeated.
- To cut a panel's content to the same shape, put that content under a `SoftMask` with the same radius.

## Masks in a shader of your own

A node with its own `ShaderMaterial` keeps it, and the mask leaves it alone unless that shader asks to be masked:

```glsl
shader_type canvas_item;

#include "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"

varying vec4 zf_coords;

void vertex() {
	zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX);
}

void fragment() {
	COLOR = my_colour();
	COLOR.a *= zf_mask_alpha(zf_coords);
}
```

The include declares `zf_mask_slots`, `zf_mask_tex0`, `zf_mask_tex1` and `zf_mask_table`. The mask looks for `zf_mask_slots`; when it finds it, it makes one copy of the material per pair of masks and sets the slots on the copy, leaving the original alone. After changing a parameter of the original, call `mask.notify_material_changed(item)` and the copy follows. `duplicate()` on such a node takes the copy along, so give the duplicate the original material when it goes outside the mask; nodes without a `ShaderMaterial` have nothing to take back. Outside any mask the slots are 0 and nothing is cut, so the same shader works unmasked.

**Do not assign a soft mask material to a node yourself.** The mask hands them out and takes them back.
