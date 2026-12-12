# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)


func test_sea_button_fallback_never_keeps_stale_position() -> void:
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	overlay.set_info_available(true)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	overlay.info_button.position = Vector2(-1000, -1000)
	overlay.set_protected_rect(safe)
	assert_true(safe.encloses(overlay.info_button.get_global_rect()))
	assert_true(overlay.info_button.visible)
