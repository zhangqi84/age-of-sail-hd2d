# 单挑甲板读招开局的那一副实物牌（分镜 2.1，用户 11-10：参考扑克游戏的洗牌发牌，不要格子面板）：
#   a 摊牌：一摞牌从上方落到两人脚下的甲板上，向左右一抹，20 张正面朝上按组摊成微弧长带：每组第一张
#     完整露出，同组其余几张在它后面错开约五分之一牌宽，组与组之间空半张牌（主导 11-10），放在两人脚下的甲板上。
#     每组下方小纸签写“刺 ×4”，底部一行“点击或按确认键洗牌”；
#   b 扣牌：从左到右波浪式翻成牌背，纸签淡出；c 收牌：两端向中间收成一摞；
#   d 洗牌：分左右两半、牌角交错落下合拢（拱起再压平），两次，再切一次牌。收牌后牌摞上方淡入“洗牌中”纸签
#     （交互分镜表第 3 步，造型取 B/03），发牌开始时淡出；d 约 1.6 秒，点击或确认键整段加速跳到发牌（主导 11-23）。
# 发牌（e）、理牌（f）由出牌界面做：牌从 source() 飞出，thin() 让牌摞变薄。
# 摊牌等待时点击或按确认键发 shuffle_pressed；动画中点击或确认发 skip_pressed（界面据此加速跳到理牌完毕）。
class_name HdDuelDeckPool
extends Control

signal shuffle_pressed
signal skip_pressed
## 洗牌演出的关键帧（分镜 S3～S7：gathered、split、falling、arched、cut）；夹具据此定格拍图。
signal beat(name: StringName)

## 设计稿坐标（1920×1080）：两人脚底线以下的甲板上（这一阶段托盘收起，下方空着），不挡人（主导 11-10）。
## 各档同一条：两条放到脚下只能把牌缩到 720 档约 50 像素宽，不如一条（720 档约 93 像素宽）看得清。
const CARD: Vector2 = Vector2(140, 196)
## 同组其余几张在第一张后面错开的量（牌宽的比例），组与组之间的空（牌宽的比例）。
const PEEK: float = 0.2
const GROUP_GAP: float = 0.5
const CENTER_X: float = 960.0
## 牌顶（两人脚底约在 730）。
const BAND_Y: float = 764.0
## 微弧：两端比中间低多少、转多少度。
const ARC: float = 14.0
const TILT: float = 5.0
const TAG_GAP: float = 6.0
const HINT_Y: float = 1022.0
## 洗牌提示字号与描边（设计像素；主导 11-23：对齐状态条约 26，奶油色字加深描边，不垫底）。
const HINT_PT: float = 26.0
const HINT_OUTLINE: float = 8.0
## 牌摞中心；每往上一张偏移一点，看得出厚度。
const PILE_CENTER: Vector2 = Vector2(960, 870)
const PILE_STEP: Vector2 = Vector2(0.6, -1.2)
## 交错洗牌：两半分开的距离与外倾角、每张落牌的间隔与飞行时长、落下时的弧高、合拢后拱起多少（主导 11-23 同意放宽到约 1.6 秒）。
const SPLIT: Vector2 = Vector2(110, -8)
const SPLIT_TILT: float = 12.0
const FALL_EACH: float = 0.018
const FALL_TIME: float = 0.14
const FALL_ARC: float = 20.0
const ARCH: float = 14.0
const CUT_ASIDE: Vector2 = Vector2(150, -30)
## “洗牌中”纸签：设计尺寸、字号，底边离牌摞顶多少。
const BADGE: Vector2 = Vector2(300, 56)
const BADGE_PT: float = 26.0
const BADGE_GAP: float = 48.0

## 非首局摊开整副牌后等几秒自动洗牌（墙钟）。测试可拨大，让用例在固定状态（整副牌摊开、等洗牌）
## 下注入点击，不受机器快慢影响（RCW-0170 第 11 课点“跳过教学”的用例，主导 11-22）。
static var auto_hold: float = 1.0
var cards: Array[HdDuelDeckCard] = []
## 摊牌后等玩家确认。
var waiting: bool = false
## 动画在放（期间点击算跳过）。
var busy: bool = false
var hint: Label
## “洗牌中”纸签。
var badge: Label
var _tags: Array[Label] = []
## 每个纸签管的牌下标 [起, 止)。
var _tag_spans: Array[Vector2i] = []
var _origin: Vector2 = Vector2.ZERO
var _k: float = 1.0
## 收成一摞了：_lay 按牌摞摆。
var _piled: bool = false
var _speed: float = 1.0
var _tweens: Array[Tween] = []
var _landed: Array[Vector2] = []
## 摊开时每张牌的位置与转角（设计坐标，按组排好）。
var _spots: Array[Transform2D] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override(&"font_color", HdDuelDeckBoard.INK)
	hint.add_theme_color_override(&"font_outline_color", HdDuelDeckBoard.DARK_INK)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	badge = Label.new()
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_color_override(&"font_color", HdDuelDeckBoard.DARK_INK)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.hide()
	add_child(badge)
	hide()


## a 摊牌：每张一个实物牌，同名相邻（按内容表牌池顺序）；从上方落下再一抹摊开。
func show_deck(
	deck: Array, catalog: DeckDuelCatalog, hint_text: String, badge_text: String = ""
) -> void:
	for node: Node in cards + _tags:
		node.queue_free()
	cards.clear()
	_tags.clear()
	_tag_spans.clear()
	var order: Array[StringName] = []
	var counts: Dictionary[StringName, int] = {}
	for item: Variant in deck:
		var key: StringName = StringName(str(item))
		if not counts.has(key):
			order.append(key)
		counts[key] = counts.get(key, 0) + 1
	for key: StringName in order:
		_tag_spans.append(Vector2i(cards.size(), cards.size() + counts[key]))
		for copy: int in counts[key]:
			var card: HdDuelDeckCard = HdDuelDeckCard.new()
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.dress(key, catalog.card(key), catalog)
			card.show_face(catalog.card_name(key), "", 1)
			add_child(card)
			cards.append(card)
		var tag: Label = Label.new()
		tag.text = catalog.say("ui", "pool_tag", [catalog.card_name(key), counts[key]])
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.add_theme_color_override(&"font_color", HdDuelDeckBoard.DARK_INK)
		tag.set_meta(&"slip", true)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tag)
		_tags.append(tag)
	# 每组第一张压在最上面，其余几张依次垫在后面。
	var depth: int = 0
	for span: Vector2i in _tag_spans:
		for index: int in range(span.y - 1, span.x - 1, -1):
			move_child(cards[index], depth)
			depth += 1
	move_child(hint, -1)
	hint.text = hint_text
	move_child(badge, -1)
	badge.text = badge_text
	badge.hide()
	_speed = 1.0
	_piled = true
	waiting = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	show()
	_lay()
	for tag: Label in _tags:
		tag.modulate.a = 0.0
	hint.modulate.a = 0.0
	hint.show()
	# 落下：整摞从画面上方掉到中央。
	for index: int in cards.size():
		cards[index].position = _pile_spot(index) - Vector2(0, 600) * _k
	busy = true
	var drop: Tween = _tween().set_parallel(true)
	for index: int in cards.size():
		drop.tween_property(cards[index], "position", _pile_spot(index), 0.2)
	await drop.finished
	# 一抹：从中央摊成长带，纸签和提示随后淡入。
	_piled = false
	var spread: Tween = _tween().set_parallel(true)
	for index: int in cards.size():
		var spot: Transform2D = _band_spot(index)
		spread.tween_property(cards[index], "position", spot.origin, 0.3)
		spread.tween_property(cards[index], "rotation", spot.get_rotation(), 0.3)
	for tag: Label in _tags:
		spread.tween_property(tag, "modulate:a", 1.0, 0.2).set_delay(0.2)
	spread.tween_property(hint, "modulate:a", 1.0, 0.2).set_delay(0.2)
	await spread.finished
	busy = false
	waiting = true


## b 扣牌、c 收牌、d 洗牌两次加切一次（约 1.6 秒，跳过时加速）。
func shuffle() -> void:
	waiting = false
	busy = true
	hint.hide()
	# b：从左到右波浪式翻成牌背，纸签淡出。
	var fade: Tween = _tween().set_parallel(true)
	for tag: Label in _tags:
		fade.tween_property(tag, "modulate:a", 0.0, 0.2)
	var last: Tween
	for index: int in cards.size():
		last = cards[index].flip_to(false, index * 0.012, _speed)
		_tweens.append(last)
	if last != null:
		await last.finished
	# c：两端向中间收拢成一摞。
	_piled = true
	var gather: Tween = _tween().set_parallel(true)
	for index: int in cards.size():
		gather.tween_property(cards[index], "position", _pile_spot(index), 0.3)
		gather.tween_property(cards[index], "rotation", 0.0, 0.3)
	await gather.finished
	if not badge.text.is_empty():
		badge.modulate.a = 0.0
		badge.show()
		await _tween().tween_property(badge, "modulate:a", 1.0, 0.15).finished
	beat.emit(&"gathered")
	# d：交错洗两次，切一次。
	for pass_index: int in 2:
		await _riffle(pass_index == 0)
	await _cut()
	busy = false


## 跳过：现在和之后的动画都加速约 20 倍。
func skip() -> void:
	_speed = 20.0
	for tween: Tween in _tweens:
		if tween.is_valid():
			tween.set_speed_scale(_speed)


## 发牌从牌摞顶上飞出（屏幕坐标，相对父节点）。
func source() -> Vector2:
	return _pile_spot(maxi(_visible_count() - 1, 0))


## 发出去 dealt 张后牌摞变薄（一张一张从顶上拿走）。
func thin(dealt: int) -> void:
	var left: int = cards.size() - dealt
	for index: int in cards.size():
		cards[index].visible = index < left


func set_frame(origin: Vector2, k: float) -> void:
	_origin = origin
	_k = k
	_lay()


func _gui_input(event: InputEvent) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press != null and press.pressed and press.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_tap()


func _unhandled_input(event: InputEvent) -> void:
	if mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return
	if is_visible_in_tree() and GameInputActions.pressed(event, &"app_confirm"):
		get_viewport().set_input_as_handled()
		_tap()


func _tap() -> void:
	if waiting:
		shuffle_pressed.emit()
	else:
		skip_pressed.emit()


## 分左右两半、斜开，再交错落回合拢（拱起再压平）。
func _riffle(first: bool) -> void:
	var half: int = floori(cards.size() * 0.5)
	var split: Tween = _tween().set_parallel(true)
	for index: int in cards.size():
		var left: bool = index < half
		var offset: Vector2 = Vector2(-SPLIT.x if left else SPLIT.x, SPLIT.y) * _k
		split.tween_property(cards[index], "position", _pile_spot(index) + offset, 0.12)
		split.tween_property(
			cards[index], "rotation", deg_to_rad(-SPLIT_TILT if left else SPLIT_TILT), 0.12
		)
	await split.finished
	if first:
		beat.emit(&"split")
	# 交错：左一张、右一张，从底往上一张张落向中间，飞行带小弧。
	var mixed: Array[HdDuelDeckCard] = []
	for index: int in half:
		mixed.append(cards[index])
		if half + index < cards.size():
			mixed.append(cards[half + index])
	for index: int in range(half * 2, cards.size()):
		mixed.append(cards[index])
	cards = mixed
	for index: int in cards.size():
		move_child(cards[index], index)
	var fall: Tween = _tween().set_parallel(true)
	var arch: Vector2 = Vector2(0, -ARCH) * _k
	for index: int in cards.size():
		var card: HdDuelDeckCard = cards[index]
		var from: Vector2 = card.position
		var turn: float = card.rotation
		var to: Vector2 = _pile_spot(index) + arch
		var lift: float = FALL_ARC * _k
		(
			fall
			. tween_method(
				func(t: float) -> void:
					card.position = from.lerp(to, t) - Vector2(0, sin(t * PI) * lift)
					card.rotation = lerpf(turn, 0.0, t),
				0.0,
				1.0,
				FALL_TIME
			)
			. set_delay(index * FALL_EACH)
		)
	if first:
		fall.tween_callback(beat.emit.bind(&"falling")).set_delay(
			cards.size() * 0.5 * FALL_EACH + FALL_TIME * 0.5
		)
	await fall.finished
	if first:
		beat.emit(&"arched")
	var flat: Tween = _tween().set_parallel(true)
	for index: int in cards.size():
		flat.tween_property(cards[index], "position", _pile_spot(index), 0.1)
	await flat.finished


## 切牌：上半摞抬起移到一旁，再压到底下（原来的下半摞成了上面）。
func _cut() -> void:
	var half: int = floori(cards.size() * 0.5)
	var lift: Tween = _tween().set_parallel(true)
	var aside: Vector2 = CUT_ASIDE * _k
	for index: int in range(half, cards.size()):
		lift.tween_property(cards[index], "position", _pile_spot(index) + aside, 0.14)
	await lift.finished
	beat.emit(&"cut")
	var reordered: Array[HdDuelDeckCard] = []
	reordered.append_array(cards.slice(half))
	reordered.append_array(cards.slice(0, half))
	cards = reordered
	for index: int in cards.size():
		move_child(cards[index], index)
	var settle: Tween = _tween().set_parallel(true)
	for index: int in cards.size():
		settle.tween_property(cards[index], "position", _pile_spot(index), 0.14)
	await settle.finished


func _tween(owner: Node = null) -> Tween:
	var tween: Tween = (owner if owner != null else self).create_tween()
	tween.set_speed_scale(_speed)
	_tweens = _tweens.filter(func(old: Tween) -> bool: return old.is_valid())
	_tweens.append(tween)
	return tween


func _visible_count() -> int:
	var count: int = 0
	for card: HdDuelDeckCard in cards:
		if card.visible:
			count += 1
	return count


func _pile_spot(index: int) -> Vector2:
	var card: Vector2 = _card()
	return _origin + (PILE_CENTER - card * 0.5 + PILE_STEP * index) * _k


func _card() -> Vector2:
	return CARD


## 长带上第 index 张的位置与转角（屏幕坐标）。
func _band_spot(index: int) -> Transform2D:
	if _spots.size() != cards.size():
		_plan()
	var spot: Transform2D = _spots[index]
	return Transform2D(spot.get_rotation(), _origin + spot.origin * _k)


## 按组排出每张牌的设计坐标：一条，居中、微弧（两端略低、略向外转）。
func _plan() -> void:
	_spots.clear()
	_spots.resize(cards.size())
	var card: Vector2 = _card()
	var peek: float = card.x * PEEK
	var gap: float = card.x * GROUP_GAP
	var width: float = gap * maxi(_tag_spans.size() - 1, 0)
	for span: Vector2i in _tag_spans:
		width += card.x + peek * (span.y - span.x - 1)
	var left: float = CENTER_X - width * 0.5
	for span: Vector2i in _tag_spans:
		for index: int in range(span.x, span.y):
			var x: float = left + peek * (index - span.x)
			var u: float = (x + card.x * 0.5 - CENTER_X) / maxf(width * 0.5, 1.0)
			_spots[index] = Transform2D(deg_to_rad(TILT * u), Vector2(x, BAND_Y + ARC * u * u))
		left += card.x + peek * (span.y - span.x - 1) + gap


## 窗口缩放时按当前阶段摆好。
func _lay() -> void:
	_plan()
	var card_size: Vector2 = _card()
	for index: int in cards.size():
		var card: HdDuelDeckCard = cards[index]
		card.size = card_size * _k
		card.pivot_offset = Vector2(card.size.x * 0.5, card.size.y)
		if _piled:
			card.position = _pile_spot(index)
			card.rotation = 0.0
		else:
			var spot: Transform2D = _band_spot(index)
			card.position = spot.origin
			card.rotation = spot.get_rotation()
	var points: int = maxi(HdDuelDeckBoard.MIN_FONT, roundi(18 * _k))
	for tag_index: int in _tags.size():
		var span: Vector2i = _tag_spans[tag_index]
		# 纸签对齐整组：从第一张左沿到最后一张右沿，压在这组最低那张下面。
		var first: Vector2 = _spots[span.x].origin
		var last: Vector2 = _spots[span.y - 1].origin
		var bottom: float = maxf(first.y, last.y) + card_size.y + TAG_GAP
		var tag: Label = _tags[tag_index]
		tag.add_theme_font_size_override(&"font_size", points)
		# 张数纸签切图（count_slip），取不到时平涂羊皮纸。
		tag.add_theme_stylebox_override(
			&"normal",
			HdDuelDeckFrame.cut("count_slip", _k, [4, 4, 4, 8], HdDuelDeckFrame.flat_paper(2))
		)
		tag.clip_text = false
		var width: float = last.x + card_size.x - first.x - 8.0
		var middle: float = (first.x + last.x + card_size.x) * 0.5
		tag.size = Vector2(width * _k, 0)
		tag.position = _origin + Vector2(middle - width * 0.5, bottom) * _k
	hint.add_theme_font_size_override(
		&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(HINT_PT * _k))
	)
	hint.add_theme_constant_override(&"outline_size", maxi(2, roundi(HINT_OUTLINE * _k)))
	hint.position = _origin + Vector2(0, HINT_Y) * _k
	hint.size = Vector2(1920, 48) * _k
	# “洗牌中”纸签：羊皮纸飘带（借结算横幅缩小，同状态条），居中压在牌摞上方。
	badge.add_theme_stylebox_override(
		&"normal",
		HdDuelDeckFrame.cut(
			"result_banner", _k, [60, 4, 60, 6], HdDuelDeckFrame.flat_paper(6), 0.0, 0.4
		)
	)
	badge.add_theme_font_size_override(
		&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(BADGE_PT * _k))
	)
	var pile_top: float = PILE_CENTER.y - _card().y * 0.5
	badge.size = BADGE * _k
	badge.position = (
		_origin + Vector2(CENTER_X - BADGE.x * 0.5, pile_top - BADGE_GAP - BADGE.y) * _k
	)


## e 发牌：从牌摞顶上一张张飞出，先对手后自己轮流（每张约 70 毫秒，弧线加轻微旋转）。
## enemy_spot、player_spot 按第几张给落点（屏幕坐标）；对手的牌落地后收起（界面那头补一张牌背），
## 自己的牌牌背朝上留在托盘里，等理牌时 landed() 交给手牌。on_card(to_player) 每落一张调一次。
func deal(
	total: int,
	enemy_spot: Callable,
	player_spot: Callable,
	sizes: Array[Vector2],
	on_card: Callable
) -> void:
	busy = true
	_landed.clear()
	# 纸签先淡完再发第一张，牌不从纸签上掠过（主导 11-23 核图）。
	if badge.visible:
		var fade: Tween = _tween()
		fade.tween_property(badge, "modulate:a", 0.0, 0.15)
		await fade.finished
		badge.hide()
	var flight: Tween
	for index: int in mini(total, cards.size()):
		var card: HdDuelDeckCard = cards[cards.size() - 1 - index]
		var to_player: bool = index % 2 == 1
		var serial: int = floori(index * 0.5)
		var target: Vector2 = player_spot.call(serial) if to_player else enemy_spot.call(serial)
		var size_to: Vector2 = sizes[1] if to_player else sizes[0]
		move_child(card, -1)
		var from: Vector2 = card.position
		var size_from: Vector2 = card.size
		var lift: Vector2 = (from + target) * 0.5 + Vector2(0, -140) * _k
		var turn: float = deg_to_rad(18.0 if to_player else -18.0)
		# 补间挂在这张牌上：发牌途中跳过教学、正式单挑重新摊牌会释放这些牌，补间随牌一起停，
		# 回调不会再拿到已释放的牌（引擎报“Lambda capture … was freed”，主导 11-15 高负载复验遇到）。
		flight = _tween(card)
		flight.tween_method(
			func(t: float) -> void:
				card.position = from.lerp(lift, t).lerp(lift.lerp(target, t), t)
				card.size = size_from.lerp(size_to, t)
				card.rotation = sin(t * PI) * turn,
			0.0,
			1.0,
			0.28
		)
		flight.tween_callback(_land.bind(card, to_player, on_card))
		await get_tree().create_timer(0.07 / _speed).timeout
	# 用 is_running 判断：跳过加速（或帧慢）时最后一张的飞行补间在创建的那一帧就放完了，放完后的下一帧
	# is_valid 仍为真，再等 finished 就永远等不到，发牌挂死（服务器全量必现，实机 60 帧下点跳过同样会卡）。
	if flight != null and flight.is_running():
		await flight.finished
	busy = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 自己那几张落在托盘里的位置（理牌时手牌从这里翻开、滑到各自的位置）。
func landed() -> Array[Vector2]:
	return _landed


func _land(card: HdDuelDeckCard, to_player: bool, on_card: Callable) -> void:
	if to_player:
		_landed.append(card.position)
	else:
		card.hide()
	on_card.call(to_player)
