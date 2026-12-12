# 需求：HD-2D 海战海岸绘制图   验收：无（RC-368 回归）
# 出处：RC15 导出包每场海战报 ERROR _image_compress_bc_func is null：导出模板没有 BC 压缩函数。导出包不再调 compress()。
extends GutTest


func test_export_never_compresses() -> void:
	assert_false(BattleCoastPaint.can_compress(true, false, true, true), "导出包条件齐全也不压")


func test_editor_rules_unchanged() -> void:
	assert_true(BattleCoastPaint.can_compress(false, false, true, true), "源码运行照旧压")
	assert_false(BattleCoastPaint.can_compress(false, true, true, true), "无头不压")
	assert_false(BattleCoastPaint.can_compress(false, false, false, true), "没有 RenderingDevice 不压")
	assert_false(BattleCoastPaint.can_compress(false, false, true, false), "显卡不支持不压")


func test_compressible_reads_template_feature() -> void:
	var code: String = (
		(load("res://game/views/hd2d/battle/battle_coast_paint.gd") as Script).source_code
	)
	assert_string_contains(code, 'OS.has_feature("template")', "是否导出包接到判定上")
