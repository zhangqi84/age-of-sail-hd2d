# 验收：ACC-X-DEVICE、ACC-M13-INPUT
# #302：角色称呼由设施文本数据引用，1366底边框像素宽度显式核验。
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)


func test_facility_speaker_refs_are_data_selected_and_extensible() -> void:
	var coordinator: GameUiCoordinator = _speaker_fixture()
	var host: GameUi = coordinator.ui
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		host.text_service.set_locale(locale)
		var fallback: String = host.label(TextRef.ui("facility.clerk"))
		# 真实语言包也必须有兜底，不能只靠合成variants通过。
		assert_eq(host.label(TextRef.ui("facility.speaker", [&"unknown-extension"])), fallback)
		# 精确引用优先；other沿同一TextRef链解析，不在组合根硬编码。
		host.text_service._packages[String(locale)]["ui:facility.speaker"] = {
			"variants":
			{
				"market": "ui:common.back",
				"palace": "ui:common.confirm",
				"other": "ui:facility.clerk"
			},
			"text": "",
			"controls": []
		}
		host.text_service._packages[String(locale)]["ui:facility.name.unknown-extension"] = {
			"text": "fixture", "controls": []
		}
		for kind: StringName in [&"market", &"palace", &"unknown-extension"]:
			coordinator.present_facility(FacilitySession.new(kind, 0))
			var expected: String = fallback
			if kind == &"market":
				expected = host.label(TextRef.ui("common.back"))
			elif kind == &"palace":
				expected = host.label(TextRef.ui("common.confirm"))
			assert_eq(host.facility_view.nameplate.text, expected, "%s/%s" % [locale, kind])
	# 无other的既有variants仍诊断且返回空结果。
	host.text_service._packages["zh_Hant"]["ui:fixture.no_other"] = {
		"variants": {"known": "ui:common.back"}, "text": "", "controls": []
	}
	Diagnostics.clear()
	assert_eq(host.label(TextRef.ui("fixture.no_other", ["unknown"])), "")
	var warned: bool = false
	for entry: Dictionary in Diagnostics.history():
		if entry.code == &"text.variant_missing":
			warned = true
	assert_true(warned, "无other的未知选择器仍须诊断")


## #416 评审：酒馆名牌按效果图称“老板”，其余设施仍是“店员”。
func test_pub_nameplate_is_innkeeper() -> void:
	var coordinator: GameUiCoordinator = _speaker_fixture()
	var host: GameUi = coordinator.ui
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		host.text_service.set_locale(locale)
		var innkeeper: String = host.label(TextRef.ui("facility.innkeeper"))
		assert_ne(innkeeper, host.label(TextRef.ui("facility.clerk")))
		coordinator.present_facility(FacilitySession.new(&"pub", 0))
		assert_eq(host.facility_view.nameplate.text, innkeeper, String(locale))


## #416 评审：正文框收起后，同一设施里最后一句台词留在对话框；换设施清空。
func test_facility_keeps_last_line_after_text_closes() -> void:
	var coordinator: GameUiCoordinator = _speaker_fixture()
	var view: FacilityView = coordinator.ui.facility_view
	coordinator.present_facility(FacilitySession.new(&"market", 0))
	assert_false(view.line.visible, "进设施还没说话时框内无字")
	coordinator.text_box.active = true
	coordinator.text_box.rendered = "要买多少？"
	coordinator.present_facility(FacilitySession.new(&"market", 0))
	assert_true(view.dialogue.visible, "对白框底由设施画，说话时也画（D1）")
	coordinator.text_box.active = false
	coordinator.present_facility(FacilitySession.new(&"market", 0))
	assert_true(view.line.visible)
	assert_eq(view.line.text, "要买多少？")
	coordinator.present_facility(FacilitySession.new(&"pub", 0))
	assert_false(view.line.visible, "换设施不带上一处的台词")


## 仅提供present_facility消费的港定义与状态，不加载外部包或启动规则。
## RC-084：HD 下店员说话时也画对话框底（D1），文字区落在底框里，不再压在立绘上；没有台词时不画空框（D2）。
func test_hd_dialogue_frame_shows_while_clerk_speaks() -> void:
	var coordinator: GameUiCoordinator = _speaker_fixture()
	var view: FacilityView = coordinator.ui.facility_view
	coordinator.present_facility(FacilitySession.new(&"bank", 0))
	assert_false(view.dialogue.visible, "没有台词时不画空框")
	coordinator.text_box.active = true
	coordinator.text_box.rendered = "月息定为10%，所以请有计划地利用。"
	coordinator.present_facility(FacilitySession.new(&"bank", 0))
	assert_true(view.visible)
	assert_true(view.dialogue.visible, "说话时也画底框")
	assert_eq(
		coordinator.text_box.presentation_area,
		Rect2(view.dialogue.position, view.dialogue.size),
		"正文排在底框里"
	)


## RC-070 补（RC2）：旧台词只留在说完后出现的第一个界面；换到别的菜单、数量面板或确认框就清掉，
## 钱没变也清（金币用完的提示叠到出航确认、船坞说明跨到补给数量面板）。
func test_facility_line_clears_when_ui_moves_on() -> void:
	var coordinator: GameUiCoordinator = _speaker_fixture()
	var host: GameUi = coordinator.ui
	var view: FacilityView = host.facility_view
	coordinator.present_facility(FacilitySession.new(&"harbor", 0))
	coordinator.text_box.active = true
	coordinator.text_box.rendered = "船长，金币用完了。"
	coordinator.present_facility(FacilitySession.new(&"harbor", 0))
	coordinator.text_box.active = false
	host.choose(_menu(&"harbor.supply.goods"))
	coordinator.present_facility(FacilitySession.new(&"harbor", 0))
	assert_true(view.line.visible, "说完回到的那一层菜单仍留着这句")
	host.choose(_menu(&"facility.harbor"))
	coordinator.present_facility(FacilitySession.new(&"harbor", 0))
	assert_false(view.line.visible, "退回码头菜单就清掉")
	host.confirm(TextRef.ui("common.yes"))
	coordinator.present_facility(FacilitySession.new(&"harbor", 0))
	assert_false(view.line.visible, "出航确认时不再叠着旧提示")
	host.cancel()


## RC-070（RC5）：台词跟着说它的人。学者说完名牌退回店员时清掉，不写成店员说的；店员自己的话照留。
func test_facility_line_clears_when_speaker_changes() -> void:
	var memory: FacilityLineMemory = FacilityLineMemory.new()
	assert_true(memory.update("p", true, "", "教授"))
	assert_true(memory.update("p", false, "menu", "教授"), "说完第一个界面还留着")
	assert_false(memory.update("p", false, "menu", "店员"), "名牌换人就清")
	assert_true(memory.update("p", true, "", "店员"))
	assert_true(memory.update("p", false, "menu", "店员"), "店员自己的话照留")


## RC-070（RC5）：挂着的问候不算说话，点开确认框时不留到确认框下面。
func test_lingering_greeting_does_not_survive_into_confirm() -> void:
	var memory: FacilityLineMemory = FacilityLineMemory.new()
	assert_false(memory.update("p", false, "facility.pub|menu", "老板"), "挂着的页不算说过")
	assert_false(memory.update("p", false, "|confirm", "洛克"))


## UX-013：银行贷款/还款子命令说完“月息 10%”回到银行根菜单时清空残余台词，不压在「存款」与 3% 账本旁；
## 但借款输入金额前（|number）的 10% 提醒仍正常保留。
func test_ux013_bank_root_menu_clears_subcommand_warning_but_keeps_number_prompt() -> void:
	var coordinator: GameUiCoordinator = _speaker_fixture()
	var host: GameUi = coordinator.ui
	var view: FacilityView = host.facility_view
	coordinator.present_facility(FacilitySession.new(&"bank", 0))
	coordinator.text_box.active = true
	coordinator.text_box.rendered = "月息定为10%，所以请有计划地利用。"
	coordinator.present_facility(FacilitySession.new(&"bank", 0))
	coordinator.text_box.active = false
	host.input_number(TextRef.ui("common.yes"), 1, 100)
	coordinator.present_facility(FacilitySession.new(&"bank", 0))
	assert_true(view.line.visible, "借款输入金额前仍保留 10% 提示")
	host.cancel()
	coordinator.text_box.active = true
	coordinator.text_box.rendered = "月息定为10%，所以请有计划地利用。"
	coordinator.present_facility(FacilitySession.new(&"bank", 0))
	coordinator.text_box.active = false
	host.choose(_menu(&"facility.bank"))
	coordinator.present_facility(FacilitySession.new(&"bank", 0))
	assert_false(view.line.visible, "回到银行根菜单清空子命令残留台词")
	host.cancel()
	await wait_process_frames(1)


func _menu(id: StringName) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(id)
	menu.options.append(MenuOption.make(0, TextRef.ui("common.yes")))
	return menu


func _speaker_fixture() -> GameUiCoordinator:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	var art: ArtResolver = ArtResolver.new()
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, art)
	host._root.theme = theme
	host.text_service = TextService.load_from("res://content/text")
	var data: GameData = GameData.new()
	var ports: Array[Dictionary] = [{"id": 0, "key": "fixture:port", "tileset_id": 0}]
	data._tables["ports"] = ports
	var events: EventBus = EventBus.new()
	var interaction: ScriptedInteraction = ScriptedInteraction.new([], fail_test)
	var current: GameSession = GameSession.new(data, interaction, events)
	var state: GameState = GameState.new()
	state.player = PlayerState.new()
	state.calendar = Calendar.new()
	state.rng = current.session_rng
	var port: PortLocation = PortLocation.new()
	port.id = 0
	port.custom_name = "fixture"
	state.port_locations.append(port)
	current.ctx = FlowContext.new(state, data, interaction, events, Services.new())
	coordinator.ui = host
	coordinator.text_box = box
	coordinator.resolver = art
	coordinator.session = current
	return coordinator


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "临时采样夹具可写")
	if file == null:
		return
	file.store_string(JSON.stringify(value))
	file.close()
