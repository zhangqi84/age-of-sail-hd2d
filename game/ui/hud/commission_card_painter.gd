# 委托卡画法（B1 审计，甲“羊皮纸委托书”，用户 2026-11-03 定稿；规格 art_source/ui/hd2d/commission_card/README.md）：
# 撕边羊皮纸短笺（宋体），眉题、种类名、细线、最多三行内容、委托方徽记与名称、右下种类火漆；完成卡右上落“已完成”朱印。
# 排字比例取 commission_hd.LAYOUT（相对卡宽 W，火漆圆心 cy 相对卡高）。由 NoticeCards 排队显示。原版没有这个提示。
class_name CommissionCardPainter
extends NoticeCardPainter

## 1920 像素：投影偏移与模糊。
const SHADOW_OFFSET: Vector2 = Vector2(6, 10)
const SHADOW_BLUR: float = 14.0
const STAMP_DELAY: float = 0.15
const STAMP_DROP: float = 0.2
const STAMP_FROM: float = 1.4
const SHAKE: float = 2.0
const SHAKE_TIME: float = 0.12
const SHADOW_ALPHA: float = 0.6
## 切图尺寸（源像素）：卡 720×505，朱印导出 272、旋转前圆径 224。
const CARD_SOURCE: Vector2 = Vector2(720, 505)
const STAMP_SOURCE: float = 272.0
const STAMP_DIAMETER: float = 224.0
const INK: Color = Color("6e5034")
const REWARD: Color = Color("962818")
## 排字（相对卡宽）。
const PAD_X: float = 0.107
const EYEBROW: Vector2 = Vector2(0.107, 0.041)
const KIND: Vector2 = Vector2(0.2, 0.089)
const KIND_MIN: float = 0.06
const KIND_WIDTH: Vector2 = Vector2(0.76, 0.5)
const RULE_Y: float = 0.27
const RULE_RIGHT: float = 0.13
const ROW_Y: float = 0.337
const ROW_STEP: float = 0.078
const ROW_KEY: float = 0.046
const ROW_VALUE: float = 0.05
const ROW_MIN: float = 0.036
const ROW_RIGHT: Vector2 = Vector2(0.74, 0.6)
const CLIENT_BOTTOM: float = 0.107
const CLIENT_SIZE: float = 0.039
const CREST_RATIO: float = 1.5
const CREST_GAP: float = 0.015
const SEAL: Vector3 = Vector3(0.864, 0.838, 0.188)
const STAMP: Vector3 = Vector3(0.04, 0.03, 0.27)


func _init() -> void:
	width = 540.0
	aspect = CARD_SOURCE.y / CARD_SOURCE.x


## 只读委托卡（ConfirmCardSpec.LAYOUT_COMMISSION，情报“当前委托”与点目标条）：眉题“当前委托”，不落朱印。
static func from_spec(spec: ConfirmCardSpec, label: Callable) -> Dictionary:
	var rows: Array = []
	for row: Array in spec.commission_rows:
		var head: TextRef = row[0]
		var value: TextRef = row[1]
		var key: String = label.call(TextRef.ui("task.card.key", [head]))
		rows.append([key, label.call(value), head.id == &"ui:task.label.reward"])
	var mode: int = spec.commission_mode
	var client: TextRef = spec.commission_client
	return {
		"accepted": true,
		"mode": mode,
		"eyebrow": label.call(TextRef.ui("task.card.current")),
		"kind": label.call(spec.commission_kind),
		"rows": rows,
		"client":
		label.call(TextRef.ui("task.card.client_line", [client])) if client != null else "",
		"seal": "commission.seal.m%02d" % mode if mode <= 12 else "commission.seal.story",
		"crest":
		"commission.crest.%s" % ("guild" if mode <= CurrentTaskText.GUILD_MODES else "royal"),
	}


## 由 story.task_accepted / story.task_completed 的事件数据拼卡片内容（label 为 GameUi.label）。
## 完成事件在拒绝、放弃、逾期失败时也会发（docs/architecture/modules/story.md §6）：没拿到报酬就不出卡。
## 完成卡读事件带的交差前快照，交差后任务变量已清。
static func content(
	ctx: FlowContext, label: Callable, accepted: bool, data: Dictionary
) -> Dictionary:
	var phase: int = data.get("task", 0)
	var mode: int = phase & 255
	var reward: int = data.get("reward", 0)
	if mode == 0 or (not accepted and reward <= 0):
		return {}
	var task: Dictionary = TaskRules.current(ctx.state)
	if not accepted:
		task = data.get("snapshot", {})
		if task.is_empty():
			task = {"mode": mode, "section": 0}
	var rows: Array = []
	for row: Array in CurrentTaskText.card_rows(ctx, task, -1 if accepted else reward):
		var head: TextRef = row[0]
		var value: TextRef = row[1]
		var key: String = label.call(TextRef.ui("task.card.key", [head]))
		var text: String = label.call(value)
		rows.append([key, text, head.id == &"ui:task.label.reward"])
	var port: int = data.get("port", -1)
	var eyebrow: String = label.call(
		TextRef.ui("task.card.%s" % ("accepted" if accepted else "completed"))
	)
	var kind: String = label.call(CurrentTaskText.kind(mode))
	var client: TextRef = CurrentTaskText.client(ctx, mode, port)
	var client_text: String = label.call(TextRef.ui("task.card.client_line", [client]))
	var guild: bool = mode <= CurrentTaskText.GUILD_MODES
	return {
		"accepted": accepted,
		"mode": mode,
		"eyebrow": eyebrow,
		"kind": kind,
		"rows": rows,
		"client": client_text,
		"seal": "commission.seal.m%02d" % mode if mode <= 12 else "commission.seal.story",
		"crest": "commission.crest.%s" % ("guild" if guild else "royal"),
		"painter": CommissionCardPainter.new(),
	}


## 委托卡停 4 秒（委托卡规格“交互”）。
func hold_seconds(_content: Dictionary) -> float:
	return 4.0


## 完成卡：停稳后 0.15 秒落朱印（0.2 秒从 1.4 倍缩到 1 倍），落定时卡片轻震。
func settle_seconds(content: Dictionary) -> float:
	return 0.0 if content.get("accepted", true) else STAMP_DELAY + STAMP_DROP + SHAKE_TIME


func paint(card: Control, showing: Dictionary, art: ArtResolver, settle: float) -> void:
	var t: float = settle * settle_seconds(showing)
	var stamp_scale: float = lerpf(
		STAMP_FROM, 1.0, clampf((t - STAMP_DELAY) / STAMP_DROP, 0.0, 1.0)
	)
	var quake: float = clampf((t - STAMP_DELAY - STAMP_DROP) / SHAKE_TIME, 0.0, 1.0)
	var w: float = card.size.x
	var h: float = card.size.y
	var k: float = UiScale.factor / 1.5
	var shake: Vector2 = Vector2(0, -SHAKE * k * sin(quake * PI))
	var paper: Texture2D = UiSkinHd.texture(art, "commission.card")
	var area: Rect2 = Rect2(shake, card.size)
	if paper != null:
		shadow(card, paper, area, SHADOW_OFFSET * k, SHADOW_BLUR * k, SHADOW_ALPHA)
		card.draw_texture_rect(paper, area, false)
	var done: bool = not showing.get("accepted", true)
	# 羊皮纸卡片用宋体（用户 2026-11-03）：种类名用粗体，其余用中等字重。
	var font: Font = UiSkinHd.serif()
	var heading: Font = UiSkinHd.serif(true)
	var left: float = w * PAD_X
	var eyebrow: String = showing.get("eyebrow", "")
	var kind: String = showing.get("kind", "")
	text(card, font, eyebrow, Vector2(left, w * EYEBROW.x) + shake, w * EYEBROW.y, INK)
	var kind_room: float = w * (KIND_WIDTH.y if done else KIND_WIDTH.x)
	var kind_size: float = fit(heading, kind, w * KIND.y, w * KIND_MIN, kind_room)
	text(card, heading, kind, Vector2(left, w * KIND.x) + shake, kind_size, DARK)
	var rule: Rect2 = Rect2(
		Vector2(left, roundf(w * RULE_Y)) + shake, Vector2(w * (1.0 - RULE_RIGHT) - left, 1)
	)
	card.draw_rect(rule, INK)
	var rows: Array = showing.get("rows", [])
	for index: int in rows.size():
		var row: Array = rows[index]
		var y: float = w * (ROW_Y + ROW_STEP * index)
		var key: String = row[0]
		var key_px: int = int(w * ROW_KEY)
		var key_width: float = font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, key_px).x
		text(card, font, key, Vector2(left, y) + shake, w * ROW_KEY, INK)
		var room: float = w * (ROW_RIGHT.y if done else ROW_RIGHT.x) - left - key_width
		var value: String = row[1]
		var size: float = fit(font, value, w * ROW_VALUE, w * ROW_MIN, room)
		var color: Color = REWARD if row.size() > 2 and row[2] else DARK
		text(card, font, value, Vector2(left + key_width, y) + shake, size, color)
	_client(card, showing, art, font, Vector2(w, h), left, shake)
	var seal_key: String = showing.get("seal", "commission.seal.story")
	var seal: Texture2D = UiSkinHd.texture(art, seal_key)
	if seal != null:
		var d: float = w * SEAL.z
		var center: Vector2 = Vector2(w * SEAL.x, h * SEAL.y) + shake
		card.draw_texture_rect(seal, Rect2(center - Vector2.ONE * d * 0.5, Vector2.ONE * d), false)
	if done:
		_stamp(card, art, w, shake, stamp_scale)


func _client(
	card: Control,
	showing: Dictionary,
	art: ArtResolver,
	font: Font,
	area: Vector2,
	left: float,
	shake: Vector2
) -> void:
	var w: float = area.x
	var h: float = area.y
	var size: float = w * CLIENT_SIZE
	var middle: float = h - w * CLIENT_BOTTOM
	var x: float = left
	var client: String = showing.get("client", "")
	if client.is_empty():
		# 只读委托卡里商会委托不知道是哪个港接的，委托方整行（含徽记）不画。
		return
	var crest_key: String = showing.get("crest", "commission.crest.guild")
	var crest: Texture2D = UiSkinHd.texture(art, crest_key)
	if crest != null:
		var side: float = size * CREST_RATIO
		var corner: Vector2 = Vector2(x, middle - side * 0.5) + shake
		card.draw_texture_rect(crest, Rect2(corner, Vector2.ONE * side), false)
		x += side + w * CREST_GAP
	text(card, font, client, Vector2(x, middle) + shake, size, INK)


## “已完成”朱印：右上对齐（离右 0.04、离上 0.03），落下时从 STAMP_FROM 倍缩到 1 倍。
func _stamp(card: Control, art: ArtResolver, w: float, shake: Vector2, stamp_scale: float) -> void:
	var stamp: Texture2D = UiSkinHd.texture(art, "commission.stamp.done")
	if stamp == null:
		return
	var side: float = w * STAMP.z * STAMP_SOURCE / STAMP_DIAMETER
	var center: Vector2 = Vector2(w * (1.0 - STAMP.x) - side * 0.5, w * STAMP.y + side * 0.5)
	var scaled: float = side * stamp_scale
	var alpha: float = clampf(1.0 - (stamp_scale - 1.0) / (STAMP_FROM - 1.0), 0.0, 1.0)
	var rect: Rect2 = Rect2(center - Vector2.ONE * scaled * 0.5 + shake, Vector2.ONE * scaled)
	card.draw_texture_rect(stamp, rect, false, Color(1, 1, 1, alpha))
