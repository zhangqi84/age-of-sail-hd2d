# 验收：无（泄漏排查 11-22：统计 core/、game/ 下各 static var 容器的长度，非业务验收）
# soak_slice.gd --census 与 same_session_cycle.gd 共用。
class_name PerfStaticCensus
extends RefCounted

## 静态变量清单：[脚本路径, 变量名]。
var _statics: Array[Array] = []


## 找出所有 “static var 名字” 声明（源码正则，不依赖反射接口）。
func scan(folders: Array[String] = ["res://core", "res://game"]) -> void:
	for folder: String in folders:
		_scan(folder)


func _scan(folder: String) -> void:
	var pattern: RegEx = RegEx.create_from_string("(?m)^static var (\\w+)")
	for child: String in DirAccess.get_directories_at(folder):
		_scan(folder.path_join(child))
	for file: String in DirAccess.get_files_at(folder):
		if not file.ends_with(".gd"):
			continue
		var path: String = folder.path_join(file)
		var text: String = FileAccess.get_file_as_string(path)
		for found: RegExMatch in pattern.search_all(text):
			_statics.append([path, found.get_string(1)])


## 各静态容器当前长度；只记非空的。键为 “脚本文件名:变量名”。
func measure() -> Dictionary:
	var result: Dictionary = {}
	for entry: Array in _statics:
		var path: String = entry[0]
		var label: String = entry[1]
		var name: StringName = StringName(label)
		var script: Script = load(path) as Script
		if script == null:
			continue
		var value: Variant = script.get(name)
		var size: int = -1
		if value is Dictionary:
			var map: Dictionary = value
			size = map.size()
		elif value is Array:
			var list: Array = value
			size = list.size()
		elif value is PackedByteArray:
			var bytes: PackedByteArray = value
			size = bytes.size()
		elif value is PackedStringArray:
			var strings: PackedStringArray = value
			size = strings.size()
		if size > 0:
			result["%s:%s" % [path.get_file(), name]] = size
	return result
