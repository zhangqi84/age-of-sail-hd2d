# 剧情立绘按人物摆（用户 12-09：酒馆里马修·路易的立绘画到大腿，整个人立在剧情框上沿之上，像站在框上；
# 要被对话框从腰部附近遮住，框是底部通栏，左右不露人）。立绘构图有到大腿、腰像、胸像三类，同一个方框摆时
# 人物胖瘦大小不一。用户 12-09 定的规则：头顶到画面上方的留白一致，人物宽度一致（不要求头一样大、眼同高）。
# 主导 12-09 核图：按上半身不透明像素量宽会把垂手、袖子、叉腰的肘算进去，到大腿的图被缩小、胸像被放大；
# 改按肩宽：shoulder_metrics.json（tools/art/portrait_shoulders.py 生成，127 张逐张核过）给每张图的肩左右沿，
# 缩放到屏幕上统一的 BODY_WIDTH，头顶贴给定的头顶线，肩中心对准站位中心。表里没有的图（内容包新增）退回
# 按上半身不透明像素量宽（BODY_BAND 以内按列累计取 5%～95%）。
# 图太短（缩放后图底够不着裁剪线）的以头顶为准放大到够着，宽度因此大于统一值（头顶在 HEAD_LINE 时 127 张里 6 张，最多 1.08 倍）。
class_name StoryStandFit
extends RefCounted

## 屏幕上的肩宽（视口高的比例）。12-09 普查 127 张剧情立绘的肩宽（图内像素）中位 170、九成以内 232；
## 1080 高下 270 像素（用户 12-09 看 340 档后定：人物缩小两成，取 270）；放大超过原图 2 倍的 14 张。
const BODY_WIDTH: float = 0.25
## 剧情立绘的头顶线：安全区上沿往下这么多（视口高的比例）。用户 12-09 看 v4（肩宽 270、头顶在 4%）：短图要
## 放大补足才够着框，89、39 号比别人大一圈；办法是头顶留空加大、人整体往下压。12-09 普查各档（1080、720 相同）：
## 4% 补足 34 张最多 1.49 倍，15% 补足 12 张最多 1.24 倍，20% 补足 7 张最多 1.13 倍，22% 补足 6 张最多 1.08 倍，
## 25% 补足 1 张；取 22%（补足降到个位数且不超 1.1 倍，马修腰带仍在框上沿稍上）。结局立绘的头顶线（遮幅＋可见区
## 15%，1080 下约 22.8%）已在同一位置，127 张都不必补足，不改。
const HEAD_LINE: float = 0.22
const SHOULDERS: String = "shared/portraits/shoulder_metrics.json"
## 量躯干宽的范围（表里没有的图）：图上沿往下这么多（图高的比例）。到大腿的图在此以内是头、肩、胸、腰，不含腿。
const BODY_BAND: float = 0.55
## 不透明阈值与按列累计时两端各舍去的比例。
const ALPHA_MIN: float = 0.16
const MASS_TRIM: float = 0.05
## 量宽时先把图缩到这么宽再逐像素数（512 图约 4 像素误差，省时）。
const PROBE: int = 128
## 立绘裁剪线：剧情框上沿往下这么多（视口高的比例），藏进框的上边框，不留缝（用户 12-09：框是底部通栏，
## 框上沿以下左右都不许露人）。
const CLIP_OVERLAP: float = 0.004

## 拍图夹具拍“改前”时关掉（回到按方框摆）；游戏里恒为真。
static var enabled: bool = true
## 贴图 → (最上一行不透明像素, 躯干左沿, 躯干右沿)，图内像素；同一张图只量一次。
static var _shapes: Dictionary[String, Vector3] = {}
static var _table: Dictionary = {}
static var _table_root: String = ""


## 立绘的肩左右沿（图内像素列）；表里没有返回零向量。
static func shoulders(art: ArtResolver, key: StringName) -> Vector2:
	if art == null or key.is_empty():
		return Vector2.ZERO
	if _table_root != art.art_directory:
		_table_root = art.art_directory
		# 测试夹具的美术目录可能没有这张表：空串不交给 JSON 解析（引擎会报错）。
		var text: String = PackFiles.read_text(art.art_directory.path_join(SHOULDERS))
		var raw: Variant = JSON.parse_string(text) if not text.is_empty() else null
		_table = raw if raw is Dictionary else {}
	var shared: String = art.art_directory.path_join("shared")
	var found: Variant = _table.get(art.asset_path(key, &"shared").trim_prefix(shared + "/"))
	var listed: Array = found if found is Array else []
	var edges: PackedFloat64Array = PackedFloat64Array(listed)
	if edges.size() < 2 or edges[1] <= edges[0]:
		return Vector2.ZERO
	return Vector2(edges[0], edges[1])


## 立绘框（屏幕像素）：center_x 为站位中心，width_px 为屏幕上的肩宽，top_line 为头顶线，
## bottom_min 为图底至少压到的线（剧情框上沿往下）；edges 为肩左右沿（shoulders），零向量时按上半身量宽。
## 没图、量不出时返回空矩形，调用方照方框摆。
static func fit(
	texture: Texture2D,
	center_x: float,
	width_px: float,
	top_line: float,
	bottom_min: float,
	edges: Vector2 = Vector2.ZERO
) -> Rect2:
	if not enabled or texture == null or width_px <= 0.0:
		return Rect2()
	var shape: Vector3 = measure(texture)
	if edges.y > edges.x:
		shape.y = edges.x
		shape.z = edges.y
	var body: float = shape.z - shape.y
	if body <= 0.0:
		return Rect2()
	var texture_size: Vector2 = Vector2(texture.get_size())
	var scale: float = width_px / body
	# 图短：以头顶为准放大到图底够着 bottom_min。
	var tall: float = texture_size.y - shape.x
	if tall > 0.0 and top_line + tall * scale < bottom_min:
		scale = (bottom_min - top_line) / tall
	var size: Vector2 = texture_size * scale
	var x: float = center_x - (shape.y + shape.z) * 0.5 * scale
	return Rect2(Vector2(x, top_line - shape.x * scale), size)


## 量一张图：x 为最上一行不透明像素，y、z 为躯干左右沿（都是图内像素）；读不出图为零。
static func measure(texture: Texture2D) -> Vector3:
	var cache: String = (
		texture.resource_path if not texture.resource_path.is_empty() else str(texture.get_rid())
	)
	if _shapes.has(cache):
		return _shapes[cache]
	var found: Vector3 = Vector3.ZERO
	var image: Image = texture.get_image()
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		var top: float = float(image.get_used_rect().position.y)
		var probe: Image = image.duplicate() as Image
		probe.resize(PROBE, PROBE, Image.INTERPOLATE_NEAREST)
		var rows: int = int(PROBE * BODY_BAND)
		var columns: PackedFloat64Array = PackedFloat64Array()
		columns.resize(PROBE)
		var total: float = 0.0
		for x: int in PROBE:
			var count: float = 0.0
			for y: int in rows:
				if probe.get_pixel(x, y).a >= ALPHA_MIN:
					count += 1.0
			columns[x] = count
			total += count
		if total > 0.0:
			var ratio: float = float(image.get_width()) / float(PROBE)
			var left: int = _quantile(columns, total * MASS_TRIM)
			var right: int = _quantile(columns, total * (1.0 - MASS_TRIM))
			found = Vector3(top, float(left) * ratio, float(right + 1) * ratio)
	_shapes[cache] = found
	return found


## 按列累计到 amount 的那一列。
static func _quantile(columns: PackedFloat64Array, amount: float) -> int:
	var sum: float = 0.0
	for x: int in columns.size():
		sum += columns[x]
		if sum >= amount:
			return x
	return columns.size() - 1
