# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest


func test_detached_selected_label_parent_rejects_scroll_hit() -> void:
	for picker: bool in [false, true]:
		var panel: ListPanel = ItemPicker.new() if picker else ListPanel.new()
		panel.selected_text = Label.new()
		assert_false(panel._scroll_contains(Vector2.ZERO))
		panel.selected_text.free()
		assert_false(panel._scroll_contains(Vector2.ZERO))
		panel.free()


func test_freed_item_details_rejects_scroll_hit() -> void:
	var panel: ItemPicker = ItemPicker.new()
	panel._details = ScrollContainer.new()
	panel._details.size = Vector2(100, 100)
	assert_false(panel._scroll_contains(Vector2(20, 20)))
	panel._details.free()
	assert_false(panel._scroll_contains(Vector2.ZERO))
	panel.free()
