# 需求：HD 齿轮固定在安全区右上角（10-26 统一）   验收：无（RC-342 回归：单挑对手名牌连头像不被齿轮压住）
extends GutTest


func _check(window: Vector2i) -> void:
	get_tree().root.size = window
	UiScale.configure(1.5, 100, Vector2(window))
	var frame: HdDuelDeckFrame = HdDuelDeckFrame.new()
	add_child_autofree(frame)
	frame.set_frame(Vector2.ZERO, float(window.x) / 1920.0)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var limit: float = safe.end.x - PreferenceGear.slot_width()
	var plate: Control = frame._plates[1]
	var face: Control = frame._faces[1]
	var right: float = maxf(plate.get_global_rect().end.x, face.get_global_rect().end.x)
	assert_lte(right, limit + 0.5, "%s：对手名牌与头像停在齿轮左侧" % window)
	var player: Control = frame._plates[0]
	assert_gt(plate.position.x, player.get_global_rect().end.x, "%s：对手名牌仍在玩家名牌右边" % window)


func test_plate_clears_gear_1280() -> void:
	_check(Vector2i(1280, 720))


func test_plate_clears_gear_1920() -> void:
	_check(Vector2i(1920, 1080))
