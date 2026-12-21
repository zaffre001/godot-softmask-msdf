extends Node2D
## Times the four ways of drawing UI text in demo/text_kinds.gd against each other: Label, Label with Godot's MSDF,
## RichTextLabel and MsdfText, with and without outlines, at a few counts, while the texts stand still, move, or change
## their text every frame. Run it on the machine and renderer you care about:
##
##   godot --path . --resolution 1280x720 res://tests/benchmark.tscn -- --out benchmark.md
##
## Options after --:  --out FILE writes the tables as Markdown as well as printing them;  --counts 200,1000;
## --frames 120 (measured, after 20 to settle);  --rendering-method is Godot's own option, before the --.
##
## Every number is a mean over the measured frames, with vsync off and no frame cap, so a frame takes as long as its work.
##   frame        wall time from one drawn frame to the next
##   main thread  from the start of the frame's process step to the rendering server starting to draw: scripts, laying
##                text out and recording what to draw
##   render CPU   the rendering server's CPU time for the frame: turning items into draw calls and handing them to the driver
##   GPU          the GPU's own time, where the driver reports it

const TextKinds := preload("res://demo/text_kinds.gd")
const SCENARIOS := ["still", "moving", "changing"]
const PX := 16
const CELL := Vector2(124, 22)

var _kinds: TextKinds
var _stage: Node2D
var _counts: Array[int] = [200, 1000]
var _frames := 120
var _settle := 20
var _out := ""
var _results: Dictionary = {}
var _first_frames: Dictionary = {}
var _scenario := "still"
var _texts: Array[Control] = []
var _homes: Array[Vector2] = []
var _tick := 0
var _process_started := 0
var _main_usec := 0

func _ready() -> void:
	_read_args()
	# First in the process step, so the time from here to frame_pre_draw is all the main thread does for a frame
	process_priority = -1000
	RenderingServer.frame_pre_draw.connect(func() -> void: _main_usec = Time.get_ticks_usec() - _process_started)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.set_default_clear_color(Color(0.086, 0.098, 0.17))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_kinds = TextKinds.new("res://demo/fonts/LevelUp-Bold.ttf")
	_stage = Node2D.new()
	add_child(_stage)
	await _bake_letters()
	for count in _counts:
		for outlined in [false, true]:
			for kind in TextKinds.NAMES.size():
				_first_frames[_key("", count, outlined, kind)] = await _create(kind, count, outlined)
				for scenario: String in SCENARIOS:
					_results[_key(scenario, count, outlined, kind)] = await _measure(scenario)
				_clear()
				print("measured %d %s, %s" % [count, TextKinds.NAMES[kind], "outlined" if outlined else "plain"])
	var report := _report()
	print("\n" + report)
	if not _out.is_empty():
		var file := FileAccess.open(_out, FileAccess.WRITE)
		if file != null:
			file.store_string(report)
			file.close()
			print("wrote ", _out)
		else:
			push_error("could not write " + _out)
	get_tree().quit()

func _read_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		match args[i]:
			"--out":
				_out = args[i + 1]
			"--counts":
				_counts.clear()
				for part in args[i + 1].split(","):
					_counts.append(int(part))
			"--frames":
				_frames = maxi(int(args[i + 1]), 1)

func _key(scenario: String, count: int, outlined: bool, kind: int) -> String:
	return "%s|%d|%s|%d" % [scenario, count, outlined, kind]

## Every letter and digit the runs draw, in every kind, so no run pays for baking glyphs that an earlier one did not.
func _bake_letters() -> void:
	var all := " ".join(TextKinds.WORDS) + " 0123456789"
	for kind in TextKinds.NAMES.size():
		for style in [-1, 0, 1, 2]:
			var node := _kinds.make(kind, all, PX, style, Vector2(1280, 30))
			_stage.add_child(node)
	for _i in 4:
		await RenderingServer.frame_post_draw
	_clear()

func _clear() -> void:
	for child in _stage.get_children():
		_stage.remove_child(child)
		child.free()
	_texts.clear()
	_homes.clear()

## Makes the texts and returns how long it took until they were first drawn, in ms.
func _create(kind: int, count: int, outlined: bool) -> float:
	await RenderingServer.frame_post_draw
	var started := Time.get_ticks_usec()
	var columns := int(1280.0 / CELL.x)
	for i in count:
		var body: String = TextKinds.WORDS[i % TextKinds.WORDS.size()]
		var node := _kinds.make(kind, body, PX, i % 10 if outlined else -1, CELL)
		# Past the rows the window holds, the grid starts over a little lower, so everything stays on screen
		var row := i / columns
		var home := Vector2(4.0 + (i % columns) * CELL.x, 4.0 + (row % 31) * CELL.y + (row / 31) * 7.0)
		node.position = home
		_stage.add_child(node)
		_texts.append(node)
		_homes.append(home)
	await RenderingServer.frame_post_draw
	return float(Time.get_ticks_usec() - started) / 1000.0

func _process(_delta: float) -> void:
	_process_started = Time.get_ticks_usec()
	_tick += 1
	match _scenario:
		"moving":
			for i in _texts.size():
				_texts[i].position = _homes[i] + Vector2(sin(_tick * 0.1 + i), cos(_tick * 0.13 + i)) * 3.0
		"changing":
			for i in _texts.size():
				_kinds.set_text(_texts[i], "Gold %d" % ((_tick * 7 + i * 13) % 100000))

func _measure(scenario: String) -> Dictionary:
	_scenario = scenario
	for _i in _settle:
		await RenderingServer.frame_post_draw
	var viewport := get_viewport().get_viewport_rid()
	var sums := {"frame": 0.0, "main": 0.0, "render": 0.0, "gpu": 0.0, "calls": 0.0}
	var last := Time.get_ticks_usec()
	for _i in _frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		sums["frame"] += float(now - last) / 1000.0
		last = now
		sums["main"] += float(_main_usec) / 1000.0
		sums["render"] += RenderingServer.viewport_get_measured_render_time_cpu(viewport) \
				+ RenderingServer.get_frame_setup_time_cpu()
		sums["gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
		sums["calls"] += RenderingServer.viewport_get_render_info(viewport,
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	_scenario = "still"
	for i in _texts.size():
		_texts[i].position = _homes[i]
		_kinds.set_text(_texts[i], TextKinds.WORDS[i % TextKinds.WORDS.size()])
	var means := {}
	for name: String in sums:
		means[name] = sums[name] / float(_frames)
	return means

# --- the report ----------------------------------------------------------------------------------------------------------

func _report() -> String:
	var lines: Array[String] = []
	lines.append("Godot %s, %s renderer on %s (%s), %s, %d logical cores, window %s." % [
			Engine.get_version_info()["string"], RenderingServer.get_current_rendering_method(),
			RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name(),
			OS.get_processor_name(), OS.get_processor_count(), str(DisplayServer.window_get_size())])
	lines.append("Means over %d frames after %d to settle, vsync off. Texts are %d px lines of UI text in one font; outlined ones" % [
			_frames, _settle, PX])
	lines.append("come in 10 outline styles. *Changing* sets a new text on every node every frame.")
	lines.append("")
	lines.append("**Draw calls** (the same whether the texts stand still, move or change)")
	lines.append("")
	lines.append(_header("Texts"))
	for count in _counts:
		for outlined in [false, true]:
			var row := "| %d%s |" % [count, ", outlined" if outlined else ""]
			for kind in TextKinds.NAMES.size():
				row += " %d |" % int(round(_results[_key("still", count, outlined, kind)]["calls"]))
			lines.append(row)
	for metric: Array in [["frame", "Frame, ms"], ["main", "Main thread, ms"], ["render", "Render CPU, ms"], ["gpu", "GPU, ms"]]:
		lines.append("")
		lines.append("**%s**" % metric[1])
		lines.append("")
		lines.append(_header("Texts"))
		for count in _counts:
			for outlined in [false, true]:
				for scenario: String in SCENARIOS:
					var row := "| %d%s, %s |" % [count, ", outlined" if outlined else "", scenario]
					for kind in TextKinds.NAMES.size():
						var value: float = _results[_key(scenario, count, outlined, kind)][metric[0]]
						row += " %s |" % ("%.2f" % value if value > 0.0 else "n/a")
					lines.append(row)
	lines.append("")
	lines.append("**From making the nodes to their first frame drawn, ms**")
	lines.append("")
	lines.append(_header("Texts"))
	for count in _counts:
		for outlined in [false, true]:
			var row := "| %d%s |" % [count, ", outlined" if outlined else ""]
			for kind in TextKinds.NAMES.size():
				row += " %.1f |" % _first_frames[_key("", count, outlined, kind)]
			lines.append(row)
	return "\n".join(lines) + "\n"

func _header(first: String) -> String:
	var head := "| %s |" % first
	var rule := "|---|"
	for name: String in TextKinds.NAMES:
		head += " %s |" % name
		rule += "---|"
	return head + "\n" + rule
