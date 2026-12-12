# 验收：无（A2 城市 09 定稿帧；主导 2026-11-12 定补）
# 港内舰船销毁选船表上方的船只预览卡：船图标、船名＋船型，下行炮门与耐久；随焦点行切换。
# 数据取 ShipSummary（宿主经 HdSubPanel.ship_summary 注入）。“船速”原型有，数据侧没有现成的档位，不写。
class_name HdShipCard
extends PanelContainer

const NAME: String = "HdShipCard"
## 1920 设计值：卡宽、图标、与表格的间距。
const WIDTH: float = 420.0
const ICON: float = 52.0
const GAP: float = 12.0

var _icon: TextureRect
var _head: Label
var _body: Label


static func of(ui: GameUi) -> HdShipCard:
	var card: HdShipCard = ui._root.get_node_or_null(NAME) as HdShipCard
	if card == null:
		card = HdShipCard.new()
		card.name = NAME
		ui._root.add_child(card)
		ui._panel.visibility_changed.connect(
			func() -> void:
				if not ui._panel.visible:
					card.hide()
		)
	return card


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon)
	var lines: VBoxContainer = VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override(&"separation", 0)
	row.add_child(lines)
	_head = Label.new()
	_body = Label.new()
	for label: Label in [_head, _body]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(label)
	hide()


## 显示 summary（ShipSummary.of 的结果），贴在 above 矩形上方、左缘对齐。
func show_ship(summary: Dictionary, labeler: Callable, art: ArtResolver, above: Rect2) -> void:
	if summary.is_empty():
		hide()
		return
	var k: float = UiScale.factor / 1.5
	add_theme_stylebox_override(&"panel", HdPaper.panel(art, k, Vector2(24, 14)))
	_icon.texture = UiSkinHd.icon(art, "info.ships")
	_icon.custom_minimum_size = Vector2.ONE * ICON * k
	(_icon.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", roundi(14 * k))
	ParchmentSkin.text(_head, ParchmentSkin.INK, TextFit.font_size(26, k), true)
	ParchmentSkin.text(_body, ParchmentSkin.MUTED, TextFit.font_size(22, k))
	_head.text = "%s　%s" % [str(summary.get("name", "")), str(summary.get("type", ""))]
	var cannons: String = str(labeler.call(TextRef.ui("shipyard.detail_cannons")))
	var count: int = summary.get("cannons", 0)
	var durability: int = summary.get("durability", 0)
	var limit: int = summary.get("max_durability", 0)
	var label: String = str(summary.get("durability_label", ""))
	_body.text = "%s %d　%s %d/%d" % [cannons, count, label, durability, limit]
	custom_minimum_size.x = WIDTH * k
	reset_size()
	position = Vector2(above.position.x, above.position.y - size.y - GAP * k)
	show()
