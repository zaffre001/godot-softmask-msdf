# Takes the pictures the README uses, one per page of the demo, and writes them where -o says, at the width -w says:
#
#   godot --path . --resolution 3200x1800 --quit-after 600 res://demo/shots.tscn -- -o docs -w 1600
#
# The window is run at twice the width the pictures are written at, and each one is shrunk to that width afterwards. Masks and
# letters are shapes and distance fields, not pictures, so running larger really does draw more detail instead of enlarging
# what was drawn; the shrink then puts four drawn samples in every pixel written. Without it a picture only ever carries the
# one pixel of fade the screen gave it, and a README, which shows it smaller still, has nothing left to shrink.
extends Node

const NAMES := ["softmask", "liquid-glass", "msdf-text", "rich-text", "world", "effects", "comparison-text",
		"comparison-masks", "comparison-batching"]
## Pictures that are only the top part of their page, as a share of its height
const CROPS := {"comparison-text": 384.0 / 720.0}
## Frames to wait before taking a page, past the usual few: the batching page reads its numbers from frames already drawn
const WAITS := {"comparison-batching": 20}

var _demo: Control
var _out := "docs"
## The width to write at. 0 writes the pictures at the size they were drawn.
var _width := 0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("-o")
	if at >= 0 and at + 1 < args.size():
		_out = args[at + 1]
	at = args.find("-w")
	if at >= 0 and at + 1 < args.size():
		_width = int(args[at + 1])
	DirAccess.make_dir_recursive_absolute(_out)
	_demo = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	add_child(_demo)
	_demo.call("show_nav", false)
	await _take_all()
	get_tree().quit()

func _take_all() -> void:
	for i in NAMES.size():
		_demo.call("show_page", i)
		for _f in 6 + int(WAITS.get(NAMES[i], 0)):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if CROPS.has(NAMES[i]):
			img = img.get_region(Rect2i(0, 0, img.get_width(), int(round(img.get_height() * CROPS[NAMES[i]]))))
		if _width > 0 and img.get_width() > _width:
			img.resize(_width, img.get_height() * _width / img.get_width(), Image.INTERPOLATE_LANCZOS)
		var path := "%s/%s.png" % [_out, NAMES[i]]
		var err := img.save_png(path)
		print("%s  %s  (%dx%d)" % ["wrote" if err == OK else "failed", path, img.get_width(), img.get_height()])
