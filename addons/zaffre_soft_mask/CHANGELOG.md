# Changelog

## 0.1.2

Fixes from a review of the whole addon.

- Masks and glass panels follow when they or their parents move, and glass follows a camera or a `CanvasLayer` as well. They
  stayed where they were until something else changed.
- All masks are written before the table is uploaded, once a frame. Every mask but the first was a frame late, and a new one
  showed its content uncut for a frame.
- A picture mask shows a changed `AtlasTexture` region, masks nested in it follow when its picture changes, and a blur that was
  interrupted by leaving the tree is made when the mask comes back.
- Popup menus and windows under a mask are left alone; the list of an `OptionButton` opened empty.
- Children can be freed without errors, and are forgotten. Materials and blurred pictures nothing uses are dropped.
- Nodes with no material of their own are given the mask's in the rendering server and not in their `material` property, so a
  `duplicate()` of one is not cut outside the mask.
- A text whose effect or sprite sheet changed under a mask keeps the new one when it leaves.
- Changed parameters of a material of your own reach the copy the mask draws with, after `notify_material_changed(node)`.
- `LiquidGlass` under a mask reacts to its settings, and a panel shows the glass panels behind it.

## 0.1.1

- `LiquidGlass` bends, blurs and copies the screen in its own pixels, as its bevel already was. Refraction and the margin
  of the screen copy were taken as screen pixels and the blur as mip levels of the screen, so a scaled panel, or any panel
  in a window stretched over a larger screen, bent and blurred less than its size asked for: at twice the size it bent
  just as far and blurred just as wide.

## 0.1.0

First release, ported from [unity-softmask-msdf](https://github.com/zaffre001/unity-softmask-msdf).

- `SoftMask`: rounded rectangles with a radius per corner, ellipses, holes, picture masks from any channel, edge blur, texture blur, inset, and a raycast filter.
- `LiquidGlass`: a glass panel that reads the screen, with bevel, refraction, blur, dispersion, tint and rim. The Unity version needed a picture to point at; this one does not.
- Up to 63 masks at once, nesting two deep, through one slot table texture, so moving a mask changes no material and items under one mask still batch.
- `soft_mask.gdshaderinc` for shaders of your own.
