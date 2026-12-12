# 验收：无（RC-445 回归：同一进程换主角新开局，章题卡亮出的那一帧不带上一局主角的立绘、姓名与年份首港）
# 开局时 LoadingPulse 用 RenderingServer.force_draw 抢在切舞台冻结前画一帧；章题卡 show() 立即生效，而新文字、立绘
# 要等下一帧重绘才进渲染服务器，强制画出的是节点上一次（上一局）留下的绘制。收卡时清空内容并重绘，旧绘制随之清掉，
# 换局后的表现与进程里第一次开局一致（主导 12-02 选 B）。
extends GutTest

var card: OpeningChapterCard
var original_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	card = OpeningChapterCard.new()
	card.instant = false
	add_child_autofree(card)
	card.set_art(ArtResolver.new())


func after_each() -> void:
	get_window().size = original_size
	await get_tree().process_frame


## 收卡（停够时间且舞台就绪，淡出完）后，节点上不再留着这一局的文字与立绘，下一局强制补画露不出旧主角。
func test_closed_card_keeps_nothing_of_previous_hero() -> void:
	card.open(_joao())
	await wait_process_frames(2)
	card.stage_ready()
	card._process(OpeningChapterCard.HOLD + 0.1)
	card._process(OpeningChapterCard.FADE_OUT + 0.1)
	assert_false(card.is_open(), "收卡")
	await wait_process_frames(2)
	for label: Label in [card._heading, card._name, card._lead]:
		assert_eq(label.text, "", "收卡后不留上一局文字：%s" % label.name)
	assert_null(card._picture.texture, "收卡后不留上一局立绘")
	# 下一局开局：亮出当帧就是新主角（文字同步写入），没有上一局残留。
	card.open(_catalina())
	assert_true(card.is_open())
	assert_eq(card._heading.text, "1522年 · 塞维利亚")
	assert_eq(card._name.text, "卡塔丽娜・埃兰佐")


## 主导 12-02：第一次开局的章题内容与出现时机不变——open() 当场亮出、不透明、内容就是这一局的。
func test_first_open_contents_and_timing_unchanged() -> void:
	assert_false(card.is_open(), "开局前不显示")
	card.open(_joao())
	assert_true(card.is_open(), "open 当场亮出")
	assert_eq(card.modulate.a, 1.0, "当场不透明")
	assert_eq(card._heading.text, "1522年 · 里斯本")
	assert_eq(card._name.text, "若昂・法雷尔")
	assert_eq(card._lead.text, "为葡萄牙的荣誉，去寻找祭司王约翰之国。")
	assert_true(card._wait.visible, "港口没搭好时写“准备出航…”")


func _joao() -> Dictionary:
	return {
		"key": "joao",
		"heading": "1522年 · 里斯本",
		"name": "若昂・法雷尔",
		"lead": "为葡萄牙的荣誉，去寻找祭司王约翰之国。",
		"wait": "准备出航…",
		"enter": "进港",
	}


func _catalina() -> Dictionary:
	return {
		"key": "catalina",
		"heading": "1522年 · 塞维利亚",
		"name": "卡塔丽娜・埃兰佐",
		"lead": "",
		"wait": "准备出航…",
		"enter": "进港",
	}
