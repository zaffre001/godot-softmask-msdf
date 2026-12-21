# The batching page: the same 48 lines of UI text four ways, each in a SubViewport of its own, so the draw calls each way
# costs can be read live from the rendering server. O turns the outlines on and off, M sets the texts moving. Times are
# left to tests/benchmark.gd, which says what they mean.
extends Control

const TextKinds := preload("res://demo/text_kinds.gd")

const COLUMNS := 4
const COLUMN := Vector2(296, 520)
const TOP := 146.0
const GAP := 12.0
const ROWS := 24
const PX := 17

var _kinds: TextKinds
var _title: MsdfFont
var _lavender: Color
var _ports: Array[SubViewport] = []
var _numbers: Array[MsdfText] = []
var _texts: Array = []
var _homes: Array = []
var _shown_calls: Array[int] = []
var _footer: MsdfText
var _outlines := true
var _moving := false
var _clock := 0.0

func setup(title: MsdfFont, lavender: Color, panel: Color) -> void:
	_title = title
	_lavender = lavender
	_kinds = TextKinds.new("res://demo/fonts/LevelUp-Bold.ttf")
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := (1280.0 - COLUMNS * COLUMN.x - (COLUMNS - 1) * GAP) * 0.5
	for c in COLUMNS:
		var at := Vector2(left + c * (COLUMN.x + GAP), TOP)
		var name := _line(TextKinds.NAMES[c], 22.0, Vector2(at.x, 14.0), Color.WHITE)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var number := _line("", 52.0, Vector2(at.x, 40.0), Color.WHITE)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_numbers.append(number)
		var caption := _line("draw calls", 17.0, Vector2(at.x, 104.0), _lavender)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_shown_calls.append(-1)

		var back := Panel.new()
		var box := StyleBoxFlat.new()
		box.bg_color = panel
		box.set_corner_radius_all(14)
		back.add_theme_stylebox_override("panel", box)
		back.position = at
		back.size = COLUMN
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(back)
		_ports.append(_port(c, at))
	_footer = _line("", 17.0, Vector2(0, 684), _lavender, 1280.0)
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_say_footer()
	get_tree().root.size_changed.connect(_fit_ports)
	_fit_ports()

func _exit_tree() -> void:
	if get_tree().root.size_changed.is_connected(_fit_ports):
		get_tree().root.size_changed.disconnect(_fit_ports)

func _line(body: String, px: float, at: Vector2, tint: Color, width: float = COLUMN.x) -> MsdfText:
	var node := MsdfText.new()
	node.font = _title
	node.rich_text = false
	node.text = body
	node.font_size = px
	node.color = tint
	node.position = at
	node.size = Vector2(width, px * 1.5)
	node.autowrap = false
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

## A column: its own SubViewport, drawn over the panel by a TextureRect.
func _port(kind: int, at: Vector2) -> SubViewport:
	var port := SubViewport.new()
	port.transparent_bg = true
	port.size_2d_override = Vector2i(COLUMN)
	port.size_2d_override_stretch = true
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(port)
	var shown := TextureRect.new()
	shown.texture = port.get_texture()
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_SCALE
	shown.position = at
	shown.size = COLUMN
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# What a transparent viewport holds has its colour already multiplied by its alpha
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	shown.material = blend
	add_child(shown)

	var cell := Vector2((COLUMN.x - 20.0) * 0.5, (COLUMN.y - 16.0) / ROWS)
	var list: Array = []
	var homes: Array = []
	for i in ROWS * 2:
		var column := i / ROWS
		var row := i % ROWS
		var body: String = TextKinds.WORDS[(row + column * 12) % TextKinds.WORDS.size()]
		var node := _kinds.make(kind, body, PX, i % 10, cell)
		var home := Vector2(10.0 + column * cell.x, 8.0 + row * cell.y - 2.0)
		node.position = home
		port.add_child(node)
		list.append(node)
		homes.append(home)
	_texts.append(list)
	_homes.append(homes)
	return port

## Each viewport draws as many pixels as the window gives its column, so the picture stays as sharp as the rest of the page.
func _fit_ports() -> void:
	var window := get_tree().root.size
	var scale := minf(float(window.x) / 1280.0, float(window.y) / 720.0)
	for port in _ports:
		port.size = Vector2i((COLUMN * maxf(scale, 1.0)).round())

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_O:
		set_outlines(not _outlines)
	elif key.keycode == KEY_M:
		_moving = not _moving
		if not _moving:
			_put_home()
		_say_footer()

func set_outlines(on: bool) -> void:
	_outlines = on
	for list in _texts:
		for i in list.size():
			_kinds.set_outline(list[i], i % 10 if on else -1)
	_say_footer()

func _put_home() -> void:
	for c in _texts.size():
		for i in _texts[c].size():
			_texts[c][i].position = _homes[c][i]

func _say_footer() -> void:
	_footer.text = "48 texts in each column, %s.   O: outlines on or off   M: move the texts   Renderer: %s" % [
			"in 10 outline styles" if _outlines else "without outlines",
			RenderingServer.get_current_rendering_method()]

func _process(delta: float) -> void:
	_clock += delta
	if _moving:
		for c in _texts.size():
			for i in _texts[c].size():
				_texts[c][i].position = _homes[c][i] + Vector2(sin(_clock * 2.0 + i * 0.7), cos(_clock * 1.7 + i)) * 4.0
	for c in _ports.size():
		var rid := _ports[c].get_viewport_rid()
		var calls := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		if calls != _shown_calls[c]:
			_shown_calls[c] = calls
			_numbers[c].text = str(calls)
