# 组合根：平台、内容、会话、交互和视图在此接线。
class_name GameMain
extends Node
signal boot_failed
signal flow_finished(result: FlowResult)
## 默认数据目录；开发运行时可用 --data=<目录> 或环境变量 NEWKOUKAI2_DATA 覆盖（resolve_content_directory）。
const DEFAULT_CONTENT: String = "res://data"
## 进港加载遮罩：管线编译连续这么多帧不再增加才算就绪；最多等这么多帧（_hide_loading_when_stage_ready）。
const STABLE_FRAMES: int = 3
const LOADING_FRAME_CAP: int = 900
## 7 号门：设施名是学者/收藏家，开局剧情里是公爵府、司令部这类府邸。
const RESIDENCE_DOOR: int = 7
## 城市视图的“菜单让位”接口名（线 1 提供；以线 1 通知为准）。
const MENU_YIELD: StringName = &"set_menu_yield"
@export var content_directory: String = DEFAULT_CONTENT
var injected_data: GameData
var injected_interaction: Interaction
var platform: PlatformServices
var session: GameSession
var ui: GameUi
var text_box: GameTextBox
var interaction: GameInteraction
var stage: Node
var settings: AppSettings
var preferences: Dictionary
var presentation: GameUiCoordinator
## A2 海上：快捷环、目标船圈、侦察范围框、“靠港”小钮与海上视图指引层的接线。
var sea_quick: SeaQuickLink
var combat_host: CombatViewHost
var shutdown: GameShutdown
var music: MusicPlayer
var original_sfx: OriginalSfxPlayer
var ui_sfx: UiSfxPlayer
var platform_hook: PlatformNotificationHook
var story: StoryDirector
var autosave_badge: AutosaveBadge
## 短讯卡队列（B1 委托卡起，以后的乙级短讯卡共用）：右上滑入，见 NoticeCards。
var notice_cards: NoticeCards
## 乙级短讯卡的取数（升级、名声、战利品、同盟港、报告报酬、存档、补给耗尽），见 NoticeFeed。
var notice_feed: NoticeFeed = NoticeFeed.new()
## 甲级大事卡（授爵、海战胜利、伙伴加入、俘获敌船）：正中弹出、暂停、排队，见 MajorCards。
var major_cards: MajorCards
var major_feed: MajorFeed = MajorFeed.new()
## 共用地图面板（宝图）。
var map_panel: MapPanel
## hd2d.md §11.2：阶段场景只经 ViewSet 选择；测试可在加入场景树前注入。
var views: ViewSet
var replay: StoryReplay
## C4：会话没装剧情目录时，按数据目录只装说话人表（见 _stage）。
var _fallback_stage: StageResolver
## 剧情说话人名字表（RC-044 配套，#800）；现场剧情与回想重看共用。
var _stages: Node
var _smoke_title: bool = false
## 舞台视图共用的素材解析器：新建要读清单与索引（约 50 毫秒），每次切换舞台都建会造成长帧
## （docs/release/perf.md）。内容目录变了才重建。
var _stage_art: ArtResolver
## 进港加载遮罩的等待状态（_on_loading_frame 每帧推进）。
var _loading_started: int = 0
var _loading_compiled: int = 0
var _loading_stable: int = 0
var _loading_frames: int = 0
## 开局进港的不透明底板（P0“进入游戏卡顿”）：切舞台、搭城、首帧编译的冻结都落在它后面，舞台就绪才和
## loading 文字一起收起。挂在界面根节点、紧贴 loading 之下。
var _curtain: LoadingCurtain
## 开场章题卡（A4④）：盖在加载遮罩上面，舞台就绪后停够时间才收。
var _chapter: OpeningChapterCard


## p0（10-24）：开发运行（非导出模板）且仍是默认目录时，先认 --data=<目录>/--data <目录>，
## 再认环境变量 NEWKOUKAI2_DATA；导出包与显式注入的目录不变。
static func resolve_content_directory(
	current: String, arguments: PackedStringArray, environment: String, exported: bool
) -> String:
	if exported or current != DEFAULT_CONTENT:
		return current
	for index: int in arguments.size():
		var argument: String = arguments[index]
		if argument.begins_with("--data="):
			return argument.trim_prefix("--data=")
		if argument == "--data" and index + 1 < arguments.size():
			return arguments[index + 1]
	return environment if not environment.is_empty() else current


func _ready() -> void:
	content_directory = resolve_content_directory(
		content_directory,
		OS.get_cmdline_user_args(),
		OS.get_environment("NEWKOUKAI2_DATA"),
		OS.has_feature("template")
	)
	print("NK2_BOOT content_directory=%s" % content_directory)
	# DEC-MODERNIZE 现代插句表（RC-054）：随程序交付，正常剧情与回想重看共用。
	PackFiles.mount_catalog(StoryPresentation.PACK_ROOT)
	StoryModernInserts.rows = StoryModernInserts.load_from(StoryReplay.MODERN_INSERTS)
	if platform == null:
		platform = (
			MobilePlatformServices.new()
			if OS.has_feature("mobile")
			else DesktopPlatformServices.new()
		)
	_smoke_title = "--smoke-title" in OS.get_cmdline_user_args()
	# 输入诊断（RC-063、RC-247）与逐帧日志（门槛④），默认关。
	DiagTools.install(get_tree().root)
	if views == null:
		views = ViewSet.from_environment()
	shutdown = GameShutdown.new()
	add_child(shutdown)
	shutdown.configure(self)
	platform_hook = PlatformNotificationHook.new()
	platform_hook.setup(platform, shutdown.request_quit)
	add_child(platform_hook)
	_stages = Node.new()
	add_child(_stages)
	get_viewport().size_changed.connect(_layout_stage)
	settings = AppSettings.new(UserDirSaveBackend.new(AppSettings.DIRECTORY, [AppSettings.NAME]))
	preferences = settings.load_settings()
	music = MusicPlayer.new()
	music.data_root = content_directory
	add_child(music)
	original_sfx = OriginalSfxPlayer.new()
	original_sfx.data_root = content_directory
	add_child(original_sfx)
	var original_sfx_enabled: bool = preferences["original_sfx"]
	original_sfx.set_enabled(original_sfx_enabled)
	platform_hook.audio_pause_callback = func(paused: bool) -> void:
		music.set_paused(paused)
		original_sfx.set_paused(paused)
	shutdown.prepared.connect(original_sfx.stop)
	shutdown.prepared.connect(music.stop)
	ui_sfx = UiSfxPlayer.new()
	add_child(ui_sfx)
	shutdown.prepared.connect(ui_sfx.stop)
	_apply_volume()
	var window_settings: Dictionary = preferences["window"]
	var previous_window: Dictionary = window_settings.duplicate(true)
	preferences["window"] = platform.apply_startup_window(window_settings)  # 命令行指定项不被偏好盖掉
	if window_settings != previous_window and settings.save_settings(preferences) != OK:
		Diagnostics.warn(&"app.preferences_save_failed")
	var percent: int = preferences.get("ui_scale_percent", 100)
	UiScale.configure(UiScale.detected_device(), percent)
	_apply_quality()
	ui = GameUi.new()
	ui.platform = platform
	add_child(ui)
	text_box = GameTextBox.new()
	add_child(text_box)
	presentation = GameUiCoordinator.new()
	presentation.platform = platform
	add_child(presentation)
	presentation.configure(
		ui, text_box, settings, preferences, content_directory, ArtResolver.new(content_directory)
	)
	sea_quick = SeaQuickLink.attach(presentation)
	_curtain = LoadingCurtain.new()
	presentation.loading.add_sibling(_curtain)
	presentation.loading.get_parent().move_child(_curtain, presentation.loading.get_index())
	_chapter = OpeningChapterCard.new()
	presentation.loading.add_sibling(_chapter)
	_chapter.set_art(presentation.resolver)
	_chapter.closed.connect(_chapter_closed)
	presentation.preferences_changed.connect(_preferences_changed)
	presentation.quit_prompt.ui_sound.connect(ui_sfx.play)
	presentation.quit_confirmed.connect(platform_hook.suspend_and_quit)
	platform_hook.back_handler = presentation.handle_back
	platform_hook.close_handler = presentation.leave_game.request_close
	ui.ui_sound.connect(ui_sfx.play)
	presentation.preferences_panel.ui_sound.connect(ui_sfx.play)
	presentation.help_panel.ui_sound.connect(ui_sfx.play)
	interaction = GameInteraction.new(ui, text_box)
	interaction.toast = sea_quick.toast
	interaction.pick_cue = sea_quick.pick_cue
	interaction.settings_panel = presentation.preferences_panel
	presentation.preferences_panel.save_source = _save_settings
	presentation.preferences_panel.save_apply = _apply_save_setting
	var portraits: DialogPortraits = DialogPortraits.new()
	add_child(portraits)
	portraits.resolver = ArtResolver.new(content_directory)
	portraits.text_box = text_box
	portraits.anchor = _dialog_anchor
	portraits.plate_style = _dialog_plate_style
	portraits.muted = _portrait_muted
	ui.facility_view.page_token = text_box.page_token
	portraits.speaker_changed.connect(ui.facility_view.set_dialog_speaker)
	portraits.narrating_changed.connect(ui.facility_view.set_narrating)
	portraits.narrating_changed.connect(_narration_clear.unbind(1))
	# RC-175：换成没有头像的说话人（侍从、港口官员）时像章收起，正文同样要还回位置。
	portraits.speaker_changed.connect(_narration_clear.unbind(3))
	interaction.portraits = portraits
	interaction.portrait_key = _dialog_portrait_key
	interaction.facility_cue = _facility_cue
	interaction.cue_label = _cue_label
	# B2（11-02，现代化）：进港自动存档成功时右下角短时角标。
	autosave_badge = AutosaveBadge.new()
	add_child(autosave_badge)
	autosave_badge.set_art(ArtResolver.new(content_directory))
	autosave_badge.dialog_rect = _open_dialog_rect
	notice_cards = NoticeCards.new()
	add_child(notice_cards)
	notice_cards.set_art(ArtResolver.new(content_directory))
	# 开场章题卡在场时短讯（“已自动存档”等）先等，进港后再出。
	notice_cards.blocked = func() -> bool: return text_box.active or ui.active or _chapter.is_open()
	notice_cards.avoid = _notice_avoid
	notice_cards.covered = func() -> bool: return ui.sea_landing.showing_card()
	notice_cards.box = func() -> Rect2: return text_box.panel_rect() if text_box.active else Rect2()
	ui.sea_encounter.box = notice_cards.box
	text_box.at_sea = func() -> bool: return presentation.view is SeaViewBase
	if presentation.hud != null:
		var menu: SeaMenu = presentation.hud.sea_menu
		presentation.overlay.picture_toggled.connect(func(shown: bool) -> void: menu.quiet = shown)
	notice_cards.more_text = func(n: int) -> String: return ui.label(TextRef.ui("notice.more", [n]))
	interaction.hold_text = notice_cards.centered_busy
	major_cards = MajorCards.new()
	add_child(major_cards)
	major_cards.set_art(ArtResolver.new(content_directory))
	# 剧情进行中也先等：剧情换页之间对话框会短暂收起，不能趁这时弹出、吃掉玩家的确认键。
	major_cards.blocked = func() -> bool:
		return text_box.active or ui.active or (story != null and story.active)
	major_cards.pause = presentation._pause_travel
	major_cards.hint_text = func() -> String: return ui.label(TextRef.ui("notice.major.continue"))
	map_panel = MapPanel.new()
	map_panel.art = ArtResolver.new(content_directory)
	add_child(map_panel)
	interaction.map_panel = map_panel
	presentation.map_open = map_panel.is_open
	presentation.menu_yield = _menu_yield
	ui.facility_view.gamble.labeler = ui.label
	interaction.presenting.connect(ui.facility_view.gamble.observe)
	# #204：剧情演出层叠在当前舞台上，不随阶段切换舞台；导演组件按事件分发。
	story = StoryDirector.new()
	add_child(story)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.cue_label = _cue_label
	story.setup(overlay, text_box, ArtResolver.new(content_directory))
	# C4 第 4 步：室内剧情的立绘按时段乘色，与设施店员同一规则（底图层算好交给演出层）。
	FacilityStoryBackdrop.of(presentation).tint_changed.connect(overlay.set_light_tint)
	story.set_skip_label(ui.label(TextRef.ui("story.skip")))
	story.music_cue.connect(music.play_cue)
	story.music_cue_ended.connect(music.end_cue)
	interaction.story = story
	# #220：回想画廊。解锁记录是本机偏好（与设置同目录、独立文件），不写入存档。
	var unlocks: StoryGalleryStore = StoryGalleryStore.new(
		UserDirSaveBackend.new(AppSettings.DIRECTORY, [StoryGalleryStore.NAME])
	)
	story.gallery = unlocks
	story.session_of = func() -> GameSession: return session
	story.backdrop_key = FacilityStoryBackdrop.of(presentation).key_for
	replay = StoryReplay.new()
	add_child(replay)
	var replay_overlay: StoryOverlay = StoryOverlay.new()
	replay_overlay.cue_label = _cue_label
	replay_overlay.solo_always = true
	replay_overlay.canvas_layer = HdTitleScreen.LAYER + 1
	replay.setup(replay_overlay, text_box, ArtResolver.new(content_directory))
	replay.cue_for = _replay_cue
	replay.fallback_backdrop = _replay_backdrop
	replay.presenter.set_skip_label(ui.label(TextRef.ui("story.skip")))
	var gallery: StoryGallery = StoryGallery.new()
	gallery.setup(unlocks, replay)
	gallery.ui_sound.connect(ui_sfx.play)
	presentation.attach_gallery(gallery)
	presentation.step_input_waiting = interaction.is_waiting_step_input
	presentation.leave_game.queue_action = interaction.queue_step_action
	interaction.presenting.connect(presentation.leave_game.note_question)
	presentation.leave_game.suspend_point = suspend_point
	combat_host = CombatViewHost.new()
	combat_host.views = views
	add_child(combat_host)
	presentation.combat_host = combat_host
	# HD 海战把炮声对到火光、命中声对到落点：效果音先经海战视图排队，再按动画时间点播放。
	original_sfx.deferrer = combat_host.take_sfx
	combat_host.sfx_sink = original_sfx.apply_event
	ui.menu_requested.connect(_menu_requested)
	boot.call_deferred()


## 背包“使用”藏宝图（core ItemUseFlow._map）：画宝图，等玩家关掉后 wait_continue 才返回。
func _open_map_fragment(fragment: Dictionary) -> void:
	if map_panel == null or session == null:
		return
	var column: int = fragment.get("column", 0)
	var row: int = fragment.get("row", 0)
	map_panel.data = session.data
	map_panel.open_treasure(column, row)


## 情报第 9 项海港地图（core InfoMenuFlow._harbor_map）：整张城市图、现行设施名与玩家站位，只读。
## A2（主导 11-12 定②）：港内命令列展开时城市镜头把主角让到画面左 1/4、收起挪回；接口由线 1 的城市视图提供，
## 没有时（线 1 的 PR 未合入、或当前舞台不是城市）什么都不做。
func _menu_yield(open: bool) -> void:
	# 舞台根下的 View 才是城市视图（interaction.city_view）；海上等其他舞台为 null，不调。
	var view: Node = interaction.city_view if interaction != null else null
	if is_instance_valid(view) and view.has_method(MENU_YIELD):
		view.call(MENU_YIELD, open)


func _open_harbor_map() -> void:
	if map_panel == null or session == null or session.ctx.services.city == null:
		return
	var walk: CityWalkState = session.ctx.services.city.get_walk_state()
	if walk == null or walk.map == null:
		return
	# 发布包不含原版图块集，底图走现代美术路径（tools/hd2d/build_harbor_tiles.py 派生）。
	var id: StringName = StringName("hd2d:harbor_map:tileset_%d" % walk.map.tileset_id)
	var texture: Texture2D = (
		map_panel.art.resolve(id, &"hd2d") as Texture2D if map_panel.art != null else null
	)
	var tiles: Image = texture.get_image() if texture != null else null
	map_panel.data = session.data
	var goals: Array[int] = TaskGoal.strip_targets(session.ctx)
	# A2 城市 07：卷轴标题同情报第 9 项“海港地图”。
	map_panel.title = ui.label(InformationText.menu(InfoMenuFlow.OFFSETS[InfoMenuFlow.HARBOR_MAP]))
	map_panel.footer = ui.label(TextRef.ui("harbor_map.footer"))
	map_panel.open_city(walk.map, tiles, walk.position(), harbor_labels(walk.map, ui, goals))


## 每个建筑取第一个有效门位，标现行设施名（与设施标题同一取法，按图块集分地区）。
## goals 里的建筑是目标条的目标（TaskGoal.strip_targets：开局目标或委托下一站）：照样只写设施名，
## 目标由红旗与铜色牌标出（主导 11-20：加“目标：”变宽会压住相邻牌子）；7 号门在目标里按剧情叫府邸。
static func harbor_labels(
	map: CityMapDef, texts: GameUi, goals: Array[int] = []
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Dictionary[int, bool] = {}
	for door: Dictionary in map.doors:
		var building: int = door["building_id"]
		var x: int = door["x"]
		var y: int = door["y"]
		var cell: Vector2i = Vector2i(x, y)
		if seen.has(building) or building < 0 or building >= FacilityMenuFlow.BUILDINGS.size():
			continue
		if not Hd2dCitySigns.is_valid_door(map, cell, building):
			continue
		seen[building] = true
		var key: StringName = FacilityView.icon_key(
			FacilityMenuFlow.BUILDINGS[building], map.tileset_id
		)
		var title: TextRef = TextRef.ui("facility.name." + String(key))
		var goal: bool = goals.has(building)
		if goal and building == RESIDENCE_DOOR:
			title = TextRef.ui("goal.residence")
		var text: String = texts.label(title)
		result.append({"cell": cell, "text": text, "goal": goal})
	return result


func boot() -> void:
	if shutdown.closing:
		return
	LoadTrace.start(get_tree())  # RC-480/482：启动就开（原在片头后，片头前的卡顿看不见）
	presentation.loading.show()
	await get_tree().process_frame
	if shutdown.closing:
		return
	var data: GameData = injected_data
	if data == null:
		data = GameData.load_from(content_directory)
	Hd2dCityBuildJob.warm_at_boot(presentation.loading)  # RC-409：底板盖着预读城市几何体形状，再收起
	if data == null:
		boot_failed.emit()
		# 是＝重试，否＝退出；不再无限重试（p0，10-24）。
		var retry: Choice = await ui.confirm(
			TextRef.ui("startup.content_missing", [content_directory])
		)
		if shutdown.closing:
			return
		if retry.value != 1:
			shutdown.request_quit()
			return
		boot.call_deferred()
		return
	await _play_opening()
	if shutdown.closing:
		return
	var events: EventBus = EventBus.new(false)  # 生产不留事件历史（RC-414）
	events.emitted.connect(FrameLog.timed(&"main_event", _event))  # RC-443：各界面事件处理合计
	var input: Interaction = injected_interaction if injected_interaction != null else interaction
	session = GameSession.new(
		data, input, events, content_directory if injected_data == null else "", _seconds
	)
	# 单挑默认走甲板读招（duel-deck.md，用户 11-09 定、11-10 起逐步验收；RC-290/292：发布包原来仍是暗牌）。
	# 命令行 --duel=classic 退回原版三按钮，只供对照与排查；其他 --duel= 取值（含已退役的 cards）打警告、落到甲板读招。
	session.duel_rules = _duel_rules(OS.get_cmdline_user_args())
	session.deck_tutorial = not preferences["duel_tutorial_seen"]
	CityGuide.attach(self)
	music.bind_events(events, session)
	original_sfx.bind_events(events)
	session.music_can_toggle = music.protocol.can_toggle
	session.sfx_wait = _wait_original_sfx
	session.combat_presentation = _present_combat_sfx
	session.ending_presenter = _present_ending
	presentation.attach_session(session)
	combat_host.configure(session, interaction, ui, ArtResolver.new(content_directory))
	combat_host.speed = preferences["anim_speed"]
	interaction.step_input_changed.connect(session.set_step_input)
	platform.on_suspend(_save_suspend)
	platform.on_resume(func() -> void: SuspendFlow.on_resume(session))
	ui.reference_resolver = func(ref: TextRef) -> TextRef:
		return PresentationRefs.resolve(
			ref, session.ctx.state if session.ctx != null else null, data
		)
	session.timestamp_clock = func() -> int: return int(Time.get_unix_time_from_system())
	session.supports_quit = platform.supports_quit()
	session.sea_input_ready = true  # #128批准6223440104：classic海上已接真实输入。
	session.save_store = SaveStore.new(platform.storage(), data, events)
	session.save_store.migrate_legacy_auto()
	shutdown.flow_running = true
	var result: FlowResult = await GameFlow.run(session)
	shutdown.flow_running = false
	flow_finished.emit(result)
	if session.phase == GameFlow.Phase.QUIT and injected_data == null and not shutdown.closing:
		shutdown.request_quit()


## 现代片头：只在 HD 皮肤、正常启动时放一次（测试注入数据、冒烟与无头运行不放）。
## 片头配乐分轨就是标题曲开头，放完或跳过后标题曲从片头停下的位置接上；文件缺失或放不起来直接进标题（opening_video.gd）。
func _play_opening() -> void:
	if injected_data != null or _smoke_title:
		return
	if not OpeningVideo.available():
		return
	var opening: OpeningVideo = OpeningVideo.new()
	opening.hold = func() -> bool: return presentation.quit_prompt.visible
	add_child(opening)
	var pos: float = await opening.play(OpeningVideo.PATH, OpeningVideo.MUSIC_PATH, music.data_root)
	music.resume_after_opening(OpeningVideo.MUSIC_FILE, pos)


func _seconds() -> int:
	@warning_ignore("integer_division")
	return Time.get_ticks_msec() / 1000


## DEC-SFX：按已核IRQ等待，不缩放音频脚本，不抽游戏随机。
func _wait_original_sfx(irqs: int) -> void:
	if irqs > 0:
		await get_tree().create_timer(float(irqs) * 4096.0 / 1193182.0).timeout


## DEC-SFX：沿用当前战斗占位演出的0.08秒节奏，未声称复现DOS绘制耗时。
func _present_combat_sfx(cue: StringName, values: Dictionary) -> void:
	await interaction._drain_combat()
	var frames: int = values.get("frame_count", 1)
	if cue == &"duel_follow_through":
		# drain已展示combat.duel_round的一帧，避免重复计算。
		frames = maxi(0, frames - 1)
	var speed: float = combat_host.speed
	if frames > 0 and speed > 0.0:
		await get_tree().create_timer(0.08 * frames / speed).timeout


func _event(event: GameEvent) -> void:
	if shutdown != null and shutdown.handle_event(event):
		return
	if music != null:
		if event.type == &"app.loaded":
			var enabled: bool = event.data["music"]
			music.on_loaded(enabled)
		elif (
			event.type in [&"app.phase_changed", &"audio.music"]
			and session != null
			and session.ctx != null
		):
			music.protocol.enabled = session.ctx.state.settings.enabled_option_2
		if event.type == &"combat.started":
			music.request_scene_fallback(&"battle")
		elif event.type == &"combat.duel_started":
			music.request_scene_fallback(&"duel")
		elif event.type == &"app.phase_changed" and event.data["phase"] == GameFlow.Phase.SEA:
			music.request_scene_fallback(&"sea", session.ctx.state.player.hero_id)
	presentation.on_event(event)
	if session != null:
		ui.sea_encounter.on_event(event, session.ctx, ui.label)
	ui.sea_landing.on_event(event)
	if is_instance_valid(sea_quick):
		sea_quick.on_event(event)
	if event.type == &"combat.duel_tutorial_done":
		_remember_duel_tutorial()
	elif event.type == &"app.ending_seen":
		_remember_ending(str(event.data.get("key", "")))
	elif event.type == &"app.title_notice":
		_title_notice(event.data.get("text"))
	if event.type == &"app.autosaved" and session != null:
		autosave_badge.show_badge(NoticeFeed.autosaved(session.ctx, ui.label))
	elif event.type in [&"story.task_accepted", &"story.task_completed"] and session != null:
		var accepted: bool = event.type == &"story.task_accepted"
		var ctx: FlowContext = session.ctx
		var card: Dictionary = CommissionCardPainter.content(ctx, ui.label, accepted, event.data)
		if not card.is_empty():
			notice_cards.push(card)
	elif session != null:
		notice_cards.push(notice_feed.content(session.ctx, ui.label, event))
	if session != null and major_cards != null:
		for major: Dictionary in major_feed.contents(session.ctx, ui.label, event):
			major_cards.push(major)
	if event.type == &"world.map_fragment":
		_open_map_fragment(event.data)
	elif event.type == &"world.harbor_map":
		_open_harbor_map()
	elif event.type == &"city.prompt_speaker":
		# RC-072：城里人物提示台词的名牌（core 给称呼，出完台词再给空的收起）。
		var value: Variant = event.data.get("name")
		var who: TextRef = null
		if value is TextRef:
			who = value
		text_box.set_speaker(ui.label(who) if who != null else "", null)
	if story != null:
		story.on_event(event)
	if combat_host != null:
		combat_host.on_event(event)
	if event.type in [&"app.phase_changed", &"app.game_started"]:
		# 阶段切换写进 Godot 文件日志与载入日志（user://logs），卡住时可据此定位（p0，10-24；RC-409）。
		print("NK2_PHASE %s %s t=%dms" % [event.type, event.data, Time.get_ticks_msec()])
		LoadTrace.stage("%s %s" % [event.type, event.data])
	if event.type == &"app.game_started":
		_show_loading("startup.setting_sail")
		_chapter.open(OpeningChapterCard.contents(session, ui.label))
		# 开局自动存档的角标紧跟着亮出：章题卡在场时先收着，进港后再露出来。
		autosave_badge.visible = not _chapter.is_open()
		# 紧接着的换阶段会在同一帧切舞台、读贴图（冻结几百毫秒）：先画出底板与文字，冻结时画面停在底板上，
		# 而不是停在命名画面上（P0 用户试玩“进入游戏卡顿”）。
		LoadingPulse.start(presentation.loading)
	if event.type == &"app.phase_changed":
		var phase: int = event.data["phase"]
		if phase == GameFlow.Phase.SEA and not presentation.loading.visible:
			# RC-369：搭海上舞台冻结约半秒，先画底板盖住。
			_show_loading()
			LoadingPulse.start(presentation.loading)
		switch_stage(phase)
		LoadingPulse.stop()
		_lock_stage(_chapter.is_open())
		var entered: Node = stage.get_node_or_null("View") if is_instance_valid(stage) else null
		if (
			not presentation.loading.visible
			and entered != null
			and entered.has_method("is_building")
			and entered.call("is_building")
		):
			# 海上进港等没有开局遮罩的切换：城市后台搭建期间舞台只露背景色（界面审查 V3 的纯蓝画面），
			# 同样挂底板和“读取中”，舞台就绪再收起。
			_show_loading()
		if presentation.loading.visible:
			_hide_loading_when_stage_ready.call_deferred()
	elif is_instance_valid(stage):
		var current_view: Node = stage.get_node_or_null("View")
		if current_view != null and current_view.has_method("on_event"):
			current_view.call("on_event", event)


func _show_loading(key: String = "startup.loading") -> void:
	presentation.loading.text = ui.label(TextRef.ui(key))
	_curtain.cover()
	presentation.loading.show_now()


## 开场章题卡在场期间舞台不响应移动（按住的方向键、摇杆、点地面都不走）；收卡当帧放开。
func _lock_stage(locked: bool) -> void:
	var view: Node = stage.get_node_or_null("View") if is_instance_valid(stage) else null
	if view != null and view.has_method("set_input_paused"):
		view.call("set_input_paused", locked)


func _chapter_closed() -> void:
	autosave_badge.visible = true
	_lock_stage(false)


## 新游戏确认后的加载遮罩（新游戏引导规格 §2.5）：舞台搭完（HD-2D 城市后台搭建结束）后，
## 再等渲染管线编译停下来（连续 STABLE_FRAMES 帧没有新编译）才收起，免得首帧地面没画出来就露给玩家
## （线 5 发现：着色器刚改过时，同进程第一个场景的地表整片缺失）。最多等 LOADING_FRAME_CAP 帧。
func _hide_loading_when_stage_ready() -> void:
	if not is_inside_tree():
		return
	_loading_started = Time.get_ticks_msec()
	_loading_compiled = _pipeline_compilations()
	_loading_stable = 0
	_loading_frames = 0
	# 不用 await：测试里本节点可能在等待途中被释放，挂起的协程恢复时引擎会报错。
	# 连到 process_frame 的方法在本节点释放时随之断开。
	if not get_tree().process_frame.is_connected(_on_loading_frame):
		get_tree().process_frame.connect(_on_loading_frame)


func _on_loading_frame() -> void:
	_loading_frames += 1
	var view: Node = stage.get_node_or_null("View") if is_instance_valid(stage) else null
	if view != null and view.has_method("is_building") and view.call("is_building"):
		_loading_stable = 0
	else:
		var now: int = _pipeline_compilations()
		_loading_stable = _loading_stable + 1 if now == _loading_compiled else 0
		_loading_compiled = now
	if _loading_stable < STABLE_FRAMES and _loading_frames < LOADING_FRAME_CAP:
		return
	get_tree().process_frame.disconnect(_on_loading_frame)
	presentation.loading.hide()
	_curtain.hide()
	_chapter.stage_ready()
	presentation.loading.text = ui.label(TextRef.ui("startup.loading"))
	var waited: int = Time.get_ticks_msec() - _loading_started
	print("NK2_PHASE stage_ready waited=%dms pipelines=%d" % [waited, _loading_compiled])
	LoadTrace.stage("stage_ready waited=%dms pipelines=%d" % [waited, _loading_compiled])


## 渲染器累计编译过的管线数（画布、网格、表面、绘制、特化五类之和）；无头渲染器恒为 0。
static func _pipeline_compilations() -> int:
	var total: int = 0
	for info: RenderingServer.RenderingInfo in [
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
	]:
		total += RenderingServer.get_rendering_info(info)
	return total


func switch_stage(phase: int) -> void:
	if is_instance_valid(stage):
		var view: Node = stage.get_node_or_null("View")
		if view != null:
			view.call("leave")
		stage.name = &"Leaving"  # RC-439：旧舞台留在树里到帧末释放（当帧发信号的视图还要取视口），先让出名字。
		stage.queue_free()
	# 契约 29：换阶段（读档、回标题）时原版窗口栈全关。
	interaction.clear_portraits()
	interaction.city_view = null
	interaction.sea_view = null
	interaction.battle_view = null
	interaction.duel_view = null
	var packed: PackedScene = views.load_scene(ViewSet.stage_for_phase(phase))
	stage = packed.instantiate()
	LoadingPulse.beat()
	LoadTrace.stage("switch_stage %d instantiated" % phase)
	_stages.add_child(stage)
	_layout_stage()
	var view: Node = stage.get_node_or_null("View")
	if view != null and view.has_method("configure") and session != null:
		var animation_speed: float = preferences.get("anim_speed", 1)
		view.call("configure", session, _stage_resolver(), animation_speed)
	if view is CityViewBase:
		(view as CityViewBase).background_build = true
	if view is EndingStageBase:
		(view as EndingStageBase).attach_text_box(text_box)
		(view as EndingStageBase).set_label_resolver(ui.label)
		(view as EndingStageBase).set_seen_check(ending_seen)
		(view as EndingStageBase).set_speaker_names(_ending_speaker)
	if view is CanvasItem:
		(view as CanvasItem).use_parent_material = true
	if view is CityViewBase:
		interaction.city_view = view
		if view is Hd2dCityView and (view as Hd2dCityView).wayfinding != null:
			var way: Hd2dCityWayfinding = (view as Hd2dCityView).wayfinding
			way.label_resolver = ui.label
			var enter: TextRef = TextRef.ui(Hd2dCityWayfinding.ENTER_TEXT)
			if ui.text_service != null and ui.text_service.has(enter.id):
				way.overlay.enter_text = ui.label(enter)
		if session != null and session.ctx != null:
			CitySideMenuFlow.bind(session)
			interaction.city_view.enter(
				session.ctx.state.world.current_port_id, session.ctx.services.city.get_walk_state()
			)
	elif view is SeaViewBase:
		interaction.sea_view = view
		interaction.sea_view.set_label_resolver(ui.label)
		if session != null and session.ctx != null:
			interaction.sea_view.enter(session.ctx.state)
		_apply_storm_shake(view)

	LoadTrace.stage("switch_stage %d entered" % phase)
	presentation.attach_view(view, phase)
	LoadTrace.stage("switch_stage %d attached" % phase)


func _stage_resolver() -> ArtResolver:
	if _stage_art == null or _stage_art.data_directory != content_directory:
		_stage_art = ArtResolver.new(content_directory)
	return _stage_art


func _layout_stage() -> void:
	if presentation != null:
		presentation.layout_stage(stage)


func _preferences_changed(values: Dictionary) -> void:
	preferences = values
	var original_sfx_enabled: bool = preferences["original_sfx"]
	original_sfx.set_enabled(original_sfx_enabled)
	story.set_skip_label(ui.label(TextRef.ui("story.skip")))
	replay.presenter.set_skip_label(ui.label(TextRef.ui("story.skip")))
	_apply_volume()
	_apply_quality()
	combat_host.apply_preferences(values)
	if is_instance_valid(stage):
		var current: Node = stage.get_node_or_null("View")
		if current != null and current.has_method("configure"):
			var speed: float = preferences["anim_speed"]
			current.call("configure", session, _stage_resolver(), speed)


func _menu_requested(menu: MenuSpec) -> void:
	if (
		_smoke_title
		and menu.id == &"app.title"
		and session != null
		and session.phase == GameFlow.Phase.TITLE
	):
		_smoke_title = false
		# 信号发于构建之前；至少经过两帧，验证真实标题控件已构建可见。
		await get_tree().process_frame
		await get_tree().process_frame
		if not ui.is_menu_ready():
			push_error("导出标题控件未就绪")
			shutdown.request_quit(1)
			return
		print("NK2_SMOKE_TITLE_READY")
		shutdown.request_quit(0)


func _save_suspend() -> void:
	var point: StringName = suspend_point()
	if not point.is_empty():
		SuspendFlow.write_protect(session, point)


## 关窗时保护档的恢复点：port、sea；空表示当前状态不能保全（设施、对话、海战等途中）。
## RC-142：城里、海上的“功能”菜单（含存读档列表）开着时状态与逐步输入时相同，也写保护档。
func suspend_point() -> StringName:
	if session == null or session.ctx == null:
		return &""
	if interaction.is_waiting_step_input():
		return &"port" if session.step_input_kind == &"city" else &"sea"
	if (
		session.phase == GameFlow.Phase.PORT
		and (session.manual_save_open or ui.is_save_list_open())
	):
		# DEC-CITY-SAVE：港内存读档列表停着时也写保护档（记城内站位），关窗后可继续。
		return &"port"
	if session.phase == GameFlow.Phase.SEA and session.manual_save_open:
		return &"sea"
	return &""


## 平台退出和外部验证共用；仅装配清理助手，不改游戏返回语义。
## 测试收尾：照关窗走退出准备，再展开非保护点挂起的流程（GameShutdown.unwind）。
func prepare_shutdown() -> void:
	await shutdown.prepare()
	await shutdown.unwind()


func _apply_volume() -> void:
	var volume: Dictionary = preferences["volume"]
	var music_volume: int = volume["music"]
	var sfx_volume: int = volume["sfx"]
	MusicPlayer.set_volumes(1.0, music_volume / 100.0, sfx_volume / 100.0)


## hd2d.md §7：偏好 quality_tier 优先，未设置时用平台默认档位；新舞台按此搭建，当前舞台立即换档。
func _apply_quality() -> void:
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(
		preferences.get("quality_tier"), platform.device_tier()
	)
	if is_instance_valid(stage):
		var current: Node = stage.get_node_or_null("View")
		if current != null and current.has_method("set_tier"):
			current.call("set_tier", Hd2dStage.preferred_tier)
		else:
			var stage_node: Object = current.get("stage") if current != null else null
			if stage_node is Hd2dStage:
				(stage_node as Hd2dStage).set_tier(Hd2dStage.preferred_tier)
		_apply_storm_shake(current)


## DEC-HD2D-DETAILS 第 5 条：暴风镜头摇晃按偏好开关（默认关），只影响 HD-2D 海上视图。
func _apply_storm_shake(view: Node) -> void:
	if view is Hd2dSeaView and (view as Hd2dSeaView).weather_fx != null:
		var shake: bool = preferences.get("storm_shake", false)
		(view as Hd2dSeaView).weather_fx.set_shake_enabled(shake)


func _present_ending(spec: Dictionary) -> bool:
	if not is_instance_valid(stage):
		return false
	var current: Node = stage.get_node_or_null("View")
	if not current is EndingStageBase:
		return false
	return await (current as EndingStageBase).play(spec)


## 角标避让：文字框开着或设施对白框在场时返回它的矩形，否则为空。
func _open_dialog_rect() -> Rect2:
	var facility: FacilityView = ui.facility_view
	if is_instance_valid(facility) and facility.visible and facility.dialogue.visible:
		return facility.dialogue.get_global_rect()
	return text_box.panel_rect() if text_box.active else Rect2()


## 契约 29：右下立绘贴的对白框。设施画面里文字框不显示时，设施自己的对白框仍在原处。
func _dialog_anchor() -> Rect2:
	var facility: FacilityView = ui.facility_view
	if is_instance_valid(facility) and facility.visible:
		return facility.dialogue.get_global_rect()
	return text_box.panel_rect()


## C4：剧情名牌照核心 StageCue 显示（名字键经语言包，玩家改过名用自定义名）；认人统一在 StageResolver。
func _cue_label(cue: StageCue) -> String:
	if cue == null or cue.name == null:
		return ""
	if cue.name is TextRef:
		var ref: TextRef = cue.name
		return ui.label(ref)
	return str(cue.name)


## C4 / RC-128：回想不跑剧情 VM，按描述里的头像与窗口问核心解析；主角条目按头像认这段剧情的主角。
## RC-301 跟进：旧解锁没记底图时，按剧情触发数据（城内活动＋港口）推回想底图键。
func _replay_backdrop(event_key: String) -> StringName:
	if session == null or session.ctx == null or session.ctx.services == null:
		return &""
	var story: StoryService = session.ctx.services.story
	if story == null:
		return &""
	var entry: Dictionary = StoryCatalog.entry_for(story, event_key)
	if entry.is_empty():
		return &""
	return FacilityStoryBackdrop.of(presentation).trigger_key(
		session.ctx.data, presentation.resolver, entry
	)


func _replay_cue(event_key: String, window: int, face: int, text_id: String) -> StageCue:
	if session == null or session.ctx == null or session.ctx.services == null:
		return null
	var stage: StageResolver = _stage()
	if stage == null:
		return null
	var story: StoryService = session.ctx.services.story
	var raw: String = ""
	var entry: Variant = story.runner.text_entries.get(text_id) if story != null else null
	if entry is Dictionary:
		var row: Dictionary = entry
		raw = str(row.get("text", ""))
	return stage.story_line(
		session.ctx.state, session.data, event_key, window, face, text_id, raw, true
	)


## 契约 29：说话人名字（设施名签）。C4 起由核心 StageResolver 认人（与剧情同一处）：人物取名
## （自定义名优先），国王、居民取名人记录的名字，随机脸写“酒客”，女侍取女侍名；脸谱号、地区图没有名字。
func _dialog_speaker_name(kind: DialogPortrait.Kind, id: int) -> String:
	return _cue_label(_facility_cue(kind, id, "", -1))


## C4：设施与对白框一句的核心解析（逐句换人表按文本键、“键#变体号”）；国王换人取当前港口所属国。
func _facility_cue(kind: DialogPortrait.Kind, id: int, text_key: String, variant: int) -> StageCue:
	var stage: StageResolver = _stage()
	if stage == null:
		return null
	var state: GameState = session.ctx.state
	var world: WorldService = session.ctx.services.world
	var owner: int = world.get_port_owner(state.world.current_port_id) if world != null else -1
	return stage.facility_line(state, kind, id, text_key, variant, owner)


## C4：说话人解析。正常游戏用会话剧情目录装好的那份；会话没装剧情目录（走查用例注入数据）时，
## 按数据目录只装说话人表，设施与回想照样认人。
func _stage() -> StageResolver:
	if session == null or session.ctx == null or session.ctx.services == null:
		return null
	var story: StoryService = session.ctx.services.story
	if story != null and not story.stage.tables.is_empty():
		return story.stage
	if _fallback_stage == null:
		_fallback_stage = StageResolver.new(StageTables.load_from(content_directory))
	return _fallback_stage


## 契约 29：左上立绘底板沿用当前对白框的框样式（设施里是设施对白框）。
func _dialog_plate_style() -> StyleBox:
	var facility: FacilityView = ui.facility_view
	if is_instance_valid(facility) and facility.visible:
		return facility.dialogue.get_theme_stylebox(&"panel")
	return text_box.panel_style()


## 契约 29（ART-12）：对话立绘按当前状态现算（人物槽位会换人换脸）。
func _dialog_portrait_key(kind: DialogPortrait.Kind, id: int) -> StringName:
	if session == null:
		return &""
	var world: WorldService = session.ctx.services.world
	var view: FacilityView = ui.facility_view
	# A3 ⑦（用户 11-19）：酒馆里的随机脸是酒客，有酒客头像就用，没有照旧走通用池。
	if kind == DialogPortrait.Kind.RANDOM and id >= 0 and view.visible and view.facility == &"pub":
		var patron: StringName = PortraitIds.pub_patron(
			interaction.portraits.resolver, view.culture, id
		)
		if not patron.is_empty():
			return patron
	return PortraitIds.dialog(session.ctx.state, kind, id, world.get_port_owner)


## 旁白收起名牌与像章后，设施里的文字框也要把让给它们的上边、左边还回来（反之亦然）。
## 旁白在本页打字前就切换，这时文字框可能还没开页：先改让位，开页排版时就用上。
## 设施里短讯卡要避开的矩形（HD 皮肤）：对白框，有菜单时加菜单；不在设施里为空。
func _notice_avoid() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var view: FacilityView = ui.facility_view
	if not is_instance_valid(view) or not view.visible:
		return rects
	# 像章伸出对白框上沿，一起避开。
	var medal: float = DialogMedallion.OVERHANG * view.layout_scale() / 1.5
	var talk: Rect2 = Rect2(view.dialogue.position, view.dialogue.size).grow_individual(
		0, medal, 0, 0
	)
	# 对白框被证书卡等整屏子画面藏起（透明）或收起（单货柜台）时不用避开；仍占第一项表示在设施里。
	var hidden: bool = view.dialogue.modulate.a <= 0.0 or not view.dialogue.is_visible_in_tree()
	rects.append(Rect2(talk.position, Vector2.ZERO) if hidden else talk)
	# 菜单面板；单货柜台在场时取柜台板，道具店买卖短讯挪到柜台右边（用户 11-26）。
	rects.append(TradeDeskMarks.menu_rect(ui))
	# 左下提示条（证书卡展开时的“收起”等）：短讯叠在它上方（主导 11-16）。
	var hints: Control = view.key_hints
	var shown: bool = is_instance_valid(hints) and hints.is_visible_in_tree() and hints.size.x > 0.0
	rects.append(Rect2(hints.global_position, hints.size) if shown else Rect2())
	return rects


func _narration_clear() -> void:
	if not ui.facility_view.visible:
		return
	ui.facility_view.clear_text(text_box)
	if text_box.active:
		text_box._layout()


## A4：完整看过的结局记进偏好（经存储后端），之后再看同一结局时跳过确认给“跳过全部”。
func _remember_ending(key: String) -> void:
	if key.is_empty() or ending_seen(key):
		return
	var seen: Array = preferences["endings_seen"]
	SeenFlags.remember(self, "endings_seen", seen + [key])


## A4 结-13：结局前存过档回到标题，标题画面右侧出一张短讯卡（HD 皮肤才有标题画面）。
func _title_notice(text: Variant) -> void:
	if not text is TextRef or not is_instance_valid(presentation):
		return
	var screen: HdTitleScreen = presentation.title_screen
	if is_instance_valid(screen):
		var ref: TextRef = text
		screen.show_notice(ui.label(ref))


## A4 结-04：结局头像图号 → 名牌（core StageResolver.ending_line 认人，名字经语言包）。
func _ending_speaker(image: int) -> String:
	var stage_resolver: StageResolver = _stage()
	if stage_resolver == null or session == null or session.ctx == null:
		return ""
	return _cue_label(stage_resolver.ending_line(session.ctx.state, image))


## A4：这台机器看过这个结局没有（EndingFlow.ending_key）。
func ending_seen(key: String) -> bool:
	var seen: Array = preferences.get("endings_seen", [])
	return seen.has(key)


## RC-260：设置面板里的存档设置（背景音乐、镜头跟船、自动航行快慢）；没有局时不列这三行。
## 单挑新手引导走完或跳过：记进偏好，之后（含读档重建服务）不再自动出现。
func _remember_duel_tutorial() -> void:
	if session != null:
		session.deck_tutorial = false
	SeenFlags.remember(self, "duel_tutorial_seen", true)


func _save_settings() -> SessionSettings:
	if session == null or session.ctx == null or session.ctx.state == null:
		return null
	return session.ctx.state.settings


func _apply_save_setting(field: String, value: Variant) -> void:
	if session != null and session.ctx != null and session.ctx.state != null:
		OptionsFlow.apply(session.ctx, field, value)


static func _duel_rules(args: PackedStringArray) -> StringName:
	for arg: String in args:
		if arg == "--duel=classic":
			return CombatService.DUEL_CLASSIC
		if arg.begins_with("--duel=") and arg != "--duel=deck":
			Diagnostics.warn(&"app.duel_rules_unknown", {"arg": arg})
	return CombatService.DUEL_DECK


## 设施对白挂像章、或确认卡里已放参谋头像时，右下对白头像不重复画。
func _portrait_muted() -> bool:
	return ui.facility_view.medallion_active() or ui.confirm_card.shows_face()
