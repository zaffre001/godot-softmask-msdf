# Reads the tags in a text and turns it into runs that all carry the same look.
#
# Anything in angle brackets that is not a tag below is left in the text as it is, so a stray "<" is shown, not swallowed.
# Set MsdfText.rich_text to false for text that players type.
extends RefCounted

const KIND_TEXT := 0
const KIND_SPRITE := 1

## The look of one run. Sizes are in pixels of the node.
static func default_style(size: float, color: Color) -> Dictionary:
	return {
		"color": color,
		"alpha": 1.0,
		"size": size,
		"bold": false,
		"italic": false,
		"underline": false,
		"strike": false,
		"link": "",
	}

## Splits a text into runs. Returns [{kind, text/id, tint, style}].
static func parse(text: String, base_size: float, base_color: Color, rich: bool, sheet: MsdfStyleSheet) -> Array:
	var base := default_style(base_size, base_color)
	if not rich:
		return [{"kind": KIND_TEXT, "text": text, "style": base}]
	# Without a "<" there is nothing to read
	if not text.contains("<"):
		return [{"kind": KIND_TEXT, "text": text, "style": base}] if not text.is_empty() else []
	var out: Array = []
	var stack: Array[Dictionary] = [base]
	var pending := ""
	var at := 0
	var length := text.length()
	var noparse := false
	# Closing tags a <style> opened, so that </style> can undo exactly what it did
	var style_closers: Array[String] = []

	while at < length:
		# Everything up to the next "<" is text, taken in one piece
		var tag := text.find("<", at)
		if tag < 0:
			pending += text.substr(at)
			break
		if tag > at:
			pending += text.substr(at, tag - at)
			at = tag
		var ch := "<"
		var close := text.find(">", at)
		if close < 0:
			pending += text.substr(at)
			break
		var body := text.substr(at + 1, close - at - 1)
		var lower := body.to_lower()
		if noparse:
			if lower == "/noparse":
				noparse = false
				at = close + 1
			else:
				pending += ch
				at += 1
			continue
		var handled := true
		var style: Dictionary = stack[stack.size() - 1]
		match true:
			_ when lower == "noparse":
				noparse = true
			_ when lower == "br":
				pending += "\n"
			_ when lower in ["b", "i", "u", "s"]:
				_flush(out, pending, style)
				pending = ""
				var next := style.duplicate()
				match lower:
					"b": next["bold"] = true
					"i": next["italic"] = true
					"u": next["underline"] = true
					"s": next["strike"] = true
				stack.append(next)
			_ when lower in ["/b", "/i", "/u", "/s", "/color", "/alpha", "/size", "/link"]:
				_flush(out, pending, style)
				pending = ""
				if stack.size() > 1:
					stack.resize(stack.size() - 1)
			_ when lower.begins_with("color=") or body.begins_with("#"):
				_flush(out, pending, style)
				pending = ""
				var value := body.substr(6) if lower.begins_with("color=") else body
				var next := style.duplicate()
				next["color"] = _parse_color(value, style["color"])
				stack.append(next)
			_ when lower.begins_with("alpha="):
				_flush(out, pending, style)
				pending = ""
				var next := style.duplicate()
				next["alpha"] = _parse_alpha(body.substr(6), style["alpha"])
				stack.append(next)
			_ when lower.begins_with("size="):
				_flush(out, pending, style)
				pending = ""
				var next := style.duplicate()
				next["size"] = _parse_size(body.substr(5), style["size"], base_size)
				stack.append(next)
			_ when lower.begins_with("link="):
				_flush(out, pending, style)
				pending = ""
				var next := style.duplicate()
				next["link"] = _unquote(body.substr(5))
				stack.append(next)
			_ when lower.begins_with("sprite=") or lower.begins_with("sprite "):
				_flush(out, pending, style)
				pending = ""
				out.append(_sprite_run(body, style))
			_ when lower.begins_with("style="):
				var found: MsdfStyle = sheet.find(_unquote(body.substr(6))) if sheet != null else null
				if found == null:
					handled = false
				else:
					_flush(out, pending, style)
					pending = ""
					var closing := found.closing if not found.closing.is_empty() else _closers_for(found.opening)
					style_closers.append(closing)
					# The opening tags are read as if they stood here
					var inner := parse(found.opening + "x", style["size"], style["color"], true, sheet)
					stack.append(_style_after(inner, style))
			_ when lower == "/style":
				_flush(out, pending, style)
				pending = ""
				if not style_closers.is_empty():
					style_closers.resize(style_closers.size() - 1)
				if stack.size() > 1:
					stack.resize(stack.size() - 1)
			_:
				handled = false
		if not handled:
			pending += text.substr(at, close - at + 1)
		at = close + 1
	_flush(out, pending, stack[stack.size() - 1])
	return out

static func _flush(out: Array, pending: String, style: Dictionary) -> void:
	if pending.is_empty():
		return
	out.append({"kind": KIND_TEXT, "text": pending, "style": style})

## What a style's opening tags leave behind, worked out by reading them on their own.
static func _style_after(runs: Array, from: Dictionary) -> Dictionary:
	for run: Dictionary in runs:
		if run["kind"] == KIND_TEXT:
			var style: Dictionary = run["style"].duplicate()
			style["link"] = from["link"]
			return style
	return from.duplicate()

static func _closers_for(opening: String) -> String:
	var names: Array[String] = []
	var at := 0
	while true:
		var open := opening.find("<", at)
		if open < 0:
			break
		var close := opening.find(">", open)
		if close < 0:
			break
		var body := opening.substr(open + 1, close - open - 1)
		var tag := body.split("=")[0].strip_edges().to_lower()
		if body.begins_with("#"):
			tag = "color"
		if not tag.begins_with("/") and tag != "br" and tag != "noparse" and not tag.is_empty():
			names.append(tag)
		at = close + 1
	names.reverse()
	var out := ""
	for tag in names:
		out += "</%s>" % tag
	return out

static func _sprite_run(body: String, style: Dictionary) -> Dictionary:
	var id := ""
	var tint := false
	var parts := _split_attributes(body)
	for part in parts:
		var pair := part.split("=", true, 1)
		var key := pair[0].strip_edges().to_lower()
		var value := _unquote(pair[1]) if pair.size() > 1 else ""
		match key:
			"sprite", "name", "index":
				id = value
			"tint":
				tint = value != "0" and value.to_lower() != "false"
	return {"kind": KIND_SPRITE, "id": id, "tint": tint, "style": style}

static func _split_attributes(body: String) -> PackedStringArray:
	var out := PackedStringArray()
	var current := ""
	var quoted := false
	for i in body.length():
		var ch := body[i]
		if ch == "\"":
			quoted = not quoted
			continue
		if ch == " " and not quoted:
			if not current.is_empty():
				out.append(current)
			current = ""
			continue
		current += ch
	if not current.is_empty():
		out.append(current)
	return out

static func _unquote(value: String) -> String:
	return value.strip_edges().trim_prefix("\"").trim_suffix("\"")

static func _parse_color(value: String, fallback: Color) -> Color:
	var text := _unquote(value)
	if text.begins_with("#"):
		return Color.html(text) if Color.html_is_valid(text) else fallback
	if Color.html_is_valid(text):
		return Color.html(text)
	var named := Color.from_string(text, fallback)
	return named

static func _parse_alpha(value: String, fallback: float) -> float:
	var text := _unquote(value)
	if text.begins_with("#"):
		return float(text.substr(1).hex_to_int()) / 255.0
	if text.is_valid_float():
		return clampf(text.to_float(), 0.0, 1.0)
	return fallback

static func _parse_size(value: String, current: float, base: float) -> float:
	var text := _unquote(value)
	if text.ends_with("%"):
		var part := text.substr(0, text.length() - 1)
		return base * part.to_float() / 100.0 if part.is_valid_float() else current
	if text.begins_with("+") or text.begins_with("-"):
		return maxf(1.0, current + text.to_float())
	return maxf(1.0, text.to_float()) if text.is_valid_float() else current
