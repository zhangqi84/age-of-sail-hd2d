# 需求：REQ-M13-PRESENT   验收：无（用户 12-06 提出：海上港口名称标签只在船只接近时才显示；DEC-SEA-PORT-LABEL-NEAR）
# 名牌按旗舰到港口格的直线距离：不超过 show_cells 淡入，已显示的超过 hide_cells 才淡出（回差）；
# 航行目的地港不例外，选点光标指着的港仍显示。港口徽标、村落标记、锚标、指引箭头不受影响。
extends GutTest


func _ports() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for cell: Vector2i in [Vector2i(16, 10), Vector2i(19, 10), Vector2i(25, 10)]:
		result.append({"id": result.size(), "cell": cell})
	return result


func _choose(flagship: Vector2i, shown: Dictionary, picked: int, exempt: bool) -> Array[int]:
	return Hd2dSeaPortLabels.choose(
		_ports(), Vector2i(0, 0), 40, flagship, 0, picked, false, 4, 8.0, 9.5, shown, exempt
	)


## 只显示离旗舰 8 格内的港；远处的港即使在规则视窗内也不显示。
func test_only_near_ports_shown() -> void:
	assert_eq(_choose(Vector2i(10, 10), {}, -1, false), [0] as Array[int], "6 格内显示、9 格与 15 格不显示")
	assert_eq(_choose(Vector2i(12, 10), {}, -1, false), [0, 1] as Array[int], "靠近后 7 格的也显示")


## 回差：已显示的港放宽到 9.5 格才淡出，没显示的要进到 8 格内才淡入，边界上不闪。
func test_hysteresis_keeps_shown_until_hide_reach() -> void:
	var at: Vector2i = Vector2i(10, 10)  # 港 1 在 9 格
	assert_false(_choose(at, {}, -1, false).has(1), "没显示过：9 格不淡入")
	assert_true(_choose(at, {1: true}, -1, false).has(1), "已显示：9 格仍保留")
	assert_false(_choose(Vector2i(9, 10), {1: true}, -1, false).has(1), "已显示：10 格淡出")


## 航行目的地港不例外：远时不显示，接近后才显示；选点光标指着的港照旧显示（正在选目的地）。
func test_destination_not_exempt_cursor_is() -> void:
	assert_eq(_choose(Vector2i(10, 10), {}, 2, false), [0] as Array[int], "目的地 15 格外：不显示")
	assert_eq(_choose(Vector2i(20, 10), {}, 2, false)[0], 2, "目的地接近：显示且排第一")
	assert_true(_choose(Vector2i(10, 10), {}, 2, true).has(2), "选点光标指着的远港：显示")


## 场景描述可配阈值；hide_cells 不小于 show_cells。
func test_configure_reads_thresholds() -> void:
	var labels: Hd2dSeaPortLabels = Hd2dSeaPortLabels.new()
	labels.configure({"show_cells": 6.0, "hide_cells": 5.0}, null)
	assert_eq(labels.show_cells, 6.0)
	assert_eq(labels.hide_cells, 6.0, "回差不倒挂")
	labels.free()
	var desc: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().scene(&"sea"), "port_labels")
	assert_true(desc.has("show_cells") and desc.has("hide_cells"), "sea.json 写明阈值")
