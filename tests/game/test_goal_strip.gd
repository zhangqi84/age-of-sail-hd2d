# 验收：无（#667 评审 02，主导 10-27 定）
# 目标条第二行“开局 · 点此查看主角介绍”；点目标条打开本主角一张介绍卡，背后不显示选主角画面，看完收起。
extends HdReleaseTest


func test_second_line_and_click() -> void:
	var strip: GoalStrip = GoalStrip.new()
	add_child_autofree(strip)
	strip.set_goal("目标", "去府邸见父亲公爵", "开局 · 点此查看主角介绍")
	assert_true(strip.visible)
	assert_true(strip.more.visible, "第二行")
	assert_eq(strip.more.text, "开局 · 点此查看主角介绍")
	var clicks: Array[int] = []
	strip.pressed.connect(func() -> void: clicks.append(1))
	await RealInput.click(get_tree(), get_viewport(), strip.get_global_rect().get_center())
	assert_eq(clicks.size(), 1, "点目标条发出 pressed")
	strip.set_goal("目标", "", "开局 · 点此查看主角介绍")
	assert_false(strip.visible, "没有目标时整条收起")


func test_goal_strip_opens_hero_card_alone_then_hides() -> void:
	var view: HeroSelectView = HeroSelectView.new()
	view.labeler = func(ref: TextRef) -> String: return String(ref.id)
	add_child_autofree(view)
	view.set_art(ArtResolver.new(), null)
	var profiles: Array[HeroProfile] = []
	for id: int in [3, 7]:
		var profile: HeroProfile = HeroProfile.new()
		profile.id = id
		profile.full_name = "主角%d" % id
		profiles.append(profile)
	view.profiles_from = func() -> Array[HeroProfile]: return profiles
	view.open_intro_for(7)
	assert_true(view.visible, "打开资料卡")
	assert_true(view.is_intro_open())
	assert_eq(view._info_title.text, "主角7", "只放本主角")
	assert_eq(view._field_names[0].text, "ui:hero_select.nation", "RC-237：没经过 present 也有译文（夹具的译法）")
	assert_false(view._grid_panel.visible, "不带底栏头像")
	assert_false(view._accept.visible)
	assert_true(view._back.visible)
	assert_eq(view._hints.items().size(), 1, "提示条只剩返回")
	assert_false(view._departure.visible)
	await RealInput.press(self, view._back)
	assert_false(view.visible, "看完整个收起")
	view.open_intro_for(99)
	assert_false(view.visible, "找不到主角时不打开")


# A2 城市 01、19：有切图时换羊皮纸条，深墨字一行，提示改悬停说明；目标换了时旧目标在上行划线，数秒后收回。
func test_paper_strip_single_line_with_seal() -> void:
	var strip: GoalStrip = GoalStrip.new()
	add_child_autofree(strip)
	strip.set_art(ArtResolver.new())
	if not strip.paper():
		pending("缺 goal.strip 切图")
		return
	strip.set_goal("目标", "去府邸见父亲公爵", "开局 · 点此查看主角介绍")
	strip.fit(Vector2.ZERO, 1.0)
	assert_eq(strip.tag.text, "目标：", "目标后接冒号连成一句")
	assert_false(strip.more.visible, "羊皮纸条只一行")
	assert_eq(strip.tooltip_text, "开局 · 点此查看主角介绍", "提示改悬停说明")
	assert_eq(strip.text.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_almost_eq(strip.size.y, GoalStrip.PAPER_SINGLE, 1.0)


func test_paper_strip_update_strikes_old_goal_then_settles() -> void:
	var strip: GoalStrip = GoalStrip.new()
	add_child_autofree(strip)
	strip.set_art(ArtResolver.new())
	if not strip.paper():
		pending("缺 goal.strip 切图")
		return
	strip.set_goal("目标", "去府邸见父亲公爵")
	assert_false(strip.updating(), "第一次显示不演更新")
	strip.set_goal("目标", "去造船厂取新船")
	strip.fit(Vector2.ZERO, 1.0)
	assert_true(strip.updating(), "换目标时上行留旧目标")
	assert_eq(strip.old.text, "目标：去府邸见父亲公爵")
	assert_eq(strip.text.text, "去造船厂取新船")
	assert_almost_eq(strip.size.y, GoalStrip.PAPER_DOUBLE, 1.0, "双行")
	strip._process(GoalStrip.HOLD + GoalStrip.FADE + 0.1)
	assert_false(strip.updating(), "数秒后收回单行")
	assert_almost_eq(strip.size.y, GoalStrip.PAPER_SINGLE, 1.0)
	strip.set_goal("目标", "")
	assert_false(strip.visible)


# A2 第 19 帧“新目标滑入”（主导 11-19 记）：换目标时新目标一行从右侧滑到原位并淡入，滑完归位不透明。
func test_paper_strip_new_goal_slides_in() -> void:
	var strip: GoalStrip = GoalStrip.new()
	add_child_autofree(strip)
	strip.set_art(ArtResolver.new())
	if not strip.paper():
		pending("缺 goal.strip 切图")
		return
	strip.set_goal("目标", "去府邸见父亲公爵")
	strip.fit(Vector2.ZERO, 1.0)
	assert_false(strip.sliding(), "第一次显示不滑")
	strip.set_goal("目标", "去造船厂取新船")
	strip.fit(Vector2.ZERO, 1.0)
	var row: Control = strip.text.get_parent() as Control
	assert_true(strip.sliding(), "换目标时新目标在滑入")
	assert_lt(row.modulate.a, 0.05, "刚换时新目标还没淡入")
	var start: float = row.position.x
	strip._process(GoalStrip.SLIDE * 0.5)
	assert_lt(row.position.x, start, "向左滑动")
	assert_gt(row.position.x, 0.0, "还没到位")
	assert_between(row.modulate.a, 0.05, 0.99, "半途半透明")
	strip._process(GoalStrip.SLIDE)
	assert_false(strip.sliding(), "滑完")
	assert_almost_eq(row.position.x, 0.0, 0.01, "回到原位")
	assert_almost_eq(row.modulate.a, 1.0, 0.001, "完全不透明")
	assert_true(strip.updating(), "旧目标划线还留着（滑入比划线短）")


## 11-21 火漆被拉成椭圆（线 1 重核定稿帧 19）：条高等于切图高、切图按倍率缩放后再九宫，
## 中段纵向不拉伸，烘在切图里的火漆与 seal.anchor 都保持原比例（1920、1280 两档，单行、双行）。
func test_paper_strip_seal_not_stretched() -> void:
	var strip: GoalStrip = GoalStrip.new()
	add_child_autofree(strip)
	strip.set_art(ArtResolver.new())
	if not strip.paper():
		pending("缺 goal.strip 切图")
		return
	for k: float in [1.0, 2.0 / 3.0]:
		strip.set_goal("目标", "去府邸见父亲公爵")
		strip.fit(Vector2.ZERO, k)
		_assert_unstretched(strip, "单行 k=%.2f" % k)
		strip.set_goal("目标", "去造船厂取新船")
		strip.fit(Vector2.ZERO, k)
		_assert_unstretched(strip, "双行 k=%.2f" % k)
		strip._process(GoalStrip.HOLD + GoalStrip.FADE + 0.1)


func _assert_unstretched(strip: GoalStrip, what: String) -> void:
	var style: StyleBoxTexture = strip.get_theme_stylebox(&"panel") as StyleBoxTexture
	assert_not_null(style, what)
	if style == null:
		return
	assert_almost_eq(float(style.texture.get_height()), strip.size.y, 1.5, "%s：条高＝切图高" % what)
