# 验收：无（A4 结-04／授爵对白：主导 11-15 核对终版时发现立绘头顶被上遮幅切掉）
# 结局里会出现的全部立绘（主角 0–5、配角与君主 6–20，含戴冠、戴帽、身高不同的），在 1280×720 与
# 1920×1080 下：不透明像素顶边不高于“上遮幅＋可见区 15% 留白”；下沿压在对白框上沿以下、框底以上（截断边
# 藏进不透明框，框上沿以下由 StandClip 裁掉）；左右两侧立绘看得见的部分都在画面内。
extends GutTest

const IMAGES: int = 21

var _art: ArtResolver


func before_all() -> void:
	_art = ArtResolver.new("res://data", "res://content/art")


func _box(viewport: Vector2) -> Rect2:
	# 与 EndingView._story_rect 同一算法：结-04 定稿帧位置按画面高度等比、横向居中。
	var unit: float = viewport.y / 1080.0
	var design: Rect2 = EndingView.STORY_BOX
	var width: float = minf(design.size.x * unit, viewport.x - 2.0 * design.position.x * unit)
	return Rect2((viewport.x - width) * 0.5, design.position.y * unit, width, design.size.y * unit)


func _opaque(picture: TextureRect) -> Rect2:
	# 立绘图与立绘框同为正方形（KEEP_ASPECT_CENTERED 正好铺满），按比例换到屏幕像素。
	var image: Image = picture.texture.get_image()
	if image.is_compressed():
		image.decompress()
	var used: Rect2i = image.get_used_rect()
	var ratio: Vector2 = picture.size / Vector2(image.get_size())
	return Rect2(picture.position + Vector2(used.position) * ratio, Vector2(used.size) * ratio)


func test_all_ending_stands_keep_head_below_letterbox() -> void:
	var root: Control = Control.new()
	add_child_autofree(root)
	var stands: EndingStands = EndingStands.new()
	stands.build(root)
	var fade: Callable = func(target: Object, property: String, value: Variant, _s: float) -> void:
		target.set_indexed(NodePath(property), value)
	var text: Callable = func(ref: TextRef) -> String: return String(ref.id)
	var checked: int = 0
	for viewport: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		var box: Rect2 = _box(viewport)
		var limit: float = EndingStands.head_line(viewport)
		stands.place(viewport, box)
		for image: int in IMAGES:
			if _art.asset_path(EndingCutscenePlan.portrait_art(image), &"shared").is_empty():
				continue
			for side: StringName in [EndingCutscenePlan.SIDE_LEFT, EndingCutscenePlan.SIDE_RIGHT]:
				stands.set_image(side, image, _art, text, fade)
				var picture: TextureRect = stands.pictures[side]
				var why: String = "%s 图号 %d %s" % [viewport, image, side]
				assert_false(stands.labels[side].visible, "%s：立绘已入库，不是占位" % why)
				# 用户 12-09：按人物摆后立绘裁在对白框上沿（StandClip），只核画面上看得见的部分。
				var shown: Rect2 = Rect2(
					Vector2.ZERO,
					Vector2(viewport.x, box.position.y + viewport.y * StoryStandFit.CLIP_OVERLAP)
				)
				var opaque: Rect2 = _opaque(picture).intersection(shown)
				assert_gte(
					opaque.position.y,
					limit - 0.5,
					"%s：头顶 %.0f 不高于 %.0f" % [why, opaque.position.y, limit]
				)
				assert_gt(opaque.end.y, box.position.y, "%s：下沿压进对白框" % why)
				assert_lte(opaque.end.y, box.end.y + 0.5, "%s：下沿不出框底" % why)
				assert_true(
					Rect2(Vector2.ZERO, viewport).grow(0.5).encloses(
						Rect2(picture.position, picture.size).intersection(shown)
					),
					"%s：立绘在画面内" % why
				)
				checked += 1
	assert_eq(checked, IMAGES * 2 * 2, "21 张立绘 × 左右 × 两档都核对到")
