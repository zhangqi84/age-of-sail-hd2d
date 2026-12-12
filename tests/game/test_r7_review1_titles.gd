# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-M02-TEXT
# #325 第一轮评审：设施标题使用宿主当前语言，视图不自行加载另一份语言包。
extends GutTest


func test_hosted_facility_legacy_arguments_follow_current_locale() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var art: ArtResolver = ArtResolver.new()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		host.text_service.set_locale(locale)
		host.text_service._packages[String(locale)]["ui:facility.status.heading"] = {
			"text": "{1:s} ◈ {0:s} " + String(locale), "controls": []
		}
		host.facility_view.open_facility(art, &"market", 0, "港口", "设施", "", 0)
		assert_eq(host.facility_view.heading.text, "设施 ◈ 港口 " + String(locale))


func test_explicit_heading_is_preserved_without_a_text_service() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.open_facility(ArtResolver.new(), &"market", 0, "港口", "设施", "", 0, &"", "", ",", "注入标题")
	assert_eq(view.heading.text, "注入标题")


func test_coordinator_refreshes_heading_after_locale_changes() -> void:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	coordinator.set_process(false)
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
	port.custom_name = "fixture:port"
	state.port_locations.append(port)
	current.ctx = FlowContext.new(state, data, interaction, events, Services.new())
	coordinator.ui = host
	coordinator.text_box = box
	coordinator.resolver = ArtResolver.new()
	coordinator.session = current
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		host.text_service.set_locale(locale)
		host.text_service._packages[String(locale)]["ui:facility.status.heading"] = {
			"text": "{0:s} / {1:s} " + String(locale), "controls": []
		}
		coordinator.present_facility(FacilitySession.new(&"market", 0))
		var caption: String = host.label(TextRef.ui("facility.name.market"))
		assert_eq(
			host.facility_view.heading.text, "fixture:port / " + caption + " " + String(locale)
		)
