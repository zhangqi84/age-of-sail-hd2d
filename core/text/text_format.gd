# MOD13:DOS-CH:RULE:FORMAT；使用现代参数槽，不复制原版指针/调用栈。
class_name TextFormat
extends RefCounted


static func argument(spec: String, args: Array, index: int) -> String:
	var expression: RegEx = RegEx.new()
	expression.compile("^(-?)([0-9]*)(?:\\.([0-9]*))?(l?)([A-Za-z%])$")
	var found: RegExMatch = expression.search(spec)
	if found == null:
		Diagnostics.warn(&"text.invalid_format", {"format": spec})
		return ""
	var conversion: String = found.get_string(5).to_lower()
	if conversion not in ["c", "d", "s", "u", "w"]:
		return found.get_string(5)
	if index < 0 or index >= args.size():
		Diagnostics.warn(&"text.argument_missing", {"index": index})
		return ""
	var width: int = IntOps.s16(int(found.get_string(2)))
	var result: String = ""
	if conversion == "s":
		result = str(args[index])
	else:
		if not args[index] is int:
			Diagnostics.warn(&"text.argument_type", {"index": index})
			return ""
		var wide: bool = found.get_string(4) == "l" and conversion in ["d", "u"]
		var input_number: int = args[index]
		var number: int = IntOps.u32(input_number) if wide else IntOps.u16(input_number)
		if conversion == "d":
			var signed_value: int = IntOps.s32(number) if wide else IntOps.s16(number)
			if signed_value < 0:
				number = -signed_value
				args[index] = number
				result = "-"
		if conversion == "c":
			result = String.chr(IntOps.u8(number)) if IntOps.u8(number) else ""
		elif conversion == "w":
			for digit: String in str(number):
				result += String.chr(0xff10 + int(digit))
		else:
			result += str(number)
	var padding: int = maxi(0, width - byte_length(result))
	if conversion == "s" and "." in spec:
		result = byte_prefix(result, maxi(0, IntOps.s16(int(found.get_string(3)))))
	if found.get_string(1) == "-":
		return result + " ".repeat(padding)
	var fill: String = "0" if found.get_string(2).begins_with("0") else " "
	return fill.repeat(padding) + result


static func byte_length(text: String) -> int:
	var count: int = 0
	for character: String in text:
		count += 1 if character.unicode_at(0) < 0x80 else 2
	return count


static func byte_prefix(text: String, limit: int) -> String:
	var result: String = ""
	var used: int = 0
	for character: String in text:
		var size: int = 1 if character.unicode_at(0) < 0x80 else 2
		if used + size > limit:
			if used < limit:
				# TODO(needs-research): Unicode无法单独承载原版截断后的高字节。
				Diagnostics.warn(&"text.partial_glyph_byte", {"byte_limit": limit})
			break
		result += character
		used += size
	return result
