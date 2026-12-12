# 单挑甲板读招新手引导（local/duel-review/新手引导分镜-甲板读招.md，用户 11-10 通过原型）。
# 第一场剧情单挑之前、对手换成己方的老水手陪练：牌和对手每一手按 content/duel/deck_tutorial.json 写死，
# 每课“气泡讲一句 → 只亮要点的牌 → 亮牌结算 → 讲解条说为什么”；第 11 课重新洗牌放手打，第 12 帧结束页。
# 输赢不计入剧情，不动主随机流（自带固定种子）；完成或跳过后发 combat.duel_tutorial_done，由表现层记“已看过”。
# 每一步都走 duel_input（DeckDuelSpec.tutorial 带这一步的说明），回答 SKIP 即跳过整个引导。
class_name DeckDuelTutorial
extends RefCounted

const PATH: String = "res://content/duel/deck_tutorial.json"
const SKIP: StringName = &"skip"
const AGAIN: int = 1
const SEED: int = 0x5a17
## 步骤类别：讲一句（点击继续）、出牌、讲解条、点错的讲解、结束页。
const BUBBLE: StringName = &"bubble"
const ASK: StringName = &"ask"
const EXPLAIN: StringName = &"explain"
const WRONG: StringName = &"wrong"
const END: StringName = &"end"
## 第 11 课打完：照正式单挑弹胜负卷轴。
const RESULT: StringName = &"result"


class Run:
	extends RefCounted
	var lessons_doc: Dictionary
	var table: DeckDuelFlow.Table
	var lesson: int = 0
	var lessons: int = 0
	var title: String = ""
	var skipped: bool = false
	var tries: int = 0
	## 这一手结算后还要讲为什么：界面亮完牌先别收。
	var hold: bool = false


## 整个引导，可“再练一次”重来。返回 true 表示走完或跳过（都算看过）。
static func run(session: BattleSession) -> bool:
	var script: Dictionary = load_script()
	if script.is_empty():
		return false
	var opponent_pack: String = str(script.get("opponent_pack", ""))
	session.ctx.events.emit(&"combat.duel_tutorial", {"active": true, "pack": opponent_pack})
	var again: bool = true
	var tries: int = 0
	while again and session.owns():
		var state: Run = Run.new()
		state.lessons_doc = script
		state.tries = tries
		var lessons: Array = script.get("lessons", [])
		state.lessons = lessons.size()
		again = await _play(session, state)
		tries += 1
	session.ctx.events.emit(&"combat.duel_tutorial", {"active": false, "pack": ""})
	if session.owns():
		session.ctx.events.emit(&"combat.duel_tutorial_done", {})
	return true


static func load_script() -> Dictionary:
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(PATH))
	return parsed if parsed is Dictionary else {}


## 一遍引导；返回是否“再练一次”。
static func _play(session: BattleSession, state: Run) -> bool:
	state.table = arranged_table(state.lessons_doc)
	DeckDuelFlow.deal(session, state.table, true)
	var lessons: Array = state.lessons_doc.get("lessons", [])
	for index: int in lessons.size():
		if state.skipped or not session.owns():
			return false
		var lesson: Dictionary = lessons[index]
		state.lesson = index + 1
		state.title = DeckDuelCatalog.line_of(str(lesson.get("title", "")))
		if lesson.get("free_play", false):
			await _free_play(session, state, lesson)
		else:
			for step: Variant in lesson.get("steps", []):
				if state.skipped or not session.owns():
					return false
				var row: Dictionary = step
				await _step(session, state, row)
	if state.skipped or not session.owns():
		return false
	var answer: DuelCommand = await _say(session, state, END, "", [], &"")
	return answer != null and answer.action != SKIP and answer.value == AGAIN


## 理好手牌、站位与推动减半的一局；两边评级相同（倍率 100）。
static func arranged_table(script: Dictionary) -> DeckDuelFlow.Table:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(SEED)
	var rating: Dictionary = script.get("rating", {})
	var sword: int = DeckDuelCatalog.number(rating, "swordplay", 50)
	var level: int = DeckDuelCatalog.number(rating, "level", 1)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, sword, level, 0, 0)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, sword, level, 0, 0)
	for pair: Array in [[me, "player_hand"], [foe, "enemy_hand"]]:
		var side: DeckDuelSide = pair[0]
		for key: Variant in script.get(pair[1], []):
			side.hand.append(StringName(str(key)))
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.sort_hand(me)
	table.game.sort_hand(foe)
	table.game.distance = DeckDuelCatalog.number(script, "start_distance", 2)
	table.game.push_percent = DeckDuelCatalog.number(script, "push_percent", 100)
	return table


## 一步：讲一句，或出一手（只开放 allow 里的行动）再讲为什么。
static func _step(session: BattleSession, state: Run, step: Dictionary) -> void:
	var game: DeckDuelMatch = state.table.game
	var momentum: int = DeckDuelCatalog.number(step, "momentum", -1)
	if momentum >= 0:
		game.player.momentum = momentum
	var text: String = DeckDuelCatalog.line_of(str(step.get("bubble", "")))
	var target: Array = step.get("target", [])
	if not step.has("enemy"):
		var tell: StringName = StringName(str(step.get("show_tell", "")))
		var flags: Dictionary = {}
		for flag: String in ["open_table", "close_table"]:
			if step.get(flag, false):
				flags[flag] = true
		# 牌表打开时先选中哪一行（第 10 课讲闪：两张闪都出过）。
		if step.has("table_row"):
			flags["table_row"] = str(step["table_row"])
		await _say(session, state, BUBBLE, text, target, tell, flags)
		return
	var enemy_key: StringName = StringName(str(step["enemy"]))
	var tell: StringName = DeckDuelAi.category(game.enemy.card(enemy_key))
	session.ctx.events.emit(&"combat.duel_tell", {"exchange": game.exchange, "kind": tell})
	var allow: Array[StringName] = []
	for key: Variant in step.get("allow", []):
		allow.append(StringName(str(key)))
	var retries: int = DeckDuelCatalog.number(step, "retry", 0)
	var wrong: String = DeckDuelCatalog.line_of(str(step.get("wrong", "")))
	var player_key: StringName = &""
	state.hold = step.has("explain")
	while session.owns() and not state.skipped:
		player_key = await _ask(session, state, text, target, tell, allow)
		if player_key == &"":
			return
		var preview: Dictionary = game.preview(player_key, enemy_key)
		if retries <= 0 or DeckDuelMatch.score_for(preview, true) > 0:
			break
		# 第 8 课猜错：不结算，讲一句再看一次（最多 retry 次，之后照常结算）。
		retries -= 1
		await _say(session, state, WRONG, wrong, ["tell"], tell)
	if state.skipped or not session.owns():
		return
	var report: Dictionary = await DeckDuelFlow.settle(session, state.table, player_key, enemy_key)
	state.hold = false
	var explain: String = DeckDuelCatalog.line_of(str(step.get("explain", "")))
	if not explain.is_empty() and session.owns():
		var extra: Dictionary = {"icon": str(step.get("icon", ""))}
		# 原型 05b：重劈把对手击退一步，对手那张牌旁挂“击退一步”。
		var before: int = report["from_distance"]
		var after: int = report["distance"]
		var pushed: int = report["push_enemy"]
		extra["knock"] = after > before and pushed > 0
		await _say(session, state, EXPLAIN, explain, [], &"", extra)


## 第 11 课：重新洗牌发牌（完整播开局摊牌），对手照常出牌但起手动作全真；连输 hint_after 手时提示一次。
static func _free_play(session: BattleSession, state: Run, lesson: Dictionary) -> void:
	for step: Variant in lesson.get("steps", []):
		var row: Dictionary = step
		await _step(session, state, row)
	var old: DeckDuelMatch = state.table.game
	var me: DeckDuelSide = DeckDuelSide.make(
		old.catalog, old.player.swordplay, old.player.battle_level, 0, 0
	)
	var foe: DeckDuelSide = DeckDuelSide.make(
		old.catalog, old.enemy.swordplay, old.enemy.battle_level, 0, 0
	)
	state.table.rng = GameRng.create_ext(SEED + 1 + state.tries)
	state.table.game = DeckDuelMatch.new(old.catalog, me, foe)
	DeckDuelFlow.deal(session, state.table)
	var game: DeckDuelMatch = state.table.game
	var hint: String = DeckDuelCatalog.line_of(str(lesson.get("hint", "")))
	var hint_after: int = DeckDuelCatalog.number(lesson, "hint_after", 2)
	var losses: int = 0
	var hinted: bool = false
	while session.owns() and not state.skipped and not game.finished():
		var enemy_key: StringName = DeckDuelAi.choose(game, game.enemy, state.table.rng)
		var tell: StringName = DeckDuelAi.category(game.enemy.card(enemy_key))
		session.ctx.events.emit(&"combat.duel_tell", {"exchange": game.exchange, "kind": tell})
		var text: String = ""
		if losses >= hint_after and not hinted:
			hinted = true
			text = hint
		var player_key: StringName = await _ask(session, state, text, ["tell"], tell, [])
		if player_key == &"":
			return
		var report: Dictionary = await DeckDuelFlow.settle(
			session, state.table, player_key, enemy_key
		)
		var pushed_me: int = report["push_player"]
		var pushed_foe: int = report["push_enemy"]
		var lost: bool = pushed_me > 0 and pushed_foe == 0
		losses = losses + 1 if lost else 0
	if session.owns() and not state.skipped:
		var spec: DeckDuelSpec = _spec(state, RESULT, "", [], &"")
		spec.actions.clear()
		spec.finished = game.result()
		spec.end_reason = DeckDuelFlow.end_reason(game)
		await _wait(session, state, spec)


## 出牌询问：只开放 allow 里的行动（空表示都可以，界面据 tutorial.allow 灰显其余）；返回选的行动，跳过返回空。
static func _ask(
	session: BattleSession,
	state: Run,
	text: String,
	target: Array,
	tell: StringName,
	allow: Array[StringName]
) -> StringName:
	while session.owns() and not state.skipped:
		var spec: DeckDuelSpec = _spec(state, ASK, text, target, tell)
		# 行动照常全给（界面照样摆出上前、后退），只开放 allow 里的；别的灰显、点了不算。
		var open: Array[String] = []
		for key: StringName in allow:
			open.append(String(key))
		spec.tutorial["allow"] = open
		var answer: DuelCommand = await _wait(session, state, spec)
		if answer == null:
			return &""
		if answer.action == DeckDuelSpec.PLAY and answer.value >= 0:
			if answer.value < spec.actions.size():
				var picked: StringName = spec.actions[answer.value]
				if allow.is_empty() or picked in allow:
					return picked
	return &""


## 讲一句（或结束页），等玩家点继续；返回回答（跳过时为空）。
static func _say(
	session: BattleSession,
	state: Run,
	kind: StringName,
	text: String,
	target: Array,
	tell: StringName,
	extra: Dictionary = {}
) -> DuelCommand:
	# 行动照留（界面照常摆上前、后退，手牌冻住），回答只当“继续”。
	var spec: DeckDuelSpec = _spec(state, kind, text, target, tell)
	spec.tutorial.merge(extra, true)
	return await _wait(session, state, spec)


## 问一次；取消视为没作答再问，跳过记下来。
static func _wait(session: BattleSession, state: Run, spec: DeckDuelSpec) -> DuelCommand:
	while session.owns():
		var answer: DuelCommand = await session.ctx.ui.duel_input(spec)
		if not session.owns():
			return null
		if answer == null or answer.cancelled:
			continue
		if answer.action == SKIP:
			state.skipped = true
			return null
		return answer
	return null


## 这一步的询问：沿用正式单挑的牌面与站位，tutorial 带课次、课名、气泡文字、高亮目标。
static func _spec(
	state: Run, kind: StringName, text: String, target: Array, tell: StringName
) -> DeckDuelSpec:
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(state.table, tell)
	var targets: Array[String] = []
	for item: Variant in target:
		targets.append(str(item))
	spec.tutorial = step_info(state.lesson, state.lessons, state.title, kind, text, targets)
	spec.tutorial["hold"] = state.hold and kind == ASK
	return spec


## 交给界面的一步：lesson 第几课（1 起）、lessons 共几课、title 课名、step 类别、text 气泡或讲解文字
## （“\n”换行，最多两行）、target 高亮目标（tug、rail、tell、distance、momentum、table、table_button、
## card:<牌>、disc:<行动>）。出牌询问另带 allow（只开放的行动键，空为都可以）与 hold（结算后要讲为什么，
## 亮完牌先留在桌上）；讲解条另带 icon（speed、guard、shield、feet、dodge）与 knock（对手被击退一步）。
static func step_info(
	lesson: int, lessons: int, title: String, kind: StringName, text: String, target: Array[String]
) -> Dictionary:
	return {
		"lesson": lesson,
		"lessons": lessons,
		"title": title,
		"step": kind,
		"text": text,
		"target": target,
	}
