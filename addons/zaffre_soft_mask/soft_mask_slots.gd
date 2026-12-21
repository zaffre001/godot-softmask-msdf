# One slot for every soft mask that is on. Position, size and shape go into a small table texture, and soft_mask.gdshaderinc
# reads them by slot number. Materials hold only the slot number and the picture, so a mask can move or change shape without a
# new material, and the items under it still batch.
#
# Only what changed is uploaded, and only once per frame, right before the frame is drawn (after layout).
extends RefCounted

# Must equal the number of columns the shader reads. Slot 0 is kept empty and means "no mask": an item outside any mask may use
# a shader that includes soft_mask.gdshaderinc, and zf_mask_slots defaults to 0 in its material. A real mask in slot 0 would cut it.
const MAX := 64
const ROWS := 8
const NONE := 0

# How many masks can be on at once (without slot 0).
const USABLE := MAX - 1

static var _owners: Array = []
static var _image: Image = null
static var _texture: ImageTexture = null
static var _dirty := true
static var _frame := -1

static func _ensure() -> void:
	if _image != null:
		return
	_owners.resize(MAX)
	_image = Image.create(MAX, ROWS, false, Image.FORMAT_RGBAF)
	_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	_texture = ImageTexture.create_from_image(_image)

## The table every masked material reads.
static func table() -> ImageTexture:
	_ensure()
	return _texture

## Takes a free slot, or -1 when too many masks are on.
static func acquire(mask: Node) -> int:
	_ensure()
	for i in range(NONE + 1, MAX):
		if _owners[i] == null:
			_owners[i] = mask
			return i
	return -1

static func release(slot: int) -> void:
	if slot > NONE and slot < MAX and not _owners.is_empty():
		_owners[slot] = null

## Writes one mask's fields. Nothing is uploaded until flush().
static func write(slot: int, to_mask: Transform2D, rect: Color, radii: Color, params: Color, tex_st: Color,
		tex_clamp: Color, channel: Color) -> void:
	if slot <= NONE or slot >= MAX:
		return
	_ensure()
	_write_field(slot, 0, Color(to_mask.x.x, to_mask.x.y, to_mask.y.x, to_mask.y.y))
	_write_field(slot, 1, Color(to_mask.origin.x, to_mask.origin.y, 0.0, 0.0))
	_write_field(slot, 2, rect)
	_write_field(slot, 3, radii)
	_write_field(slot, 4, params)
	_write_field(slot, 5, tex_st)
	_write_field(slot, 6, tex_clamp)
	_write_field(slot, 7, channel)

static func _write_field(slot: int, row: int, value: Color) -> void:
	if _image.get_pixel(slot, row) == value:
		return
	_image.set_pixel(slot, row, value)
	_dirty = true

static func clear_slot(slot: int) -> void:
	if slot <= NONE or slot >= MAX or _image == null:
		return
	for row in ROWS:
		_write_field(slot, row, Color(0.0, 0.0, 0.0, 0.0))

## Uploads the table if anything changed. Safe to call many times a frame: it does the work once.
static func flush() -> void:
	if _image == null:
		return
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return
	_frame = frame
	if not _dirty:
		return
	_dirty = false
	_texture.update(_image)
