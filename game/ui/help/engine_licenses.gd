# Godot 引擎及其内置第三方组件的许可声明，全部取自正在运行的引擎，版本与实际发布的导出模板一致。
# 游戏内“许可证”页和 tools/export/dump_engine_licenses.gd 共用本格式。
class_name EngineLicenses
extends RefCounted

const RULE: String = "========================================================================"


static func text() -> String:
	var lines: PackedStringArray = [
		RULE,
		"Godot Engine " + str(Engine.get_version_info().get("string", "")),
		RULE,
		"",
		Engine.get_license_text().strip_edges(),
		"",
		RULE,
		"Godot Engine third-party components",
		RULE,
	]
	for component: Dictionary in Engine.get_copyright_info():
		lines.append("")
		lines.append(str(component.get("name", "")))
		for part: Dictionary in component.get("parts", []):
			for holder: String in part.get("copyright", []):
				lines.append("  (c) " + holder)
			lines.append("  License: " + str(part.get("license", "")))
	var licenses: Dictionary = Engine.get_license_info()
	var names: Array = licenses.keys()
	names.sort()
	for license_name: String in names:
		lines.append_array(["", RULE, "License: " + license_name, RULE, ""])
		lines.append(str(licenses[license_name]).strip_edges())
	return "\n".join(lines) + "\n"
