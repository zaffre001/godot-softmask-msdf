@tool
class_name MsdfStyleSheet
extends Resource
## Named sets of tags, so that one word in the text carries a whole look: [code]<style=Damage>120</style>[/code].
##
## A style can use other styles. After changing a sheet while texts are shown, call [method MsdfText.refresh_all].

@export var styles: Array[MsdfStyle] = []:
	set(value):
		styles = value
		emit_changed()

## The sheet every [MsdfText] uses when it has none of its own.
static var default_sheet: MsdfStyleSheet = null

func find(style_name: String) -> MsdfStyle:
	for style in styles:
		if style != null and String(style.name) == style_name:
			return style
	return null
