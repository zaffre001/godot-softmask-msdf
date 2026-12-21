# Takes the pictures the README uses, one per page of the demo, and writes them where -o says:
#
#   godot --path . --resolution 1280x720 --quit-after 400 res://demo/shots.tscn -- -o docs
extends Node

const NAMES := ["softmask", "liquid-glass", "msdf-text", "rich-text", "world", "effects"]

var _demo: Control
var _out := "docs"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("-o")
	if at >= 0 and at + 1 < args.size():
		_out = args[at + 1]
	_demo = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	add_child(_demo)
	await _take_all()
	get_tree().quit()

func _take_all() -> void:
	for i in NAMES.size():
		_demo.call("show_page", i)
		for _f in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [_out, NAMES[i]]
		var err := img.save_png(path)
		print("%s  %s  (%dx%d)" % ["wrote" if err == OK else "failed", path, img.get_width(), img.get_height()])
