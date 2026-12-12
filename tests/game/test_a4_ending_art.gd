# 验收：无（A4 结局插画放进上下遮幅之间：用户 11-15 指出遮幅切掉人物的头，改为 8:3 宽幅图优先、焦点区兜底取景）
# 取景：等比铺满插画区，焦点区完整落在可见区；有 _83 宽幅版时用宽幅版，没有时用原图并读清单里的 focus。
extends GutTest

## 1920×1080 去掉上下各 120 的遮幅：可见区 16:7。
const BAND: Vector2 = Vector2(1920, 840)
const PICTURE: Vector2 = Vector2(1920, 1080)

var _root: String = ""


func before_each() -> void:
	_root = "user://a4_ending_art_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_root.path_join("shared/endings"))


func after_each() -> void:
	for relative: String in [
		"shared/endings/x.png",
		"shared/endings/x_83.png",
		"shared/endings/manifest.json",
		"shared/index.json"
	]:
		DirAccess.remove_absolute(_root.path_join(relative))


func _covers(rect: Rect2, band: Vector2) -> bool:
	return rect.encloses(Rect2(Vector2.ZERO, band))


## 16:9 图放进 1280×720 遮幅后的 8:3 区：默认焦点区（上部 40%）完整可见，不再居中裁掉头顶。
func test_default_focus_keeps_top_of_picture() -> void:
	var rect: Rect2 = EndingArt.frame(PICTURE, BAND, EndingArt.DEFAULT_FOCUS)
	assert_true(_covers(rect, BAND), "铺满插画区 %s" % rect)
	assert_eq(rect.position.y, 0.0, "上沿对齐：头顶不被切")
	var focus: Rect2 = Rect2(
		rect.position + EndingArt.DEFAULT_FOCUS.position * rect.size,
		EndingArt.DEFAULT_FOCUS.size * rect.size
	)
	assert_true(Rect2(Vector2.ZERO, BAND).grow(0.5).encloses(focus), "焦点区在可见区内")


## 清单登记了焦点区：焦点区居中落在可见区，铺满不露边。
func test_registered_focus_is_centered_and_inside() -> void:
	var area: Rect2 = Rect2(0.2, 0.45, 0.3, 0.3)
	var rect: Rect2 = EndingArt.frame(PICTURE, BAND, area)
	assert_true(_covers(rect, BAND))
	var focus: Rect2 = Rect2(rect.position + area.position * rect.size, area.size * rect.size)
	assert_true(Rect2(Vector2.ZERO, BAND).grow(0.5).encloses(focus), "焦点区 %s 在可见区内" % focus)
	assert_almost_eq(focus.get_center().y, BAND.y * 0.5, 1.0, "纵向居中")


## 焦点区比可见区还高：贴焦点区上沿（先保头顶），仍铺满。
func test_tall_focus_keeps_its_top() -> void:
	var area: Rect2 = Rect2(0.0, 0.1, 1.0, 0.85)
	var rect: Rect2 = EndingArt.frame(PICTURE, BAND, area)
	assert_true(_covers(rect, BAND))
	assert_almost_eq(rect.position.y, -0.1 * rect.size.y, 1.0, "焦点区上沿贴可见区上沿")


## 8:3 宽幅图按可见区高铺满，横向居中，左右各裁约 7%（用户 11-15 定 16:7 可见区）。
func test_wide_picture_fills_height_and_centers() -> void:
	var rect: Rect2 = EndingArt.frame(Vector2(3840, 1440), BAND, Rect2(0, 0, 1, 1))
	assert_eq(rect.size.y, BAND.y, "按高铺满")
	assert_almost_eq(rect.position.x, -(rect.size.x - BAND.x) * 0.5, 1.0, "横向居中")
	assert_almost_eq(-rect.position.x / rect.size.x, 0.071, 0.005, "左右各裁约 7%")
	var small: Rect2 = EndingArt.frame(Vector2(3840, 1440), Vector2(1280, 560), Rect2(0, 0, 1, 1))
	assert_eq(small.size.y, 560.0, "1280×720 档同样按高铺满")
	var nudged: Rect2 = EndingArt.frame(Vector2(3840, 1440), BAND, Rect2(0.0, 0.0, 0.5, 1.0))
	assert_eq(nudged.position.x, 0.0, "登记偏左的 focus 时向左取景，不裁左侧人物")
	var wider: Rect2 = EndingArt.frame(PICTURE, Vector2(1920, 1080), EndingArt.DEFAULT_FOCUS)
	assert_eq(wider, Rect2(Vector2.ZERO, Vector2(1920, 1080)), "不加遮幅时 16:9 整张")


## 有 _83 宽幅版就用宽幅版（焦点取整张）；没有时用原图，焦点区读清单 focus。
func test_scene_prefers_wide_variant_then_manifest_focus() -> void:
	_png("shared/endings/x.png", Vector2i(32, 18))
	_write(
		"shared/endings/manifest.json",
		JSON.stringify({"assets": {"x": {"file": "x.png", "focus": [0.1, 0.2, 0.3, 0.4]}}})
	)
	_write("shared/index.json", JSON.stringify({"assets": {"ending:x": "endings/x.png"}}))
	var picture: TextureRect = TextureRect.new()
	add_child_autofree(picture)
	var art: ArtResolver = ArtResolver.new("res://data", _root)
	var texture: Texture2D = EndingArt.scene(art, &"ending:x", picture)
	assert_not_null(texture)
	assert_eq(texture.get_size(), Vector2(32, 18), "没有宽幅版用原图")
	var area: Rect2 = picture.get_meta(&"focus")
	assert_true(area.is_equal_approx(Rect2(0.1, 0.2, 0.3, 0.4)), "焦点区读清单 %s" % area)
	_png("shared/endings/x_83.png", Vector2i(32, 12))
	_write(
		"shared/index.json",
		JSON.stringify({"assets": {"ending:x": "endings/x.png", "ending:x_83": "endings/x_83.png"}})
	)
	art = ArtResolver.new("res://data", _root)
	texture = EndingArt.scene(art, &"ending:x", picture)
	assert_eq(texture.get_size(), Vector2(32, 12), "有宽幅版用宽幅版")
	var wide: Rect2 = picture.get_meta(&"focus")
	assert_eq(wide, Rect2(0, 0, 1, 1))
	var unlisted: TextureRect = TextureRect.new()
	add_child_autofree(unlisted)
	EndingArt.scene(art, &"ending:missing", unlisted)
	var fallback: Rect2 = unlisted.get_meta(&"focus")
	assert_eq(fallback, EndingArt.DEFAULT_FOCUS, "没登记取上部 40%")


func _png(relative: String, size: Vector2i) -> void:
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.4, 0.5, 0.6))
	image.save_png(_root.path_join(relative))


func _write(relative: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(_root.path_join(relative), FileAccess.WRITE)
	file.store_string(text)
	file.close()
