# The demo. Every page is built in code, so the repository carries no scene files that are hard to read in a diff and no
# binary art: the pictures are drawn in pictures.gd when the demo starts.
#
# Keys 1 to 6 change the page, or use the buttons on the left.
extends Control

const Pictures := preload("res://demo/pictures.gd")

const PAGES := ["Soft Mask", "Liquid Glass", "MSDF Text", "Rich text", "The world", "Light effects"]

var _page := 0
var _body: Control
var _buttons: Array[Button] = []
var _star: ImageTexture
var _scenery: ImageTexture
var _icons: MsdfSpriteSheet
var _ui: MsdfFont
# Plain big text: a narrow distance range, so the edge keeps its greys
var _title: MsdfFont
# The same face for outlines, shadows and glows: a range wide enough for them, and a slightly rougher edge for it
var _display: MsdfFont
var _arabic: MsdfFont
var _thai: MsdfFont

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.055, 0.06, 0.085))
	_star = Pictures.star()
	_scenery = Pictures.scenery()
	_icons = Pictures.icons()
	# Nothing on these pages puts an outline or a glow on the body face, so the range is set by the smallest size drawn
	# (10 px): it only has to cover the one pixel the edge fades over. Every texel past that is edge smoothness given away.
	_ui = _font("res://demo/fonts/Inter-Regular.otf", 10)
	_title = _font("res://demo/fonts/LevelUp-Bold.ttf", 8)
	# The widest ask on these pages is an outline of 5 and a glow of 8 at 58 px, and a glow reaches from the outer edge of
	# the outline: 13 px of reach, which is range 29 at this msdf_size. Rounded up to 30 for the bold growth.
	_display = _font("res://demo/fonts/LevelUp-Bold.ttf", 30)
	_arabic = _font("res://demo/fonts/NotoSansArabic-Regular.ttf", 10)
	_thai = _font("res://demo/fonts/NotoSansThai-Regular.ttf", 10)
	_ui.fallbacks = [load("res://demo/fonts/NotoSansThai-Regular.ttf")]

	var side := VBoxContainer.new()
	side.position = Vector2(24, 24)
	side.custom_minimum_size = Vector2(180, 0)
	side.add_theme_constant_override("separation", 6)
	add_child(side)
	for i in PAGES.size():
		var button := Button.new()
		button.text = "%d  %s" % [i + 1, PAGES[i]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(show_page.bind(i))
		side.add_child(button)
		_buttons.append(button)

	_body = Control.new()
	_body.position = Vector2(230, 24)
	_body.size = Vector2(1026, 672)
	add_child(_body)
	show_page(0)

func _font(path: String, pixel_range: int) -> MsdfFont:
	var f := MsdfFont.new()
	f.source = load(path)
	f.msdf_size = 64
	f.pixel_range = pixel_range
	return f

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	var at := key.keycode - KEY_1
	if at >= 0 and at < PAGES.size():
		show_page(at)

func show_page(at: int) -> void:
	_page = at
	for i in _buttons.size():
		_buttons[i].disabled = i == at
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	match at:
		0: _page_soft_mask()
		1: _page_liquid_glass()
		2: _page_msdf_text()
		3: _page_rich_text()
		4: _page_world()
		_: _page_effects()

# --- the pieces every page uses ------------------------------------------------------------------------------------------

func _label(body: String, at: Vector2, px: float = 18.0, parent: Control = null) -> MsdfText:
	var node := MsdfText.new()
	node.font = _ui
	node.text = body
	node.font_size = px
	node.color = Color(0.72, 0.76, 0.84)
	node.position = at
	node.size = Vector2(320, px * 1.6)
	node.autowrap = false
	(parent if parent != null else _body).add_child(node)
	return node

func _tile(at: Vector2, tile_size: Vector2, caption: String) -> SoftMask:
	var mask := SoftMask.new()
	mask.position = at
	mask.size = tile_size
	_body.add_child(mask)
	_label(caption, at + Vector2(0.0, tile_size.y + 6.0), 15.0)
	return mask

func _swatch(parent: Control, tile_size: Vector2, from: Color, to: Color) -> void:
	var gradient := GradientTexture2D.new()
	gradient.width = int(tile_size.x)
	gradient.height = int(tile_size.y)
	gradient.fill_from = Vector2(0, 0)
	gradient.fill_to = Vector2(1, 1)
	gradient.gradient = Gradient.new()
	gradient.gradient.set_color(0, from)
	gradient.gradient.set_color(1, to)
	var rect := TextureRect.new()
	rect.texture = gradient
	rect.size = tile_size
	parent.add_child(rect)

# --- the pages -----------------------------------------------------------------------------------------------------------

func _page_soft_mask() -> void:
	var tile := Vector2(220, 150)
	var gap := Vector2(250, 196)
	var warm := [Color(1.0, 0.68, 0.26), Color(0.95, 0.30, 0.46)]
	var cool := [Color(0.30, 0.86, 1.0), Color(0.42, 0.36, 0.98)]

	var a := _tile(Vector2(0, 0), tile, "a radius for each corner")
	a.per_corner = true
	a.corner_radii = Vector4(60, 8, 60, 8)
	_swatch(a, tile, warm[0], warm[1])

	var b := _tile(Vector2(gap.x, 0), tile, "a blurred edge")
	b.radius = 20.0
	b.edge_blur = 40.0
	_swatch(b, tile, cool[0], cool[1])

	var c := _tile(Vector2(gap.x * 2, 0), tile, "an ellipse")
	c.shape = SoftMask.MaskShape.ELLIPSE
	_swatch(c, tile, warm[1], cool[1])

	var d := _tile(Vector2(gap.x * 3, 0), tile, "a hole")
	d.shape = SoftMask.MaskShape.ELLIPSE
	d.invert = true
	d.inset = 22.0
	_swatch(d, tile, cool[0], warm[0])

	var e := _tile(Vector2(0, gap.y), tile, "a picture")
	e.shape = SoftMask.MaskShape.NONE
	e.texture = _star
	e.channel = SoftMask.MaskChannel.ALPHA
	_swatch(e, tile, warm[0], cool[0])

	var f := _tile(Vector2(gap.x, gap.y), tile, "the same picture, blurred")
	f.shape = SoftMask.MaskShape.NONE
	f.texture = _star
	f.texture_blur = 18.0
	_swatch(f, tile, warm[0], cool[0])

	var g := _tile(Vector2(gap.x * 2, gap.y), tile, "two masks, one inside the other")
	g.radius = 24.0
	_swatch(g, tile, cool[1], warm[1])
	var inside := SoftMask.new()
	inside.position = Vector2(60, -30)
	inside.size = Vector2(190, 190)
	inside.shape = SoftMask.MaskShape.ELLIPSE
	g.add_child(inside)
	var inside_fill := ColorRect.new()
	inside_fill.color = Color(1, 1, 1, 0.92)
	inside_fill.size = Vector2(190, 190)
	inside.add_child(inside_fill)

	# Smaller than its cell and set in the middle of it, because turning a panel makes its corners stand out past its own
	# rectangle and they would otherwise come down over the caption
	var turned_size := Vector2(180, 110)
	var h := _tile(Vector2(gap.x * 3, gap.y), tile, "turned, and still one pixel")
	h.position += (tile - turned_size) * 0.5
	h.size = turned_size
	h.radius = 30.0
	h.pivot_offset = turned_size * 0.5
	h.rotation_degrees = -14.0
	_swatch(h, turned_size, cool[0], warm[1])

	var scroll := _tile(Vector2(0, gap.y * 2), Vector2(470, 150), "a list that fades out at its edges")
	scroll.radius = 12.0
	scroll.edge_blur = 34.0
	var rows := VBoxContainer.new()
	rows.size = Vector2(440, 150)
	# Indented, so the blurred left edge falls in the margin and not over the first letter
	rows.position = Vector2(18, -16)
	scroll.add_child(rows)
	for i in 6:
		var row := MsdfText.new()
		row.font = _ui
		row.text = "Row %d   —   masks cut anything under them" % (i + 1)
		row.font_size = 19.0
		row.size = Vector2(440, 28)
		row.autowrap = false
		rows.add_child(row)

	# A spotlight: a dark sheet with an elliptical hole in it, laid over a picture. The picture is a child of the page and not
	# of the mask, so the mask cuts the sheet alone and leaves the picture whole.
	var spot_at := Vector2(530, gap.y * 2)
	var spot_size := Vector2(470, 150)
	var under := Control.new()
	under.position = spot_at
	under.size = spot_size
	_body.add_child(under)
	_swatch(under, spot_size, warm[0], cool[1])

	var spot := _tile(spot_at, spot_size, "a hole over a picture lets the clicks through too")
	spot.shape = SoftMask.MaskShape.ELLIPSE
	spot.invert = true
	spot.inset = 40.0
	var scrim := ColorRect.new()
	scrim.color = Color(0.02, 0.02, 0.04, 0.86)
	scrim.size = spot_size
	spot.add_child(scrim)

func _page_liquid_glass() -> void:
	# The scenery runs up past the top of the page, because the glass bends what is above it as well as behind it
	var back := TextureRect.new()
	back.texture = _scenery
	back.position = Vector2(0, -24)
	back.size = Vector2(1050, 668)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_SCALE
	_body.add_child(back)

	var card := LiquidGlass.new()
	card.position = Vector2(60, 90)
	card.size = Vector2(360, 230)
	card.radius = 44.0
	card.bevel = 40.0
	card.refraction = 60.0
	card.tint = Color(1, 1, 1, 0.06)
	_body.add_child(card)
	var card_mask := SoftMask.new()
	card_mask.position = card.position
	card_mask.size = card.size
	card_mask.radius = 44.0
	_body.add_child(card_mask)
	var heading := MsdfText.new()
	heading.font = _ui
	heading.text = "Liquid glass"
	heading.font_size = 38.0
	heading.position = Vector2(28, 28)
	heading.size = Vector2(320, 60)
	heading.autowrap = false
	card_mask.add_child(heading)
	var body := MsdfText.new()
	body.font = _ui
	body.text = "It bends the screen behind it at the edges, so it needs no picture to point at."
	body.font_size = 19.0
	body.color = Color(1, 1, 1, 0.82)
	body.position = Vector2(28, 90)
	body.size = Vector2(300, 120)
	card_mask.add_child(body)

	var lens := LiquidGlass.new()
	lens.position = Vector2(470, 110)
	lens.size = Vector2(210, 210)
	lens.radius = LiquidGlass.PILL
	lens.bevel = 100.0
	lens.refraction = 110.0
	lens.dispersion = 0.5
	_body.add_child(lens)
	_label("a lens, with the colours split", Vector2(470, 332), 15.0)

	var frosted := LiquidGlass.new()
	frosted.position = Vector2(730, 90)
	frosted.size = Vector2(250, 92)
	frosted.radius = LiquidGlass.PILL
	frosted.bevel = 40.0
	frosted.refraction = 26.0
	frosted.blur = 3.2
	frosted.tint = Color(1, 1, 1, 0.14)
	_body.add_child(frosted)
	_label("frosted", Vector2(730, 192), 15.0)

	for i in 3:
		var button := LiquidGlass.new()
		button.position = Vector2(730.0 + float(i) * 88.0, 224.0)
		button.size = Vector2(76, 76)
		button.radius = LiquidGlass.PILL
		button.bevel = 34.0
		button.refraction = 52.0
		button.dispersion = 0.25
		_body.add_child(button)
	_label("round glass buttons", Vector2(730, 312), 15.0)

	_label("The card has a Soft Mask of the same shape over it, so its text is cut to the glass.", Vector2(60, 370), 17.0)

func _page_msdf_text() -> void:
	var big := MsdfText.new()
	big.font = _title
	big.text = "Victory"
	big.font_size = 128.0
	big.position = Vector2(0, 0)
	big.size = Vector2(700, 170)
	big.autowrap = false
	_body.add_child(big)
	_label("one font, baked once, sharp at any size", Vector2(0, 150), 15.0)

	var sizes := [10, 14, 18, 24, 32]
	var x := 0.0
	for px: int in sizes:
		var node := MsdfText.new()
		node.font = _ui
		node.text = "%dpx Sphinx" % px
		node.font_size = float(px)
		node.position = Vector2(x, 200)
		node.size = Vector2(240, 70)
		node.autowrap = false
		_body.add_child(node)
		x += float(px) * 6.2
	_label("small sizes", Vector2(0, 274), 15.0)

	var scaled := MsdfText.new()
	scaled.font = _ui
	scaled.text = "scaled 8x"
	scaled.font_size = 16.0
	scaled.position = Vector2(0, 320)
	scaled.size = Vector2(200, 40)
	scaled.autowrap = false
	scaled.scale = Vector2(8, 8)
	_body.add_child(scaled)

	var builtin := Label.new()
	builtin.text = "scaled 8x"
	builtin.add_theme_font_size_override("font_size", 16)
	builtin.position = Vector2(0, 450)
	builtin.scale = Vector2(8, 8)
	_body.add_child(builtin)
	# Below the scaled Label, which is 16 px over eight and so runs to about y 605
	_label("MSDF Text at 16 px, scaled eight times, and Godot's own Label the same way", Vector2(0, 622), 16.0)

	var outlined := MsdfText.new()
	outlined.font = _display
	outlined.text = "Outline"
	outlined.font_size = 78.0
	outlined.outline_width = 7.0
	outlined.outline_color = Color(0.06, 0.07, 0.12)
	outlined.position = Vector2(620, 180)
	outlined.size = Vector2(400, 110)
	outlined.autowrap = false
	_body.add_child(outlined)

	var shadowed := MsdfText.new()
	shadowed.font = _display
	shadowed.text = "Shadow"
	shadowed.font_size = 78.0
	shadowed.shadow_color = Color(0.95, 0.25, 0.45, 0.95)
	shadowed.shadow_offset = Vector2(0, 10)
	shadowed.shadow_blur = 5.0
	shadowed.position = Vector2(620, 300)
	shadowed.size = Vector2(400, 110)
	shadowed.autowrap = false
	_body.add_child(shadowed)

	var turned := MsdfText.new()
	turned.font = _display
	turned.text = "Turned"
	turned.font_size = 70.0
	turned.outline_width = 5.0
	turned.outline_color = Color(0.2, 0.9, 0.8)
	turned.position = Vector2(620, 430)
	turned.size = Vector2(400, 110)
	turned.autowrap = false
	turned.pivot_offset = Vector2(150, 50)
	turned.rotation_degrees = -8.0
	_body.add_child(turned)

func _page_rich_text() -> void:
	var lines := [
		"<b>Bold</b>, <i>italic</i>, <u>underlined</u>, <s>struck</s>",
		"<color=#3ddbb4>coloured</color>, <#ffb340>short form</color>, <alpha=#80>half there</alpha>",
		"<size=42>big</size> next to <size=60%>small</size> in one line",
		"Costs <sprite=coin> 400, deals <sprite=gem> 12, heals <sprite=heart> 3",
		"A sprite can take the colour of the text: <color=#ff5577>pink <sprite name=\"heart\" tint=1></color>",
		"See <link=burn><color=#5bc8ff><u>Burn</u></color></link> and <link=frost><color=#5bc8ff><u>Frost</u></color></link>",
		"A tag that is not known, like <notatag>, is shown as it is",
	]
	var y := 0.0
	for body: String in lines:
		var node := MsdfText.new()
		node.font = _ui
		node.text = body
		node.font_size = 30.0
		node.sprites = _icons
		node.position = Vector2(0, y)
		node.size = Vector2(900, 54)
		node.autowrap = false
		_body.add_child(node)
		y += 58.0
	var links := MsdfLinks.new()
	links.size = Vector2(900, 54)
	var host := _body.get_child(5) as MsdfText
	host.mouse_filter = Control.MOUSE_FILTER_PASS
	host.add_child(links)
	var answer := _label("click a link", Vector2(0, y + 40.0), 22.0)
	links.clicked.connect(func(id: String) -> void: answer.text = "clicked: %s" % id)

	var style := MsdfStyle.new()
	style.name = &"Damage"
	style.opening = "<b><color=#ff4a5e><size=+14>"
	var sheet := MsdfStyleSheet.new()
	sheet.styles = [style]
	var styled := MsdfText.new()
	styled.font = _ui
	styled.style_sheet = sheet
	styled.text = "A style sheet: deals <style=Damage>120</style> damage"
	styled.font_size = 30.0
	styled.position = Vector2(0, y + 90.0)
	styled.size = Vector2(900, 54)
	styled.autowrap = false
	_body.add_child(styled)

func _page_world() -> void:
	var rows := [
		{"font": _arabic, "text": "اللغة العربية تتصل حروفها", "note": "Arabic: the letters join"},
		{"font": _arabic, "text": "رقم 2024 في جملة عربية", "note": "Arabic with digits, put in the right order"},
		{"font": _thai, "text": "ภาษาไทยมีวรรณยุกต์", "note": "Thai: the marks sit where the font puts them"},
		{"font": _ui, "text": "한국어 줄바꿈은 낱말을 지킵니다", "note": "Korean"},
		{"font": _ui, "text": "日本語のテキストも折り返します", "note": "Japanese"},
		{"font": _ui, "text": "Ελληνικά, Русский, Українська", "note": "Greek and Cyrillic"},
	]
	var y := 0.0
	for row: Dictionary in rows:
		var node := MsdfText.new()
		node.font = row["font"]
		node.text = row["text"]
		node.font_size = 40.0
		node.position = Vector2(0, y)
		node.size = Vector2(620, 60)
		node.autowrap = false
		_body.add_child(node)
		_label(row["note"], Vector2(650, y + 12.0), 16.0)
		y += 76.0

	var mixed := MsdfText.new()
	mixed.font = _arabic
	mixed.text = "A Hebrew word שלום inside an English line"
	mixed.font_size = 34.0
	mixed.position = Vector2(0, y + 20.0)
	mixed.size = Vector2(900, 60)
	mixed.autowrap = false
	_body.add_child(mixed)
	_label("Godot orders the two directions; this node only draws the result", Vector2(0, y + 68.0), 16.0)

	var rtl := MsdfText.new()
	rtl.font = _arabic
	rtl.text = "تبدأ من اليمين"
	rtl.font_size = 34.0
	rtl.writing_direction = MsdfText.Writing.RTL
	rtl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rtl.position = Vector2(0, y + 110.0)
	rtl.size = Vector2(620, 60)
	rtl.autowrap = false
	_body.add_child(rtl)
	_label("the same line set to run from the right", Vector2(650, y + 122.0), 16.0)

func _page_effects() -> void:
	var rows := [
		{"effect": MsdfText.Effect.AURORA, "glow": 0.0, "text": "aurora", "note": "aurora, filling the letters"},
		{"effect": MsdfText.Effect.AURORA, "glow": 14.0, "text": "aurora", "note": "aurora with a glow"},
		{"effect": MsdfText.Effect.HOLOGRAM, "glow": 0.0, "text": "hologram", "note": "hologram, filling the letters"},
		{"effect": MsdfText.Effect.HOLOGRAM, "glow": 14.0, "text": "hologram", "note": "hologram with a glow"},
	]
	var y := 0.0
	for row: Dictionary in rows:
		var node := MsdfText.new()
		node.font = _display
		node.text = row["text"]
		node.font_size = 86.0
		node.effect = row["effect"]
		node.glow_width = row["glow"]
		node.glow_strength = 0.85
		node.position = Vector2(0, y)
		node.size = Vector2(620, 120)
		node.autowrap = false
		_body.add_child(node)
		_label(row["note"], Vector2(640, y + 46.0), 17.0)
		y += 128.0

	var with_outline := MsdfText.new()
	with_outline.font = _display
	with_outline.text = "and still outlined"
	with_outline.font_size = 58.0
	with_outline.effect = MsdfText.Effect.AURORA
	with_outline.glow_width = 8.0
	with_outline.outline_width = 5.0
	with_outline.outline_color = Color(0.05, 0.06, 0.1)
	with_outline.position = Vector2(0, y + 10.0)
	with_outline.size = Vector2(900, 90)
	with_outline.autowrap = false
	_body.add_child(with_outline)
