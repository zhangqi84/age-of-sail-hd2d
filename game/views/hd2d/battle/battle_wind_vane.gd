# hd2d-battle.md §2、§4.1（COMBAT-7）：海战画面一角的风向标。用户 11-16 选 D：与海上舰栏共用已定稿的罗盘，
# 盘底 ui:hd2d.compass.dial、指针 ui:hd2d.compass.needle（图中针尖朝上、绕图心转，与 HdFleetBar 同一约定）。
# 指针指向规则风向（风吹去的方向）在画面上的方向：把战场平面上的六向方向经镜头投到屏幕再取角度，
# 与海面浪向同源（BattleTerrain.set_weather 同样取 BattleHexProjection.heading）。只画，不读写规则状态。
class_name BattleWindVane
extends Control

## 设计稿（1920×1080）下的边长与离舰栏的间隙。
const SIZE: float = HdBattleHud.COMPASS
const GAP: float = HdBattleHud.GAP
## 海上舰栏同款罗盘（盘底与指针分层，指针由代码旋转）。
const DIAL_ID: StringName = &"ui:hd2d.compass.dial"
const NEEDLE_ID: StringName = &"ui:hd2d.compass.needle"
var dial: TextureRect
var needle: TextureRect
var direction: int = 0
var strength: int = 0


func _init() -> void:
	name = "WindVane"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	dial = _layer("Dial")
	needle = _layer("Needle")


func configure(resolver: ArtResolver) -> void:
	var missing: bool = resolver == null
	for entry: Array in [[dial, DIAL_ID], [needle, NEEDLE_ID]]:
		var rect: TextureRect = entry[0]
		var id: StringName = entry[1]
		var texture: Texture2D = null
		if resolver != null:
			texture = resolver.resolve(id, &"shared") as Texture2D
		rect.texture = texture
		missing = missing or texture == null
	if missing:
		Hd2dPlaceholder.warn(&"battle_wind_vane", {"stage": &"battle"})


## 按规则风向与镜头更新指针角度；镜头没有时按俯视（六向的“上”朝屏幕上方）。
func show_wind(wind_direction: int, wind_strength: int, camera: Camera3D, center: Vector3) -> void:
	direction = posmod(wind_direction, 6)
	strength = wind_strength
	needle.pivot_offset = size * 0.5
	needle.rotation = screen_angle(direction, camera, center)


## 规则方向 d 在画面上的角度（弧度，0 朝上、顺时针为正，即 Control.rotation 的约定）。
static func screen_angle(wind_direction: int, camera: Camera3D, center: Vector3) -> float:
	var forward: Vector2 = BattleHexProjection.heading(wind_direction)
	var delta: Vector2 = forward
	if camera != null and camera.is_inside_tree():
		var tip: Vector3 = center + Vector3(forward.x, 0.0, forward.y)
		delta = camera.unproject_position(tip) - camera.unproject_position(center)
	return atan2(delta.x, -delta.y)


## 放到 anchor 矩形（我方舰栏）的上方、左缘对齐；k 为 1920 像素到当前像素的换算。
func place_above(anchor: Rect2, k: float) -> void:
	var box: Rect2 = HdBattleHud.compass_box(anchor, k)
	size = box.size
	position = box.position
	needle.pivot_offset = size * 0.5


## 放到 area 矩形（画面区域）的右下角。
func place_in_corner(area: Rect2, k: float) -> void:
	size = Vector2.ONE * SIZE * k
	position = area.end - size - Vector2.ONE * GAP * k
	needle.pivot_offset = size * 0.5


func _layer(label: String) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.name = label
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	return rect
