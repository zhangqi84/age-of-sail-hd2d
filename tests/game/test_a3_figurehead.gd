# 验收：无（A3 船-13 船首像名单＋详情卡与购买确认卡，界面改动；价格、扣款、钱不够照原版）
# 定稿帧 25：名单行尾价格、已装那款“已装备”淡墨灰显，详情卡图＋名字＋价格，无图退回文字卡。
# 定稿帧 26：购买确认卡标题“给××装上××？”，细线下价格大字与付后现金。
extends GutTest

## 美术索引里一定没有的船首像序号（原版只有 0–9）。
const MISSING: int = 9999

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	GameInputActions.register()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	FigureheadCard.overrides.clear()
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await get_tree().process_frame


## 美术索引里有没有第 index 件船首像（main 上没有，叠本地美术分支后有）。
func _indexed(index: int) -> bool:
	return FacilityView.indexed(ArtResolver.new(), StringName("modern:figurehead:%d" % index))


func _list() -> PickListSpec:
	var options: Array[MenuOption] = []
	for kind: int in range(1, 4):
		options.append(MenuOption.make(kind, TextRef.ui("shipyard.figurehead", [kind])))
	return ShipyardRemodelFlow._figurehead_list(options, 1)


func _open(spec: MenuSpec) -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(3)


func test_picture_key_and_fallback() -> void:
	# 没图的路径用索引里不存在的序号造出来，不依赖 main 上恰好没入库（线 6 11-21：叠美术后十件都在）。
	assert_null(FigureheadCard.picture(ArtResolver.new(), MISSING), "索引里没有的序号没有图")
	# 有图的路径：入库了就取得到（main 上未入库时这条不断言）。
	if _indexed(2):
		assert_not_null(FigureheadCard.picture(ArtResolver.new(), 2), "入库后取得到图")
	var image: Image = Image.create(46, 28, false, Image.FORMAT_RGBA8)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	FigureheadCard.overrides[2] = texture
	assert_eq(FigureheadCard.picture(ArtResolver.new(), 2), texture)
	assert_null(FigureheadCard.picture(ArtResolver.new(), -1))


func test_list_rows_and_detail_card_with_picture() -> void:
	var image: Image = Image.create(46, 28, false, Image.FORMAT_RGBA8)
	FigureheadCard.overrides[1] = ImageTexture.create_from_image(image)
	var spec: PickListSpec = _list()
	assert_eq(spec.detail, FigureheadCard.DETAIL, "流程层的种类键与界面登记的一致")
	assert_false(spec.options[0].enabled, "已装那款灰显")
	await _open(spec)
	var list: HdPickList = A3Screens.of(host).pick_list
	assert_true(list.visible)
	var card: Node = list.find_child("Card", true, false)
	if card == null:
		card = list
	var title: Label = card.find_child("Title", true, false) as Label
	assert_not_null(title, "详情卡写船首像名")
	if title != null:
		assert_eq(title.text, host.label(spec.options[1].label), "焦点落在第一款可买的")
	var picture: TextureRect = card.find_child("Picture", true, false) as TextureRect
	assert_not_null(picture, "有图就画图")
	if picture != null:
		assert_eq(picture.custom_minimum_size, FigureheadCard.PICTURE, "图位 1:1")
	assert_not_null(card.find_child("Total", true, false), "卡底价格行")
	# 主导 11-21 核 final：已装那行整行淡墨（名字也淡），同定稿帧 25。
	var owned: Node = list.find_child("Row0", true, false)
	assert_not_null(owned)
	if owned != null:
		var name_label: Label = owned.find_child("Name", true, false) as Label
		var value_label: Label = owned.find_child("Value", true, false) as Label
		assert_eq(name_label.get_theme_color(&"font_color"), ParchmentSkin.MUTED, "已装那行名字淡墨")
		assert_eq(value_label.get_theme_color(&"font_color"), ParchmentSkin.MUTED)


func test_detail_card_without_picture_is_text_only() -> void:
	# 用索引里不存在的序号造出没图的一行（种类 MISSING＋1），焦点落在它上面。
	var options: Array[MenuOption] = [
		MenuOption.make(MISSING + 1, TextRef.ui("shipyard.figurehead", [MISSING + 1]))
	]
	await _open(ShipyardRemodelFlow._figurehead_list(options, 0))
	var list: HdPickList = A3Screens.of(host).pick_list
	assert_null(list.find_child("Picture", true, false), "没图退回文字卡")
	assert_not_null(list.find_child("Title", true, false))
	assert_not_null(list.find_child("Total", true, false))


func test_purchase_card_title_price_and_cash_after() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.purchase(
		TextRef.ui("shipyard.figurehead.confirm", ["圣若昂号", TextRef.ui("shipyard.figurehead", [3])]),
		TextRef.ui("shipyard.detail_price"),
		4500,
		24580
	)
	assert_eq(spec.layout, ConfirmCardSpec.LAYOUT_CHECKLIST)
	assert_eq(spec.money_after, 20080)
	await _open(spec)
	var view: ConfirmCardView = host.confirm_card
	var title: Label = view.find_child("ChecklistTitle", true, false) as Label
	assert_not_null(title)
	if title != null:
		assert_string_starts_with(title.text, "给圣若昂号装上")
	var amount: Label = view.find_child("ChecklistAmount", true, false) as Label
	assert_not_null(amount)
	if amount != null:
		assert_string_starts_with(amount.text, "4,500")
	var after: Label = view.find_child("ChecklistAfterValue", true, false) as Label
	assert_not_null(after, "付后现金一行")
	if after != null:
		assert_eq(after.text, host.label(DisplayFormat.purse(20080)))
	assert_eq(get_viewport().gui_get_focus_owner(), view._yes, "默认选是")
