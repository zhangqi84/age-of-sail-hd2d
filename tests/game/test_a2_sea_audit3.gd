# 需求：REQ-M13-PRESENT   验收：无（A2 海上对账第三批：帧 08 快捷环按定稿缩小并让开旗舰与港口、帧 16 直角细框）
extends GutTest

const SAFE: Rect2 = Rect2(0, 0, 1920, 1080)
const ENTRIES: Array = [["侦察", ""], ["交涉", "距离太远"], ["战斗", "夜间无法开战"]]


func test_tags_do_not_overlap_each_other() -> void:
	var ring: HdQuickRing = _ring(Vector2(800, 230), [])
	var boxes: Array[Rect2] = _boxes(ring)
	assert_eq(boxes.size(), 8, "三钮、三名签、两张原因签")
	for a: int in boxes.size():
		for b: int in range(a + 1, boxes.size()):
			assert_false(boxes[a].intersects(boxes[b]), "%s 与 %s" % [boxes[a], boxes[b]])


func test_font_and_ink_follow_final_frame() -> void:
	var ring: HdQuickRing = _ring(Vector2(800, 230), [])
	var labels: Array[Node] = ring.find_children("*", "Label", true, false)
	for node: Node in labels:
		var label: Label = node as Label
		assert_eq(label.get_theme_font_size(&"font_size"), HdQuickRing.TAG_FONT)
		var reason: bool = label.text in ["距离太远", "夜间无法开战"]
		var ink: Color = HdQuickRing.REASON_INK if reason else ParchmentSkin.INK
		assert_eq(label.get_theme_color(&"font_color"), ink, label.text)


func test_ring_avoids_flagship_and_port() -> void:
	var flagship: Rect2 = Rect2(930, 440, 60, 130)
	var port: Rect2 = Rect2(985, 300, 130, 150)
	var target: Rect2 = Rect2(770, 140, 60, 180)
	var blocks: Array[Rect2] = [flagship, port, target]
	var ring: HdQuickRing = _ring(Vector2(800, 230), blocks)
	for box: Rect2 in _boxes(ring):
		for block: Rect2 in blocks:
			assert_false(box.intersects(block), "%s 压住 %s" % [box, block])


func test_ring_stays_inside_screen() -> void:
	for anchor: Vector2 in [Vector2(10, 10), Vector2(1910, 1070), Vector2(1900, 20)]:
		for box: Rect2 in _boxes(_ring(anchor, [])):
			assert_true(SAFE.grow(1.0).encloses(box), "%s %s" % [anchor, box])


func _ring(anchor: Vector2, blocks: Array[Rect2]) -> HdQuickRing:
	var ring: HdQuickRing = HdQuickRing.new()
	add_child_autofree(ring)
	ring.open(7, anchor, ENTRIES, ArtResolver.new(), 1.0, SAFE, blocks)
	return ring


func _boxes(ring: HdQuickRing) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for button: TextureButton in ring.buttons:
		result.append(Rect2(button.position, button.size))
		for child: Node in button.get_children():
			if child.name == &"Icon":
				continue
			var holder: Control = child as Control
			var tag: Control = holder.get_child(0) as Control
			result.append(Rect2(button.position + holder.position, tag.get_combined_minimum_size()))
	return result


func test_night_hours_tag_stays_clear_of_negotiate_at_small_scale() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	var night: String = text.plain(TextRef.ui("sea.quick.night"))
	for k: float in [1.0, 2.0 / 3.0]:
		var ring: HdQuickRing = HdQuickRing.new()
		add_child_autofree(ring)
		var entries: Array = [["侦察", ""], ["交涉", "距离太远"], ["战斗", night]]
		var safe: Rect2 = Rect2(Vector2.ZERO, SAFE.size * k)
		ring.open(7, safe.end, entries, ArtResolver.new(), k, safe)
		var boxes: Array[Rect2] = _boxes(ring)
		var hours: Rect2 = boxes.pop_back()
		assert_true(safe.grow(1.0).encloses(hours))
		for box: Rect2 in boxes:
			assert_false(box.intersects(hours), "%s 与 %s" % [box, hours])
