# 验收：无（规划 C3：TextFit 缩字的基准不被缩过的字号污染；遭遇卡同一张卡反复打开）
extends GutTest

const SHORT: String = "若昂"
const LONG: String = "弗朗西斯科·阿尔瓦雷斯"

var host: GameUi
var art: ArtResolver
var _size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	_size = get_tree().root.size
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	HdMenuLayout.art = art
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _open(text: String, layout: StringName) -> void:
	var summary: Dictionary = {"name": text, "flag": "spain", "nation": "西班牙", "ships": []}
	host.sea_encounter.open_card(summary, layout, host.label)
	await wait_process_frames(3)


## 竖排卡（被袭三选）：短名始终是设计字号；长名之后再开短名要恢复；换到横排也不留缩过的字号。
func test_encounter_card_name_returns_to_design_size() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_tree().root.size = window
		UiScale.configure(1.0, 100, Vector2(window))
		host = GameUi.new()
		add_child_autofree(host)
		host.text_service = TextService.load_from("res://content/text")
		await wait_process_frames(2)
		var label: Label = host.sea_encounter.card.name_label
		var design: int = TextFit.font_size(HdEncounterCard.NAME_SIZE, UiScale.factor / 1.5)
		var seen: Array[int] = []
		for step: Array in [
			[SHORT, &"column"],
			[SHORT, &"column"],
			[LONG, &"column"],
			[LONG, &"column"],
			[SHORT, &"column"],
			[LONG, &"column"],
			[SHORT, &"row"],
		]:
			var text: String = step[0]
			var layout: StringName = step[1]
			await _open(text, layout)
			var size: int = label.get_theme_font_size(&"font_size")
			seen.append(size)
			if text == SHORT:
				assert_eq(size, design, "%s %s 短名是设计字号（历次 %s）" % [window, layout, seen])
			else:
				assert_lt(size, design, "%s 长名缩字" % window)
