@tool
class_name MsdfSpriteSheet
extends Resource
## Pictures that can stand in a line of text, all in one texture, so they go in the batch of the text.
##
## Write [code]<sprite=coin>[/code] or [code]<sprite=3>[/code] in the text. With [code]tint=1[/code] a picture takes the colour
## of the text around it instead of its own.

## The texture every picture is cut from.
@export var texture: Texture2D = null:
	set(value):
		texture = value
		emit_changed()
## Name of the picture to the part of [member texture] it is in, in pixels.
@export var regions: Dictionary[String, Rect2] = {}:
	set(value):
		regions = value
		emit_changed()
## How tall a picture is next to the letters. 1 is as tall as a capital letter.
@export_range(0.1, 4.0, 0.01) var scale: float = 1.0:
	set(value):
		scale = maxf(0.01, value)
		emit_changed()
## Where the middle of a picture sits, as a part of the height of a capital letter. 0.5 is halfway up.
@export_range(-1.0, 2.0, 0.01) var middle: float = 0.5:
	set(value):
		middle = value
		emit_changed()

## The names in the order they were added, so that [code]<sprite=3>[/code] finds one by number.
func names() -> PackedStringArray:
	var out := PackedStringArray()
	for key in regions:
		out.append(key)
	return out

## The part of the texture a name or a number stands for, in pixels. An empty rectangle means there is no such picture.
func region_of(id: String) -> Rect2:
	if regions.has(id):
		return regions[id]
	if id.is_valid_int():
		var order := names()
		var at := id.to_int()
		if at >= 0 and at < order.size():
			return regions[order[at]]
	return Rect2()
