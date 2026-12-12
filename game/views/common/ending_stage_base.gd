# #157：结局视图只接收流程事件，不选择路线、不接触规则随机。
class_name EndingStageBase
extends Node2D


## spec仅含kind/param/hero/lines；false表示表现中断，不允许重放。
func play(_spec: Dictionary) -> bool:
	return false


func enter(_state: GameState) -> void:
	pass


func leave() -> void:
	pass


## 组合根交付共用文字框；视图可据此切换结局布局。默认不使用。
func attach_text_box(_box: GameTextBox) -> void:
	pass


## #219：组合根交付当前语言的界面文字格式化（TextRef → 字符串），过场用于标签与按钮。
func set_label_resolver(_resolver: Callable) -> void:
	pass


## A4 结-04：组合根交付“头像图号 → 名牌文字”（core StageResolver.ending_line 认人）。默认不挂名牌。
func set_speaker_names(_resolver: Callable) -> void:
	pass


## A4 结-12：组合根交付“结局键 → 看过没有”（偏好 endings_seen）。默认当作没看过。
func set_seen_check(_check: Callable) -> void:
	pass


func on_event(_event: GameEvent) -> void:
	pass
