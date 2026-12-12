# 窗口标题（用户 11-18 改名“大航海时代Ⅱ RE”）：工程名 config/name 保持 ASCII 的 NewKoukai2，让 macOS
# 包内可执行文件、.pck 与存档目录都不带空格和非 ASCII；玩家看到的名字取 config/name_localized，按界面语言选简繁。
class_name WindowTitle
extends RefCounted

const SETTING: String = "application/config/name_localized"


## 界面语言（zh_Hans / zh_Hant）对应的游戏名；没配本地化名时退回工程名。
static func text(locale: StringName) -> String:
	var names: Dictionary = ProjectSettings.get_setting(SETTING, {})
	var key: String = "zh_TW" if String(locale).to_lower() == "zh_hant" else "zh_CN"
	var fallback: String = ProjectSettings.get_setting("application/config/name", "")
	return str(names.get(key, fallback))


## 设主窗口标题；无头运行没有窗口，不动。
static func apply(locale: StringName) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.title = text(locale)
