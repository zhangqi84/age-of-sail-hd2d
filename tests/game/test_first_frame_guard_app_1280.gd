# 验收：无（首帧即终值守门的 1280×720 档，用例同 test_first_frame_guard_app）
extends "res://tests/game/test_first_frame_guard_app.gd"


func window() -> Vector2i:
	return Vector2i(1280, 720)
