# RC-096（用户 12-08 看样片后定“按这版做下去”）：甲板读招一次交锋按结算类型（report.note）分派双方动作，
# 让“文案说了什么、画面就演什么”：互砍双方都出刀都吃命中；先打中时慢的一方起手被打断；架住有格挡火花，
# 挨了反推的攻方后仰；走步、落空的一方不再摆格挡；够不着的攻击照样挥空。只用现有帧，不改规则与随机。
class_name DeckExchange
extends RefCounted

## 慢的一方比快的一方晚到命中的帧数（被打断前它已经起手）。
const LATE: int = 8
## 格挡火花的顿帧（秒）。
const BLOCK_STOP: float = 0.08
## 变速：命中帧前 LEAD 帧以外的起手按 WINDUP 倍、命中后 TAIL 帧以外的收势按 RECOVER 倍放（帧一张不少，只是放得快）。
const WINDUP: float = 1.8
const RECOVER: float = 2.0
const LEAD: int = 9
const TAIL: int = 5

const STRIKE: StringName = &"strike"
const WHIFF: StringName = &"whiff"
const GUARD: StringName = &"guard"
const DODGE: StringName = &"dodge"
const IDLE: StringName = &"idle"


## 一次交锋。显示侧 0 是玩家、1 是对手（报告是玩家视角）。
static func play(view: Hd2dDuelView, report: Dictionary) -> void:
	var sprites: Array[Hd2dIndexedSprite] = view.sprites
	if sprites[0] == null or sprites[1] == null or view.animation_speed <= 0.0:
		return
	var plan: Dictionary = plan_of(report)
	var roles: Array[StringName] = plan["roles"]
	var hits: Array[bool] = plan["hits"]  # hits[s]：s 的刀落在对方身上（命中）
	var blocks: Array[bool] = plan["blocks"]  # blocks[s]：s 的刀被对方架住
	var recoil: Array[bool] = plan["recoil"]  # recoil[s]：s 挨了反推（后仰）
	var player_move: int = report.get("player_move", 1)
	var enemy_move: int = report.get("enemy_move", 1)
	var player_guard: int = report.get("player_guard", 1)
	var enemy_guard: int = report.get("enemy_guard", 1)
	var moves: Array[int] = [player_move, enemy_move]
	var guards: Array[int] = [player_guard, enemy_guard]
	var names: Array[StringName] = [&"", &""]
	for side: int in 2:
		names[side] = _attack_name(sprites[side], moves[side])
	# 起播时刻（帧，按 24 fps 计）：让各自的命中帧落在想要的先后上。
	var start: Array[int] = [0, 0]
	var hit_at: Array[int] = [-1, -1]
	for side: int in 2:
		if roles[side] in [STRIKE, WHIFF]:
			hit_at[side] = maxi(0, sprites[side].hit_frame(names[side]))
	var first: int = plan.get("first", -1)
	if roles[0] in [STRIKE, WHIFF] and roles[1] in [STRIKE, WHIFF]:
		if first < 0:
			# 同时：命中帧对齐。
			var later: int = maxi(hit_at[0], hit_at[1])
			start = [later - hit_at[0], later - hit_at[1]]
		else:
			var slow: int = 1 - first
			start[slow] = maxi(0, hit_at[first] + LATE - hit_at[slow])
	# 守方在攻方第 cue 帧起播格挡，架势帧对上命中帧。
	var striker: int = 0 if roles[0] in [STRIKE, WHIFF] else 1
	for side: int in 2:
		if roles[side] in [GUARD, DODGE]:
			var guard_name: StringName = StringName("defend_%d" % (guards[side] + 1))
			var key: int = maxi(0, sprites[side].key_frame(guard_name))
			start[side] = start[1 - side] + maxi(0, hit_at[1 - side] - key)
	var started: Array[bool] = [false, false]
	var struck: Array[bool] = [false, false]
	var pending: Array[bool] = [false, false]
	var clock: float = 0.0
	var done: bool = false
	while view.is_inside_tree() and not done:
		var frame: int = floori(clock * 24.0)
		for side: int in 2:
			var sprite: Hd2dIndexedSprite = sprites[side]
			if not started[side] and frame >= start[side]:
				started[side] = true
				var both: bool = roles[1 - side] in [STRIKE, WHIFF]
				_start(view, side, roles[side], names[side], guards[side], hits[side], both)
			# 出刀的一方到命中帧：按计划给对方命中、格挡或后仰（被打断的一方不会走到这里）。
			if (
				started[side]
				and not struck[side]
				and roles[side] == STRIKE
				and sprite.state == names[side]
				and sprite.frame >= hit_at[side]
			):
				struck[side] = true
				# 互砍：对方自己的刀还没落下时先只给火花与顿帧，等它的刀也落下再一起转受击。
				var deferred: bool = roles[1 - side] == STRIKE and not struck[1 - side]
				_land(
					view,
					side,
					hits[side],
					blocks[side],
					recoil[side],
					guards[1 - side],
					roles,
					deferred
				)
				if deferred:
					pending[1 - side] = true
				if pending[side]:
					pending[side] = false
					sprite.play(Hd2dDuelView.hit_state(sprite))
		var main: Hd2dIndexedSprite = sprites[striker]
		if main.state == names[striker] and hit_at[striker] > 0:
			_tempo(view, main, sprites[1 - striker], hit_at[striker])
		await view.get_tree().process_frame
		var dt: float = view.get_process_delta_time() * view.animation_speed
		clock += dt * (WINDUP if frame < hit_at[striker] - LEAD else 1.0)
		done = started[0] and started[1] and not _busy(sprites)
	for sprite: Hd2dIndexedSprite in sprites:
		if sprite != null:
			sprite.speed = view.animation_speed
			sprite.play(&"idle")


## 按结算类型定双方角色。返回 roles、hits、blocks、recoil（各按显示侧）与 first（先命中的一侧，-1 为同时）。
static func plan_of(report: Dictionary) -> Dictionary:
	var note: StringName = StringName(str(report.get("note", "wait")))
	var kinds: Array[String] = [
		str(report.get("player_kind", "")), str(report.get("enemy_kind", ""))
	]
	var push_enemy: int = report.get("push_enemy", 0)
	var push_player: int = report.get("push_player", 0)
	var push: Array[int] = [push_enemy, push_player]
	var roles: Array[StringName] = [IDLE, IDLE]
	var hits: Array[bool] = [false, false]
	var blocks: Array[bool] = [false, false]
	var recoil: Array[bool] = [false, false]
	var first: int = -1
	# 出手方：出攻牌、且（双方都出攻牌时）推到对方的一侧。
	var attacker: int = 0 if kinds[0] == "attack" else 1
	if kinds[0] == "attack" and kinds[1] == "attack":
		attacker = 0 if push[0] >= push[1] else 1
	var other: int = 1 - attacker
	match note:
		&"trade":
			roles = [STRIKE, STRIKE] as Array[StringName]
			hits = [true, true] as Array[bool]
		&"faster", &"slower", &"out_reached":
			first = attacker
			roles[attacker] = STRIKE
			roles[other] = WHIFF
			hits[attacker] = true
		&"guard_pierced", &"guard_broken", &"twin_through":
			roles[attacker] = STRIKE
			roles[other] = GUARD
			hits[attacker] = true
		&"dodge_caught":
			roles[attacker] = STRIKE
			roles[other] = DODGE
			hits[attacker] = true
		&"heavy_guarded", &"parried", &"parried_clean":
			roles[attacker] = STRIKE
			roles[other] = GUARD
			blocks[attacker] = true
			recoil[attacker] = push[other] > 0
		&"dodged":
			roles[attacker] = STRIKE
			roles[other] = DODGE
		&"stepped_into", &"caught_moving":
			roles[attacker] = STRIKE
			hits[attacker] = true
		&"both_short":
			roles = [WHIFF, WHIFF] as Array[StringName]
		&"player_short":
			roles[0] = WHIFF
			roles[1] = _stance(kinds[1])
		&"enemy_short":
			roles[1] = WHIFF
			roles[0] = _stance(kinds[0])
	return {"roles": roles, "hits": hits, "blocks": blocks, "recoil": recoil, "first": first}


## 对手挥刀时，出架、闪的一方照牌摆架势或后跳；走步的一方不动（走位另播）。
static func _stance(kind: String) -> StringName:
	match kind:
		"guard":
			return GUARD
		"dodge":
			return DODGE
	return IDLE


## both：对方也在出刀（互砍、先打中、够不着）。这时两人都会垫步上前，各自只能占用中间空隙的一半：
## 身体前沿以中线往回 MIN_GAP 的一半为上限，刀尖以对方收紧后的身体前沿为准（主导 12-07：互砍时两人叠在一起）。
static func _start(
	view: Hd2dDuelView,
	side: int,
	role: StringName,
	name: StringName,
	guard: int,
	hit: bool,
	both: bool = false
) -> void:
	var sprite: Hd2dIndexedSprite = view.sprites[side]
	match role:
		STRIKE, WHIFF:
			var other: Hd2dIndexedSprite = view.sprites[1 - side]
			var gap: float = absf(view.stands[1] - view.stands[0])
			var face: float = gap - other.front_meters(&"idle", 0)
			var front_limit: float = face - Hd2dDuelView.MIN_GAP
			if both:
				var mine: float = sprite.front_meters(&"idle", 0)
				var theirs: float = other.front_meters(&"idle", 0)
				var share: float = maxf(0.0, (gap - mine - theirs - Hd2dDuelView.MIN_GAP) * 0.5)
				front_limit = mine + share
				face = gap - (theirs + share)
			var kick: bool = name == Hd2dDuelView.KICK
			var bite: float = Hd2dDuelView.KICK_BITE if kick else Hd2dDuelView.BITE
			var tip: float = face + (bite if hit else 0.0)
			# 挥空的一方刀尖停在对方身前（够不着）。
			if role == WHIFF:
				tip = face - 0.25
			sprite.play(
				name,
				front_limit,
				tip,
				0.0,
				Hd2dDuelView.KICK_FROM if kick else 0,
				Hd2dDuelView.KICK_ADVANCE_MAX if kick else 0.0,
				tip - (Hd2dDuelView.KICK_BITE if hit else 0.0)
			)
		GUARD:
			sprite.play(StringName("defend_%d" % (guard + 1)), INF, INF, 0.0)
		DODGE:
			sprite.play(&"defend_3", INF, INF, Hd2dDuelView.DODGE_BACK)


## 出刀方到命中帧：命中（对方受击：格挡、闪的从架势过渡，挥空中的被打断，站着的直接受击）、
## 被架住（格挡火花、短顿帧，挨反推的攻方后仰），其余（闪开）什么都不做。
static func _land(
	view: Hd2dDuelView,
	side: int,
	hit: bool,
	blocked: bool,
	recoil: bool,
	guard: int,
	roles: Array[StringName],
	deferred: bool = false
) -> void:
	var victim: Hd2dIndexedSprite = view.sprites[1 - side]
	var toward: float = signf(view.stands[side] - view.stands[1 - side])
	# 闪光落在被刺者当前帧的躯干上：身体前沿往里收 0.12 米（前沿含垫步与后撤，主导 12-07：闪光落在身后）。
	var body: float = victim.position.x + toward * maxf(0.0, victim.front_meters() - 0.12)
	var at: Vector3 = Vector3(body, 1.0, 0.1)
	if hit:
		if deferred:
			pass
		elif roles[1 - side] in [GUARD, DODGE]:
			victim.play_through(
				Hd2dDuelView.HIT_LEAD_INS[clampi(guard, 0, Hd2dDuelView.HIT_LEAD_INS.size() - 1)],
				&"hit"
			)
		else:
			victim.play(Hd2dDuelView.hit_state(victim))
		DuelImpact.hit(
			view.board.stage.world,
			view.board.stage.camera(),
			at,
			view.sprites,
			view.animation_speed,
			true
		)
	elif blocked:
		var spark: Sprite3D = DuelImpact.spark(at + Vector3(toward * 0.15, 0.2, 0))
		spark.scale = Vector3.ONE * 0.7
		view.board.stage.world.add_child(spark)
		for sprite: Hd2dIndexedSprite in view.sprites:
			if sprite != null:
				DuelImpact._freeze(sprite, BLOCK_STOP)
		if recoil:
			# 挨了反推：攻方在火花后接受击（现有帧里最接近“被弹开后仰”的一段）。
			view.sprites[side].play(Hd2dDuelView.hit_state(view.sprites[side]))


static func _attack_name(sprite: Hd2dIndexedSprite, move: int) -> StringName:
	if move == 3:
		return (
			Hd2dDuelView.KICK if sprite.has_state(Hd2dDuelView.KICK) else Hd2dDuelView.KICK_FALLBACK
		)
	return StringName("attack_%d" % (clampi(move, 0, 2) + 1))


static func _tempo(
	view: Hd2dDuelView, main: Hd2dIndexedSprite, other: Hd2dIndexedSprite, hit_at: int
) -> void:
	var rate: float = 1.0
	if main.frame < hit_at - LEAD:
		rate = WINDUP
	elif main.frame > hit_at + TAIL:
		rate = RECOVER
	for sprite: Hd2dIndexedSprite in [main, other]:
		if sprite.speed > 0.0:
			sprite.speed = view.animation_speed * rate


static func _busy(sprites: Array[Hd2dIndexedSprite]) -> bool:
	for sprite: Hd2dIndexedSprite in sprites:
		if sprite != null and sprite.state != &"idle" and sprite.is_playing():
			return true
	return false
