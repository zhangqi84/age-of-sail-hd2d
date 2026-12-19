# hd2d.md §11.4 V0：HD-2D 单挑视图骨架。攻防菜单、余额条与状态文字沿用共用的 CombatOverlay，
# 状态垫羊皮纸底、右栏下半为对阵双方与逐次交锋记录（Hd2dCombatPanels，V1 补）；
# 画面为子视口里的甲板占位与两名侧视人物。只播放 combat.duel_* 事件，不改状态、不抽随机。
# V6：人物有单挑素材（hd2d-battle.md §4.3，索引色帧序列）时换成 Hd2dIndexedSprite，按交锋播攻防、
# 受击与胜负动作；没有素材的一方仍用剪影占位。用哪套素材由 Hd2dDuelCast 按场景描述的 cast 段定
# （主角用本人，其余对手按海盗与所属港口图块组用对手原型）。
# 舞台：海战接舷单挑用 Hd2dDuelDeck 甲板；剧情直接单挑在港内时借当前港口的 Hd2dCitySideFraming，
# 不在港内退回甲板。光照随钟点：接舷单挑按海上（含暴风），剧情单挑按城市，拿不到服务时用昼。
# HD 皮肤下宿主经 attach_hud 挂上线 4 的 HdDuelHud（ui-hd2d.md §6.9）：旧的 CombatOverlay 面板、状态文字、
# 右栏与余额条隐藏，画面铺满整屏；视图把名牌、回合与攻防菜单整份交给面板，指令仍走原来的 _selected。
class_name Hd2dDuelView
extends DuelViewBase
signal answered(command: DuelCommand)

const MAX_EXCHANGES: int = DuelFlow.MAX_EXCHANGES
const MAX_BALANCE: int = DuelFlow.MAX_BALANCE
const FIGHTER_COLORS: Array[Color] = [Color("52a1cd"), Color("d26863")]
## 两名人物在甲板上的站位（米，沿 x 轴相对；用户 2026-10-25 定 ±1.2，近身攻击的步伐在动作帧里）。
const STANDS: Array[float] = [-1.2, 1.2]
## 甲板读招（duel-deck.md）按距离拉开站位：贴身、一步之外、两步之外时每人离中线的米数。
const DECK_HALF_GAPS: Array[float] = [1.2, 1.75, 2.3]
## 甲板读招走步的时长（秒，按动画速度缩放；RC-096 由 0.35 改 0.2、先快后慢）。
const DECK_STEP_SECONDS: float = 0.2
## 剪影占位的前冲距离（米）。
const LUNGE: float = 0.5
## 攻方身体前沿与守方身体前沿至少隔开的距离（米）；超出时攻方在换脚帧整段后撤。
const MIN_GAP: float = 0.1
## 守方闪避（defend_3）时额外后撤的距离（米）。
const DODGE_BACK: float = 0.3
## 有伤害时攻方刀尖最多越过守方身体前沿的距离（米），同样只在换脚帧后撤；被挡住时为 0，刀尖停在守方的刀上。
const BITE: float = 0.3
## 踹的靴尖最多越过守方身体前沿的距离（米）：脚是踹在身上，不像刀尖能刺进去（11-11 实机核对对手 2 号陷进身体）。
const KICK_BITE: float = 0.2
## 踹够不着时引擎补的前送上限（米）：只在迈步帧里送，等于把步子迈大（主导 11-11 定，再多就是滑步）。
const KICK_ADVANCE_MAX: float = 0.5
const DUEL_STATES: Array[StringName] = [
	&"idle",
	&"attack_1",
	&"attack_2",
	&"attack_3",
	&"defend_1",
	&"defend_2",
	&"defend_3",
	&"hit",
	&"down",
	&"victory"
]
## 受击过渡段（从 defend_n 架势到 hit 中段，2026-10-30）：有就用，没有时命中直接从头播 hit。
const HIT_LEAD_INS: Array[StringName] = [&"hit_from_1", &"hit_from_2", &"hit_from_3"]
## 第四种攻击（踹）的动作；还没有这段素材的角色退回 attack_3（力劈）。
const KICK: StringName = &"attack_kick"
const KICK_FALLBACK: StringName = &"attack_3"
## RC-096：上前一档的垫步（用户 12-08 看过奥托样片后定推广；帧内实际前移一档 0.55 米，尾帧回到架势）；没有这段帧的角色仍整体平移。
const STEP_FORWARD: StringName = &"step_forward"
## RC-096：重受击后仰（用户 12-08 选 45806：两脚着地、后仰小；22 帧，key 第 10 帧，第 19 帧回架势）；没有这段帧的角色用普通受击。
const HIT_HEAVY: StringName = &"hit_heavy"
## 踹从第 18 帧起播：贴身距离不必走完整两步，跳过第一步（主导 11-11 看逐帧条定）。
const KICK_FROM: int = 18
## 新手引导的陪练老水手：名牌头像用美术按场上形象出的 old_sailor（主导 11-11）。
const TUTOR_FACE: StringName = &"modern:portrait:old_sailor"
const TUTOR_NAME: String = "ui:duel.tutorial.ui.opponent"
## 起手动作（duel-cards.md §12，Q20 方案“待机变体循环”）：对手扣牌后待机换成对应变体，亮牌后换回 idle。
## 变体与 idle 同长、首尾同帧，只改几帧；有就用，没有时退回 idle。
const TELLS: Dictionary[StringName, StringName] = {
	&"attack": &"idle_attack", &"guard": &"idle_guard", &"skill": &"idle_skill"
}
## “技”缺 idle_skill 素材时的兜底：待机循环里从第 TELL_HOLD_FROM 帧起停住 TELL_HOLD_FRAMES 帧，停住呼吸。
## 与美术变体的“到位”段同一区间（hd2d-duel-tell.md §2：第 16–33 帧，0.75 秒）；攻、守缺图时退回 idle。
const TELL_HOLD_FROM: int = 16
const TELL_HOLD_FRAMES: int = 18
## 攻防三项的面板图标（劈刺、横斩、力劈；化解、力敌、闪躲）。
const ATTACK_ICONS: Array[String] = ["duel.attack", "duel.attack", "duel.charge"]
const DEFENSE_ICONS: Array[String] = ["duel.defend", "duel.charge", "duel.retreat"]
var session: GameSession
## 拍摄夹具用：按显示位置强制换成某套动作包（如 "hd2d:duel:rival_0"），空串照常按人物取。
var debug_prefix: Array[String] = ["", ""]
var overlay: CombatOverlay
var panels: Hd2dCombatPanels
var balance: ProgressBar
var board: Hd2dOverlayViewport
var fighters: Array[Hd2dBillboard] = []
## 按显示位置（0 左边玩家、1 右边对手）；没有单挑素材的一方为 null。
var sprites: Array[Hd2dIndexedSprite] = [null, null]
var exchange: int = 0
var desc_reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
var resolver: ArtResolver
var cast: Hd2dDuelCast = Hd2dDuelCast.new()
## 新手引导期间对手换成的动作包（combat.duel_tutorial 的 pack，如 old_sailor）；空为正式对手。
var tutor_pack: String = ""
## 当前舞台的根节点（DuelDeck 或 CitySideFraming）。
var stage_root: Node3D
## 本场是否海战接舷单挑（combat.duel_started 的 naval）；未开打前按接舷。
var naval: bool = true
## HD 皮肤的单挑面板；classic 皮肤或未挂时为 null，沿用 CombatOverlay。
var hud: HdDuelHud
## 当前站位（米）；甲板读招按距离改它，其余规则一直是 STANDS。
var stands: Array[float] = STANDS.duplicate()
## 甲板读招的出牌界面；第一次询问或发牌时建。
var deck: HdDuelDeckBoard
var _spec: DuelInputSpec
## 暗牌交锋（DEC-DUEL-CARDS 重做稿）时名牌显示双方血量：[玩家, 对手] 与上限；上限 0 为经典余额条。
var _hp: Array[int] = [0, 0]
var _max_hp: int = 0
var _queue: Array[GameEvent] = []
var _draining: bool = false
var _active: bool = true
var _player_id: int = -1
var _opponent_id: int = -1
var _player_side: int = 0
## 规则层的余额（未按玩家一方换算）。
var _balance: int = MAX_BALANCE / 2
## 胜负动作已播（甲板读招结果框出来时先播，终局事件不再重播）。
var _ended: bool = false
## 甲板读招上一手亮牌后双方要走到的距离（人物动作放完再走位）。
var _deck_reach: int = 1
## RC-096：最近一次交锋的完整结算（combat.duel_deck_exchange），DeckExchange 按它分派双方动作。
var _deck_report: Dictionary = {}


func configure(owner: GameSession, art: ArtResolver, speed: float = 1.0) -> void:
	session = owner
	resolver = art
	animation_speed = maxf(0.0, speed)
	_active = true
	for sprite: Hd2dIndexedSprite in sprites:
		if sprite != null:
			sprite.speed = animation_speed
			var trail: DuelSwordTrail = sprite.get_node_or_null("SwordTrail") as DuelSwordTrail
			if trail != null:
				trail.speed = animation_speed
	if board != null:
		board.stage.set_tier(Hd2dStage.preferred_tier)
		_apply_light()


func _ready() -> void:
	overlay = CombatOverlay.new()
	add_child(overlay)
	overlay.selected.connect(_selected)
	panels = Hd2dCombatPanels.new(overlay)
	board = Hd2dOverlayViewport.new()
	board.name = "Board"
	overlay.root.add_child(board)
	overlay.root.move_child(board, 1)
	var scene: Dictionary = desc_reader.scene(&"duel")
	board.stage.configure(scene)
	cast = Hd2dDuelCast.new(Hd2dSceneDesc.section(scene, "cast"))
	_apply_light()
	# 宿主先入树后 configure：这时还没有解析器，先搭会把甲板六件全记成缺图占位（RC1 预检误报）；
	# 开打（combat.duel_started）时按单挑类型搭舞台，configure 先到时这里照常搭默认甲板。
	if session != null:
		_set_stage(Hd2dDuelDeck.new(Hd2dSceneDesc.section(scene, "deck")).build(resolver))
	for index: int in FIGHTER_COLORS.size():
		var fighter: Hd2dBillboard = Hd2dBillboard.new()
		fighter.show_texture(Hd2dPlaceholder.figure(FIGHTER_COLORS[index]))
		fighter.flip_h = index == 1
		fighter.position = Vector3(stands[index], 0, 0)
		board.stage.world.add_child(fighter)
		fighters.append(fighter)
	board.stage.focus_on(Vector3(0, 0.8, 0))
	balance = ProgressBar.new()
	balance.show_percentage = false
	balance.min_value = 0
	balance.max_value = MAX_BALANCE
	balance.value = MAX_BALANCE / 2.0
	overlay.root.add_child(balance)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	if overlay == null:
		return
	if hud != null:
		# HD 版式：顶栏名牌、回合牌与底部指令都叠在画面上，单挑画面铺满整屏。
		board.position = Vector2.ZERO
		board.size = get_viewport().get_visible_rect().size
		return
	panels.layout()
	var left: float = UiScale.px(24)
	var width: float = maxf(1, overlay.panel.position.x - left - UiScale.px(16))
	balance.position = Vector2(left, UiScale.px(120))
	balance.size = Vector2(width, UiScale.target(44))
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	board.position = Vector2(left, balance.position.y + balance.size.y + UiScale.px(8))
	board.size = Vector2(width, maxf(1, safe.end.y - board.position.y - UiScale.px(8)))


func enter(_state: GameState) -> void:
	_active = true


func request_input(spec: DuelInputSpec) -> DuelCommand:
	await drain_events()
	var result: DuelCommand = DuelCommand.new()
	if not _active or session == null:
		result.cancelled = true
		return result
	var owner: FlowContext = session.ctx
	var clash_spec: DuelClashSpec = spec as DuelClashSpec
	if clash_spec != null:
		return await _request_clash(clash_spec, owner)
	var deck_spec: DeckDuelSpec = spec as DeckDuelSpec
	if deck_spec != null:
		return await _request_deck(deck_spec, owner)
	_spec = spec
	if hud != null:
		_push_hud(_hud_menu(spec))
		result = await answered
		_spec = null
		_push_hud()
	else:
		overlay.begin()
		for option: MenuOption in spec.options:
			overlay.add_button(overlay.label(option.label), &"choice", option.value, option.enabled)
		overlay.add_button(overlay.label(TextRef.ui("common.cancel")), &"cancel", 0)
		overlay.focus_first()
		result = await answered
		_spec = null
		overlay.finish()
	if session.ctx != owner:
		result.cancelled = true
	return result


## 面板发出指令前已自行停止接键，所以有面板时只看是否还有未答的输入请求。
func submit_choice(value: int) -> bool:
	if _spec == null or overlay.paused or (hud == null and not overlay.waiting):
		return false
	for option: MenuOption in _spec.options:
		if option.value == value and option.enabled:
			var answer: DuelCommand = DuelCommand.new()
			answer.action = &"choice"
			answer.value = value
			overlay.waiting = false
			answered.emit(answer)
			return true
	return false


func _selected(action: StringName, value: int) -> void:
	if _spec is DuelClashSpec:
		var command: DuelCommand = DuelClashMenu.answer(action, value)
		# HD 面板暂停时自己不发指令；右栏菜单要看 overlay 的等待与暂停。
		var can_answer: bool = hud != null or (overlay.waiting and not overlay.paused)
		if command != null and can_answer:
			overlay.waiting = false
			answered.emit(command)
	elif action == &"choice":
		submit_choice(value)
	elif action == &"cancel" and _spec != null:
		var answer: DuelCommand = DuelCommand.new()
		answer.cancelled = true
		overlay.waiting = false
		answered.emit(answer)


func on_event(event: GameEvent) -> void:
	if event.type == &"combat.duel_started" and session != null:
		var combat: CombatService = session.ctx.services.combat
		_player_side = event.data["player_side"]
		_balance = combat.get_duel_balance(session.ctx)
		balance.value = _display_balance(_balance)
	if String(event.type).begins_with("combat.duel_"):
		_queue.append(event)


func drain_events() -> void:
	while _draining:
		await get_tree().process_frame
	_draining = true
	while not _queue.is_empty() and _active:
		var event: GameEvent = _queue.pop_front()
		if event.type == &"combat.duel_started":
			_ended = false
			naval = event.data.get("naval", true) == true
			_set_stage(_pick_stage())
			_apply_light()
			_player_id = event.data["player_id"]
			_opponent_id = event.data["opponent_id"]
			_player_side = event.data["player_side"]
			_release_deck()
			stands = STANDS.duplicate()
			for side: int in fighters.size():
				fighters[side].position.x = stands[side]
			_load_fighter(0, _player_id)
			_load_fighter(1, _opponent_id)
			panels.set_info("▶ %s\n%s" % [_person_name(_player_id), _person_name(_opponent_id)])
			overlay.status.text = overlay.label(
				status_start(_person_name(_player_id), _person_name(_opponent_id))
			)
			_layout()
			_push_hud()
		elif event.type == &"combat.duel_deck_deal":
			_deck_board().show_deal(event.data, DeckDuelCatalog.load_default())
			_push_hud()
		elif event.type == &"combat.duel_deck_exchange":
			show_tell(&"")
			# 亮牌一拍放完就回来：中央结论亮着时接着放这一手的人物动作（随后的 duel_round），再走位。
			await _deck_board().show_exchange(event.data)
			_deck_reach = event.data.get("reach_distance", 1)
			_deck_report = event.data
		elif event.type == &"combat.duel_tutorial":
			var was_tutor: bool = not tutor_pack.is_empty()
			tutor_pack = str(event.data.get("pack", ""))
			# 教学固定在甲板上讲（“逼到船舷”、老水手陪练）；港内剧情单挑结束教学后换回港口街景。
			if was_tutor != (not tutor_pack.is_empty()):
				_restage()
			# 教学结束就收起引导层：正式单挑先要点牌堆洗牌，结束页还盖着会挡住鼠标（RCW-0170 同类）。
			if not event.data.get("active", false) and deck != null:
				deck.tutorial.hide_all()
			_load_fighter(1, _opponent_id)
			_push_hud()
		elif event.type == &"combat.duel_tell":
			var kind: StringName = event.data.get("kind", &"")
			show_tell(kind)
		elif event.type == &"combat.duel_clash_round" and hud != null:
			_clash_hp(event.data)
			_push_hud()
		elif event.type == &"combat.duel_clash_steps" and hud != null:
			var closeups: Array = event.data.get("closeups", [])
			var finals: Array = event.data.get("final", [])
			await hud.play_ults(closeups, finals, animation_speed)
		elif event.type == &"combat.duel_clash":
			show_tell(&"")
			var sides: Array[String] = [_person_name(_player_id), _person_name(_opponent_id)]
			overlay.status.text = DuelClashMenu.clash_status(sides, event.data, overlay.label)
			_clash_hp(event.data)
			if hud != null:
				_push_hud()
		elif event.type == &"combat.duel_round":
			exchange = event.data["exchange"] + 1
			var event_balance: int = event.data["balance"]
			_balance = event_balance
			balance.value = _display_balance(event_balance)
			var actor: int = event.data["actor"]
			var moves: Array = event.data["actions"]
			# 暗牌交锋只借它刷新余额；交锋演出等效果图定稿后另做。
			if moves.size() != 2:
				_push_hud()
				if deck != null:
					await _deck_walk(_deck_reach)
				continue
			var damage: int = event.data["damage"]
			if deck != null:
				# 甲板读招的战报在亮牌区，这里只刷新名牌、播攻防动作。
				var strike: int = moves[actor]
				var guard: int = moves[1 - actor]
				_push_hud()
				if not _deck_report.is_empty():
					await DeckExchange.play(self, _deck_report)
				else:
					await _play_exchange(0 if actor == _player_side else 1, strike, guard, damage)
				await _deck_walk(_deck_reach)
				continue
			var names: Array[String] = ["", ""]
			names[_player_side] = _person_name(_player_id)
			names[1 - _player_side] = _person_name(_opponent_id)
			overlay.status.text = overlay.label(
				status_round(names, actor, moves, damage, overlay.label)
			)
			panels.push_log(overlay.status.text)
			_layout()
			_push_hud()
			var display_actor: int = 0 if actor == _player_side else 1
			var attack: int = moves[actor]
			var defense: int = moves[1 - actor]
			await _play_exchange(display_actor, attack, defense, damage)
		elif event.type == &"combat.duel_ended":
			var event_balance: int = event.data["balance"]
			_balance = event_balance
			balance.value = _display_balance(event_balance)
			_push_hud()
			_play_outcome(_display_balance(event_balance))
	_draining = false


## 一次交锋：攻方播 attack_n、守方播 defend_n（n 为所选项 + 1）；有伤害时守方在攻方命中帧接 hit_from_n 过渡段，再接 hit 中段。
## 双方播完回到待机。没有素材的一方用占位剪影前冲一下。动画速度为 0 时不播。
## 攻方身体前沿以守方待机的身体前沿往回 MIN_GAP 为上限，刀尖以越过它 BITE（被挡住时 0）为上限（Hd2dIndexedSprite.play）。
## 守方的防御延后起播，让架势帧（key_frame）对上攻方命中帧。
func _play_exchange(attacker: int, attack: int, defense: int, damage: int) -> void:
	var striker: Hd2dIndexedSprite = sprites[attacker]
	var guard: Hd2dIndexedSprite = sprites[1 - attacker]
	if striker == null and guard == null:
		await _lunge(attacker)
		return
	if animation_speed <= 0.0:
		return
	var on_hit: Callable = _on_hit.bind(guard, attacker, defense)
	var defend: StringName = StringName("defend_%d" % (defense + 1))
	var strike: StringName = StringName("attack_%d" % (attack + 1))
	if attack == 3:
		strike = KICK if striker != null and striker.has_state(KICK) else KICK_FALLBACK
	# 守方在攻方第 cue 帧起播防御（有伤害时命中帧再改播 hit）；没有攻方素材时立刻起播。
	var cue: int = 0
	if guard != null and striker != null:
		cue = maxi(0, striker.hit_frame(strike) - maxi(0, guard.key_frame(defend)))
	if guard != null:
		if cue == 0:
			guard.play(defend, INF, INF, _dodge_back(defense))
		if damage > 0 and striker != null:
			striker.hit_reached.connect(on_hit, CONNECT_ONE_SHOT)
	if striker != null:
		var front_limit: float = INF
		var tip_limit: float = INF
		if guard != null:
			var face: float = absf(stands[1] - stands[0]) - guard.front_meters(&"idle", 0)
			front_limit = face - MIN_GAP
			var bite: float = KICK_BITE if strike == KICK else BITE
			tip_limit = face + (bite if damage > 0 else 0.0)
		var kick: bool = strike == KICK
		# 前送只补到靴尖碰到守方身体前沿（face），咬入 KICK_BITE 只作上限、不主动送进去。
		var touch: float = tip_limit - (KICK_BITE if damage > 0 else 0.0)
		striker.play(
			strike,
			front_limit,
			tip_limit,
			0.0,
			KICK_FROM if kick else 0,
			KICK_ADVANCE_MAX if kick else 0.0,
			touch
		)
	else:
		await _lunge(attacker)
		if damage > 0 and guard != null:
			_on_hit(&"", guard, attacker, defense)
	while _active and _any_playing():
		if cue > 0 and striker.frame >= cue:
			guard.play(defend, INF, INF, _dodge_back(defense))
			cue = 0
		await get_tree().process_frame
	if striker != null and striker.hit_reached.is_connected(on_hit):
		striker.hit_reached.disconnect(on_hit)
	for sprite: Hd2dIndexedSprite in sprites:
		if sprite != null:
			sprite.play(&"idle")


## RC-096：显示侧 side 在最近一次交锋里被推了（玩家看 push_player，对手看 push_enemy）。
func _deck_pushed(side: int) -> bool:
	var push: int = _deck_report.get("push_player" if side == 0 else "push_enemy", 0)
	return push > 0


## 第三种防御（闪避）往后撤 DODGE_BACK，其余防御原地。
static func _dodge_back(defense: int) -> float:
	return DODGE_BACK if defense == 2 else 0.0


func _on_hit(_state: StringName, guard: Hd2dIndexedSprite, attacker: int, defense: int) -> void:
	if is_instance_valid(guard):
		guard.play_through(HIT_LEAD_INS[clampi(defense, 0, HIT_LEAD_INS.size() - 1)], &"hit")
	# 打击感：接触点取守方站位朝攻方一侧、胸口高度。
	var toward: float = signf(stands[attacker] - stands[1 - attacker])
	var at: Vector3 = Vector3(stands[1 - attacker] + toward * 0.3, 1.0, 0.1)
	DuelImpact.hit(board.stage.world, board.stage.camera(), at, sprites, animation_speed)


func _any_playing() -> bool:
	for sprite: Hd2dIndexedSprite in sprites:
		if sprite != null and sprite.state != &"idle" and sprite.is_playing():
			return true
	return false


func _lunge(display_actor: int) -> void:
	var fighter: Hd2dBillboard = fighters[display_actor]
	var stand: Vector3 = Vector3(stands[display_actor], 0, 0)
	fighter.position = stand + Vector3(LUNGE * (1 if display_actor == 0 else -1), 0, 0)
	if animation_speed > 0.0:
		await get_tree().create_timer(0.08 / animation_speed).timeout
	fighter.position = stand


## 余额到 0 或上限时分出胜负：显示余额为上限是左边玩家获胜，为 0 是对手获胜；交锋数用尽时都待机。
## 甲板读招在终局结果框出来时就已播过（_request_deck），这里不重播。
func _play_outcome(shown: int) -> void:
	if (shown != 0 and shown != MAX_BALANCE) or _ended:
		return
	_play_winner(0 if shown == MAX_BALANCE else 1)


## 赢的一方播胜利、输的一方倒地（11-10 用户定：甲板读招终局先用倒地动作，落海动作后补）。
## 镜头：贴身时朝赢家推近；拉开了距离（逼到船舷时常见）镜头不动——推近或平移都会把倒地的人挤到结果卷轴底下、
## 或露出甲板尽头外的空白（主导 11-20：终局两人都要完整入画）。
func _play_winner(winner: int) -> void:
	_ended = true
	if absf(stands[1] - stands[0]) <= DECK_HALF_GAPS[0] * 2.0 + 0.01:
		DuelImpact.push_in(board.stage.camera(), stands[winner] * 0.35, animation_speed)
	for side: int in 2:
		if sprites[side] != null:
			sprites[side].play(&"victory" if side == winner else &"down")


## 人物有单挑素材时换下剪影：主角取 original:person:{n}:duel:*，其余对手取对手原型 hd2d:duel:{key}:*
## （Hd2dDuelCast）。缺素材经 ArtResolver 解析（严格模式能报出），画面仍用剪影。
## 对手的起手动作：kind 为攻、守、技（StringName），空为亮牌后换回普通待机。只在对手站着待机时换。
func show_tell(kind: StringName) -> void:
	var sprite: Hd2dIndexedSprite = sprites[1]
	if sprite == null or not (sprite.state == &"idle" or sprite.state in TELLS.values()):
		return
	var variant: StringName = TELLS.get(kind, &"idle")
	if sprite.has_state(variant):
		sprite.queue_loop(variant)
	elif kind == &"skill":
		sprite.queue_loop(&"idle", TELL_HOLD_FROM, TELL_HOLD_FRAMES)
	else:
		sprite.queue_loop(&"idle")


func _load_fighter(side: int, person_id: int) -> void:
	if sprites[side] != null:
		sprites[side].queue_free()
		sprites[side] = null
	fighters[side].visible = true
	var prefix: String = (
		cast.prefix(session.ctx.data, session.ctx.state, person_id) if session != null else ""
	)
	if not debug_prefix[side].is_empty():
		prefix = debug_prefix[side]
	if side == 1 and not tutor_pack.is_empty():
		prefix = "hd2d:duel:" + tutor_pack
	if resolver == null or prefix.is_empty():
		return
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	var optional: Array[StringName] = HIT_LEAD_INS.duplicate()
	optional.append_array(TELLS.values())
	optional.append(KICK)
	optional.append(STEP_FORWARD)
	optional.append(HIT_HEAVY)
	if not sprite.load_sequences(resolver, prefix, DUEL_STATES, optional):
		sprite.free()
		return
	sprite.name = "Fighter%d" % side
	sprite.speed = animation_speed
	sprite.facing_right = side == 0
	sprite.position = Vector3(stands[side], 0, 0)
	board.stage.world.add_child(sprite)
	# 剑影由引擎实时画（hd2d-duel-trail.md），按攻击动作逐帧的剑身数据。
	var trail: DuelSwordTrail = DuelSwordTrail.new(sprite)
	trail.speed = animation_speed
	sprite.add_child(trail)
	sprite.play(&"idle")
	sprites[side] = sprite
	fighters[side].visible = false


func is_menu_waiting() -> bool:
	if deck != null and deck.waiting:
		return true
	if hud != null:
		return hud.is_waiting()
	return overlay != null and overlay.waiting


func _unhandled_input(event: InputEvent) -> void:
	if _active and board != null and board == Hd2dOverlayViewport.top_shown():
		board.consume_pointer(event)


func set_input_paused(value: bool) -> void:
	overlay.paused = value
	if hud != null:
		hud.paused = value
	if deck != null:
		deck.paused = value


## HD 皮肤：宿主挂上单挑面板（ui-hd2d.md §6.9）。隐藏旧面板、状态文字、右栏与余额条，
## 面板的指令接到 _selected，并立刻整份发一次状态。
func attach_hud(value: HdDuelHud) -> void:
	hud = value
	hud.command.connect(_selected)
	hud.paused = overlay.paused
	for control: Control in [
		overlay.panel, overlay.status, panels.status_box, panels.info, balance
	]:
		control.hide()
	_layout()
	_push_hud()


## 整份发给面板：名牌（名字、头像人物、按玩家一方换算的体力）、回合、最近一次交锋文字与菜单。
func _push_hud(menu: CombatHudMenu = null) -> void:
	if hud == null or not is_instance_valid(hud):
		return
	var state: DuelHudState = DuelHudState.new()
	state.exchange = exchange
	state.max_exchanges = MAX_EXCHANGES
	var shown: int = _display_balance(_balance)
	state.player = _hud_side(_player_id, shown)
	state.opponent = _hud_side(_opponent_id, MAX_BALANCE - shown)
	if _max_hp > 0:
		for side: DuelHudSide in [state.player, state.opponent]:
			side.max_value = _max_hp
		state.player.value = maxi(_hp[0], 0)
		state.opponent.value = maxi(_hp[1], 0)
	state.message = overlay.status.text if exchange > 0 else ""
	state.menu = menu
	hud.show_state(state)
	if deck != null:
		# 甲板读招：名牌（B 方案窄卷轴）、余额拉锯条、第几次交锋都由出牌界面画，面板的名牌收起。
		for plate: PanelContainer in hud.plates:
			plate.hide()
		hud.round_plate.hide()
		var names: Array[String] = [_person_name(_player_id), _person_name(_opponent_id)]
		var faces: Array[Texture2D] = [hud.face(_player_id), hud.face(_opponent_id)]
		var world: GameState = session.ctx.state
		var keys: Array[StringName] = [
			HdDuelPlateFace.person_plate_key(resolver, world, _player_id),
			HdDuelPlateFace.person_plate_key(resolver, world, _opponent_id),
		]
		if not tutor_pack.is_empty():
			names[1] = DeckDuelCatalog.line_of(TUTOR_NAME)
			faces[1] = DialogMedallion.face_for(resolver, TUTOR_FACE)
			keys[1] = HdDuelPlateFace.plate_key(resolver, TUTOR_FACE)
		var busts: Array[Texture2D] = []
		var flips: Array[bool] = []
		for key: StringName in keys:
			busts.append(HdDuelPlateFace.plate(resolver, key))
			flips.append(HdDuelPlateFace.flip_allowed(resolver, key))
		deck.frame.set_fighters(names, faces, busts, flips)


## 暗牌交锋：HD 出牌界面已退役（--duel=cards 已去掉），只有 core 默认值还会走到。问扣哪张（或推演四选一）：
## 挂了 HD 面板摊成底部指令按钮，没挂面板时摊成右栏按钮（都经 DuelClashMenu）。HD 这一支是过渡件，随 core 退役一起删。
func _request_clash(spec: DuelClashSpec, owner: FlowContext) -> DuelCommand:
	_spec = spec
	_hp = [spec.player_hp, spec.opponent_hp]
	_max_hp = spec.max_hp
	var result: DuelCommand
	if hud != null:
		overlay.status.text = DuelClashMenu.status(spec, overlay.label)
		_push_hud(DuelClashMenu.hud_menu(spec, overlay.label))
		result = await answered
		_push_hud()
	else:
		DuelClashMenu.fill(overlay, spec)
		result = await answered
		overlay.finish()
	_spec = null
	if session.ctx != owner:
		result.cancelled = true
	return result


func _clash_hp(data: Dictionary) -> void:
	if data.has("player_hp"):
		var mine: int = data["player_hp"]
		var theirs: int = data["opponent_hp"]
		_hp = [mine, theirs]


func _hud_side(person_id: int, value: int) -> DuelHudSide:
	var side: DuelHudSide = DuelHudSide.new()
	side.person_id = person_id
	side.display_name = _person_name(person_id) if session != null and person_id >= 0 else ""
	side.value = value
	side.max_value = MAX_BALANCE
	return side


## 攻防菜单：选项文字按当前语言格式化，图标按攻防三项给；取消照发（流程会忽略）。
func _hud_menu(spec: DuelInputSpec) -> CombatHudMenu:
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = spec.id
	var icons: Array[String] = ATTACK_ICONS if spec.id == &"duel.attack" else DEFENSE_ICONS
	for option: MenuOption in spec.options:
		var icon: String = icons[option.value] if option.value >= 0 and option.value < 3 else ""
		menu.options.append(
			CombatHudOption.make(
				overlay.label(option.label), &"choice", option.value, option.enabled, icon
			)
		)
	return menu


func leave() -> void:
	if overlay != null:
		overlay.paused = false
	_active = false
	_queue.clear()
	_release_deck()
	if _spec != null:
		_selected(&"cancel", 0)
	if overlay != null:
		overlay.finish()


func _display_balance(value: int) -> int:
	return value if _player_side == 0 else MAX_BALANCE - value


func configure_presentation(labeler: Callable, theme: Theme, layer: int) -> void:
	overlay.labeler = labeler
	overlay.root.theme = theme
	overlay.layer = layer


func hide_view() -> void:
	overlay.root.hide()


func refresh_layout() -> void:
	for button: Button in overlay.buttons:
		UiScale.touch_minimum(button)
		UiScale.control_font(button, 18)
	_layout()


func _person_name(id: int) -> String:
	var person: Person = session.ctx.state.person(id)
	if person == null:
		return "—"
	# 用户 2026-10-26：人物全名一律带分隔点，取原版全名模板（自定义名同样适用）。
	return overlay.label(InformationText.person_name(person))


## 命令侧栏、信息栏与状态文字的屏幕区域。
func protected_ui_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	if hud != null and is_instance_valid(hud):
		result.append_array(hud.rects())
	elif is_instance_valid(overlay):
		result.append(overlay.panel.get_global_rect())
		result.append(overlay.status.get_global_rect())
		result.append_array(panels.rects())
	return result


## 光照随钟点：接舷单挑读 WorldService 的 get_palette_selection() 与 is_storm()，剧情单挑读 CityService
## 按当前钟点的选表；拿不到服务时用昼。LUT 经舞台解析，素材缺失时不调色。
func _apply_light() -> void:
	board.stage.art = resolver
	var key: StringName = &"day"
	if session != null and session.ctx != null:
		var services: Services = session.ctx.services
		if naval and services.world != null:
			var world: WorldService = services.world
			key = Hd2dLightPreset.key_for(world.get_palette_selection(), world.is_storm())
		elif not naval and services.city != null and services.calendar != null:
			var city: CityService = services.city
			key = Hd2dLightPreset.key_for(city.get_palette_selection(services.calendar.get_clock()))
	var scene: Dictionary = desc_reader.scene(&"duel")
	var presets: Dictionary = BattleLook.merged_presets(
		desc_reader.lights(), Hd2dSceneDesc.section(scene, "light_overrides")
	)
	board.stage.apply_light(Hd2dLightPreset.from_desc(presets, key))
	_tint_backdrop()


## 剧情直接单挑在港内时借当前港口的城市侧视取景，其余（接舷单挑、新手引导、不在港内、城市搭不出来）用甲板。
func _pick_stage() -> Node3D:
	if not naval and tutor_pack.is_empty() and session != null and session.ctx != null:
		var street: Node3D = Hd2dCitySideFraming.build(
			session.ctx.data, session.ctx.state, desc_reader, resolver
		)
		if street != null:
			return street
	var scene: Dictionary = desc_reader.scene(&"duel")
	return Hd2dDuelDeck.new(Hd2dSceneDesc.section(scene, "deck")).build(resolver)


## 教学开始、结束时按 _pick_stage 换舞台；种类没变（甲板换甲板）就留着原舞台，不打断正在播的演出。
func _restage() -> void:
	var want_deck: bool = naval or not tutor_pack.is_empty()
	if stage_root != null and (stage_root.name == &"DuelDeck") == want_deck:
		return
	var next: Node3D = _pick_stage()
	if stage_root != null and next.name == stage_root.name:
		next.free()
		return
	_set_stage(next)


func _set_stage(next: Node3D) -> void:
	if stage_root != null:
		# 先摘下再释放，新舞台才能用同一个节点名。
		stage_root.get_parent().remove_child(stage_root)
		stage_root.queue_free()
	stage_root = next
	if deck != null:
		deck.ashore = next.name != &"DuelDeck"
	board.stage.world.add_child(next)
	board.stage.world.move_child(next, 0)
	_tint_backdrop()


## UX-045：甲板远景不受光，换舞台、换光照时按夜色单独调暗。人物和兵器由舞台光照提亮。
func _tint_backdrop() -> void:
	if stage_root == null or stage_root.name != &"DuelDeck":
		return
	var light: Hd2dLightPreset = board.stage.light
	var night: bool = light.key == &"night"
	for part: String in ["Sky", "Sea"]:
		var mesh: MeshInstance3D = stage_root.get_node(part)
		var surface: StandardMaterial3D = mesh.material_override
		surface.albedo_color = light.ambient_color if night else Color.WHITE
	var ship: Sprite3D = stage_root.get_node_or_null("FarShip")
	if ship != null:
		var base: Color = ship.get_meta(&"day_tint")
		ship.modulate = base * light.sprite_tint if night else base


## 甲板读招：出牌界面问出什么；先按当前距离走到位。
func _request_deck(spec: DeckDuelSpec, owner: FlowContext) -> DuelCommand:
	_spec = spec
	# 战报在出牌界面的亮牌区，名牌下的状态框不再写开场与交锋文字。
	overlay.status.text = ""
	_push_hud()
	await _deck_walk(spec.distance)
	var board_ui: HdDuelDeckBoard = _deck_board()
	if board_ui.dealing:
		await board_ui.dealt
	if spec.finished != 2:
		# 终局：等最后一手的亮牌、收牌与出招动画放完，再同时出结果框和胜负动作。
		while _draining:
			await get_tree().process_frame
		if spec.finished in [1, -1] and not _ended:
			_play_winner(0 if spec.finished > 0 else 1)
	# 上一手的中央结论至少留够时间再收（定稿 B/10），然后才摊开这一手的手牌。
	await board_ui.settled()
	board_ui.show_spec(spec)
	var result: DuelCommand = await board_ui.answered
	_spec = null
	if session.ctx != owner:
		result.cancelled = true
	return result


func _deck_board() -> HdDuelDeckBoard:
	if deck == null:
		deck = HdDuelDeckBoard.new()
		deck.name = "DeckBoard"
		overlay.root.add_child(deck)
		deck.paused = overlay.paused
		var detail: HdDuelDeckDetail = deck.get(&"_detail")
		detail.avoid = _fighter_rects
		deck.plate.avoid = _fighter_rects  # 贴身时结算块让开两人（方案 D）
		deck.ashore = stage_root != null and stage_root.name != &"DuelDeck"
	return deck


## 两人身体在屏幕上的范围，说明卡与终局牌据此让开（主导 11-20）。有精灵时按实际画出的帧
## （倒地的人按倒地末帧、站着的按当前动作各帧并集），占位人物按身高身宽估。
func _fighter_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var camera: Camera3D = board.stage.camera() if board != null else null
	if camera == null or board.viewport.size.x <= 0:
		return rects
	var scale: Vector2 = board.size / Vector2(board.viewport.size)
	var origin: Vector2 = board.get_global_rect().position
	for side: int in 2:
		var node: Node3D = sprites[side] if sprites[side] != null else fighters[side]
		if node == null or not node.is_inside_tree():
			continue
		var sprite: Hd2dIndexedSprite = sprites[side]
		if sprite != null and not sprite.state.is_empty():
			# 有精灵时取实际画出来的范围：倒地的人取倒地末帧（横躺，比站姿宽而矮），站着的人取当前动作
			# 各帧的并集（不随帧抖；按身高估的矩形上下都比画面里的人大，终局牌会误判压人不挪，主导 11-23）。
			var down: bool = sprite.state == &"down"
			var box: Rect2 = (
				sprite.frame_bounds(&"down") if down else sprite.sequence_bounds(sprite.state)
			)
			var low: Vector3 = node.to_global(Vector3(box.position.x, box.position.y, 0))
			var high: Vector3 = node.to_global(Vector3(box.end.x, box.end.y, 0))
			var a: Vector2 = camera.unproject_position(low) * scale + origin
			var b: Vector2 = camera.unproject_position(high) * scale + origin
			rects.append(Rect2(a.min(b), (a - b).abs()))
			continue
		var feet: Vector3 = node.global_position
		var foot: Vector2 = camera.unproject_position(feet) * scale + origin
		var head: Vector2 = camera.unproject_position(feet + Vector3(0, 1.9, 0)) * scale + origin
		var side_at: Vector2 = (
			camera.unproject_position(feet + Vector3(0.45, 0, 0)) * scale + origin
		)
		var half: float = absf(side_at.x - foot.x)
		rects.append(Rect2(foot.x - half, head.y, half * 2.0, foot.y - head.y))
	return rects


## 按距离（1 贴身 … 3 两步之外）把双方走到位：拉开时播受击后仰凑后退，靠近时待机滑步。
func _deck_walk(distance: int) -> void:
	var half: float = DECK_HALF_GAPS[clampi(distance - 1, 0, DECK_HALF_GAPS.size() - 1)]
	var target: Array[float] = [-half, half]
	if is_equal_approx(target[1], stands[1]):
		return
	var backing: bool = target[1] > stands[1]
	stands = target
	var nodes: Array[Node3D] = []
	for side: int in 2:
		var node: Node3D = sprites[side] if sprites[side] != null else fighters[side]
		nodes.append(node)
		# RC-096：只有这一手被推的一方播受击；主动后退、拉开距离的不再播受击（现有帧没有后撤步，暂用待机平移）。
		var pushed: bool = _deck_report.is_empty() or _deck_pushed(side)
		if backing and pushed and sprites[side] != null and animation_speed > 0.0:
			# RC-096：重受击还在放就接着放（人物随走位后退），不再从头换成普通受击。
			if not (sprites[side].state == HIT_HEAVY and sprites[side].is_playing()):
				sprites[side].play(&"hit")
	if animation_speed <= 0.0 or not is_inside_tree():
		for side: int in 2:
			nodes[side].position.x = stands[side]
		return
	# RC-096（用户 12-08 定）：走位期间手牌栏收到底，脚下动作全程可见；收放与走位同时进行，不拉长整手。
	# RC-483：亮牌时多半已收下（这里不重复收）；走完不升，留到下一手摊牌时由出牌界面升起。
	var board_ui: HdDuelDeckBoard = _deck_board()
	if board_ui != null:
		board_ui.sink_hand(true)
	# RC-096：靠近时有垫步帧的一方播垫步（帧内前移一档），播完把站位换到新档再接待机，不整体平移。
	var stepping: Array[bool] = [false, false]
	if not backing:
		for side: int in 2:
			var sprite: Hd2dIndexedSprite = sprites[side]
			if sprite != null and sprite.has_state(STEP_FORWARD):
				stepping[side] = true
				_step_forward(sprite, stands[side])
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_interval(0.0)
	for side: int in 2:
		if stepping[side]:
			continue
		(
			tween
			. tween_property(
				nodes[side], "position:x", stands[side], DECK_STEP_SECONDS / animation_speed
			)
			. set_trans(Tween.TRANS_QUAD)
			. set_ease(Tween.EASE_OUT)
		)
	await tween.finished
	for side: int in 2:
		var sprite: Hd2dIndexedSprite = sprites[side]
		if sprite != null and not stepping[side]:
			sprite.play(&"idle")
	while (
		_active
		and is_inside_tree()
		and (
			stepping[0] and sprites[0].state == STEP_FORWARD
			or stepping[1] and sprites[1].state == STEP_FORWARD
		)
	):
		await get_tree().process_frame


## RC-096：受击动作名（有重受击帧用重受击，否则普通受击）。
static func hit_state(sprite: Hd2dIndexedSprite) -> StringName:
	return HIT_HEAVY if sprite.has_state(HIT_HEAVY) else &"hit"


## RC-096：一次垫步走一档（DECK_HALF_GAPS 相邻两档差 0.55 米，与垫步帧内的步幅一致）；跨两档就连走两步。
func _step_forward(sprite: Hd2dIndexedSprite, to: float) -> void:
	var gap: float = absf(to - sprite.position.x)
	var steps: int = maxi(1, roundi(gap / 0.55))
	var toward: float = signf(to - sprite.position.x)
	for step: int in steps:
		sprite.play(STEP_FORWARD)
		await sprite.finished
		sprite.position.x += toward * gap / steps
	sprite.position.x = to
	sprite.play(&"idle")


## 收掉甲板读招界面；还在等回答时先答“取消”，让流程那头的等待结束。
func _release_deck() -> void:
	if deck == null:
		return
	var board_ui: HdDuelDeckBoard = deck
	deck = null
	if board_ui.dealing:
		board_ui.dealing = false
		board_ui.dealt.emit()
	if board_ui.waiting:
		var answer: DuelCommand = DuelCommand.new()
		answer.cancelled = true
		board_ui.waiting = false
		board_ui.answered.emit(answer)
	board_ui.queue_free()
