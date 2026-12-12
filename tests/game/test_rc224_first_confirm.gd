# 验收：无（RC-224：开机第一个确认框问句被切到窗口外，界面修复）
extends GutTest

var host: GameUi
var art: ArtResolver
var window: Vector2i


func before_each() -> void:
	window = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	GameInputActions.register()
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_tree().root.size = window
	await get_tree().process_frame


func test_first_confirm_after_boot_keeps_the_question_on_screen() -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.confirm(TextRef.ui("save.suspend_continue"))
	ask.call()
	await wait_process_frames(4)
	var safe: Rect2 = get_viewport().get_visible_rect()
	assert_true(safe.encloses(ui._panel.get_global_rect()), "小窗在窗口内")
	assert_true(safe.encloses(ui._title.get_global_rect()), "问句在窗口内")
	assert_lt(ui._panel.size.y, safe.size.y * 0.6, "按折行后的高度收紧")
	assert_eq(ui._title.get_parent(), ui._menu_column)
