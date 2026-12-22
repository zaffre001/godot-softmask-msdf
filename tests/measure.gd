extends Node2D
## Measures what the comparison pictures cannot show: glyph cache memory and draw calls, next to Godot's own nodes.
##   godot --path . --resolution 1280x720 --quit-after 600 res://tests/measure.tscn
## Draw calls come from RenderingServer, counted for one frame with only the measured nodes on screen.

const INTER := "res://demo/fonts/Inter-Regular.otf"
const SAMPLE := "The quick brown fox 0123456789"
const SIZES := [16, 24, 32, 48, 64, 96, 128, 192, 256, 384]

var _stage: Node2D

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.1, 0.1, 0.15))
	_stage = Node2D.new()
	add_child(_stage)
	print("renderer: %s, %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()])
	await _frames(4)
	var empty := await _calls()

	print("\nGlyph cache after drawing \"%s\" at %d sizes from %d to %d px:" % [SAMPLE, SIZES.size(), SIZES[0], SIZES[-1]])
	await _memory_of_labels("Label", _fresh_font(false))
	await _memory_of_labels("Label with Godot's MSDF", _fresh_font(true))
	var msdf := MsdfFont.new()
	msdf.source = _fresh_font(false)
	await _memory_of_msdf_text(msdf)

	print("\nDraw calls:")
	for outlined in [false, true]:
		for kind in ["Label", "Label with Godot's MSDF", "MsdfText"]:
			var calls := await _forty_texts(kind, outlined)
			print("  40 texts%s, %s: %d" % [" in 10 outline styles" if outlined else "", kind, calls - empty])
	for kind in ["clip_contents", "clip_children", "SoftMask", "SoftMask with a blurred edge"]:
		var calls := await _twelve_panels(kind)
		print("  12 cut panels, each a rectangle and a label, %s: %d" % [kind, calls - empty])
	await _time_one_text()
	await _time_short_texts()
	get_tree().quit()

## CPU time to lay a long text out and to hand its letters to the rendering server, which happens again whenever it redraws
## (on a change, not every frame).
func _time_one_text() -> void:
	_clear()
	var font := MsdfFont.new()
	font.source = _fresh_font(false)
	var node := MsdfText.new()
	node.font = font
	node.font_size = 18.0
	node.size = Vector2(1200, 700)
	node.shadow_color = Color(0, 0, 0, 0.5)
	var words := PackedStringArray()
	for i in 400:
		words.append("glyph%d" % i)
	node.text = " ".join(words)
	_stage.add_child(node)
	await _frames(2)
	var rounds := 10
	var t0 := Time.get_ticks_usec()
	for _i in rounds:
		node.call("_build")
	var t1 := Time.get_ticks_usec()
	# each round adds the letters to the node once more; the node is thrown away below
	for _i in rounds:
		node.call("_draw")
	var t2 := Time.get_ticks_usec()
	print("\nOne MsdfText of %d characters with a shadow:" % node.text.length())
	print("  lay out: %.1f ms, hand to the rendering server: %.2f ms" % [
			float(t1 - t0) / 1000.0 / rounds, float(t2 - t1) / 1000.0 / rounds])
	_clear()

## CPU time a short text takes when its words change: to lay it out and to hand it to the rendering server.
func _time_short_texts() -> void:
	print("\nA short text whose words change, both together:")
	var hangul := load("res://demo/fonts/LevelUp-Bold.ttf")
	var arabic := load("res://demo/fonts/NotoSansArabic-Regular.ttf")
	# The Korean and Arabic words come from fallback fonts
	for shape: String in ["Gold %d", "<color=#ffcc00>Gold</color> %d", "<b>Gold</b> <u>%d</u>", "골드 %d",
			"<color=#ffcc00>골드</color> %d", "\u0630\u0647\u0628 %d", "e<b>\u0301</b> %d"]:
		await _time_short_text(shape, shape, _font_with([hangul, arabic]))
	await _time_short_text("%d with an icon of a bitmap font", "\uE001 %d", _font_with([_bitmap_font()]))
	# Once every letter was drawn in all its shapes, they are on several pages of the atlas
	var full := _font_with([arabic])
	var shapes := PackedStringArray()
	for code in range(0x621, 0x64B):
		shapes.append("{0} \u0640{0}\u0640 {0}\u0640 \u0640{0}".format([String.chr(code)]))
	await _time_short_text("three Arabic words on several pages and %d",
			"\u0627\u0644\u0630\u0647\u0628 \u0641\u064A \u0627\u0644\u062E\u0632\u0627\u0646\u0629 %d", full, " ".join(shapes))
	_clear()

## Times one, of which [param shape] is the text. [param first] is drawn before it.
func _time_short_text(name: String, shape: String, font: MsdfFont, first: String = "") -> void:
	_clear()
	var node := MsdfText.new()
	node.font = font
	node.font_size = 16.0
	node.autowrap = false
	node.size = Vector2(300, 22)
	node.text = first
	_stage.add_child(node)
	await _frames(2)
	node.text = shape % 1234567890
	await _frames(2)
	var rounds := 500
	var best := 1 << 40
	for _repeat in 10:
		RenderingServer.canvas_item_clear(node.get_canvas_item())
		var t0 := Time.get_ticks_usec()
		for i in rounds:
			node.text = shape % (i * 97)
			node.call("_build")
			node.call("_draw")
		best = mini(best, Time.get_ticks_usec() - t0)
	print("  %s: %.0f us" % [name, float(best) / rounds])

func _font_with(fallbacks: Array[Font]) -> MsdfFont:
	var font := MsdfFont.new()
	font.source = _fresh_font(false)
	font.fallbacks = fallbacks
	return font

## A font of one picture, a filled box at U+E001.
func _bitmap_font() -> FontFile:
	var sheet := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.WHITE)
	var font := FontFile.new()
	var size := Vector2i(16, 0)
	font.fixed_size = 16
	font.set_texture_image(0, size, 0, sheet)
	font.set_cache_ascent(0, 16, 13.0)
	font.set_glyph_advance(0, 16, 0xE001, Vector2(12, 0))
	font.set_glyph_offset(0, size, 0xE001, Vector2(0, -12))
	font.set_glyph_size(0, size, 0xE001, Vector2(12, 12))
	font.set_glyph_uv_rect(0, size, 0xE001, Rect2(2, 2, 12, 12))
	font.set_glyph_texture_idx(0, size, 0xE001, 0)
	return font

## A font file of its own, so no cache is shared with another measurement.
func _fresh_font(godot_msdf: bool) -> FontFile:
	var f := FontFile.new()
	f.load_dynamic_font(ProjectSettings.globalize_path(INTER))
	if godot_msdf:
		f.multichannel_signed_distance_field = true
	return f

func _memory_of_labels(name: String, face: FontFile) -> void:
	_clear()
	var y := 0.0
	for px: int in SIZES:
		var l := Label.new()
		l.text = SAMPLE
		l.add_theme_font_override("font", face)
		l.add_theme_font_size_override("font_size", px)
		l.position = Vector2(0, y)
		_stage.add_child(l)
		y += px * 0.3
	await _frames(4)
	_print_cache(name, face)
	_clear()

func _memory_of_msdf_text(font: MsdfFont) -> void:
	_clear()
	var y := 0.0
	for px: int in SIZES:
		var t := MsdfText.new()
		t.font = font
		t.font_size = px
		t.autowrap = false
		t.text = SAMPLE
		t.position = Vector2(0, y)
		t.size = Vector2(4000, px * 1.4)
		_stage.add_child(t)
		y += px * 0.3
	await _frames(4)
	_print_cache("MsdfText", font.get_font())
	_clear()

func _print_cache(name: String, face: FontFile) -> void:
	var bytes := 0
	var textures := PackedStringArray()
	for cache in face.get_cache_count():
		for size: Vector2i in face.get_size_cache_list(cache):
			for i in face.get_texture_count(cache, size):
				var img := face.get_texture_image(cache, size, i)
				if img != null:
					textures.append("%dx%d" % [img.get_width(), img.get_height()])
					bytes += img.get_data_size()
	var how := "msdf_size %d, pixel_range %d" % [face.msdf_size, face.msdf_pixel_range] \
			if face.multichannel_signed_distance_field else "a bitmap per size"
	print("  %s (%s): %d textures (%s), %.2f MB" % [name, how, textures.size(), ", ".join(textures), float(bytes) / 1048576.0])

## 40 texts in a grid; outlined, they take ten outline widths and colours.
func _forty_texts(kind: String, outlined: bool) -> int:
	_clear()
	await _frames(2)
	var face := _fresh_font(kind == "Label with Godot's MSDF")
	var font := MsdfFont.new()
	font.source = _fresh_font(false)
	font.pixel_range = 24
	for i in 40:
		var style := i % 10
		var at := Vector2(20 + (i % 5) * 250, 20 + (i / 5) * 85)
		var tint := Color.from_hsv(float(style) / 10.0, 0.7, 1.0)
		if kind == "MsdfText":
			var t := MsdfText.new()
			t.font = font
			t.font_size = 36
			t.text = "Label %d" % i
			t.position = at
			t.size = Vector2(240, 60)
			if outlined:
				t.outline_width = 1.0 + float(style) * 0.5
				t.outline_color = tint
			_stage.add_child(t)
		else:
			var l := Label.new()
			l.text = "Label %d" % i
			l.add_theme_font_override("font", face)
			l.add_theme_font_size_override("font_size", 36)
			if outlined:
				l.add_theme_constant_override("outline_size", 2 + style)
				l.add_theme_color_override("font_outline_color", tint)
			l.position = at
			_stage.add_child(l)
	await _frames(6)
	return await _calls()

## 12 panels, each holding a rectangle larger than itself and a label, cut one of four ways.
func _twelve_panels(kind: String) -> int:
	_clear()
	await _frames(2)
	var face := _fresh_font(false)
	for i in 12:
		var host: Control
		match kind:
			"clip_contents":
				host = Control.new()
				host.clip_contents = true
			"clip_children":
				var panel := Panel.new()
				var box := StyleBoxFlat.new()
				box.bg_color = Color.WHITE
				box.set_corner_radius_all(40)
				panel.add_theme_stylebox_override("panel", box)
				panel.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
				host = panel
			_:
				var mask := SoftMask.new()
				mask.radius = 40.0
				if kind.ends_with("edge"):
					mask.edge_blur = 30.0
				host = mask
		host.position = Vector2(20 + (i % 4) * 310, 20 + (i / 4) * 230)
		host.size = Vector2(290, 200)
		_stage.add_child(host)
		var rect := ColorRect.new()
		rect.color = Color(0.3, 0.6, 1.0)
		rect.position = Vector2(-20, -20)
		rect.size = Vector2(330, 240)
		host.add_child(rect)
		var l := Label.new()
		l.text = "Panel %d" % i
		l.add_theme_font_override("font", face)
		l.add_theme_font_size_override("font_size", 40)
		l.position = Vector2(20, 60)
		host.add_child(l)
	await _frames(6)
	return await _calls()

func _clear() -> void:
	for c in _stage.get_children():
		_stage.remove_child(c)
		c.queue_free()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _calls() -> int:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
