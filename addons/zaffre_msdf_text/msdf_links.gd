@tool
@icon("res://addons/zaffre_msdf_text/icons/msdf_links.svg")
class_name MsdfLinks
extends Control
## Makes the [code]<link=id>[/code] parts of an [MsdfText] clickable.
##
## Put it under an [MsdfText], or set [member text_node]. It covers the text, takes clicks that land on a link and lets the
## rest through, so a text inside a button is still the button.

## Sent with the id of the link that was clicked.
signal clicked(id: String)
## Sent with the id of the link the pointer is over, or "" when it is over none.
signal hovered(id: String)

## The text to read links from. Left empty, the parent is used.
@export var text_node: MsdfText = null

var _hovered := ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS

func _ready() -> void:
	set_process_input(false)
	mouse_filter = Control.MOUSE_FILTER_PASS

func _target() -> MsdfText:
	if text_node != null:
		return text_node
	var parent := get_parent()
	return parent as MsdfText if parent is MsdfText else null

func _point_in_text(point: Vector2) -> Vector2:
	var target := _target()
	if target == null:
		return point
	return target.get_global_transform().affine_inverse() * (get_global_transform() * point)

## The id of the link under a point in the local space of this node, or "" when there is none.
func link_at(point: Vector2) -> String:
	var target := _target()
	if target == null:
		return ""
	return target.link_at(_point_in_text(point))

func _has_point(point: Vector2) -> bool:
	# Only the parts that are a link take the click; the rest goes on to whatever is behind
	return not link_at(point).is_empty()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			var id := link_at(button.position)
			if not id.is_empty():
				clicked.emit(id)
				accept_event()
	elif event is InputEventMouseMotion:
		var id := link_at((event as InputEventMouseMotion).position)
		if id != _hovered:
			_hovered = id
			hovered.emit(id)

func _notification(what: int) -> void:
	# Off a link this node is not under the pointer for Godot, so no motion is sent to tell
	if what == NOTIFICATION_MOUSE_EXIT and not _hovered.is_empty():
		_hovered = ""
		hovered.emit("")
