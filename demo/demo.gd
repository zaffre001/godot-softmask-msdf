# The demo. Every page is built in code, so the repository carries no scene files that are hard to read in a diff and no
# binary art: the pictures are drawn in pictures.gd and stripes.gdshader when the demo starts.
#
# Keys 1 to 9 change the page, or use the buttons at the top right. Each page fills the whole window, because each one is
# also a picture in the README (demo/shots.tscn takes them).
extends Control

const Pictures := preload("res://demo/pictures.gd")
const STRIPES := preload("res://demo/stripes.gdshader")
const BatchingPage := preload("res://demo/batching_page.gd")

const PAGES := ["Soft Mask", "Liquid Glass", "MSDF Text", "Rich text", "The world", "Light effects",
		"Compared: text", "Compared: masks", "Compared: batching"]

const BACKGROUND := Color(0.086, 0.098, 0.17)
const PANEL := Color(0.14, 0.16, 0.29)
const LAVENDER := Color(0.62, 0.66, 0.87)
const YELLOW := Color(1.0, 0.83, 0.25)
const PINK := Color(0.96, 0.35, 0.47)
const MINT := Color(0.24, 0.86, 0.68)
const INK := Color(0.05, 0.06, 0.11)
const LEVEL_UP := "res://demo/fonts/LevelUp-Bold.ttf"

var _page := 0
var _body: Control
var _nav: HBoxContainer
var _buttons: Array[Button] = []
var _star: ImageTexture
var _icons: MsdfSpriteSheet
var _ui: MsdfFont
# Plain text in the display face: a narrow distance range, so the edge keeps its greys
var _title: MsdfFont
# The same face for outlines, shadows and glows: a range wide enough for them, and a slightly rougher edge for it
var _display: MsdfFont
var _arabic: MsdfFont
var _thai: MsdfFont

func _ready() -> void:
	RenderingServer.set_default_clear_color(BACKGROUND)
	_star = Pictures.star()
	_icons = Pictures.icons()
	# Nothing on these pages puts an outline or a glow on the body face, so the range is set by the smallest size drawn: it
	# only has to cover the one pixel the edge fades over. Every texel past that is edge smoothness given away.
	_ui = _font("res://demo/fonts/Inter-Regular.otf", 10)
	_ui.fallbacks = [load("res://demo/fonts/NotoSansThai-Regular.ttf")]
	_title = _font(LEVEL_UP, 8)
	# The widest ask on these pages is a glow of 16 at 150 px with an outline of 2 under it: 18 px of reach, which is range 16
	# at 150 px, and an outline of 8 at 64 px, range 16 too. The shadow under the headline spreads 4 and is offset, which the
	# range does not have to cover. 30 leaves room and costs little at these sizes.
	_display = _font(LEVEL_UP, 30)
	_arabic = _font("res://demo/fonts/NotoSansArabic-Regular.ttf", 10)
	_thai = _font("res://demo/fonts/NotoSansThai-Regular.ttf", 10)

	_body = Control.new()
	_body.size = Vector2(1280, 720)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)

	_nav = HBoxContainer.new()
	_nav.add_theme_constant_override("separation", 4)
	_nav.modulate = Color(1, 1, 1, 0.8)
	add_child(_nav)
	for i in PAGES.size():
		var button := Button.new()
		button.text = str(i + 1)
		button.tooltip_text = PAGES[i]
		button.custom_minimum_size = Vector2(30, 28)
		button.add_theme_font_size_override("font_size", 14)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(show_page.bind(i))
		_nav.add_child(button)
		_buttons.append(button)
	_nav.position = Vector2(1280.0 - 12.0 - 34.0 * float(PAGES.size()), 8.0)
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

## The page buttons, which the screenshots leave out.
func show_nav(on: bool) -> void:
	_nav.visible = on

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
		5: _page_effects()
		6: _page_compare_text()
		7: _page_compare_masks()
		_: _page_compare_batching()

# --- the pieces every page uses ------------------------------------------------------------------------------------------

func _text(body: String, face: MsdfFont, px: float, at: Vector2, box: Vector2, tint: Color = Color.WHITE,
		parent: Control = null) -> MsdfText:
	var node := MsdfText.new()
	node.font = face
	node.text = body
	node.font_size = px
	node.color = tint
	node.position = at
	node.size = box
	node.autowrap = false
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else _body).add_child(node)
	return node

## A caption in the muted colour, centred on a box.
func _caption(body: String, at: Vector2, width: float, px: float = 20.0, parent: Control = null) -> MsdfText:
	var node := _text(body, _title, px, at, Vector2(width, px * 1.6), LAVENDER, parent)
	node.rich_text = false
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return node

## A label in the muted colour, from the left, showing its tags as they are.
func _tag_line(body: String, at: Vector2, px: float = 19.0) -> MsdfText:
	var node := _text(body, _title, px, at, Vector2(620, px * 1.6), LAVENDER)
	node.rich_text = false
	return node

func _stripes(parent: Control, rect: Rect2, from: Color = Color(0.22, 0.78, 0.97), to: Color = Color(0.38, 0.32, 0.95),
		ramp: Vector2 = Vector2(0.5, 0.5)) -> ColorRect:
	var fill := ColorRect.new()
	fill.position = rect.position
	fill.size = rect.size
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = STRIPES
	material.set_shader_parameter("from_color", from)
	material.set_shader_parameter("to_color", to)
	material.set_shader_parameter("ramp", ramp)
	fill.material = material
	parent.add_child(fill)
	return fill

func _panel(rect: Rect2, tint: Color = PANEL, radius: int = 22) -> Panel:
	var panel := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = tint
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", box)
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(panel)
	return panel

## The words SOFT MASK in two big outlined lines, wider than the tile so the mask has something to cut.
func _soft_mask_words(parent: Control, box: Vector2, px: float = 94.0) -> MsdfText:
	var node := _text("SOFT\nMASK", _display, px, Vector2(-60, box.y * 0.5 - px * 1.08), Vector2(box.x + 120, px * 2.4),
			Color.WHITE, parent)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.outline_width = px * 0.065
	node.outline_color = INK
	node.line_spacing = -px * 0.2
	return node

## A mask with stripes and the words under it, and a caption below.
func _mask_tile(at: Vector2, tile: Vector2, caption: String) -> SoftMask:
	var mask := SoftMask.new()
	mask.position = at
	mask.size = tile
	_body.add_child(mask)
	_stripes(mask, Rect2(Vector2.ZERO, tile))
	_soft_mask_words(mask, tile)
	_caption(caption, Vector2(at.x - 20.0, at.y + tile.y + 12.0), tile.x + 40.0, 21.0)
	return mask

func _circle(center: Vector2, radius: float, tint: Color) -> SoftMask:
	var mask := SoftMask.new()
	mask.shape = SoftMask.MaskShape.ELLIPSE
	mask.position = center - Vector2(radius, radius)
	mask.size = Vector2(radius, radius) * 2.0
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(mask)
	var fill := ColorRect.new()
	fill.color = tint
	fill.size = mask.size
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.add_child(fill)
	return mask

# --- the pages -----------------------------------------------------------------------------------------------------------

func _page_soft_mask() -> void:
	var tile := Vector2(272, 240)
	var xs := [36.0, 348.0, 660.0, 972.0]
	var top := 52.0
	var low := 392.0

	var a := _mask_tile(Vector2(xs[0], top), tile, "Radius per corner")
	a.per_corner = true
	a.corner_radii = Vector4(30, 8, 76, 12)

	var b := _mask_tile(Vector2(xs[1], top), tile, "Edge blur")
	b.radius = 18.0
	b.edge_blur = 30.0

	var c := _mask_tile(Vector2(xs[2], top), tile, "Ellipse")
	c.shape = SoftMask.MaskShape.ELLIPSE

	var d := _mask_tile(Vector2(xs[3], top), tile, "Invert")
	d.shape = SoftMask.MaskShape.ELLIPSE
	d.invert = true
	d.inset = 58.0

	# The star is square, so its tiles are too
	var square := Vector2(tile.y, tile.y)
	var e := _mask_tile(Vector2(xs[0] + (tile.x - square.x) * 0.5, low), square, "Picture")
	e.shape = SoftMask.MaskShape.NONE
	e.texture = _star
	e.channel = SoftMask.MaskChannel.ALPHA

	var f := _mask_tile(Vector2(xs[1] + (tile.x - square.x) * 0.5, low), square, "Picture, blurred")
	f.shape = SoftMask.MaskShape.NONE
	f.texture = _star
	f.channel = SoftMask.MaskChannel.ALPHA
	f.texture_blur = 16.0

	# Two masks, one inside the other: the inner one is an ellipse that reaches past the outer one, and the outer one cuts it
	var g := SoftMask.new()
	g.position = Vector2(xs[2], low)
	g.size = tile
	g.radius = 18.0
	g.edge_blur = 22.0
	_body.add_child(g)
	_stripes(g, Rect2(Vector2.ZERO, tile))
	var inner := SoftMask.new()
	inner.shape = SoftMask.MaskShape.ELLIPSE
	inner.position = Vector2(60, 26)
	inner.size = Vector2(250, 250)
	g.add_child(inner)
	var pink := ColorRect.new()
	pink.color = PINK
	pink.size = inner.size
	inner.add_child(pink)
	_soft_mask_words(inner, inner.size, 86.0)
	_caption("Nested", Vector2(xs[2] - 20.0, low + tile.y + 12.0), tile.x + 40.0, 21.0)

	var h := _mask_tile(Vector2(xs[3], low), tile, "Turned")
	h.radius = 40.0
	h.pivot_offset = tile * 0.5
	h.rotation_degrees = -5.0

func _page_liquid_glass() -> void:
	# Behind the glass: stripes, four circles and two lines of big type, so every bend has something to show
	_stripes(_body, Rect2(0, 0, 1280, 720), Color(0.20, 0.80, 0.97), Color(0.36, 0.30, 0.93), Vector2(-0.55, 0.55))
	_circle(Vector2(140, 150), 165.0, Color(0.97, 0.36, 0.45))
	_circle(Vector2(1090, 96), 170.0, Color(0.16, 0.13, 0.55))
	_circle(Vector2(540, 410), 122.0, Color(1.0, 0.82, 0.25))
	_circle(Vector2(1166, 606), 180.0, Color(0.24, 0.85, 0.68))
	_text("at any size", _title, 150.0, Vector2(500, 150), Vector2(900, 200))
	_text("SOFT MASK SOFT MASK", _title, 150.0, Vector2(-60, 470), Vector2(1600, 200), INK)

	var card := LiquidGlass.new()
	card.position = Vector2(96, 136)
	card.size = Vector2(448, 352)
	card.radius = 44.0
	card.bevel = 44.0
	card.refraction = 36.0
	card.blur = 2.0
	card.tint = Color(1, 1, 1, 0.08)
	_body.add_child(card)
	# A mask of the same shape over the card, so what is written on it is cut to the glass
	var card_mask := SoftMask.new()
	card_mask.position = card.position
	card_mask.size = card.size
	card_mask.radius = 44.0
	_body.add_child(card_mask)
	_text("Liquid Glass", _title, 46.0, Vector2(40, 64), Vector2(400, 70), Color.WHITE, card_mask)
	var line := _text("가장자리에서 뒤 배경이 휘고,\n빛이 테두리에 맺힙니다.", _title, 25.0, Vector2(40, 150), Vector2(380, 100),
			Color(1, 1, 1, 0.92), card_mask)
	line.line_spacing = 4.0

	var lens := LiquidGlass.new()
	lens.position = Vector2(752, 96)
	lens.size = Vector2(352, 352)
	lens.radius = LiquidGlass.PILL
	lens.bevel = 170.0
	lens.refraction = 70.0
	lens.blur = 2.2
	lens.dispersion = 0.35
	lens.tint = Color(1, 1, 1, 0.06)
	_body.add_child(lens)

	var frosted := LiquidGlass.new()
	frosted.position = Vector2(96, 548)
	frosted.size = Vector2(448, 104)
	frosted.radius = LiquidGlass.PILL
	frosted.bevel = 44.0
	frosted.refraction = 30.0
	frosted.blur = 4.0
	frosted.tint = Color(1, 1, 1, 0.16)
	_body.add_child(frosted)
	var word := _text("Frosted", _title, 40.0, frosted.position + Vector2(0, 24), Vector2(448, 60))
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var marks := ["★", "♥", "♪"]
	for i in 3:
		var button := LiquidGlass.new()
		button.position = Vector2(612.0 + float(i) * 152.0, 540.0)
		button.size = Vector2(120, 120)
		button.radius = LiquidGlass.PILL
		button.bevel = 56.0
		button.refraction = 30.0
		button.blur = 1.6
		button.dispersion = 0.25
		button.tint = Color(1, 1, 1, 0.1)
		_body.add_child(button)
		var mark := _text(marks[i], _title, 58.0, button.position + Vector2(0, 26), Vector2(120, 80))
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _page_msdf_text() -> void:
	var headline := _text("Sharp at any size", _display, 124.0, Vector2(0, 30), Vector2(1280, 170), YELLOW)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	headline.outline_width = 8.0
	headline.outline_color = INK
	headline.shadow_color = PINK
	headline.shadow_offset = Vector2(0, 10)
	headline.shadow_spread = 4.0
	headline.shadow_blur = 0.0

	var y := 226.0
	for px: float in [14.0, 20.0, 28.0, 40.0]:
		_text("%d px  Quick fox 다람쥐 0123" % int(px), _title, px, Vector2(34, y), Vector2(640, px * 1.6))
		y += px * 1.25 + 12.0
	_tag_line("Not baked: each letter is made the first time it is drawn", Vector2(34, 408))
	_text("★ → ① é ß Ж Ω ♥ ♪ カナ 한글", _title, 38.0, Vector2(34, 436), Vector2(640, 60), MINT)

	var outlined := _text("Outline", _display, 64.0, Vector2(40, 510), Vector2(300, 90))
	outlined.outline_width = 8.0
	outlined.outline_color = PINK
	var shadowed := _text("Shadow", _display, 64.0, Vector2(330, 510), Vector2(300, 90))
	shadowed.shadow_color = MINT
	shadowed.shadow_offset = Vector2(5, 7)
	shadowed.shadow_spread = 2.0
	shadowed.shadow_blur = 1.0
	var tilted := _text("<i>Turned text stays sharp</i>", _title, 40.0, Vector2(90, 584), Vector2(560, 60), YELLOW)
	tilted.pivot_offset = Vector2(0, 30)
	tilted.rotation_degrees = 7.0

	# The same letters at 28 px, scaled four times: Godot's Label enlarges a picture of them, MSDF Text draws them again
	var face: FontFile = load(LEVEL_UP)
	var baseline := 150.0
	var tile := Vector2(280, 184)
	var left := _panel(Rect2(Vector2(668, 228), tile))
	left.clip_contents = true
	var label := Label.new()
	label.text = "Rag"
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", 28)
	label.scale = Vector2(4, 4)
	label.position = Vector2(28, baseline - face.get_ascent(28) * 4.0)
	left.add_child(label)
	_caption("Label, scaled 4x", Vector2(668, 424), tile.x, 21.0)

	var right := _panel(Rect2(Vector2(968, 228), tile))
	right.clip_contents = true
	var scaled := _text("Rag", _title, 28.0, Vector2(28, baseline - face.get_ascent(28) * 4.0), Vector2(120, 50),
			Color.WHITE, right)
	scaled.scale = Vector2(4, 4)
	_caption("MSDF Text, scaled 4x", Vector2(968, 424), tile.x, 21.0)

	# Korean is set with the word kept whole; break_anywhere lets a line end between any two syllables instead
	var body := "한국어 문장은 어절에서도 글자 사이에서도 줄을 바꿀 수 있습니다."
	var low := Vector2(280, 172)
	for i in 2:
		var at := Vector2(668.0 + float(i) * 300.0, 500.0)
		_panel(Rect2(at, low))
		var wrap := _text(body, _title, 25.0, at + Vector2(24, 20), Vector2(low.x - 44.0, low.y - 30.0))
		wrap.autowrap = true
		wrap.break_anywhere = i == 1
		wrap.line_spacing = 2.0
		_caption("Line break: word" if i == 0 else "Line break: anywhere", Vector2(at.x, 680), low.x, 21.0)

func _page_rich_text() -> void:
	var rows := [
		["<b>  <i>  <u>  <s>", "Plain <b>Bold</b> <i>Italic</i> <u>Under</u> <s>Strike</s>"],
		["<color=#3ddbb4>  <#ffd23f>  <alpha=#60>",
				"<color=#3ddbb4>Mint</color> <#ffd23f>Gold</color> <#ffa53a>Orange</color> <alpha=#60>Faint</alpha>"],
		["<size=150%>  <size=-16>  <size=60>", "Base <size=150%>150%</size> <size=-16>-16</size> <size=60>60</size>"],
	]
	var y := 46.0
	for row: Array in rows:
		_tag_line(row[0], Vector2(48, y))
		var sample := _text(row[1], _ui, 38.0, Vector2(48, y + 28.0), Vector2(600, 90))
		sample.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		y += 128.0
	_tag_line("Tags inside tags, over a line break", Vector2(48, y))
	var nested := _text("공격력 <color=#ff4a5e><size=+8>+250</size></color> 증가, <u>3턴 동안 <#ffd23f>치명타 확률</color></u> 두 배",
			_title, 34.0, Vector2(48, y + 30.0), Vector2(560, 110))
	nested.autowrap = true
	var all := _text("One <i>material</i> for <u><color=#3ddbb4>all of it</color></u>", _display, 46.0,
			Vector2(48, y + 146.0), Vector2(640, 80))
	all.outline_width = 5.0
	all.outline_color = PINK

	var tile := Vector2(560, 248)
	_panel(Rect2(Vector2(680, 40), tile))
	var costs := _text("Costs <sprite=coin> 400\nDeals <sprite=gem> 12   Heals <sprite=heart> 3", _ui, 42.0,
			Vector2(712, 82), Vector2(520, 180))
	costs.sprites = _icons
	costs.line_spacing = 14.0
	_caption("<sprite>: pictures in the line, in the same draw call", Vector2(680, 300), tile.x, 21.0)

	_panel(Rect2(Vector2(680, 372), tile))
	var style := MsdfStyle.new()
	style.name = &"Damage"
	style.opening = "<b><color=#ff4a5e><size=+14>"
	var sheet := MsdfStyleSheet.new()
	sheet.styles = [style]
	var links := _text("See <link=burn><color=#5bc8ff><u>Burn</u></color></link> and " +
			"<link=frost><color=#5bc8ff><u>Frost</u></color></link>\nDeals <style=Damage>120</style> damage", _ui, 42.0,
			Vector2(712, 408), Vector2(520, 150))
	links.style_sheet = sheet
	links.line_spacing = 10.0
	links.mouse_filter = Control.MOUSE_FILTER_PASS
	var clicks := MsdfLinks.new()
	clicks.size = links.size
	links.add_child(clicks)
	var answer := _text("click a link", _title, 20.0, Vector2(712, 566), Vector2(400, 36), LAVENDER)
	clicks.clicked.connect(func(id: String) -> void: answer.text = "clicked: %s" % id)
	_caption("<link> to click, <style> from a style sheet", Vector2(680, 632), tile.x, 21.0)

func _page_world() -> void:
	var heading := _text("One text for every script", _title, 58.0, Vector2(0, 22), Vector2(1280, 80), YELLOW)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var rows := [
		{"note": "Arabic: letters join, marks sit on them, right to left", "font": _arabic, "px": 44.0,
				"text": "كَتَبَ الطَّالِبُ الدَّرْسَ", "right": true},
		{"note": "Numbers and brackets inside Arabic", "font": _arabic, "px": 40.0,
				"text": "السعر 250 ريال (خصم 20%)", "right": true},
		{"note": "Hebrew from the fallback, in a left to right line", "font": _title, "px": 40.0,
				"text": "The word שָׁלוֹם means peace.", "right": false},
		{"note": "Thai: marks stack, and lines break between words", "font": _thai, "px": 44.0,
				"text": "น้ำใจภาษาไทยที่สุด", "right": false},
		{"note": "Cyrillic and Greek, kerned", "font": _ui, "px": 38.0,
				"text": "Съешь же ещё этих булок · Γειά σου", "right": false},
	]
	var y := 112.0
	for row: Dictionary in rows:
		_tag_line(row["note"], Vector2(28, y), 18.0)
		var line := _text(row["text"], row["font"], row["px"], Vector2(28, y + 22.0), Vector2(620, 72))
		if row["right"]:
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 118.0

	_panel(Rect2(Vector2(736, 112), Vector2(448, 420)))
	var japanese := _text("吾輩は猫である。名前はまだ無い。どこで生れたかとんと見当がつかぬ。" +
			"何でも薄暗いじめじめした所で「ニャーニャー」泣いていた事だけは記憶している。",
			_ui, 30.0, Vector2(764, 140), Vector2(392, 370))
	japanese.autowrap = true
	japanese.language = "ja"
	japanese.line_spacing = 8.0
	japanese.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption("Japanese: no line starts with 。 or 」", Vector2(736, 546), 448.0, 20.0)
	var korean := _text("Korean words stay whole · 한국어 어절은 통째로", _title, 30.0, Vector2(760, 600), Vector2(400, 100),
			MINT)
	korean.autowrap = true
	korean.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _page_effects() -> void:
	var rows := [
		{"effect": MsdfText.Effect.AURORA, "word": "AURORA", "small": "오로라", "outline": 0.0},
		{"effect": MsdfText.Effect.HOLOGRAM, "word": "HOLOGRAM", "small": "홀로그램", "outline": 2.0},
	]
	for i in rows.size():
		var row: Dictionary = rows[i]
		var top := 16.0 + float(i) * 356.0
		_panel(Rect2(Vector2(32, top), Vector2(1216, 332)), Color(0.04, 0.045, 0.08), 30)
		var word := _text(row["word"], _display, 150.0, Vector2(32, top + 40.0), Vector2(1216, 190))
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word.effect = row["effect"]
		word.glow_width = 16.0
		word.glow_strength = 0.9
		word.outline_width = row["outline"]
		word.outline_color = Color(0.3, 0.5, 1.0)
		var small := _text(row["small"], _display, 64.0, Vector2(32, top + 216.0), Vector2(1216, 90))
		small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		small.effect = row["effect"]
		small.glow_width = 10.0
		small.glow_strength = 0.9

## The same two letters at 272 px four ways: three with Godot's own Label, and one with MSDF Text. The picture this page makes
## is cut to its top 384 rows.
func _page_compare_text() -> void:
	var face: FontFile = load(LEVEL_UP)
	# Godot's own MSDF: the same face with the switch turned on and Godot's defaults left as they are (48 px, range 16)
	var godot_msdf := face.duplicate() as FontFile
	godot_msdf.multichannel_signed_distance_field = true
	var px := 272.0
	var tile := Vector2(290, 300)
	var baseline := 262.0
	var names := ["Label, 68 px scaled 4x", "Label at 272 px", "Label, Godot's MSDF", "MSDF Text"]
	for i in 4:
		var at := Vector2(24.0 + float(i) * 312.0, 18.0)
		var panel := _panel(Rect2(at, tile), PANEL, 6)
		panel.clip_contents = true
		var top := baseline - face.get_ascent(int(px))
		match i:
			0:
				var small := Label.new()
				small.text = "Rk"
				small.add_theme_font_override("font", face)
				small.add_theme_font_size_override("font_size", int(px / 4.0))
				small.scale = Vector2(4, 4)
				small.position = Vector2(14, baseline - face.get_ascent(int(px / 4.0)) * 4.0)
				panel.add_child(small)
			1, 2:
				var big := Label.new()
				big.text = "Rk"
				big.add_theme_font_override("font", face if i == 1 else godot_msdf)
				big.add_theme_font_size_override("font_size", int(px))
				big.position = Vector2(14, top)
				panel.add_child(big)
			_:
				_text("Rk", _title, px, Vector2(14, top), Vector2(400, 360), Color.WHITE, panel)
		var name := _text(names[i], _title, 22.0, Vector2(at.x, 334), Vector2(tile.x, 36))
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## What Godot can cut a control to on its own, next to SoftMask: clip_contents on a Control, and clip_children on a Panel with
## rounded corners. Every cell holds the same stripes and words, larger than the cell, so the cut is what shows.
func _page_compare_masks() -> void:
	var columns := ["clip_contents", "clip_children", "SoftMask"]
	var rows := ["Rounded corners", "Soft edge", "Turned", "A hole"]
	var cell := Vector2(300, 128)
	var x0 := 296.0
	var y0 := 78.0
	var step := Vector2(324, 160)
	for c in columns.size():
		var name := _text(columns[c], _title, 26.0, Vector2(x0 + float(c) * step.x, 22.0), Vector2(cell.x, 40))
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for r in rows.size():
		var y := y0 + float(r) * step.y
		var label := _text(rows[r], _title, 24.0, Vector2(28, y + cell.y * 0.5 - 18.0), Vector2(250, 40), LAVENDER)
		label.rich_text = false
		for c in columns.size():
			var at := Vector2(x0 + float(c) * step.x, y)
			var host := _compare_host(columns[c], rows[r], at, cell)
			if host == null:
				var nope := _text("no way to do this", _title, 21.0, at + Vector2(0, cell.y * 0.5 - 16.0),
						Vector2(cell.x, 36), Color(LAVENDER, 0.55))
				nope.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				continue
			# What goes inside: wider and taller than the cell on every side
			var spill := Vector2(36, 30)
			_stripes(host, Rect2(-spill, cell + spill * 2.0))
			var words := _text("SOFT MASK", _display, 66.0, Vector2(-spill.x, cell.y * 0.5 - 46.0),
					Vector2(cell.x + spill.x * 2.0, 100), Color.WHITE, host)
			words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			words.outline_width = 4.5
			words.outline_color = INK

## The same 48 lines of UI text four ways, with the draw calls each way costs, read live. See batching_page.gd.
func _page_compare_batching() -> void:
	var page := BatchingPage.new()
	_body.add_child(page)
	page.setup(_title, LAVENDER, PANEL)

## The node that does the cutting in one cell, or null where that way of cutting cannot do what the row asks.
func _compare_host(kind: String, row: String, at: Vector2, cell: Vector2) -> Control:
	var radius := 40.0
	var host: Control
	match kind:
		"clip_contents":
			if row == "A hole":
				return null
			# clip_contents only ever cuts to the rectangle: no corners, no soft edge
			host = Control.new()
			host.clip_contents = true
		"clip_children":
			# A Panel draws the shape, and clip_children keeps its children inside what it drew. The softest edge a StyleBoxFlat
			# can give is its antialiasing width, which stops at 10 px. A hole is a frame with no middle: hard edged, and only
			# the shapes a StyleBoxFlat can draw.
			var panel := Panel.new()
			var box := StyleBoxFlat.new()
			box.bg_color = Color.WHITE
			box.set_corner_radius_all(int(radius))
			box.anti_aliasing = true
			if row == "Soft edge":
				box.anti_aliasing_size = 10.0
			elif row == "A hole":
				box.draw_center = false
				box.border_color = Color.WHITE
				box.set_border_width_all(30)
				box.set_corner_radius_all(64)
			panel.add_theme_stylebox_override("panel", box)
			panel.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
			host = panel
		_:
			var mask := SoftMask.new()
			mask.radius = radius
			if row == "Soft edge":
				mask.edge_blur = 30.0
			host = mask
	host.position = at
	host.size = cell
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if row == "Turned":
		host.pivot_offset = cell * 0.5
		host.rotation_degrees = -8.0
	_body.add_child(host)
	if kind == "SoftMask" and row == "A hole":
		# An inverted ellipse inside the rounded mask: the outer one keeps the cell, the inner one cuts the hole, softly
		var hole := SoftMask.new()
		hole.shape = SoftMask.MaskShape.ELLIPSE
		hole.invert = true
		hole.inset = 26.0
		hole.edge_blur = 12.0
		hole.size = cell
		hole.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.add_child(hole)
		return hole
	return host
