# Pictures the demo draws for itself, so the repository carries no binary art. They are written as SVG and rasterised when the
# demo starts, at a size well above what is shown, so they stay sharp when the demo is drawn large for the screenshots.
extends RefCounted

## A five-pointed star, white on nothing, for a picture mask.
static func star(size: int = 1024) -> ImageTexture:
	var points := PackedStringArray()
	for i in 10:
		var angle := -PI * 0.5 + float(i) * PI / 5.0
		var r := 0.47 if i % 2 == 0 else 0.47 * 0.42
		points.append("%.4f,%.4f" % [0.5 + cos(angle) * r, 0.53 + sin(angle) * r])
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1" viewBox="0 0 1 1">' + \
			'<polygon fill="#fff" points="%s"/></svg>' % " ".join(points)
	return _raster(svg, size)

## A coin, a gem and a heart side by side, for the pictures in a line of text.
static func icons() -> MsdfSpriteSheet:
	var cell := 256
	var svg := '''<svg xmlns="http://www.w3.org/2000/svg" width="3" height="1" viewBox="0 0 300 100">
	<circle cx="50" cy="50" r="42" fill="#d9921e"/>
	<circle cx="50" cy="50" r="33" fill="#ffcc38"/>
	<path d="M38 50 h24 M50 38 v24" stroke="#d9921e" stroke-width="7" stroke-linecap="round"/>
	<polygon points="150,8 182,50 150,92 118,50" fill="#33b4eb"/>
	<polygon points="150,8 150,92 118,50" fill="#5ce6ff"/>
	<polygon points="150,8 162,50 150,92 138,50" fill="#ffffff" fill-opacity="0.25"/>
	<path d="M250 88 C 210 62 206 42 210 32 C 216 14 242 12 250 34 C 258 12 284 14 290 32 C 294 42 290 62 250 88 Z" fill="#ff4f6d"/>
	</svg>'''
	var sheet := MsdfSpriteSheet.new()
	sheet.texture = _raster(svg, cell * 3)
	sheet.regions = {
		"coin": Rect2(0, 0, cell, cell),
		"gem": Rect2(cell, 0, cell, cell),
		"heart": Rect2(cell * 2, 0, cell, cell),
	}
	sheet.scale = 1.15
	return sheet

## Rasterises an SVG whose width is given in units, so the picture comes out `width` pixels wide whatever the units are.
static func _raster(svg: String, width: int) -> ImageTexture:
	var probe := Image.new()
	probe.load_svg_from_string(svg, 1.0)
	var img := Image.new()
	img.load_svg_from_string(svg, float(width) / float(maxi(probe.get_width(), 1)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
