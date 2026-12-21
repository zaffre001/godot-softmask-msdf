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
## What [MsdfText] has learnt of each font file that letters came from, the source and the fallbacks, by its RID.
var _faces: Dictionary = {}
var _source_face: Face = null
## The distance range of the source font as the text server has it, or 0 when it is not a distance field.
var _server_range := -1

func _invalidate() -> void:
	_built = null
	_glyphs = {}
	_faces = {}
	_source_face = null
	_server_range = -1
	emit_changed()

## One page of the atlas of a font file.
class Page:
	var rid: RID
	## A letter that is on it, by its number in the font. The texture is asked for by letter.
	var letter := 0
	## How many characters of the text that is being laid out are on it.
	var count := 0

## What is known of a word in writing whose letters change their shape next to others, and so is read off its letters.
class Word:
	## The number of the page that they are all on, or as Face has it.
	var page := Face.NOWHERE
	## The word starts, or ends, on the line with a letter that takes no room, such as an accent or the dots that some fonts
	## keep apart from the letters under them.
	var hangs_left := false
	var hangs_right := false

## A font file that letters are drawn from. A baked letter stays where it is, so what is learnt here holds until the font is
## set up again.
class Face:
	## In place of the number of a page: the character draws nothing; the font lacks it; its letters are on several pages.
	const NOWHERE := -1
	const MISSING := -2
	const SEVERAL := -3
	const UNKNOWN := -4
	const MOST_WORDS := 1024

	var rid: RID
	var size: int
	## Its letters are distance fields. A bitmap font's are pictures, which the shader has to be told of letter by letter.
	var is_msdf: bool
	var pages: Array[Page] = []
	## The number of the page each character is on, by its code. The first ones that are on the first page or draw nothing
	## are in _common too, which strips most texts of everything known in one call.
	var _page_of: Dictionary = {}
	var _common := ""
	var _words: Dictionary = {}
	## One of the characters looked up so far becomes one letter with those next to it, or changes its shape there.
	var has_shifting := false

	func page(number: int) -> Page:
		while pages.size() <= number:
			var made := Page.new()
			made.rid = rid
			pages.append(made)
		return pages[number]

	func page_of(code: int) -> int:
		var number: int = _page_of.get(code, UNKNOWN)
		if number == UNKNOWN:
			number = _ask_page(code)
			_page_of[code] = number
			has_shifting = has_shifting or MsdfText._is_shifting(String.chr(code))
			if (number == 0 or number == NOWHERE) and _common.length() < 128:
				_common += String.chr(code)
		return number

	func _ask_page(code: int) -> int:
		# These move or join letters and draw nothing, whether the font has them or not
		if code == 0x0A or code == 0x0D or code == 0x09 or code == 0x2060:
			return NOWHERE
		var index := TextServerManager.get_primary_interface().font_get_glyph_index(rid, size, code, 0)
		return _page_of_letter(index) if index != 0 else MISSING

	func _page_of_letter(index: int) -> int:
		# Asking for the page bakes the letter. A space is on none, -1
		var number := TextServerManager.get_primary_interface().font_get_glyph_texture_idx(rid, Vector2i(size, 0), index)
		if number >= 0 and page(number).letter == 0:
			page(number).letter = index
		return number

	## Whether the font has every character of [param text] on the first page of its atlas.
	func holds_on_first_page(text: String) -> bool:
		var rest := text.lstrip(_common)
		for i in rest.length():
			var number := page_of(rest.unicode_at(i))
			if number != 0 and number != NOWHERE:
				return false
		return true

	## The number of the page that all letters of [param text] are on, of those that the font has.
	func page_of_text(text: String) -> int:
		if text.lstrip(_common).is_empty():
			return 0
		var number := NOWHERE
		for i in text.length():
			var here := page_of(text.unicode_at(i))
			if here >= 0 and here != number:
				if number >= 0:
					return SEVERAL
				number = here
		return number

	## What is known of [param text], a stretch of the line [param line] that is in this font, its letters from [param reach].x
	## to [param reach].y with the accents of the last. [param letters] keeps those of the line, once they had to be fetched.
	## With [param fresh] they are read again.
	func word(text: String, line: RID, reach: Vector2i, letters: Array, fresh: bool) -> Word:
		var known: Word = _words.get(text)
		if known != null and not fresh:
			return known
		known = Word.new()
		if letters.is_empty():
			letters.append_array(TextServerManager.get_primary_interface().shaped_text_get_glyphs(line))
		var first := reach.x
		var last := reach.y
		last += maxi(letters[last]["count"], 1) - 1
		for i in range(first, last + 1):
			var here := _page_of_letter(letters[i]["index"])
			if here >= 0:
				known.page = here if known.page == NOWHERE or known.page == here else SEVERAL
		known.hangs_left = letters[first]["advance"] < 0.05
		known.hangs_right = letters[last]["advance"] < 0.05
		if _words.size() >= MOST_WORDS:
			_words.clear()
		_words[text] = known
		return known

func _face_of(rid: RID) -> Face:
	var face: Face = _faces.get(rid)
	if face == null:
		face = Face.new()
		face.rid = rid
		face.size = msdf_size
		face.is_msdf = TextServerManager.get_primary_interface().font_is_multichannel_signed_distance_field(rid)
		_faces[rid] = face
	return face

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
	if _source_face == null:
		_source_face = _face_of(_source_rid())
	return _source_face.holds_on_first_page(text)

## Whether any character that a text had of the source font so far depends on those next to it. Saves looking through a text.
func _has_shifting() -> bool:
	return _source_face != null and _source_face.has_shifting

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
