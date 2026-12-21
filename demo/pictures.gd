# Pictures the demo draws for itself, so the repository carries no binary art.
extends RefCounted

## A five-pointed star, white on nothing, for a picture mask.
static func star(size: int = 256) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var middle := Vector2(size, size) * 0.5
	var outer := float(size) * 0.46
	var inner := outer * 0.42
	var points := PackedVector2Array()
	for i in 10:
		var angle := -PI * 0.5 + float(i) * PI / 5.0
		var r := outer if i % 2 == 0 else inner
		points.append(middle + Vector2(cos(angle), sin(angle)) * r)
	for y in size:
		for x in size:
			var inside := Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), points)
			img.set_pixel(x, y, Color(1, 1, 1, 1) if inside else Color(1, 1, 1, 0))
	return ImageTexture.create_from_image(img)

## A soft, colourful background for the glass panels to bend.
static func scenery(width: int = 1280, height: int = 720) -> ImageTexture:
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y in height:
		var t := float(y) / float(height)
		var sky := Color(0.07, 0.10, 0.26).lerp(Color(0.58, 0.26, 0.42), t)
		for x in width:
			img.set_pixel(x, y, sky)
	var blobs := [
		{"at": Vector2(260, 220), "r": 170.0, "c": Color(1.0, 0.72, 0.26)},
		{"at": Vector2(900, 180), "r": 210.0, "c": Color(0.26, 0.78, 0.92)},
		{"at": Vector2(640, 560), "r": 240.0, "c": Color(0.52, 0.32, 0.95)},
		{"at": Vector2(1140, 520), "r": 150.0, "c": Color(0.95, 0.35, 0.52)},
	]
	for blob: Dictionary in blobs:
		var at: Vector2 = blob["at"]
		var r: float = blob["r"]
		var c: Color = blob["c"]
		var box := Rect2i(Vector2i(at - Vector2(r, r)), Vector2i(r * 2.0, r * 2.0))
		for y in range(maxi(box.position.y, 0), mini(box.end.y, height)):
			for x in range(maxi(box.position.x, 0), mini(box.end.x, width)):
				var d := Vector2(x, y).distance_to(at) / r
				if d >= 1.0:
					continue
				var k := pow(1.0 - d, 2.0)
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(c, k * 0.85))
	# a grid, so a bend is easy to see
	for y in height:
		for x in width:
			if x % 64 == 0 or y % 64 == 0:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color.WHITE, 0.18))
	return ImageTexture.create_from_image(img)

## Three coins, gems and hearts in one texture, for the pictures in a line of text.
static func icons() -> MsdfSpriteSheet:
	var cell := 64
	var img := Image.create(cell * 3, cell, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var middle := float(cell) * 0.5
	for i in 3:
		for y in cell:
			for x in cell:
				var p := Vector2(x + 0.5 - middle, y + 0.5 - middle)
				var keep := false
				var colour := Color.WHITE
				match i:
					0:
						keep = p.length() < middle * 0.82
						colour = Color(1.0, 0.80, 0.22) if p.length() < middle * 0.64 else Color(0.85, 0.58, 0.12)
					1:
						keep = absf(p.x) / (middle * 0.62) + absf(p.y) / (middle * 0.86) < 1.0
						colour = Color(0.36, 0.90, 1.0) if p.x < 0.0 else Color(0.20, 0.70, 0.92)
					_:
						var q := Vector2(absf(p.x), p.y) / (middle * 0.86)
						keep = pow(q.x * q.x + q.y * q.y - 0.42, 3.0) - q.x * q.x * pow(q.y, 3.0) * 0.6 < 0.0
						colour = Color(1.0, 0.32, 0.46)
				if keep:
					img.set_pixel(i * cell + x, y, colour)
	var sheet := MsdfSpriteSheet.new()
	sheet.texture = ImageTexture.create_from_image(img)
	sheet.regions = {
		"coin": Rect2(0, 0, cell, cell),
		"gem": Rect2(cell, 0, cell, cell),
		"heart": Rect2(cell * 2, 0, cell, cell),
	}
	sheet.scale = 1.15
	return sheet
