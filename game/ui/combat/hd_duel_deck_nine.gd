# 九宫拉伸的切图底，边距随界面缩放（StyleBoxTexture 的边距按贴图像素原样画，切图是 2560 尺度，
# 720 档会显得边框过粗，所以自己按 scale 画九块）。content_margin 由调用方按设计尺寸另设。
class_name HdDuelDeckNine
extends StyleBox

var texture: Texture2D
## 左、上、右、下（切图像素）。
var margins: Array = [0, 0, 0, 0]
## 切图像素 → 屏幕像素。
var scale: float = 1.0
var modulate: Color = Color.WHITE
## 水平翻转（右边那块名牌镜像使用）。
var flip_h: bool = false
## 中间一段不拉宽（切图像素宽，居中）：起手标签底边正中的尖角。
var pin_center: float = 0.0
## 尖角那段落在宽度的哪里（0 左缘 … 1 右缘，默认正中）；提示牌挪开时尖角跟着对手头（第二批 8）。
var pin_at: float = 0.5
## 上边里一段横带（切图像素的上下沿，落在 margins[1] 之内）纵向拉到 band_height 屏幕像素；
## band_height 不大于 0 时不拉。说明卡的深色标题条靠它加高到放得下牌名，角上铜钉不变形。
var band_from: float = 0.0
var band_to: float = 0.0
var band_height: float = 0.0


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if texture == null:
		return
	var source: Vector2 = texture.get_size()
	var left: float = margins[0]
	var top: float = margins[1]
	var right: float = margins[2]
	var bottom: float = margins[3]
	# 目标边宽按缩放；矩形太小时按比例压缩，不让两边重叠。
	var dl: float = left * scale
	var dr: float = right * scale
	var dt: float = top * scale
	var db: float = bottom * scale
	var squeeze_x: float = minf(1.0, rect.size.x / maxf(dl + dr, 0.001))
	var squeeze_y: float = minf(1.0, rect.size.y / maxf(dt + db, 0.001))
	dl *= squeeze_x
	dr *= squeeze_x
	dt *= squeeze_y
	db *= squeeze_y
	# 源区域按原图边距（翻转只换目标两边的宽）。
	var sx: Array[float] = [0.0, margins[0], source.x - margins[2], source.x]
	var sy: Array[float] = [0.0, top, source.y - bottom, source.y]
	var dx: Array[float] = [rect.position.x, rect.position.x + dl, rect.end.x - dr, rect.end.x]
	var dy: Array[float] = [rect.position.y, rect.position.y + dt, rect.end.y - db, rect.end.y]
	if band_height > 0.0 and band_from < band_to and band_to <= top:
		# 上边拆成 原样｜拉高的横带｜原样 三段；横带多出来的高度从中间一行里扣。
		var unit: float = dt / top
		var y0: float = rect.position.y + band_from * unit
		var y1: float = y0 + band_height
		var y2: float = y1 + (top - band_to) * unit
		sy = [0.0, band_from, band_to, top, source.y - bottom, source.y]
		dy = [rect.position.y, y0, y1, y2, maxf(y2, rect.end.y - db), rect.end.y]
	var pin: float = minf(pin_center * scale, dx[2] - dx[1])
	if pin > 0.0:
		# 中间一列拆成 拉伸｜原宽｜拉伸 三段。
		var mid: float = source.x * 0.5
		sx = [sx[0], sx[1], mid - pin_center * 0.5, mid + pin_center * 0.5, sx[2], sx[3]]
		var center: float = clampf(
			rect.position.x + rect.size.x * pin_at, dx[1] + pin * 0.5, dx[2] - pin * 0.5
		)
		dx = [dx[0], dx[1], center - pin * 0.5, center + pin * 0.5, dx[2], dx[3]]
	var columns: int = sx.size() - 1
	var rid: RID = texture.get_rid()
	if flip_h:
		# 镜像：绕矩形竖直中线翻转整块再按原样画。
		var mirror: Transform2D = Transform2D(
			Vector2(-1, 0), Vector2(0, 1), Vector2(rect.position.x * 2 + rect.size.x, 0)
		)
		RenderingServer.canvas_item_add_set_transform(to_canvas_item, mirror)
	for row: int in sy.size() - 1:
		for column: int in columns:
			var target: Rect2 = Rect2(
				dx[column], dy[row], dx[column + 1] - dx[column], dy[row + 1] - dy[row]
			)
			if target.size.x <= 0.0 or target.size.y <= 0.0:
				continue
			var pick: int = column
			var region: Rect2 = Rect2(
				sx[pick], sy[row], sx[pick + 1] - sx[pick], sy[row + 1] - sy[row]
			)
			if region.size.x <= 0.0 or region.size.y <= 0.0:
				continue
			RenderingServer.canvas_item_add_texture_rect_region(
				to_canvas_item, target, rid, region, modulate
			)
	if flip_h:
		RenderingServer.canvas_item_add_set_transform(to_canvas_item, Transform2D.IDENTITY)
