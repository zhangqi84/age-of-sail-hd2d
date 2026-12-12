# 换阶段时的不透明底板（P0“进入游戏卡顿”、RC-369）：挂在“读取中”罗盘之下，搭舞台的冻结落在它后面。
class_name LoadingCurtain
extends ColorRect


func _init() -> void:
	name = "LoadingCurtain"
	color = Color(0.03, 0.04, 0.06)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()


## 显示，并把底色直接交给渲染服务器：控件自己的绘制要到帧末才提交，
## 紧接着 force_draw 再冻结的话，画面上会没有底板（RC-369 实拍）。
func cover() -> void:
	show()
	var item: RID = get_canvas_item()
	RenderingServer.canvas_item_clear(item)
	RenderingServer.canvas_item_add_rect(item, Rect2(Vector2.ZERO, size), color)
