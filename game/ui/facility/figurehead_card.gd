# A3 船-13 船首像详情卡（定稿帧 25）：上方船首像图，下面名字（深墨粗体），细线下“价格　×× 金币”。
# 图键 modern:figurehead:<序号>（0 海兽……9 女神，原版顺序；460×280 透明底写实木雕，用户 11-21 定），
# 文件 shared/figureheads/<序号>.png。图位 1:1，不拉伸；没入库时不画图，退回只有名字与价格的文字卡。
# 数据全取名单行的只读字段（RemodelFlow 写入，键见 PickListSpec.rows 说明），不读规则状态。
class_name FigureheadCard
extends RefCounted

const DETAIL: StringName = &"figurehead"
## 图位（1920 档原尺寸，与美术出图一致）。
const PICTURE: Vector2 = Vector2(460, 280)

## 测试与截图夹具用：序号 → 贴图，优先于美术索引。
static var overrides: Dictionary[int, Texture2D] = {}


## 第 index 件船首像（0 起）的图；没有返回 null。
static func picture(art: ArtResolver, index: int) -> Texture2D:
	if index < 0:
		return null
	var texture: Texture2D = overrides.get(index, null)
	if texture != null or art == null:
		return texture
	var key: StringName = StringName("modern:figurehead:%d" % index)
	if FacilityView.indexed(art, key):
		return art.resolve(key, &"shared") as Texture2D
	return null


static func fill(card: HdPickCard, option: MenuOption, ui: GameUi) -> void:
	var list: HdPickList = A3Screens.of(ui).pick_list
	var spec: PickListSpec = list.spec()
	if spec == null:
		return
	var row: Dictionary = spec.row(spec.options.find(option))
	var index: int = row.get("figurehead", -1)
	var shown: Texture2D = picture(card.art, index)
	if shown != null:
		card.heading("", shown, &"picture")
		var rect: TextureRect = card.find_child("Picture", true, false) as TextureRect
		if rect != null:
			rect.custom_minimum_size = PICTURE * card.k
	var name: Label = HdWidgets.line(
		card.body, ui.label(option.label), 36, ParchmentSkin.INK, card.k, true
	)
	name.name = "Title"
	TextFit.apply(name, TextFit.Mode.SHRINK)
	HdWidgets.rule(card.body, card.art, card.k)
	var line: HBoxContainer = HBoxContainer.new()
	line.name = "Total"
	var caption: Label = HdWidgets.line(
		line, ui.label(TextRef.ui("shipyard.detail_price")), 28, ParchmentSkin.MUTED, card.k
	)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value: Label = HdWidgets.line(
		line,
		ui.label(TextRef.ui("trade.coins", [row.get("price", 0)])),
		36,
		ParchmentSkin.INK,
		card.k,
		true
	)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	card.body.add_child(line)
