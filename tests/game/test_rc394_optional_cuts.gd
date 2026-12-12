# 验收：无（RC-394：发布包暴风雨预警时日志报 ART_STRICT_MISSING ui:hd2d.tag.paper_alert，这张专用切图本就没有）
# 严格模式下“可选专用切图”的存在判断只查索引、不记缺图：没有就退回通用切图；真要取图时缺图照旧报。
extends GutTest

## 缺图样本：确定不在索引里的可选切图。tag.paper_alert 是真缺的天气签（main 与美术分支都没有）；
## 其余是专用假键，不会被美术补上，免得美术画出一张就打破断言。
const MISSING: Array[String] = [
	"tag.paper_alert",
	"probe.rc394_absent_a",
	"probe.rc394_absent_b",
]

## 调用方都有退路的可选切图（船队木牌、遭遇素面、火漆件等）：美术分支已画出来，main 自带美术可能还没有；
## 有图就用图，没有就只查索引不报缺。
const OPTIONAL: Array[String] = [
	"fleet.arrow.pointer",
	"fleet.coin.normal",
	"fleet.secondary.normal",
	"sea.choice.plain",
	"seal.anchor",
]


func _strict() -> ArtResolver:
	var art: ArtResolver = ArtResolver.new()
	art.strict = true
	return art


func _ids(art: ArtResolver) -> Array:
	return art.strict_report().map(func(row: Dictionary) -> String: return str(row["id"]))


func test_alert_tag_falls_back_to_paper_without_strict_missing() -> void:
	var art: ArtResolver = _strict()
	var holder: Control = Control.new()
	add_child_autofree(holder)
	var tag: PanelContainer = HdWidgets.tag(holder, art, "暴风雨", &"paper_alert", 1.0)
	var style: StyleBoxTexture = tag.get_theme_stylebox(&"panel") as StyleBoxTexture
	assert_not_null(style, "退回小纸条底")
	var paper: StyleBoxTexture = UiSkin.box(art, &"hd2d.tag.paper")
	assert_eq(style.texture.get_size(), paper.texture.get_size(), "用的是 tag.paper")
	assert_eq(style.modulate_color, Color.WHITE, "不着色")
	assert_eq(_ids(art), [], "不记严格缺图")


func test_optional_probes_do_not_report() -> void:
	var art: ArtResolver = _strict()
	for key: String in MISSING:
		assert_false(HdWidgets.has_cut(art, key), key + " 索引里没有")
	assert_true(HdWidgets.has_cut(art, "tag.paper"), "有的照常为真")
	assert_eq(_ids(art), [], "存在判断不记严格缺图")


func test_optional_cuts_use_art_when_present() -> void:
	var art: ArtResolver = _strict()
	for key: String in OPTIONAL:
		if HdWidgets.has_cut(art, key):
			assert_not_null(HdWidgets._texture(art, key), key + " 有图就用图")
	assert_eq(_ids(art), [], "可选切图有就取到、没有不取，都不记严格缺图")


func test_real_request_for_missing_cut_still_reports() -> void:
	var art: ArtResolver = _strict()
	assert_null(HdWidgets._texture(art, "tag.paper_alert"))
	assert_has(_ids(art), "ui:hd2d.tag.paper_alert", "真要取图时缺图照旧报")
