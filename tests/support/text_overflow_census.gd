# C3 文字溢出探针（主导 12-07 派单）：挂在 UiWalker 走查用例上，每个停顿点扫一遍 main 下可见的文字控件，
# 记下放不下的：单行文字比控件宽（被裁、加省略号或被缩字）、折行文字行数多于能显示的、富文本内容高于框
# 或出竖滚动条、文字控件被裁切祖先或窗口切掉一部分。每条按“界面脚本＋控件名＋类型”合并，留最大溢出量。
# 只量不改；走查本身的断言照旧。结果用 gut.p 打成 TOF| 开头的行，供汇总成表。
# 只看 Control 文字，_draw 自绘的字（顶栏、表格画笔等）量不到。
class_name TextOverflowCensus
extends RefCounted

const PREFIX: String = "TOF|"
## 小于这个像素差不记（取整误差）。
const SLACK: float = 1.0

var main: Node
var test: GutTest
var label: String = ""
var walker_where: Callable = Callable()
## 键 → {script, node, kind, px, text, menu, where, fit, count}
var found: Dictionary = {}
## 本次量取的命中（键 → 行）；停顿点量两次，两次都在的才并进 found，滤掉滑入、淡入等过渡帧。
var _round: Dictionary = {}
var _stops: int = 0
var _scanned: int = 0


## 摆窗口、按设置面板同一路径设界面倍率，挂到走查器的停顿点；返回探针。
static func attach(
	owner: GutTest, host: GameMain, window: Vector2i, percent: int
) -> TextOverflowCensus:
	var census: TextOverflowCensus = TextOverflowCensus.new()
	census.main = host
	census.test = owner
	owner.get_window().size = window
	for frame: int in 4:
		await owner.get_tree().process_frame
	var coordinator: GameUiCoordinator = host.presentation
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	store.save_settings(coordinator.preferences)
	coordinator.settings = store
	var values: Dictionary = coordinator.preferences.duplicate(true)
	values["ui_scale_percent"] = percent
	coordinator._save_preferences(values)
	for frame: int in 6:
		await owner.get_tree().process_frame
	var actual: Vector2 = owner.get_viewport().get_visible_rect().size
	census.label = "%dx%d@%d" % [int(actual.x), int(actual.y), percent]
	var scene: SceneTree = owner.get_tree()
	UiWalker.default_wait = func(walker: UiWalker) -> void:
		# 排版逐帧微调几帧后才稳定（UiWalker.SETTLE_LIMIT 同理）；等稳了再量。
		for step: int in 4:
			await scene.process_frame
		var first: Dictionary = census.scan(walker)
		for step: int in 12:
			await scene.process_frame
		var second: Dictionary = census.scan(walker)
		census.keep(first, second)
	return census


## 探针配置：未入库的 res://tests/support/text_overflow.cfg，一行一组“宽x高@倍率”。没有文件时返回空（探针用例记待定）。
## 它在 .gitignore 里，rgut 上传会跳过：跑之前 git add -f 暂存（不提交），跑完 git rm --cached。
static func configs() -> Array[Array]:
	var out: Array[Array] = []
	var path: String = "res://tests/support/text_overflow.cfg"
	if not FileAccess.file_exists(path):
		return out
	for line: String in FileAccess.get_file_as_string(path).split("\n", false):
		var text: String = line.strip_edges()
		if text.is_empty() or text.begins_with("#"):
			continue
		var size: String = text.get_slice("@", 0)
		out.append(
			[
				Vector2i(size.get_slice("x", 0).to_int(), size.get_slice("x", 1).to_int()),
				text.get_slice("@", 1).to_int()
			]
		)
	return out


## 量一遍，返回本次命中（键 → 行）。
func scan(walker: UiWalker) -> Dictionary:
	_round = {}
	if not is_instance_valid(main):
		return _round
	var view: Rect2 = main.get_viewport().get_visible_rect()
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CanvasItem and not (node as CanvasItem).visible:
			continue
		if node is CanvasLayer and not (node as CanvasLayer).visible:
			continue
		if node is Viewport and node != main:
			continue
		if node is Control:
			_check(node as Control, walker, view)
		for child: Node in node.get_children():
			stack.append(child)
	return _round


## 两次量取都在的命中才记（同一控件、同一类型），溢出量取两次中较小的。
func keep(first: Dictionary, second: Dictionary) -> void:
	_stops += 1
	for key: String in first:
		if not second.has(key):
			continue
		var a: Dictionary = first[key]
		var b: Dictionary = second[key]
		var pa: float = a["px"]
		var pb: float = b["px"]
		var row: Dictionary = b if pb <= pa else a
		var old: Dictionary = found.get(key, {})
		var seen: int = old.get("count", 0)
		var best: float = old.get("px", 0.0)
		var px: float = row["px"]
		if old.is_empty() or px > best:
			row["count"] = seen + 1
			found[key] = row
		else:
			old["count"] = seen + 1


func _check(control: Control, walker: UiWalker, view: Rect2) -> void:
	if control.modulate.a <= 0.01 or control.size.x <= 0.0 or control.size.y <= 0.0:
		return
	var text: String = ""
	if control is Label:
		text = (control as Label).text
	elif control is Button:
		text = (control as Button).text
	elif control is RichTextLabel:
		text = (control as RichTextLabel).get_parsed_text()
	if text.strip_edges().is_empty():
		return
	_scanned += 1
	if control is Label:
		_label(control as Label, walker)
	elif control is Button:
		_button(control as Button, walker)
	elif control is RichTextLabel:
		_rich(control as RichTextLabel, walker)
	_clipped(control, walker, view, text)


func _label(label: Label, walker: UiWalker) -> void:
	var font: Font = label.get_theme_font(&"font")
	var size: int = label.get_theme_font_size(&"font_size")
	if font == null:
		return
	if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		var room: float = label.size.x - _pad(label.get_theme_stylebox(&"normal"))
		var wanted: float = 0.0
		for line: String in label.text.split("\n"):
			wanted = maxf(wanted, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
		if wanted > room + SLACK:
			var how: String = (
				"省略"
				if label.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING
				else ("裁切" if label.clip_text else "超宽")
			)
			_record(label, "标签单行%s" % how, wanted - room, label.text, walker)
		var base: int = label.get_meta(&"text_fit_base_size", size)
		if base > size:
			_record(label, "标签缩字", float(base - size), label.text, walker)
	else:
		var lines: int = label.get_line_count()
		var shown: int = label.get_visible_line_count()
		if shown < lines:
			var line_height: float = (
				font.get_height(size) + label.get_theme_constant(&"line_spacing")
			)
			_record(
				label,
				"折行少显示 %d 行" % (lines - shown),
				(lines - shown) * line_height,
				label.text,
				walker
			)


func _button(button: Button, walker: UiWalker) -> void:
	if TextFit.button_overflows(button):
		var font: Font = button.get_theme_font(&"font")
		var size: int = button.get_theme_font_size(&"font_size")
		var room: float = button.size.x - _pad(button.get_theme_stylebox(&"normal"))
		var wanted: float = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var how: String = (
			"省略"
			if button.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING
			else ("裁切" if button.clip_text else "超宽")
		)
		_record(button, "按钮%s" % how, wanted - room, button.text, walker)


func _rich(rich: RichTextLabel, walker: UiWalker) -> void:
	var bar: VScrollBar = rich.get_v_scroll_bar()
	if rich.scroll_active and bar != null and bar.visible:
		_record(rich, "富文本竖滚动条", bar.max_value - bar.page, rich.get_parsed_text(), walker)
		return
	if rich.fit_content:
		return
	var content: float = rich.get_content_height()
	var room: float = rich.size.y - _pad(rich.get_theme_stylebox(&"normal"), true)
	if content > room + SLACK and not rich.scroll_active:
		_record(rich, "富文本高于框", content - room, rich.get_parsed_text(), walker)


## 文字控件被裁切祖先（clip_contents）或窗口切掉一部分（只露半截）；整个在外的算滚出可视区，不记。
func _clipped(control: Control, walker: UiWalker, view: Rect2, text: String) -> void:
	var rect: Rect2 = control.get_global_rect()
	var area: Rect2 = view
	var parent: Node = control.get_parent()
	var by: String = "窗口"
	while parent != null:
		if parent is Control and (parent as Control).clip_contents:
			area = area.intersection((parent as Control).get_global_rect())
			by = "裁切祖先"
			break
		parent = parent.get_parent()
	if not area.intersects(rect):
		return
	if area.grow(SLACK).encloses(rect):
		return
	var cut: Rect2 = rect.intersection(area)
	var lost: float = maxf(rect.size.x - cut.size.x, rect.size.y - cut.size.y)
	if lost > SLACK:
		_record(control, "被%s切掉一部分" % by, lost, text, walker)


static func _pad(style: StyleBox, vertical: bool = false) -> float:
	if style == null:
		return 0.0
	var minimum: Vector2 = style.get_minimum_size()
	return minimum.y if vertical else minimum.x


## 控件所属界面：最近一个挂了脚本的祖先（含自身）的脚本文件名。
static func owner_script(control: Node) -> String:
	var node: Node = control
	while node != null:
		var attached: Variant = node.get_script()
		if attached is Script:
			var script: Script = attached
			var path: String = script.resource_path
			if not path.is_empty():
				return path.get_file()
		node = node.get_parent()
	return "?"


## 自动起名（@Label@123）的控件按“父节点名/类型”归类，同一处每次重建不另算一条。
static func node_name(control: Control) -> String:
	var name: String = String(control.name)
	if not name.begins_with("@"):
		return name
	var parent: Node = control.get_parent()
	var up: String = String(parent.name) if parent != null else ""
	if up.begins_with("@") and parent != null and parent.get_parent() != null:
		up = String(parent.get_parent().name) + "/" + parent.get_class()
	return "%s/%s" % [up, control.get_class()]


func _record(control: Control, kind: String, px: float, text: String, walker: UiWalker) -> void:
	if px <= SLACK:
		return
	var script: String = owner_script(control)
	var node: String = node_name(control)
	var key: String = "%s|%s|%s" % [script, node, kind]
	var old: Dictionary = _round.get(key, {})
	var best: float = old.get("px", 0.0)
	if not old.is_empty() and px <= best:
		return
	_round[key] = {
		"script": script,
		"node": node,
		"kind": kind,
		"px": px,
		"size": control.size,
		"text": text.replace("\n", "⏎").left(40),
		"menu": String(walker.menu_id()) if walker != null else "",
		"where": walker.where if walker != null else "",
		"fit": control.has_meta(&"text_fit_mode"),
		"count": 0,
	}


func finish() -> void:
	UiWalker.default_wait = Callable()
	var name: String = test.gut.get_current_test_object().name
	var keys: Array = found.keys()
	keys.sort()
	for key: String in keys:
		var row: Dictionary = found[key]
		var size: Vector2 = row["size"]
		test.gut.p(
			(
				"%s%s|%s|%s|%s|%s|%.0f|%.0fx%.0f|%s|%s|%s|%s|%d"
				% [
					PREFIX,
					label,
					name,
					row["script"],
					row["node"],
					row["kind"],
					row["px"],
					size.x,
					size.y,
					"TextFit" if row["fit"] else "-",
					row["menu"],
					row["where"],
					row["text"],
					row["count"]
				]
			)
		)
	test.gut.p(
		(
			"%sSUMMARY|%s|%s|停顿 %d 次，量文字控件 %d 次，溢出 %d 条"
			% [PREFIX, label, name, _stops, _scanned, found.size()]
		)
	)
