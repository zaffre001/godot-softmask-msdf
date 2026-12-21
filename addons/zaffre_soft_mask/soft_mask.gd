@tool
@icon("res://addons/zaffre_soft_mask/icons/soft_mask.svg")
class_name SoftMask
extends Control
## Cuts every canvas item under this node to a shape with smooth edges.
##
## [b]Shape[/b]: a rounded rectangle (one radius per corner), an ellipse, or none. It is a formula, not a picture, so however
## it is scaled or rotated the edge stays one screen pixel wide. No extra viewport is drawn.[br]
## [b]Edge blur[/b]: fades in over that width, from the border inwards.[br]
## [b]Texture mask[/b]: multiplies the shape by one channel of a picture (an [AtlasTexture] works too). Outside the picture
## nothing is left. With a blur, the picture is blurred once into a small texture, and again only when it changes.[br]
## [b]Invert[/b]: keeps only what is outside the shape (punches a hole).[br]
##
## Masks nest two deep (the innermost two count). Up to 63 masks can be on at once. Items under one mask share one material, so
## they still batch, and moving the mask changes no material.
##
## Canvas items with no material of their own are cut: [Panel], [TextureRect], [ColorRect], [Sprite2D], [MsdfText] and the rest.
## A node with a shader of its own is cut once that shader includes [code]shaders/soft_mask.gdshaderinc[/code].

const Slots := preload("res://addons/zaffre_soft_mask/soft_mask_slots.gd")
const Materials := preload("res://addons/zaffre_soft_mask/soft_mask_materials.gd")

## A radius this large shrinks to half the shorter side: a pill, or a circle.
const PILL := 1e5

## Gaussian standard deviation per unit of texture blur. The mask goes from 10% to 90% over about the blur width.
const SIGMA_PER_BLUR := 0.4
## For a blur smaller than this (standard deviation in texels of the baked picture) the picture is used as it is.
const MIN_SIGMA := 0.35
## The baked picture is sized so that the standard deviation is about this many texels.
const BAKE_SIGMA := 3.0
const MAX_BAKE_SIZE := 1024

enum MaskShape {
	NONE, ## Only the picture cuts.
	RECTANGLE, ## A rounded rectangle.
	ELLIPSE, ## An ellipse in the rectangle of this node.
}

enum MaskChannel { ALPHA, RED, GREEN, BLUE }

@export_group("Shape")
## Shape of the mask. With [constant MaskShape.NONE] only the picture cuts.
@export var shape: MaskShape = MaskShape.RECTANGLE:
	set(value):
		shape = value
		_mark_dirty()
## Corner radius in pixels. Past half the shorter side it becomes a pill or a circle; [constant PILL] always does.
@export_range(0.0, 512.0, 0.1, "or_greater") var radius: float = 24.0:
	set(value):
		radius = maxf(0.0, value)
		_mark_dirty()
## Give every corner its own radius.
@export var per_corner: bool = false:
	set(value):
		per_corner = value
		_mark_dirty()
## Radius per corner: x top left, y top right, z bottom right, w bottom left (the order of CSS border-radius).
@export var corner_radii: Vector4 = Vector4(24.0, 24.0, 24.0, 24.0):
	set(value):
		corner_radii = value.max(Vector4.ZERO)
		_mark_dirty()
## Moves the shape inwards by this much on every side. Negative values make it larger.
@export_range(-128.0, 128.0, 0.1, "or_greater", "or_less") var inset: float = 0.0:
	set(value):
		inset = value
		_mark_dirty()
## Width of the edge blur in pixels. Fades in from the border inwards.
@export_range(0.0, 256.0, 0.1, "or_greater") var edge_blur: float = 0.0:
	set(value):
		edge_blur = maxf(0.0, value)
		_mark_dirty()
## Keeps only what is outside the shape: a hole.
@export var invert: bool = false:
	set(value):
		invert = value
		_mark_dirty()

@export_group("Picture")
## Picture mask, stretched to the rectangle of this node. An [AtlasTexture] is read from its region alone.
@export var texture: Texture2D = null:
	set(value):
		if texture == value:
			return
		texture = value
		_baked_key = ""
		_mark_dirty()
## Which part of the picture fills the rectangle of the mask (0 to 1). Outside the picture nothing is left.
@export var uv_rect: Rect2 = Rect2(0.0, 0.0, 1.0, 1.0):
	set(value):
		uv_rect = value
		_baked_key = ""
		_mark_dirty()
## Channel of the picture to read.
@export var channel: MaskChannel = MaskChannel.ALPHA:
	set(value):
		channel = value
		_baked_key = ""
		_mark_dirty()
## Texture blur in pixels. The edge of the picture is blurred over about this width.
@export_range(0.0, 256.0, 0.1, "or_greater") var texture_blur: float = 0.0:
	set(value):
		texture_blur = maxf(0.0, value)
		_baked_key = ""
		_mark_dirty()

@export_group("Input")
## Parts of this node that are cut away take no clicks. It covers this node itself; see the README on children.
@export var raycast_filter: bool = true

var _slot := -1
var _outer_slot := 0
var _dirty := true
var _refresh_queued := true
var _hooked := false
# What is handed to the shader: the picture, where the mask picture sits in it, what it covers, and the channel to read
var _shown: Texture2D = null
var _region := Rect2(0.0, 0.0, 1.0, 1.0)
var _clamp := Rect2(0.0, 0.0, 1.0, 1.0)
var _channel := Color(0.0, 0.0, 0.0, 1.0)
var _baked: ImageTexture = null
var _baked_key := ""
var _baking := false
# CanvasItem -> the material it had before this mask put one on it
var _assigned: Dictionary = {}
var _watched: Array[Node] = []

## Is it masking now? With too many masks on, one that found no free slot stays off.
var is_masking: bool:
	get: return _slot > 0

## The slot this mask writes to, or -1 when it has none.
var slot: int:
	get: return _slot

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _enter_tree() -> void:
	_slot = Slots.acquire(self)
	if _slot < 0:
		push_warning("SoftMask: more than %d masks are on at once. \"%s\" will not mask." % [Slots.USABLE, name])
	_hook()
	_dirty = true
	_refresh_queued = true

func _exit_tree() -> void:
	_unhook()
	_restore_all()
	Slots.clear_slot(_slot)
	Slots.release(_slot)
	_slot = -1
	Materials.sweep()

func _hook() -> void:
	if _hooked:
		return
	_hooked = true
	RenderingServer.frame_pre_draw.connect(_before_draw)

func _unhook() -> void:
	if not _hooked:
		return
	_hooked = false
	if RenderingServer.frame_pre_draw.is_connected(_before_draw):
		RenderingServer.frame_pre_draw.disconnect(_before_draw)
	for node in _watched:
		if is_instance_valid(node):
			if node.child_entered_tree.is_connected(_on_tree_changed):
				node.child_entered_tree.disconnect(_on_tree_changed)
			if node.child_exiting_tree.is_connected(_on_tree_changed):
				node.child_exiting_tree.disconnect(_on_tree_changed)
	_watched.clear()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_TRANSFORM_CHANGED, NOTIFICATION_RESIZED, NOTIFICATION_VISIBILITY_CHANGED:
			_mark_dirty()
		NOTIFICATION_EDITOR_PRE_SAVE:
			# Materials this mask put on other nodes must not be saved with the scene
			_restore_all()
		NOTIFICATION_EDITOR_POST_SAVE:
			_refresh_queued = true

func _mark_dirty() -> void:
	_dirty = true

func _on_tree_changed(_node: Node) -> void:
	_refresh_queued = true

## Told by a node under this mask that it has changed its own material, so the mask puts its slots on the new one.
func notify_material_changed(_item: CanvasItem) -> void:
	_refresh_queued = true

## Right before the frame is drawn, after layout: writes this mask's fields and puts materials on anything new.
func _before_draw() -> void:
	if _slot < 0 or not is_inside_tree():
		return
	_sync_texture()
	if _refresh_queued:
		_refresh_queued = false
		_refresh_maskables()
	if _dirty:
		_dirty = false
		_write_slot()
	Slots.flush()

func _write_slot() -> void:
	var half := size * 0.5
	var inner := (half - Vector2(inset, inset)).max(Vector2.ZERO)
	var limit := minf(inner.x, inner.y)
	var r := corner_radii if per_corner else Vector4(radius, radius, radius, radius)
	if shape == MaskShape.ELLIPSE:
		r = Vector4.ZERO
	# Godot's y points down, so the shader's packed order is bottom right, top right, bottom left, top left;
	# corner_radii is CSS order (top left, top right, bottom right, bottom left)
	var radii := _pack_radii(r, limit)
	var params := Color(edge_blur, float(shape), 1.0 if invert else 0.0, 1.0 if _shown != null else 0.0)
	var st := Color(
			_region.size.x / maxf(size.x, 1e-6), _region.size.y / maxf(size.y, 1e-6),
			_region.position.x, _region.position.y)
	var box := Color(_clamp.position.x, _clamp.position.y, _clamp.end.x, _clamp.end.y)
	Slots.write(_slot, get_global_transform().affine_inverse(),
			Color(half.x, half.y, inner.x, inner.y), radii, params, st, box, _channel)

# --- the picture -------------------------------------------------------------------------------------------------------

func _sync_texture() -> void:
	var base: Texture2D = texture
	var region := uv_rect
	if texture is AtlasTexture:
		var atlas := texture as AtlasTexture
		base = atlas.atlas
		if base != null and base.get_width() > 0 and base.get_height() > 0:
			var whole := atlas.region
			var full := Vector2(base.get_width(), base.get_height())
			region = Rect2(
					(whole.position + whole.size * uv_rect.position) / full,
					whole.size * uv_rect.size / full)
	var was := _shown
	if base == null:
		_shown = null
		_region = Rect2(0.0, 0.0, 1.0, 1.0)
		_clamp = _region
	else:
		_channel = _channel_color()
		var sigma := _bake_sigma(base, region)
		if sigma < MIN_SIGMA:
			_shown = base
			_region = region
			_clamp = region
		else:
			_bake_if_needed(base, region)
			if _baked != null:
				_shown = _baked
				_region = _bake_bounds()
				_clamp = Rect2(0.0, 0.0, 1.0, 1.0)
				_channel = Color(1.0, 0.0, 0.0, 0.0)
			else:
				_shown = base
				_region = region
				_clamp = region
	if was != _shown:
		_dirty = true
		_refresh_queued = true

func _channel_color() -> Color:
	match channel:
		MaskChannel.RED: return Color(1.0, 0.0, 0.0, 0.0)
		MaskChannel.GREEN: return Color(0.0, 1.0, 0.0, 0.0)
		MaskChannel.BLUE: return Color(0.0, 0.0, 1.0, 0.0)
		_: return Color(0.0, 0.0, 0.0, 1.0)

## Standard deviation of the blur, in texels of the picture as it is shown on screen.
func _bake_sigma(base: Texture2D, region: Rect2) -> float:
	if texture_blur <= 0.0 or base == null:
		return 0.0
	var px := Vector2(base.get_width(), base.get_height()) * region.size
	if px.x < 1.0 or px.y < 1.0 or size.x < 1.0 or size.y < 1.0:
		return 0.0
	return texture_blur * SIGMA_PER_BLUR * minf(px.x / size.x, px.y / size.y)

## How much of the baked picture the mask rectangle covers. The rest is the margin the blur spreads into.
func _bake_bounds() -> Rect2:
	var pad := _bake_padding()
	return Rect2(pad, Vector2.ONE - pad * 2.0)

func _bake_padding() -> Vector2:
	var spread := texture_blur * 1.5
	var whole := size + Vector2(spread, spread) * 2.0
	return (Vector2(spread, spread) / whole.max(Vector2.ONE)).clamp(Vector2.ZERO, Vector2(0.45, 0.45))

func _bake_key(base: Texture2D, region: Rect2) -> String:
	return "%d|%s|%s|%.2f|%s|%d" % [base.get_instance_id(), str(region), str(size.round()), texture_blur,
			str(_channel), channel]

func _bake_if_needed(base: Texture2D, region: Rect2) -> void:
	var key := _bake_key(base, region)
	if key == _baked_key or _baking:
		return
	_baking = true
	_baked_key = key
	_bake(base, region, key)

## Blurs the picture into a small texture with two passes in a [SubViewport]. Ready one or two frames later; until then the
## picture is used as it is.
func _bake(base: Texture2D, region: Rect2, key: String) -> void:
	var spread := texture_blur * 1.5
	var whole := size + Vector2(spread, spread) * 2.0
	var scale := minf(1.0, BAKE_SIGMA / maxf(texture_blur * SIGMA_PER_BLUR, 1e-3))
	var target := (whole * scale).round().clamp(Vector2(4.0, 4.0), Vector2(MAX_BAKE_SIZE, MAX_BAKE_SIZE))
	var sigma_texels := texture_blur * SIGMA_PER_BLUR * (target.x / maxf(whole.x, 1e-6))
	var bounds := _bake_bounds()

	var shader_res: Shader = load("res://addons/zaffre_soft_mask/shaders/soft_mask_blur.gdshader")
	var first := await _pass(shader_res, base, target, {
			"src_rect": Vector4(region.position.x, region.position.y, region.end.x, region.end.y),
			"bounds": Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y),
			"channel": _channel,
			"dir": Vector2(1.0 / target.x, 0.0),
			"sigma": sigma_texels,
			"second_pass": 0.0,
		})
	if first == null or key != _baked_key:
		_baking = false
		return
	var second := await _pass(shader_res, first, target, {
			"src_rect": Vector4(0.0, 0.0, 1.0, 1.0),
			"bounds": Vector4(0.0, 0.0, 1.0, 1.0),
			"channel": Color(1.0, 0.0, 0.0, 0.0),
			"dir": Vector2(0.0, 1.0 / target.y),
			"sigma": sigma_texels,
			"second_pass": 1.0,
		})
	_baking = false
	if second == null or key != _baked_key:
		return
	_baked = second
	_dirty = true
	_refresh_queued = true

func _pass(shader_res: Shader, source: Texture2D, target: Vector2, params: Dictionary) -> ImageTexture:
	if not is_inside_tree():
		return null
	var viewport := SubViewport.new()
	viewport.size = Vector2i(int(target.x), int(target.y))
	viewport.transparent_bg = true
	viewport.disable_3d = true
	# Not UPDATE_ONCE: the bake starts while a frame is already being drawn, and that frame would spend the one update
	# without drawing anything. The viewport is thrown away two frames later, so it draws twice at most.
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rect := ColorRect.new()
	rect.size = target
	var material := ShaderMaterial.new()
	material.shader = shader_res
	material.set_shader_parameter("source", source)
	for p in params:
		material.set_shader_parameter(p, params[p])
	rect.material = material
	viewport.add_child(rect)
	add_child(viewport, false, Node.INTERNAL_MODE_BACK)
	# The viewport is drawn at the end of the next frame, not of the one that is already under way, so one frame is waited
	# out first and the picture is read after the draw that follows it
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = null
	if is_instance_valid(viewport) and viewport.get_texture() != null:
		image = viewport.get_texture().get_image()
	if is_instance_valid(viewport):
		remove_child(viewport)
		viewport.queue_free()
	if image == null:
		return null
	return ImageTexture.create_from_image(image)

# --- the items under the mask ------------------------------------------------------------------------------------------

func _refresh_maskables() -> void:
	var outer := _find_outer()
	_outer_slot = outer.slot if outer != null and outer.is_masking else 0
	var outer_texture: Texture2D = outer._shown if outer != null else null
	var seen: Dictionary = {}
	if _slot > 0:
		_walk(self, seen, outer_texture)
	for item: Variant in _assigned.keys():
		if not seen.has(item):
			_restore(item)
	_watch(self)

func _find_outer() -> SoftMask:
	var node := get_parent()
	while node != null:
		if node is SoftMask:
			return node as SoftMask
		node = node.get_parent()
	return null

func _walk(node: Node, seen: Dictionary, outer_texture: Texture2D) -> void:
	# Internal children too: LiquidGlass keeps the panel it draws on as one
	for child in node.get_children(true):
		if child is SoftMask:
			# A nested mask puts materials on its own subtree, with this mask as its outer one
			continue
		if child is SubViewport:
			# What a viewport draws is its own picture, not part of this canvas
			continue
		if child is CanvasItem:
			_apply_to(child as CanvasItem, seen, outer_texture)
		_watch(child)
		_walk(child, seen, outer_texture)

func _watch(node: Node) -> void:
	if _watched.has(node):
		return
	_watched.append(node)
	if not node.child_entered_tree.is_connected(_on_tree_changed):
		node.child_entered_tree.connect(_on_tree_changed)
	if not node.child_exiting_tree.is_connected(_on_tree_changed):
		node.child_exiting_tree.connect(_on_tree_changed)

func _apply_to(item: CanvasItem, seen: Dictionary, outer_texture: Texture2D) -> void:
	if item.use_parent_material:
		return
	seen[item] = true
	var current := item.material
	var base := Materials.base_of(current)
	if base != null and Materials.takes_mask(base):
		# A shader that includes soft_mask.gdshaderinc, such as MsdfText or one of the user's own. That material may be
		# shared with nodes in other masks, so this mask uses a copy of it with its own slots
		var variant := Materials.get_variant(base as ShaderMaterial, _slot, _outer_slot, _shown, outer_texture)
		if current != variant:
			if not _assigned.has(item):
				_assigned[item] = base
			item.material = variant
		return
	if current != null and not Materials.is_ours(current):
		# A shader of the user's own that does not include soft_mask.gdshaderinc. Leave it alone; it is not cut
		seen.erase(item)
		_assigned.erase(item)
		return
	if not _assigned.has(item):
		_assigned[item] = null
	item.material = Materials.get_material(_slot, _outer_slot, _shown, outer_texture)

func _restore(item: Variant) -> void:
	if item is CanvasItem and is_instance_valid(item):
		var before: Variant = _assigned.get(item)
		(item as CanvasItem).material = before if before is Material else null
	_assigned.erase(item)

func _restore_all() -> void:
	for item: Variant in _assigned.keys():
		_restore(item)
	_assigned.clear()

# --- input -------------------------------------------------------------------------------------------------------------

func _has_point(point: Vector2) -> bool:
	if not raycast_filter or _slot < 0:
		return Rect2(Vector2.ZERO, size).has_point(point)
	return is_point_visible_local(point)

## True where this mask leaves something, for a point in the local space of this node.
func is_point_visible_local(point: Vector2) -> bool:
	var half := size * 0.5
	var inner := (half - Vector2(inset, inset)).max(Vector2.ZERO)
	var limit := minf(inner.x, inner.y)
	var q := point - half
	var d: float
	if shape == MaskShape.ELLIPSE:
		d = _ellipse_distance(q, inner)
	elif shape == MaskShape.RECTANGLE:
		var r := corner_radii if per_corner else Vector4(radius, radius, radius, radius)
		var packed := _pack_radii(r, limit)
		d = _box_distance(q, inner, Vector4(packed.r, packed.g, packed.b, packed.a))
	else:
		d = -1.0
	var a := 1.0 if d <= 0.0 else 0.0
	if shape != MaskShape.NONE and edge_blur > 0.0:
		a = clampf(-d / edge_blur, 0.0, 1.0)
	if invert:
		a = 1.0 - a
	return a >= 0.5

## True where this mask leaves something, for a point in global (canvas) space.
func is_point_visible(global_point: Vector2) -> bool:
	return is_point_visible_local(get_global_transform().affine_inverse() * global_point)

## Puts the four radii in the order the shader reads them, clamped to half the shorter side.
static func _pack_radii(css: Vector4, limit: float) -> Color:
	return Color(minf(css.z, limit), minf(css.y, limit), minf(css.w, limit), minf(css.x, limit))

static func _box_distance(p: Vector2, b: Vector2, r: Vector4) -> float:
	var rr := Vector2(r.x, r.y) if p.x > 0.0 else Vector2(r.z, r.w)
	var radius_here := rr.x if p.y > 0.0 else rr.y
	var q := p.abs() - b + Vector2(radius_here, radius_here)
	return minf(maxf(q.x, q.y), 0.0) + q.max(Vector2.ZERO).length() - radius_here

static func _ellipse_distance(p: Vector2, ab: Vector2) -> float:
	var a := ab.max(Vector2(1e-3, 1e-3))
	var k1 := (p / a).length()
	var k2 := (p / (a * a)).length()
	return k1 * (k1 - 1.0) / k2 if k2 > 1e-6 else -minf(a.x, a.y)
