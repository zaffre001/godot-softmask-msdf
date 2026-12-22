# Keeps one material per combination of mask slots and mask pictures, so every canvas item under one mask shares a material and
# they still batch. A mask that moves or changes shape only writes to the slot table, so no material here is touched.
extends RefCounted

const Slots := preload("res://addons/zaffre_soft_mask/soft_mask_slots.gd")
const SHADER_PATH := "res://addons/zaffre_soft_mask/shaders/soft_mask_default.gdshader"

# "inner|outer|tex0|tex1" -> ShaderMaterial
static var _cache: Dictionary = {}
# When the cache has grown to this, what nothing uses is dropped
static var _sweep_at := 64
static var _shader: Shader = null

static func shader() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH)
	return _shader

## True for a material that this addon made. Used to tell ours apart from one the user put on a node.
static func is_ours(material: Material) -> bool:
	return material != null and material.has_meta("zf_soft_mask")

## True for a material whose shader includes soft_mask.gdshaderinc, so the mask can set its slots instead of replacing it.
static func takes_mask(material: Material) -> bool:
	if material is not ShaderMaterial:
		return false
	var shader_res: Shader = (material as ShaderMaterial).shader
	if shader_res == null:
		return false
	for u in shader_res.get_shader_uniform_list():
		if u.get("name", "") == "zf_mask_slots":
			return true
	return false

## Puts the slots and the pictures on a material, whether it is ours or the user's own.
static func apply(material: ShaderMaterial, inner: int, outer: int, tex0: Texture2D, tex1: Texture2D) -> void:
	material.set_shader_parameter("zf_mask_table", Slots.table())
	material.set_shader_parameter("zf_mask_slots", Vector2(float(maxi(inner, 0)), float(maxi(outer, 0))))
	material.set_shader_parameter("zf_mask_tex0", tex0)
	material.set_shader_parameter("zf_mask_tex1", tex1)

## A copy of someone else's material with the mask put on it. The material itself may be shared by many nodes in different
## masks, so each mask gets its own copy, and copies with the same mask and the same base are shared in turn.
static func get_variant(base: ShaderMaterial, inner: int, outer: int, tex0: Texture2D, tex1: Texture2D) -> ShaderMaterial:
	var key := "v|%d|%d|%d|%d|%d" % [base.get_instance_id(), inner, outer,
			tex0.get_instance_id() if tex0 != null else 0,
			tex1.get_instance_id() if tex1 != null else 0]
	var found: Variant = _cache.get(key)
	if found is ShaderMaterial and is_instance_valid(found):
		_hand_on(base, found)
		return found
	var variant := base.duplicate(true) as ShaderMaterial
	variant.set_meta("zf_soft_mask", true)
	variant.set_meta("zf_soft_mask_base", base)
	variant.set_meta("zf_soft_mask_seen", _parameters(base))
	apply(variant, inner, outer, tex0, tex1)
	_keep(key, variant)
	return variant

## Gives a copy the parameters that have changed on the material it was made from. The others stay, as they may have been
## changed on the copy, which is what the node has for a material.
static func _hand_on(base: ShaderMaterial, variant: ShaderMaterial) -> void:
	var seen: Dictionary = variant.get_meta("zf_soft_mask_seen")
	var now := _parameters(base)
	for name: StringName in now:
		if not is_same(now[name], seen.get(name)) and now[name] != seen.get(name):
			variant.set_shader_parameter(name, now[name])
	variant.set_meta("zf_soft_mask_seen", now)

static func _parameters(material: ShaderMaterial) -> Dictionary:
	var out := {}
	for u in material.shader.get_shader_uniform_list():
		var name: String = u["name"]
		if not name.begins_with("zf_mask_"):
			out[name] = material.get_shader_parameter(name)
	return out

static func _keep(key: String, material: ShaderMaterial) -> void:
	if _cache.size() >= _sweep_at:
		sweep()
		_sweep_at = maxi(64, _cache.size() * 2)
	_cache[key] = material

## The material a variant was made from, or the material itself when it is not one.
static func base_of(material: Material) -> Material:
	if material != null and material.has_meta("zf_soft_mask_base"):
		return material.get_meta("zf_soft_mask_base")
	return material

static func get_material(inner: int, outer: int, tex0: Texture2D, tex1: Texture2D) -> ShaderMaterial:
	var key := "%d|%d|%d|%d" % [inner, outer,
			tex0.get_instance_id() if tex0 != null else 0,
			tex1.get_instance_id() if tex1 != null else 0]
	var found: Variant = _cache.get(key)
	if found is ShaderMaterial and is_instance_valid(found):
		return found
	var material := ShaderMaterial.new()
	material.shader = shader()
	material.set_meta("zf_soft_mask", true)
	apply(material, inner, outer, tex0, tex1)
	_keep(key, material)
	return material

## Drops materials nothing uses any more. Called when a mask leaves the tree or has another picture.
static func sweep() -> void:
	for key in _cache.keys():
		var material: ShaderMaterial = _cache[key]
		# One reference is the cache's and one is the variable's
		if material.get_reference_count() <= 2:
			_cache.erase(key)
