# “这台机器看过没有”这类标记（单挑引导、结局、城市说明）的存盘。
# 设置面板打开时用的是协调器自己那份偏好；只改组合根那份，玩家之后改任何一项设置，就会用旧副本把标记写回没看过。
# 所以两份一起改，再存。
class_name SeenFlags
extends RefCounted


static func remember(main: GameMain, key: String, value: Variant) -> void:
	main.preferences[key] = value
	if is_instance_valid(main.presentation) and main.presentation.preferences.has(key):
		main.presentation.preferences[key] = value
	if main.settings.save_settings(main.preferences) != OK:
		Diagnostics.warn(&"app.preferences_save_failed")
