# 验收：无（用户 12-09 看图：剧情立绘像站在对话框上，要头顶留白一致、人物等宽、从腰附近被框遮住；回归用例）
# 到大腿（36 号）、腰像（9 号、卡塔莉娜 1 号）与肩最宽的 88 号（大胡子胸像），在 1280×720 与 1920×1080 下按剧情单人位、
# 肩宽表（shoulder_metrics.json）摆：头顶都贴头顶线；前三张肩宽等于统一值（差一点够不着框的放大补足）；
# 88 号图短，以头顶为准放大到图底够着裁剪线；所有图底不高于裁剪线；表里 127 张剧情立绘都有肩宽。
extends GutTest

const MEMBERS: Array[int] = [36, 9, 1]
const SHORT: int = 88

var _art: ArtResolver


func before_all() -> void:
	_art = ArtResolver.new("res://data", "res://content/art")


func _place(member: int, viewport: Vector2) -> Dictionary:
	var key: StringName = StringName("original:portrait:%d" % member)
	var texture: Texture2D = _art.resolve(key, &"shared") as Texture2D
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var box: Rect2 = HdStoryBox.box_rect(viewport)
	var top: float = safe.position.y + viewport.y * StoryStandFit.HEAD_LINE
	var bottom: float = box.position.y + viewport.y * StoryStandFit.CLIP_OVERLAP
	var width: float = viewport.y * StoryStandFit.BODY_WIDTH
	var edges: Vector2 = StoryStandFit.shoulders(_art, key)
	var rect: Rect2 = StoryStandFit.fit(texture, viewport.x * 0.25, width, top, bottom, edges)
	var shape: Vector3 = StoryStandFit.measure(texture)
	shape.y = edges.x
	shape.z = edges.y
	var scale: float = rect.size.y / float(texture.get_height())
	return {
		"rect": rect,
		"top": top,
		"bottom": bottom,
		"width": width,
		"head": rect.position.y + shape.x * scale,
		"body": (shape.z - shape.y) * scale,
		"center": rect.position.x + (shape.y + shape.z) * 0.5 * scale,
	}


func test_same_head_room_and_body_width() -> void:
	for viewport: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		for member: int in MEMBERS + [SHORT]:
			var got: Dictionary = _place(member, viewport)
			var rect: Rect2 = got["rect"]
			var top: float = got["top"]
			var bottom: float = got["bottom"]
			var width: float = got["width"]
			var head: float = got["head"]
			var body: float = got["body"]
			var center: float = got["center"]
			var why: String = "%s 立绘 %d" % [viewport, member]
			assert_gt(rect.size.y, 0.0, why + "：按人物摆")
			assert_almost_eq(head, top, 0.5, why + "：头顶贴头顶线")
			assert_almost_eq(center, viewport.x * 0.25, 0.5, why + "：躯干居中")
			assert_gte(rect.end.y, bottom - 0.5, why + "：图底不高于裁剪线")
			if member == SHORT:
				assert_gt(body, width, why + "：图短，放大后比统一宽")
				assert_almost_eq(rect.end.y, bottom, 0.5, why + "：放大到图底正好够着")
			else:
				# 差一点够不着框的允许放大补足（只放大、不缩小）。
				assert_gte(body, width - 0.5, why + "：躯干宽不小于统一值")
				assert_true(
					absf(body - width) <= 0.5 or absf(rect.end.y - bottom) <= 0.5,
					why + "：躯干宽统一，或放大到图底正好够着"
				)


func test_placeholder_falls_back() -> void:
	StoryStandFit.enabled = false
	var texture: Texture2D = _art.resolve(&"original:portrait:36", &"shared") as Texture2D
	assert_eq(StoryStandFit.fit(texture, 100.0, 300.0, 40.0, 700.0), Rect2(), "关掉时照方框摆")
	StoryStandFit.enabled = true
	assert_eq(StoryStandFit.fit(null, 100.0, 300.0, 40.0, 700.0), Rect2(), "没图照方框摆")


func test_every_story_portrait_has_shoulders() -> void:
	var missing: Array[int] = []
	for member: int in 128:
		var key: StringName = StringName("original:portrait:%d" % member)
		if _art.resolve(key, &"shared") == null:
			continue
		var edges: Vector2 = StoryStandFit.shoulders(_art, key)
		if edges.y <= edges.x:
			missing.append(member)
	assert_eq(missing, [] as Array[int], "有图的剧情立绘都在肩宽表里")
