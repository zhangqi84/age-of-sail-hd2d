# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)


func test_preferences_avoid_real_combat_sidebar_and_status() -> void:
	var old: Vector2i = get_tree().root.size
	for viewport: Vector2i in [Vector2i(960, 640), Vector2i(1280, 800)]:
		for percent: int in [100, 150]:
			get_tree().root.size = viewport
			UiScale.configure(1.0, percent)
			var overlay: CombatOverlay = CombatOverlay.new()
			add_child(overlay)
			overlay.layout()
			var safe: Rect2 = DisplayLayout.safe_rect(Vector2(viewport))
			var regions: Array[Rect2] = [
				overlay.panel.get_global_rect(), overlay.status.get_global_rect()
			]
			var button_size: Vector2 = UiScale.size(132, 44)
			var point: Vector2 = PreferenceGear.preference_position(safe, button_size, regions)
			var button_rect: Rect2 = Rect2(point, button_size)
			assert_true(safe.encloses(button_rect))
			for region: Rect2 in regions:
				assert_false(button_rect.intersects(region))
			overlay.free()
	get_tree().root.size = old
