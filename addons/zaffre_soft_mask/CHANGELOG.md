# Changelog

## 0.1.0

First release, ported from [unity-softmask-msdf](https://github.com/zaffre001/unity-softmask-msdf).

- `SoftMask`: rounded rectangles with a radius per corner, ellipses, holes, picture masks from any channel, edge blur, texture blur, inset, and a raycast filter.
- `LiquidGlass`: a glass panel that reads the screen, with bevel, refraction, blur, dispersion, tint and rim. The Unity version needed a picture to point at; this one does not.
- Up to 63 masks at once, nesting two deep, through one slot table texture, so moving a mask changes no material and items under one mask still batch.
- `soft_mask.gdshaderinc` for shaders of your own.
