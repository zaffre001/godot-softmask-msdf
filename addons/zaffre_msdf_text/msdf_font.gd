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
	## It holds pictures of letters rather than distance fields.
	var is_bitmap := false
	## How many characters of the text that is being laid out are on it.
	var count := 0
	## The letters of that text that MsdfText places itself, if there are any.
	var bucket: RefCounted = null
	## Which of the pages of that text it is, counted as they come up.
	var number := 0

## What is known of a word in writing whose letters change their shape next to others, and so is read off its letters.
class Word:
	## The number of the page that they are all on, or as Face has it.
	var page := Face.NOWHERE
	## The word starts, or ends, on the line with a letter that takes no room, such as an accent or the dots that some fonts
	## keep apart from the letters under them.
	var hangs_left := false
	var hangs_right := false
	## How MsdfText draws it where it cannot be drawn in one go, by size.
	var parts: Dictionary = {}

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
	## Its letters are distance fields.
	var is_msdf: bool
	## It is made of pictures of its letters at one size. A font that is neither has Godot make such pictures at each size,
	## and MsdfText places its letters itself.
	var is_bitmap: bool
	var pages: Array[Page] = []
	var _pages_at_size: Dictionary = {}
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
			made.is_bitmap = is_bitmap
			pages.append(made)
		return pages[number]

	## A page of a font that has pages of its own for each size.
	func page_at_size(number: int, px: int) -> Page:
		var key := Vector2i(number, px)
		if not _pages_at_size.has(key):
			var made := Page.new()
			made.is_bitmap = true
			_pages_at_size[key] = made
		return _pages_at_size[key]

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
		var ts := TextServerManager.get_primary_interface()
		# Asked for a letter it lacks, a bitmap font makes an empty one and passes for having it from then on
		if is_bitmap and not ts.font_has_char(rid, code):
			return MISSING
		var index := ts.font_get_glyph_index(rid, size, code, 0)
		return _page_of_letter(index) if index != 0 else MISSING

	func _page_of_letter(index: int) -> int:
		# Asking for the page bakes the letter. A space is on none, -1
		var number := TextServerManager.get_primary_interface().font_get_glyph_texture_idx(rid, Vector2i(size, 0), index)
		if number >= 0 and page(number).letter == 0:
			page(number).letter = index
		return number

	## Whether its atlas has more than one page.
	func has_pages() -> bool:
		return pages.size() > 1 \
				or TextServerManager.get_primary_interface().font_get_texture_count(rid, Vector2i(size, 0)) > 1

	## Whether the font has every character of [param text] on the first page of its atlas. The shapes that letters take next
	## to others are not looked up here, so it says no to such writing once there are more pages.
	func holds_on_first_page(text: String) -> bool:
		var rest := text.lstrip(_common)
		for i in rest.length():
			var number := page_of(rest.unicode_at(i))
			if number != 0 and number != NOWHERE:
				return false
		return not (has_shifting and has_pages() and MsdfText._is_shifting(text))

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

	## What is known of a word, or a longer stretch, under the name [param key], or null.
	func known_word(key: String) -> Word:
		return _words.get(key)

	## Reads a word off the letters of its line, from [param first] to [param last]. With [param mixed] they may be of any font,
	## and are on no page of this one.
	func learn_word(key: String, letters: Array, first: int, last: int, mixed: bool) -> Word:
		var word := Word.new()
		for i in range(first, first if mixed else last + 1):
			var here := _page_of_letter(letters[i]["index"])
			if here >= 0:
				word.page = here if word.page == NOWHERE or word.page == here else SEVERAL
		word.hangs_left = letters[first]["advance"] < 0.05
		word.hangs_right = letters[last]["advance"] < 0.05
		if _words.size() >= MOST_WORDS:
			_words.clear()
		_words[key] = word
		return word

func _face_of(rid: RID) -> Face:
	var face: Face = _faces.get(rid)
	if face == null:
		face = Face.new()
		face.rid = rid
		face.size = msdf_size
		var ts := TextServerManager.get_primary_interface()
		face.is_msdf = ts.font_is_multichannel_signed_distance_field(rid)
		# Next to a bitmap font Godot draws the fonts of the system at one size too, but those are not made of pictures
		face.is_bitmap = not face.is_msdf and ts.font_get_fixed_size(rid) > 0 and rid in get_font().get_rids()
		_faces[rid] = face
	return face

## The distance range the text server draws the letters of [method get_font] with, or 0 when it cannot be left to draw them.
func _drawn_range() -> int:
	if _server_range < 0:
		var face := _face_of(_source_rid())
		_source_face = face
		if face.is_msdf:
			_server_range = TextServerManager.get_primary_interface().font_get_msdf_pixel_range(face.rid)
		else:
			# The letters of a bitmap font have no range, but those of its fallbacks do
			_server_range = pixel_range if face.is_bitmap else 0
	return _server_range

func _source_rid() -> RID:
	var rids := get_font().get_rids() if get_font() != null else ([] as Array[RID])
	return rids[0] if not rids.is_empty() else RID()

## Whether the source font has every character of [param text], on the first page of its atlas. Then the text server can draw
## the text a line at a time in one draw call: nothing is missing, for which it would draw a box, and no other atlas comes
## between the letters.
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
	_configure_faces()
	return _built

## Sets up what only the text server can be told. A font of the system has no properties for the size and the range, and a
## [FontVariation] that changes the letters has an atlas of its own, which is still without its page.
func _configure_faces() -> void:
	var ts := TextServerManager.get_primary_interface()
	var fonts: Array[Font] = [_built]
	fonts.append_array(_built.fallbacks)
	for each in fonts:
		# The rest of its RIDs are those of its fallbacks, and those of a font of the system, which have the same settings
		for rid in each.get_rids():
			if not ts.font_is_multichannel_signed_distance_field(rid):
				continue
			if ts.font_get_msdf_size(rid) != msdf_size:
				ts.font_set_msdf_size(rid, msdf_size)
			if ts.font_get_msdf_pixel_range(rid) != pixel_range:
				ts.font_set_msdf_pixel_range(rid, pixel_range)
	var main := _source_rid()
	var baked_at := Vector2i(msdf_size, 0)
	if atlas_size > 0 and _built is not FontFile and ts.font_is_multichannel_signed_distance_field(main) \
			and ts.font_get_texture_count(main, baked_at) == 0:
		ts.font_set_texture_image(main, baked_at, 0, Image.create_empty(atlas_size, atlas_size, false, Image.FORMAT_RGBA8))

## [param main] is the source font. Only it gets the page of [member atlas_size]: a fallback is there for the odd letter the
## source lacks, and gets Godot's own pages as it needs them.
func _configure(original: Font, main: bool) -> Font:
	if original == null:
		return null
	var copy: Font = original.duplicate(true)
	if copy is FontFile:
		var file := copy as FontFile
		if file.fixed_size > 0 and file.data.is_empty():
			# A bitmap font: there are no outlines to make a distance field of, and Godot would drop its letters
			_blank_space(file)
			copy.fallbacks = []
			return copy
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
	elif copy is FontVariation:
		var variation := copy as FontVariation
		variation.base_font = _configure((original as FontVariation).base_font, main)
	copy.fallbacks = []
	return copy

## Takes the space of a bitmap font off its page, where it is an empty rectangle. Godot draws the space wherever a character
## without a look is, such as those that keep words whole, and between letters of another font each would break the batch.
static func _blank_space(file: FontFile) -> void:
	for size in file.get_size_cache_list(0):
		var extent := file.get_glyph_size(0, size, 0x20)
		if file.has_char(0x20) and minf(extent.x, extent.y) <= 1.0:
			file.set_glyph_texture_idx(0, size, 0x20, -1)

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
