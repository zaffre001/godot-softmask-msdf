@tool
@icon("res://addons/zaffre_msdf_text/icons/msdf_text.svg")
class_name MsdfText
extends Control
## Text drawn from a distance field, so it stays sharp at any size.
##
## Godot shapes and breaks the text (HarfBuzz and the Unicode bidirectional algorithm), so Arabic letters join, marks sit where
## the font puts them, and right to left mixes with left to right. This node turns the result into one four-point primitive
## per letter, the draw command Godot batches across nodes for its own labels. The colour, size, bold and italic of each
## letter ride in the letter, and the outline and shadow of the node in instance uniforms, so texts in one [MsdfFont] and
## one material share a draw call whatever their style.
##
## Outlines, shadows and glows reach at most half of the distance range of the font. [method MsdfFont.reach] says how far that
## is at a given size.

const Tags := preload("res://addons/zaffre_msdf_text/msdf_tags.gd")
const Materials := preload("res://addons/zaffre_msdf_text/msdf_materials.gd")

const KIND_GLYPH := 0.0
const KIND_SHADOW := 1.0
const KIND_SPRITE := 2.0
const KIND_SOLID := 3.0
const KIND_BITMAP := 4.0

## How far italic leans, as a part of the height.
const ITALIC_SLANT := 0.22
## How much bold grows the letters, as a part of the size.
const BOLD_GROWTH := 0.035
const WORD_JOINER := "\u2060"
## Whole Hangul syllables and letters written on their own, as a class of a regular expression (see _is_hangul).
const HANGUL := "[\\x{AC00}-\\x{D7A3}\\x{3131}-\\x{318E}]"

enum Effect {
	NONE, ## Plain text.
	AURORA, ## Green, blue and violet bands that drift slowly.
	HOLOGRAM, ## A projection: scan lines, shifting colours, a slight flicker.
}

## Control already has a TextDirection of its own, so this one is named apart from it.
enum Writing {
	AUTO, ## Right to left when the paragraph starts with Arabic or Hebrew.
	LTR,
	RTL,
}

@export_multiline var text: String = "":
	set(value):
		if text == value:
			return
		text = value
		_mark_layout_dirty()
## The font to draw. Make one with Create Resource > MsdfFont and point it at a ttf or otf.
@export var font: MsdfFont = null:
	set(value):
		if font == value:
			return
		if font != null and font.changed.is_connected(_mark_dirty):
			font.changed.disconnect(_mark_dirty)
		font = value
		if font != null and not font.changed.is_connected(_mark_dirty):
			font.changed.connect(_mark_dirty)
		_mark_dirty()
@export_range(4.0, 512.0, 0.5, "or_greater") var font_size: float = 32.0:
	set(value):
		font_size = maxf(1.0, value)
		_mark_dirty()
@export var color: Color = Color.WHITE:
	set(value):
		color = value
		_mark_dirty()

@export_group("Layout")
@export var horizontal_alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT:
	set(value):
		horizontal_alignment = value
		_mark_layout_dirty()
@export var vertical_alignment: VerticalAlignment = VERTICAL_ALIGNMENT_TOP:
	set(value):
		vertical_alignment = value
		_mark_layout_dirty()
## Break lines at the width of this node.
@export var autowrap: bool = true:
	set(value):
		autowrap = value
		_mark_layout_dirty()
## Also break between characters, for scripts that are written without spaces. Off, a Korean word is kept whole and the line
## breaks at a space, as Korean is set in print; on, a line can end between any two syllables.
@export var break_anywhere: bool = false:
	set(value):
		break_anywhere = value
		_mark_layout_dirty()
@export_range(-64.0, 64.0, 0.1, "or_greater", "or_less") var line_spacing: float = 0.0:
	set(value):
		line_spacing = value
		_mark_layout_dirty()
@export var writing_direction: Writing = Writing.AUTO:
	set(value):
		writing_direction = value
		_mark_layout_dirty()
## Language code, such as "ar" or "ja". It picks the forms a script uses where fonts differ by language.
@export var language: String = "":
	set(value):
		language = value
		_mark_layout_dirty()

@export_group("Outline and shadow")
## Width of the outline in pixels. At most half the distance range of the font.
@export_range(0.0, 64.0, 0.1, "or_greater") var outline_width: float = 0.0:
	set(value):
		outline_width = maxf(0.0, value)
		_restyle()
@export var outline_color: Color = Color.BLACK:
	set(value):
		outline_color = value
		_restyle()
@export var shadow_color: Color = Color(0.0, 0.0, 0.0, 0.0):
	set(value):
		shadow_color = value
		_mark_dirty()
@export var shadow_offset: Vector2 = Vector2(0.0, 4.0):
	set(value):
		shadow_offset = value
		_mark_dirty()
## How far the shadow is spread beyond the letters, in pixels.
@export_range(0.0, 64.0, 0.1, "or_greater") var shadow_spread: float = 0.0:
	set(value):
		shadow_spread = maxf(0.0, value)
		_restyle()
@export_range(0.0, 64.0, 0.1, "or_greater") var shadow_blur: float = 2.0:
	set(value):
		shadow_blur = maxf(0.0, value)
		_restyle()

@export_group("Rich text")
## Read the tags in the text. Turn it off for text that players type.
@export var rich_text: bool = true:
	set(value):
		rich_text = value
		_mark_layout_dirty()
## Pictures that <sprite=...> can put in the line.
@export var sprites: MsdfSpriteSheet = null:
	set(value):
		if sprites != null and sprites.changed.is_connected(_mark_dirty):
			sprites.changed.disconnect(_mark_dirty)
		sprites = value
		if sprites != null and not sprites.changed.is_connected(_mark_dirty):
			sprites.changed.connect(_mark_dirty)
		_mark_dirty()
## Named sets of tags that <style=...> stands for. Left empty, [member MsdfStyleSheet.default_sheet] is used.
@export var style_sheet: MsdfStyleSheet = null:
	set(value):
		style_sheet = value
		_mark_layout_dirty()

@export_group("Light effect")
@export var effect: Effect = Effect.NONE:
	set(value):
		effect = value
		_update_clock()
		_mark_dirty()
## How far the light reaches outside the letters, in pixels. 0 fills only the inside.
@export_range(0.0, 64.0, 0.1, "or_greater") var glow_width: float = 0.0:
	set(value):
		glow_width = maxf(0.0, value)
		_mark_dirty()
@export_range(0.0, 2.0, 0.01) var glow_strength: float = 0.8:
	set(value):
		glow_strength = clampf(value, 0.0, 2.0)
		_mark_dirty()

## The atlas the last text drew from. Underlines and pictures need no atlas, and a text made of nothing else draws them with
## this one, so it can still share a draw call with the texts beside it.
static var _last_atlas := RID()
static var _live: Array[MsdfText] = []
## A Hangul letter followed by another, made the first time Korean is kept whole.
static var _hangul_pair: RegEx = null
## The texts in the tree that have a light effect, so the clock reaches their materials without a look at every text.
static var _clocked: Dictionary = {}
## The process frame in which [member effect_time] last moved, so it moves once a frame however many texts run.
static var _clock_frame := -1
## The time in seconds the light effects are drawn at, shared by every text. It moves on by each frame's delta while texts
## with an effect run, so it follows [member Engine.time_scale] and stops while the tree is paused. Set it to put the
## effects at any time: every text with an effect is drawn at it from then on, paused or not, and the clock goes on from
## there. To keep the effects moving while the tree is paused, add to it from a node whose [member Node.process_mode] is Always.
static var effect_time: float = 0.0:
	set(value):
		effect_time = value
		_clock_frame = Engine.get_process_frames()
		_send_effect_time()

var _dirty := true
# The style changed since the last build, so the material, the instance uniforms and the look of plain text are worked out
# again
var _style_due := true
# The style of text outside any tag, and how it looks
var _base_style: Dictionary = {}
var _base_look: Look = null
## The last set of numbers warned about, so one text does not warn on every build.
var _warned := ""
# One entry per quad, in the order they are drawn: four corners, one colour and four atlas coordinates (with the quad's code
# in them, see msdf_text.gdshaderinc). Quads that share a colour share one array for it.
var _points: Array[PackedVector2Array] = []
var _colors: Array[PackedColorArray] = []
var _uvs: Array[PackedVector2Array] = []
# The atlas of the quads, in runs: the quads up to _run_ends[i] that are not in an earlier run draw from _run_textures[i]
var _run_ends := PackedInt32Array()
var _run_textures: Array[RID] = []
# Kept from build to build, so a new text needs no new paragraph
var _para: TextParagraph = null
# The size the last build laid the text out in
var _built_for := Vector2(-1.0, -1.0)
# What the rendering server and the material were last given, so they are sent again only when they change
var _sent_values: Array = []
var _material_inputs: Array = []
var _text_size := Vector2.ZERO
var _link_rects: Dictionary = {}
var _material: ShaderMaterial = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _enter_tree() -> void:
	if not _live.has(self):
		_live.append(self)
	_update_clock()
	_mark_dirty()

func _ready() -> void:
	# Godot turns processing on for every node with a _process; only a light effect needs the clock
	_update_clock()

func _exit_tree() -> void:
	_live.erase(self)
	_clocked.erase(self)
	Materials.sweep()

func _notification(what: int) -> void:
	# A new size moves the letters only where the lines are broken or aligned by it. A wrapped text that grows taller to
	# hold its lines is not laid out a second time.
	if what == NOTIFICATION_RESIZED and not _dirty:
		var wider := not is_equal_approx(size.x, _built_for.x)
		var taller := not is_equal_approx(size.y, _built_for.y)
		if wider and (autowrap or horizontal_alignment in [HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT]):
			_mark_layout_dirty()
		elif taller and vertical_alignment in [VERTICAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_BOTTOM]:
			_mark_layout_dirty()

func _mark_dirty() -> void:
	_style_due = true
	_mark_layout_dirty()

## For a change that only moves the letters, such as new words: the material, the outline and how a run of plain text looks
## stay as the last build left them.
func _mark_layout_dirty() -> void:
	_dirty = true
	update_minimum_size()
	queue_redraw()

## For what is drawn only by the shader: the outline, and how far the shadow spreads and blurs. Nothing is laid out again,
## so these can be animated every frame.
func _restyle() -> void:
	_report_reach()
	_sync_material()
	_sync_instance_values()

## Builds every text again. Call it after changing a style sheet or a sprite sheet while texts are shown.
static func refresh_all() -> void:
	for node in _live:
		if is_instance_valid(node):
			node._mark_dirty()

## Only a text with a light effect processes, to move the clock, and not in the editor, where the effects hold still.
func _update_clock() -> void:
	var clocked := effect != Effect.NONE and is_inside_tree()
	if clocked:
		_clocked[self] = true
	else:
		_clocked.erase(self)
	set_process(clocked and not Engine.is_editor_hint())

func _process(delta: float) -> void:
	# The first text to run in a frame moves the clock for all of them. If the game set effect_time this frame, that stands
	if _clock_frame != Engine.get_process_frames():
		effect_time += delta

## Hands the clock to the material of every text with an effect, once each: the material it draws with, which a soft mask
## may have swapped for a copy of its own, and the one this addon made, which later copies are taken from.
static func _send_effect_time() -> void:
	var done := {}
	for node: MsdfText in _clocked:
		for used: Material in [node.material, node._material]:
			if used is ShaderMaterial and not done.has(used):
				done[used] = true
				(used as ShaderMaterial).set_shader_parameter("msdf_effect_time", effect_time)

func _get_minimum_size() -> Vector2:
	if _dirty:
		_build()
	return Vector2(0.0, _text_size.y) if autowrap else _text_size

func _draw() -> void:
	if _dirty:
		_build()
	# Four-point primitives, which Godot batches across nodes as it does the letters of its own labels; a mesh never is
	var item := get_canvas_item()
	var start := 0
	for run in _run_ends.size():
		var texture := _run_textures[run]
		for i in range(start, _run_ends[run]):
			RenderingServer.canvas_item_add_primitive(item, _points[i], _colors[i], _uvs[i], texture)
		start = _run_ends[run]

## The size the text takes, after the last build.
func get_text_size() -> Vector2:
	if _dirty:
		_build()
	return _text_size

## Where a link is on this node, as a list of rectangles. Empty when there is no such link.
func get_link_rects(id: String) -> Array:
	if _dirty:
		_build()
	return _link_rects.get(id, [])

## The id of the link under a point in the local space of this node, or "" when there is none.
func link_at(point: Vector2) -> String:
	if _dirty:
		_build()
	for id: String in _link_rects:
		for rect: Rect2 in _link_rects[id]:
			if rect.has_point(point):
				return id
	return ""

# --- how far the effects can reach --------------------------------------------------------------------------------------

## The glow as it is drawn. It starts where the outline ends, and like the outline and the shadow it cannot go past the
## distance range of the font: past that the field is flat, and a glow that asks for more fills its whole quad instead of
## fading. So it is cut to what is left, and [method _report_reach] says so once.
func _drawn_glow() -> float:
	if font == null or glow_width <= 0.0:
		return glow_width
	return minf(glow_width, maxf(font.reach(font_size) - outline_width - 0.01, 0.0))

## Warns when an effect asks to go further than the font can, once per set of numbers rather than once per build.
func _report_reach() -> void:
	if font == null:
		_warned = ""
		return
	var reach := font.reach(font_size)
	var asked := outline_width
	if effect != Effect.NONE and glow_width > 0.0:
		asked = maxf(asked, outline_width + glow_width)
	if shadow_color.a > 0.0:
		asked = maxf(asked, shadow_spread + shadow_blur)
	if asked <= reach:
		_warned = ""
		return
	var key := "%.2f|%.2f|%.2f" % [asked, reach, font_size]
	if key == _warned:
		return
	_warned = key
	push_warning(("MsdfText \"%s\": the effects reach %.1f px but the font only carries %.1f px at this size. " +
			"Raise MsdfFont.pixel_range to %d, or narrow the effect.") %
			[name, asked, reach, font.range_for(asked, font_size)])

# --- building ----------------------------------------------------------------------------------------------------------

func _sync_material() -> void:
	var inputs := [sprites.texture if sprites != null else null, effect, _drawn_glow(), glow_strength]
	if _material != null and inputs == _material_inputs:
		return
	_material_inputs = inputs
	var wanted := Materials.get_material(inputs[0], int(effect), inputs[2], glow_strength)
	if _material == wanted:
		return
	_material = wanted
	# A material made just now starts at time 0, and the clock may not move again soon: the tree may be paused
	if effect != Effect.NONE:
		wanted.set_shader_parameter("msdf_effect_time", effect_time)
	# Only replace a material this addon made, so a mask variant or a material of the user's own is left alone
	if material == null or (material is ShaderMaterial and material.has_meta("zf_msdf_text")):
		material = wanted
		_tell_parents()

func _tell_parents() -> void:
	var node := get_parent()
	while node != null:
		if node.has_method("notify_material_changed"):
			node.call("notify_material_changed", self)
			return
		node = node.get_parent()

## The outline and the shadow are the node's own, in instance uniforms, so texts that differ only in them still batch. They
## are set on the rendering server, not with [method CanvasItem.set_instance_shader_parameter], which would save them in
## the scene.
func _sync_instance_values() -> void:
	var texels := float(font.pixel_range) if font != null else float(MsdfFont.DEFAULT_PIXEL_RANGE)
	var size_texels := float(font.msdf_size) if font != null else float(MsdfFont.DEFAULT_MSDF_SIZE)
	var values := [Vector4(texels, BOLD_GROWTH * size_texels, maxf(outline_width, 0.0), maxf(shadow_spread, 0.0)),
			Vector4(outline_color.r, outline_color.g, outline_color.b, outline_color.a), maxf(shadow_blur, 0.0)]
	# The server keeps them, through changes of material too. In the editor they are always sent, so that a value typed
	# into the inspector's Instance Shader Parameters is written over, as it has always been.
	if values == _sent_values and not Engine.is_editor_hint():
		return
	_sent_values = values
	var item := get_canvas_item()
	RenderingServer.canvas_item_set_instance_shader_parameter(item, "msdf_shape", values[0])
	RenderingServer.canvas_item_set_instance_shader_parameter(item, "msdf_outline_color", values[1])
	RenderingServer.canvas_item_set_instance_shader_parameter(item, "msdf_shadow_blur", values[2])

func _build() -> void:
	_dirty = false
	_built_for = size
	_points.clear()
	_colors.clear()
	_uvs.clear()
	_run_ends.clear()
	_run_textures.clear()
	_link_rects.clear()
	_text_size = Vector2.ZERO
	if _style_due or Engine.is_editor_hint():
		_style_due = false
		_report_reach()
		_sync_material()
		_sync_instance_values()
		_base_style = Tags.default_style(font_size, color)
		_base_look = _look_of(_base_style)
	if font == null:
		return
	var base_font := font.get_font()
	if base_font == null:
		return

	var runs: Array
	if not rich_text or not text.contains("<"):
		# Most text is one run in the node's own style, which needs no reading
		runs = [{"kind": Tags.KIND_TEXT, "text": text, "style": _base_style}] if not rich_text or not text.is_empty() else []
	else:
		var sheet := style_sheet if style_sheet != null else MsdfStyleSheet.default_sheet
		runs = Tags.parse(text, font_size, color, rich_text, sheet)
	if _para == null:
		_para = TextParagraph.new()
	var para := _para
	para.clear()
	para.width = size.x if autowrap else -1.0
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES
	if break_anywhere:
		para.break_flags |= TextServer.BREAK_GRAPHEME_BOUND
	match writing_direction:
		Writing.LTR: para.direction = TextServer.DIRECTION_LTR
		Writing.RTL: para.direction = TextServer.DIRECTION_RTL
		_: para.direction = TextServer.DIRECTION_AUTO

	# How each run of text looks, under the number its text was added with
	var looks: Array[Look] = []
	var objects: Dictionary = {}
	var cap := _cap_height(base_font)
	# Only a line broken at the width could break a word
	if autowrap and not break_anywhere:
		_keep_hangul_words(runs)
	for run: Dictionary in runs:
		var style: Dictionary = run["style"]
		if run["kind"] == Tags.KIND_SPRITE:
			var region := sprites.region_of(run["id"]) if sprites != null else Rect2()
			if region.size.x <= 0.0 or region.size.y <= 0.0:
				continue
			var cap_here: float = cap * style["size"] / font_size
			var height: float = cap_here * sprites.scale
			var sprite_size := Vector2(height * region.size.x / region.size.y, height)
			var key := objects.size()
			objects[key] = {"region": region, "style": style, "tint": run["tint"], "size": sprite_size}
			# The picture's own baseline goes on the text's baseline. It lies this far below the picture's top, so that the
			# middle of the picture comes [member MsdfSpriteSheet.middle] of a capital's height above the baseline.
			para.add_object(key, sprite_size, INLINE_ALIGNMENT_BASELINE_TO | INLINE_ALIGNMENT_TO_BASELINE,
					1, cap_here * sprites.middle + height * 0.5)
			continue
		var at := looks.size()
		looks.append(_base_look if is_same(style, _base_style) else _look_of(style))
		para.add_string(run["text"], base_font, int(roundf(style["size"])), language, at)

	# Where every line goes comes first, so the vertical alignment is known before a letter is placed
	var line_count := para.get_line_count()
	var baselines := PackedFloat64Array()
	var origins := PackedFloat64Array()
	baselines.resize(line_count)
	origins.resize(line_count)
	var y := 0.0
	var widest := 0.0
	for line in line_count:
		var ascent := para.get_line_ascent(line)
		var line_width := para.get_line_width(line)
		widest = maxf(widest, line_width)
		baselines[line] = y + ascent
		origins[line] = _line_origin(line_width)
		y += ascent + para.get_line_descent(line) + line_spacing
	_text_size = Vector2(widest, maxf(y - line_spacing, 0.0))
	var shift := _vertical_shift()

	var ts := TextServerManager.get_primary_interface()
	var buckets: Array[Bucket] = []
	var by_texture: Dictionary = {}
	# Underlines and pictures sample no atlas. They are drawn with the atlas most letters use, in _order
	var loose := _take_bucket(RID())
	var shadowed := shadow_color.a > 0.0
	var bucket := loose
	var bucket_texture := RID()
	var known_fonts: Dictionary = font._glyphs
	var known_here: Dictionary = {}
	var font_rid := RID()
	for line in line_count:
		var rid := para.get_line_rid(line)
		var origin := Vector2(origins[line], baselines[line]) + shift
		var baseline := origin.y
		var pen := origin.x
		# The look changes only where the run does, so the run of each letter is looked up only then
		var span_count := ts.shaped_get_span_count(rid)
		var span := -2
		var look: Look = null
		for g: Dictionary in ts.shaped_text_get_glyphs(rid):
			var span_here: int = g.get("span_index", -1)
			if span_here != span:
				span = span_here
				look = null
				if span >= 0 and span < span_count:
					var meta: Variant = ts.shaped_get_span_meta(rid, span)
					if meta is int and meta >= 0 and meta < looks.size():
						look = looks[meta]
				if look == null:
					look = _base_look
			var advance: float = g["advance"]
			var glyph_font: RID = g["font_rid"]
			var index: int = g["index"]
			var repeat := maxi(int(g.get("repeat", 1)), 1)
			if not glyph_font.is_valid() or index == 0:
				pen += advance * repeat
				continue
			if glyph_font != font_rid:
				font_rid = glyph_font
				known_here = known_fonts.get(font_rid, {})
				known_fonts[font_rid] = known_here
			var glyph_size: int = g["font_size"]
			var key := (glyph_size << 32) | index
			var glyph: Glyph = known_here.get(key)
			if glyph == null:
				glyph = _ask_glyph(ts, glyph_font, Vector2i(glyph_size, 0), index)
				known_here[key] = glyph
			var nudge: Vector2 = g["offset"]
			for _r in repeat:
				if glyph.drawn == QUAD:
					if glyph.texture != bucket_texture:
						bucket_texture = glyph.texture
						bucket = by_texture.get(bucket_texture.get_id())
						if bucket == null:
							bucket = _take_bucket(bucket_texture)
							by_texture[bucket_texture.get_id()] = bucket
							buckets.append(bucket)
					# The letter's corners about its pen position, leaned for italic about the baseline. The distance range,
					# how far bold grows the letter and how far the outline and the shadow may reach all follow from the
					# font's settings and the size the quad is drawn at, which the shader reads off the quad itself
					var lean := look.lean
					lean.origin = Vector2(pen + nudge.x - look.slant * nudge.y, baseline + nudge.y)
					if shadowed and glyph.is_msdf:
						var cast := lean
						cast.origin += shadow_offset
						bucket.shadow_points.append(cast * glyph.corners)
						bucket.shadow_colors.append(look.shadows)
						bucket.shadow_uvs.append(glyph.coords_for(look.shadow_code))
					bucket.points.append(lean * glyph.corners)
					bucket.colors.append(look.faces)
					bucket.uvs.append(glyph.coords_for(look.code if glyph.is_msdf else KIND_BITMAP))
				if glyph.drawn != NOTHING and look.decorated and advance > 0.0:
					_decorate(loose, look, pen, baseline, advance)
				pen += advance
		# the pictures in this line
		if not objects.is_empty():
			for key: Variant in para.get_line_objects(line):
				if objects.has(key):
					# The object's rect in the line: x from the start of the line, y from its baseline
					_place_sprite(loose, ts.shaped_text_get_object_rect(rid, key), objects[key], origin)
	_order(buckets, loose)
	_give_back(loose)
	for used in buckets:
		_give_back(used)

## What the text server says of one letter at one size. A baked letter stays where it is in its atlas, so this is asked once
## and kept on the MsdfFont.
class Glyph:
	## QUAD, SPACE (nothing to draw, but an underline goes under it) or NOTHING
	var drawn: int
	var size: Vector2
	## Its corners about the pen position on the baseline, unleaned
	var corners: PackedVector2Array
	var texture: RID
	var uv: Rect2
	var is_msdf: bool
	var _coords: Dictionary = {}

	## Its atlas coordinates for a quad of this code (see _code), made once.
	func coords_for(code: float) -> PackedVector2Array:
		var found: Variant = _coords.get(code)
		if found == null:
			found = MsdfText._coords(uv, code)
			_coords[code] = found
		return found

const QUAD := 0
const SPACE := 1
const NOTHING := 2

static func _ask_glyph(ts: TextServer, font_rid: RID, size_key: Vector2i, index: int) -> Glyph:
	var glyph := Glyph.new()
	glyph.size = ts.font_get_glyph_size(font_rid, size_key, index)
	if glyph.size.x <= 0.0 or glyph.size.y <= 0.0:
		glyph.drawn = SPACE
		return glyph
	# Asking for the texture is also what uploads a page that a new letter was just baked into
	glyph.texture = ts.font_get_glyph_texture_rid(font_rid, size_key, index)
	var atlas: Vector2 = ts.font_get_glyph_texture_size(font_rid, size_key, index)
	if atlas.x <= 0.0 or atlas.y <= 0.0 or not glyph.texture.is_valid():
		glyph.drawn = NOTHING
		return glyph
	var uv_px: Rect2 = ts.font_get_glyph_uv_rect(font_rid, size_key, index)
	glyph.uv = Rect2(uv_px.position / atlas, uv_px.size / atlas)
	var at: Vector2 = ts.font_get_glyph_offset(font_rid, size_key, index)
	glyph.corners = PackedVector2Array([at, Vector2(at.x + glyph.size.x, at.y), at + glyph.size,
			Vector2(at.x, at.y + glyph.size.y)])
	glyph.is_msdf = ts.font_is_multichannel_signed_distance_field(font_rid)
	glyph.drawn = QUAD
	return glyph

## How a run of text looks, worked out once for the run rather than once for each of its letters.
class Look:
	## The colour of the letters, as the one colour a primitive takes, and that of their shadow, faded as they are.
	var faces: PackedColorArray
	var shadows: PackedColorArray
	## What a distance field letter of this run and its shadow are, as they ride in the atlas coordinate (see _code).
	var code: float
	var shadow_code: float
	var slant: float
	## Leans a letter's corners about the baseline by slant
	var lean: Transform2D
	var size: float
	var underline: bool
	var strike: bool
	var link: String
	## Underlined, struck through or a link, so each letter has more to draw than itself.
	var decorated: bool

## The quads that sample one atlas, with the shadows apart, because every shadow goes under every letter.
class Bucket:
	var texture: RID
	var points: Array[PackedVector2Array] = []
	var colors: Array[PackedColorArray] = []
	var uvs: Array[PackedVector2Array] = []
	var shadow_points: Array[PackedVector2Array] = []
	var shadow_colors: Array[PackedColorArray] = []
	var shadow_uvs: Array[PackedVector2Array] = []

# Buckets are lent to one build at a time and come back empty, so a build makes none
static var _spare_buckets: Array[Bucket] = []

static func _take_bucket(atlas: RID) -> Bucket:
	var bucket: Bucket = _spare_buckets.pop_back() if not _spare_buckets.is_empty() else Bucket.new()
	bucket.texture = atlas
	return bucket

static func _give_back(bucket: Bucket) -> void:
	bucket.points.clear()
	bucket.colors.clear()
	bucket.uvs.clear()
	bucket.shadow_points.clear()
	bucket.shadow_colors.clear()
	bucket.shadow_uvs.clear()
	_spare_buckets.append(bucket)

func _look_of(style: Dictionary) -> Look:
	var look := Look.new()
	var face: Color = style.get("color", color)
	face.a *= style.get("alpha", 1.0)
	look.faces = PackedColorArray([face])
	look.shadows = PackedColorArray([Color(shadow_color.r, shadow_color.g, shadow_color.b, shadow_color.a * face.a)])
	var bold := 1.0 if style.get("bold", false) else 0.0
	look.code = _code(KIND_GLYPH, bold)
	look.shadow_code = _code(KIND_SHADOW, bold)
	look.slant = ITALIC_SLANT if style.get("italic", false) else 0.0
	look.lean = Transform2D(Vector2(1.0, 0.0), Vector2(-look.slant, 1.0), Vector2.ZERO)
	look.size = style.get("size", font_size)
	look.underline = style.get("underline", false)
	look.strike = style.get("strike", false)
	look.link = style.get("link", "")
	look.decorated = look.underline or look.strike or not look.link.is_empty()
	return look

## The corners of a quad, leaned by [param slant] about [param baseline] for italic.
static func _corners(at: Vector2, extent: Vector2, baseline: float, slant: float) -> PackedVector2Array:
	var right := at.x + extent.x
	var bottom := at.y + extent.y
	var lean_top := (baseline - at.y) * slant
	var lean_bottom := (baseline - bottom) * slant
	return PackedVector2Array([Vector2(at.x + lean_top, at.y), Vector2(right + lean_top, at.y),
			Vector2(right + lean_bottom, bottom), Vector2(at.x + lean_bottom, bottom)])

## The atlas coordinates of a quad's corners. What the quad is rides in the whole part of u, which itself lies in 0..1.
static func _coords(uv: Rect2, code: float) -> PackedVector2Array:
	var lift := 2.0 * code
	return PackedVector2Array([Vector2(uv.position.x + lift, uv.position.y), Vector2(uv.end.x + lift, uv.position.y),
			Vector2(uv.end.x + lift, uv.end.y), Vector2(uv.position.x + lift, uv.end.y)])

## Underline, strikethrough and the rectangle a link takes, under one letter.
func _decorate(loose: Bucket, look: Look, pen: float, baseline: float, advance: float) -> void:
	var thickness := maxf(look.size * 0.06, 1.0)
	var solid := _code(KIND_SOLID, 0.0)
	if look.underline:
		loose.points.append(_corners(Vector2(pen, baseline + look.size * 0.12), Vector2(advance, thickness), 0.0, 0.0))
		loose.colors.append(look.faces)
		loose.uvs.append(_coords(Rect2(0, 0, 1, 1), solid))
	if look.strike:
		loose.points.append(_corners(Vector2(pen, baseline - look.size * 0.26), Vector2(advance, thickness), 0.0, 0.0))
		loose.colors.append(look.faces)
		loose.uvs.append(_coords(Rect2(0, 0, 1, 1), solid))
	if not look.link.is_empty():
		var list: Array = _link_rects.get(look.link, [])
		list.append(Rect2(pen, baseline - look.size * 0.8, advance, look.size * 1.1))
		_link_rects[look.link] = list

func _place_sprite(loose: Bucket, rect: Rect2, info: Dictionary, origin: Vector2) -> void:
	if sprites == null or sprites.texture == null:
		return
	var atlas := sprites.texture.get_size()
	if atlas.x <= 0.0 or atlas.y <= 0.0:
		return
	var region: Rect2 = info["region"]
	var style: Dictionary = info["style"]
	var face := Color.WHITE
	if info["tint"]:
		face = style.get("color", color)
		face.a *= style.get("alpha", 1.0)
	else:
		face.a = style.get("alpha", 1.0)
	loose.points.append(_corners(rect.position + origin, rect.size, 0.0, 0.0))
	loose.colors.append(PackedColorArray([face]))
	loose.uvs.append(_coords(Rect2(region.position / atlas, region.size / atlas), _code(KIND_SPRITE, 0.0)))

## Unicode lets a line end between any two Hangul syllables, as it does between Chinese characters, so on its own Godot breaks
## a Korean word in the middle. Korean is written with spaces between words and set in print with the word kept whole, so a
## word joiner (U+2060) goes between each pair of syllables: it has no width and draws nothing, and all it does is forbid a
## break. A pair split between two runs, as in <b>한</b>국, is joined across them too. Changes the runs in place.
static func _keep_hangul_words(runs: Array) -> void:
	if _hangul_pair == null:
		_hangul_pair = RegEx.create_from_string("(%s)(?=%s)" % [HANGUL, HANGUL])
	for i in runs.size():
		var run: Dictionary = runs[i]
		if run["kind"] == Tags.KIND_SPRITE:
			continue
		var body: String = run["text"]
		# ASCII, which most text is, takes one byte a letter and has no Hangul
		if body.is_empty() or body.to_utf8_buffer().size() == body.length():
			continue
		var joined := _hangul_pair.sub(body, "$1" + WORD_JOINER, true)
		# and after the last syllable, when the next run is text that starts with one
		if _is_hangul(body.unicode_at(body.length() - 1)) and i + 1 < runs.size():
			var next: Dictionary = runs[i + 1]
			var next_text: String = next.get("text", "")
			if next["kind"] != Tags.KIND_SPRITE and not next_text.is_empty() and _is_hangul(next_text.unicode_at(0)):
				joined += WORD_JOINER
		run["text"] = joined

## A whole syllable, or a letter written on its own (ㅋ). Not the conjoining jamo that build up a syllable from its parts: a
## joiner between those would come between the parts of one syllable and keep them from being put together.
static func _is_hangul(c: int) -> bool:
	return (c >= 0xAC00 and c <= 0xD7A3) or (c >= 0x3131 and c <= 0x318E)

func _cap_height(base_font: Font) -> float:
	return base_font.get_ascent(int(roundf(font_size))) * 0.72

func _line_origin(line_width: float) -> float:
	match horizontal_alignment:
		HORIZONTAL_ALIGNMENT_CENTER:
			return (size.x - line_width) * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT:
			return size.x - line_width
		_:
			return 0.0

func _vertical_shift() -> Vector2:
	match vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER:
			return Vector2(0.0, (size.y - _text_size.y) * 0.5)
		VERTICAL_ALIGNMENT_BOTTOM:
			return Vector2(0.0, size.y - _text_size.y)
		_:
			return Vector2.ZERO

## What a quad is, as it rides in the atlas coordinate: the kind, and 5 more for a bold letter.
static func _code(kind: float, bold: float) -> float:
	return kind + 5.0 * bold

## Puts the quads in the order they are drawn. All shadows go under all letters, and quads that share an atlas go together,
## because a change of atlas starts a new draw call. Underlines and pictures sample nothing from the atlas, so they take the
## one most letters use and go with them.
func _order(buckets: Array[Bucket], loose: Bucket) -> void:
	# Most texts are letters from one atlas with no shadow. Their quads are already in order, and the bucket's arrays are
	# taken as they are
	if buckets.size() == 1 and buckets[0].shadow_points.is_empty():
		var only := buckets[0]
		_last_atlas = only.texture
		var spare_points := _points
		var spare_colors := _colors
		var spare_uvs := _uvs
		_points = only.points
		_colors = only.colors
		_uvs = only.uvs
		only.points = spare_points
		only.colors = spare_colors
		only.uvs = spare_uvs
		_run_textures.append(only.texture)
		_run_ends.append(_points.size())
		_add_run(loose.points, loose.colors, loose.uvs, only.texture)
		return
	var fill := RID()
	var most := -1
	for bucket in buckets:
		if bucket.points.size() > most:
			most = bucket.points.size()
			fill = bucket.texture
	if fill.is_valid():
		_last_atlas = fill
	else:
		fill = _last_atlas
	var order: Array[Bucket] = []
	for bucket in buckets:
		if bucket.texture == fill:
			order.push_front(bucket)
		else:
			order.append(bucket)
	for bucket in order:
		_add_run(bucket.shadow_points, bucket.shadow_colors, bucket.shadow_uvs, bucket.texture)
	var loose_left := not loose.points.is_empty()
	for bucket in order:
		_add_run(bucket.points, bucket.colors, bucket.uvs, bucket.texture)
		if bucket.texture == fill and loose_left:
			_add_run(loose.points, loose.colors, loose.uvs, fill)
			loose_left = false
	if loose_left:
		_add_run(loose.points, loose.colors, loose.uvs, fill)

## Adds quads that draw from one atlas to what _draw hands the rendering server.
func _add_run(points: Array[PackedVector2Array], colors: Array[PackedColorArray], uvs: Array[PackedVector2Array],
		texture: RID) -> void:
	if points.is_empty():
		return
	_points.append_array(points)
	_colors.append_array(colors)
	_uvs.append_array(uvs)
	if not _run_textures.is_empty() and _run_textures[_run_textures.size() - 1] == texture:
		_run_ends[_run_ends.size() - 1] = _points.size()
	else:
		_run_ends.append(_points.size())
		_run_textures.append(texture)
