# 舰队档案、调配和海上随身物的共用纸面。内容用纸面内坐标，底条独立适配安全区。
class_name HdArchiveSheet
extends Control

const INK: Color = ParchmentSkin.INK
const MUTED: Color = ParchmentSkin.MUTED
var host: GameUi
var art: ArtResolver
var k: float
var origin: Vector2
var hints: HdKeyHints
var back: Button
var paper: Panel


func setup(ui: GameUi, extent: Vector2, title: String, actions: Dictionary = {}) -> void:
	host = ui
	art = HdMenuLayout.art
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	k = UiScale.factor / 1.5
	hints = HdKeyHints.new()
	hints.name = "ArchiveHints"
	hints.follows_input = true
	hints.steady = true
	hints.min_width = 0
	add_child(hints)
	hints.set_art(art)
	var close: String = word("hud.hint.close")
	var leave: String = word("common.back")
	var keyboard: Array = actions.get(&"keyboard", [["enter", "Enter", close]])
	var pad: Array = actions.get(&"controller", [["a", "A", close]])
	hints.show_hints(
		{
			&"mouse": [["mouse_right", word("preferences.hint.right_click"), leave]],
			&"keyboard": keyboard + [["esc", "Esc", leave]],
			&"controller": pad + [["b", "B", leave]]
		}
	)
	hints.fit(safe, k)
	var room: float = maxf(1.0, hints.position.y - safe.position.y)
	k = minf(k, minf(safe.size.x / (extent.x + 48), room / (extent.y + 80)))
	origin = (
		Vector2(
			safe.get_center().x - extent.x * k * 0.5,
			safe.position.y + (room - extent.y * k) * 0.5 + 16 * k
		)
		. round()
	)
	paper = Panel.new()
	paper.name = "Paper"
	paper.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(art, k))
	put(paper, Rect2(Vector2.ZERO, extent))
	var bar: PanelContainer = HdWidgets.title(self, art, title, k, 38)
	var width: float = maxf(440, bar.get_combined_minimum_size().x / k)
	put(bar, Rect2((extent.x - width) / 2, -26, width, 82))
	rule(60, extent.y - 122, extent.x - 120)
	back = button(leave, Rect2(extent.x - 238, extent.y - 98, 174, 64))
	back.name = "ArchiveBack"
	back.pressed.connect(host.cancel)


func word(key: String, args: Array = []) -> String:
	return host.label(TextRef.ui(key, args))


func put(node: Control, rect: Rect2) -> void:
	if node.get_parent() == null:
		add_child(node)
	node.position = (origin + rect.position * k).round()
	node.size = (rect.size * k).round()


func line(
	text: String,
	rect: Rect2,
	font_size: int = 30,
	bold: bool = false,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
	ink: Color = INK
) -> Label:
	var label: Label = HdWidgets.line(self, text, font_size, ink, k, bold)
	label.horizontal_alignment = align
	label.clip_text = true
	put(label, rect)
	TextFit.apply(label, TextFit.Mode.SHRINK)
	return label


func rule(x: float, y: float, w: float) -> void:
	put(HdWidgets.rule(self, art, k), Rect2(x, y, w, 4))


func button(text: String, rect: Rect2, primary: bool = false) -> Button:
	var result: Button = HdWidgets.button(
		self, art, text, &"primary" if primary else &"secondary", k, rect.size
	)
	result.focus_mode = Control.FOCUS_NONE
	put(result, rect)
	return result


func picture(texture: Texture2D, rect: Rect2, cover: bool = false) -> TextureRect:
	var image: TextureRect = TextureRect.new()
	image.texture = texture
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_COVERED
		if cover
		else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)
	image.clip_contents = true
	put(image, rect)
	return image


func resolved(key: StringName) -> Texture2D:
	if key.is_empty() or not FacilityView.indexed(art, key):
		return null
	return art.resolve(key, &"shared") as Texture2D


func badge(key: String, rect: Rect2) -> TextureRect:
	return picture(resolved(StringName("ui:hd2d." + key)), rect)


func portrait(person: Person, rect: Rect2) -> void:
	var face: Texture2D = DialogMedallion.face_for(
		art, PortraitIds.person(person, PortraitIds.nation(person, Callable()))
	)
	if face == null:
		badge("chart.compass_rose", rect)
		return
	var medal: DialogMedallion = DialogMedallion.new()
	medal.name = "Portrait"
	medal.set_art(art)
	medal.show_face(face)
	add_child(medal)
	var factor: float = rect.size.x * k / DialogMedallion.CANVAS.size.x
	medal.place(origin + rect.position * k - DialogMedallion.CANVAS.position * factor, factor)
