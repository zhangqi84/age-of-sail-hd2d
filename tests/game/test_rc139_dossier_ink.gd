# 验收：无（RC-139：HD 皮肤的羊皮纸主公情报没读色号，关系低于 100 的国家没有异色）
# 情报窗按行上的原版色号 ink 整行换色：颜色 2 在羊皮纸上画成红褐色（标签与数值一起），
# 不带色号或色号在表外的行照常墨色。像素皮肤的 InfoWindow 由 test_rc139_info_row_ink 覆盖。
extends GutTest

var host: GameUi
var view: InfoDossierView
var original_size: Vector2i
var art: ArtResolver


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	view = host.info_dossier


func after_each() -> void:
	view.hide()
	get_window().size = original_size
	HdMenuLayout.art = art
	await get_tree().process_frame


func _row(name: String, value: String) -> Dictionary:
	return InformationText.labeled(
		&"nation", TextRef.of(StringName(name)), TextRef.of(StringName(value))
	)


## 某段文字所在的标签（标签与数值各一个 Label）。
func _found(text: String) -> Label:
	for node: Node in view._board.find_children("*", "Label", true, false):
		var label: Label = node as Label
		if label.text == text:
			return label
	return null


func test_low_relation_row_is_red_brown_whole_row() -> void:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = InfoDossierView.LORD
	spec.title = TextRef.of(&"fixture:lord")
	spec.fields.append(_row("fixture:portugal", "fixture:120"))
	spec.fields.append(InformationText.inked(_row("fixture:spain", "fixture:30"), 2))
	spec.fields.append(InformationText.inked(_row("fixture:venice", "fixture:45"), 9))
	assert_true(view.present(spec), "HD 皮肤下由情报窗接管主公情报")
	await wait_process_frames(2)
	var alert: Color = InfoDossierView.INKS[2]
	assert_ne(alert, ParchmentSkin.INK, "颜色 2 与常色分得开")
	for text: String in ["fixture:spain", "fixture:30"]:
		var label: Label = _found(text)
		assert_not_null(label, text)
		if label != null:
			assert_eq(label.get_theme_color(&"font_color"), alert, "%s 整行红褐" % text)
			var mark: int = label.get_meta(&"ink", -1)
			assert_eq(mark, 2)
	for text: String in ["fixture:portugal", "fixture:120", "fixture:venice", "fixture:45"]:
		var label: Label = _found(text)
		assert_not_null(label, text)
		if label != null:
			assert_eq(label.get_theme_color(&"font_color"), ParchmentSkin.INK, "%s 照常墨色" % text)
			assert_false(label.has_meta(&"ink"))


func test_ink_of_reads_integer_only() -> void:
	assert_eq(InfoDossierView._ink_of({}), -1)
	assert_eq(InfoDossierView._ink_of({"ink": 2}), 2)
	assert_eq(InfoDossierView._ink_of({"ink": "2"}), -1, "非整数不当色号")
