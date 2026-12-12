# 验收：无（#397 线 4 HD-2D 界面还原整屏截图夹具；非 GUT，带窗口运行）。
# 用真实组合根和 hd2d 视图、HD 皮肤进入指定画面，逐尺寸截图，供 tools/art/mockup_compare.py 与效果图并排。
# 用法：godot --path . -s res://tests/visual/capture_hd_ui.gd -- --outpath <目录> --data <内容目录>
#   [--screen port|sea|sea_menu|title|save|story|name|<设施>]，设施见 FACILITY_SCREENS
#   [--sizes 1920x1080,2560x1440] [--port 0] [--tick 36] [--skin hd|b]
# market、pub 用真实 GameInteraction 跑设施流程：正文自动翻页，按 STAGES 在指定菜单截图并作答，
# 截到最后一个阶段为止；资金与日期按效果图写成 12,345 与 1522 年 5 月 22 日，便于并排。
extends SceneTree

## 各设施要截的菜单：菜单 id → [截图名, 作答下标（-1 为截完即止）, 截图时焦点所在行（可省，默认 0）]。
const STAGES: Dictionary = {
	&"market":
	{
		&"facility.market": ["market_menu", 0],
		&"market.buy.goods": ["market_buy", 0],
		&"confirm": ["market_confirm", 1],
		&"market.buy.ship": ["market_ship", 0],
		&"number": ["market_quantity", -1],
	},
	# UI-14 对比图：卖出列表与卖出数量（夹具在第一艘船上放两种货）。
	&"market_sell":
	{
		&"facility.market": ["market_menu_sell", 1, 1],
		&"market.sell.ship": ["market_sell_ship", 0],
		&"market.sell.goods": ["market_sell", 0],
		&"number": ["market_sell_quantity", -1],
	},
	# 原版进酒馆不说话，主菜单对话框为空；雇水手时老板先开口再确认（#416 评审要有台词的一张）。
	&"pub": {&"facility.pub": ["pub_menu", 0], &"confirm": ["pub_recruit", -1]},
	# A3 酒-03、酒-04（样板 Q12）：气氛不够先问“仍然现在招募吗？”，答是后拍招募卡（拨到 20 人）。
	&"pub_recruit":
	{
		&"facility.pub": ["pub_menu_recruit", 0, 0],
		&"confirm": ["pub_recruit_confirm", 1],
		&"number": ["pub_recruit_card", -1, 0, 20],
	},
	# A3 酒-10（定稿帧 10）：根菜单停在“酒吧女侍”（行尾“每次 10 金币”），进去拍女侍菜单态。
	&"pub_waitress":
	# 一个进程连拍招募与女侍（主导 11-18：别反复开窗）。同一菜单出现多次时按顺序取（值为阶段列表），
	{&"facility.pub": ["pub_menu_waitress", 4, 4], &"pub.waitress": ["pub_waitress", -1]},
	# 作答 -2 表示取消后继续往下拍。
	&"pub_all":
	{
		&"facility.pub": [["pub_menu_recruit", 0, 0], ["pub_menu_waitress", 4, 4]],
		&"confirm": ["pub_recruit_confirm", 1],
		&"number": ["pub_recruit_card", -2, 0, 20],
		&"pub.waitress": ["pub_waitress", -1],
	},
	# A3 ⑦ 酒馆其余帧盘点（11-19）：依次走招募到分配、解雇、请客、闲聊、女侍、赌博；
	# 盘点模式下没列的画面和每页对白也拍下来（survey_序号_画面），拍完取消往下走。
	&"pub_survey":
	{
		&"facility.pub":
		[
			["pub_s_root_recruit", 0, 0],
			["pub_s_root_dismiss", 1, 1],
			["pub_s_root_treat", 2, 2],
			["pub_s_root_meet", 3, 3],
			["pub_s_root_waitress", 4, 4],
			["pub_s_root_gamble", 5, 5],
			["pub_s_root_end", -1],
		],
		&"confirm":
		[
			["pub_s_recruit_confirm", 1],
			["pub_s_leftover_confirm", 1],
			["pub_s_gift_confirm", -2],
			["pub_s_confirm", -2],
		],
		&"number":
		[
			["pub_s_recruit_card", 20, 0, 20],
			["pub_s_dismiss_number", -2],
			["pub_s_treat_number", 1, 0, 1],
			["pub_s_number", -2],
		],
		# 选船是名单＋船况卡（定稿帧 13 同款），与闲聊名单按出现顺序共用 pick。
		&"pick":
		[
			["pub_s_assign_ship", 0],
			["pub_s_assign_ship_back", -2],
			["pub_s_dismiss_ship", 0],
			["pub_s_dismiss_ship_back", -2],
			# 闲聊名单＋人物卡（第一位）→ 人物命令：请客、交谈，再退回名单。
			["pub_s_meet_list", 0],
			["pub_s_meet_list_back", -2],
			["pub_s_pick", -2],
		],
		&"pub.person.action":
		[["pub_s_person_card", 0, 0], ["pub_s_person_talk", 1, 1], ["pub_s_person_back", -2]],
		&"pub.waitress.story": [["pub_s_tell_list", 0], ["pub_s_tell_back", -2]],
		&"pub.waitress.gift": [["pub_s_gift_list", 0], ["pub_s_gift_back", -2]],
		# 酒-13：调查结果信息卡（女侍只说开头一句）。
		&"info.card": [["pub_s_fleet_card", 0]],
		&"pub.waitress":
		[
			["pub_s_waitress_tell", 0, 0],
			["pub_s_waitress_gift", 1, 1],
			["pub_s_waitress_fleet", 2, 2],
			["pub_s_waitress_ask", 3, 3],
			["pub_s_waitress_back", -2],
		],
	},
	# A3 酒-02 实拍核对：船满员、没钱两种“不能招”，各进一次水手雇用。
	&"pub_full_survey": {&"facility.pub": [["pub_full_recruit", 0, 0], ["pub_full_end", -1]]},
	&"pub_broke_survey": {&"facility.pub": [["pub_broke_recruit", 0, 0], ["pub_broke_end", -1]]},
	# A3 酒-14 赌桌现状基线（主导 11-20）：二十一点下注 100、停牌、不再来；骰子下注 100、加注答否、
	# 保留与再来都答否；每页对白与没列的画面按出现顺序拍下。
	&"pub_gamble_survey":
	{
		&"facility.pub": [["pub_g_root", 5, 5], ["pub_g_end", -1]],
		&"pub.gamble": [["pub_g_menu_bj", 0, 0], ["pub_g_menu_dice", 1, 1], ["pub_g_back", -2]],
		&"confirm":
		[
			["pub_g_bj_start", 1],
			["pub_g_bj_again", 0],
			["pub_g_dice_start", 1],
			["pub_g_dice_confirm", 0],
		],
		&"number": [["pub_g_bj_bet", 100, 0, 100], ["pub_g_dice_bet", 100, 0, 100]],
		&"pub.blackjack.action": [["pub_g_bj_action", 1, 1]],
		&"pub.dice.hold": [["pub_g_dice_hold", -2]],
	},
	&"harbor_survey":
	# A3 ⑨ 码头盘点（分镜 4.10）：根菜单三行逐一走过——补给（选一格看数量框，切到卸下再看一格）、
	{
		# 船坞（三行子菜单）、出航（检查与确认）；没列的画面与每页对白按出现顺序拍下。
		&"facility.harbor":
		[
			["harbor_s_root_supply", 1, 1],
			["harbor_s_root_moor", 2, 2],
			["harbor_s_root_sail", 0, 0],
			["harbor_s_root_end", -1],
		],
		&"harbor.supply":
		[
			# 码-04 补给表：选第一船食物格（选项 2）看数量卡，切到卸下（选项 0 页签）再看同一格。
			["harbor_s_supply_list", 2],
			["harbor_s_supply_toggle", 0],
			["harbor_s_dump_list", 2],
			["harbor_s_supply_back", -2],
		],
		&"number": [["harbor_s_supply_number", -2, 0, 120], ["harbor_s_dump_number", -2, 0, 10]],
		&"harbor.moor": [["harbor_s_moor_menu", 0], ["harbor_s_moor_back", -2]],
		&"harbor.moor.ship": [["harbor_s_moor_ship", -2]],
		&"confirm":
		[["harbor_s_confirm_1", -2], ["harbor_s_confirm_2", -2], ["harbor_s_confirm_3", -2]],
	},
	# A3 码-01 离队挽留（主导 11-20：新画面要看图）：夹具固定触发——挽留答“是”，加薪金额卡答“否”，
	# 伙伴离队后回到根菜单拍短讯。
	&"harbor_wage_survey":
	{
		&"confirm": [["harbor_w_keep", 1], ["harbor_w_raise", 0]],
		&"facility.harbor": [["harbor_w_notice", -1]],
	},
	# A3 码-02 实拍核对（主导 11-21）：船都不在役（在外港待交付），出航、补给两行灰，焦点落在出航看纸签。
	&"harbor_nosail_survey": {&"facility.harbor": [["harbor_n_root_sail", -1, 0]]},
	# A3 码-06 实拍核对（主导 11-21）：补给港改名——先取已有港名看重名提示，再取新名看顶栏港名同帧变化。
	&"supplyport_survey":
	{
		&"facility.supply_port":
		[["sp_root_rename", 2, 2], ["sp_root_rename_again", 2, 2], ["sp_root_after", -1]],
		&"name": [["sp_name_dup", "里斯本"], ["sp_name_new", "圣若昂湾"]],
	},
	&"harbor_nocrew_survey":
	# A3 ⑨ 码头盘点（分镜 4.10）：根菜单三行逐一走过——补给（选一格看数量框，切到卸下再看一格）、
	{
		# 船坞（三行子菜单）、出航（检查与确认）；没列的画面与每页对白按出现顺序拍下。
		&"facility.harbor":
		[
			["harbor_s_root_supply", 1, 1],
			["harbor_s_root_moor", 2, 2],
			["harbor_s_root_sail", 0, 0],
			["harbor_s_root_end", -1],
		],
		&"harbor.supply":
		[
			# 码-04 补给表：选第一船食物格（选项 2）看数量卡，切到卸下（选项 0 页签）再看同一格。
			["harbor_s_supply_list", 2],
			["harbor_s_supply_toggle", 0],
			["harbor_s_dump_list", 2],
			["harbor_s_supply_back", -2],
		],
		&"number": [["harbor_s_supply_number", -2, 0, 120], ["harbor_s_dump_number", -2, 0, 10]],
		&"harbor.moor": [["harbor_s_moor_menu", 0], ["harbor_s_moor_back", -2]],
		&"harbor.moor.ship": [["harbor_s_moor_ship", -2]],
		&"confirm":
		[["harbor_s_confirm_1", -2], ["harbor_s_confirm_2", -2], ["harbor_s_confirm_3", -2]],
	},
	&"shipyard":
	{
		# #424 评审：菜单停在“修理”上补拍一张；主图截选船那一步（船只信息面板），不截确认小窗。
		&"facility.shipyard": ["shipyard_menu", 2, 2],
		# A3 ⑧ 起修理选船是选船列表（PickListSpec），阶段键按种类取 pick；旧键 shipyard.repair.ship 会被跳过。
		&"pick": ["shipyard", 0],
		# A3 通-04：修理报价是金额卡（红蜡封、金额、付后现金）。
		&"confirm": ["shipyard_repair_confirm", -1],
	},
	# A3 设施骨架（通-02）：旅馆根菜单焦点停在“海港支持度”（首都灰项，带纸签）；其余设施只拍根菜单核对行首图标。
	&"lodge": {&"facility.lodge": ["lodge_menu", -1, 1]},
	# A3 ⑤ 银行（定稿帧 08）：根菜单停在“贷款”拍常驻账本卡（银-01），选“贷款”后数额拨到 5,000 拍输入区（银-03）。
	&"bank":
	{
		&"facility.bank": ["bank_menu", 2, 2],
		&"number": ["bank_borrow", -1, 0, 5000],
	},
	# A3 ④（定稿帧 05、06、09）：旅馆名单＋人物卡、商会委托名单＋委托书、占卜事业运签文卡。
	&"lodge_person":
	{&"facility.lodge": ["lodge_menu_gossip", 0, 0], &"pick": ["lodge_person", -1]},
	&"guild_tasks": {&"facility.guild": ["guild_menu_job", 0, 0], &"pick": ["guild_tasks", -1]},
	&"fortune_career":
	{
		&"facility.fortune": ["fortune_menu_career", 1, 1],
		&"confirm": ["fortune_fee", 1],
		&"info.card": ["fortune_career", -1],
	},
	# 签文卡两栏（用户 11-15）：其余三种运势各拍一张；朋友运先在名单＋人物卡里选第一位伙伴。
	&"fortune_life":
	{
		&"facility.fortune": ["fortune_menu_life", 0, 0],
		&"confirm": ["fortune_fee_life", 1],
		&"info.card": ["fortune_life", -1],
	},
	&"fortune_love":
	{
		&"facility.fortune": ["fortune_menu_love", 2, 2],
		&"confirm": ["fortune_fee_love", 1],
		&"info.card": ["fortune_love", -1],
	},
	&"fortune_mates":
	{
		&"facility.fortune": ["fortune_menu_mates", 3, 3],
		&"confirm": ["fortune_fee_mates", 1],
		&"pick": ["fortune_mates_pick", 0],
		&"info.card": ["fortune_mates", -1],
	},
	# A3 ④ 会-07 国家情报卡（定稿帧 07）：选第一国、付情报费后出卡。
	&"guild_nation":
	{
		&"facility.guild": ["guild_menu_nation", 1, 1],
		&"guild.country": ["guild_country", 0],
		&"confirm": ["guild_nation_fee", 1],
		&"info.card": ["guild_nation", -1],
	},
	&"palace_privateer":
	{
		&"facility.palace": ["palace_menu_meet", 0, 0],
		&"palace.grant": ["palace_audience_privateer", 1, 1],
		&"info.card": ["palace_privateer", -1],
	},
	# 申请国籍只在别国王宫：夹具把主角国籍改成西班牙。
	&"palace_defect":
	{&"facility.palace": ["palace_menu_defect", 1, 1], &"confirm": ["palace_defect", -1]},
	&"palace_gold":
	{&"facility.palace": ["palace_menu_gold", 2, 2], &"info.card": ["palace_gold", -1]},
	&"palace_ship":
	{&"facility.palace": ["palace_menu_ship", 3, 3], &"info.card": ["palace_ship", -1]},
	&"palace": {&"facility.palace": ["palace_menu", -1]},
	# A3 ⑥（定稿帧 02、03、04）：晋见国王推近王座、一屏势力板；免税证缴款卡（第二次确认盖掉第一次）与证书卡。
	&"palace_power":
	{
		&"facility.palace": ["palace_menu_meet", 0, 0],
		&"palace.grant": ["palace_audience", 0, 0],
		&"palace.power": ["palace_power", -1],
	},
	&"palace_tax":
	{
		&"facility.palace": ["palace_menu_meet", 0, 0],
		&"palace.grant": ["palace_audience_tax", 2, 2],
		&"confirm": ["palace_tax_confirm", 1],
		&"info.card": ["palace_certificate", -1],
	},
	&"guild": {&"facility.guild": ["guild_menu", -1]},
	&"church": {&"facility.church": ["church_menu", -1]},
	&"fortune": {&"facility.fortune": ["fortune_menu", -1]},
}
const FACILITY_SCREENS: Array[String] = [
	"market",
	"market_sell",
	"pub",
	"pub_recruit",
	"pub_waitress",
	"pub_all",
	"pub_survey",
	"shipyard",
	"harbor_survey",
	"harbor_nocrew_survey",
	"harbor_wage_survey",
	"harbor_nosail_survey",
	"supplyport_survey",
	"shipyard_order_survey",
	"shipyard_misc_survey",
	"shipyard_sell_survey",
	"shipyard_deal_survey",
	"shipyard_figurehead_survey",
	"market_invest_survey",
	"pub_full_survey",
	"pub_broke_survey",
	"pub_gamble_survey",
	"lodge",
	"bank",
	"palace",
	"guild",
	"church",
	"fortune",
	"lodge_person",
	"guild_tasks",
	"fortune_career",
	"fortune_life",
	"fortune_love",
	"fortune_mates",
	"guild_nation",
	"palace_power",
	"palace_tax",
	"palace_privateer",
	"palace_defect",
	"palace_gold",
	"palace_ship"
]

var _output: String
var _port: int = 0
var _screen: String = "port"
var _sizes: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(2560, 1440)]
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _main: GameMain
## 盘点模式（*_survey）已拍张数，作文件名序号。
var _survey_index: int = 0
## 日内时刻（每 tick 20 分钟，24 = 08:00、36 = 12:00）；-1 为夹具默认。海上光照预设随它换。
var _tick: int = -1
## 界面皮肤：默认 hd；b 为像素皮肤，供与 HD 版式对比（UI-14）。
var _skin: StringName = &"hd"
## 窗口只在主屏右下角露出这么多像素（主导 11-20：整窗在屏外会被 macOS 挂起）；0 为不挪。
var _corner: int = 0


func _initialize() -> void:
	create_timer(180.0, true, false, true).timeout.connect(func() -> void: ToolQuit.quit(self, 3))
	_output = OS.get_user_data_dir().path_join("hd-ui-shots")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index + 1 < args.size():
		var value: String = args[index + 1]
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
			"--port":
				_port = value.to_int()
			"--screen":
				_screen = value
			"--tick":
				_tick = value.to_int()
			"--skin":
				_skin = StringName(value)
			"--corner":
				_corner = value.to_int()
			"--release":
				# 发布配置：只认发布美术（art_release 特性），与 RC 包同一套素材。
				if value == "1":
					ArtResolver.feature_probe = _release_feature
					ViewSet.feature_probe = _release_feature
					UiSkin.feature_probe = _release_feature
			"--sizes":
				_sizes.clear()
				for part: String in value.split(","):
					_sizes.append(
						Vector2i(part.get_slice("x", 0).to_int(), part.get_slice("x", 1).to_int())
					)
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	# 主导 11-18：拍图窗口不抢焦点（配合命令行 --position 把窗口放到屏幕外）。
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_to_corner()
	_run.call_deferred()


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


func _run() -> void:
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	if not _data.is_empty():
		main.content_directory = _data
	var data: GameData = GameData.load_from(main.content_directory)
	main.injected_data = data
	if _screen in ["title", "save"]:
		# 标题与读档走真实标题流程：等标题菜单出来截图；读档按“读取进度”进存读档列表再截。
		root.add_child(main)
		_main = main
		await _title_screens()
		ToolQuit.quit(self, 0)
		return
	# 标题画面直接退出流程，之后由夹具自建会话进入指定阶段。
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(message: String) -> void: push_error(message)
	)
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	_main = main
	var events: EventBus = EventBus.new()
	events.emitted.connect(main._event)
	# 酒馆各屏载入剧情目录（主导 11-19 酒-11：发现物卡要写真实名称与说明，名称表在剧情目录里）。
	var story_dir: String = _data if _screen.begins_with("pub") else ""
	var session: GameSession = GameSession.new(data, main.interaction, events, story_dir)
	# 与正式开局同一路径：标题模板状态 → 选第一位主角（若昂）→ NewGameFlow.commit。
	session.reset_title()
	var hero_id: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	main.session = session
	main.presentation.attach_session(session)
	var state: GameState = session.ctx.state
	state.player.money = 12345
	state.calendar.year_offset = 21
	state.calendar.month = 4
	state.calendar.day = 21
	if _tick >= 0:
		state.calendar.tick = _tick
	if session.ctx.services.economy.cargo_ships().is_empty():
		# 夹具状态没有在役船时补一艘（合成状态，只为进入买进与海上画面，不代表开局配置）。
		var fleet: FleetService = session.ctx.services.fleet
		var uid: int = fleet.acquire_ship_at(0, 0, false, &"fixture")
		print("NK2_HD_FIXTURE_SHIP uid=%d prepared=%s" % [uid, fleet.prepare_ship(uid, 0, 50)])
		# 合成补给：让海上顶栏的粮食、淡水条有内容可看（约占货舱三分之一、四分之一）。
		var hold: int = session.ctx.state.ship(uid).cargo_capacity
		for inventory: ShipInventory in session.ctx.state.inventories:
			if inventory.ship_uid == uid:
				inventory.food = hold / 3
				inventory.water = hold / 4
				# 主角任这艘补上的船的船长：舰队栏取旗舰船长的头像，船长为 -1 时头像框是空的。
				inventory.captain_id = hero_id
	CaptureShipyard.prepare(_screen, session, _port)
	if _screen == "harbor_nosail_survey":
		# 合成（码-02）：船队里的船都在外港待交付（activity 2），没有在役船可出航。
		for member: FleetShip in state.player_fleet().ships:
			var idle: FleetShip = session.ctx.services.fleet.descriptor(member.ship_uid)
			if idle != null:
				idle.activity = 2
	if _screen == "supplyport_survey":
		# 合成（码-06）：站在第一个补给港（普通港之后的港序号），只为进补给港菜单的“命名”。
		for location: PortLocation in state.port_locations:
			if NationDomain.ordinal(data, location.id) >= NationDomain.REGULAR_PORTS:
				_port = location.id
				break
		print("NK2_HD_SUPPLY_PORT ", _port)
	if _screen == "market_sell":
		# 合成货物：第一艘在役船装两种货，只为进入卖出列表与数量画面。
		var cargo: ShipInventory = state.inventories[0]
		cargo.cargo_goods_ids[0] = 0
		cargo.cargo_amounts[0] = 30
		cargo.cargo_goods_ids[1] = 1
		cargo.cargo_amounts[1] = 12
	if _screen == "palace_privateer":
		# 合成：海盗名声够发私掠许可证。
		for record: HeroFame in state.hero_fame:
			record.piracy = maxi(record.piracy, 3000)
	if _screen == "palace_defect":
		state.person(state.player.hero_id).nation_id = 1
	if _screen in ["palace_gold", "palace_ship"]:
		# 合成：本国王宫有资金援助与赠船额度，船队有空闲船长。
		for nation: NationState in state.nations:
			if nation.id == state.person(state.player.hero_id).nation_id:
				nation.capital_port_id = _port
				nation.gold_aid_thousands = 5
				nation.aid_ship_count = 1
				nation.aid_ship_type_id = 1
		# 赠船要有空闲船长：放一位非主角人物进伙伴名单当大副（同测试 prepare_gift）。
		for person: Person in state.persons:
			if person != null and person.id != state.player.hero_id and person.id > 0:
				state.party.person_ids[0] = person.id
				person.post = Person.Post.FIRST_MATE
				break
	if _screen == "pub_full_survey":
		# 酒-02（主导 11-20）：满员一句由伙伴（参谋，大副优先）说，夹具放一位大副核对说话人。
		for person: Person in state.persons:
			if person != null and person.id != hero_id and person.id > 0:
				state.party.person_ids[0] = person.id
				person.post = Person.Post.FIRST_MATE
				break
	if _screen in ["pub_recruit", "pub_all", "pub_survey"]:
		# 合成：定稿帧 Q12 的数——魅力 72（气氛 24，不到 30 先问）、发展 700（每人 40 金币，来了 24 人）。
		state.person(hero_id).charm = 72
		state.port(_port).commerce = 700
		# 合成：船上空位 36（Q12 的数），上限取来人数 24，拨到 20 时滑条不顶到右端。
		for member: FleetShip in state.player_fleet().ships:
			var desc: FleetShip = session.ctx.services.fleet.descriptor(member.ship_uid)
			if desc != null:
				state.ship(member.ship_uid).crew_capacity = desc.crew + 36
			break
		# 问句卡左放参谋头像：放一位非主角人物进伙伴名单当大副（同 fortune_mates）。
		for person: Person in state.persons:
			if person != null and person.id != hero_id and person.id > 0:
				state.party.person_ids[0] = person.id
				person.post = Person.Post.FIRST_MATE
				break
	if _screen == "pub_full_survey":
		# 合成：每条船满员（酒-02“水手现在够用了”）。
		for member: FleetShip in state.player_fleet().ships:
			var full: FleetShip = session.ctx.services.fleet.descriptor(member.ship_uid)
			if full != null:
				full.crew = maxi(full.crew, 20)
				state.ship(member.ship_uid).crew_capacity = full.crew
	if _screen == "pub_broke_survey":
		# 合成：身上没钱（酒-02 老板“金币不够了”）；船上留空位。
		state.player.money = 0
	if _screen == "harbor_wage_survey":
		# 合成（码-01）：名册槽 0 大副（忠诚高，问话的参谋），槽 1 一位伙伴忠诚 12、性格低两位 3
		# （R(4-3)=R(1) 必中）、工资 10 档（现薪 100 → 新薪 110）；白天进码头不抽守卫随机。
		var placed: int = 0
		for person: Person in state.persons:
			if person == null or person.id == hero_id or person.id <= 0:
				continue
			state.party.person_ids[placed] = person.id
			state.party.wages_tens[placed] = 10
			if placed == 0:
				person.post = Person.Post.FIRST_MATE
				person.loyalty = 90
			else:
				person.post = Person.Post.UNASSIGNED
				person.loyalty = 12
				person.affinity_group = 3
			placed += 1
			if placed == 2:
				break
		print("NK2_HD_WAGE candidates=", RosterRules.auto_captain_candidates(state))
	if _screen in ["harbor_survey", "shipyard_sell_survey", "shipyard_figurehead_survey"]:
		# 合成（码-04 对定稿帧 15，主导 11-20）：三条船、不同船型，取名后船名下写船型小字；舱位各不相同、都没满。
		var harbor_fleet: FleetService = session.ctx.services.fleet
		for slot: int in [1, 2]:
			var kinds: Array[int] = [5, 7]
			var type_id: int = kinds[slot - 1]
			var added: int = harbor_fleet.acquire_ship_at(type_id, slot, false, &"fixture")
			harbor_fleet.prepare_ship(added, 0, 50)
		var names: Array[String] = ["圣若昂号", "白鸥号", "信天翁号"]
		var index: int = 0
		for member: FleetShip in state.player_fleet().ships:
			var named: Ship = state.ship(member.ship_uid)
			if named != null and index < names.size():
				named.custom_name = names[index]
				index += 1
	if (
		_screen
		in [
			"harbor_survey",
			"harbor_nocrew_survey",
			"shipyard_sell_survey",
			"shipyard_figurehead_survey"
		]
	):
		# 合成（码头盘点）：每条在役船 20 名水手、食水够半年多，能出航。
		var room: Array[int] = [120, 60, 200]
		var ship_index: int = 0
		for inventory: ShipInventory in state.inventories:
			var crewed: FleetShip = session.ctx.services.fleet.descriptor(inventory.ship_uid)
			if crewed == null:
				continue
			crewed.crew = 20
			# 食水按全舰队合计除以水手数算天数（每人每天 1）：三船合计粮食约 190 天、淡水约 186 天（定稿帧 14 的数）。
			# 三条船的食水、资材、炮弹各不相同（主导 11-20：给用户看的图三行别一模一样）。
			var food: Array[int] = [4000, 3600, 3800]
			var water: Array[int] = [3900, 3500, 3760]
			var materials: Array[int] = [10, 5, 5]
			var shot: Array[int] = [20, 10, 0]
			var at: int = ship_index % food.size()
			inventory.food = food[at]
			inventory.water = water[at]
			inventory.materials = materials[at]
			inventory.ammunition = shot[at]
			var hull: Ship = state.ship(inventory.ship_uid)
			if hull != null:
				# 码-04 数量卡要有得补：舱位比已用多 120、60、200（三条船各不相同）。
				hull.cargo_capacity = (
					TradeRules.used_space(inventory) + room[ship_index % room.size()]
				)
				ship_index += 1
		print("NK2_HD_HARBOR_GATE ", HarborSailFlow.checklist(session.ctx))
	if _screen == "harbor_nocrew_survey":
		# 合成：再补一条没有水手的船（码-03 不可出航：缺水手落到具体船）。
		var fleet: FleetService = session.ctx.services.fleet
		var extra: int = fleet.acquire_ship_at(0, 1, false, &"fixture")
		# 主导 11-20：给船取名，提示写成“白鸥号没有水手”，不用同名船编号。
		var gull: Ship = state.ship(extra)
		if gull != null:
			gull.custom_name = "白鸥号"
		print("NK2_HD_FIXTURE_SHIP uid=%d prepared=%s" % [extra, fleet.prepare_ship(extra, 0, 50)])
		print("NK2_HD_HARBOR_GATE ", HarborSailFlow.checklist(session.ctx))
	if _screen == "pub_survey":
		# 合成：第一艘船上已有 20 名水手（解雇数量卡有得减）。
		for member: FleetShip in state.player_fleet().ships:
			var crewed: FleetShip = session.ctx.services.fleet.descriptor(member.ship_uid)
			if crewed != null:
				crewed.crew = 20
				state.ship(member.ship_uid).crew_capacity = crewed.crew + 36
			break
		# 合成：酒馆里三位航海者（闲聊名单）、三处已发现的发现物（讲述见闻）、两件礼物类道具（赠送礼物）。
		var placed: int = 0
		for person: Person in state.persons:
			if placed >= 3:
				break
			if person == null or person.id == hero_id or person.id <= 0:
				continue
			if person.post == Person.Post.FIRST_MATE or person.fleet_link != Person.FleetLink.NONE:
				continue
			person.port_id = _port
			person.pub_visible = true
			person.fleet_interaction_eligible = true
			placed += 1
		var found: int = 0
		for site: DiscoveryState in state.discoveries:
			if found < 3 and not site.excluded:
				site.discovered = true
				found += 1
		var gifts: Array[int] = []
		for row: Dictionary in session.ctx.data.table(&"items"):
			var item_id: int = row.get("id", -1)
			var item: ItemDef = session.ctx.data.item(item_id)
			if item != null and item.category in [10, 11] and gifts.size() < 2:
				gifts.append(item.id)
		for index: int in state.party.item_ids.size():
			if not gifts.is_empty() and state.party.item_ids[index] == -1:
				state.party.item_ids[index] = gifts.pop_front()
		# 合成：本港女侍的调查委托已到期（酒-13 调查结果），好感拉满免得被拒。
		for npc: PubNpc in state.pub_npcs:
			if npc.port_id == _port:
				npc.investigation_target = 1
				npc.investigation_class = 0
				npc.investigation_days = 0
				npc.favor = 100
		print("NK2_HD_FIXTURE_PUB persons=%d discoveries=%d" % [placed, found])
	if _screen == "palace_tax":
		# 合成：现金够缴免税证（平民按爵位算的件数多）。
		state.player.money = maxi(state.player.money, 1000000)
	if _screen == "fortune_mates":
		# 合成伙伴：开局船队里没有伙伴，朋友运是灰项；放一位非主角人物进伙伴名单，只为拍选伙伴与签文卡。
		for person: Person in state.persons:
			if person != null and person.id != state.player.hero_id and person.id > 0:
				state.party.person_ids[0] = person.id
				print("NK2_HD_FIXTURE_MATE id=%d" % person.id)
				break
	if _screen == "shipyard":
		# 合成损伤：让修理有报价（约剩四分之三耐久），只为进入修理确认画面。
		for member: FleetShip in state.player_fleet().ships:
			var desc: FleetShip = session.ctx.services.fleet.descriptor(member.ship_uid)
			if desc != null:
				desc.durability = desc.max_durability * 3 / 4
	match _screen:
		"port", "story", "name":
			var city: CityService = session.ctx.services.city
			city._walk = CityWalkRules.enter(data.city_map(_port), _port)
			CityActorFlow.initialize(session.ctx, city._walk)
			state.world.current_port_id = _port
			main.switch_stage(GameFlow.Phase.PORT)
		"sea", "sea_menu":
			var port: PortDef = data.port(_port)
			var player: Fleet = state.player_fleet()
			state.world.current_port_id = -1
			if port != null:
				player.world_x = port.world_x
				player.world_y = port.world_y
			var world: WorldService = session.ctx.services.world
			world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
			main.switch_stage(GameFlow.Phase.SEA)
		_ when _screen in FACILITY_SCREENS:
			var walk_city: CityService = session.ctx.services.city
			walk_city._walk = CityWalkRules.enter(data.city_map(_port), _port)
			CityActorFlow.initialize(session.ctx, walk_city._walk)
			state.world.current_port_id = _port
			main.switch_stage(GameFlow.Phase.PORT)
		_:
			push_error("未知画面：" + _screen)
			ToolQuit.quit(self, 2)
			return
	if _screen == "sea_menu":
		# 与生产同一菜单规格（CommandMenuFlow.menu），经 GameInteraction 打开海上“指令”。
		var spec: MenuSpec = CommandMenuFlow.menu(session.ctx, &"sea.menu28")
		var ask: Callable = func() -> void: await main.interaction.choose(spec)
		ask.call()
	if _screen == "story":
		_story(hero_id)
	if _screen == "name":
		# A3 T7 名称输入卡：经 GameInteraction 弹出补给港命名（与船名、援助船同一张卡）。
		var naming: Callable = func() -> void:
			await main.interaction.input_name(TextRef.ui("harbor.name"), 8)
		naming.call()
	if _screen == "bank":
		# 定稿帧 08 的示例账：现金 2 金块 4,580 金币、欠款 3,000 金币。爵位取 1：开局爵位 0 时
		# 欠 3,000 已过信用门槛（113 拒贷），拍不到输入区；爵位 1 时可再贷 8,000。
		state.player.money = 24580
		state.player.bank_hundreds = -30
		state.player.bank_remainder = 0
		for fame: HeroFame in state.hero_fame:
			if fame.id == state.player.hero_id:
				fame.rank = 1
	if _screen in FACILITY_SCREENS:
		await _facility(session.ctx, StringName(_screen))
		ToolQuit.quit(self, 0)
		return
	for size: Vector2i in _sizes:
		await _resize(size)
		await _shot("%s_%dx%d" % [_screen, size.x, size.y])
		var hud: GameHud = main.presentation.hud
		print(
			(
				"NK2_HD_FLEET face=%s rect=%s"
				% [hud.fleet_bar.portrait.texture, hud.fleet_bar.portrait.get_global_rect()]
			)
		)
	ToolQuit.quit(self, 0)


func _title_screens() -> void:
	var ui: GameUi = _main.ui
	var wanted: StringName = &"app.title"
	for step: int in 900:
		await process_frame
		var ready: bool = ui.is_menu_ready() or (ui.active and is_instance_valid(ui._slot_list))
		if not ready or ui.menu_id != wanted:
			continue
		if not ui._buttons.is_empty():
			ui._buttons[0].grab_focus()
		if wanted == &"app.title" and _screen == "save":
			_fixture_saves()
			# 第 0 项为“读取进度”（TitleFlow 选项顺序）。
			ui._buttons[0].pressed.emit()
			wanted = &"app.load"
			continue
		for size: Vector2i in _sizes:
			await _resize(size)
			await _shot("%s_%dx%d" % [_screen, size.x, size.y])
		return
	push_error("没有等到%s画面" % _screen)


## 剧情对话框：经剧情演出层打开左立绘窗口、插图 ev2_0，说话人与原版台词一句。
## set_speaker 是演出层将来要调的接口，这里由夹具代调，展示最终版式。
func _story(hero_id: int) -> void:
	var overlay: StoryOverlay = _main.story.presenter as StoryOverlay
	overlay.begin_event("fixture", StoryPresenterBase.TIER_B, false)
	overlay.show_illustration(&"story:ev2_0", &"cut", 0.0)
	overlay.open_window(2, [2])
	overlay.show_portrait(2, hero_id)
	var art: ArtResolver = ArtResolver.new(_main.content_directory)
	_main.text_box.set_speaker(
		_main.ui.label(TextRef.ui("hero.%d" % hero_id)), UiSkinHd.hero_face(art, hero_id)
	)
	var line: FormattedText = _main.ui.format_text(TextRef.of(&"dos-zh:SNR5.MES:byte:00000518"))
	var speak: Callable = func() -> void: await _main.text_box.present(line)
	speak.call()
	_main.text_box.tick(10.0)


## 读档列表用的合成存档：写进内存后端（不碰玩家的 user:// 存档目录），四个槽各在不同港口、日期。
func _fixture_saves() -> void:
	var data: GameData = _main.injected_data
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	var plans: Array[Array] = [[0, 21, 4, 21], [1, 21, 7, 2], [2, 22, 0, 16], [3, 23, 2, 8]]
	for index: int in plans.size():
		var plan: Array = plans[index]
		var session: GameSession = GameSession.new(data, _main.interaction, EventBus.new())
		session.reset_title()
		var hero_id: int = data.selectable_heroes()[0]["id"]
		session.ctx.state.player.hero_id = hero_id
		session.ctx.state.meta.hero = hero_id
		NewGameFlow.commit(session)
		var state: GameState = session.ctx.state
		state.world.current_port_id = plan[0]
		# 存档摘要的港名取主角所在港。
		state.person(hero_id).port_id = plan[0]
		state.calendar.year_offset = plan[1]
		state.calendar.month = plan[2]
		state.calendar.day = plan[3]
		var error: Error = store.save(SaveStore.SLOTS[index], SaveData.capture(state, 1 + index))
		print("NK2_HD_FIXTURE_SAVE %s %s" % [SaveStore.SLOTS[index], error_string(error)])
	_main.session.save_store = store


func _facility(ctx: FlowContext, screen: StringName) -> void:
	var facility: StringName = &"market" if screen == &"market_sell" else screen
	if String(screen).contains("_") and screen != &"market_sell":
		facility = StringName(String(screen).get_slice("_", 0))
	if screen == &"supplyport_survey":
		facility = &"supply_port"
	var runner: Callable = func() -> void: await FacilityMenuFlow.run(ctx, facility, _port)
	runner.call()
	var table: Dictionary = STAGES.get(screen, CaptureShipyard.STAGES.get(screen, {}))
	var stages: Dictionary = table.duplicate(true)
	var ui: GameUi = _main.ui
	for step: int in 600:
		await process_frame
		# 问候与菜单同屏（不等按键）时不翻走，台词留在对白框里，与真实画面一致（A3 通-02）。
		var menu_up: bool = ui.active and ui.is_menu_ready()
		var survey: bool = String(screen).ends_with("_survey")
		if _main.text_box.active and not menu_up:
			_main.text_box.tick(10.0)
			print("NK2_HD_TEXT ", _main.text_box.rendered.replace("\n", " "))
			if survey:
				await _survey_shot("text")
			_main.text_box.advance()
			continue
		if _main.text_box.active:
			_main.text_box.tick(10.0)
		if not ui.active or not ui.is_menu_ready():
			continue
		var key: StringName = ui.menu_id if ui._kind == &"menu" else ui._kind
		if not stages.has(key):
			print("NK2_HD_SKIP ", key)
			if survey:
				await _survey_shot(String(key))
			ui.submit(Choice.cancel())
			continue
		var stage: Array = stages[key]
		if not stage.is_empty() and stage[0] is Array:
			# 同一菜单按顺序取下一个阶段；用完就停在最后一个。
			var queue: Array = stage
			stage = queue[0]
			if queue.size() > 1:
				queue.pop_front()
		print(
			(
				"NK2_HD_MENU %s title=%s parent=%s panel=%s scroll=%s buttons=%d"
				% [
					key,
					ui._title.text,
					ui._title.get_parent().name,
					ui._panel.get_global_rect(),
					ui._scroll.get_global_rect(),
					ui._buttons.size()
				]
			)
		)
		var focus: int = stage[2] if stage.size() > 2 else 0
		if ui._kind == &"number" and stage.size() > 3 and is_instance_valid(ui._number):
			var amount: int = stage[3]
			ui._number.value = amount
		if ui._kind == &"name" and is_instance_valid(ui._edit) and stage[1] is String:
			# 名称输入卡：先填好要取的名字再拍（码-06）。
			var typed: String = stage[1]
			ui._edit.text = typed
		if ui._kind == &"menu" and focus < ui._buttons.size():
			ui._buttons[focus].grab_focus()
		for size: Vector2i in _sizes:
			await _resize(size)
			for frame: int in 4:
				await process_frame
			# 改窗口尺寸会重排菜单、丢焦点：重新落到要拍的那行（灰项纸签跟着重新摆）。
			if ui._kind == &"menu" and focus < ui._buttons.size():
				ui._buttons[focus].release_focus()
				ui._buttons[focus].grab_focus()
			if ui._kind == &"pick" and stage.size() > 2:
				# 名单拍图前把焦点移到第 focus 行（船-13 帧 25 停在独角兽）。
				A3Screens.of(ui).pick_list._focus_row(focus)
			await _shot("%s_%dx%d" % [stage[0], size.x, size.y])
			for button: Button in ui._buttons:
				print(
					(
						"NK2_HD_ROW %s disabled=%s alpha=%s rect=%s"
						% [
							button.text,
							button.disabled,
							button.modulate.a,
							button.get_global_rect()
						]
					)
				)
		if is_instance_valid(ui._facility_back):
			var back: Button = ui._facility_back
			print("NK2_HD_BACK %s rect=%s icon=%s" % [back.text, back.get_global_rect(), back.icon])
		if ui._kind == &"name" and is_instance_valid(ui._edit):
			ui._accept_edit()
			continue
		var answer: int = stage[1]
		if answer == -2:
			ui.submit(Choice.cancel())
			continue
		if answer < 0:
			return
		# 菜单按真实按钮作答，选项值（如船的 uid）由界面自己给出。
		if ui.item_bag.visible and answer < ui.item_bag._cards.size():
			# 送礼道具格（酒-12）：按第 answer 张实物卡作答。
			ui.item_bag._cards[answer].pressed.emit()
		elif ui._kind == &"menu" and answer < ui._buttons.size():
			ui._buttons[answer].pressed.emit()
		elif A3Screens.of(ui).supply_table.visible:
			# 码-04 补给表：第 answer 个选项（0 为装上／卸下页签，其后每格一项）。
			var supply: SupplyTableSpec = A3Screens.of(ui).supply_table.spec()
			ui.submit(Choice.answer(supply.options[answer].value))
		elif ui._kind == &"pick":
			# 名单的第 answer 行（行值如人物 ID 由名单给出）。
			var pick: PickListSpec = A3Screens.of(ui).pick_list.spec()
			ui.submit(Choice.answer(pick.options[answer].value))
		else:
			ui.submit(Choice.answer(answer))
	push_error("设施流程没有走到最后一个截图阶段")


## 盘点模式：按出现顺序编号，每个尺寸各拍一张（不改窗口尺寸时就是当前一档）。
func _survey_shot(what: String) -> void:
	_survey_index += 1
	var size: Vector2i = Vector2i(root.get_visible_rect().size)
	var ui: GameUi = _main.ui
	var view: FacilityView = ui.facility_view
	print(
		(
			"NK2_HD_SURVEY %d %s ui.active=%s kind=%s panel=%s dialogue=%s box=%s"
			% [
				_survey_index,
				what,
				ui.active,
				ui._kind,
				ui._panel.visible if is_instance_valid(ui._panel) else null,
				view.dialogue.visible,
				_main.text_box.visible
			]
		)
	)
	await _shot("survey_%02d_%s_%dx%d" % [_survey_index, what.replace(".", "_"), size.x, size.y])


## --corner：把窗口挪到主屏右下角，只露出 _corner 像素见方的一角。
func _to_corner() -> void:
	if _corner <= 0:
		return
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())
	DisplayServer.window_set_position(usable.end - Vector2i(_corner, _corner))
	print(
		(
			"NK2_HD_WINDOW pos=%s size=%s usable=%s"
			% [DisplayServer.window_get_position(), DisplayServer.window_get_size(), usable]
		)
	)


## 改窗口尺寸后等视口真的变成这个尺寸、界面按新倍率重排后再拍（主导 11-19：首档曾拍到旧尺寸的排版）。
func _resize(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	_to_corner()
	for frame: int in 240:
		await process_frame
		if Vector2i(root.get_visible_rect().size) == size:
			break
	if Vector2i(root.get_visible_rect().size) != size:
		push_warning("窗口没能改到 %s（现为 %s）" % [size, root.get_visible_rect().size])
	for frame: int in 6:
		await process_frame
	if is_instance_valid(_main) and is_instance_valid(_main.ui):
		_main.ui._layout()


func _shot(label: String) -> void:
	# 海上地形约第 45 帧才就绪（海图会话查明），30 帧会拍到载入遮罩；海上画面等 90 帧。
	# 待 Hd2dSeaView.presentation_ready 信号合入后改为等就绪再拍。
	var frames: int = 90 if _screen in ["sea", "sea_menu", "name"] else 30
	for frame: int in frames:
		await process_frame
	var image: Image = root.get_texture().get_image()
	var path: String = _output.path_join(label + ".png")
	image.save_png(path)
	print("NK2_HD_SHOT %s size=%s path=%s" % [label, image.get_size(), path])
	# 顶栏图标位（屏幕坐标），供对比图附的局部放大图描框核对对齐。
	var bar: HdTopBar = _main.ui.facility_view.hd_bar
	if not _main.ui.facility_view.visible:
		bar = _main.presentation.hud.top_bar
	var slots: Array[String] = []
	for slot: Rect2 in bar.icon_slots():
		var rect: Rect2 = Rect2(bar.global_position + slot.position, slot.size)
		slots.append("%d,%d,%d,%d" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y])
	var frame: Rect2 = bar.get_global_rect()
	print(
		(
			"NK2_HD_TOPBAR %s bar=%d,%d,%d,%d slots=%s"
			% [
				label,
				frame.position.x,
				frame.position.y,
				frame.size.x,
				frame.size.y,
				";".join(slots)
			]
		)
	)
