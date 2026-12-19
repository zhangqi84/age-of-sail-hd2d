# 验收：无（测试支撑；预钩子在每个测试脚本开始前调用；自检 tests/game/test_global_defaults_*.gd）
## 测试之间不“借光”：运行开始时记下会影响行为的全局静态量，每个测试脚本开始前恢复成那时的值。
## 事故：#1428 把 A2 城市指引改成默认开，test_hd2d_city_click 只因同片前面的用例把 UiSkin 漏成 b 才通过，
## 分片组成一变就必挂、卡住整条复验队列（#1448 修用例）。根治办法是不让任何全局状态跨脚本留存。
## 新增全局开关（静态 var、自动加载单例里的设置）时，把它登记进 switches()；纯缓存与锁不用登记。
extends RefCounted

var _values: Array = []
var _locale: StringName = &""
var _time_scale: float = 1.0
var _mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


## 运行开始时（预钩子里、第一个测试脚本之前）记下当前值。
func capture() -> void:
	_values.clear()
	for entry: Array in switches():
		var script: Script = entry[0]
		for name: StringName in entry[1]:
			_values.append(_copy(script.get(name)))
	_locale = UiSkinHd.locale
	_time_scale = Engine.time_scale
	_mouse_mode = Input.mouse_mode


## 每个测试脚本开始前恢复；脚本内各用例自己的 before_all、before_each 设置不受影响。
func restore() -> void:
	var index: int = 0
	for entry: Array in switches():
		var script: Script = entry[0]
		for name: StringName in entry[1]:
			script.set(name, _copy(_values[index]))
			index += 1
	# 界面语言经 set_locale 换，顺带清掉按语言缓存的 HD 字体（直接写 locale 会留下上一脚本的繁体字库）。
	UiSkinHd.set_locale(_locale)
	Engine.time_scale = _time_scale
	Input.mouse_mode = _mouse_mode
	# 用例里 Input.action_press 没放开的动作、Input.parse_input_event 按下没抬起的键与鼠标键，不带到下一个脚本。
	for action: StringName in InputMap.get_actions():
		if Input.is_action_pressed(action):
			Input.action_release(action)
	var released_mouse: bool = false
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		if Input.is_mouse_button_pressed(button):
			var lift: InputEventMouseButton = InputEventMouseButton.new()
			lift.button_index = button
			lift.pressed = false
			Input.parse_input_event(lift)
			released_mouse = true
	if released_mouse:
		Input.flush_buffered_events()


## 记下的值与 switches() 一一对应（自检用）。
func value_of(script: Script, name: StringName) -> Variant:
	var index: int = 0
	for entry: Array in switches():
		for key: StringName in entry[1]:
			if entry[0] == script and key == name:
				return _values[index]
			index += 1
	return null


static func _copy(value: Variant) -> Variant:
	if value is Dictionary:
		var table: Dictionary = value
		return table.duplicate()
	if value is Array:
		var list: Array = value
		return list.duplicate()
	return value


## 要复位的静态量：[类, [变量名…]]。值类型直接存；字典、数组存副本，复位时再给一份副本。
static func switches() -> Array[Array]:
	return [
		[UiSkin, [&"feature_probe"]],
		[UiSkinHd, [&"button_tier", &"goods_category", &"goods_key"]],
		[
			HdMenuLayout,
			[
				&"anchor",
				&"row_height",
				&"hide_back",
				&"bottom_align",
				&"port_title",
				&"grow_up",
				&"art"
			]
		],
		[HdMenuCenter, [&"min_width", &"side_gap"]],
		[HdSaveLayout, [&"load_only"]],
		[SaveSlotList, [&"_last_pick"]],
		[
			HdNumberInput,
			[
				&"heading",
				&"status",
				&"total_text",
				&"result_text",
				&"spoken",
				&"initial",
				&"limit_text"
			]
		],
		[InfoWindow, [&"art", &"palette", &"_last_step"]],
		[HdSubPanel, [&"leaf_title", &"ship_summary"]],
		[HdWidgets, [&"wood_override"]],
		[ShipArt, [&"overrides"]],
		[ConfirmHold, [&"clock", &"_until", &"_owner"]],
		[HdDuelDeckBoard, [&"_intro_seen"]],
		[DisplayLayout, [&"_safe_area_source"]],
		[UiScale, [&"touch_probe", &"_held_since"]],
		[TravelInput, [&"show_touch_panel", &"default_run"]],
		[InputDiag, [&"enabled", &"sink"]],
		[Hd2dCityWayfinding, [&"enabled"]],
		[Hd2dSeaWayfinding, [&"enabled"]],
		[Hd2dCityView, [&"continuous_default"]],
		[Hd2dCityWalker, [&"facing_hysteresis"]],
		[Hd2dCityStroll, [&"smooth"]],
		[Hd2dCityBuildJob, [&"force_thread"]],
		[Hd2dTaskWait, [&"limit_ms"]],
		[Hd2dStage, [&"preferred_tier"]],
		[ModelCpuData, [&"readbacks"]],
		[
			Hd2dCharacter,
			[&"walk_cycle_cap_hz", &"walk_stride_scale", &"walk_bob_px", &"walk_even_frames"]
		],
		[Hd2dBattleView, [&"chunk_root", &"desc_override"]],
		[Hd2dSeaView, [&"chunk_root"]],
		[ViewSet, [&"feature_probe"]],
		[ArtResolver, [&"feature_probe"]],
		[OpeningGoal, [&"goals"]],
		[PubWaitressRules, [&"previous_id"]],
		[StoryModernInserts, [&"rows"]],
		[DeckDuelCatalog, [&"text_lookup"]],
	]
