# K01 F-3：仅保存文案 ID 和参数，语言格式化由 K04 承担。
class_name TextRef
extends RefCounted

var id: StringName
var args: Array = []
# K11 C9：同一文案的NEWLINE分行视图，-1表示完整文本。
var line: int = -1


static func of(identifier: StringName, arguments: Array = []) -> TextRef:
	var ref: TextRef = TextRef.new()
	ref.id = identifier
	ref.args = arguments.duplicate(true)
	return ref


static func ui(key: String, arguments: Array = []) -> TextRef:
	return of(StringName("ui:" + key), arguments)
