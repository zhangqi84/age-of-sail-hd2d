# 验收：无（界面结构引用静态约束自检）
extends GutTest


func test_known_action_indices_resolve_to_modern_named_labels_in_both_languages() -> void:
	var service: TextService = TextService.new()
	service._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		for key: StringName in ModernUiRefs.CHOICES:
			var options: Array = ModernUiRefs.CHOICES[key]
			for index: int in options.size():
				var args: Array = [index, 1]
				var ref: TextRef = TextRef.of(key, args)
				var shown: TextRef = PresentationRefs.resolve(ref, null, null)
				var text: String = service.plain(shown)
				assert_false(text.is_empty(), String(key))
				assert_false(text.contains("ui:"), String(key))
				assert_eq(ref.args, args)


func test_unbound_fallback_is_explicit_and_keeps_raw_arguments_in_diagnostics_only() -> void:
	var service: TextService = TextService.new()
	service._load_directory("res://content/text/ui", true)
	Diagnostics.clear()
	ModernUiRefs._warned.clear()
	for key: StringName in ModernUiRefs.UNBOUND:
		var ref: TextRef = TextRef.of(key, [987654, "synthetic-extra"])
		var shown: TextRef = PresentationRefs.resolve(ref, null, null)
		var text: String = service.plain(shown)
		assert_true(text.contains("尚未完成原文绑定"), String(key))
		assert_false(text.contains("987654"))
	var diagnostics: Array[Dictionary] = Diagnostics.history()
	assert_eq(diagnostics.size(), ModernUiRefs.UNBOUND.size())
	for entry: Dictionary in diagnostics:
		var code: StringName = entry.code
		var args: Array = entry.data.args
		assert_eq(code, &"view.ui_text_unbound")
		assert_eq(args, [987654, "synthetic-extra"])


func test_ship_name_and_cargo_kind_are_projection_only() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.ship(2000).custom_name = "合成船名"
	var before: Dictionary = state.to_dict()
	var original: TextRef = TextRef.ui("combat.ship", [2000])
	var shown: TextRef = PresentationRefs.resolve(original, state, null)
	var name: String = shown.args[0]
	assert_eq(name, "合成船名")
	var cargo: TextRef = PresentationRefs.resolve(
		TextRef.ui("world.cargo.item", ["water", -1]), state, null
	)
	var kind: TextRef = cargo.args[0]
	assert_eq(kind.id, &"ui:supply.water")
	assert_eq(original.args, [2000])
	assert_eq(state.to_dict(), before)
