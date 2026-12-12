# 需求：REQ-M13-HELP   验收：ACC-M13-HELP、ACC-X-DEVICE
extends HdReleaseTest


## ACC-M13-HELP-C02
func test_mobile_preferences_hide_windows_and_keep_volume_help() -> void:
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	assert_true(panel.has_signal("help_requested"))
	if not panel.has_signal("help_requested"):
		return
	panel.set("platform", MobilePlatformServices.new())
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	assert_null(panel.find_child("WindowMode", true, false))
	assert_not_null(panel.find_child("MusicVolume", true, false))
	assert_not_null(panel.find_child("Help", true, false))
	# §6.13.1：帮助在“操作”页；翻到该页后整行露出。
	panel.fit_area(Rect2(Vector2.ZERO, UiScale.size(720, 467)))
	var help: Button = panel.find_child("Help", true, false) as Button
	assert_false(help.visible, "不在当前页的行不显示")
	panel._show_page(3)
	await wait_process_frames(5)
	assert_true(help.is_visible_in_tree())
	assert_true(
		panel._scroll.get_global_rect().grow(0.05).encloses(help.get_global_rect()), "帮助必须整行露出"
	)


func test_zero_animation_speed_has_zero_step_duration() -> void:
	var city: Hd2dCityView = Hd2dCityView.new()
	assert_true(city.has_method("step_duration"))
	if city.has_method("step_duration"):
		city.animation_speed = 0.0
		var duration: float = city.call("step_duration")
		assert_eq(duration, 0.0)
	city.free()


func test_original_sfx_player_script_exists() -> void:
	assert_true(ResourceLoader.exists("res://game/audio/original_sfx_player.gd"))


func test_original_sfx_preference_has_localized_toggle() -> void:
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	var button: Button = panel.find_child("OriginalSfx", true, false) as Button
	assert_not_null(button)
	if button == null:
		return
	assert_string_contains(button.text, "原版音效")
	assert_string_contains(button.text, "开")
	await RealInput.press(self, panel._tabs[1])
	await RealInput.press(self, button.get_node(^"SettingsRow/Value/Next") as BaseButton)
	var enabled: bool = panel.values["original_sfx"]
	assert_false(enabled)
	assert_string_contains(button.text, "关")
	var help: ModernHelp = ModernHelp.new()
	add_child_autofree(help)
	help.open(TextService.load_from("res://content/text"), &"classic")
	help.turn_page(3)
	assert_string_contains(help._body.text, "现代界面音效")
	assert_string_contains(help._body.text, "原版效果音")
	assert_false("尚未接入" in help._body.text)


## M7-25：玩家可在偏好里调画质档位；自动档显示平台默认档，改档发出 changed 并写回 quality_tier。
func test_quality_tier_cycles_auto_low_medium_high_and_maps_to_stage_tier() -> void:
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.platform = DesktopPlatformServices.new()
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	var button: Button = panel.find_child("QualityTier", true, false) as Button
	assert_not_null(button)
	if button == null:
		return
	assert_string_contains(button.text, "自动")
	await RealInput.press(self, panel._tabs[2])
	watch_signals(panel)
	var seen: Array = []
	for step: int in 4:
		await RealInput.press(self, button.get_node(^"SettingsRow/Value/Next") as BaseButton)
		seen.append(panel.values["quality_tier"])
	assert_eq(seen, ["low", "medium", "high", null])
	assert_signal_emit_count(panel, "changed", 4)
	assert_eq(Hd2dStage.tier_from("low", Hd2dStage.TIER_HIGH), Hd2dStage.TIER_LOW)
	assert_eq(Hd2dStage.tier_from(null, Hd2dStage.TIER_MEDIUM), Hd2dStage.TIER_MEDIUM)


## APP-15、DEC-HD2D-DETAILS 第 5 条：暴风镜头摇晃默认关，能在偏好里打开。
func test_storm_shake_preference_defaults_off_and_toggles() -> void:
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	var shake: Button = panel.find_child("StormShake", true, false) as Button
	assert_not_null(shake)
	if shake == null:
		return
	assert_eq(shake.text, "暴风镜头摇晃：关")
	await RealInput.press(self, panel._tabs[2])
	await RealInput.press(self, shake.get_node(^"SettingsRow/Value/Next") as BaseButton)
	var shake_on: bool = panel.values["storm_shake"]
	assert_true(shake_on)
	assert_eq(shake.text, "暴风镜头摇晃：开")
