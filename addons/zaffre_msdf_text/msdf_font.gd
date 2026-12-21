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
## Fonts to take characters from that [member source] does not have. They are set up the same way.
@export var fallbacks: Array[Font] = []:
	set(value):
		fallbacks = value
		_invalidate()

var _built: Font = null

func _invalidate() -> void:
	_built = null
	emit_changed()

## The font to hand to [TextParagraph], set up as a distance field. Built once and kept.
func get_font() -> Font:
	if _built != null:
		return _built
	if source == null:
		return null
	_built = _configure(source)
	if _built == null:
		return null
	var list: Array[Font] = []
	for fallback in fallbacks:
		var ready := _configure(fallback)
		if ready != null:
			list.append(ready)
	_built.fallbacks = list
	return _built

func _configure(original: Font) -> Font:
	if original == null:
		return null
	var copy: Font = original.duplicate(true)
	if copy is FontFile:
		var file := copy as FontFile
		file.multichannel_signed_distance_field = true
		file.msdf_size = msdf_size
		file.msdf_pixel_range = pixel_range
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
