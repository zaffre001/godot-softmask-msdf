@tool
@icon("res://addons/zaffre_soft_mask/icons/liquid_glass.svg")
class_name LiquidGlass
extends Control
## A glass panel that bends what is behind it at its edges.
##
## It can also blur what shows through and split its colors where it bends. Unlike the Unity version it reads the screen, so it
## bends whatever is behind it and you do not have to point it at a picture.
##
## It copies the screen into the back buffer right before it draws, which is one extra copy per panel. With [member blur] at 0
## only the rectangle the glass reaches for is copied; with a blur the whole viewport is copied, because the blur reads the
## smaller mipmaps of the copy and those are made from the whole buffer. To cut the content of a panel to the same shape, put
## that content under a [SoftMask] with the same radius.

const Slots := preload("res://addons/zaffre_soft_mask/soft_mask_slots.gd")
const SHADER_PATH := "res://addons/zaffre_soft_mask/shaders/liquid_glass.gdshader"

## A radius this large shrinks to half the shorter side: a pill, or a circle.
const PILL := SoftMask.PILL

## How far the red and the blue sample are pulled apart, as a part of the shift. The shader uses the same number.
const DISPERSION_SPREAD := 0.35

@export_group("Shape")
## Corner radius in pixels. [constant PILL] makes a pill or a circle.
@export_range(0.0, 512.0, 0.1, "or_greater") var radius: float = 32.0:
	set(value):
		radius = maxf(0.0, value)
		_mark_dirty()
## Give every corner its own radius.
@export var per_corner: bool = false:
	set(value):
		per_corner = value
		_mark_dirty()
## Radius per corner: x top left, y top right, z bottom right, w bottom left (the order of CSS border-radius).
@export var corner_radii: Vector4 = Vector4(32.0, 32.0, 32.0, 32.0):
	set(value):
		corner_radii = value.max(Vector4.ZERO)
		_mark_dirty()

@export_group("Glass")
## Width of the curved edge in pixels. The glass bends most here.
@export_range(0.0, 256.0, 0.1, "or_greater") var bevel: float = 28.0:
	set(value):
		bevel = maxf(0.0, value)
		_mark_dirty()
## How far the picture behind is shifted at the border, in this node's own pixels, like [member bevel]: a scaled panel bends
## as far for its size. Negative values bend the other way.
@export_range(-256.0, 256.0, 0.1, "or_greater", "or_less") var refraction: float = 40.0:
	set(value):
		refraction = value
		_mark_dirty()
## Blur of what shows through, in mip levels of the screen copy: each step doubles it, and 1 spans about two of this node's own
## pixels, so a scaled panel blurs as much for its size.
@export_range(0.0, 8.0, 0.01) var blur: float = 0.0:
	set(value):
		blur = clampf(value, 0.0, 8.0)
		_mark_dirty()
## How much the colors split where the glass bends.
@export_range(0.0, 1.0, 0.01) var dispersion: float = 0.0:
	set(value):
		dispersion = clampf(value, 0.0, 1.0)
		_mark_dirty()
## Color laid over what shows through. Its alpha is how much of it is used.
@export var tint: Color = Color(1.0, 1.0, 1.0, 0.0):
	set(value):
		tint = value
		_mark_dirty()
## A light edge along the rim, as a part of the bevel.
@export_range(0.0, 2.0, 0.01) var rim: float = 0.35:
	set(value):
		rim = clampf(value, 0.0, 2.0)
		_mark_dirty()

var _copy: BackBufferCopy = null
var _panel: ColorRect = null
var _material: ShaderMaterial = null
# Where the panel was on the canvas and in the window, and the size of the screen, when the copy was last set up
var _seen: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Godot says nothing of a move otherwise, whether of this node or of one above it
	set_notify_transform(true)

func _enter_tree() -> void:
	RenderingServer.frame_pre_draw.connect(_before_draw)

func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_before_draw)

func _ready() -> void:
	_build()
	_sync()

func _build() -> void:
	if _panel != null and is_instance_valid(_panel):
		return
	# The copy has to be taken before the panel is drawn and after everything behind it, other glass too, so it is the first
	# child and the panel the second
	_copy = BackBufferCopy.new()
	add_child(_copy, false, Node.INTERNAL_MODE_FRONT)

	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH)
	_panel = ColorRect.new()
	_panel.color = Color.WHITE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.material = _material
	add_child(_panel, false, Node.INTERNAL_MODE_BACK)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_RESIZED, NOTIFICATION_TRANSFORM_CHANGED:
			_mark_dirty()

## A camera or a canvas layer that moves, or a window that is resized, tells the nodes on it nothing.
func _before_draw() -> void:
	if _panel != null and _seen != [get_global_transform_with_canvas(), get_viewport_transform(),
			get_viewport().get_visible_rect()]:
		_sync_copy()

func _mark_dirty() -> void:
	if is_inside_tree():
		_sync()

func _sync() -> void:
	if _panel == null or not is_instance_valid(_panel):
		return
	_panel.size = size
	_panel.position = Vector2.ZERO
	_sync_copy()
	var limit := minf(size.x, size.y) * 0.5
	var r := corner_radii if per_corner else Vector4(radius, radius, radius, radius)
	_hand_over("rect_size", size)
	_hand_over("corner_radii", Vector4(
			minf(r.z, limit), minf(r.y, limit), minf(r.w, limit), minf(r.x, limit)))
	_hand_over("bevel", bevel)
	_hand_over("refraction", refraction)
	_hand_over("blur", blur)
	_hand_over("dispersion", dispersion)
	_hand_over("tint", tint)
	_hand_over("rim", rim)
	_hand_over("zf_mask_table", Slots.table())

## Sets a value on the glass. A [SoftMask] above this node draws the panel with a copy of the material, which needs it too.
func _hand_over(parameter: StringName, value: Variant) -> void:
	_material.set_shader_parameter(parameter, value)
	if _panel.material != _material and _panel.material is ShaderMaterial:
		(_panel.material as ShaderMaterial).set_shader_parameter(parameter, value)

## Sets up the screen copy: how much of the screen it takes, and the bounds the shader keeps its samples inside.
func _sync_copy() -> void:
	if _copy == null or not is_instance_valid(_copy):
		return
	var view := get_viewport()
	if view == null:
		return
	var screen := view.get_visible_rect()
	var on_screen := get_global_transform_with_canvas()
	_seen = [on_screen, get_viewport_transform(), screen]
	# A blur reads the smaller mipmaps, and those are made from the whole buffer, so a copy of one rectangle would pull in
	# whatever is around it. Only a sharp panel can get away with copying its own rectangle.
	var whole := blur > 0.0
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if whole else BackBufferCopy.COPY_MODE_RECT
	# The copy has to cover everything the refraction reaches for, the color split included, and two pixels of the screen for
	# the filter. The refraction is in the panel's own pixels, so it grows with the panel's scale on the way to the screen.
	# Godot takes the rectangle of the copy in pixels of what it draws to, wherever the node is: past the camera, and past the
	# scale that a stretched window has.
	_copy.rect = _reached(get_viewport_transform() * get_global_transform())
	var bounds := screen if whole else _reached(on_screen).intersection(screen)
	var scale := Vector2(1.0 / maxf(screen.size.x, 1.0), 1.0 / maxf(screen.size.y, 1.0))
	_hand_over("screen_bounds", Vector4(
			bounds.position.x * scale.x, bounds.position.y * scale.y,
			bounds.end.x * scale.x, bounds.end.y * scale.y))

## The rectangle that the glass can read from, through a transform, big enough to hold it however it is rotated or scaled.
func _reached(xform: Transform2D) -> Rect2:
	var reach := absf(refraction) * (1.0 + dispersion * DISPERSION_SPREAD)
	var box := Rect2(xform * Vector2.ZERO, Vector2.ZERO)
	for corner in [Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]:
		box = box.expand(xform * corner)
	return box.grow(reach * maxf(xform.x.length(), xform.y.length()) + 2.0)

## The panel the glass shader draws on. A [SoftMask] above this node finds it and cuts it like anything else.
func get_panel() -> ColorRect:
	return _panel

func _has_point(point: Vector2) -> bool:
	var half := size * 0.5
	var limit := minf(half.x, half.y)
	var r := corner_radii if per_corner else Vector4(radius, radius, radius, radius)
	var packed := Vector4(minf(r.z, limit), minf(r.y, limit), minf(r.w, limit), minf(r.x, limit))
	return SoftMask._box_distance(point - half, half, packed) <= 0.0
