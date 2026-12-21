@tool
@icon("res://addons/zaffre_msdf_text/icons/msdf_font.svg")
class_name MsdfFont
extends Resource
## A font set up to be drawn as a multi-channel distance field, so it stays sharp at any size.
##
## Point it at a ttf or otf and [MsdfText] draws it. Godot bakes the atlas itself, on demand, for the characters that are used,
## so there is no bake step and nothing to bake again when the text changes.
##
## [b]Distance range[/b] is what outlines, shadows and glows have to live in: they reach at most half of it. Godot imports
## a font at 8 texels and [code]msdf_size[/code] 48, which reaches 4 px at 48 px: enough for plain text and narrow for an
## outline, so this starts at 16.

const DEFAULT_MSDF_SIZE := 64
const DEFAULT_PIXEL_RANGE := 16
const DEFAULT_ATLAS_SIZE := 1024

## The ttf or otf to draw. Nothing about this resource is changed; the settings below are put on a copy.
@export var source: Font = null:
	set(value):
		source = value
		_invalidate()
## Size in pixels the distance field is baked at. Larger keeps more of the shape of small, busy letters.
@export_range(16, 256, 1) var msdf_size: int = DEFAULT_MSDF_SIZE:
	set(value):
		msdf_size = clampi(value, 8, 512)
		_invalidate()
## Width of the distance field in texels. Outlines, shadows and glows reach at most half of it.
@export_range(2, 64, 1) var pixel_range: int = DEFAULT_PIXEL_RANGE:
	set(value):
		pixel_range = clampi(value, 2, 128)
		_invalidate()
## Width and height of the one atlas page the letters are baked into, in texels. Godot starts a new page of
## 8 x [member msdf_size] whenever one is full, which at the defaults holds 26 to 38 letters, and texts whose letters lie
## on two pages take turns between them: a draw call at every turn. One page of 1024 holds 125 to 155 letters at the
## defaults, all of ASCII, and 73 at a range of 30; it costs 4 MB in memory and 4 MB on the GPU. 2048 holds four times as
## many for four times the memory. Past the page Godot opens pages of its own as usual. 0 leaves the pages to Godot.
@export_enum("Godot's own:0", "512:512", "1024:1024", "2048:2048", "4096:4096") var atlas_size: int = DEFAULT_ATLAS_SIZE:
	set(value):
		atlas_size = value
		_invalidate()
## Fonts to take characters from that [member source] does not have. They are set up the same way.
@export var fallbacks: Array[Font] = []:
	set(value):
		fallbacks = value
		_invalidate()

var _built: Font = null
## What [MsdfText] has learnt of each letter it drew from this font, so that a new text asks the text server nothing it was
## told before. A baked letter stays where it is in its atlas, so the answers hold until the font is set up again.
var _glyphs: Dictionary = {}
## Whether each character, by its code, has a letter in the source font that lies on the first page of the atlas. The first
## such characters are in _common too, which strips most texts of everything known in one call.
var _on_first_page: Dictionary = {}
var _common := ""
## The distance range of the source font as the text server has it, or 0 when it is not a distance field.
var _server_range := -1

func _invalidate() -> void:
	_built = null
	_glyphs = {}
	_on_first_page = {}
	_common = ""
	_server_range = -1
	emit_changed()

## The distance range the text server draws the letters of [method get_font] with, or 0 when they are not a distance field.
func _drawn_range() -> int:
	if _server_range < 0:
		var ts := TextServerManager.get_primary_interface()
		var rid := _source_rid()
		_server_range = ts.font_get_msdf_pixel_range(rid) if ts.font_is_multichannel_signed_distance_field(rid) else 0
	return _server_range

func _source_rid() -> RID:
	var rids := get_font().get_rids() if get_font() != null else ([] as Array[RID])
	return rids[0] if not rids.is_empty() else RID()

## Whether the source font has every character of [param text], as a distance field on the first page of its atlas. Then the
## text server can draw the text a line at a time in one draw call: nothing is missing, for which it would draw a box, and
## no other atlas comes between the letters.
func _holds_on_first_page(text: String) -> bool:
	if _drawn_range() == 0:
		return false
	var rest := text.lstrip(_common)
	for i in rest.length():
		var code := rest.unicode_at(i)
		if not _on_first_page.has(code):
			var fits := _is_on_first_page(code)
			_on_first_page[code] = fits
			if fits and _common.length() < 128:
				_common += String.chr(code)
		if not _on_first_page[code]:
			return false
	return true

func _is_on_first_page(code: int) -> bool:
	# These move or join letters and draw nothing, whether the font has them or not
	if code == 0x0A or code == 0x0D or code == 0x09 or code == 0x2060:
		return true
	var ts := TextServerManager.get_primary_interface()
	var rid := _source_rid()
	var index := ts.font_get_glyph_index(rid, msdf_size, code, 0)
	# Asking for the page bakes the letter. A space is on none, -1
	return index != 0 and ts.font_get_glyph_texture_idx(rid, Vector2i(msdf_size, 0), index) <= 0

## The font to hand to [TextParagraph], set up as a distance field. Built once and kept.
func get_font() -> Font:
	if _built != null:
		return _built
	if source == null:
		return null
	_built = _configure(source, true)
	if _built == null:
		return null
	var list: Array[Font] = []
	for fallback in fallbacks:
		var ready := _configure(fallback, false)
		if ready != null:
			list.append(ready)
	_built.fallbacks = list
	return _built

## [param main] is the source font. Only it gets the page of [member atlas_size]: a fallback is there for the odd letter the
## source lacks, and gets Godot's own pages as it needs them.
func _configure(original: Font, main: bool) -> Font:
	if original == null:
		return null
	var copy: Font = original.duplicate(true)
	if copy is FontFile:
		var file := copy as FontFile
		file.multichannel_signed_distance_field = true
		file.msdf_size = msdf_size
		file.msdf_pixel_range = pixel_range
		if main and atlas_size > 0 and file.get_texture_count(0, Vector2i(msdf_size, 0)) == 0:
			# An empty page before any letter is baked: Godot packs letters into the pages a font already has before it
			# opens a new one, so they all land here while there is room
			file.set_texture_image(0, Vector2i(msdf_size, 0), 0,
					Image.create_empty(atlas_size, atlas_size, false, Image.FORMAT_RGBA8))
	elif copy is SystemFont:
		var system := copy as SystemFont
		system.multichannel_signed_distance_field = true
	copy.fallbacks = []
	return copy

## How far outlines, shadows and glows can reach at this size, in pixels. Half the distance range.
func reach(font_size: float) -> float:
	return 0.5 * float(pixel_range) * font_size / float(maxi(msdf_size, 1))

## The whole distance range at this size, in pixels.
func distance_range(font_size: float) -> float:
	return float(pixel_range) * font_size / float(maxi(msdf_size, 1))

## The smallest step the edge can take at this size, in pixels: the field is 8 bits deep, so the whole distance range is
## stored in 255 steps. It is [method reach] times 2 / 255 however [member msdf_size] is set, because a wider range buys
## reach and spends edge smoothness on it. Below about 0.1 the edge is smooth; at 0.25 the edge has only a few greys and
## looks stepped. Give big plain text its own font with a narrow range.
func edge_step(font_size: float) -> float:
	return distance_range(font_size) / 255.0

## The narrowest [member pixel_range] that still lets an effect reach this far at this size. Set it and no more: every texel
## of range past what the effects use is edge smoothness given away.
func range_for(reach_px: float, font_size: float) -> int:
	if font_size <= 0.0:
		return pixel_range
	return clampi(int(ceil(2.0 * reach_px * float(msdf_size) / font_size)), 2, 64)
