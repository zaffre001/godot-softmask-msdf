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
		_mark_dirty()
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
		_mark_dirty()
@export var vertical_alignment: VerticalAlignment = VERTICAL_ALIGNMENT_TOP:
	set(value):
		vertical_alignment = value
		_mark_dirty()
## Break lines at the width of this node.
@export var autowrap: bool = true:
	set(value):
		autowrap = value
		_mark_dirty()
## Also break between characters, for scripts that are written without spaces. Off, a Korean word is kept whole and the line
## breaks at a space, as Korean is set in print; on, a line can end between any two syllables.
@export var break_anywhere: bool = false:
	set(value):
		break_anywhere = value
		_mark_dirty()
@export_range(-64.0, 64.0, 0.1, "or_greater", "or_less") var line_spacing: float = 0.0:
	set(value):
		line_spacing = value
		_mark_dirty()
@export var writing_direction: Writing = Writing.AUTO:
	set(value):
		writing_direction = value
		_mark_dirty()
## Language code, such as "ar" or "ja". It picks the forms a script uses where fonts differ by language.
@export var language: String = "":
	set(value):
		language = value
		_mark_dirty()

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
		_mark_dirty()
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
		_mark_dirty()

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
## The last set of numbers warned about, so one text does not warn on every build.
var _warned := ""
# One entry per quad, in the order they are drawn: four corners, one colour, four atlas coordinates (with the quad's code
# in them, see msdf_text.gdshaderinc) and the atlas
var _points: Array[PackedVector2Array] = []
var _colors: Array[PackedColorArray] = []
var _uvs: Array[PackedVector2Array] = []
var _textures: Array[RID] = []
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
	if what == NOTIFICATION_RESIZED:
		if autowrap:
			_mark_dirty()

func _mark_dirty() -> void:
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
	for i in _points.size():
		RenderingServer.canvas_item_add_primitive(item, _points[i], _colors[i], _uvs[i], _textures[i])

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
	var wanted := Materials.get_material(
			sprites.texture if sprites != null else null,
			int(effect), _drawn_glow(), glow_strength)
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
	var item := get_canvas_item()
	var texels := float(font.pixel_range) if font != null else float(MsdfFont.DEFAULT_PIXEL_RANGE)
	var size_texels := float(font.msdf_size) if font != null else float(MsdfFont.DEFAULT_MSDF_SIZE)
	RenderingServer.canvas_item_set_instance_shader_parameter(item, "msdf_shape",
			Vector4(texels, BOLD_GROWTH * size_texels, maxf(outline_width, 0.0), maxf(shadow_spread, 0.0)))
	RenderingServer.canvas_item_set_instance_shader_parameter(item, "msdf_outline_color",
			Vector4(outline_color.r, outline_color.g, outline_color.b, outline_color.a))
	RenderingServer.canvas_item_set_instance_shader_parameter(item, "msdf_shadow_blur", maxf(shadow_blur, 0.0))

func _build() -> void:
	_dirty = false
	_report_reach()
	_points.clear()
	_colors.clear()
	_uvs.clear()
	_textures.clear()
	_link_rects.clear()
	_text_size = Vector2.ZERO
	_sync_material()
	_sync_instance_values()
	if font == null:
		return
	var base_font := font.get_font()
	if base_font == null:
		return

	var sheet := style_sheet if style_sheet != null else MsdfStyleSheet.default_sheet
	var runs := Tags.parse(text, font_size, color, rich_text, sheet)
	var para := TextParagraph.new()
	para.clear()
	para.width = size.x if autowrap else -1.0
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES
	if break_anywhere:
		para.break_flags |= TextServer.BREAK_GRAPHEME_BOUND
	match writing_direction:
		Writing.LTR: para.direction = TextServer.DIRECTION_LTR
		Writing.RTL: para.direction = TextServer.DIRECTION_RTL
		_: para.direction = TextServer.DIRECTION_AUTO

	var styles: Array[Dictionary] = []
	var objects: Dictionary = {}
	var cap := _cap_height(base_font)
	if not break_anywhere:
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
		var at := styles.size()
		styles.append(style)
		para.add_string(run["text"], base_font, int(roundf(style["size"])), language, at)

	var buckets: Dictionary = {}
	var ts := TextServerManager.get_primary_interface()
	var y := 0.0
	var widest := 0.0
	for line in para.get_line_count():
		var rid := para.get_line_rid(line)
		var ascent := para.get_line_ascent(line)
		var descent := para.get_line_descent(line)
		var line_width := para.get_line_width(line)
		widest = maxf(widest, line_width)
		var baseline := y + ascent
		var pen := _line_origin(line_width)
		var glyphs := ts.shaped_text_get_glyphs(rid)
		for g: Dictionary in glyphs:
			var style: Dictionary = _style_of(ts, rid, styles, int(g.get("span_index", -1)))
			var repeat: int = maxi(int(g.get("repeat", 1)), 1)
			for _r in repeat:
				_emit_glyph(buckets, g, style, Vector2(pen, baseline))
				pen += float(g["advance"])
		# the pictures in this line
		for key: Variant in para.get_line_objects(line):
			if not objects.has(key):
				continue
			# The line's own rect: x from the start of the line, y from its baseline.
			# (TextParagraph's rect already adds the lines above, which y counts here.)
			var rect: Rect2 = ts.shaped_text_get_object_rect(rid, key)
			var info: Dictionary = objects[key]
			_emit_sprite(buckets, rect, info, Vector2(_line_origin(line_width), baseline))
		y += ascent + descent + line_spacing
	_text_size = Vector2(widest if not autowrap else maxf(widest, 0.0), maxf(y - line_spacing, 0.0))

	var shift := _vertical_shift()
	_finish(buckets, shift)
	if not shift.is_zero_approx():
		for id: String in _link_rects:
			var moved: Array = []
			for rect: Rect2 in _link_rects[id]:
				moved.append(Rect2(rect.position + shift, rect.size))
			_link_rects[id] = moved

## Unicode lets a line end between any two Hangul syllables, as it does between Chinese characters, so on its own Godot breaks
## a Korean word in the middle. Korean is written with spaces between words and set in print with the word kept whole, so a
## word joiner (U+2060) goes between each pair of syllables: it has no width and draws nothing, and all it does is forbid a
## break. A pair split between two runs, as in <b>한</b>국, is joined across them too. Changes the runs in place.
static func _keep_hangul_words(runs: Array) -> void:
	for i in runs.size():
		var run: Dictionary = runs[i]
		if run["kind"] == Tags.KIND_SPRITE:
			continue
		var body: String = run["text"]
		if body.is_empty():
			continue
		# Cut the text where a joiner goes, and only build a new string when there is somewhere to put one
		var pieces := PackedStringArray()
		var start := 0
		var was_hangul := _is_hangul(body.unicode_at(0))
		for c in range(1, body.length()):
			var is_hangul := _is_hangul(body.unicode_at(c))
			if was_hangul and is_hangul:
				pieces.append(body.substr(start, c - start))
				start = c
			was_hangul = is_hangul
		pieces.append(body.substr(start))
		# the next run, when it is text that starts with a syllable straight after this one
		if was_hangul and i + 1 < runs.size():
			var next: Dictionary = runs[i + 1]
			var next_text: String = next.get("text", "")
			if next["kind"] != Tags.KIND_SPRITE and not next_text.is_empty() and _is_hangul(next_text.unicode_at(0)):
				pieces.append("")
		if pieces.size() > 1:
			run["text"] = WORD_JOINER.join(pieces)

## A whole syllable, or a letter written on its own (ㅋ). Not the conjoining jamo that build up a syllable from its parts: a
## joiner between those would come between the parts of one syllable and keep them from being put together.
static func _is_hangul(c: int) -> bool:
	return (c >= 0xAC00 and c <= 0xD7A3) or (c >= 0x3131 and c <= 0x318E)

## The look of the run a glyph came from. A picture in the line has no run of its own, so it has no style here.
func _style_of(ts: TextServer, rid: RID, styles: Array[Dictionary], span: int) -> Dictionary:
	if span < 0 or span >= ts.shaped_get_span_count(rid):
		return {}
	var meta: Variant = ts.shaped_get_span_meta(rid, span)
	if meta is int and meta >= 0 and meta < styles.size():
		return styles[meta]
	return {}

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

func _bucket(buckets: Dictionary, texture: RID) -> Dictionary:
	var key := texture.get_id()
	if not buckets.has(key):
		buckets[key] = {
			"texture": texture,
			"shadow": [],
			"main": [],
		}
	return buckets[key]

func _emit_glyph(buckets: Dictionary, g: Dictionary, style: Dictionary, pen: Vector2) -> void:
	var frid: RID = g["font_rid"]
	var index: int = int(g["index"])
	if not frid.is_valid() or index == 0:
		return
	var ts := TextServerManager.get_primary_interface()
	var size_key := Vector2i(int(g["font_size"]), 0)
	var glyph_size: Vector2 = ts.font_get_glyph_size(frid, size_key, index)
	if glyph_size.x <= 0.0 or glyph_size.y <= 0.0:
		_emit_decoration(buckets, g, style, pen)
		return
	var texture: RID = ts.font_get_glyph_texture_rid(frid, size_key, index)
	var atlas: Vector2 = ts.font_get_glyph_texture_size(frid, size_key, index)
	if atlas.x <= 0.0 or atlas.y <= 0.0:
		return
	var uv_px: Rect2 = ts.font_get_glyph_uv_rect(frid, size_key, index)
	var uv := Rect2(uv_px.position / atlas, uv_px.size / atlas)
	var offset: Vector2 = ts.font_get_glyph_offset(frid, size_key, index)
	var at: Vector2 = pen + Vector2(g["offset"]) + offset
	var rect := Rect2(at, glyph_size)

	# The distance range, how far bold grows the letter and how far the outline and the shadow may reach all follow from the
	# font's settings and the size the quad is drawn at, which the shader reads off the quad itself
	var is_msdf: bool = ts.font_is_multichannel_signed_distance_field(frid)
	var face: Color = style.get("color", color)
	face.a *= style.get("alpha", 1.0)
	var bold := 1.0 if style.get("bold", false) and is_msdf else 0.0
	var slant: float = ITALIC_SLANT if style.get("italic", false) else 0.0
	var bucket := _bucket(buckets, texture)

	if shadow_color.a > 0.0 and is_msdf:
		bucket["shadow"].append({
			"rect": Rect2(rect.position + shadow_offset, rect.size),
			"uv": uv,
			"color": Color(shadow_color.r, shadow_color.g, shadow_color.b, shadow_color.a * face.a),
			"code": _code(KIND_SHADOW, bold),
			"slant": slant,
			"baseline": pen.y + shadow_offset.y,
		})
	bucket["main"].append({
		"rect": rect,
		"uv": uv,
		"color": face,
		"code": _code(KIND_GLYPH if is_msdf else KIND_BITMAP, bold),
		"slant": slant,
		"baseline": pen.y,
	})
	_emit_decoration(buckets, g, style, pen)

## Underline, strikethrough and the rectangle a link takes.
func _emit_decoration(buckets: Dictionary, g: Dictionary, style: Dictionary, pen: Vector2) -> void:
	var advance: float = float(g.get("advance", 0.0))
	if advance <= 0.0:
		return
	var span_size: float = style.get("size", font_size)
	var face: Color = style.get("color", color)
	face.a *= style.get("alpha", 1.0)
	var bucket := _bucket(buckets, RID())
	var thickness := maxf(span_size * 0.06, 1.0)
	if style.get("underline", false):
		bucket["main"].append(_solid(Rect2(pen.x, pen.y + span_size * 0.12, advance, thickness), face))
	if style.get("strike", false):
		bucket["main"].append(_solid(Rect2(pen.x, pen.y - span_size * 0.26, advance, thickness), face))
	var link: String = style.get("link", "")
	if not link.is_empty():
		var rect := Rect2(pen.x, pen.y - span_size * 0.8, advance, span_size * 1.1)
		var list: Array = _link_rects.get(link, [])
		list.append(rect)
		_link_rects[link] = list

func _solid(rect: Rect2, face: Color) -> Dictionary:
	return {
		"rect": rect,
		"uv": Rect2(0, 0, 1, 1),
		"color": face,
		"code": _code(KIND_SOLID, 0.0),
		"slant": 0.0,
		"baseline": rect.position.y,
	}

func _emit_sprite(buckets: Dictionary, rect: Rect2, info: Dictionary, line_origin: Vector2) -> void:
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
	var bucket := _bucket(buckets, RID())
	bucket["main"].append({
		"rect": Rect2(rect.position + Vector2(line_origin.x, line_origin.y), rect.size),
		"uv": Rect2(region.position / atlas, region.size / atlas),
		"color": face,
		"code": _code(KIND_SPRITE, 0.0),
		"slant": 0.0,
		"baseline": rect.position.y,
	})

## What a quad is, as it rides in the atlas coordinate: the kind, and 5 more for a bold letter.
static func _code(kind: float, bold: float) -> float:
	return kind + 5.0 * bold

## Puts the quads in the order they are drawn. All shadows go under all letters, and quads that share an atlas go together,
## because a change of atlas starts a new draw call. Underlines and pictures sample nothing from the atlas, so they take the
## one most letters use and go with them.
func _finish(buckets: Dictionary, shift: Vector2) -> void:
	var fill := RID()
	var most := -1
	for key: Variant in buckets:
		var bucket: Dictionary = buckets[key]
		var texture: RID = bucket["texture"]
		if texture.is_valid() and bucket["main"].size() > most:
			most = bucket["main"].size()
			fill = texture
	if fill.is_valid():
		_last_atlas = fill
	else:
		fill = _last_atlas
	var order: Array[Dictionary] = []
	var loose: Dictionary = {}
	for key: Variant in buckets:
		var bucket: Dictionary = buckets[key]
		var texture: RID = bucket["texture"]
		if not texture.is_valid():
			loose = bucket
		elif texture == fill:
			order.push_front(bucket)
		else:
			order.append(bucket)
	for bucket in order:
		for quad: Dictionary in bucket["shadow"]:
			_emit_quad(quad, bucket["texture"], shift)
	for bucket in order:
		for quad: Dictionary in bucket["main"]:
			_emit_quad(quad, bucket["texture"], shift)
		if bucket["texture"] == fill and not loose.is_empty():
			for quad: Dictionary in loose["main"]:
				_emit_quad(quad, fill, shift)
			loose = {}
	if not loose.is_empty():
		for quad: Dictionary in loose["main"]:
			_emit_quad(quad, fill, shift)

func _emit_quad(quad: Dictionary, texture: RID, shift: Vector2) -> void:
	var rect: Rect2 = quad["rect"]
	var uv: Rect2 = quad["uv"]
	var slant: float = quad["slant"]
	var baseline: float = quad["baseline"]
	# The code rides in the whole part of u; u itself lies in 0..1
	var lift := 2.0 * float(quad["code"])
	var points := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
	for k in 4:
		var point := points[k]
		if slant != 0.0:
			point.x += (baseline - point.y) * slant
		points[k] = point + shift
	_points.append(points)
	_colors.append(PackedColorArray([quad["color"]]))
	_uvs.append(PackedVector2Array([
		Vector2(uv.position.x + lift, uv.position.y),
		Vector2(uv.end.x + lift, uv.position.y),
		Vector2(uv.end.x + lift, uv.end.y),
		Vector2(uv.position.x + lift, uv.end.y),
	]))
	_textures.append(texture)
