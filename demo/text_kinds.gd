# The four ways of drawing a short line of UI text that the batching page of the demo and tests/benchmark.gd compare: Godot's
# Label with its usual bitmap glyphs, Label with Godot's own MSDF, RichTextLabel, and MsdfText. All four use one font file,
# and texts of one kind share one font resource, as a game's UI would.
extends RefCounted

enum Kind { LABEL, LABEL_MSDF, RICH_TEXT_LABEL, MSDF_TEXT }

const NAMES := ["Label", "Label, Godot's MSDF", "RichTextLabel", "MSDF Text"]

## Short lines of the kind a game's UI is full of.
const WORDS := ["Gold 1,250", "Level 37", "HP 820 / 900", "Quest log", "+15 XP", "Inventory", "Settings", "Daily reward",
		"Mana 64", "Rank S", "Shop", "Friends", "Combo x12", "New record!", "Mail (3)", "Guild", "Arena", "Crafting",
		"Boss in 02:15", "Map", "Score 98,120", "Achievements", "Team", "Ready"]

## Ten outline styles: a colour each, and three widths between them.
const OUTLINE_COLORS := [Color(0.94, 0.27, 0.42), Color(0.98, 0.62, 0.2), Color(0.95, 0.85, 0.25), Color(0.3, 0.82, 0.45),
		Color(0.2, 0.75, 0.85), Color(0.3, 0.5, 0.98), Color(0.6, 0.38, 0.95), Color(0.9, 0.4, 0.85), Color(0.05, 0.06, 0.11),
		Color(0.55, 0.6, 0.75)]
const OUTLINE_WIDTHS := [1.0, 1.5, 2.0]

var bitmap: FontFile
var godot_msdf: FontFile
var msdf: MsdfFont

func _init(path: String) -> void:
	bitmap = load(path)
	godot_msdf = bitmap.duplicate() as FontFile
	godot_msdf.multichannel_signed_distance_field = true
	# Godot's import leaves a range of 8 texels at msdf_size 48, which reaches 1.4 px at 17 px: too little for these
	# outlines. Godot asks for a range of twice outline_size, and the widest outline here is 11.
	godot_msdf.msdf_pixel_range = 24
	# Godot bakes MSDF letters into pages of 512 x 512 here, which hold about thirty of these letters each. The words
	# below use 58, so they lie on two pages, and labels take turns between them, a draw call at every turn: 439 calls
	# for 200 plain labels. One page large enough for every letter, as MsdfFont makes for itself, takes that away, so
	# the page and the benchmark compare how the nodes draw and not how the pages fill.
	godot_msdf.set_texture_image(0, Vector2i(godot_msdf.msdf_size, 0), 0,
			Image.create_empty(1024, 1024, false, Image.FORMAT_RGBA8))
	msdf = MsdfFont.new()
	msdf.source = bitmap
	msdf.msdf_size = 64
	msdf.pixel_range = 16

## A text of one kind, with outline style [param style] (0 to 9), or none when it is below 0.
func make(kind: Kind, body: String, px: int, style: int, box: Vector2) -> Control:
	var node: Control
	match kind:
		Kind.MSDF_TEXT:
			var text := MsdfText.new()
			text.font = msdf
			text.font_size = float(px)
			text.autowrap = false
			text.rich_text = false
			node = text
		Kind.RICH_TEXT_LABEL:
			var rich := RichTextLabel.new()
			rich.add_theme_font_override("normal_font", bitmap)
			rich.add_theme_font_size_override("normal_font_size", px)
			rich.scroll_active = false
			rich.autowrap_mode = TextServer.AUTOWRAP_OFF
			rich.clip_contents = false
			node = rich
		_:
			var label := Label.new()
			label.add_theme_font_override("font", godot_msdf if kind == Kind.LABEL_MSDF else bitmap)
			label.add_theme_font_size_override("font_size", px)
			node = label
	node.size = box
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.set_meta("text_kind", kind)
	set_text(node, body)
	set_outline(node, style)
	return node

func set_text(node: Control, body: String) -> void:
	node.set("text", body)

## Outline style [param style] (0 to 9), or none when it is below 0.
func set_outline(node: Control, style: int) -> void:
	var on := style >= 0
	var tint: Color = OUTLINE_COLORS[style % OUTLINE_COLORS.size()] if on else Color.BLACK
	var width: float = OUTLINE_WIDTHS[style % OUTLINE_WIDTHS.size()] if on else 0.0
	if node is MsdfText:
		(node as MsdfText).outline_width = width
		(node as MsdfText).outline_color = tint
		return
	# MsdfText's outline_width is how far the outline reaches outside the letter. Godot's outline_size is not, and not
	# in the same way for both of its kinds: measured at 100 px, outline_size 8 reaches 2 px outside a bitmap letter
	# and 1.5 px outside an MSDF one. So all four draw the same outline.
	var per_pixel := 16.0 / 3.0 if int(node.get_meta("text_kind", Kind.LABEL)) == Kind.LABEL_MSDF else 4.0
	node.add_theme_constant_override("outline_size", int(round(width * per_pixel)))
	node.add_theme_color_override("font_outline_color", tint)
