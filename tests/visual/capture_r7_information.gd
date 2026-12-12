# gdlint: disable=max-returns,max-file-lines
# 验收：无（R7情报五档GPU截图夹具；非业务、硬件或用户视觉验收）。
# 输入前提逐项失败即退出；按root单文件所有权保持五族、输入和全文证据在同一夹具。
# 用法：godot --path <repo> --rendering-method gl_compatibility
# --script res://tests/visual/capture_r7_information.gd -- --data <本次内容目录> --outpath <目录>
# 可选 --family goods|discoveries|discovery_card；--size指定以下五档之一。
# 默认五族×五档；捕获真实流程菜单，存档摘要复用R6的合成SaveMenuSpec。
extends "res://tests/visual/capture_r6_lists.gd"

const INFORMATION_FAMILIES: Array[String] = [
	"goods", "discoveries", "discovery_card", "waitress", "save_summary"
]
const SIZES: Array[Dictionary] = [
	{
		"name": "windows_1280",
		"pixels": Vector2i(1280, 720),
		"density": 1.0,
		"points": Vector2i(1280, 720)
	},
	{
		"name": "windows_2400",
		"pixels": Vector2i(2400, 1080),
		"density": 1.0,
		"points": Vector2i(2400, 1080)
	},
	{
		"name": "windows_1920",
		"pixels": Vector2i(1920, 1080),
		"density": 1.0,
		"points": Vector2i(1920, 1080)
	},
	{
		"name": "retina_1280pt_2x",
		"pixels": Vector2i(2560, 1440),
		"density": 2.0,
		"points": Vector2i(1280, 720)
	},
	{
		"name": "phone_844pt_3x",
		"pixels": Vector2i(2532, 1170),
		"density": 3.0,
		"points": Vector2i(844, 390)
	}
]
const HELPER: String = "res://core/rules/world/discovery_presentation.gd"
var _only_family: String = ""
var _only_size: String = ""
var _session: GameSession
var _menus: Dictionary[String, MenuSpec] = {}
var _payload: Dictionary = {}
var _waitress_state: GameState
var _information_state: GameState
var _finished: bool = false
var _stage: String = "initialize"
var _ellipsis_proofs: Dictionary[int, Dictionary] = {}
var _managed_touch_proofs: Dictionary[int, Dictionary] = {}


func _initialize() -> void:
	# SceneTree自身持有定时器；即使某个await协程因脚本异常停止，也必须及时退出。
	create_timer(120.0, true, false, true).timeout.connect(_timed_out)
	_output = OS.get_user_data_dir().path_join("r7-information-shots")
	_directory = OS.get_environment("NEWKOUKAI2_DATA")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var argument: String = args[index]
		if (
			argument not in ["--outpath", "--data", "--family", "--size"]
			or index + 1 >= args.size()
		):
			push_error("未知参数或缺值：" + argument)
			quit(2)
			return
		index += 1
		match argument:
			"--outpath":
				_output = args[index]
			"--data":
				_directory = args[index]
			"--family":
				_only_family = args[index]
			"--size":
				_only_size = args[index]
		index += 1
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_MINIMIZED
	_run.call_deferred()


func _run() -> void:
	_stage = "input_preconditions"
	if DisplayServer.get_name() == "headless" or _directory.is_empty():
		_reject("必须使用真实GPU和显式本次构建内容目录")
		return
	if not _only_family.is_empty() and _only_family not in INFORMATION_FAMILIES:
		_reject("未知情报截图族")
		return
	var matching_size: bool = _only_size.is_empty()
	for size: Dictionary in SIZES:
		matching_size = matching_size or size.name == _only_size
	if not matching_size:
		_reject("未知截图档位")
		return
	if (
		not ResourceLoader.exists(HELPER)
		or not DirAccess.dir_exists_absolute(_directory.path_join("text/ui"))
	):
		_reject("DiscoveryPresentation或本次text/ui缺失；禁止回退旧说明或虚构映射")
		return
	var helper: GDScript = load(HELPER)
	if not helper.has_method(&"project"):
		_reject("DiscoveryPresentation.project尚未到位")
		return
	if not await _capture_specs():
		return
	_stage = "capture_waitress_spec"
	if not await _capture_waitress():
		return
	var saves: SaveMenuSpec = _save_spec()
	saves.id = &"fixture.r7.save_summary"
	saves.title = TextRef.ui("menu.app.load")
	saves.cancellable = true
	_menus["save_summary"] = saves
	_payload["save_summary"] = {
		"source": "R6._save_spec固定24槽/长名字/等级/港口/日期/100小时起的时长",
		"business_save_written": false,
		"localized_keys": ["ui:save.duration", "ui:save.timestamp", "ui:save.summary_rows"]
	}
	if DirAccess.make_dir_recursive_absolute(_output) != OK:
		_reject("无法创建输出目录")
		return
	_text = TextService.load_from(_directory.path_join("text"))
	_text.set_locale(&"zh_Hans")
	_canvas = SubViewport.new()
	_canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_canvas)
	var expected: int = 0
	for size: Dictionary in SIZES:
		if not _only_size.is_empty() and size.name != _only_size:
			continue
		for family: String in INFORMATION_FAMILIES:
			if not _only_family.is_empty() and family != _only_family:
				continue
			expected += 1
			_stage = "%s/%s" % [family, size.name]
			await _capture_information(family, size)
	var passed: bool = _results.size() == expected and expected > 0
	for item: Dictionary in _results:
		passed = passed and item.passed
	var report: Dictionary = {
		"passed": passed,
		"cases": _results,
		"expected_cases": expected,
		"data": _directory,
		"payload": _payload,
		"adapter": RenderingServer.get_video_adapter_name(),
		"display_driver": DisplayServer.get_name(),
		"godot": Engine.get_version_info(),
		"fixture_sha256": PackFiles.sha256("res://tests/visual/capture_r7_information.gd"),
		"base_fixture_sha256": PackFiles.sha256("res://tests/visual/capture_r6_lists.gd"),
		"helper_sha256": PackFiles.sha256(HELPER),
		"data_manifest_sha256": PackFiles.sha256(_directory.path_join("manifest.json")),
		"event_index_sha256": PackFiles.sha256(_directory.path_join("events/index.json")),
		"ui_hans_sha256": PackFiles.sha256(_directory.path_join("text/ui/zh_hans.json")),
		"ui_hant_sha256": PackFiles.sha256(_directory.path_join("text/ui/zh_hant.json")),
		"font_config_sha256": PackFiles.sha256("res://content/fonts/font_config.json"),
		"boundary":
		(
			"真实InfoMenuFlow与GameUi；固定货物和发现flags为显式合成状态，"
			+ "名称和原说明来自本次StoryCatalog；原卡图像缺色表仍保留未绑定提示，不假造图片；"
			+ "Retina/手机为离屏模拟，非真机或用户视觉验收"
		)
	}
	var file: FileAccess = FileAccess.open(_output.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		_reject("无法写report.json")
		return
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	print(
		(
			"R7_INFORMATION_CAPTURE "
			+ JSON.stringify({"count": _results.size(), "passed": passed, "output": _output})
		)
	)
	_canvas.queue_free()
	_session = null
	_waitress_state = null
	_information_state = null
	await process_frame
	_finished = true
	quit(0 if passed else 1)


func _capture_specs() -> bool:
	_stage = "capture_information_specs"
	var data: GameData = GameData.load_from(_directory)
	if data == null:
		_reject("本次GameData无效")
		return false
	var interaction: ScriptedInteraction = ScriptedInteraction.new([], _reject)
	_session = GameSession.new(data, interaction, EventBus.new(), _directory)
	if not _session.reset_title():
		_reject("本次初始状态或StoryCatalog无效")
		return false
	var state: GameState = _session.ctx.state
	_information_state = state
	state.world.current_port_id = -1
	var active: Array[FleetShip] = SupplyRules.active(state)
	var goods_ids: PackedInt32Array = data.ids(&"goods")
	if state.player_fleet() == null or state.ships.is_empty() or goods_ids.size() < 5:
		_reject("本次状态没有主角船队、既有船实例或五种商品")
		return false
	var added_inventory: bool = false
	if active.is_empty():
		# 初始模板尚未执行新开局业务，没有任何inventory；只在本截图状态装配显式合成货船。
		# 船实例取内容已有首船，不新造船型/数值，不执行造船或开局流程。
		var fleet: Fleet = state.player_fleet()
		var desc: FleetShip
		var used_slots: Array[int] = []
		for candidate: FleetShip in fleet.ships:
			used_slots.append(candidate.slot)
			if desc == null and candidate.slot >= 0 and candidate.slot < ShipRules.ACTIVE_CAPACITY:
				desc = candidate
		if desc == null:
			var free_slot: int = -1
			for slot: int in ShipRules.ACTIVE_CAPACITY:
				if slot not in used_slots:
					free_slot = slot
					break
			if free_slot < 0:
				_reject("合成货载没有合法空船槽，禁止重复slot")
				return false
			desc = FleetShip.new()
			desc.slot = free_slot
			desc.uid = state.alloc_uid()
			fleet.ships.append(desc)
		# 复用已有槽的UID/slot；其原链接无有效实例时才用本次已有首船模板。
		var source: Ship = state.ship(desc.ship_uid) if desc.ship_link == "ship" else null
		if source == null:
			source = state.ships[0]
		desc.ship_link = "ship"
		desc.ship_uid = source.uid
		desc.raw_ship_index = source.slot
		desc.crew = source.crew_capacity
		var definition: ShipTypeDef = data.ship_type(source.type_id)
		if definition == null:
			_reject("货船模板缺合法船型定义")
			return false
		desc.durability = definition.base_durability
		desc.max_durability = definition.base_durability
		desc.rudder = definition.base_rudder
		desc.sails = definition.base_sails
		desc.cannons = source.cannon_capacity
		desc.activity = 1
		if ShipRules.inventory(state, desc.ship_uid) == null:
			var inventory_slots: Array[int] = []
			for existing: ShipInventory in state.inventories:
				inventory_slots.append(existing.slot)
			var free_slot: int = -1
			for slot: int in ShipRules.INSTANCE_CAPACITY:
				if slot not in inventory_slots:
					free_slot = slot
					break
			if free_slot < 0:
				_reject("合成货载没有合法空库存槽")
				return false
			var injected: ShipInventory = ShipInventory.new()
			injected.slot = free_slot
			injected.uid = state.alloc_uid()
			injected.ship_uid = desc.ship_uid
			# Schema条件：有captain时delivery必须为-1；截图空指派明确使用两个-1。
			injected.captain_id = -1
			injected.delivery_port_id = -1
			injected.crew_health = 100
			injected.cargo_goods_ids.assign([-1, -1, -1, -1, -1])
			injected.cargo_amounts.assign([0, 0, 0, 0, 0])
			state.inventories.append(injected)
			added_inventory = true
		active = SupplyRules.active(state)
	var inventory: ShipInventory = ShipRules.inventory(state, active[0].ship_uid)
	if (
		inventory == null
		or inventory.cargo_goods_ids.size() < 5
		or inventory.cargo_amounts.size() < 5
	):
		_reject("本次真实船库存不足五货位")
		return false
	var cargo: Array[Dictionary] = []
	for index: int in 5:
		inventory.cargo_goods_ids[index] = goods_ids[index]
		inventory.cargo_amounts[index] = 11 * (index + 1)
		cargo.append(
			{
				"slot": index,
				"goods_id": goods_ids[index],
				"quantity": inventory.cargo_amounts[index]
			}
		)
	var context: StoryTextContext = _session.ctx.services.story.runner.text_context
	if context.colony_names.is_empty() or context.colony_descriptions.is_empty():
		_reject("本次StoryCatalog缺原发现物名/说明映射；请先重建内容")
		return false
	var changed: Array[Dictionary] = []
	var target_id: int = -1
	for site: DiscoveryState in state.discoveries:
		if (
			not data.has_id(&"discoveries", site.id)
			or not context.colony_names.has(site.id)
			or not context.colony_descriptions.has(site.id)
		):
			continue
		if target_id < 0:
			target_id = site.id
		var before_flags: Dictionary = {
			"rumor": site.rumor, "discovered": site.discovered, "excluded": site.excluded
		}
		# 标题模板的100地点全为excluded；本截图显式构造已可展示状态，不伪称自然发现。
		# 目录绑定和GameData定义仍是硬前提，id/content均不改。
		site.excluded = false
		site.rumor = true
		site.discovered = true
		changed.append(
			{
				"id": site.id,
				"content": site.content,
				"before_flags": before_flags,
				"rumor": true,
				"discovered": true,
				"excluded": site.excluded
			}
		)
		if changed.size() == 12:
			break
	if target_id < 0:
		_reject("本次状态没有已绑定原名和说明的可展示发现地点")
		return false
	# 截图载荷仍须符合模型身份与外键约束；不能只因UI流程暂未读到坏字段就继续。
	var roundtrip: GameState = state.duplicate_state()
	if roundtrip == null:
		_reject("情报合成货载/发现标志未通过模型回读")
		return false
	interaction._answers.assign(
		[
			{"expect": "fleet.information", "choose": 5},
			{"expect": "fleet.information.goods", "cancelled": true},
			{"expect": "fleet.information", "choose": 6},
			{"expect": "fleet.information.discoveries", "choose": target_id},
			{"expect": "fleet.information.discovery", "cancelled": true},
			{"expect": "fleet.information.discoveries", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true}
		]
	)
	var before: Dictionary = state.to_dict()
	var result: FlowResult = await InfoMenuFlow.run(_session.ctx)
	if (
		result.kind != FlowResult.Kind.OK
		or interaction.remaining() != 0
		or not interaction.mismatches.is_empty()
		or state.to_dict() != before
	):
		_reject("情报菜单捕获未按真实流程无副作用完成")
		return false
	for menu: MenuSpec in interaction.menus:
		if menu.id == &"fleet.information.goods":
			_menus["goods"] = menu
		elif menu.id == &"fleet.information.discoveries":
			_menus["discoveries"] = menu
		elif menu.id == &"fleet.information.discovery":
			_menus["discovery_card"] = menu
	if _menus.size() != 3:
		_reject("本次InfoMenuFlow尚未产生全部三族菜单")
		return false
	var card: InfoPanelSpec = _menus["discovery_card"] as InfoPanelSpec
	if card == null or card.fields.is_empty() or card.title.id == &"ui:world.discovery":
		_reject("本次InfoMenuFlow尚未接入原卡说明投影")
		return false
	for option: MenuOption in _menus["discoveries"].options:
		if option.label.id == &"ui:world.discovery":
			_reject("发现物列表仍是未绑定占位，拒绝伪造原名截图")
			return false
	_payload = {
		"source": "GameSession.reset_title + 本夹具显式状态注入，再实际InfoMenuFlow.run捕获",
		"cargo_ship_uid": inventory.ship_uid,
		"cargo_inventory_added_as_synthetic_fixture": added_inventory,
		"cargo_inventory_record": inventory.to_dict(),
		"cargo": cargo,
		"changed_discoveries": changed,
		"card_site_id": target_id,
		"after_flow_state_unchanged": true
	}
	return true


func _capture_information(family: String, size: Dictionary) -> void:
	var pixels: Vector2i = size.pixels
	var points: Vector2i = size.points
	var density: float = size.density
	_canvas.size = pixels
	UiScale.configure(density, 100, Vector2(pixels))
	await process_frame
	_theme = Theme.new()
	_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	_theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(_theme, ArtResolver.new(_directory))
	Diagnostics.clear()
	var host: GameUi = GameUi.new()
	host.text_service = _text
	# 与main同一引用转换链；绑定此局部state/data，宿主释放后解除闭包，不持反向ctx引用。
	var state: GameState = _waitress_state if family == "waitress" else _information_state
	if state == null or _session == null or _session.data == null:
		_reject("截图源状态或内容已释放")
		return
	var data: GameData = _session.data
	host.reference_resolver = func(ref: TextRef) -> TextRef:
		return PresentationRefs.resolve(ref, state, data)
	_canvas.add_child(host)
	host._root.theme = _theme
	_composite_host = host
	if family == "waitress":
		_open_pub(host)
	var spec: MenuSpec = _menus[family]
	host.choose(spec)
	await _settle()
	_managed_touch_proofs.clear()
	await _probe_managed_touch_extensions(host, spec)
	var controller: FrameScrollController = (
		host._slot_list._frame_scroll
		if is_instance_valid(host._slot_list)
		else (
			host._table_panel._frame_scroll
			if is_instance_valid(host._table_panel)
			else host._frame_scroll
		)
	)
	controller.art = ArtResolver.new(_directory)
	var first: Button = _first_whole_button(controller)
	if first == null and is_instance_valid(host._facility_back):
		first = host._facility_back
	if first != null:
		first.grab_focus()
	await _settle()
	_ellipsis_proofs.clear()
	await _probe_intentional_ellipsis(host, first)
	RenderingServer.force_draw(false)
	var item: Dictionary = _geometry(controller)
	var auxiliary: Dictionary = _host_presentation()
	var count: int = 0
	var clip: Rect2 = Rect2(Vector2.ZERO, Vector2(pixels))
	var ancestor: Node = controller.scroll
	while ancestor != null:
		if ancestor is Control and (ancestor as Control).clip_contents:
			clip = clip.intersection((ancestor as Control).get_global_rect())
		ancestor = ancestor.get_parent()
	for row: Control in controller.rows():
		if (
			row is Button
			and row.is_visible_in_tree()
			and row.modulate.a > 0
			and clip.grow(0.05).encloses(row.get_global_rect())
		):
			count += 1
	var name: String = "information_%s_%s" % [family, size.name]
	var image: Image = _canvas.get_texture().get_image()
	var gpu: bool = image != null and not image.is_empty() and image.get_size() == pixels
	var ui_pixels: Dictionary = await _panel_visibility_probe(host._panel, image)
	var saved: bool = false
	var probe: Dictionary = {"valid": false}
	if gpu:
		var raw_path: String = _output.path_join(name + "_raw.png")
		var raw_saved: bool = image.save_png(raw_path) == OK
		var normalized: Image = image.duplicate() as Image
		normalized.resize(points.x, points.y, Image.INTERPOLATE_LANCZOS)
		var path: String = _output.path_join(name + ".png")
		var normal_saved: bool = normalized.save_png(path) == OK
		saved = raw_saved and normal_saved
		item.merge(
			{
				"raw_path": raw_path,
				"raw_sha256": PackFiles.sha256(raw_path) if raw_saved else "",
				"path": path,
				"sha256": PackFiles.sha256(path) if normal_saved else ""
			}
		)
		probe = _pixel_probe(image, controller.frame.get_global_rect())
	item.merge(
		{
			"family": family,
			"name": name,
			"pixels": [pixels.x, pixels.y],
			"normalized_pixels": [points.x, points.y],
			"density": density,
			"menu_id": String(spec.id),
			"visible_button_rows": count,
			"host": auxiliary,
			"pixel_probe": probe,
			"diagnostics": Diagnostics.history(),
			"ui_pixels": ui_pixels,
			"intentional_ellipsis_proofs": _ellipsis_proofs.values(),
			"managed_touch_extension_proofs": _managed_touch_proofs.values(),
			"passed":
			(
				item.valid
				and auxiliary.valid
				and probe.valid
				and ui_pixels.valid
				and gpu
				and saved
				and first != null
			)
		}
	)
	_results.append(item)
	host.release_for_quit()
	host.reference_resolver = Callable()
	for child: Node in _canvas.get_children():
		_canvas.remove_child(child)
		child.queue_free()
	_composite_host = null
	await _settle()


## 外层滚动行和固定附属按钮拥有不同裁切所有者；不把透明屏外行当成固定按钮。
func _host_presentation() -> Dictionary:
	if not is_instance_valid(_composite_host):
		return {"valid": true, "applicable": false}
	var host: GameUi = _composite_host
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(_canvas.size)).grow(0.05)
	var border: Rect2 = host._panel.get_global_rect().grow(0.05)
	var presentation: Dictionary = _row_presentation(host._frame_scroll)
	var valid: bool = presentation.valid and safe.encloses(host._panel.get_global_rect())
	var entries: Array[Dictionary] = []
	for button: Button in _host_buttons(host):
		var scrolling: bool = host._scroll.is_ancestor_of(button)
		var shown: bool = button.is_visible_in_tree() and button.modulate.a > 0.0
		var hit: Rect2 = button.get_meta(&"facility_hit_rect", button.get_global_rect())
		var touch: bool = (
			hit.size.x + 0.05 >= 44.0 * UiScale.device_factor
			and hit.size.y + 0.05 >= 44.0 * UiScale.device_factor
		)
		var clip: Rect2 = _clip_after_ancestors(button).grow(0.05)
		var enclosed: bool = border.encloses(button.get_global_rect()) and border.encloses(hit)
		var index: int = host._buttons.find(button)
		var managed: Dictionary = _managed_touch_proofs.get(index, {"valid": false})
		var hit_accessible: bool = clip.encloses(hit)
		if (
			not hit_accessible
			and scrolling
			and shown
			and button.has_meta(&"facility_hit_rect")
			and managed.valid
			and clip.encloses(button.get_global_rect())
			and safe.encloses(hit)
			and enclosed
		):
			# 仅实际Viewport触屏注入证明过的扩展带可越过原生GUI裁切；不靠meta矩形自证。
			hit_accessible = true
		var row_valid: bool
		if not scrolling or shown:
			# 固定按钮必须始终可见；任何实际显示/命中区域都完整落在安全区和所有裁切内。
			row_valid = shown and enclosed and hit_accessible and touch
		else:
			# 键盘仍可把屏外行重新揭示，但当前透明行不能偷取鼠标/触屏或拥有焦点。
			row_valid = (
				not button.has_focus()
				and (
					not button.is_visible_in_tree()
					or button.mouse_filter == Control.MOUSE_FILTER_IGNORE
				)
			)
		valid = valid and row_valid
		entries.append(
			{
				"path": String(button.get_path()),
				"text": button.text,
				"role": "scrolling_row" if scrolling else "fixed_auxiliary",
				"shown": shown,
				"alpha": button.modulate.a,
				"mouse_filter": button.mouse_filter,
				"rect": _rect(button.get_global_rect()),
				"hit_rect": _rect(hit),
				"effective_clip": _rect(clip),
				"enclosed_by_host_panel": enclosed,
				"touch_44pt": touch,
				"managed_touch_extension": managed,
				"valid": row_valid
			}
		)
	return {
		"valid": valid,
		"applicable": true,
		"real_choose_host": String(host.get_path()),
		"outer_scroll_allowed": host._scroll_allowed(),
		"panel_rect": _rect(host._panel.get_global_rect()),
		"panel_in_safe_viewport": safe.encloses(host._panel.get_global_rect()),
		"all_host_rows": presentation,
		"classified_host_buttons": entries
	}


func _clip_after_ancestors(control: Control) -> Rect2:
	var clip: Rect2 = DisplayLayout.safe_rect(Vector2(_canvas.size))
	var node: Node = control.get_parent()
	while node != null:
		if node is Control and (node as Control).clip_contents:
			clip = clip.intersection((node as Control).get_global_rect())
		node = node.get_parent()
	return clip


## FrameScrollController经GameUi._input自管理扩大热区；用真实viewport输入确认裁切外扩展带。
func _probe_managed_touch_extensions(host: GameUi, spec: MenuSpec) -> void:
	if not host._scroll_allowed():
		return
	var targets: Array[int] = []
	for index: int in host._buttons.size():
		var button: Button = host._buttons[index]
		if button.disabled:
			continue
		# 可见行数会因footer热区间距减少；实际滚动到每个原选项后再核边缘。
		button.grab_focus()
		await _settle()
		host._frame_scroll.refresh()
		await _settle()
		if not button.has_meta(&"facility_hit_rect") or button.modulate.a == 0.0 or button.disabled:
			continue
		var hit: Rect2 = button.get_meta(&"facility_hit_rect")
		var clip: Rect2 = _clip_after_ancestors(button)
		if clip.grow(0.05).encloses(button.get_global_rect()) and not clip.grow(0.05).encloses(hit):
			targets.append(index)
	if targets.is_empty():
		return
	var answers: Array[Choice] = []
	var collect: Callable = func(choice: Choice) -> void: answers.append(choice)
	host.answered.connect(collect)
	for index: int in targets:
		var valid: bool = true
		var samples: Array[Dictionary] = []
		for horizontal: float in [-0.49, 0.0, 0.49]:
			host.choose(spec)
			await _settle()
			# choose复用ScrollContainer；上一样本的滚动值不是新菜单的初始前提。
			host._scroll.scroll_vertical = 0
			host._frame_scroll.refresh()
			await _settle()
			var button: Button = host._buttons[index]
			button.grab_focus()
			host._frame_scroll.reveal(button)
			await _settle()
			host._frame_scroll.refresh()
			await _settle()
			var hit: Rect2 = button.get_meta(&"facility_hit_rect")
			var clip: Rect2 = _clip_after_ancestors(button)
			var top: bool = hit.position.y < clip.position.y - 0.05
			var bottom: bool = hit.end.y > clip.end.y + 0.05
			var y: float = hit.position.y + 1.0 if top else hit.end.y - 1.0
			var point: Vector2 = Vector2(
				hit.get_center().x + horizontal * 44.0 * UiScale.device_factor, y
			)
			var applicable: bool = (
				(top or bottom) and hit.has_point(point) and not clip.has_point(point)
			)
			var selected: Button = host._frame_scroll.button_at(point)
			var mapped: bool = selected == button
			var input_state: Dictionary = _managed_input_state(host, button, point, selected)
			answers.clear()
			var touch: InputEventScreenTouch = InputEventScreenTouch.new()
			touch.index = 71
			touch.position = point
			touch.pressed = true
			_canvas.push_input(touch, true)
			await process_frame
			touch = InputEventScreenTouch.new()
			touch.index = 71
			touch.position = point
			touch.pressed = false
			_canvas.push_input(touch, true)
			await _settle()
			var answered: bool = (
				answers.size() == 1
				and not answers[0].cancelled
				and answers[0].value == spec.options[index].value
			)
			valid = valid and applicable and mapped and answered
			samples.append(
				{
					"point": [point.x, point.y],
					"outside_native_clip": not clip.has_point(point),
					"inside_managed_hit": hit.has_point(point),
					"button_at_matches": mapped,
					"input_state_before_press": input_state,
					"answer_count": answers.size(),
					"expected_value": spec.options[index].value,
					"actual_value": answers[0].value if answers.size() == 1 else -1,
					"correct_single_touch_submission": answered
				}
			)
		_managed_touch_proofs[index] = {
			"valid": valid,
			"option_index": index,
			"samples": samples,
			"method": "SubViewport.push_input real ScreenTouch press/release outside native clip",
			"scope": "three points across central44pt width in missing top/bottom extension band",
			"boundary": "证明自管理输入可越clip；不声称相邻重叠热区的全矩形归属或实体触屏已验收"
		}
	host.answered.disconnect(collect)
	# 探针只回答展示宿主，不连接业务flow；恢复原菜单供既有几何/像素门和25图截图。
	host.choose(spec)
	await _settle()
	host._scroll.scroll_vertical = 0
	host._frame_scroll.refresh()
	await _settle()


func _managed_input_state(
	host: GameUi, button: Button, point: Vector2, selected: Button
) -> Dictionary:
	var controller: FrameScrollController = host._frame_scroll
	var hints: Array[Dictionary] = []
	for hint: Button in [controller.up, controller.down]:
		hints.append(
			{
				"name": hint.name,
				"visible": hint.is_visible_in_tree(),
				"rect": _rect(hint.get_global_rect()),
				"contains_point":
				hint.is_visible_in_tree() and hint.get_global_rect().has_point(point)
			}
		)
	var footer: Button = controller.footer
	var footer_hit: Rect2 = footer.get_meta(&"facility_hit_rect", footer.get_global_rect())
	return {
		"active": host.active,
		"host_allowed": host._scroll_allowed(),
		"controller_allowed": controller.allowed(),
		"button_id": button.get_instance_id(),
		"selected_id": selected.get_instance_id() if selected != null else 0,
		"button_visible": button.is_visible_in_tree(),
		"button_alpha": button.modulate.a,
		"button_disabled": button.disabled,
		"button_has_focus": button.has_focus(),
		"button_rect": _rect(button.get_global_rect()),
		"scroll_rect": _rect(host._scroll.get_global_rect()),
		"scroll_vertical": host._scroll.scroll_vertical,
		"controller_owns_scroll": controller.scroll == host._scroll,
		"controller_owns_row":
		button.get_parent() == controller.column and button in controller.rows(),
		"footer_rect": _rect(footer.get_global_rect()),
		"footer_hit": _rect(footer_hit),
		"footer_hit_contains_point": footer_hit.has_point(point),
		"hints": hints
	}


## 只允许正式单列表格的有意省略；其他缺字、裁高、占位或普通文本溢出继续拒绝。
func _measure(control: Control) -> Dictionary:
	var measured: Dictionary = super._measure(control)
	if not measured.valid and control is Label and _ellipsis_proofs.has(control.get_instance_id()):
		var proof: Dictionary = _ellipsis_proofs[control.get_instance_id()]
		if not proof.get("valid", false) or not measured.has("inner"):
			measured["intentional_ellipsis_rejected"] = proof
			return measured
		var inner: Array = measured.inner
		var missing: Array = measured.missing_glyphs
		var inner_width: float = inner[0]
		var inner_height: float = inner[1]
		var height: float = measured.text_height
		var natural_width: float = measured.natural_width
		if (
			proof.valid
			and missing.is_empty()
			and not measured.placeholder
			and inner_height + 0.5 >= height
			and natural_width > inner_width
		):
			measured["valid"] = true
			measured["intentional_ellipsis"] = proof
	return measured


func _probe_intentional_ellipsis(host: GameUi, restore_focus: Button) -> void:
	if not is_instance_valid(host._table_panel):
		return
	var list: ListPanel = host._table_panel
	for button: Button in list._all_buttons:
		if button.get_child_count() != 1 or button.disabled:
			continue
		var cells: Control = button.get_child(0) as Control
		if cells == null or cells.get_child_count() != 1 or not cells.get_child(0) is Label:
			continue
		var label: Label = cells.get_child(0) as Label
		var basic: Dictionary = super._measure(label)
		if basic.valid or label.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
			continue
		button.grab_focus()
		await _settle()
		_ellipsis_proofs[label.get_instance_id()] = await _probe_detail(list, button, label)
	if is_instance_valid(restore_focus):
		restore_focus.grab_focus()
		await _settle()
		list._detail.scroll_vertical = 0
		await _settle()


func _probe_detail(list: ListPanel, button: Button, cell: Label) -> Dictionary:
	var detail: Label = list.selected_text
	var viewport: ScrollContainer = list._detail
	var full: String = cell.text
	viewport.scroll_vertical = 0
	await _settle()
	var exact: bool = (
		cell.tooltip_text == full and button.tooltip_text == full and detail.text == full
	)
	var font_size: int = detail.get_theme_font_size(&"font_size")
	var font: Font = detail.get_theme_font(&"font")
	if font == null:
		return {"valid": false, "reason": "detail_font_missing"}
	var floor_ok: bool = font_size >= 12.0 * UiScale.device_factor
	var untrimmed: bool = (
		detail.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING
		and detail.visible_characters == -1
		and detail.max_lines_visible == -1
		and detail.lines_skipped == 0
		and not detail.clip_text
		and detail.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
	)
	var clip: Rect2 = viewport.get_global_rect().intersection(_clip_after_ancestors(detail))
	var viewport_safe: bool = _clip_after_ancestors(viewport).grow(0.5).encloses(
		viewport.get_global_rect()
	)
	var bar: VScrollBar = viewport.get_v_scroll_bar()
	var limit: float = maxf(0.0, bar.max_value - bar.page)
	var reachable: bool = true
	var missing: Array[int] = []
	var first_line: Rect2
	var last_line: Rect2
	var first_y: float = INF
	var last_y: float = -INF
	var tail: String = ""
	var printable: int = 0
	for index: int in full.length():
		if full[index].strip_edges().is_empty():
			continue
		printable += 1
		var code: int = full.unicode_at(index)
		if not font.has_char(code) and code not in missing:
			missing.append(code)
		# 真实Label排版返回字符框，不按字号猜最后一行或只检查源字符串缓存。
		var local: Rect2 = detail.get_character_bounds(index)
		if not local.has_area():
			reachable = false
			continue
		var global: Rect2 = Rect2(detail.global_position + local.position, local.size)
		var lower: float = maxf(0.0, global.end.y - clip.end.y)
		var upper: float = minf(limit, global.position.y - clip.position.y)
		reachable = (
			reachable
			and lower <= upper + 0.5
			and global.position.x + 0.5 >= clip.position.x
			and global.end.x <= clip.end.x + 0.5
		)
		if local.position.y < first_y - 0.5:
			first_y = local.position.y
			first_line = local
		elif absf(local.position.y - first_y) <= 0.5:
			first_line = first_line.merge(local)
		if local.position.y > last_y + 0.5:
			last_y = local.position.y
			last_line = local
			tail = full[index]
		elif absf(local.position.y - last_y) <= 0.5:
			last_line = last_line.merge(local)
			tail += full[index]
	var first_global: Rect2 = Rect2(detail.global_position + first_line.position, first_line.size)
	var start_clear: bool = first_line.has_area() and clip.grow(0.5).encloses(first_global)
	viewport.scroll_vertical = roundi(limit)
	await _settle()
	var actual_end: int = viewport.scroll_vertical
	var final_clip: Rect2 = viewport.get_global_rect().intersection(_clip_after_ancestors(detail))
	var last_global: Rect2 = Rect2(detail.global_position + last_line.position, last_line.size)
	var end_clear: bool = last_line.has_area() and final_clip.grow(0.5).encloses(last_global)
	var at_end: bool = absf(actual_end - limit) <= 1.0
	var suffix_exact: bool = not tail.is_empty() and full.strip_edges().ends_with(tail)
	var valid: bool = (
		exact
		and floor_ok
		and untrimmed
		and viewport_safe
		and reachable
		and missing.is_empty()
		and printable > 0
		and start_clear
		and at_end
		and end_clear
		and suffix_exact
	)
	var proof: Dictionary = {
		"valid": valid,
		"cell": String(cell.get_path()),
		"full_text": full,
		"ellipsis_mode": cell.text_overrun_behavior,
		"tooltip_and_detail_exact": exact,
		"detail_font_size": font_size,
		"detail_12pt": floor_ok,
		"detail_untrimmed_wrapped": untrimmed,
		"detail_viewport_safe": viewport_safe,
		"detail_viewport": _rect(final_clip),
		"glyph_count": printable,
		"missing_glyphs": missing,
		"all_glyphs_reachable": reachable,
		"first_line_clear_at_start": start_clear,
		"first_line": _rect(first_global),
		"scroll_limit": limit,
		"actual_scroll_end": actual_end,
		"reached_scroll_end": at_end,
		"last_line": _rect(last_global),
		"last_line_clear_at_end": end_clear,
		"last_line_text": tail,
		"last_line_suffix_exact": suffix_exact
	}
	viewport.scroll_vertical = 0
	await _settle()
	return proof


func _capture_waitress() -> bool:
	if _session == null or _session.data == null or _information_state == null:
		_reject("女侍捕获缺少已初始化内容/信息源状态")
		return false
	# 女侍以同一内容重新构造独立模板，不复制已经注入货载的情报状态，也不共享其rng。
	_waitress_state = GameState.template_state(_session.data)
	if _waitress_state == null:
		_reject("女侍独立模板构造失败")
		return false
	if _waitress_state.pub_npcs.is_empty():
		_reject("本次内容没有可用酒馆NPC")
		return false
	var state: GameState = _waitress_state
	var npc: PubNpc = state.pub_npcs[0]
	if _session.data.port(npc.port_id) == null:
		_reject("合成女侍状态对应港定义缺失")
		return false
	# 仅本夹具状态注入，保留NPC的原id/port/role；不以角色数或业务自然触发作保证。
	npc.eligible = true
	npc.excluded = false
	state.world.current_port_id = npc.port_id
	state.player.money = 100
	var hero: Person = state.person(state.player.hero_id)
	if hero == null:
		_reject("女侍入口缺主角")
		return false
	hero.national_command_modifier = false
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "pub.waitress", "cancelled": true}], _reject
	)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, _session.data, input, events, Services.for_state(state, _session.data, events)
	)
	var expected: Dictionary = state.to_dict()
	expected["player"]["money"] = 90
	var result: FlowResult = await PubWaitressFlow.run(ctx, npc.port_id)
	var payments: int = 0
	for event: GameEvent in events.history():
		if (
			event.type == &"economy.money_changed"
			and event.data.get("source") == &"pub.waitress.entry"
		):
			payments += 1
	if (
		result.kind != FlowResult.Kind.CANCELLED
		or input.remaining() != 0
		or not input.mismatches.is_empty()
		or input.menus.size() != 1
		or state.to_dict() != expected
		or payments != 1
	):
		_reject("女侍入口捕获必须只扣一次10，取消后无其他状态/任务/随机副作用")
		return false
	_menus["waitress"] = input.menus[0]
	_payload["waitress"] = {
		"source": "真实PubWaitressFlow入口/取消；显式eligible当前港与资金100",
		"npc_id": npc.id,
		"port_id": npc.port_id,
		"role_unchanged": npc.role,
		"eligible": true,
		"excluded": false,
		"money_before": 100,
		"money_after": 90,
		"entry_payments": payments,
		"only_money_changed": true,
		"tasks_calendar_rng_unchanged": true
	}
	return true


func _open_pub(host: GameUi) -> void:
	var npc: PubNpc = _waitress_state.pub_npcs[0]
	var port: PortDef = _session.data.port(npc.port_id)
	var location: PortLocation = LookoutFlow.find_port(_waitress_state, npc.port_id)
	var port_caption: String = ""
	if location != null:
		port_caption = location.custom_name
		if port_caption.is_empty():
			port_caption = _text.plain(TextRef.of(StringName(location.name_text_id)))
	var caption: String = _text.plain(TextRef.ui("facility.name.pub"))
	host.facility_view.open_facility(
		ArtResolver.new(_directory),
		&"pub",
		port.tileset_id,
		port_caption,
		caption,
		_text.plain(TextRef.ui("facility.status.date", [1550, 12, 24, 12, 0])),
		_waitress_state.player.money,
		_session.data.key_of(&"ports", npc.port_id),
		_text.plain(TextRef.of(StringName(npc.name_text_id))),
		_text.plain(TextRef.ui("facility.status.money_separator")),
		_text.plain(TextRef.ui("facility.status.heading", [port_caption, caption]))
	)


func _reject(reason: String) -> void:
	_finished = true
	var recent: Array[Dictionary] = []
	for entry: Dictionary in Diagnostics.history():
		if entry.get("level") == &"error":
			recent.append(entry)
			if recent.size() > 8:
				recent.pop_front()
	push_error("R7情报截图前提失败：%s；最近诊断=%s" % [reason, JSON.stringify(recent)])
	quit(2)


func _timed_out() -> void:
	if not _finished:
		push_error("R7情报截图120秒看门狗触发，阶段：" + _stage)
		_finished = true
		quit(2)


## 背景颜色不能冒充情报面板；用同一GPU的面板开/关差分核可见贡献。
func _panel_visibility_probe(panel: Control, visible: Image) -> Dictionary:
	if visible == null or visible.is_empty():
		return {"valid": false, "reason": "missing_visible_image"}
	var area: Rect2i = Rect2i(panel.get_global_rect()).intersection(
		Rect2i(Vector2i.ZERO, visible.get_size())
	)
	panel.hide()
	await _settle()
	RenderingServer.force_draw(false)
	var hidden: Image = _canvas.get_texture().get_image()
	panel.show()
	await _settle()
	if hidden == null or hidden.is_empty() or hidden.get_size() != visible.get_size():
		return {"valid": false, "reason": "missing_hidden_comparison"}
	var samples: int = 0
	var changed: int = 0
	for y: int in range(area.position.y, area.end.y, 2):
		for x: int in range(area.position.x, area.end.x, 2):
			samples += 1
			var a: Color = visible.get_pixel(x, y)
			var b: Color = hidden.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.03:
				changed += 1
	var fraction: float = float(changed) / maxi(1, samples)
	return {
		"valid": fraction >= 0.02,
		"method": "menu_visible_vs_hidden_gpu_difference",
		"region": _rect(Rect2(area)),
		"samples": samples,
		"changed": changed,
		"changed_fraction": fraction,
		"minimum_fraction": 0.02
	}
