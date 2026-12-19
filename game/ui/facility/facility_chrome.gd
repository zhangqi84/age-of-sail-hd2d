# 验收：无（A3 设施骨架通-02，用户 2026-11-12 定稿帧 01）
# 设施画面的骨架小件：顶栏图标键、对白墨色、命令列下方的操作提示组、根菜单末行“离开”。
class_name FacilityChrome
extends RefCounted

## A3 ⑥ 王-03（定稿帧 02）：照根菜单画的子层——命令列位置与行距同根菜单、左对齐带图标，
## 末行返回是带图标的普通行，写这一层自己的词（晋见国王写“退下”）。
## A3 ⑦ 酒-10（定稿帧 10）：女侍菜单态同样照根菜单画，末行“回吧台”。
## A3 ⑦ 酒-13、酒-14（主导 11-19 裁定 A）：女侍“询问消息”、赌博两个二级菜单也照女侍菜单替换命令列，
## 无标题，末行“返回”。
const ROOT_LIKE: Dictionary = {
	&"palace.grant": "palace.dismiss",
	&"pub.waitress": "pub.waitress.back",
	&"pub.waitress.topic": "common.back",
	&"pub.gamble": "common.back",
	# A3 码-05（主导 11-20）：船坞三行同女侍菜单替换命令列，末行“返回”。
	&"harbor.moor": "common.back",
	# A3 酒-14（主导 11-20 示意①）：赌桌上的要牌／停牌、保留骰子同赌博二级菜单照根菜单画，末行“返回”。
	&"pub.blackjack.action": "common.back",
	&"pub.dice.hold": "common.back",
	# A3 船-12（主导 11-21 终版）：改造四行（船首像、火炮、改造舱室、更改船名）照根菜单替换命令列，末行“返回”。
	&"shipyard.remodel": "common.back",
}

## 名牌称呼键（ui:facility.speaker 的变体）：旅馆按店主立绘性别分（线 3 名牌称呼名单 2026-11-13，
## 主导定方案 A）——图块组 0～3（含 3 的新大陆、非洲、南洋）是女店主“老板娘”，4～6 是男店主“老板”。
## 以后加旅馆立绘的新图块组，要在 LODGE_MALE 里登记性别。其余设施沿用 icon_key 的键。
const LODGE_MALE: Array[int] = [4, 5, 6]


## 顶栏左端的设施图标键（ui:hd2d.icon.facility.<键>）：补给港用码头图标。
static func bar_icon(kind: StringName, tileset: int) -> StringName:
	return &"harbor" if kind == &"supply_port" else FacilityView.icon_key(kind, tileset)


## 名牌称呼键：旅馆在 LODGE_MALE 的图块组用 lodge_male（老板），其余旅馆 lodge（老板娘）。
static func speaker_key(name_key: StringName, tileset: int) -> StringName:
	if name_key == &"lodge" and tileset in LODGE_MALE:
		return &"lodge_male"
	return name_key


## 正文墨色：正文框深底用奶油色，设施羊皮纸对白框（paper）用深墨。
## 文字框常态墨色：A4 结-04 结局对白挂了羊皮纸框（story_parchment）也按羊皮纸用深墨。
static func box_ink(box: GameTextBox, paper: bool) -> Color:
	return dialogue_ink(paper or box.has_meta(&"story_parchment"))


static func dialogue_ink(paper: bool) -> Color:
	return ParchmentSkin.INK if paper else UiSkinHd.CREAM


## 离开设施或剧情接管时把正文框还原回基础主题、清掉设施区留白；reset_ink 为真时同步还原深底墨色。
static func release_text_box(
	ui: GameUi, text_box: GameTextBox, had_facility: bool, reset_ink: bool = false
) -> void:
	if text_box == null:
		return
	text_box.presentation_area = Rect2()
	if had_facility:
		text_box.top_clear = 0.0
		text_box.left_clear = 0.0
	if ui != null and is_instance_valid(ui._root):
		text_box._panel.theme = ui._root.theme
	if reset_ink:
		text_box.normal_ink = box_ink(text_box, false)


## 设施会话期间进入剧情演出：藏起设施层、把正文框还原回基础主题与深底墨色并重排。
static func begin_story(ui: GameUi, text_box: GameTextBox) -> void:
	var had: bool = (
		(ui != null and is_instance_valid(ui.facility_view) and ui.facility_view.visible)
		or (text_box != null and text_box.presentation_area.has_area())
	)
	if ui != null and is_instance_valid(ui.facility_view):
		ui.facility_view.hide()
	if text_box != null:
		release_text_box(ui, text_box, had, true)
		text_box._layout()


## 命令列下方的提示条（键帽切图按当前设备换，与数量框、城市提示条同一样式）：只在列表菜单上给（数量框、确认卡有自己的按钮）；根菜单的返回键写“离开”，
## 子菜单写“返回”。[键帽键名, 键帽文字, 动作]，同 GameHud.hint_sets。
static func hints(ui: GameUi) -> Dictionary:
	# 单钮通知与道具纸面自带操作说明，设施不再另画一条。
	if ui.item_bag.owns_hints() or ui.confirm_card.owns_hints():
		return {}
	# RC-402：单货柜台自带一行操作说明，左下提示条不出（原先会被左面板压住只露下半截）。
	if is_instance_valid(ui.trade_desk) and ui.trade_desk.visible:
		return {}
	# A3 ⑤ 银行（定稿帧 08 银-03）：金额输入区在账本卡下时，提示条照帧写数量、一档、最大、确认、返回。
	if (
		ui.active
		and ui._kind == &"number"
		and (
			BankLedger.below(ui.facility_view).size.x > 0.0
			or SupplyTableView.beside(ui).size.x > 0.0
			or (is_instance_valid(ui._list) and ui._list.get_meta(&"spoken", false))
		)
	):
		# 银-03；A3 酒-04（样板 Q12）：问句在对白框里的紧凑数量卡同样把操作写在左下提示条。
		return BankAmountCard.hints(ui)
	if not ui.active or ui._kind not in [&"menu", &"pick"]:
		return {}
	var word: Callable = func(id: String) -> String: return ui.label(TextRef.ui(id))
	if (
		is_instance_valid(A3Screens.of(ui).info_card) and A3Screens.of(ui).info_card.visible
		# A3 酒-11（主导 11-19）：女侍讲述见闻的居中发现物卡同样任意键收起。
		or ui.sea_landing.showing_card()
	):
		# A3 ②b 信息卡（定稿帧 07）任意键收起：提示条只留一项“收起”。
		var close: String = word.call("hud.hint.close")
		return {
			&"mouse": [["mouse_left", word.call("hud.hint.left_click"), close]],
			&"keyboard": [["enter", "Enter", close]],
			&"controller": [["a", "A", close]],
		}
	if ui.info_dossier.showing_power():
		# A3 ⑥ 王-05（定稿帧 03）：↑↓ 换地域、翻页键翻港口表、返回键收起。
		var region: String = word.call("hud.hint.region")
		var page: String = word.call("hud.hint.page")
		var fold: String = word.call("hud.hint.close")
		return {
			&"mouse":
			[
				["", "↑↓", region],
				["mouse_right", word.call("preferences.hint.right_click"), fold],
			],
			&"keyboard": [["", "↑↓", region], ["", "←→", page], ["esc", "Esc", fold]],
			&"controller": [["", "↑↓", region], ["", "LB/RB", page], ["b", "B", fold]],
		}
	var back: String = word.call(leave_key(ui) if is_root(ui) else "common.back")
	var select: String = word.call("hud.hint.select")
	var confirm: String = word.call("hud.hint.confirm")
	if ui.ship_detail.can_turn():
		var turn: String = word.call("goal.switch_ship")
		return {
			&"mouse":
			[
				["", "←→", turn],
				["mouse_left", word.call("hud.hint.left_click"), confirm],
				["mouse_right", word.call("preferences.hint.right_click"), back]
			],
			&"keyboard":
			[
				["", "←→", turn],
				["", "↑↓", select],
				["enter", "Enter", confirm],
				["esc", "Esc", back]
			],
			&"controller":
			[["", "LB/RB", turn], ["", "↑↓", select], ["a", "A", confirm], ["b", "B", back]],
		}
	var bench: Dictionary = _bench_hints(ui, word)
	if not bench.is_empty():
		return bench
	var pick: HdPickList = A3Screens.of(ui).pick_list
	if ui._kind == &"pick" and is_instance_valid(pick) and pick.visible:
		return _pick_hints(pick.hint_words(word), back)
	var arrows: String = "↑↓"
	return {
		&"mouse":
		[
			["", arrows, select],
			["mouse_left", word.call("hud.hint.left_click"), confirm],
			["mouse_right", word.call("preferences.hint.right_click"), back],
		],
		&"keyboard": [["", arrows, select], ["enter", "Enter", confirm], ["esc", "Esc", back]],
		&"controller": [["", arrows, select], ["a", "A", confirm], ["b", "B", back]],
	}


## A3 ③ 名单：动作名按名单给（定稿帧 05“换人／会面”、13“选船／修理”），有卡内动作钮时加“←→ 按钮”。
static func _pick_hints(words: Array[String], back: String) -> Dictionary:
	var keyboard: Array = [["", "↑↓", words[0]], ["enter", "Enter", words[1]]]
	var controller: Array = [["", "↑↓", words[0]], ["a", "A", words[1]]]
	if not words[2].is_empty():
		keyboard.append(["", "←→", words[2]])
		controller.append(["", "←→", words[2]])
	keyboard.append(["esc", "Esc", back])
	controller.append(["b", "B", back])
	return {
		&"mouse": [["", "↑↓", words[0]], ["mouse_left", "", words[1]], ["mouse_right", "", back]],
		&"keyboard": keyboard,
		&"controller": controller,
	}


## A3 ⑧ 工作台一屏的提示条：选材（定稿帧 11“←→ 换材料　↓ 到按钮　A 选定　B 返回”）、
## 改造舱室（定稿帧 12“↑↓ 换滑条　←→ 调整　A 确定　B 取消”）。不是这两屏时为空。
static func _bench_hints(ui: GameUi, word: Callable) -> Dictionary:
	var screens: A3Screens = A3Screens.of(ui)
	if is_instance_valid(screens.supply_table) and screens.supply_table.visible:
		return _supply_hints(word)
	var rows: Array = []
	if is_instance_valid(screens.fleet_supply) and screens.fleet_supply.visible:
		return _fleet_supply_hints(screens.fleet_supply, word)
	if is_instance_valid(screens.material_picker) and screens.material_picker.visible:
		rows = [
			["←→", word.call("hud.hint.material")],
			["↓", word.call("hud.hint.buttons")],
			[word.call("shipyard.material.pick"), word.call("common.back")],
		]
	elif is_instance_valid(screens.cabins) and screens.cabins.visible:
		rows = [
			["↑↓", word.call("hud.hint.slider")],
			["←→", word.call("preferences.hint.adjust")],
			[word.call("shipyard.cabins.ok"), word.call("common.cancel")],
		]
	if rows.is_empty():
		return {}
	var moves: Array = [["", rows[0][0], rows[0][1]], ["", rows[1][0], rows[1][1]]]
	var yes: String = rows[2][0]
	var no: String = rows[2][1]
	return {
		&"mouse": moves + [["mouse_left", "", yes], ["mouse_right", "", no]],
		&"keyboard": moves + [["enter", "Enter", yes], ["esc", "Esc", no]],
		&"controller": moves + [["a", "A", yes], ["b", "B", no]],
	}


## 码头一键补给：摘要页提示调天数、换模式与切明细；明细页提示翻船页与返回调整。
static func _fleet_supply_hints(view: FleetSupplyView, word: Callable) -> Dictionary:
	var yes: String = word.call("harbor.quick.ok")
	if view._detail:
		var page: String = word.call("hud.hint.page")
		var back: String = word.call("harbor.quick.return")
		return {
			&"mouse": [["", "↑↓", page], ["mouse_left", "", yes], ["mouse_right", "", back]],
			&"keyboard":
			[
				["", "↑↓", page],
				["", "PgUp/PgDn", back],
				["enter", "Enter", yes],
				["esc", "Esc", back],
			],
			&"controller":
			[
				["", "↑↓", page],
				["", "LB/RB", back],
				["a", "A", yes],
				["b", "B", back],
			],
		}
	var adjust: String = word.call("preferences.hint.adjust")
	var tab: String = word.call("hud.hint.tab")
	var detail: String = word.call("harbor.quick.detail")
	var back: String = word.call("common.back")
	return {
		&"mouse":
		[
			["", "←→", adjust],
			["", "↑↓", tab],
			["mouse_left", "", yes],
			["mouse_right", "", back],
		],
		&"keyboard":
		[
			["", "←→", adjust],
			["", "↑↓", tab],
			["", "PgUp/PgDn", detail],
			["enter", "Enter", yes],
			["esc", "Esc", back],
		],
		&"controller":
		[
			["", "←→", adjust],
			["", "↑↓", tab],
			["", "LB/RB", detail],
			["a", "A", yes],
			["b", "B", back],
		],
	}


## A3 码-04 补给表（定稿帧 15“方向键 选格　A 改数量　LB/RB 页签　B 返回”）。
static func _supply_hints(word: Callable) -> Dictionary:
	var cell: String = word.call("hud.hint.cell")
	var amount: String = word.call("hud.hint.amount_edit")
	var tab: String = word.call("hud.hint.tab")
	var back: String = word.call("common.back")
	return {
		&"mouse":
		[
			["mouse_left", word.call("hud.hint.left_click"), amount],
			["mouse_right", word.call("preferences.hint.right_click"), back],
		],
		&"keyboard":
		[
			["", word.call("hud.hint.arrows"), cell],
			["enter", "Enter", amount],
			["", "PgUp/PgDn", tab],
			["esc", "Esc", back],
		],
		&"controller":
		[
			["", word.call("hud.hint.arrows"), cell],
			["a", "A", amount],
			["", "LB/RB", tab],
			["b", "B", back],
		],
	}


## 交给设施视图左下角的提示条；空字典收起。
static func show_hints(view: FacilityView, sets: Dictionary) -> void:
	if sets.is_empty():
		view.key_hints.clear()
		return
	view.key_hints.show_hints(sets)
	view.fit_area()


## 菜单 id 是设施根菜单（facility.<设施>）或照根菜单画的子层。
static func root_like(menu_id: StringName, facility: StringName) -> bool:
	return String(menu_id) == "facility." + String(facility) or ROOT_LIKE.has(menu_id)


## 当前是设施根菜单（含照根菜单画的子层）。
static func is_root(ui: GameUi) -> bool:
	return is_instance_valid(ui.facility_view) and root_like(ui.menu_id, ui.facility_view.facility)


## 根菜单末行与提示条的返回词：根菜单“离开”，ROOT_LIKE 子层用自己的词。
static func leave_key(ui: GameUi) -> String:
	return ROOT_LIKE.get(ui.menu_id, "facility.leave")


## HD 设施根菜单的“返回”画成末行“离开”（子菜单仍是带框“返回”）。
static func leave_row(ui: GameUi) -> bool:
	return (
		is_instance_valid(ui.facility_view)
		and ui.facility_view.visible
		and ui._kind == &"menu"
		and is_root(ui)
		and is_instance_valid(ui._facility_back)
	)


## 根菜单末行“离开”或子菜单带框“返回”。
static func style_back(ui: GameUi, scale: float) -> void:
	if not leave_row(ui):
		UiSkinHd.style_back(ui._facility_back, scale)
		return
	var back: Button = ui._facility_back
	UiSkinHd.style_leave(
		back, ui.label(TextRef.ui(leave_key(ui))), ui.facility_view._art, back.custom_minimum_size.y
	)
	# 选中条、悬停框与左内边距照命令行（图标、文字与上面各行对齐）。
	if ui._buttons.is_empty():
		return
	var row: Button = ui._buttons[0]
	for state: StringName in [
		&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
	]:
		back.add_theme_stylebox_override(state, row.get_theme_stylebox(state))
	back.remove_meta(&"plain_row_focus")


## 命令列与页脚之间的间距：HD 按 §5.5（不限热区），根菜单末行“离开”紧接上一行为 0。
static func back_gap(ui: GameUi, scale: float, _touch_gap: int) -> int:
	return 0 if leave_row(ui) else ParchmentSkin.back_gap(scale)


## A3 通-02：设施里的列表菜单（根菜单与子菜单）一律铺羊皮纸面板、深墨字；先前有的设施沿用深底
## 细金线框（王宫等），与城市子菜单不一致。购买类（ParchmentSkin.MENUS）已由 ParchmentSkin 换纸，不重复。
static func dress_panel(ui: GameUi, k: float) -> void:
	var art: ArtResolver = ui.facility_view._art
	if (
		ui._kind != &"menu"
		or String(ui.menu_id) in ParchmentSkin.MENUS
		or is_instance_valid(ui._table_panel)
		or is_instance_valid(ui._slot_list)
		or art == null
		or not HdWidgets.has_cut(art, "panel.s")
	):
		return
	ui._panel.add_theme_stylebox_override(&"panel", HdPaper.panel(art, k, HdSubPanel.PAD))
	for row: Button in ui._buttons:
		row.add_theme_color_override(&"font_color", ParchmentSkin.INK)
		row.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
		_ink_note(row)


## 行尾附注（如造新船的“可领取”）在纸面上用一层深墨小字：撤掉城市子菜单式的浅纸签
## （进设施前先按港内菜单排过一次时留下的），并把深底配色的浅字附注换成深墨（复用同一标签，只换常态色）。
static func _ink_note(row: Button) -> void:
	var note: String = row.get_meta(&"note_text", "")
	if note.is_empty():
		return
	var tag: Node = row.get_node_or_null(^"NoteTag")
	if tag != null:
		row.remove_child(tag)
		tag.queue_free()
	UiSkinHd.trailing(row, "Note", note, ParchmentSkin.INK)


## A3 酒馆盘点（11-19）：设施子菜单滚动区高度。行都放得下时按实际内容高度给，按钮按字形撑高时比行距
## 多一两像素，照“行数×行距”会溢出半行，末行被当成残行藏掉、还冒出翻页铆钉（赌博、询问消息只剩一行）。
static func rows_height(ui: GameUi, rows: int, pitch: float) -> float:
	var content: float = rows * pitch
	if rows >= ui._buttons.size():
		content = maxf(content, ui._list.get_combined_minimum_size().y)
	return content


## 当前设施会话；没有会话或上下文时为 null（协调器每帧与打开菜单前据此投影设施画面）。
static func active(session: GameSession) -> FacilitySession:
	if session == null or session.ctx == null:
		return null
	return session.ctx.services.economy.active_facility()


## RC-421、RC-423：设施画面原本等协调器下一帧 _process 才投影，进设施后第一个菜单、第一句话会先按默认版式
## 画一帧（居中大框、全宽文字框），下一帧才排到设施位置。开菜单前与文字框换页时先投影，版式套好再显示。
## 只提前投影；没有活动设施时不动（调用方可能刚手动投影了未登记的会话），关闭仍由 _process 按原时序处理。
static func present_early(coordinator: GameUiCoordinator) -> void:
	var current: FacilitySession = active(coordinator.session)
	if current != null:
		coordinator.present_facility(current)


## C3：设施对白框里留下的台词同 RC-208 撑高。名牌随界面倍率放大，对白框与正文字号只随窗口，倍率 150% 时
## 正文上沿要让开的名牌更高，两行说明（港务所“停泊”）只剩一行的高度；缺几行就往上撑几行，上限同 MAX_GROW。
static func fit_line(view: FacilityView) -> void:
	var line: Label = view.line
	if not is_instance_valid(line):
		return
	# 先按还原后的对白框重摆台词：上次撑高后框已还原，台词不跟着回来会量成“放得下”、字落到框外。
	view._refresh_line()
	if not line.visible or line.text.is_empty():
		return
	var missing: int = line.get_line_count() - line.get_visible_line_count()
	if missing <= 0:
		return
	var size: int = line.get_theme_font_size(&"font_size")
	var font: Font = line.get_theme_font(&"font")
	var step: float = font.get_height(size) + line.get_theme_constant(&"line_spacing")
	view._grow(minf(ceilf(missing * step), view.dialogue.size.y * FacilityView.MAX_GROW))
	view._refresh_line()


## RC-134 的“放得下才留”按撑高后的高度量（C3）：留下的台词同 fit_line 最多往上撑 MAX_GROW 倍原高，
## 只按原高量会把撑一撑就放得下的两行说明（港务所“停泊”）整句清掉。
static func line_fits_grown(view: FacilityView, rows: int) -> bool:
	var line: Label = view.line
	var before: Vector2 = line.size
	line.size = before + Vector2(0.0, view.dialogue.size.y * FacilityView.MAX_GROW)
	var shown: int = line.get_visible_line_count()
	line.size = before
	return rows <= maxi(1, shown)
