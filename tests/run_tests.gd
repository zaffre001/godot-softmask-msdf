# Every test in this project. Run the scene (F5 with tests/run_tests.tscn open, or from the command line):
#
#   godot --path . --quit-after 3000 res://tests/run_tests.tscn
#
# Each test builds a little scene, waits for it to be drawn, and reads the pixels back, so the shaders are really run.
# It prints one line per test and ends with the count. The process exits with 1 when anything failed, or when it was stopped
# before the last test: --quit-after counts frames, and is only there for a run that hangs.
extends Node2D

const SHOT_DIR := "user://test-shots"

var _failures: Array[String] = []
var _checks := 0
var _stage: Node2D
var _shots := false
var _finished := false

func _ready() -> void:
	_shots = OS.get_cmdline_user_args().has("--shots")
	if _shots:
		DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	RenderingServer.set_default_clear_color(Color(0.04, 0.04, 0.06, 1.0))
	_stage = Node2D.new()
	add_child(_stage)
	await _run_all()
	_finished = true
	print("")
	if _failures.is_empty():
		print("ALL PASSED  (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		print("FAILED %d of %d checks" % [_failures.size(), _checks])
		for line in _failures:
			print("  - ", line)
		get_tree().quit(1)

func _exit_tree() -> void:
	if not _finished:
		print("STOPPED after %d checks, before the last test" % _checks)
		get_tree().quit(1)

func _run_all() -> void:
	await _test_tag_parsing()
	await _test_mask_shapes()
	await _test_mask_nesting()
	await _test_mask_edge_blur()
	await _test_mask_picture()
	await _test_mask_hit_test()
	await _test_mask_leaves_outsiders_alone()
	await _test_mask_releases_materials()
	await _test_mask_follows_moves()
	await _test_mask_with_changing_children()
	await _test_mask_picture_changes()
	await _test_mask_leaves_popups_alone()
	await _test_mask_hands_on_materials()
	await _test_liquid_glass()
	await _test_glass_follows_its_scale()
	await _test_glass_follows_the_view()
	await _test_glass_over_glass()
	await _test_text_is_crisp()
	await _test_text_scales_without_blurring()
	await _test_edge_keeps_its_greys()
	await _test_edge_is_as_wide_at_every_angle()
	await _test_corners_stay_square()
	await _test_glow_stays_inside_the_range()
	await _test_text_outline_and_shadow()
	await _test_rich_text()
	await _test_bidi_and_wrapping()
	await _test_korean_words_stay_whole()
	await _test_sprites_and_links()
	await _test_pointer_leaves_a_link()
	await _test_a_picture_alone()
	await _test_style_sheet()
	await _test_texts_batch()
	await _test_lines_draw_like_letters()
	await _test_lines_draw_like_letters_in_a_mask()
	await _test_letters_of_several_fonts()
	await _test_joined_letters_on_several_pages()
	await _test_text_after_other_texts()
	await _test_bitmap_font()
	await _test_other_kinds_of_font()
	await _test_materials_are_dropped()
	await _test_tags_follow_the_node()
	await _test_hdr_2d()
	await _test_colours_in_hdr_2d()
	await _test_many_letters_still_batch()
	await _test_modulate_fades_everything()
	await _test_outline_changes_without_layout()
	await _test_making_a_text()
	await _test_text_changes_in_place()
	await _test_text_is_masked()
	await _test_effect_clock()

# --- the harness ---------------------------------------------------------------------------------------------------------

func _check(name: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if ok:
		print("PASS  ", name)
	else:
		print("FAIL  ", name, "  ", detail)
		_failures.append("%s  %s" % [name, detail])

func _clear() -> void:
	for child in _stage.get_children():
		_stage.remove_child(child)
		child.queue_free()

## Waits until what was just built has really been drawn, then hands back the picture on the screen.
func _render(shot_name: String = "") -> Image:
	for _i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if _shots and not shot_name.is_empty():
		img.save_png("%s/%s.png" % [SHOT_DIR, shot_name])
	return img

func _lit(img: Image, x: int, y: int) -> bool:
	var c := img.get_pixel(x, y)
	return c.r + c.g + c.b > 0.25

func _ink(img: Image, box: Rect2i) -> int:
	var count := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if _lit(img, x, y):
				count += 1
	return count

## By how much two pictures differ at most, and in how many places by more than 4 of 255.
func _apart(one: Image, other: Image) -> Vector2i:
	var a := one.get_data()
	var b := other.get_data()
	var found := Vector2i.ZERO
	if a == b:
		return found
	for i in a.size():
		var here := absi(a[i] - b[i])
		found.x = maxi(found.x, here)
		if here > 4:
			found.y += 1
	return found

## How many different part-lit levels appear in a box. A smoothly antialiased edge has many; a coarsely quantized one has few.
func _greys(img: Image, box: Rect2i) -> int:
	var seen: Dictionary = {}
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var v := int(round(img.get_pixel(x, y).r * 255.0))
			if v > 20 and v < 240:
				seen[v] = true
	return seen.size()

## How much part-lit grey a picture carries. An edge that fades over w pixels along a perimeter of P pixels contributes
## (2/3)*w*P, so between two pictures of the same shape this measures the width of the fade and nothing else. Needs a black
## background, or the clear colour swamps it.
func _grey_mass(img: Image) -> float:
	var flat := Image.new()
	flat.copy_from(img)
	flat.convert(Image.FORMAT_RGBA8)
	var data := flat.get_data()
	var total := 0.0
	var i := 0
	while i < data.size():
		var v := float(data[i]) / 255.0
		total += 4.0 * v * (1.0 - v)
		i += 4
	return total

func _font(path: String, pixel_range: int = 16) -> MsdfFont:
	var f := MsdfFont.new()
	f.source = load(path)
	f.msdf_size = 64
	f.pixel_range = pixel_range
	return f

func _text(body: String, at: Vector2, px: float, box: Vector2 = Vector2(600, 120)) -> MsdfText:
	var node := MsdfText.new()
	node.font = _font("res://demo/fonts/Inter-Regular.otf")
	node.text = body
	node.font_size = px
	node.position = at
	node.size = box
	node.autowrap = false
	_stage.add_child(node)
	return node

# --- the tests -----------------------------------------------------------------------------------------------------------

func _test_tag_parsing() -> void:
	var tags := preload("res://addons/zaffre_msdf_text/msdf_tags.gd")
	var runs: Array = tags.parse("a<b>b</b><color=#ff0000>c</color>", 20.0, Color.WHITE, true, null)
	_check("tags: a text splits at its tags", runs.size() == 3, "got %d runs" % runs.size())
	if runs.size() == 3:
		_check("tags: <b> only reaches as far as </b>",
				runs[0]["style"]["bold"] == false and runs[1]["style"]["bold"] == true and runs[2]["style"]["bold"] == false)
		_check("tags: <color> is read", runs[2]["style"]["color"].is_equal_approx(Color.RED),
				str(runs[2]["style"]["color"]))
	var sizes: Array = tags.parse("<size=+10>a</size><size=150%>b</size>", 20.0, Color.WHITE, true, null)
	_check("tags: <size=+n> and <size=n%>",
			sizes.size() == 2 and is_equal_approx(sizes[0]["style"]["size"], 30.0) and is_equal_approx(sizes[1]["style"]["size"], 30.0),
			str(sizes))
	var kept: Array = tags.parse("1 < 2 and <notatag> stays", 20.0, Color.WHITE, true, null)
	var joined := ""
	for run: Dictionary in kept:
		joined += run["text"]
	_check("tags: anything that is not a tag is left as it is", joined == "1 < 2 and <notatag> stays", joined)
	var raw: Array = tags.parse("<b>x</b>", 20.0, Color.WHITE, false, null)
	_check("tags: rich text off shows the tags", raw.size() == 1 and raw[0]["text"] == "<b>x</b>")
	var noparse: Array = tags.parse("<noparse><b>x</b></noparse>", 20.0, Color.WHITE, true, null)
	var shown := ""
	for run: Dictionary in noparse:
		shown += run["text"]
	_check("tags: <noparse> shows the tags", shown == "<b>x</b>", shown)
	var stray: Array = tags.parse("3 < 4 <b>x</b>", 20.0, Color.WHITE, true, null)
	_check("tags: a stray < leaves the tag after it alone", stray.size() == 2 and stray[0]["text"] == "3 < 4 "
			and stray[1]["text"] == "x" and stray[1]["style"]["bold"], str(stray))
	var style := MsdfStyle.new()
	style.name = &"s"
	style.opening = "<i><size=50%>"
	var sheet := MsdfStyleSheet.new()
	sheet.styles = [style]
	var nested: Array = tags.parse("<b><size=40><alpha=0.5><style=s>a<u>b</style>c", 20.0, Color.WHITE, true, sheet)
	var looks := []
	for run: Dictionary in nested:
		looks.append([run["style"]["bold"], run["style"]["italic"], run["style"]["size"], run["style"]["alpha"],
				run["style"]["underline"]])
	_check("tags: a style adds to the look around it, and all of it ends with </style>", looks == [
			[true, true, 10.0, 0.5, false], [true, true, 10.0, 0.5, true], [true, false, 40.0, 0.5, false]], str(looks))
	style.opening = "<b><style=s>"
	var endless: Array = tags.parse("<style=s>a</style>b", 20.0, Color.WHITE, true, sheet)
	_check("tags: a style that uses itself comes to an end", endless.size() == 2 and endless[0]["style"]["bold"]
			and not endless[1]["style"]["bold"], str(endless.size()))

func _test_mask_shapes() -> void:
	_clear()
	var cases := [
		{"shape": SoftMask.MaskShape.RECTANGLE, "radius": 40.0, "invert": false, "at": Vector2(20, 20)},
		{"shape": SoftMask.MaskShape.ELLIPSE, "radius": 0.0, "invert": false, "at": Vector2(220, 20)},
		{"shape": SoftMask.MaskShape.ELLIPSE, "radius": 0.0, "invert": true, "at": Vector2(420, 20)},
	]
	for case: Dictionary in cases:
		var mask := SoftMask.new()
		mask.position = case["at"]
		mask.size = Vector2(160, 120)
		mask.shape = case["shape"]
		mask.radius = case["radius"]
		mask.invert = case["invert"]
		_stage.add_child(mask)
		var fill := ColorRect.new()
		fill.color = Color.WHITE
		fill.size = Vector2(160, 120)
		mask.add_child(fill)
	var img := await _render("mask_shapes")
	_check("mask: a rounded rectangle keeps its middle", _lit(img, 100, 80))
	_check("mask: a rounded rectangle cuts its corner", not _lit(img, 24, 24))
	_check("mask: an ellipse keeps its middle", _lit(img, 300, 80))
	_check("mask: an ellipse cuts its corner", not _lit(img, 226, 26))
	_check("mask: invert empties the middle", not _lit(img, 500, 80))
	_check("mask: invert keeps the corner", _lit(img, 424, 24))

func _test_mask_nesting() -> void:
	_clear()
	var outer := SoftMask.new()
	outer.position = Vector2(20, 20)
	outer.size = Vector2(200, 160)
	outer.radius = 0.0
	_stage.add_child(outer)
	var inner := SoftMask.new()
	inner.position = Vector2(100, 0)
	inner.size = Vector2(200, 160)
	inner.radius = 0.0
	outer.add_child(inner)
	var fill := ColorRect.new()
	fill.color = Color.WHITE
	fill.size = Vector2(400, 400)
	fill.position = Vector2(-200, -200)
	inner.add_child(fill)
	var img := await _render("mask_nesting")
	_check("mask: nested masks keep where both cover", _lit(img, 160, 100))
	_check("mask: nested masks cut what only the outer one covers", not _lit(img, 60, 100))
	_check("mask: nested masks cut what only the inner one covers", not _lit(img, 260, 100))

func _test_mask_edge_blur() -> void:
	_clear()
	var mask := SoftMask.new()
	mask.position = Vector2(20, 20)
	mask.size = Vector2(300, 120)
	mask.radius = 0.0
	mask.edge_blur = 60.0
	_stage.add_child(mask)
	var fill := ColorRect.new()
	fill.color = Color.WHITE
	fill.size = Vector2(300, 120)
	mask.add_child(fill)
	var img := await _render("mask_edge_blur")
	var ramp := [img.get_pixel(24, 80).r, img.get_pixel(45, 80).r, img.get_pixel(70, 80).r, img.get_pixel(170, 80).r]
	_check("mask: the edge blur rises from the border inwards",
			ramp[0] < ramp[1] and ramp[1] < ramp[2] and ramp[2] <= ramp[3], str(ramp))
	_check("mask: the middle is left whole", is_equal_approx(ramp[3], 1.0), str(ramp[3]))

## A picture mask, sharp and blurred. The blurred one is baked in a SubViewport, so this also covers the bake.
func _test_mask_picture() -> void:
	var picture := _square_picture()
	for blurred in [false, true]:
		_clear()
		var mask := SoftMask.new()
		mask.position = Vector2(20, 20)
		mask.size = Vector2(200, 200)
		mask.shape = SoftMask.MaskShape.NONE
		mask.texture = picture
		mask.channel = SoftMask.MaskChannel.ALPHA
		if blurred:
			mask.texture_blur = 22.0
		_stage.add_child(mask)
		var fill := ColorRect.new()
		fill.color = Color.WHITE
		fill.size = Vector2(200, 200)
		mask.add_child(fill)
		# The bake runs over two frames, so the first render only starts it
		await _render()
		var img := await _render("mask_picture_blurred" if blurred else "mask_picture")
		var tag := "blurred" if blurred else "sharp"
		var middle := img.get_pixel(120, 120).r
		var outside := img.get_pixel(35, 35).r
		_check("mask: a %s picture leaves the middle" % tag, middle > 0.85, str(middle))
		_check("mask: a %s picture cuts outside the picture" % tag, outside < 0.1, str(outside))
		var edge := img.get_pixel(64, 120).r
		if blurred:
			_check("mask: the blur spreads past the border of the picture", edge > 0.08 and edge < 0.9, str(edge))
		else:
			_check("mask: a sharp picture keeps its border", edge < 0.1, str(edge))

## A picture whose alpha is 1 over the middle quarter and 0 around it.
func _square_picture() -> ImageTexture:
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 1.0, 1.0, 0.0))
	for y in range(32, 96):
		for x in range(32, 96):
			image.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(image)

func _test_mask_hit_test() -> void:
	_clear()
	var mask := SoftMask.new()
	mask.size = Vector2(200, 200)
	mask.shape = SoftMask.MaskShape.ELLIPSE
	_stage.add_child(mask)
	await get_tree().process_frame
	_check("mask: a point in the middle is left", mask.is_point_visible_local(Vector2(100, 100)))
	_check("mask: a point in the corner is cut", not mask.is_point_visible_local(Vector2(8, 8)))
	mask.invert = true
	_check("mask: inverted, the middle is cut", not mask.is_point_visible_local(Vector2(100, 100)))
	_check("mask: inverted, the corner is left", mask.is_point_visible_local(Vector2(8, 8)))

func _test_mask_leaves_outsiders_alone() -> void:
	_clear()
	var own := ShaderMaterial.new()
	own.shader = Shader.new()
	own.shader.code = "shader_type canvas_item;\nvoid fragment() { COLOR = vec4(1.0, 0.0, 0.0, 1.0); }\n"
	var mask := SoftMask.new()
	mask.position = Vector2(20, 20)
	mask.size = Vector2(160, 120)
	_stage.add_child(mask)
	var theirs := ColorRect.new()
	theirs.size = Vector2(160, 120)
	theirs.material = own
	mask.add_child(theirs)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("mask: a shader of the user's own is not replaced", theirs.material == own)

func _test_mask_releases_materials() -> void:
	_clear()
	var mask := SoftMask.new()
	mask.size = Vector2(100, 100)
	_stage.add_child(mask)
	var fill := ColorRect.new()
	fill.size = Vector2(100, 100)
	mask.add_child(fill)
	fill.size = Vector2(300, 100)
	var img := await _render()
	var cut := not _lit(img, 200, 50)
	# A copy is not cut by a mask that it is not in
	var copy := fill.duplicate() as ColorRect
	copy.position = Vector2(0, 200)
	_stage.add_child(copy)
	mask.remove_child(fill)
	_stage.add_child(fill)
	_stage.remove_child(mask)
	mask.queue_free()
	img = await _render()
	_check("mask: it takes its material with it when it goes", cut and _lit(img, 200, 50) and fill.material == null,
			"cut=%s now=%s" % [cut, fill.material])
	_check("mask: a duplicate of what it cuts is not cut elsewhere", _lit(img, 200, 250))

func _mask_at(parent: Node, at: Vector2, size: Vector2) -> SoftMask:
	var mask := SoftMask.new()
	mask.radius = 0.0
	mask.position = at
	mask.size = size
	parent.add_child(mask)
	return mask

func _rect_at(parent: Node, at: Vector2, size: Vector2, color := Color.WHITE) -> ColorRect:
	var rect := ColorRect.new()
	rect.position = at
	rect.size = size
	rect.color = color
	parent.add_child(rect)
	return rect

func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.03

## A mask cuts where it is now: after it or a node above it has moved, and in the very frame that it comes or changes.
func _test_mask_follows_moves() -> void:
	_clear()
	await _render()
	var holder := Node2D.new()
	_stage.add_child(holder)
	var masks: Array[SoftMask] = []
	for i in 3:
		masks.append(_mask_at(holder, Vector2(20 + 200 * i, 20), Vector2(100, 100)))
		_rect_at(masks[i], Vector2(-10, -10), Vector2(170, 170))
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_check("mask: several new masks all cut in their first frame", _lit(img, 70, 70) and _lit(img, 470, 70)
			and not _lit(img, 140, 70) and not _lit(img, 340, 70) and not _lit(img, 540, 70))
	await _render()
	for mask in masks:
		mask.size = Vector2(60, 60)
	await RenderingServer.frame_post_draw
	img = get_viewport().get_texture().get_image()
	_check("mask: and all change in the same frame", not _lit(img, 100, 50) and not _lit(img, 300, 50)
			and not _lit(img, 500, 50))
	masks[0].position.y = 300
	img = await _render()
	_check("mask: it follows its own move", _lit(img, 50, 330) and not _lit(img, 100, 330))
	holder.position = Vector2(100, 200)
	img = await _render()
	_check("mask: and that of a node above it", _lit(img, 350, 250) and not _lit(img, 400, 250) and not _lit(img, 250, 50))

func _test_mask_with_changing_children() -> void:
	_clear()
	var mask := _mask_at(_stage, Vector2(20, 20), Vector2(100, 100))
	for i in 3:
		var row := _rect_at(mask, Vector2.ZERO, Vector2(200, 20))
		await _render()
		row.queue_free()
		await _render()
	_check("mask: freed children leave nothing behind", mask._assigned.is_empty() and mask._dressed.is_empty()
			and mask._watched.size() == 1, "%d watched" % mask._watched.size())

func _test_mask_picture_changes() -> void:
	_clear()
	# The left half is there and the right half is not
	var half := Image.create(32, 16, false, Image.FORMAT_RGBA8)
	half.fill(Color(1, 1, 1, 0))
	half.fill_rect(Rect2i(0, 0, 16, 16), Color.WHITE)
	var picture := ImageTexture.create_from_image(half)
	var outer := _mask_at(_stage, Vector2(20, 20), Vector2(200, 200))
	var inner := _mask_at(outer, Vector2.ZERO, Vector2(200, 200))
	_rect_at(inner, Vector2.ZERO, Vector2(200, 200))
	var frames := _mask_at(_stage, Vector2(320, 20), Vector2(200, 200))
	var atlas := AtlasTexture.new()
	atlas.atlas = picture
	atlas.region = Rect2(0, 0, 16, 16)
	frames.texture = atlas
	_rect_at(frames, Vector2.ZERO, Vector2(200, 200))
	var img := await _render()
	var before := _lit(img, 180, 100) and _lit(img, 420, 100)
	outer.texture = picture
	atlas.region = Rect2(16, 0, 16, 16)
	img = await _render()
	_check("mask: what is in a nested mask gets the new picture of the outer one", before and _lit(img, 60, 100)
			and not _lit(img, 180, 100))
	_check("mask: a new region of an AtlasTexture is taken up", before and not _lit(img, 420, 100))

	# A mask that is taken out while its picture is being blurred
	_clear()
	var blurred := _mask_at(_stage, Vector2(20, 20), Vector2(32, 32))
	blurred.texture = picture
	blurred.texture_blur = 30.0
	await RenderingServer.frame_post_draw
	_stage.remove_child(blurred)
	await _render()
	_stage.add_child(blurred)
	await _render()
	await _render()
	_check("mask: a blur that was broken off is made again", blurred._baked != null)
	var kept: int = SoftMask.Materials._cache.size()
	for i in 6:
		blurred.size += Vector2(4, 4)
		await _render()
	_check("mask: the blurred pictures of other sizes are dropped", SoftMask.Materials._cache.size() <= kept + 1,
			"%d materials, %d before" % [SoftMask.Materials._cache.size(), kept])

func _test_mask_leaves_popups_alone() -> void:
	_clear()
	var counts := []
	var embedded := get_tree().root.gui_embed_subwindows
	get_tree().root.gui_embed_subwindows = true
	for masked in [false, true]:
		var parent: Node = _mask_at(_stage, Vector2(20, 20), Vector2(200, 50)) if masked else _stage
		var button := OptionButton.new()
		button.position = Vector2.ZERO if masked else Vector2(20, 20)
		button.size = Vector2(150, 40)
		for i in 6:
			button.add_item("item %d" % i)
		parent.add_child(button)
		await _render()
		button.show_popup()
		var img := await _render()
		var popup := button.get_popup()
		counts.append(_ink(img, Rect2i(popup.position + Vector2i(0, 60), popup.size - Vector2i(0, 60))))
		popup.hide()
	get_tree().root.gui_embed_subwindows = embedded
	_check("mask: the menu of a button in it is drawn whole", counts[0] > 100 and counts[0] == counts[1], str(counts))

## A mask draws an item that has a material of its own with a copy of it.
func _test_mask_hands_on_materials() -> void:
	_clear()
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
#include "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"
uniform vec3 hue = vec3(1.0, 0.0, 0.0);
varying vec4 zf_coords;
void vertex() { zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX); }
void fragment() { COLOR = vec4(hue, zf_mask_alpha(zf_coords)); }"""
	var own := ShaderMaterial.new()
	own.shader = shader
	var mask := _mask_at(_stage, Vector2(20, 20), Vector2(200, 100))
	var item := _rect_at(mask, Vector2.ZERO, Vector2(100, 100))
	item.material = own
	var glass := LiquidGlass.new()
	glass.position = Vector2(100, 0)
	glass.size = Vector2(100, 100)
	glass.radius = 0.0
	glass.rim = 0.0
	mask.add_child(glass)
	await _render()
	own.set_shader_parameter("hue", Vector3(0, 1, 0))
	mask.notify_material_changed(item)
	glass.tint = Color(0, 0, 1, 1)
	var img := await _render()
	_check("mask: a parameter changed on the item's own material is taken up", _near(img.get_pixel(70, 70), Color(0, 1, 0)))
	_check("mask + glass: so is a new tint of the glass", _near(img.get_pixel(170, 70), Color(0, 0, 1)))

	var text := MsdfText.new()
	text.font = _font("res://demo/fonts/Inter-Regular.otf")
	text.text = "Text"
	mask.add_child(text)
	await _render()
	text.effect = MsdfText.Effect.HOLOGRAM
	await _render()
	mask.remove_child(text)
	_stage.add_child(text)
	await _render()
	_check("mask + text: a text that leaves keeps the effect it was given inside", text.material == text._material
			and (text.material as ShaderMaterial).get_shader_parameter("msdf_effect") == MsdfText.Effect.HOLOGRAM)

func _test_liquid_glass() -> void:
	_clear()
	for i in 30:
		var bar := ColorRect.new()
		bar.color = Color.from_hsv(float(i) / 30.0, 0.7, 0.9)
		bar.position = Vector2(i * 24, 0)
		bar.size = Vector2(12, 300)
		_stage.add_child(bar)
	var glass := LiquidGlass.new()
	glass.position = Vector2(80, 40)
	glass.size = Vector2(280, 180)
	glass.radius = 40.0
	glass.bevel = 40.0
	glass.refraction = 60.0
	_stage.add_child(glass)
	var sharp := LiquidGlass.new()
	sharp.position = Vector2(420, 40)
	sharp.size = Vector2(200, 180)
	sharp.radius = 30.0
	sharp.bevel = 30.0
	sharp.refraction = 0.0
	sharp.rim = 0.0
	sharp.blur = 3.0
	_stage.add_child(sharp)
	var img := await _render("liquid_glass")
	# The cut corner shows whatever is behind it, so it must match the same bar further down, outside the panel
	var corner := img.get_pixel(86, 44)
	var same_bar_below := img.get_pixel(86, 280)
	_check("glass: the corner is cut away", corner.is_equal_approx(same_bar_below),
			"corner=%s behind=%s" % [str(corner), str(same_bar_below)])
	# With nothing to bend and nothing to tint, the glass shows what is behind it as it is
	var behind := img.get_pixel(484, 280)
	var through := img.get_pixel(484, 130)
	_check("glass: it reads what is behind it", behind.r + behind.g + behind.b > 0.2 and through.r + through.g + through.b > 0.2,
			"behind=%s through=%s" % [str(behind), str(through)])
	var left := img.get_pixel(484, 130)
	var right := img.get_pixel(492, 130)
	var blurred: float = absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
	var a := img.get_pixel(484, 280)
	var b := img.get_pixel(492, 280)
	var plain: float = absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
	_check("glass: the blur smooths what shows through", blurred < plain, "blurred=%.3f plain=%.3f" % [blurred, plain])
	_check("glass: the bend moves what is behind it",
			not img.get_pixel(90, 130).is_equal_approx(img.get_pixel(90, 280)))

## Bevel, refraction and blur are all in the panel's own pixels, so a panel drawn twice as large (a scaled parent, or a window
## stretched over a larger screen) bends twice as far and blurs twice as wide.
func _test_glass_follows_its_scale() -> void:
	var seen := []
	var spread := []
	for k: float in [1.0, 2.0]:
		for blurred in [false, true]:
			_clear()
			var line := ColorRect.new()
			line.color = Color(0, 1, 0)
			line.position = Vector2(100, 0)
			line.size = Vector2(2, 720)
			_stage.add_child(line)
			var holder := Control.new()
			holder.position = Vector2(104 if not blurred else 60, 100)
			holder.scale = Vector2(k, k)
			_stage.add_child(holder)
			var glass := LiquidGlass.new()
			glass.size = Vector2(300, 200)
			glass.radius = 0.0
			glass.bevel = 90.0 if not blurred else 0.0
			glass.refraction = 30.0 if not blurred else 0.0
			glass.blur = 0.0 if not blurred else 2.0
			glass.rim = 0.0
			glass.tint = Color(1, 1, 1, 0)
			holder.add_child(glass)
			var img := await _render()
			var row := 100 + int(100.0 * k)
			if not blurred:
				# Where the line shows through, along a row through the middle of the panel
				var best := -1.0
				var at := 0
				for x in range(105, 104 + int(280.0 * k)):
					var c := img.get_pixel(x, row)
					if c.g - c.r > best:
						best = c.g - c.r
						at = x
				seen.append(float(at) - 101.0)
			else:
				# How wide the line is once blurred
				var wide := 0
				for x in range(61, 60 + int(280.0 * k)):
					var c := img.get_pixel(x, row)
					if c.g - c.r > 0.02:
						wide += 1
				spread.append(float(wide))
	_check("glass: a panel twice as large bends twice as far", absf(seen[1] / maxf(seen[0], 1.0) - 2.0) < 0.3,
			"the line shows %.0f px and %.0f px inside the border" % seen)
	_check("glass: and blurs twice as wide", absf(spread[1] / maxf(spread[0], 1.0) - 2.0) < 0.6,
			"the blurred line is %.0f px and %.0f px wide" % spread)

func _flat_glass(parent: Node, at: Vector2, size: Vector2) -> LiquidGlass:
	var glass := LiquidGlass.new()
	glass.position = at
	glass.size = size
	glass.radius = 0.0
	glass.refraction = 0.0
	glass.rim = 0.0
	parent.add_child(glass)
	return glass

## Glass that bends nothing looks like what is behind it, wherever it goes and however the view moves.
func _test_glass_follows_the_view() -> void:
	_clear()
	for i in 40:
		_rect_at(_stage, Vector2(i * 60, 0), Vector2(60, 720), Color.from_hsv(float(i % 13) / 13.0, 0.8, 0.9))
	var holder := Node2D.new()
	_stage.add_child(holder)
	_flat_glass(holder, Vector2(300, 100), Vector2(200, 100))
	var camera := Camera2D.new()
	camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	_stage.add_child(camera)
	var window := get_window()
	var steps := [
		["when a node above it moves", func() -> void: holder.position.x = 400.0],
		["when the camera moves", func() -> void: camera.position.x = 350.0],
		["when the camera zooms", func() -> void: camera.zoom = Vector2(0.75, 0.75)],
		["in a stretched window", func() -> void:
			window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
			window.content_scale_factor = 1.5],
	]
	await _render()
	for step in steps:
		(step[1] as Callable).call()
		var img := await _render()
		var place := (_stage.get_viewport_transform() * holder.global_transform) * Rect2(300, 100, 200, 100)
		var wrong := 0
		for x in range(int(place.position.x) + 4, int(place.end.x) - 4, 3):
			if not _near(img.get_pixel(x, int(place.get_center().y)), img.get_pixel(x, int(place.end.y) + 10)):
				wrong += 1
		_check("glass: it shows what is behind it %s" % step[0], wrong == 0, "%d wrong" % wrong)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	camera.enabled = false
	get_viewport().canvas_transform = Transform2D.IDENTITY

func _test_glass_over_glass() -> void:
	_clear()
	_rect_at(_stage, Vector2.ZERO, Vector2(600, 400), Color(0, 0, 1))
	for i in 2:
		_flat_glass(_stage, Vector2(50 + 60 * i, 50 + 60 * i), Vector2(200, 200)).tint = Color(1, 0, 0, 0.5)
	var img := await _render()
	_check("glass: a panel shows the panel behind it", _near(img.get_pixel(70, 70), Color(0.5, 0, 0.5))
			and _near(img.get_pixel(180, 180), Color(0.75, 0, 0.25)), str(img.get_pixel(180, 180)))

func _test_text_is_crisp() -> void:
	_clear()
	_text("OHO", Vector2(40, 40), 200.0, Vector2(900, 300))
	var img := await _render("text_crisp")
	# across a stroke the pixels must go from nothing to white within about a pixel
	var full := 0
	var part := 0
	for x in range(40, 400):
		var v := img.get_pixel(x, 150).r
		if v > 0.97:
			full += 1
		elif v > 0.15:
			part += 1
	_check("text: a stroke is drawn solid", full > 20, "full=%d" % full)
	# Four strokes are crossed, so at most two part-lit pixels an edge
	_check("text: the edge is about one pixel wide", part <= 16, "part=%d full=%d" % [part, full])

func _test_text_scales_without_blurring() -> void:
	_clear()
	var small := _text("O", Vector2(40, 40), 40.0, Vector2(200, 100))
	var big := _text("O", Vector2(300, 40), 40.0, Vector2(600, 400))
	big.scale = Vector2(6.0, 6.0)
	var img := await _render("text_scaled")
	var full := 0
	var part := 0
	for y in range(40, 300):
		var v := img.get_pixel(360, y).r
		if v > 0.97:
			full += 1
		elif v > 0.15:
			part += 1
	_check("text: six times bigger is still solid inside", full > 10, "full=%d" % full)
	_check("text: six times bigger still has a thin edge", part <= 8, "part=%d" % part)
	_check("text: the small one is drawn too", _ink(img, Rect2i(40, 40, 120, 80)) > 20)
	small.queue_free()

## The distance field is 8 bits deep, so the whole range is stored in 255 steps: a range wide enough for a big glow leaves
## only a few steps across the one pixel an edge fades over, and the edge goes stepped. Big plain text wants a narrow range.
func _test_edge_keeps_its_greys() -> void:
	var counts: Array[int] = []
	for px_range in [8, 40]:
		_clear()
		var node := MsdfText.new()
		node.font = _font("res://demo/fonts/LevelUp-Bold.ttf", px_range)
		node.text = "O"
		node.font_size = 110.0
		node.position = Vector2(20, 20)
		node.size = Vector2(220, 150)
		node.autowrap = false
		_stage.add_child(node)
		var img := await _render("edge_range_%d" % px_range)
		counts.append(_greys(img, Rect2i(20, 40, 80, 100)))
	_check("text: a narrow range keeps the greys along an edge", counts[0] >= 24, str(counts))
	_check("text: a wide range spends them on reach", counts[0] >= counts[1] * 2, str(counts))

	var font := _font("res://demo/fonts/LevelUp-Bold.ttf", 16)
	_check("font: the edge step is the reach, twice, over 255",
			is_equal_approx(font.edge_step(110.0), font.reach(110.0) * 2.0 / 255.0), str(font.edge_step(110.0)))
	var wanted := font.range_for(14.0, 86.0)
	var sized := _font("res://demo/fonts/LevelUp-Bold.ttf", wanted)
	_check("font: a range_for range reaches that far", sized.reach(86.0) >= 14.0,
			"%d -> %.2f" % [wanted, sized.reach(86.0)])
	var tighter := _font("res://demo/fonts/LevelUp-Bold.ttf", maxi(wanted - 1, 2))
	_check("font: and asks for no more than it needs", tighter.reach(86.0) < 14.0,
			"%d -> %.2f" % [wanted - 1, tighter.reach(86.0)])

## A glow reaches from the outer edge of the outline, and the distance field is flat past its range: a glow that asks for
## more than the font carries used to fill its whole quad with light instead of fading. It is cut to what is there.
## The fade at the edge of a letter has to be one screen pixel wide whichever way the edge runs. fwidth() is |dFdx| + |dFdy|,
## which is one pixel across an upright edge but 1.41 across a diagonal one, so text drawn with it has crisp stems and soft
## curves and reads as hazy. A rectangle keeps its perimeter when it is turned, so the grey it carries is the width of the
## fade alone, and two angles have to come out alike. 0, 45 and 90 degrees are left out: there the edge runs along a line of
## pixels or along their diagonal, so it meets the grid at one phase the whole way and carries its own amount of grey.
func _test_edge_is_as_wide_at_every_angle() -> void:
	var was := Color(0.04, 0.04, 0.06, 1.0)
	RenderingServer.set_default_clear_color(Color(0, 0, 0, 1))
	var font := _font("res://demo/fonts/Inter-Regular.otf", 8)
	var mass := {}
	for degrees in [5.0, 40.0]:
		_clear()
		var node := MsdfText.new()
		node.font = font
		node.text = "I"
		node.font_size = 240.0
		node.size = Vector2(400, 400)
		node.autowrap = false
		node.position = Vector2(-200, -200)
		var pivot := Node2D.new()
		pivot.position = Vector2(640, 360)
		pivot.rotation_degrees = degrees
		pivot.add_child(node)
		_stage.add_child(pivot)
		mass[degrees] = _grey_mass(await _render("edge_at_%d_deg" % int(degrees)))
	RenderingServer.set_default_clear_color(was)
	var ratio: float = mass[40.0] / maxf(mass[5.0], 1.0)
	# Measured: 1.27 with fwidth (361 against 284), 0.99 with the length of the gradient (258 against 260)
	_check("text: the edge fades over the same width at any angle", absf(ratio - 1.0) < 0.10,
			"a stem at 40 deg carries %.0f of grey against %.0f at 5 deg, a ratio of %.2f" % [mass[40.0], mass[5.0], ratio])

func _test_glow_stays_inside_the_range() -> void:
	_clear()
	var node := MsdfText.new()
	node.font = _font("res://demo/fonts/LevelUp-Bold.ttf", 8)   # reach is 3.75 px at 60 px
	node.text = "O"
	node.font_size = 60.0
	node.effect = MsdfText.Effect.AURORA
	node.glow_width = 30.0                                      # eight times what the font can carry
	node.outline_width = 4.0
	node.position = Vector2(40, 40)
	node.size = Vector2(160, 110)
	node.autowrap = false
	_stage.add_child(node)
	var img := await _render("glow_past_the_range")
	# A band that starts past where a 3.75 px glow can reach. Unclamped the light floods it
	_check("text: a glow past the range stops where the field does", _ink(img, Rect2i(84, 55, 44, 60)) == 0,
			"%d lit" % _ink(img, Rect2i(84, 55, 44, 60)))
	var box := Rect2i(40, 40, 160, 110)
	var lit := _ink(img, box)
	_check("text: and it does not flood its quad", float(lit) / float(box.size.x * box.size.y) < 0.10,
			"%d of %d lit" % [lit, box.size.x * box.size.y])
	_check("text: and the letter is still drawn", _lit(img, 70, 95), str(img.get_pixel(70, 95)))
	var still := MsdfText.new()
	still.text = "O"
	_stage.add_child(still)
	var kept_clock := node.is_processing_internal()
	node.effect = MsdfText.Effect.NONE
	_check("text: only a text with a light effect runs every frame", kept_clock and not node.is_processing_internal()
			and not still.is_processing_internal() and not still.is_processing(), "effect %s, after %s, none %s" % [
			kept_clock, node.is_processing_internal(), still.is_processing_internal()])

func _test_text_outline_and_shadow() -> void:
	_clear()
	var outlined := _text("H", Vector2(40, 40), 160.0, Vector2(300, 240))
	outlined.outline_width = 10.0
	outlined.outline_color = Color(1, 0, 0)
	var shadowed := _text("H", Vector2(400, 40), 160.0, Vector2(300, 240))
	shadowed.shadow_color = Color(0, 0.6, 1, 1)
	shadowed.shadow_offset = Vector2(20, 20)
	shadowed.shadow_blur = 2.0
	var img := await _render("text_outline_shadow")
	var red := 0
	var white := 0
	for y in range(40, 220):
		for x in range(40, 300):
			var c := img.get_pixel(x, y)
			if c.r > 0.6 and c.g < 0.3 and c.b < 0.3:
				red += 1
			elif c.r > 0.8 and c.g > 0.8 and c.b > 0.8:
				white += 1
	_check("text: the outline is drawn in its own colour", red > 100, "red=%d" % red)
	_check("text: the face is drawn over the outline", white > 100, "white=%d" % white)
	var blue := 0
	for y in range(40, 240):
		for x in range(400, 700):
			var c := img.get_pixel(x, y)
			if c.b > 0.5 and c.r < 0.3:
				blue += 1
	_check("text: the shadow is drawn beside the letter", blue > 100, "blue=%d" % blue)

func _test_rich_text() -> void:
	_clear()
	var plain := _text("nnn", Vector2(40, 40), 90.0, Vector2(400, 150))
	var bold := _text("nnn", Vector2(40, 180), 90.0, Vector2(400, 150))
	bold.text = "<b>nnn</b>"
	var coloured := _text("<color=#22ff88>nnn</color>", Vector2(440, 40), 90.0, Vector2(400, 150))
	var italic := _text("<i>nnn</i>", Vector2(440, 180), 90.0, Vector2(400, 150))
	var img := await _render("rich_text")
	var plain_ink := _ink(img, Rect2i(40, 40, 400, 140))
	var bold_ink := _ink(img, Rect2i(40, 180, 400, 140))
	_check("rich text: <b> grows the letters", bold_ink > plain_ink, "plain=%d bold=%d" % [plain_ink, bold_ink])
	var green := 0
	for y in range(40, 180):
		for x in range(440, 840):
			var c := img.get_pixel(x, y)
			if c.g > 0.6 and c.r < 0.4:
				green += 1
	_check("rich text: <color> is used", green > 100, "green=%d" % green)
	_check("rich text: <i> leans the letters", _ink(img, Rect2i(440, 180, 400, 140)) > 50)
	plain.queue_free()
	italic.queue_free()
	coloured.queue_free()

func _test_bidi_and_wrapping() -> void:
	_clear()
	var arabic := MsdfText.new()
	arabic.font = _font("res://demo/fonts/NotoSansArabic-Regular.ttf")
	arabic.text = "العربية 123"
	arabic.font_size = 48.0
	arabic.autowrap = false
	arabic.position = Vector2(40, 40)
	arabic.size = Vector2(600, 100)
	_stage.add_child(arabic)
	var wrapped := _text("one two three four five six seven eight nine ten", Vector2(40, 160), 28.0, Vector2(260, 200))
	wrapped.autowrap = true
	var one_line := _text("one two three four five six seven eight nine ten", Vector2(400, 160), 28.0, Vector2(900, 200))
	var img := await _render("bidi_wrapping")
	_check("text: Arabic is shaped and drawn", _ink(img, Rect2i(40, 40, 600, 100)) > 200)
	_check("text: a long line wraps inside its box",
			wrapped.get_text_size().y > one_line.get_text_size().y,
			"wrapped=%s one line=%s" % [str(wrapped.get_text_size()), str(one_line.get_text_size())])
	_check("text: a wrapped line stays inside its width", wrapped.get_text_size().x <= 262.0,
			str(wrapped.get_text_size()))

## Korean is written with spaces between words, and a word is kept whole when the line breaks. Unicode lets a line end between
## any two syllables, so left to itself Godot splits 바꿀 into 바 and 꿀; MsdfText puts a word joiner between the syllables.
func _test_korean_words_stay_whole() -> void:
	var tags := preload("res://addons/zaffre_msdf_text/msdf_tags.gd")
	var runs := [{"kind": tags.KIND_TEXT, "text": "가나", "style": {}}, {"kind": tags.KIND_TEXT, "text": "다 라", "style": {}}]
	MsdfText._keep_hangul_words(runs)
	var wj := String.chr(0x2060)
	_check("text: a joiner goes between two syllables and across two runs, and not at a space",
			runs[0]["text"] == "가%s나%s" % [wj, wj] and runs[1]["text"] == "다 라",
			"%s / %s" % [runs[0]["text"].c_escape(), runs[1]["text"].c_escape()])

	var body := "한국어 문장은 어절에서도 글자 사이에서도 줄을 바꿀 수 있습니다."
	var face := _font("res://demo/fonts/LevelUp-Bold.ttf").get_font()
	var split := {false: 0, true: 0}
	var widest := {false: {}, true: {}}
	for joined: bool in [false, true]:
		var line_runs := [{"kind": tags.KIND_TEXT, "text": body, "style": {}}]
		if joined:
			MsdfText._keep_hangul_words(line_runs)
		var t: String = line_runs[0]["text"]
		for width: float in [180.0, 230.0, 300.0]:
			var para := TextParagraph.new()
			para.width = width
			para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES
			para.add_string(t, face, 22, "")
			var most := 0.0
			for line in para.get_line_count():
				most = maxf(most, para.get_line_width(line))
				if line == para.get_line_count() - 1:
					continue
				var end := para.get_line_range(line).y
				if t[end - 1] != " " and t[end] != " ":
					split[joined] += 1
			widest[joined][width] = most
	_check("text: left to itself, Godot breaks a Korean word in the middle (so the next check means something)",
			split[false] > 0, "%d breaks inside a word" % split[false])
	_check("text: with the joiners every Korean line breaks at a space", split[true] == 0,
			"%d breaks inside a word" % split[true])

	# And the node really lays its lines out that way
	_clear()
	var node := MsdfText.new()
	node.font = _font("res://demo/fonts/LevelUp-Bold.ttf")
	node.text = body
	node.font_size = 22.0
	node.size = Vector2(300, 200)
	_stage.add_child(node)
	await _render()
	var drawn := node.get_text_size().x
	_check("text: MsdfText wraps Korean at the spaces",
			is_equal_approx(drawn, widest[true][300.0]) and not is_equal_approx(drawn, widest[false][300.0]),
			"widest line %.1f, joined %.1f, Godot's own %.1f" % [drawn, widest[true][300.0], widest[false][300.0]])

## The three colour channels keep a corner square however far it is enlarged; the fourth holds the plain distance, which a
## smooth texture lookup rounds off to a radius of about one texel. The face of a letter must come from the three.
func _test_corners_stay_square() -> void:
	_clear()
	var node := _text("H", Vector2(100, 40), 320.0, Vector2(400, 420))
	var f := _font("res://demo/fonts/Inter-Regular.otf")
	f.msdf_size = 16
	node.font = f
	var img := await _render("corners")
	var left := 100000
	var top := 100000
	for y in range(20, 460):
		for x in range(80, 500):
			if img.get_pixel(x, y).r > 0.5:
				left = mini(left, x)
				top = mini(top, y)
	var inside := img.get_pixel(left + 3, top + 3).r
	_check("text: a square corner stays square, enlarged twenty times", inside > 0.9,
			"3 px in from the corner the letter covers %.2f" % inside)

## The pointer over a link in a text, over a picture that is one, and off them again.
func _test_pointer_leaves_a_link() -> void:
	_clear()
	var dot := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	dot.fill(Color.WHITE)
	var sheet := MsdfSpriteSheet.new()
	sheet.texture = ImageTexture.create_from_image(dot)
	sheet.regions = {"dot": Rect2(0, 0, 16, 16)}
	var node := _text("<link=word>Word</link> then <link=icon><sprite=dot></link> end", Vector2(40, 40), 40.0, Vector2(700, 100))
	node.sprites = sheet
	var links := MsdfLinks.new()
	links.set_anchors_preset(Control.PRESET_FULL_RECT)
	node.add_child(links)
	var seen := []
	links.hovered.connect(func(id: String) -> void: seen.append(id))
	await _render()
	var rects := [node.get_link_rects("word"), node.get_link_rects("icon")]
	_check("links: a picture in a link is part of it", rects[1].size() == 1, str(rects[1]))
	for at: Vector2 in [rects[0][0].get_center(), Vector2(690, 90), rects[1][0].get_center() if rects[1].size() > 0 else Vector2.ZERO,
			Vector2(690, 90)]:
		var motion := InputEventMouseMotion.new()
		motion.position = node.position + at
		motion.global_position = motion.position
		get_viewport().push_input(motion, true)
		await get_tree().process_frame
	_check("links: hovered says when the pointer leaves", seen == ["word", "", "icon", ""], str(seen))

func _test_sprites_and_links() -> void:
	_clear()
	var img_data := Image.create(32, 16, false, Image.FORMAT_RGBA8)
	for x in 32:
		for y in 16:
			img_data.set_pixel(x, y, Color(1, 0.8, 0.1) if x < 16 else Color(0.2, 0.9, 1.0))
	var sheet := MsdfSpriteSheet.new()
	sheet.texture = ImageTexture.create_from_image(img_data)
	sheet.regions = {"coin": Rect2(0, 0, 16, 16), "gem": Rect2(16, 0, 16, 16)}
	var node := _text("Costs <sprite=coin> 400", Vector2(40, 40), 48.0, Vector2(700, 100))
	node.sprites = sheet
	var tinted := _text("<color=#ff3366>Tinted <sprite name=\"gem\" tint=1></color>", Vector2(40, 140), 48.0, Vector2(700, 100))
	tinted.sprites = sheet
	var linked := _text("See <link=burn>Burn</link> now", Vector2(40, 240), 40.0, Vector2(700, 100))
	var lower := _text("Line one\nand <sprite=coin> two", Vector2(40, 340), 48.0, Vector2(700, 260))
	lower.sprites = sheet
	var beside := _text("H<sprite=coin>H", Vector2(760, 340), 96.0, Vector2(480, 200))
	beside.sprites = sheet
	var img := await _render("sprites_links")
	var gold := 0
	for y in range(40, 110):
		for x in range(40, 700):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.6 and c.g < 0.95 and c.b < 0.3:
				gold += 1
	_check("sprites: a picture keeps its own colours", gold > 50, "gold=%d" % gold)
	var pink := 0
	for y in range(140, 215):
		for x in range(40, 700):
			var c := img.get_pixel(x, y)
			if c.r > 0.8 and c.g < 0.45 and c.b > 0.25 and c.b < 0.6:
				pink += 1
	_check("sprites: tint=1 takes the colour of the text", pink > 50, "pink=%d" % pink)
	# A picture on the second line sits on that line, not one line further down.
	var line_height := lower.get_text_size().y / 2.0
	var top := 1e9
	var bottom := -1e9
	for y in range(340, 600):
		for x in range(40, 700):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.6 and c.g < 0.95 and c.b < 0.3:
				top = minf(top, y)
				bottom = maxf(bottom, y)
	_check("sprites: a picture on the second line is drawn on that line",
			top >= 340.0 + line_height - 2.0 and bottom <= 340.0 + 2.0 * line_height + 2.0,
			"picture from y %.0f to %.0f, second line from %.0f to %.0f" % [top, bottom, 340.0 + line_height, 340.0 + 2.0 * line_height])
	# With the sheet's middle at 0.5, the middle of a picture is halfway up a capital letter.
	var cap_top := 1e9
	var cap_bottom := -1e9
	var coin_top := 1e9
	var coin_bottom := -1e9
	for y in range(300, 560):
		for x in range(760, 1260):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.85 and c.b > 0.85:
				cap_top = minf(cap_top, y)
				cap_bottom = maxf(cap_bottom, y + 1)
			elif c.r > 0.85 and c.g > 0.6 and c.g < 0.95 and c.b < 0.3:
				coin_top = minf(coin_top, y)
				coin_bottom = maxf(coin_bottom, y + 1)
	var cap_middle := (cap_top + cap_bottom) * 0.5
	var coin_middle := (coin_top + coin_bottom) * 0.5
	_check("sprites: the middle of a picture is halfway up a capital", absf(coin_middle - cap_middle) < 3.0,
			"picture's middle at y %.1f, capital's at %.1f" % [coin_middle, cap_middle])
	var rects: Array = linked.get_link_rects("burn")
	_check("links: a link has a place on the node", not rects.is_empty())
	if not rects.is_empty():
		_check("links: the link answers inside it", linked.link_at((rects[0] as Rect2).get_center()) == "burn")
		_check("links: and nowhere else", linked.link_at(Vector2(2, 2)) == "")

## Underlines and pictures sample nothing from the atlas, but go with one so they batch with the letters. A text of pictures
## alone has no letters to take one from, and must not depend on the atlas of a font that something else frees.
func _test_a_picture_alone() -> void:
	_clear()
	var gold := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	gold.fill(Color(1, 0.8, 0.1))
	var sheet := MsdfSpriteSheet.new()
	sheet.texture = ImageTexture.create_from_image(gold)
	sheet.regions = {"coin": Rect2(0, 0, 16, 16)}
	var other := _text("Letters in a font of their own", Vector2(40, 40), 40.0, Vector2(900, 80))
	await _render()
	var alone := _text("<sprite=coin>", Vector2(40, 140), 64.0, Vector2(300, 100))
	alone.sprites = sheet
	var before := _count_gold(await _render("picture_alone"))
	_check("sprites: a picture draws with no letters beside it", before > 500, "gold=%d" % before)
	_stage.remove_child(other)
	other.free()
	var after := _count_gold(await _render("picture_alone_other_font_freed"))
	_check("sprites: and still does when the font of another text is freed", after == before, "gold=%d, was %d" % [after, before])
	# It shares its call with letters in its own font, whichever font was drawn last
	_clear()
	var empty := await _calls()
	var shared := _font("res://demo/fonts/Inter-Regular.otf")
	for i in 6:
		var node := _text("<sprite=coin>" if i % 2 == 0 else "Coin", Vector2(40, 40 + i * 60), 32.0, Vector2(300, 60))
		node.font = shared
		node.sprites = sheet
	var calls := await _calls() - empty
	_check("sprites: pictures alone and letters in one font draw in one call", calls <= 1, "%d calls" % calls)

func _count_gold(img: Image) -> int:
	var count := 0
	for y in range(130, 250):
		for x in range(30, 350):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.6 and c.g < 0.95 and c.b < 0.3:
				count += 1
	return count

func _test_style_sheet() -> void:
	_clear()
	var style := MsdfStyle.new()
	style.name = &"Damage"
	style.opening = "<color=#ff2244><size=+20>"
	var sheet := MsdfStyleSheet.new()
	sheet.styles = [style]
	var node := _text("Deals <style=Damage>120</style> damage", Vector2(40, 40), 40.0, Vector2(800, 120))
	node.style_sheet = sheet
	var same := _text("Deals <color=#ff2244><size=+20>120</size></color> damage", Vector2(40, 160), 40.0, Vector2(800, 120))
	var img := await _render("style_sheet")
	var a := _ink(img, Rect2i(40, 30, 800, 100))
	var b := _ink(img, Rect2i(40, 150, 800, 100))
	_check("styles: <style=...> does what its tags do", absi(a - b) < maxi(a, b) / 10 + 20, "styled=%d written out=%d" % [a, b])
	_check("styles: and the sizes match",
			node.get_text_size().distance_to(same.get_text_size()) < 1.0,
			"%s vs %s" % [str(node.get_text_size()), str(same.get_text_size())])

## Draw calls in the last frame, with what is on the stage now.
func _calls() -> int:
	await _render()
	await RenderingServer.frame_post_draw
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)

## The draw calls of everything on the stage, each drawn alone, so that it does not matter which of them could share one.
func _calls_one_by_one() -> int:
	var sum := 0
	for shown: CanvasItem in _stage.get_children():
		for node: CanvasItem in _stage.get_children():
			node.visible = node == shown
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		sum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	return sum

func _test_texts_batch() -> void:
	_clear()
	var empty := await _calls()
	var shared := _font("res://demo/fonts/Inter-Regular.otf")
	for i in 40:
		var node := MsdfText.new()
		node.font = shared
		node.text = "<color=#ff0000>a</color><b>b</b><size=20>c</size><i>d</i><u>e</u> %d" % i
		node.font_size = 24.0 + float(i % 3) * 8.0
		node.position = Vector2(20 + (i % 4) * 310, 20 + (i / 4) * 66)
		node.size = Vector2(300, 60)
		node.autowrap = false
		node.outline_width = float(i % 10) * 0.3
		node.outline_color = Color.from_hsv(float(i) / 40.0, 1.0, 1.0)
		node.shadow_color = Color(0, 0, 0, 1) if i % 2 == 0 else Color(0, 0, 0, 0)
		node.shadow_offset = Vector2(2, 2)
		_stage.add_child(node)
	var calls := await _calls() - empty
	_check("text: 40 texts in one font, in 10 outline styles, draw in one call", calls <= 1, "%d calls" % calls)

## Most texts are drawn by the text server, a line or a piece of one at a time, and the rest letter by letter. The same words
## come out the same both ways, and texts of all kinds share a draw call.
func _test_lines_draw_like_letters() -> void:
	var latin := _font("res://demo/fonts/Inter-Regular.otf")
	var hangul := _font("res://demo/fonts/LevelUp-Bold.ttf")
	var icon := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	icon.fill(Color(1, 0.8, 0.1))
	var sheet := MsdfSpriteSheet.new()
	sheet.texture = ImageTexture.create_from_image(icon)
	sheet.regions = {"coin": Rect2(0, 0, 16, 16)}
	var words := ["Gold 1,250 AVATAR To", "Two\nlines\tand a tab", "한국어 낱말은 줄 끝에서 나뉘지 않습니다",
			"<color=#ff8040>Gold</color> 1,250 <b>AV</b>AV", "<i>Lean</i> <b><i>both</i></b> <size=20>small</size> up",
			"한국<b>어 낱말</b>은 <u>줄 끝</u>에서", "<sprite=coin> <alpha=0.5>12 <s>gone</s></alpha> <link=a>link</link>",
			"<b>bold over\ntwo lines</b> <i>and\nlean</i>",
			"Not in the font: \uE7F0 \uE7F1 end", "e<b>\u0301</b> split"]
	var pictures: Array[Image] = []
	var links: Array[Rect2] = []
	var by_letter: Array[int] = [0, 0]
	for forced in 2:
		_clear()
		# A font that is no distance field to the text server's knowledge has every letter placed here
		for font: MsdfFont in [latin, hangul]:
			font.get_font()
			font._server_range = 0 if forced == 1 else -1
		for i in words.size() * 2:
			var node := MsdfText.new()
			node.font = hangul if words[i / 2].contains("한") else latin
			node.text = words[i / 2]
			node.sprites = sheet
			node.font_size = 28.0
			node.color = Color(1.0, 0.9, 0.5, 0.8)
			node.position = Vector2(10 + (i % 4) * 318, 6 + (i / 4) * 142)
			node.size = Vector2(300, 130)
			if i % 2 == 1:
				node.outline_width = 1.5
				node.outline_color = Color(0.1, 0.2, 0.8)
				node.shadow_color = Color(1, 0, 0, 0.7)
				node.shadow_offset = Vector2(4, 4)
				node.modulate = Color(0.8, 1, 0.9, 0.6)
				node.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_stage.add_child(node)
			node.get_text_size()
			if (node.get("_line_starts") as PackedVector2Array).is_empty():
				by_letter[forced] += 1
			if i == 12:
				var link := Rect2()
				for rect: Rect2 in node.get_link_rects("a"):
					link = rect if link.size == Vector2.ZERO else link.merge(rect)
				links.append(link)
		pictures.append(await _render("lines_and_letters_%d" % forced))
	var apart := _apart(pictures[0], pictures[1])
	# Bold letters are placed to 1/512 of a pixel, which shows on a few pixels of their edges
	_check("text: words the text server draws come out as they do letter by letter",
			apart.x <= 16 and apart.y < 100 and _ink(pictures[0], Rect2i(0, 0, 1280, 720)) > 10000,
			"differ by up to %d, %d by more than 4" % [apart.x, apart.y])
	_check("text: and none is laid out letter by letter", by_letter == [0, words.size() * 2],
			"letter by letter: %d, and %d when forced" % [by_letter[0], by_letter[1]])
	_check("text: a link lies in the same place", links[0].size.x > 20.0 and links[0].is_equal_approx(links[1]),
			"%s and %s" % [links[0], links[1]])

	_clear()
	for font: MsdfFont in [latin, hangul]:
		font._server_range = -1
	var empty := await _calls()
	var kinds := ["Gold %d", "<b>Gold</b> <i>%d</i>", "<u>Gold</u> %d", "<sprite=coin> <color=red>%d</color>", "e<b>\u0301</b> %d"]
	for i in 40:
		var node := MsdfText.new()
		node.font = latin
		node.text = kinds[i % kinds.size()] % i
		node.sprites = sheet
		node.font_size = 20.0
		node.autowrap = false
		node.position = Vector2(20 + (i % 4) * 310, 20 + (i / 4) * 60)
		node.outline_width = float(i % 4) * 0.4
		node.shadow_color = Color(0, 0, 0, 1) if i % 2 == 0 else Color(0, 0, 0, 0)
		_stage.add_child(node)
	var calls := await _calls() - empty
	_check("text: texts of every kind draw in one call", calls <= 1, "%d calls" % calls)

## A mask and a light effect go by where a letter is, and bold and italic letters are drawn under a transform.
func _test_lines_draw_like_letters_in_a_mask() -> void:
	var font := _font("res://demo/fonts/LevelUp-Bold.ttf")
	var pictures: Array[Image] = []
	get_tree().paused = true
	for forced in 2:
		_clear()
		font.get_font()
		font._server_range = 0 if forced == 1 else -1
		var mask := SoftMask.new()
		mask.position = Vector2(60, 40)
		mask.size = Vector2(700, 300)
		mask.shape = SoftMask.MaskShape.ELLIPSE
		mask.edge_blur = 60.0
		_stage.add_child(mask)
		for i in 3:
			var node := MsdfText.new()
			node.font = font
			node.text = "<b>BOLD</b> <i>LEAN</i> <b><i>BOTH</i></b> PLAIN"
			node.font_size = 64.0
			node.autowrap = false
			node.size = Vector2(700, 90)
			node.position = Vector2(0, 5 + i * 100)
			node.shadow_color = Color(1, 0, 0, 1)
			node.effect = [MsdfText.Effect.NONE, MsdfText.Effect.AURORA, MsdfText.Effect.HOLOGRAM][i]
			node.glow_width = 6.0
			mask.add_child(node)
		pictures.append(await _render("lines_and_letters_masked_%d" % forced))
	get_tree().paused = false
	font._server_range = -1
	var apart := _apart(pictures[0], pictures[1])
	_check("mask + text: bold and italic words the text server draws are cut and lit like single letters",
			apart.x <= 16 and apart.y < 200 and _ink(pictures[0], Rect2i(60, 40, 700, 300)) > 5000,
			"differ by up to %d, %d by more than 4" % [apart.x, apart.y])

## Letters that come from a fallback font, or that found no room on the first page of an atlas, are drawn by the text server
## too, a stretch from one page at a time. They come out as they do letter by letter, in no more draw calls.
func _test_letters_of_several_fonts() -> void:
	var arabic := "res://demo/fonts/NotoSansArabic-Regular.ttf"
	var hangul := "res://demo/fonts/LevelUp-Bold.ttf"
	var latin := _font("res://demo/fonts/Inter-Regular.otf")
	latin.fallbacks = [load(hangul), load(arabic)] as Array[Font]
	# Pages of 256 texels, which hold a few syllables each
	var small := _font(hangul)
	small.msdf_size = 32
	small.atlas_size = 0
	small.fallbacks = [load(arabic)] as Array[Font]
	var words := ["Gold 한국어 12점", "한국 낱말은 <color=#ff8040>줄 끝에서</color> 나뉘지 않습니다", "<b>굵은 Bold</b> <i>기운 Lean</i> 끝 end",
			"\u0645\u0631\u062D\u0628\u0627 Gold 12.", "abc \u0628 12 xyz \u0628\u062A.", "(\u0628\u064E) <u>\u062F\u0651 12</u> 한 x",
			"<color=#80ff80>\u0628\u064E\u0628</color>\u0628\u0650\u0628. e\u0301<b>x\u0323</b>y",
			"다람쥐 헌 쳇바퀴에 타고파 물방울 튀는 숲", "키스의 고유조건은 <u>입술끼리</u> 만나야 하고 특별한 기술은 필요치 않다", "값 1,250원 \u0628\u0628 닭 흙"]
	var pictures: Array[Image] = []
	var calls: Array[int] = []
	var by_letter: Array[int] = [0, 0]
	var several := 0
	for forced in 2:
		_clear()
		for font: MsdfFont in [latin, small]:
			font.get_font()
			font._server_range = 0 if forced == 1 else -1
		var empty := await _calls()
		for i in words.size() * 2:
			var node := MsdfText.new()
			node.font = small if i / 2 >= words.size() - 3 else latin
			node.text = words[i / 2]
			node.font_size = 26.0
			# Half clear, so that a letter drawn twice shows
			node.color = Color(1.0, 0.9, 0.5, 0.5)
			node.position = Vector2(10 + (i % 4) * 318, 6 + (i / 4) * 142)
			node.size = Vector2(300, 130)
			if i % 2 == 1:
				node.outline_width = 1.0
				node.shadow_color = Color(1, 0, 0, 0.7)
				node.shadow_offset = Vector2(4, 4)
				node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_stage.add_child(node)
			node.get_text_size()
			if (node.get("_line_starts") as PackedVector2Array).is_empty():
				by_letter[forced] += 1
			if forced == 0 and node.font == small:
				several = maxi(several, (node.get("_pages") as Array).size())
		pictures.append(await _render("several_fonts_%d" % forced))
		calls.append(await _calls_one_by_one() - empty * _stage.get_child_count())
	for font: MsdfFont in [latin, small]:
		font._server_range = -1
	var apart := _apart(pictures[0], pictures[1])
	_check("text: letters of several fonts and pages come out as they do letter by letter",
			apart.x <= 24 and apart.y < 100 and _ink(pictures[0], Rect2i(0, 0, 1280, 720)) > 10000,
			"differ by up to %d, %d by more than 4" % [apart.x, apart.y])
	_check("text: and the text server draws them all", by_letter == [0, words.size() * 2] and several > 2,
			"letter by letter: %d, and %d when forced, from up to %d pages" % [by_letter[0], by_letter[1], several])
	_check("text: in no more draw calls", calls[0] <= calls[1], "%d calls, and %d letter by letter" % calls)

## Arabic letters join, so a word whose letters are on several pages cannot be cut where the page changes. How to draw such a
## word is remembered, for each size and for all its neighbours.
func _test_joined_letters_on_several_pages() -> void:
	var font := _font("res://demo/fonts/NotoSansArabic-Regular.ttf")
	font.atlas_size = 0
	font.fallbacks = [load("res://demo/fonts/Inter-Regular.otf")] as Array[Font]
	await _bake_joined_letters(font)
	var treasury := "\u0627\u0644\u062E\u0632\u0627\u0646\u0629"
	var gold := "\u0627\u0644\u0630\u0647\u0628"
	var words := ["<color=#80ff80>%s</color> 12" % treasury, "<b>%s</b> %s." % [gold, treasury], "<size=17>%s</size> %s 1" % [treasury, treasury],
			"<u>%s Gold</u>\n%s" % [gold, gold], "%s<color=#ff8040>%s</color>" % [treasury, gold],
			"\u0628<b>\u064E</b>\u062A <size=40>\u0628\u064E\u062A</size>"]
	var pictures: Array[Image] = []
	var calls: Array[int] = []
	var by_letter: Array[int] = [0, 0]
	var several := 0
	var placed := 0
	for forced in 2:
		_clear()
		font.get_font()
		font._server_range = 0 if forced == 1 else -1
		var empty := await _calls()
		for i in words.size() * 2:
			var node := MsdfText.new()
			node.font = font
			node.text = words[i / 2]
			node.font_size = 30.0 if i % 4 < 2 else 26.0
			node.color = Color(1.0, 0.9, 0.5, 0.5)
			node.position = Vector2(10 + (i % 4) * 318, 6 + (i / 4) * 142)
			node.size = Vector2(300, 130)
			if i % 2 == 1:
				node.shadow_color = Color(1, 0, 0, 0.7)
				node.shadow_offset = Vector2(4, 4)
			_stage.add_child(node)
			node.get_text_size()
			if (node.get("_line_starts") as PackedVector2Array).is_empty():
				by_letter[forced] += 1
			if forced == 0:
				several = maxi(several, (node.get("_pages") as Array).size())
				placed += node.get("_letters_count") as int
		pictures.append(await _render("joined_letters_%d" % forced))
		calls.append(await _calls_one_by_one() - empty * _stage.get_child_count())
	font._server_range = -1
	var apart := _apart(pictures[0], pictures[1])
	_check("text: words whose joined letters are on several pages come out as they do letter by letter",
			apart.x <= 24 and apart.y < 100 and _ink(pictures[0], Rect2i(0, 0, 1280, 720)) > 5000,
			"differ by up to %d, %d by more than 4" % [apart.x, apart.y])
	_check("text: and none is laid out letter by letter", by_letter == [0, words.size() * 2] and several > 1 and placed > 10,
			"%d, and %d when forced, from up to %d pages" % [by_letter[0], by_letter[1], several])
	_check("text: in no more draw calls either", calls[0] <= calls[1], "%d calls, and %d letter by letter" % calls)

## Every Arabic letter in all its shapes, which take more than one page.
func _bake_joined_letters(font: MsdfFont) -> void:
	var shapes := PackedStringArray()
	for code in range(0x621, 0x64B):
		shapes.append("{0} \u0640{0}\u0640 {0}\u0640 \u0640{0}".format([String.chr(code)]))
	_clear()
	var node := _text(" ".join(shapes), Vector2.ZERO, 20.0, Vector2(1280, 720))
	node.font = font
	node.autowrap = true
	await _render()

## What the pieces of a text are written to is kept for the next one, which may have fewer, or none.
func _test_text_after_other_texts() -> void:
	var font := _font("res://demo/fonts/NotoSansArabic-Regular.ttf")
	font.atlas_size = 0
	font.fallbacks = [load("res://demo/fonts/Inter-Regular.otf")] as Array[Font]
	await _bake_joined_letters(font)
	var treasury := "\u0627\u0644\u062E\u0632\u0627\u0646\u0629"
	var gold := "\u0627\u0644\u0630\u0647\u0628"
	var texts := ["%s %s <b>%s</b> %s 1,250" % [gold, treasury, gold, treasury], "%s 12" % treasury, "Gold <color=#ff8040>12</color>",
			"Gold", "", "<i>%s</i> Gold <size=30>%s</size>" % [treasury, gold], "<u>%s</u>" % gold]
	var pictures: Array[Image] = []
	var most := 0
	for fresh in 2:
		_clear()
		for i in texts.size() * 2:
			var node := _text("", Vector2(10 + (i % 4) * 318, 6 + (i / 4) * 142), 26.0, Vector2(300, 130))
			node.font = font
			node.autowrap = true
			if i % 2 == 1:
				node.shadow_color = Color(1, 0, 0, 0.7)
				node.shadow_offset = Vector2(4, 4)
			if fresh == 0:
				# Every other text comes before this one, the next in the list at last
				for k in texts.size():
					node.text = texts[(i / 2 + texts.size() - k) % texts.size()]
					node.get_text_size()
					most = maxi(most, node.get("_piece_count"))
			node.text = texts[i / 2]
		pictures.append(await _render("text_after_text_%d" % fresh))
	var apart := _apart(pictures[0], pictures[1])
	_check("text: a text that comes after others is drawn as if it were the first", apart.x == 0 and most > 5
			and _ink(pictures[0], Rect2i(0, 0, 1280, 720)) > 5000, "differ by up to %d, up to %d pieces before" % [apart.x, most])

## A font of pictures of "A", "B" and "C", 16 pixels high.
func _bitmap_font() -> FontFile:
	var sheet := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(1, 1, 1, 0))
	for i in 3:
		for y in 12:
			for x in 10:
				# A frame, a filled box and a slope, each with half-clear texels
				var lit: float = [1.0 if x < 2 or x > 7 or y < 2 or y > 9 else 0.0, 1.0 if x > 0 else 0.5,
						1.0 if x > y else (0.5 if x == y else 0.0)][i]
				sheet.set_pixel(1 + i * 12 + x, 1 + y, Color(1, 1, 1, lit))
	var font := FontFile.new()
	var size := Vector2i(16, 0)
	font.fixed_size = 16
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.set_texture_image(0, size, 0, sheet)
	font.set_cache_ascent(0, 16, 13.0)
	font.set_cache_descent(0, 16, 3.0)
	for code in [0x20, 0x41, 0x42, 0x43]:
		var i: int = code - 0x41
		font.set_glyph_advance(0, 16, code, Vector2(11.0 if i >= 0 else 5.0, 0.0))
		font.set_glyph_offset(0, size, code, Vector2(0, -12))
		font.set_glyph_size(0, size, code, Vector2(10, 12) if i >= 0 else Vector2.ZERO)
		font.set_glyph_uv_rect(0, size, code, Rect2(1 + i * 12, 1, 10, 12) if i >= 0 else Rect2())
		font.set_glyph_texture_idx(0, size, code, 0)
	return font

## A bitmap font has pictures of its letters. They are drawn as a Label draws them, alone or among the letters of others.
## A font of the system and a variation of a font are set up as distance fields like a ttf, at the settings of the MsdfFont.
func _test_other_kinds_of_font() -> void:
	_clear()
	var file: Font = load("res://demo/fonts/Inter-Regular.otf")
	var variation := FontVariation.new()
	variation.base_font = file
	var bolder := FontVariation.new()
	bolder.base_font = file
	bolder.variation_embolden = 0.5
	var system := SystemFont.new()
	system.font_names = PackedStringArray(["sans-serif"])
	var sources: Array[Font] = [file, variation, bolder, system]
	var widths := []
	for i in sources.size():
		var font := MsdfFont.new()
		font.source = sources[i]
		font.pixel_range = 30
		var node := _text("I", Vector2(100 + 250 * i, 40), 200.0, Vector2(200, 260))
		node.font = font
		node.outline_width = 15.0
		node.outline_color = Color(1, 0, 0)
	var img := await _render("font_kinds")
	for i in sources.size():
		var red := 0
		for x in range(60 + 250 * i, 300 + 250 * i):
			var c := img.get_pixel(x, 170)
			if c.r > 0.5 and c.g < 0.5:
				red += 1
		widths.append(red)
	_check("text: an outline is as wide in a variation of a font", absi(widths[0] - 30) <= 2 and absi(widths[1] - 30) <= 2
			and absi(widths[2] - 30) <= 2, str(widths))
	# There may be no font on the system
	_check("text: and in a font of the system", widths[3] == 0 or absi(widths[3] - 30) <= 2, str(widths))

func _test_materials_are_dropped() -> void:
	_clear()
	var node := _text("Glow", Vector2(40, 40), 60.0)
	node.effect = MsdfText.Effect.AURORA
	await _render()
	var kept: int = MsdfText.Materials._materials.size()
	for i in 100:
		node.glow_width = 1.0 + 0.05 * i
		await get_tree().process_frame
	var most: int = MsdfText.Materials._materials.size()
	_stage.remove_child(node)
	node.free()
	MsdfText.Materials.sweep()
	_check("text: the materials of an animated glow are dropped", most <= kept + 40
			and MsdfText.Materials._materials.size() <= kept + 1,
			"%d, at most %d, then %d" % [kept, most, MsdfText.Materials._materials.size()])

func _test_bitmap_font() -> void:
	_clear()
	var source := _bitmap_font()
	var font := MsdfFont.new()
	font.source = source
	var pictures: Array[Image] = []
	var modes := {"at its own size": TextServer.FIXED_SIZE_SCALE_DISABLE, "scaled": TextServer.FIXED_SIZE_SCALE_ENABLED}
	for name: String in modes:
		source.fixed_size_scale_mode = modes[name]
		font.source = null
		font.source = source
		for with_label in 2:
			_clear()
			for i in 3:
				var node: Control = Label.new() if with_label == 1 else MsdfText.new()
				node.set("text", ["ABC CAB", "A B", "CCC BA"][i])
				if node is Label:
					node.add_theme_font_override("font", source)
					node.add_theme_font_size_override("font_size", 16 + i * 16)
					node.add_theme_color_override("font_color", Color(1, 0.8, 0.2, 0.7))
				else:
					node.set("font", font)
					node.set("font_size", 16.0 + i * 16.0)
					node.set("color", Color(1, 0.8, 0.2, 0.7))
				node.position = Vector2(20, 20 + i * 90)
				node.size = Vector2(500, 80)
				_stage.add_child(node)
			pictures.append(await _render("bitmap_font_%d" % pictures.size()))
		var apart := _apart(pictures[-2], pictures[-1])
		_check("text: a bitmap font is drawn as a Label draws it, " + name,
				apart.x <= 2 and _ink(pictures[-2], Rect2i(0, 0, 520, 300)) > 500, "differ by up to %d" % apart.x)

	# An icon out of a bitmap font in a text of letters, and Korean, which a bitmap font lacks
	_clear()
	source.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_DISABLE
	var icons := _bitmap_font()
	icons.set_glyph_advance(0, 16, 0xE001, Vector2(11, 0))
	icons.set_glyph_offset(0, Vector2i(16, 0), 0xE001, Vector2(0, -12))
	icons.set_glyph_size(0, Vector2i(16, 0), 0xE001, Vector2(10, 12))
	icons.set_glyph_uv_rect(0, Vector2i(16, 0), 0xE001, Rect2(13, 1, 10, 12))
	icons.set_glyph_texture_idx(0, Vector2i(16, 0), 0xE001, 0)
	var latin := _font("res://demo/fonts/Inter-Regular.otf")
	latin.fallbacks = [icons] as Array[Font]
	font.source = null
	font.source = source
	font.fallbacks = [load("res://demo/fonts/LevelUp-Bold.ttf")] as Array[Font]
	var empty := await _calls()
	var whole := 0
	for i in 20:
		var node := MsdfText.new()
		node.font = latin if i % 2 == 0 else font
		node.text = "Gold \uE001 12 \uE001" if i % 2 == 0 else "AB 한국 C 어 A"
		node.font_size = 24.0
		node.autowrap = false
		node.position = Vector2(20 + (i % 4) * 310, 20 + (i / 4) * 60)
		_stage.add_child(node)
		node.get_text_size()
		whole += int(not (node.get("_line_starts") as PackedVector2Array).is_empty())
	var calls := await _calls() - empty
	var img := await _render("bitmap_font_mixed")
	var icon := _count_colour(img, Rect2i(76, 20, 18, 40), Color.WHITE)
	# The picture has 9 by 12 lit texels. A box with the number of a character that is missing would be larger
	_check("text: an icon from a bitmap font is drawn among letters", icon == 108, "%d lit" % icon)
	_check("text: in one call for each font", calls <= 40 and whole == 20, "%d calls for 20 texts, %d in pieces" % [calls, whole])

## A text that is made does its work once, when it is first drawn, and sends only what differs from what the shader takes for a
## text that sent nothing. One that leaves the tree and comes back does none, unless all were told to build again.
func _test_making_a_text() -> void:
	_clear()
	var plain := _text("HHH", Vector2(40, 40), 60.0, Vector2(300, 90))
	var styled := MsdfText.new()
	styled.outline_color = Color(1, 0, 0)
	styled.size = Vector2(300, 90)
	styled.shadow_blur = 0.5
	styled.font = plain.font
	styled.font_size = 60.0
	styled.color = Color(0, 0, 1)
	styled.outline_width = 5.0
	styled.text = "HHH"
	styled.position = Vector2(40, 200)
	_stage.add_child(styled)
	var img := await _render()
	var red := _count_colour(img, Rect2i(30, 190, 320, 110), Color(1, 0, 0))
	var blue := _count_colour(img, Rect2i(30, 190, 320, 110), Color(0, 0, 1))
	_check("text: what was set before a text was in the tree is drawn", red > 500 and blue > 500, "red=%d blue=%d" % [red, blue])
	var item := plain.get_canvas_item()
	var unset: Array = []
	for uniform in ["msdf_shape", "msdf_outline_color", "msdf_shadow_blur"]:
		unset.append(RenderingServer.canvas_item_get_instance_shader_parameter_default_value(item, uniform))
	var black := MsdfText.UNSENT_OUTLINE
	_check("text: the shader's own outline and shadow are those of a new text", unset[0] == MsdfText.UNSENT_SHAPE
			and unset[1] == Vector4(black.r, black.g, black.b, black.a) and unset[2] == MsdfText.UNSENT_BLUR
			and plain.shadow_blur == MsdfText.UNSENT_BLUR and plain.outline_color == black, str(unset))
	styled.outline_width = 0.0
	img = await _render()
	red = _count_colour(img, Rect2i(30, 190, 320, 110), Color(1, 0, 0))
	_check("text: and an outline can be taken away again", red == 0, "red=%d" % red)

	_stage.remove_child(styled)
	_stage.add_child(styled)
	var kept: bool = not styled.get("_dirty")
	img = await _render()
	blue = _count_colour(img, Rect2i(30, 190, 320, 110), Color(0, 0, 1))
	_stage.remove_child(styled)
	MsdfText.refresh_all()
	_stage.add_child(styled)
	# The style is worked out again only when the text is drawn, so that it is due says the text was told
	_check("text: a text that comes back to the tree is not laid out again, unless all were to be", kept and blue > 500
			and styled.get("_style_due"), "kept %s, blue %d, told %s" % [kept, blue, styled.get("_style_due")])
	var wrapped := MsdfText.new()
	wrapped.font = plain.font
	wrapped.text = "one two three four five six"
	wrapped.font_size = 40.0
	wrapped.size = Vector2(400, 90)
	var wide := wrapped.get_text_size()
	wrapped.size = Vector2(150, 90)
	var narrow := wrapped.get_text_size()
	_stage.add_child(wrapped)
	await _render()
	_check("text: a text sized outside the tree wraps at its new width", narrow.y > wide.y and wide.x > narrow.x
			and wrapped.get_text_size() == narrow, "%s, then %s" % [wide, narrow])
	plain.text = ""
	_check("text: an empty text takes no room", plain.get_text_size() == Vector2.ZERO, str(plain.get_text_size()))

## A text remembers what its tags mean while only its words change, and must forget it when its own look does.
func _test_tags_follow_the_node() -> void:
	_clear()
	var node := _text("<b>H</b><color=#0000ff>H</color>", Vector2(40, 40), 120.0, Vector2(400, 200))
	node.color = Color(1, 0, 0)
	await _render()
	node.text = "<color=#0000ff>H</color><b>H</b>"
	node.color = Color(0, 1, 0)
	var img := await _render()
	var box := Rect2i(40, 40, 400, 200)
	var red := _count_colour(img, box, Color(1, 0, 0))
	var green := _count_colour(img, box, Color(0, 1, 0))
	var blue := _count_colour(img, box, Color(0, 0, 1))
	_check("text: a tag follows the colour of its node", red == 0 and green > 1000 and blue > 1000,
			"red=%d green=%d blue=%d" % [red, green, blue])
	var before := node.get_text_size()
	node.text = "<size=50%>H</size>"
	var half := node.get_text_size()
	node.font_size = 60.0
	var quarter := node.get_text_size()
	_check("text: and its size", is_equal_approx(half.y, quarter.y * 2.0) and half.y < before.y,
			"%s then %s" % [half, quarter])
	for i in 100:
		node.text = "<color=#0000%02x>H</color>" % i
		node.get_text_size()
	var inner: Dictionary = (node.get("_base_style") as Dictionary)["inner"]
	_check("text: a text with ever new tags remembers only some", inner.size() <= 32, "%d remembered" % inner.size())

## With HDR 2D, Godot converts what it reads from a texture of colours. The atlas holds distances and must be read as they are.
func _test_hdr_2d() -> void:
	_clear()
	_text("Gold 1,250", Vector2(40, 40), 64.0)
	_text("Gold <b>1,250</b>", Vector2(40, 160), 64.0)
	var letters := _text("Gold 1,250", Vector2(40, 280), 64.0)
	letters.font.get_font()
	letters.font._server_range = 0
	var usual := await _render()
	get_viewport().use_hdr_2d = true
	var hdr := await _render("hdr_2d")
	get_viewport().use_hdr_2d = false
	for i in 3:
		var box := Rect2i(40, 40 + i * 120, 600, 110)
		var a := _bright(usual, box)
		var b := _bright(hdr, box)
		_check(["text: words with no tags keep their weight with HDR 2D", "text: and so do words with tags",
				"text: and words drawn letter by letter"][i],
				a > 1000 and absi(a - b) < a / 20, "%d bright pixels, %d with HDR 2D" % [a, b])

## A text, its outline, and a picture in it, all of one colour, have the colour of a ColorRect, with HDR 2D too.
func _test_colours_in_hdr_2d() -> void:
	_clear()
	var colour := Color(0.5, 0.25, 0.75)
	_rect_at(_stage, Vector2(900, 40), Vector2(100, 100), colour)
	var node := _text("I", Vector2(100, 40), 200.0, Vector2(200, 260))
	node.color = colour
	node.outline_width = 15.0
	node.outline_color = colour
	var dot := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	dot.fill(colour)
	var sheet := MsdfSpriteSheet.new()
	sheet.texture = ImageTexture.create_from_image(dot)
	sheet.regions = {"dot": Rect2(0, 0, 16, 16)}
	_text("<sprite=dot>", Vector2(400, 40), 200.0, Vector2(400, 260)).sprites = sheet
	for hdr in [false, true]:
		get_viewport().use_hdr_2d = hdr
		var img := await _render()
		var wanted := img.get_pixel(950, 90)
		var found := [0, 0]
		for x in range(50, 800):
			var c := img.get_pixel(x, 170)
			if _near(c, wanted):
				found[0 if x < 400 else 1] += 1
		# The letter is about 18 pixels wide, and its outline 30 more
		_check("text: outlines and pictures have their colours%s" % (" with HDR 2D" if hdr else ""),
				found[0] > 40 and found[1] > 80, "%s pixels" % [found])
	get_viewport().use_hdr_2d = false

## Pixels nearly as bright as white, which is the same colour in and out of HDR 2D.
func _bright(img: Image, box: Rect2i) -> int:
	var count := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if img.get_pixel(x, y).g > 0.98:
				count += 1
	return count

## Godot bakes MSDF glyphs into pages of 8 x msdf_size, which hold about thirty letters at the defaults. Texts that use more
## than one page take turns between them, and every turn is a draw call, so MsdfFont gives its font one larger page.
func _test_many_letters_still_batch() -> void:
	_clear()
	var empty := await _calls()
	var shared := _font("res://demo/fonts/LevelUp-Bold.ttf")
	var lines := ["The quick brown fox jumps over the lazy dog 0123456789", "SPHINX OF BLACK QUARTZ, JUDGE MY VOW! (2026)",
			"Gold 1,250 + Mana 64 = Rank S?", "Wizards vex; jocks hug pyramids & quilts."]
	for i in 40:
		var node := MsdfText.new()
		node.font = shared
		node.text = lines[i % lines.size()]
		node.font_size = 16.0
		node.position = Vector2(10 + (i % 2) * 620, 10 + (i / 2) * 34)
		node.size = Vector2(610, 30)
		node.autowrap = false
		node.outline_width = 1.0 + float(i % 3) * 0.5
		node.outline_color = Color.from_hsv(float(i) / 40.0, 0.8, 1.0)
		_stage.add_child(node)
	var calls := await _calls() - empty
	var base := shared.get_font() as FontFile
	var pages := base.get_texture_count(0, Vector2i(shared.msdf_size, 0))
	_check("text: 40 texts with over 80 different letters still draw in one call", calls <= 1,
			"%d calls, %d atlas pages" % [calls, pages])

func _test_modulate_fades_everything() -> void:
	_clear()
	# one letter, so no two outlines overlap
	var node := _text("H", Vector2(40, 40), 120.0, Vector2(600, 200))
	node.outline_width = 8.0
	node.outline_color = Color(1, 0, 0)
	node.shadow_color = Color(0, 0, 1)
	node.shadow_offset = Vector2(30, 30)
	node.modulate = Color(1, 1, 1, 0.4)
	var img := await _render()
	# Where only the outline or only the shadow is drawn, on black, at 0.4 nothing comes out much brighter than 0.4. (Where
	# layers overlap they add up, as they do in a Label: at the face's own edge the outline shows through. Godot skips a
	# node at 0 altogether, so that would prove nothing.)
	var faint_red := 0
	var bright_red := 0
	var faint_blue := 0
	var bright_blue := 0
	for y in range(30, 300):
		for x in range(30, 700):
			var c := img.get_pixel(x, y)
			if c.g < 0.1 and c.b < 0.1:
				if c.r > 0.55:
					bright_red += 1
				elif c.r > 0.3:
					faint_red += 1
			if c.r < 0.1 and c.g < 0.1:
				if c.b > 0.55:
					bright_blue += 1
				elif c.b > 0.3:
					faint_blue += 1
	_check("text: modulate fades the outline with the face", bright_red == 0 and faint_red > 100,
			"full=%d faded=%d" % [bright_red, faint_red])
	_check("text: and the shadow", bright_blue == 0 and faint_blue > 100, "full=%d faded=%d" % [bright_blue, faint_blue])

func _test_outline_changes_without_layout() -> void:
	_clear()
	var node := _text("H", Vector2(40, 40), 160.0, Vector2(300, 240))
	node.outline_width = 8.0
	node.outline_color = Color(1, 0, 0)
	await _render()
	node.outline_color = Color(0, 1, 0)
	node.outline_width = 10.0
	var laid_out_again: bool = node.get("_dirty")
	var img := await _render()
	var green := 0
	var red := 0
	for y in range(40, 260):
		for x in range(40, 320):
			var c := img.get_pixel(x, y)
			if c.g > 0.6 and c.r < 0.3 and c.b < 0.3:
				green += 1
			elif c.r > 0.6 and c.g < 0.3 and c.b < 0.3:
				red += 1
	var saved := []
	for prop in node.get_property_list():
		if str(prop["name"]).begins_with("instance_shader_parameters/") and int(prop["usage"]) & PROPERTY_USAGE_STORAGE:
			saved.append(prop["name"])
	_check("text: its instance uniforms are not saved in the scene", saved.is_empty(), str(saved))
	_check("text: a new outline colour and width show without laying the text out again",
			not laid_out_again and green > 100 and red == 0, "laid out again=%s green=%d red=%d" % [laid_out_again, green, red])

## A new text is laid out again and nothing else: it keeps the style, the material and the atlas it had. A centred text that
## does not wrap is centred again when the node is resized, and what MsdfFont knows of its letters goes when it is set up
## again.
func _test_text_changes_in_place() -> void:
	_clear()
	var node := _text("H", Vector2(40, 40), 120.0, Vector2(300, 200))
	node.color = Color(1, 0, 0)
	await _render()
	var used_material := node.material
	node.text = "HH"
	var img := await _render()
	var red := _count_colour(img, Rect2i(40, 40, 300, 200), Color(1, 0, 0))
	_check("text: a new text keeps its colour and its material", red > 1000 and node.material == used_material,
			"red=%d same material=%s" % [red, node.material == used_material])
	node.color = Color(0, 1, 0)
	node.text = "H"
	img = await _render()
	var green := _count_colour(img, Rect2i(40, 40, 300, 200), Color(0, 1, 0))
	red = _count_colour(img, Rect2i(40, 40, 300, 200), Color(1, 0, 0))
	_check("text: a new colour shows with a new text", green > 1000 and red == 0, "green=%d red=%d" % [green, red])

	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	var before := _first_line(node)
	node.size = Vector2(500, 300)
	var after := _first_line(node)
	_check("text: a centred text that does not wrap is centred again when the node grows",
			is_equal_approx(after.x - before.x, 100.0) and is_equal_approx(after.y - before.y, 100.0),
			"moved %s" % str(after - before))

	node.text = "<u>H</u>"
	node.get_text_size()
	var font: MsdfFont = node.font
	var atlas_before: RID = (node.get("_run_textures") as Array)[0]
	var known_before: int = font._glyphs.size()
	font.msdf_size = 48
	var known_after: int = font._glyphs.size()
	node.get_text_size()
	var atlas_after: RID = (node.get("_run_textures") as Array)[0]
	img = await _render()
	green = _count_colour(img, Rect2i(40, 40, 500, 300), Color(0, 1, 0))
	_check("text: a font set up again forgets its letters, and the text draws from the new atlas",
			known_before > 0 and known_after == 0 and atlas_after.is_valid() and atlas_after != atlas_before and green > 1000,
			"known %d then %d, atlas %s then %s, green=%d" % [known_before, known_after, atlas_before, atlas_after, green])
	node.text = "H"
	await _render()
	var pages_before: int = font._face_of(font._source_rid())._page_of.size()
	font.msdf_size = 56
	var pages_after: int = font._face_of(font._source_rid())._page_of.size()
	img = await _render()
	green = _count_colour(img, Rect2i(40, 40, 500, 300), Color(0, 1, 0))
	_check("text: and so for a text with no tags", pages_before > 0 and pages_after == 0 and green > 1000,
			"known %d then %d, green=%d" % [pages_before, pages_after, green])

func _count_colour(img: Image, box: Rect2i, want: Color) -> int:
	var count := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var c := img.get_pixel(x, y)
			if absf(c.r - want.r) < 0.3 and absf(c.g - want.g) < 0.3 and absf(c.b - want.b) < 0.3:
				count += 1
	return count

## Where the first line of a text with no tags starts, as laid out now.
func _first_line(node: MsdfText) -> Vector2:
	node.get_text_size()
	return (node.get("_line_starts") as PackedVector2Array)[0]

func _test_text_is_masked() -> void:
	_clear()
	var mask := SoftMask.new()
	mask.position = Vector2(40, 40)
	mask.size = Vector2(240, 120)
	mask.radius = 0.0
	_stage.add_child(mask)
	var inside := MsdfText.new()
	inside.font = _font("res://demo/fonts/Inter-Regular.otf")
	inside.text = "WWWWWWWW"
	inside.font_size = 60.0
	inside.autowrap = false
	inside.size = Vector2(800, 120)
	inside.outline_width = 4.0
	inside.outline_color = Color(1, 0, 0)
	mask.add_child(inside)
	var free := _text("WWWWWWWW", Vector2(40, 200), 60.0, Vector2(800, 120))
	var img := await _render("text_masked")
	# past the right edge of the mask the masked copy must be empty while the free one still has ink
	var past_masked := _ink(img, Rect2i(290, 40, 200, 120))
	var past_free := _ink(img, Rect2i(290, 200, 200, 120))
	_check("mask + text: a soft mask cuts the text", past_masked == 0 and past_free > 50,
			"masked=%d free=%d" % [past_masked, past_free])
	_check("mask + text: what is inside the mask is still drawn", _ink(img, Rect2i(40, 40, 240, 120)) > 50)
	var red := 0
	for y in range(40, 160):
		for x in range(40, 280):
			var c := img.get_pixel(x, y)
			if c.r > 0.6 and c.g < 0.3 and c.b < 0.3:
				red += 1
	_check("mask + text: the text keeps its outline under the mask", red > 100, "red=%d" % red)
	_check("mask + text: the text got the mask's material",
			inside.material != null and inside.material.has_meta("zf_soft_mask"))
	_check("mask + text: a text outside any mask keeps its plain one",
			free.material != null and not free.material.has_meta("zf_soft_mask"))

## The light effects share one clock. It moves with the tree, stops while the tree is paused, and takes a time the game sets,
## paused or not, for texts inside a soft mask as well, whose material is the mask's copy.
func _test_effect_clock() -> void:
	_clear()
	var mask := SoftMask.new()
	mask.position = Vector2(40, 40)
	mask.size = Vector2(500, 110)
	mask.radius = 0.0
	_stage.add_child(mask)
	var font := _font("res://demo/fonts/LevelUp-Bold.ttf")
	var texts: Array[MsdfText] = []
	for i in 2:
		var node := MsdfText.new()
		node.font = font
		node.text = "AURORA"
		node.font_size = 80.0
		node.effect = MsdfText.Effect.AURORA
		node.autowrap = false
		node.size = Vector2(500, 110)
		if i == 0:
			mask.add_child(node)
		else:
			node.position = Vector2(40, 180)
			_stage.add_child(node)
		texts.append(node)
	await _render()
	var started := MsdfText.effect_time
	await _render()
	_check("text: the light effects move with the tree's clock", MsdfText.effect_time > started,
			"%.3f, then %.3f" % [started, MsdfText.effect_time])

	get_tree().paused = true
	var frozen := MsdfText.effect_time
	var before := await _render("effect_paused")
	_check("text: and stop while the tree is paused", MsdfText.effect_time == frozen,
			"%.3f, then %.3f" % [frozen, MsdfText.effect_time])
	MsdfText.effect_time = frozen + 4.0
	var after := await _render("effect_set_while_paused")
	var times := []
	for node in texts:
		times.append(_effect_time_of(node))
	var changed := [0, 0]
	for y in range(40, 290):
		for x in range(40, 540):
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.1:
				changed[0 if y < 150 else 1] += 1
	_check("text: a time set while paused reaches every text, masked or not",
			is_equal_approx(times[0], frozen + 4.0) and is_equal_approx(times[1], frozen + 4.0)
			and texts[0].material.has_meta("zf_soft_mask"), "times %s, wanted %.3f" % [str(times), frozen + 4.0])
	_check("text: and they are drawn at it", changed[0] > 500 and changed[1] > 500,
			"%d pixels changed in the mask, %d outside" % changed)
	# A look no text had before, so a material made now, while nothing moves the clock
	var late := MsdfText.new()
	late.font = font
	late.text = "LATE"
	late.effect = MsdfText.Effect.HOLOGRAM
	late.glow_width = 1.5
	late.position = Vector2(600, 180)
	_stage.add_child(late)
	await _render()
	var late_time := _effect_time_of(late)
	_check("text: a text given an effect while paused starts at the clock's time", is_equal_approx(late_time, frozen + 4.0),
			"%.3f, wanted %.3f" % [late_time, frozen + 4.0])
	get_tree().paused = false
	MsdfText.effect_time = 100.0
	await _render()
	_check("text: the clock goes on from a time the game set", MsdfText.effect_time > 100.0
			and MsdfText.effect_time < 101.0, "%.3f" % MsdfText.effect_time)

## The time a text's material draws its effect at, or -1 when it was never given one.
func _effect_time_of(node: MsdfText) -> float:
	var shader_material := node.material as ShaderMaterial
	var value: Variant = shader_material.get_shader_parameter("msdf_effect_time") if shader_material != null else null
	return float(value) if value != null else -1.0
