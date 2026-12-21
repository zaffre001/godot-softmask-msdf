@tool
class_name MsdfStyle
extends Resource
## One style in an [MsdfStyleSheet]: the tags [code]<style=Name>[/code] stands for.

## What [code]<style=Name>[/code] is looked up by.
@export var name: StringName = &"":
	set(value):
		name = value
		emit_changed()
## The tags that open the style, such as [code]<b><color=#ffcc33>[/code].
@export var opening: String = "":
	set(value):
		opening = value
		emit_changed()
## The tags that close it. Left empty, the tags that close [member opening] are used.
@export var closing: String = "":
	set(value):
		closing = value
		emit_changed()
