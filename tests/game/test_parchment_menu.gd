# 验收：无（购买类列表换羊皮纸，用户 2026-11-04 定 B 全改）
# 名单里的列表换纸和深棕字，下个输入撤掉；设施根菜单保持深底。
extends GutTest

var host: GameUi
var art: ArtResolver
## 前面的用例若在 HD 下走过港内阶段，会把菜单锚定留成“港内右下”，设施根菜单就被当成港内子菜单换纸。
var anchor: Rect2
var bottom_align: bool


func before_each() -> void:
	GameInputActions.register()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	anchor = HdMenuLayout.anchor
	bottom_align = HdMenuLayout.bottom_align
	HdMenuLayout.anchor = Rect2()
	HdMenuLayout.bottom_align = false
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	HdMenuLayout.anchor = anchor
	HdMenuLayout.bottom_align = bottom_align
	await get_tree().process_frame


func _open(key: StringName) -> void:
	var options: Array[MenuOption] = [MenuOption.make(0, TextRef.ui("common.yes"))]
	var task: Callable = func() -> void: await host.choose(MenuSpec.make(key, options))
	task.call()
	await wait_process_frames(3)
	ParchmentSkin.dress_menu(host, HdMenuLayout.art, 1.0)


func test_listed_menu_goes_on_parchment_and_comes_off() -> void:
	await _open(&"item_shop.buy")
	assert_true(host._panel.has_theme_stylebox_override(&"panel"))
	assert_eq(host._buttons[0].get_theme_color(&"font_color"), ParchmentSkin.INK)
	host.release_for_quit()
	await _open(&"facility.shipyard")
	assert_false(host._panel.has_theme_stylebox_override(&"panel"), "设施根菜单保持深底")


func test_ink_only_on_listed_menus() -> void:
	assert_eq(ParchmentSkin.ink(&"market.buy.goods", Color.WHITE), ParchmentSkin.INK)
	assert_eq(ParchmentSkin.ink(&"facility.market", Color.WHITE), Color.WHITE)


func test_back_gap_scales() -> void:
	assert_eq(ParchmentSkin.back_gap(1.5), 14)
	assert_eq(ParchmentSkin.back_gap(1.0), 9)
