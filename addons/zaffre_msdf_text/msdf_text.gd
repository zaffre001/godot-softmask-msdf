@tool
@icon("res://addons/zaffre_msdf_text/icons/msdf_text.svg")
class_name MsdfText
extends Control
## Text drawn from a distance field, so it stays sharp at any size.
##
## Godot shapes and breaks the text (HarfBuzz and the Unicode bidirectional algorithm), so Arabic letters join, marks sit where
## the font puts them, and right to left mixes with left to right. The result is one textured rectangle per letter, the draw
## command Godot batches across nodes for its own labels. The colour, size, bold and italic of each letter ride in the letter,
## and the outline and shadow of the node in instance uniforms, so texts in one [MsdfFont] and one material share a draw call
## whatever their style.
##
## The text server hands the letters over a line at a time, or a stretch at a time where a line has more than one look, font or
## page of an atlas. Where a stretch cannot be drawn alone, this node hands over its letters one by one: where one letter
## belongs to two tags, and in Arabic and the like with joined letters on different pages. It remembers where the letters of
## such a word go. Only a line for which that does not work either is read letter by letter every time. That looks the same
## and takes longer to lay out.
##
## Bitmap fonts are drawn as [Label] draws them, with no outline and no shadow.
##
## Outlines, shadows and glows reach at most half of the distance range of the font. [method MsdfFont.reach] says how far that
## is at a given size.

const Tags := preload("res://addons/zaffre_msdf_text/msdf_tags.gd")
const Materials := preload("res://addons/zaffre_msdf_text/msdf_materials.gd")

const KIND_GLYPH := 0.0
const KIND_SPRITE := 2.0
const KIND_SOLID := 3.0
const KIND_BITMAP := 4.0

## How far italic leans, as a part of the height.
const ITALIC_SLANT := 0.22
## How much bold grows the letters, as a part of the size.
const BOLD_GROWTH := 0.035
## How far bold letters are drawn from their place when the text server draws them, which is how the shader knows them (see
## msdf_text.gdshaderinc). It leaves them 1/512 of a pixel of precision, and a text must not go on for half of this both to
## the right and down: any letter that far out is taken for a bold one.
const BOLD_SHIFT := 16384.0
## The pictures of a bitmap font start on whole pixels. This is added to where a letter goes, so that 79.9999 is 80 px.
const ROUNDING := 1.0 / 256.0
## The same as BOLD_SHIFT for the letters of a bitmap font: this far to the right and up.
const BITMAP_SHIFT := Vector2(BOLD_SHIFT + ROUNDING, -BOLD_SHIFT + ROUNDING)
## In place of the number of a line, for a piece that is drawn letter by letter.
const LETTERS := 1 << 30
## How many sizes of a word are remembered.
const MOST_SIZES := 16
## What the shader takes for the instance uniforms of a text that was sent none (see msdf_text.gdshaderinc): the outline and
## shadow of a text as it is made, in a font at its defaults. So a text left at those sends nothing.
const UNSENT_SHAPE := Vector4(16.0, 2.24, 0.0, 0.0)
const UNSENT_OUTLINE := Color(0.0, 0.0, 0.0, 1.0)
const UNSENT_BLUR := 2.0
const WORD_JOINER := "\u2060"
## Whole Hangul syllables and letters written on their own, as a class of a regular expression (see _is_hangul).
const HANGUL := "[\\x{AC00}-\\x{D7A3}\\x{3131}-\\x{318E}]"
## Writing whose letters change their shape next to others, or are put together from parts, or that goes from right to left, for
## a class of a regular expression: Hebrew to Sinhala, Tibetan to the parts of Hangul syllables, Khmer and its neighbours.
const SHAPED := "\\x{590}-\\x{DFF}\\x{F00}-\\x{11FF}\\x{1700}-\\x{1CFF}\\x{FB1D}-\\x{FDFF}\\x{FE70}-\\x{FEFE}"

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

## The texts in the tree. The values mean nothing: it is a dictionary so that a text can leave without a search for it.
static var _live: Dictionary = {}
## How often every text was told to build again. A text that was out of the tree then finds out when it comes back.
static var _refreshes := 0
## A Hangul letter followed by another, made the first time Korean is kept whole.
static var _hangul_pair: RegEx = null
## Whether each character met is an accent (see _is_mark), and what finds out.
static var _marks: Dictionary = {}
static var _mark: RegEx = null
static var _shift: RegEx = null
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
var _refresh_seen := _refreshes
# The style changed since the text was last drawn, so the material and the instance uniforms are worked out again
var _style_due := true
# The style of text outside any tag, and how it looks. Made for the first text that is not drawn a line at a time, as most
# are; no look says that they are out of date
var _base_style: Dictionary = {}
var _base_look: Look = null
## The last set of numbers warned about, so one text does not warn on every build.
var _warned := ""
# One entry per quad, in the order they are drawn: the rectangle it covers before any lean, the rectangle it samples in
# texels of its atlas, with the quad's code added to x (see _code), and its colour
var _rects: Array[Rect2] = []
var _regions: Array[Rect2] = []
var _tints := PackedColorArray()
# The quads in runs that share an atlas and a lean: the quads up to _run_ends[i] that are not in an earlier run draw from
# _run_textures[i], leaned by _leans[_run_leans[i]]. _leans[0] leans nothing.
var _run_ends := PackedInt32Array()
var _run_textures: Array[RID] = []
var _run_leans := PackedInt32Array()
var _leans: Array[Transform2D] = [Transform2D.IDENTITY]
# The atlases among _run_textures that hold pictures of letters rather than distance fields
var _bitmap_atlases: Array[RID] = []
# Where the runs of each atlas end when letters are placed here: those of the shadows on each of _pages, from the last to the
# first, and then those of the letters, from the first to the last. Empty when there are underlines and pictures alone.
var _run_slots := PackedInt32Array()
# The run that the quads being put in order may go on with, at the earliest
var _first_run := 0
var _lean_ids: Dictionary = {}
# Where each line starts on its baseline. Empty when every letter is placed here
var _line_starts := PackedVector2Array()
# With tags or more than one font, the pieces of those lines that have one look and one atlas each: the number of the line it
# is in and where that starts, what of the line it is, from x to y along it, how it looks, and the number of the page of an
# atlas it is drawn from (see MsdfFont.Page), if there is more than one. There are none when every line is drawn whole in the
# look of plain text.
var _piece_lines := PackedInt32Array()
var _piece_starts := PackedVector2Array()
var _piece_spans := PackedVector2Array()
var _piece_looks: Array[Look] = []
var _piece_pages := PackedInt32Array()
# How many there are. The arrays stay as long as they have grown from build to build, because giving memory back and taking
# it again costs more than all that is written to them
var _piece_count := 0
# The pieces among them that were laid out as lines of their own (see _set_apart). Their numbers go down from -1
var _own_lines: Array[RID] = []
# Those that are drawn letter by letter. In place of a line they have LETTERS and the place in here, and they have no span.
# Kept like the pieces, and _letters_count are in use
var _letters: Array[Letters] = []
var _letters_count := 0
# The pages the letters are drawn from, in the order they are drawn: the one with the most letters first
var _pages: Array[MsdfFont.Page] = []
# The number of the first of them. The others are in the order of their numbers
var _first_page := 0
# Kept from build to build, so a new text needs no new paragraph
var _para: TextParagraph = null
# The size the last build laid the text out in
var _built_for := Vector2(-1.0, -1.0)
# The text server draws whole lines, each in the look of plain text
var _whole := false
# The text that is being laid out has letters that are placed here
var _placing := false
# The source font of the last build is made of pictures of its letters
var _pictured := false
# What the rendering server and the material were last given, so they are sent again only when they change
var _sent_shape := UNSENT_SHAPE
var _sent_outline := UNSENT_OUTLINE
var _sent_blur := UNSENT_BLUR
var _material_inputs: Array = []
var _text_size := Vector2.ZERO
var _link_rects: Dictionary = {}
var _material: ShaderMaterial = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _enter_tree() -> void:
	_live[self] = true
	if effect != Effect.NONE:
		_update_clock()
	if _refresh_seen != _refreshes:
		_refresh_seen = _refreshes
		_mark_dirty()
	elif not _dirty and _outgrown():
		_mark_layout_dirty()

func _exit_tree() -> void:
	_live.erase(self)
	_clocked.erase(self)
	Materials.sweep()

func _notification(what: int) -> void:
	if what == NOTIFICATION_INTERNAL_PROCESS:
		# The first text to run in a frame moves the clock for all of them. If the game set effect_time this frame, that
		# stands
		if _clock_frame != Engine.get_process_frames():
			effect_time += get_process_delta_time()
		return
	if what == NOTIFICATION_PREDELETE:
		_free_own_lines()
	elif what == NOTIFICATION_RESIZED and not _dirty and _outgrown():
		_mark_layout_dirty()

## Whether the size of the node has changed since the last build in a way that moves letters, which it does only where the
## lines are broken or aligned by it. A wrapped text that grows taller to hold its lines is not laid out a second time.
## Godot tells a node of a new size only inside the tree.
func _outgrown() -> bool:
	if size == _built_for:
		return false
	if not is_equal_approx(size.x, _built_for.x) and (autowrap
			or horizontal_alignment in [HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT]):
		return true
	return not is_equal_approx(size.y, _built_for.y) \
			and vertical_alignment in [VERTICAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_BOTTOM]

func _mark_dirty() -> void:
	_style_due = true
	_base_look = null
	_mark_layout_dirty()

## For a change that only moves the letters, such as new words: the material, the outline and how a run of plain text looks
## stay as they are.
func _mark_layout_dirty() -> void:
	_dirty = true
	update_minimum_size()
	queue_redraw()

## For what is drawn only by the shader: the outline, and how far the shadow spreads and blurs. Nothing is laid out again,
## so these can be animated every frame.
func _restyle() -> void:
	# If it is to be drawn first anyway, that sees to it. So a text that is being made does this once
	if not _style_due:
		_send_style()

func _send_style() -> void:
	_style_due = false
	_report_reach()
	_sync_material()
	_sync_instance_values()

## Builds every text again. Call it after changing a style sheet or a sprite sheet while texts are shown.
static func refresh_all() -> void:
	_refreshes += 1
	for node: Variant in _live:
		if is_instance_valid(node):
			node._refresh_seen = _refreshes
			node._mark_dirty()

## Only a text with a light effect processes, to move the clock, and not in the editor, where the effects hold still.
func _update_clock() -> void:
	var clocked := effect != Effect.NONE and is_inside_tree()
	if clocked:
		_clocked[self] = true
	else:
		_clocked.erase(self)
	set_process_internal(clocked and not Engine.is_editor_hint())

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
	if _style_due or Engine.is_editor_hint():
		_send_style()
	# Textured rectangles, the draw command of the letters of Godot's own labels, which it batches across nodes; a mesh it
	# never batches. They are marked as a distance field, as the text server marks the ones it draws: a rectangle that is
	# marked and one that is not cannot share a batch, and without the mark Godot reads the atlas as colours, which it
	# converts in a viewport with HDR 2D, so that the distances come out wrong. A bitmap letter is a colour and has no mark.
	var item := get_canvas_item()
	if not _run_slots.is_empty():
		var count := _pages.size()
		var from := 0
		for i in _run_slots.size():
			if i >= count:
				_draw_pieces(item, i - count, i - count + 1, false)
			elif shadow_color.a > 0.0:
				_draw_pieces(item, i, i + 1, true)
			_draw_quads(item, from, _run_slots[i])
			from = _run_slots[i]
		return
	if _piece_count > 0:
		var count := maxi(_pages.size(), 1)
		if shadow_color.a > 0.0:
			_draw_pieces(item, 0, count, true)
		if _rects.is_empty():
			_draw_pieces(item, 0, count, false)
			return
		_draw_pieces(item, 0, 1, false)
		_draw_quads(item, 0, _run_ends.size())
		if count > 1:
			_draw_pieces(item, 1, count, false)
		return
	if _whole:
		var ts := TextServerManager.get_primary_interface()
		if _pictured:
			RenderingServer.canvas_item_add_set_transform(item, Transform2D(0.0, -BITMAP_SHIFT))
			for line in _line_starts.size():
				ts.shaped_text_draw(_para.get_line_rid(line), item, _line_starts[line] + BITMAP_SHIFT, -1.0, -1.0, color)
			RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)
			return
		var shadow := Color(shadow_color, -shadow_color.a * color.a)
		if shadow.a < 0.0:
			for line in _line_starts.size():
				ts.shaped_text_draw(_para.get_line_rid(line), item, _line_starts[line] + shadow_offset, -1.0, -1.0, shadow)
		for line in _line_starts.size():
			ts.shaped_text_draw(_para.get_line_rid(line), item, _line_starts[line], -1.0, -1.0, color)
	if not _rects.is_empty():
		_draw_quads(item, 0, _run_ends.size())

## Draws the quads of some of the runs, from [param first] up to [param end].
func _draw_quads(item: RID, first: int, end: int) -> void:
	# An italic letter is leaned by a transform, which Godot keeps with each rectangle without breaking the batch
	var distance_range := float(font._drawn_range()) if font != null else 0.0
	var lean := 0
	var start := _run_ends[first - 1] if first > 0 else 0
	for run in range(first, end):
		var texture := _run_textures[run]
		if _run_leans[run] != lean:
			lean = _run_leans[run]
			RenderingServer.canvas_item_add_set_transform(item, _leans[lean])
		if texture in _bitmap_atlases:
			for i in range(start, _run_ends[run]):
				RenderingServer.canvas_item_add_texture_rect_region(item, _rects[i], texture, _regions[i], _tints[i], false,
						false)
		elif texture.is_valid():
			for i in range(start, _run_ends[run]):
				RenderingServer.canvas_item_add_msdf_texture_rect_region(item, _rects[i], texture, _regions[i], _tints[i], 0,
						distance_range, 1.0)
		else:
			# Underlines and pictures in a font with no atlas to go with. Without a texture Godot samples the whole of a
			# rectangle and the code would be lost, so these go as primitives, their regions in 0..1
			for i in range(start, _run_ends[run]):
				var at := _rects[i]
				var uv := _regions[i]
				RenderingServer.canvas_item_add_primitive(item,
						PackedVector2Array([at.position, Vector2(at.end.x, at.position.y), at.end, Vector2(at.position.x, at.end.y)]),
						PackedColorArray([_tints[i]]),
						PackedVector2Array([uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]),
						texture)
		start = _run_ends[run]
	if lean != 0:
		RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)

## Has the text server draw the pieces in their looks, or their shadows, from one page of an atlas after the other: from the
## page in place [param first] up to [param end]. All shadows go under all letters, and from the last page to the first, so
## that the shadows of the first and its letters are one batch.
func _draw_pieces(item: RID, first: int, end: int, shadows: bool) -> void:
	var ts := TextServerManager.get_primary_interface()
	var offset := shadow_offset if shadows else Vector2.ZERO
	var distance_range := 0.0 if _letters.is_empty() else float(font._drawn_range())
	var count := _pages.size()
	var placed := true
	for turn in range(first, end):
		var bitmap := _pictured
		var number := 0
		var next := 0
		if count > 0:
			var place := count - 1 - turn if shadows else turn
			bitmap = _pages[place].is_bitmap
			if count > 1:
				number = _first_page if place == 0 else (place - 1 if place <= _first_page else place)
				next = _piece_pages.find(number)
		# These take no shadow, and do not grow bold
		if bitmap and shadows:
			continue
		while next >= 0 and next < _piece_count:
			var piece := next
			next = _piece_pages.find(number, piece + 1) if count > 1 else piece + 1
			var look := _piece_looks[piece]
			var tint := look.face
			if shadows:
				if look.shadow.a <= 0.0:
					continue
				tint = Color(look.shadow, -look.shadow.a)
			var at := _piece_starts[piece] + offset
			if bitmap or look.moved:
				# Leans about the baseline, and moves bold letters and pictures of letters back from where they are drawn
				var shift := BITMAP_SHIFT if bitmap else (Vector2(BOLD_SHIFT, BOLD_SHIFT) if look.bold else Vector2.ZERO)
				RenderingServer.canvas_item_add_set_transform(item, Transform2D(Vector2(1.0, 0.0), Vector2(-look.slant, 1.0),
						Vector2(look.slant * (at.y + shift.y) - shift.x, -shift.y)))
				placed = false
				at += shift
			elif not placed:
				RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)
				placed = true
			var line := _piece_lines[piece]
			if line >= LETTERS:
				_letters[line - LETTERS].draw(item, at, tint, distance_range)
			else:
				var span := _piece_spans[piece]
				# The paragraph is asked for its line each time, as it may lay its lines out again
				ts.shaped_text_draw(_para.get_line_rid(line) if line >= 0 else _own_lines[-1 - line], item, at, span.x, span.y,
						tint)
	if not placed:
		RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)

## The size the text takes, after the last build.
func get_text_size() -> Vector2:
	if _dirty or _outgrown():
		_build()
	return _text_size

## Where a link is on this node, as a list of rectangles. Empty when there is no such link.
func get_link_rects(id: String) -> Array:
	if _dirty or _outgrown():
		_build()
	return _link_rects.get(id, [])

## The id of the link under a point in the local space of this node, or "" when there is none.
func link_at(point: Vector2) -> String:
	if _dirty or _outgrown():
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
	if font == null or (outline_width <= 0.0 and shadow_color.a <= 0.0 and effect == Effect.NONE):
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
	var shape := Vector4(texels, BOLD_GROWTH * size_texels, outline_width, shadow_spread)
	# The server keeps them, through changes of material too. In the editor they are always sent, so that a value typed
	# into the inspector's Instance Shader Parameters is written over, as it has always been.
	var always := Engine.is_editor_hint()
	if always or shape != _sent_shape:
		_sent_shape = shape
		RenderingServer.canvas_item_set_instance_shader_parameter(get_canvas_item(), "msdf_shape", shape)
	if always or outline_color != _sent_outline:
		_sent_outline = outline_color
		RenderingServer.canvas_item_set_instance_shader_parameter(get_canvas_item(), "msdf_outline_color",
				Vector4(outline_color.r, outline_color.g, outline_color.b, outline_color.a))
	if always or shadow_blur != _sent_blur:
		_sent_blur = shadow_blur
		RenderingServer.canvas_item_set_instance_shader_parameter(get_canvas_item(), "msdf_shadow_blur", shadow_blur)

func _build() -> void:
	_dirty = false
	_built_for = size
	_line_starts.clear()
	_whole = false
	if not _pages.is_empty() or not _piece_looks.is_empty():
		_clear_pieces()
	if not _rects.is_empty():
		_rects.clear()
		_regions.clear()
		_tints.clear()
		_run_ends.clear()
		_run_textures.clear()
		_run_leans.clear()
		_leans.resize(1)
		_lean_ids.clear()
		_bitmap_atlases.clear()
		_run_slots.clear()
	_link_rects.clear()
	_text_size = Vector2.ZERO
	if font == null or text.is_empty():
		return
	var base_font := font.get_font()
	if base_font == null:
		return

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
	# Only a line broken at the width could break a word
	var keep_words := autowrap and not break_anywhere
	var runs: Array = []
	# Most text is one run in the node's own style, which needs no reading. The text server draws it a line at a time, with
	# no work for each letter here, when the source font has all of it
	var plain := not rich_text or not text.contains("<")
	var by_line := plain and not text.is_empty() and font._holds_on_first_page(text)
	if not by_line and _base_look == null:
		_base_style = Tags.default_style(font_size, color)
		_base_look = _look_of(_base_style)
		_base_style["look"] = _base_look
	if by_line:
		para.add_string(_join_hangul(text) if keep_words else text, base_font, int(roundf(font_size)), language)
	elif plain:
		if not text.is_empty() or not rich_text:
			runs = [{"kind": Tags.KIND_TEXT, "text": text, "style": _base_style}]
	else:
		var sheet := style_sheet if style_sheet != null else MsdfStyleSheet.default_sheet
		runs = Tags.parse(text, font_size, color, rich_text, sheet, _base_style)
	if keep_words and not runs.is_empty():
		_keep_hangul_words(runs)
	var cap := _cap_height(base_font) if sprites != null and not runs.is_empty() else 0.0
	# Where the text of each look starts and ends in the paragraph, counted in characters. A picture has no look, and counts
	# as one character
	var starts := PackedInt32Array()
	var ends := PackedInt32Array()
	var length := 0
	# The text as the paragraph has it, in parts
	var parts := PackedStringArray()
	var by_piece := not runs.is_empty() and font._drawn_range() > 0
	# The source font has all of it on the first page of its atlas, so no other comes into it
	var one_page := by_piece
	var decorated := false
	var bold := false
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
			length += 1
			parts.append("\uFFFC")
			continue
		var at := looks.size()
		# The style is remembered with its tag until the look of the node changes, and its look with it
		var look: Look = style.get("look")
		if look == null:
			look = _look_of(style)
			style["look"] = look
		looks.append(look)
		decorated = decorated or look.decorated
		bold = bold or look.bold
		var words: String = run["text"]
		para.add_string(words, base_font, int(roundf(style["size"])), language, at)
		parts.append(words)
		one_page = one_page and font._holds_on_first_page(words)
		starts.append(length)
		length += words.length()
		ends.append(length)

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
	for line in line_count:
		_line_starts.append(Vector2(origins[line], baselines[line]) + shift)
	_pictured = font._source_face != null and font._source_face.is_bitmap
	if (bold or _pictured) and _is_far(_pictured):
		by_piece = false
		if by_line and _pictured:
			by_line = false
			looks.append(_look_of(Tags.default_style(font_size, color)))
	if by_line:
		_whole = true
		return
	# Underlines and pictures, which are drawn over the letters
	var extras := _take_bucket(RID(), Vector2.ONE) if decorated or not objects.is_empty() else null
	_placing = false
	if by_piece:
		var shifting := (not one_page or font._has_shifting()) and _is_shifting(text)
		if one_page and not shifting:
			_cut_by_look(starts, ends, looks, extras)
		else:
			_cut_by_stretch("".join(parts), shifting, starts, ends, looks, extras)
	else:
		for line in line_count:
			_place_line(line, looks, extras)
	if not objects.is_empty():
		_place_sprites(objects, extras)
	_sort_pages()
	if _placing and extras == null:
		extras = _take_bucket(RID(), Vector2.ONE)
	if extras != null:
		_order(extras, base_font)
		_give_back(extras)
	if _piece_count == 0:
		_line_starts.clear()

## Whether a line starts so far out that the shader would not know a letter that is drawn away from its place: a bold one, or
## the picture of one.
func _is_far(bitmap: bool) -> bool:
	for start in _line_starts:
		if start.x < BOLD_SHIFT * -0.4 or (start.y > BOLD_SHIFT * 0.4 if bitmap else start.y < BOLD_SHIFT * -0.4):
			return true
	return false

## Places every letter of a line here, for a line that cannot be left to the text server.
func _place_line(line: int, looks: Array[Look], loose: Bucket) -> void:
	var ts := TextServerManager.get_primary_interface()
	var rid := _para.get_line_rid(line)
	var baseline := _line_starts[line].y
	var pen := _line_starts[line].x
	var shadowed := shadow_color.a > 0.0
	var page: MsdfFont.Page = null
	var bucket: Bucket = null
	# The look changes only where the run does, so the run of each letter is looked up only then
	var span_count := ts.shaped_get_span_count(rid)
	var span := -2
	var look: Look = null
	var lean := 0
	var shadow_lean := 0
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
				look = _base_look if _base_look != null else looks[0]
			lean = 0
			shadow_lean = 0
			if look.slant != 0.0:
				lean = _lean_id(look.slant, baseline)
				shadow_lean = _lean_id(look.slant, baseline + shadow_offset.y) if shadowed else 0
		var advance: float = g["advance"]
		var repeat := maxi(int(g.get("repeat", 1)), 1)
		var glyph := _glyph_of(ts, g)
		if glyph == null:
			pen += advance * repeat
			continue
		var nudge: Vector2 = g["offset"]
		for _r in repeat:
			if glyph.drawn == QUAD:
				if glyph.page != page:
					page = glyph.page
					bucket = _bucket_on(glyph)
				page.count += 1
				# The distance range, how far bold grows the letter and how far the outline and the shadow may reach all
				# follow from the font's settings and the size the quad is drawn at, which the shader reads off the quad
				var place := Vector2(pen, baseline) + nudge
				if glyph.snaps:
					# As the text server draws them, so that their pixels fall on those of the node
					place = Vector2(floorf(place.x + glyph.bias + ROUNDING), floorf(place.y + ROUNDING))
				var at := Rect2(glyph.rect.position + place, glyph.rect.size)
				var region := glyph.region
				if shadowed and glyph.is_msdf:
					bucket.shadow_rects.append(Rect2(at.position + shadow_offset, at.size))
					bucket.shadow_regions.append(Rect2(region.position.x + glyph.lift * look.code, region.position.y,
							region.size.x, region.size.y))
					bucket.shadow_tints.append(Color(look.shadow, -look.shadow.a))
					bucket.shadow_leans.append(shadow_lean)
				var code := look.code if glyph.is_msdf else KIND_BITMAP
				bucket.rects.append(at)
				bucket.regions.append(Rect2(region.position.x + glyph.lift * code, region.position.y, region.size.x,
						region.size.y))
				bucket.tints.append(look.face)
				bucket.leans.append(lean)
				if lean != 0:
					bucket.leaned = true
			if glyph.drawn != NOTHING and look.decorated and advance > 0.0:
				_decorate(loose, look, pen, baseline, advance)
			pen += advance

## What is known of a letter of a line, or null when it is one that is not drawn.
func _glyph_of(ts: TextServer, letter: Dictionary) -> Glyph:
	var rid: RID = letter["font_rid"]
	var index: int = letter["index"]
	if index == 0 or not rid.is_valid():
		return null
	var known: Dictionary = font._glyphs.get_or_add(rid, {})
	var px: int = letter["font_size"]
	var key := (px << 32) | index
	var glyph: Glyph = known.get(key)
	if glyph == null:
		glyph = _ask_glyph(ts, rid, Vector2i(px, 0), index)
		known[key] = glyph
	return glyph

## The bucket for letters on the page that [param glyph] is on.
func _bucket_on(glyph: Glyph) -> Bucket:
	var page := glyph.page
	if page.bucket == null:
		page.bucket = _take_bucket(glyph.texture, glyph.atlas)
		if page.count == 0:
			_open_page(page)
		if not glyph.is_msdf:
			_bitmap_atlases.append(glyph.texture)
		_placing = true
	return page.bucket

## Cuts the lines into pieces of one look each, for the text server to draw. For a text whose letters all come from the first
## page of the source font, and none of which hang over the end of a piece.
func _cut_by_look(starts: PackedInt32Array, ends: PackedInt32Array, looks: Array[Look], loose: Bucket) -> void:
	var ts := TextServerManager.get_primary_interface()
	var first := 0
	for line in _line_starts.size():
		var rid := _para.get_line_rid(line)
		var reach := _para.get_line_range(line)
		var start := _line_starts[line]
		while first < ends.size() and ends[first] <= reach.x:
			first += 1
		for i in range(first, starts.size()):
			if starts[i] >= reach.y:
				break
			var look := looks[i]
			if starts[i] <= reach.x and ends[i] >= reach.y and not look.decorated:
				if _piece_count == _piece_lines.size():
					_grow_pieces()
				_piece_lines[_piece_count] = line
				_piece_starts[_piece_count] = start
				_piece_spans[_piece_count] = Vector2(-1.0, -1.0)
				_piece_looks[_piece_count] = look
				_piece_count += 1
				continue
			# Where the letters of this look lie on the line, in as many stretches as the direction of writing splits them
			for span: Vector2 in ts.shaped_text_get_selection(rid, maxi(starts[i], reach.x), mini(ends[i], reach.y)):
				if span.y <= span.x:
					continue
				# The text server draws the letters that lie between the two. The slack is for rounding
				if _piece_count == _piece_lines.size():
					_grow_pieces()
				_piece_lines[_piece_count] = line
				_piece_starts[_piece_count] = start
				_piece_spans[_piece_count] = Vector2(span.x - 0.05, span.y + 0.05)
				_piece_looks[_piece_count] = look
				_piece_count += 1
				if look.decorated:
					_decorate(loose, look, start.x + span.x, start.y, span.y - span.x)

## Cuts the lines into pieces of one look and one page of an atlas each. The text server names the stretches of a line that
## have one font, one direction and one tag, so little is asked of each letter. A line that cannot be cut so is placed here,
## letter by letter.
func _cut_by_stretch(whole: String, shifting: bool, starts: PackedInt32Array, ends: PackedInt32Array, looks: Array[Look],
		loose: Bucket) -> void:
	for line in _line_starts.size():
		var pieces := _piece_count
		# What is under the line, which waits until the line is cut
		var lined := []
		if _cut_line(line, whole, shifting, starts, ends, looks, lined):
			var start := _line_starts[line]
			for stretch: Array in lined:
				_decorate(loose, stretch[0], start.x + stretch[1], start.y, stretch[2] - stretch[1])
		else:
			_piece_count = pieces
			_place_line(line, looks, loose)

## Cuts one line. False when it cannot be cut.
func _cut_line(line: int, whole: String, shifting: bool, starts: PackedInt32Array, ends: PackedInt32Array, looks: Array[Look],
		lined: Array) -> bool:
	var ts := TextServerManager.get_primary_interface()
	var face := font._source_face
	var source := face.rid
	var rid := _para.get_line_rid(line)
	var start := _line_starts[line]
	var of_line := _para.get_line_range(line)
	var run_count := ts.shaped_get_run_count(rid)
	var steps := run_count
	# The letters of the line, for the writing that has to be read off them
	var letters := []
	# A letter that belongs to two tags is in none of the stretches. Such letters, and all of the line from left to right,
	# in which they go by -1, -2 and so on
	var holes: Array[Vector2i] = []
	var order := PackedInt32Array()
	var holed := false
	# Letters of the source font may take shapes that are on another page than the letters by themselves
	var split := shifting and face.has_pages()
	if shifting and ends.size() > 1:
		var length := 0
		var outer := Vector2i.ZERO
		for run in run_count:
			var reach := ts.shaped_get_run_range(rid, run)
			if reach.x < outer.x or reach.y > outer.y:
				outer = reach
				length += reach.y - reach.x
		if length != of_line.y - of_line.x:
			holes = _find_holes(ts, rid, run_count, of_line)
			order = _order_holes(ts, rid, run_count, holes)
			steps = order.size()
			holed = true
	# The shader would not know a picture of a letter from here
	var far := start.x < BOLD_SHIFT * -0.4 or start.y > BOLD_SHIFT * 0.4
	# Nothing but spaces lies between the last piece and here, so that it can go on
	var joined := false
	# Whether there is a stretch that ends where this one starts, and which. Its characters, its font, where it is, and where
	# the piece it is in ended before it: 0 when that piece is this stretch alone, -1 when they cannot be told apart
	var beside := false
	var before := 0
	var before_reach := Vector2i.ZERO
	var before_face: MsdfFont.Face = null
	var before_span := Vector2.ZERO
	var before_end := 0.0
	# It was placed here, so there is no piece of it. And whether it ends with a letter that takes no room, once that is known
	var before_placed := false
	var before_word: MsdfFont.Word = null
	# What is underlined so far and goes on while the look does
	var under: Look = null
	var under_from := 0.0
	var under_to := 0.0
	# How many characters the stretches have
	var counted := 0
	# In "abc", an Arabic word and "12", the number is written before the word, so "abc 12" is one stretch, and the word is
	# inside it
	var around := Vector2i.ZERO
	# That stretch became more than one piece or a line of its own, which cannot be made to end before the word
	var closed := false
	for step in steps:
		var run := step
		if holed:
			run = order[step]
		var reach := ts.shaped_get_run_range(rid, run) if run >= 0 else holes[-1 - run]
		var inside := reach.x >= around.x and reach.y <= around.y
		if not inside:
			around = reach
			closed = false
			counted += reach.y - reach.x
		var code := whole.unicode_at(reach.x)
		if code == 0x2060 and reach.y - reach.x == 1:
			continue
		# The text run that it belongs to
		var at := 0
		if ends.size() > 1:
			at = mini(ends.bsearch(reach.x, false), ends.size() - 1)
			while at > 0 and starts[at] > reach.x:
				at -= 1
		var look := looks[at]
		var blank := code <= 0x20 and (reach.y - reach.x == 1 or whole.substr(reach.x, reach.y - reach.x).strip_edges().is_empty())
		if blank and not look.decorated and not inside and (code == 0x20 or not shifting):
			# Letters on either side of a space do not meet
			beside = false
			continue
		# Its letters are placed here, or some of them: how it is drawn is read off its letters
		var by_part := run < 0
		var number := MsdfFont.Face.NOWHERE
		var word: MsdfFont.Word = null
		if run < 0:
			face = font._source_face
		else:
			var face_rid := ts.shaped_get_run_font_rid(rid, run)
			if not face_rid.is_valid():
				# A picture, or a character that no font has, for which the text server would draw a box
				if inside:
					return false
				joined = false
				beside = false
				continue
			if face.rid != face_rid:
				face = font._face_of(face_rid)
			if not blank:
				if not face.is_msdf:
					if far:
						return false
					by_part = not face.is_bitmap
				if not by_part:
					var changing := shifting and _changes_shape(code)
					if not changing or (face_rid == source and not split):
						number = face.page_of_text(whole.substr(reach.x, reach.y - reach.x))
					if changing and number < 0:
						word = _word_at(ts, rid, run, reach, whole, face, letters, false)
						number = word.page
					by_part = number == MsdfFont.Face.SEVERAL \
							and (changing or ts.shaped_get_run_direction(rid, run) == TextServer.DIRECTION_RTL)
					if by_part and face.is_bitmap:
						return false
		var span := Vector2(-1.0, -1.0)
		if steps > 1 or look.decorated or by_part or number == MsdfFont.Face.SEVERAL:
			span = _where(ts, rid, reach.x, reach.y)
			if span.y <= span.x:
				# Nothing to see, or an accent with no letter under it
				if run < 0:
					return false
				for i in range(reach.x, reach.y if shifting else reach.x):
					if _is_mark(whole.unicode_at(i)):
						return false
				continue
			if inside:
				# The stretch around it ends here, not where its last character does
				if closed:
					return false
				if _piece_count > 0 and _piece_lines[_piece_count - 1] == line:
					_piece_spans[_piece_count - 1].y = minf(_piece_spans[_piece_count - 1].y, span.x + 0.05)
				under_to = minf(under_to, span.x)
			if look.decorated:
				if look == under and absf(span.x - under_to) < 0.05:
					under_to = span.y
				else:
					if under != null:
						lined.append([under, under_from, under_to])
					under = look
					under_from = span.x
					under_to = span.y
		if number == MsdfFont.Face.NOWHERE and not by_part:
			# A tab has no width here
			if span.y > span.x + 0.1:
				beside = false
			continue
		if by_part and (word == null or not _is_letter(code)):
			word = _word_at(ts, rid, run, reach, whole, face, letters, not _is_letter(code))
		var last := _piece_count - 1
		var page: MsdfFont.Page = face.page(number) if number >= 0 else null
		joined = joined and _pages[_piece_pages[last]] == page and _piece_looks[last] == look
		# A letter that takes no room lies on the line between two stretches, and the text server would draw it with both. So
		# the one that it does not belong to gets a line of its own, unless they are one piece or it is placed here
		var alone := false
		if shifting:
			var hangs := false
			if beside:
				alone = before_word.hangs_right if before_word != null \
						else _hangs(ts, rid, before, before_reach, whole, before_face, letters, false)
				hangs = word.hangs_left if word != null else _hangs(ts, rid, run, reach, whole, face, letters, true)
			if hangs and not joined and not before_placed:
				if inside or closed or before_end < 0.0:
					return false
				if before_end > 0.0:
					_piece_spans[last].y = before_end
					_add_piece(line, start, _piece_looks[last], _pages[_piece_pages[last]], before_span, 0)
					last += 1
				if not _set_apart(last, before_reach):
					return false
			beside = true
			before = run
			before_reach = reach
			before_face = face
			before_word = word
			before_span = span
			before_end = (-1.0 if alone or hangs else _piece_spans[last].y) if joined else 0.0
			before_placed = by_part
			alone = alone and not joined
		if by_part:
			var px := int(roundf(look.size))
			if run < 0:
				# The accents of a letter under several tags have the sizes of theirs
				for i in range(at + 1, starts.size()):
					if starts[i] >= reach.y:
						break
					px = px * 4096 + int(roundf(looks[i].size))
			for part: Part in _parts_of(ts, rid, run, reach, whole, word, px, letters,
					alone or run < 0 or not face.is_msdf):
				if part.page != null:
					_add_piece(line, start, look, part.page, Vector2(span.x + part.from, span.x + part.to), part.count)
				else:
					for on in part.letters:
						if far and not on.glyph.is_msdf:
							return false
						_add_letters(on, look, Vector2(start.x + span.x, start.y))
				before_placed = part.page == null
				before_reach = part.reach
			closed = true
			joined = false
			continue
		if page == null:
			if alone:
				return false
			before_reach.x = _cut_by_page(line, start, whole, shifting, reach, face, look, span)
			if before_reach.x < 0:
				return false
			closed = true
			joined = false
			continue
		if joined:
			_piece_spans[last].y = span.y + 0.05
			page.count += reach.y - reach.x
		else:
			_add_piece(line, start, look, page, span, reach.y - reach.x)
			if alone:
				if not _set_apart(last + 1, reach):
					return false
				closed = true
		joined = not closed
	if counted != of_line.y - of_line.x:
		return false
	if under != null:
		lined.append([under, under_from, under_to])
	return true

## The letters of a line that are in none of the stretches the text server names, each by its characters.
static func _find_holes(ts: TextServer, rid: RID, run_count: int, of_line: Vector2i) -> Array[Vector2i]:
	var ranges: Array[Vector2i] = []
	for run in run_count:
		ranges.append(ts.shaped_get_run_range(rid, run))
	ranges.sort()
	var holes: Array[Vector2i] = []
	var to := of_line.x
	ranges.append(Vector2i(of_line.y, of_line.y))
	for reach in ranges:
		while to < reach.x:
			var next := clampi(ts.shaped_text_next_grapheme_pos(rid, to), to + 1, reach.x)
			holes.append(Vector2i(to, next))
			to = next
		to = maxi(to, reach.y)
	return holes

## The stretches of a line and the holes between them from left to right, the holes as -1, -2 and so on.
static func _order_holes(ts: TextServer, rid: RID, run_count: int, holes: Array[Vector2i]) -> PackedInt32Array:
	var order := PackedInt32Array(range(run_count))
	for i in holes.size():
		var x := _where(ts, rid, holes[i].x, holes[i].y).x
		var place := 0
		while place < order.size():
			var other := order[place]
			var reach := ts.shaped_get_run_range(rid, other) if other >= 0 else holes[-1 - other]
			if _where(ts, rid, reach.x, reach.y).x > x - 0.01:
				break
			place += 1
		order.insert(place, -1 - i)
	return order

## A stretch of letters between two spaces that is drawn in one go: by the text server when they are all on one page, and
## letter by letter if not.
class Part:
	## Where it is, from the left end of the stretch that it is a part of, and its characters.
	var from := 0.0
	var to := 0.0
	var reach := Vector2i.ZERO
	## The page that all of it is on, or null if it is placed letter by letter.
	var page: MsdfFont.Page = null
	var count := 0
	## Its letters, those of each page together.
	var letters: Array[Letters] = []

## Letters that are drawn one by one from the same page, from the left end of their stretch on the baseline.
class Letters:
	## One of them.
	var glyph: Glyph
	## Where they go, how large they are, and where they are in the atlas.
	var places := PackedVector2Array()
	var sizes := PackedVector2Array()
	var regions: Array[Rect2] = []

	func draw(item: RID, at: Vector2, tint: Color, distance_range: float) -> void:
		var texture := glyph.texture
		if glyph.is_msdf:
			for i in places.size():
				RenderingServer.canvas_item_add_msdf_texture_rect_region(item, Rect2(places[i] + at, sizes[i]), texture,
						regions[i], tint, 0, distance_range, 1.0)
			return
		for i in places.size():
			var place := places[i] + at
			if glyph.snaps:
				place = Vector2(floorf(place.x + glyph.bias), floorf(place.y))
			RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(place, sizes[i]), texture, regions[i], tint, false,
					false)

## How to draw a stretch whose letters are on several pages, from left to right, at the size [param px]. With [param apart]
## every letter is placed here.
func _parts_of(ts: TextServer, rid: RID, run: int, reach: Vector2i, whole: String, word: MsdfFont.Word, px: int,
		letters: Array, apart: bool) -> Array:
	var key := px * 2 + int(apart)
	var known: Variant = word.parts.get(key)
	if known != null:
		return known
	if letters.is_empty():
		letters.append_array(ts.shaped_text_get_glyphs(rid))
	var ends := _letters_of(ts, rid, run, reach, letters)
	var parts := []
	var part: Part = null
	var pen := 0.0
	for i in range(ends.x, ends.y + 1):
		var letter: Dictionary = letters[i]
		var from: int = letter["start"]
		var to: int = letter["end"]
		var advance: float = letter["advance"]
		if to - from == 1 and whole.unicode_at(from) == 0x20:
			part = null
			pen += advance
			continue
		if part == null:
			part = Part.new()
			part.from = pen
			part.reach = Vector2i(from, to)
			parts.append(part)
		part.reach = Vector2i(mini(part.reach.x, from), maxi(part.reach.y, to))
		var glyph := _glyph_of(ts, letter)
		if glyph != null and glyph.drawn == QUAD:
			var on := 0
			while on < part.letters.size() and part.letters[on].glyph.page != glyph.page:
				on += 1
			if on == part.letters.size():
				var made := Letters.new()
				made.glyph = glyph
				part.letters.append(made)
			var nudge: Vector2 = letter["offset"]
			var letters_on: Letters = part.letters[on]
			letters_on.places.append(glyph.rect.position + nudge + Vector2(pen, 0.0))
			letters_on.sizes.append(glyph.rect.size)
			letters_on.regions.append(glyph.region)
			part.count += 1
		pen += advance
		part.to = pen
	if not apart:
		var kept := []
		var last: Part = null
		for each: Part in parts:
			if each.letters.is_empty():
				continue
			if each.letters.size() == 1:
				each.page = each.letters[0].glyph.page
				if last != null and last.page == each.page:
					# The text server draws nothing for the space between them
					last.to = each.to
					last.reach = Vector2i(mini(last.reach.x, each.reach.x), maxi(last.reach.y, each.reach.y))
					last.count += each.count
					continue
			kept.append(each)
			last = each
		parts = kept
	if word.parts.size() >= MOST_SIZES:
		word.parts.clear()
	word.parts[key] = parts
	return parts

## Cuts a stretch whose letters are on different pages where the page changes. For writing that goes from left to right and
## whose letters keep their shape. Gives the character that the last piece starts with, or -1 if it cannot be cut so.
func _cut_by_page(line: int, start: Vector2, whole: String, shifting: bool, reach: Vector2i, face: MsdfFont.Face, look: Look,
		span: Vector2) -> int:
	var ts := TextServerManager.get_primary_interface()
	var rid := _para.get_line_rid(line)
	var from := reach.x
	var number := MsdfFont.Face.NOWHERE
	for i in range(reach.x, reach.y):
		var code := whole.unicode_at(i)
		var here := face.page_of(code)
		if here < 0 or here == number or (shifting and _is_mark(code)):
			continue
		if number >= 0:
			var part := Vector2(span.x, _where(ts, rid, from, i).y)
			# Syllables and Chinese characters are never drawn as one letter with the next
			if (shifting and _is_mark(whole.unicode_at(i - 1))) or (code < 0x3000 and _splits_a_letter(ts, rid, i, part.y)):
				return -1
			_add_piece(line, start, look, face.page(number), part, i - from)
			span.x = part.y
			from = i
		number = here
	if number >= 0:
		_add_piece(line, start, look, face.page(number), span, reach.y - from)
	return from

## Takes a page up that nothing of the text has come from so far.
func _open_page(page: MsdfFont.Page) -> void:
	page.number = _pages.size()
	_pages.append(page)

func _add_piece(line: int, start: Vector2, look: Look, page: MsdfFont.Page, span: Vector2, letters: int) -> void:
	if page.count == 0:
		_open_page(page)
	page.count += letters
	if _piece_count == _piece_lines.size():
		_grow_pieces()
	_piece_lines[_piece_count] = line
	_piece_starts[_piece_count] = start
	_piece_spans[_piece_count] = Vector2(span.x - 0.05, span.y + 0.05) if span.y >= 0.0 else span
	_piece_looks[_piece_count] = look
	_piece_pages[_piece_count] = page.number
	_piece_count += 1

func _add_letters(letters: Letters, look: Look, at: Vector2) -> void:
	var page := letters.glyph.page
	if page.count == 0:
		_open_page(page)
	page.count += letters.places.size()
	if _piece_count == _piece_lines.size():
		_grow_pieces()
	_piece_lines[_piece_count] = LETTERS + _letters_count
	_piece_starts[_piece_count] = at
	_piece_looks[_piece_count] = look
	_piece_pages[_piece_count] = page.number
	_piece_count += 1
	if _letters_count == _letters.size():
		_letters.append(letters)
	else:
		_letters[_letters_count] = letters
	_letters_count += 1

func _grow_pieces() -> void:
	var room := maxi(_piece_count * 2, 4)
	_piece_lines.resize(room)
	_piece_starts.resize(room)
	_piece_spans.resize(room)
	_piece_looks.resize(room)
	_piece_pages.resize(room)

## Makes a piece of one stretch a line of its own, so that nothing of the letters next to it is drawn with it.
func _set_apart(piece: int, reach: Vector2i) -> bool:
	# It was, for the letters on its other side
	if _piece_spans[piece].y < 0.0:
		return true
	var ts := TextServerManager.get_primary_interface()
	var line := _para.get_line_rid(_piece_lines[piece])
	var rid := ts.shaped_text_substr(line, reach.x, reach.y - reach.x)
	if not rid.is_valid():
		return false
	_own_lines.append(rid)
	# On its own, a stretch with a space or a bracket at its end may be put in another order
	for i: int in [reach.x, reach.y - 1]:
		if absf(_where(ts, rid, i, i + 1).x + _piece_spans[piece].x + 0.05 - _where(ts, line, i, i + 1).x) > 0.05:
			return false
	_piece_lines[piece] = -_own_lines.size()
	_piece_starts[piece].x += _piece_spans[piece].x + 0.05
	_piece_spans[piece] = Vector2(-1.0, -1.0)
	return true

func _clear_pieces() -> void:
	_pages.clear()
	if _piece_count == 0:
		# The last text had none either, so they are given back
		_piece_lines.clear()
		_piece_starts.clear()
		_piece_spans.clear()
		_piece_looks.clear()
		_piece_pages.clear()
		_letters.clear()
	_piece_count = 0
	_letters_count = 0
	_free_own_lines()

func _free_own_lines() -> void:
	if not _own_lines.is_empty():
		var ts := TextServerManager.get_primary_interface()
		for rid in _own_lines:
			ts.free_rid(rid)
		_own_lines.clear()

## From where to where along its line the characters from [param from] up to [param to] lie. Nowhere is (0, 0).
static func _where(ts: TextServer, rid: RID, from: int, to: int) -> Vector2:
	var spans := ts.shaped_text_get_selection(rid, from, to)
	if spans.is_empty():
		return Vector2.ZERO
	var span := spans[0]
	for i in range(1, spans.size()):
		span = Vector2(minf(span.x, spans[i].x), maxf(span.y, spans[i].y))
	return span

## Whether a cut at [param x] before the character [param at] goes through a letter, as it can through a ligature.
static func _splits_a_letter(ts: TextServer, rid: RID, at: int, x: float) -> bool:
	var edge := ts.shaped_text_get_grapheme_bounds(rid, at)
	return x > edge.x + 0.02 and x < edge.y - 0.02

## Whether a stretch of a line starts, or ends, with a letter that takes no room.
func _hangs(ts: TextServer, rid: RID, run: int, reach: Vector2i, whole: String, face: MsdfFont.Face, letters: Array,
		left: bool) -> bool:
	# Most start and end with letters that no accent and no change of shape comes into
	if _is_simple(whole.unicode_at(reach.x)) and _is_simple(whole.unicode_at(reach.y - 1)) \
			and (reach.y - reach.x == 1 or not _is_mark(whole.unicode_at(reach.x + 1))):
		return false
	var code := whole.unicode_at(reach.x)
	if _changes_shape(code) and _changes_shape(whole.unicode_at(reach.y - 1)):
		# All of it is one writing, whose accents stay on its letters
		var whole_word := _word_at(ts, rid, run, reach, whole, face, letters, false)
		return whole_word.hangs_left if left else whole_word.hangs_right
	# The letter at that end: its first character, and whether there is an accent on it
	var at := reach.x
	var marked := false
	if left != (ts.shaped_get_run_direction(rid, run) == TextServer.DIRECTION_RTL):
		while at < reach.y - 1 and _is_unseen(whole.unicode_at(at)):
			at += 1
		marked = _is_mark(whole.unicode_at(at)) or (at + 1 < reach.y and _is_mark(whole.unicode_at(at + 1)))
	else:
		at = reach.y - 1
		while at > reach.x and _is_unseen(whole.unicode_at(at)):
			at -= 1
		while at > reach.x and _is_mark(whole.unicode_at(at)):
			marked = true
			at -= 1
		marked = marked or _is_mark(whole.unicode_at(at))
	code = whole.unicode_at(at)
	if not marked and not _changes_shape(code):
		return false
	# An accent on a sign, such as "!", may go before or after it: signs follow the writing around them
	var word := _word_at(ts, rid, run, reach, whole, face, letters, not _is_letter(code))
	return word.hangs_left if left else word.hangs_right

## What is known of a stretch of a line, or of a hole between them, for which [param run] is negative. With [param fresh] it is
## read off its letters again.
func _word_at(ts: TextServer, rid: RID, run: int, reach: Vector2i, whole: String, face: MsdfFont.Face, letters: Array,
		fresh: bool) -> MsdfFont.Word:
	# Letters take their shape from those next to them too, up to the next space
	var from := reach.x
	if whole.unicode_at(from) > 0x20:
		while from > 0 and reach.x - from < 8 and whole.unicode_at(from - 1) > 0x20:
			from -= 1
	var to := reach.y
	if whole.unicode_at(to - 1) > 0x20:
		while to < whole.length() and to - reach.y < 8 and whole.unicode_at(to) > 0x20:
			to += 1
	# Which part of that it is, and how it is written
	var kind := 3 if run < 0 else ts.shaped_get_run_direction(rid, run)
	var key := whole.substr(from, to - from) + String.chr(0x100 + (reach.x - from) * 64 + (to - reach.y) * 4 + kind) + language
	var word := face.known_word(key) if not fresh else null
	if word == null:
		if letters.is_empty():
			letters.append_array(ts.shaped_text_get_glyphs(rid))
		var ends := _letters_of(ts, rid, run, reach, letters)
		word = face.learn_word(key, letters, ends.x, ends.y, run < 0)
	return word

## The first and the last letter of a stretch of a line, or of a hole between them, among those of the line.
static func _letters_of(ts: TextServer, rid: RID, run: int, reach: Vector2i, letters: Array) -> Vector2i:
	if run >= 0:
		var ends := ts.shaped_get_run_glyph_range(rid, run)
		# With the accents of the last
		return Vector2i(ends.x, ends.y + maxi(letters[ends.y]["count"], 1) - 1)
	var first := 0
	while first < letters.size() - 1 and (letters[first]["start"] < reach.x or letters[first]["start"] >= reach.y):
		first += 1
	var last := first
	while last < letters.size() - 1 and letters[last + 1]["start"] >= reach.x and letters[last + 1]["start"] < reach.y:
		last += 1
	return Vector2i(first, last)

## Whether a text has accents and the like, which become one letter with what is before them, or writing whose letters change
## their shape, at all. Most have not.
static func _is_shifting(whole: String) -> bool:
	# ASCII takes one byte a letter
	if whole.to_utf8_buffer().size() == whole.length():
		return false
	if _shift == null:
		_shift = RegEx.create_from_string("[\\p{M}\\x{200C}\\x{200D}\\x{E33}\\x{EB3}\\x{1F1E6}-\\x{1F1FF}\\x{1F3FB}-\\x{1F3FF}%s]" % SHAPED)
	return _shift.search(whole) != null

## A character that is written on the one before it.
static func _is_mark(code: int) -> bool:
	if code < 0x300 or (code >= 0x3400 and code < 0xD800):
		return false
	if not _marks.has(code):
		if _mark == null:
			_mark = RegEx.create_from_string("\\p{M}")
		_marks[code] = _mark.search(String.chr(code)) != null
	return _marks[code]

## A Latin letter, a digit, a sign or a space, with nothing in it that depends on what is next to it.
static func _is_simple(code: int) -> bool:
	return code >= 0x20 and code < 0x300 and code != 0xAD

## A character that draws nothing and takes no room.
static func _is_unseen(code: int) -> bool:
	return code < 0x20 or code == 0xAD or (code >= 0x200B and code < 0x2070 and (code < 0x2010 or code >= 0x2060 \
			or (code >= 0x2028 and code < 0x202F))) or code == 0xFEFF

## A letter, which belongs to one writing, rather than a digit or a sign.
static func _is_letter(code: int) -> bool:
	return (code >= 0x41 and code <= 0x5A) or (code >= 0x61 and code <= 0x7A) or (code >= 0xC0 \
			and TextServerManager.get_primary_interface().is_valid_letter(code))

## A character of SHAPED.
static func _changes_shape(code: int) -> bool:
	return code >= 0x590 and (code < 0xE00 or (code >= 0xF00 and code < 0x1200) or (code >= 0x1700 and code < 0x1D00) \
			or (code >= 0xFB1D and code < 0xFE00) or (code >= 0xFE70 and code < 0xFEFF))

## Places the pictures in every line.
func _place_sprites(objects: Dictionary, loose: Bucket) -> void:
	var ts := TextServerManager.get_primary_interface()
	for line in _line_starts.size():
		for key: Variant in _para.get_line_objects(line):
			if objects.has(key):
				# The object's rect in the line: x from the start of the line, y from its baseline
				_place_sprite(loose, ts.shaped_text_get_object_rect(_para.get_line_rid(line), key), objects[key],
						_line_starts[line])

## What the text server says of one letter at one size. A baked letter stays where it is in its atlas, so this is asked once
## and kept on the MsdfFont.
class Glyph:
	## QUAD, SPACE (nothing to draw, but an underline goes under it) or NOTHING
	var drawn: int
	## Where the letter lies about the pen position on the baseline
	var rect: Rect2
	var texture: RID
	## Where it is in its atlas, in texels, and the size of the atlas
	var region: Rect2
	var atlas: Vector2
	## How far a step of the quad's code moves the region: twice the width of the atlas, as the code rides in the whole
	## part of the atlas coordinate (see _code)
	var lift: float
	var is_msdf: bool
	var page: MsdfFont.Page
	## The picture of a letter at its own size starts on a whole pixel, the one that it reaches when bias is added to its x.
	var snaps := false
	var bias := 0.0

const QUAD := 0
const SPACE := 1
const NOTHING := 2

func _ask_glyph(ts: TextServer, font_rid: RID, size_key: Vector2i, index: int) -> Glyph:
	var glyph := Glyph.new()
	var extent: Vector2 = ts.font_get_glyph_size(font_rid, size_key, index)
	if extent.x <= 0.0 or extent.y <= 0.0:
		glyph.drawn = SPACE
		return glyph
	# Asking for the texture is also what uploads a page that a new letter was just baked into
	glyph.texture = ts.font_get_glyph_texture_rid(font_rid, size_key, index)
	glyph.atlas = ts.font_get_glyph_texture_size(font_rid, size_key, index)
	if glyph.atlas.x <= 0.0 or glyph.atlas.y <= 0.0 or not glyph.texture.is_valid():
		glyph.drawn = NOTHING
		return glyph
	glyph.rect = Rect2(ts.font_get_glyph_offset(font_rid, size_key, index), extent)
	glyph.region = ts.font_get_glyph_uv_rect(font_rid, size_key, index)
	glyph.lift = 2.0 * glyph.atlas.x
	var face := font._face_of(font_rid)
	glyph.is_msdf = face.is_msdf
	var number := ts.font_get_glyph_texture_idx(font_rid, size_key, index)
	glyph.page = face.page(number) if face.is_msdf or face.is_bitmap else face.page_at_size(number, size_key.x)
	if not face.is_msdf and ts.font_get_fixed_size(font_rid) > 0 and is_equal_approx(ts.font_get_scale(font_rid, size_key.x), 1.0):
		glyph.snaps = true
		glyph.bias = _bias_of(ts, font_rid, size_key.x)
	glyph.drawn = QUAD
	return glyph

## What the text server adds to where a picture of a letter starts, before it takes the whole pixel.
static func _bias_of(ts: TextServer, font_rid: RID, px: int) -> float:
	var fixed := ts.font_get_fixed_size(font_rid)
	if fixed > 0:
		px = fixed
	var way := ts.font_get_subpixel_positioning(font_rid)
	if way == TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER or (way == TextServer.SUBPIXEL_POSITIONING_AUTO \
			and px <= TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER_MAX_SIZE):
		return 0.125
	if way == TextServer.SUBPIXEL_POSITIONING_ONE_HALF or (way == TextServer.SUBPIXEL_POSITIONING_AUTO \
			and px <= TextServer.SUBPIXEL_POSITIONING_ONE_HALF_MAX_SIZE):
		return 0.25
	return 0.0

## A letter on [param page], or without one the "0" of the font, for the atlas it is in: the texture exists only once a letter
## has been baked. null when there is none.
func _any_letter(base_font: Font, page: MsdfFont.Page) -> Glyph:
	var ts := TextServerManager.get_primary_interface()
	var px := maxi(int(roundf(font_size)), 1)
	var rid: RID
	var index := 0
	if page != null and page.letter != 0:
		rid = page.rid
		index = page.letter
	else:
		var rids := base_font.get_rids()
		if rids.is_empty():
			return null
		rid = rids[0]
		if ts.font_has_char(rid, "0".unicode_at(0)):
			index = ts.font_get_glyph_index(rid, px, "0".unicode_at(0), 0)
	if index == 0:
		return null
	var known: Dictionary = font._glyphs.get_or_add(rid, {})
	var key := (px << 32) | index
	if not known.has(key):
		known[key] = _ask_glyph(ts, rid, Vector2i(px, 0), index)
	return known[key]

## The lean of italic letters by [param slant] about the line at [param about], under its number in _leans.
func _lean_id(slant: float, about: float) -> int:
	var key := Vector2(slant, about)
	var id: int = _lean_ids.get(key, 0)
	if id == 0:
		id = _leans.size()
		_leans.append(Transform2D(Vector2(1.0, 0.0), Vector2(-slant, 1.0), Vector2(slant * about, 0.0)))
		_lean_ids[key] = id
	return id

## How a run of text looks, worked out once for the run rather than once for each of its letters.
class Look:
	## The colour of the letters, and that of their shadow, faded as they are.
	var face: Color
	var shadow: Color
	## What a distance field letter of this run is, as it rides in the atlas coordinate (see _code).
	var code: float
	var bold: bool
	var slant: float
	## One or the other, so the text server draws it under a transform.
	var moved: bool
	var size: float
	var underline: bool
	var strike: bool
	var link: String
	## Underlined, struck through or a link, so each letter has more to draw than itself.
	var decorated: bool

## The quads that sample one atlas, with the shadows apart, because every shadow goes under every letter. Each quad has the
## number of its lean, 0 for none.
class Bucket:
	var texture: RID
	var atlas: Vector2
	var rects: Array[Rect2] = []
	var regions: Array[Rect2] = []
	var tints := PackedColorArray()
	var leans := PackedInt32Array()
	var shadow_rects: Array[Rect2] = []
	var shadow_regions: Array[Rect2] = []
	var shadow_tints := PackedColorArray()
	var shadow_leans := PackedInt32Array()
	## A letter is leaned, so the runs of this bucket split where the lean changes. The shadows of letters lean with them.
	var leaned := false

# Buckets are lent to one build at a time and come back empty, so a build makes none
static var _spare_buckets: Array[Bucket] = []

static func _take_bucket(texture: RID, atlas: Vector2) -> Bucket:
	var bucket: Bucket = _spare_buckets.pop_back() if not _spare_buckets.is_empty() else Bucket.new()
	bucket.texture = texture
	bucket.atlas = atlas
	return bucket

static func _give_back(bucket: Bucket) -> void:
	bucket.rects.clear()
	bucket.regions.clear()
	bucket.tints.clear()
	bucket.leans.clear()
	bucket.shadow_rects.clear()
	bucket.shadow_regions.clear()
	bucket.shadow_tints.clear()
	bucket.shadow_leans.clear()
	bucket.leaned = false
	_spare_buckets.append(bucket)

func _look_of(style: Dictionary) -> Look:
	var look := Look.new()
	var face: Color = style.get("color", color)
	face.a *= style.get("alpha", 1.0)
	look.face = face
	look.shadow = Color(shadow_color.r, shadow_color.g, shadow_color.b, shadow_color.a * face.a)
	look.bold = style.get("bold", false)
	look.code = _code(KIND_GLYPH, 1.0 if look.bold else 0.0)
	look.slant = ITALIC_SLANT if style.get("italic", false) else 0.0
	look.moved = look.bold or look.slant != 0.0
	look.size = style.get("size", font_size)
	look.underline = style.get("underline", false)
	look.strike = style.get("strike", false)
	look.link = style.get("link", "")
	look.decorated = look.underline or look.strike or not look.link.is_empty()
	return look

## Underline, strikethrough and the rectangle a link takes, under one letter or a row of them. These sample no atlas, and
## their regions are in 0..1 until _order gives them one.
func _decorate(loose: Bucket, look: Look, pen: float, baseline: float, advance: float) -> void:
	var thickness := maxf(look.size * 0.06, 1.0)
	var solid := Rect2(2.0 * _code(KIND_SOLID, 0.0), 0.0, 1.0, 1.0)
	if look.underline:
		loose.rects.append(Rect2(pen, baseline + look.size * 0.12, advance, thickness))
		loose.regions.append(solid)
		loose.tints.append(look.face)
	if look.strike:
		loose.rects.append(Rect2(pen, baseline - look.size * 0.26, advance, thickness))
		loose.regions.append(solid)
		loose.tints.append(look.face)
	if not look.link.is_empty():
		_add_link_rect(look.link, Rect2(pen, baseline - look.size * 0.8, advance, look.size * 1.1))

func _add_link_rect(id: String, rect: Rect2) -> void:
	_link_rects.get_or_add(id, []).append(rect)

func _place_sprite(loose: Bucket, rect: Rect2, info: Dictionary, origin: Vector2) -> void:
	if sprites == null or sprites.texture == null:
		return
	var sheet := sprites.texture.get_size()
	if sheet.x <= 0.0 or sheet.y <= 0.0:
		return
	var region: Rect2 = info["region"]
	var style: Dictionary = info["style"]
	var face := Color.WHITE
	if info["tint"]:
		face = style.get("color", color)
		face.a *= style.get("alpha", 1.0)
	else:
		face.a = style.get("alpha", 1.0)
	loose.rects.append(Rect2(rect.position + origin, rect.size))
	loose.regions.append(Rect2(region.position.x / sheet.x + 2.0 * _code(KIND_SPRITE, 0.0), region.position.y / sheet.y,
			region.size.x / sheet.x, region.size.y / sheet.y))
	loose.tints.append(face)
	var link: String = style.get("link", "")
	if not link.is_empty():
		_add_link_rect(link, Rect2(rect.position + origin, rect.size))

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
		var joined := _join_hangul(body)
		if body.is_empty():
			continue
		# and after the last syllable, when the next run is text that starts with one
		if _is_hangul(body.unicode_at(body.length() - 1)) and i + 1 < runs.size():
			var next: Dictionary = runs[i + 1]
			var next_text: String = next.get("text", "")
			if next["kind"] != Tags.KIND_SPRITE and not next_text.is_empty() and _is_hangul(next_text.unicode_at(0)):
				joined += WORD_JOINER
		run["text"] = joined

## The text with a word joiner between each pair of syllables in it.
static func _join_hangul(body: String) -> String:
	# ASCII, which most text is, takes one byte a letter and has no Hangul
	if body.to_utf8_buffer().size() == body.length():
		return body
	if _hangul_pair == null:
		_hangul_pair = RegEx.create_from_string("(%s)(?=%s)" % [HANGUL, HANGUL])
	return _hangul_pair.sub(body, "$1" + WORD_JOINER, true)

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

## What a quad is, as it rides in the atlas coordinate: the kind, and 5 more for a bold letter. A shadow is a letter whose
## colour has a negative alpha.
static func _code(kind: float, bold: float) -> float:
	return kind + 5.0 * bold

## Puts the page with the most letters first. Its shadows are the last ones, so that they and its letters are one batch; the
## page of a bitmap font has none, and goes first only in a text without a shadow.
func _sort_pages() -> void:
	var first := 0
	var most := 0
	for i in _pages.size():
		var page := _pages[i]
		if page.count > most and not (page.is_bitmap and shadow_color.a > 0.0):
			most = page.count
			first = i
		page.count = 0
	_first_page = first
	if first > 0:
		_pages.push_front(_pages.pop_at(first))

## Puts the quads in the order they are drawn. All shadows go under all letters, and quads that share an atlas go together,
## because a change of atlas starts a new draw call. Underlines and pictures sample nothing from the atlas, so they take the
## one most letters use and go with them. In a text of nothing else they take the atlas of its font, so it still shares a
## draw call with other texts in that font.
func _order(loose: Bucket, base_font: Font) -> void:
	var fill: Bucket = _pages[0].bucket if not _pages.is_empty() else null
	var fill_texture := RID()
	var atlas := Vector2.ONE
	if fill != null:
		fill_texture = fill.texture
		atlas = fill.atlas
	elif not loose.rects.is_empty():
		var letter := _any_letter(base_font, _pages[0] if not _pages.is_empty() else null)
		if letter != null and letter.drawn == QUAD:
			fill_texture = letter.texture
			atlas = letter.atlas
			if not letter.is_msdf and not fill_texture in _bitmap_atlases:
				_bitmap_atlases.append(fill_texture)
	# The regions of underlines and pictures, in 0..1 so far, become texels of the atlas they go with
	if fill_texture.is_valid():
		for i in loose.regions.size():
			var region := loose.regions[i]
			loose.regions[i] = Rect2(region.position * atlas, region.size * atlas)
	_first_run = 0
	if not _placing:
		_add_run(loose.rects, loose.regions, loose.tints, loose.leans, false, fill_texture)
		return
	for i in range(_pages.size() - 1, -1, -1):
		var bucket: Bucket = _pages[i].bucket
		if bucket != null:
			_add_run(bucket.shadow_rects, bucket.shadow_regions, bucket.shadow_tints, bucket.shadow_leans, bucket.leaned,
					bucket.texture)
		_end_slot()
	for page in _pages:
		var bucket: Bucket = page.bucket
		if bucket != null:
			_add_run(bucket.rects, bucket.regions, bucket.tints, bucket.leans, bucket.leaned, bucket.texture)
			page.bucket = null
			_give_back(bucket)
		if _run_slots.size() == _pages.size():
			_add_run(loose.rects, loose.regions, loose.tints, loose.leans, false, fill_texture)
		_end_slot()

func _end_slot() -> void:
	_first_run = _run_ends.size()
	_run_slots.append(_first_run)

## Adds quads that draw from one atlas to what _draw hands the rendering server, in runs that split where the lean changes.
func _add_run(rects: Array[Rect2], regions: Array[Rect2], tints: PackedColorArray, leans: PackedInt32Array, leaned: bool,
		texture: RID) -> void:
	if rects.is_empty():
		return
	var from := _rects.size()
	_rects.append_array(rects)
	_regions.append_array(regions)
	_tints.append_array(tints)
	if not leaned:
		_extend_run(_rects.size(), texture, 0)
		return
	var lean := leans[0]
	for i in range(1, leans.size()):
		if leans[i] != lean:
			_extend_run(from + i, texture, lean)
			lean = leans[i]
	_extend_run(_rects.size(), texture, lean)

## Ends the last run at [param end] when it has this atlas and lean, or starts a new one.
func _extend_run(end: int, texture: RID, lean: int) -> void:
	var last := _run_ends.size() - 1
	if last >= _first_run and _run_textures[last] == texture and _run_leans[last] == lean:
		_run_ends[last] = end
	else:
		_run_ends.append(end)
		_run_textures.append(texture)
		_run_leans.append(lean)
