# Puts the text shader together and keeps one material per look, so that texts that are drawn the same way share a material
# and still batch. The soft mask is included only when that addon is in the project.
extends RefCounted

const BODY := "res://addons/zaffre_msdf_text/shaders/msdf_text.gdshaderinc"
const MASK_INCLUDE := "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"

## The key of the material of a text with no pictures and no light effect.
const PLAIN := "0|0|0.000|0.800"

static var _shaders: Dictionary = {}
static var _materials: Dictionary = {}
# When there are this many, what nothing uses is dropped
static var _sweep_at := 32
# The material handed out last and what it was asked for with. Texts made one after another mostly want the same one.
static var _last: ShaderMaterial = null
static var _last_sheet := 0
static var _last_effect := 0
static var _last_glow := 0.0
static var _last_strength := 0.0

## True when the soft mask addon is in the project, so text can be cut by a [SoftMask].
static func soft_mask_available() -> bool:
	return ResourceLoader.exists(MASK_INCLUDE)

static func shader() -> Shader:
	var masked := soft_mask_available()
	var key := "masked" if masked else "plain"
	var found: Variant = _shaders.get(key)
	if found is Shader:
		return found
	var code := "shader_type canvas_item;\n"
	if masked:
		code += "#include \"%s\"\n#define MSDF_SOFT_MASK\n" % MASK_INCLUDE
	code += "#include \"%s\"\n" % BODY
	var made := Shader.new()
	made.code = code
	_shaders[key] = made
	return made

## A material for this look. Two texts that are drawn the same way get the same one, so they batch.
static func get_material(sprites: Texture2D, effect: int, glow_width: float, glow_strength: float) -> ShaderMaterial:
	var sheet := sprites.get_instance_id() if sprites != null else 0
	if _last != null and sheet == _last_sheet and effect == _last_effect and glow_width == _last_glow \
			and glow_strength == _last_strength:
		return _last
	var key := "%d|%d|%.3f|%.3f" % [sheet, effect, glow_width, glow_strength]
	var material: ShaderMaterial = _materials.get(key)
	if material == null:
		if _materials.size() >= _sweep_at:
			sweep()
			_sweep_at = maxi(32, _materials.size() * 2)
		material = _make(sprites, effect, glow_width, glow_strength)
		_materials[key] = material
	_last = material
	_last_sheet = sheet
	_last_effect = effect
	_last_glow = glow_width
	_last_strength = glow_strength
	return material

static func _make(sprites: Texture2D, effect: int, glow_width: float, glow_strength: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader()
	material.set_meta("zf_msdf_text", true)
	material.set_shader_parameter("msdf_sprites", sprites)
	material.set_shader_parameter("msdf_effect", effect)
	material.set_shader_parameter("msdf_glow_width", glow_width)
	material.set_shader_parameter("msdf_glow_strength", glow_strength)
	return material

## Drops materials nothing uses any more, but for that of plain text, which the next text is likely to want.
static func sweep() -> void:
	_last = null
	for key: String in _materials.keys():
		var material: ShaderMaterial = _materials[key]
		# One reference is the dictionary's and one is the variable's
		if material.get_reference_count() <= 2 and key != PLAIN:
			_materials.erase(key)
