# hd2d.md §4：逻辑坐标只有一套。屏幕点 → 镜头射线 → 地平面 → 逻辑格；格 → 地面点 → 屏幕点。
# 方格（城市、海上）：格 (x, y) 占地面 [x, x+1) × [y, y+1)（单位为 cell_size 米）。
# 列错位六边格（海战）：与 classic 同一约定，奇数列下移半格；格 (c, r) 占 [c, c+1) × [r+½(c&1), …+1)。
class_name Hd2dPicker
extends RefCounted

const NONE: Vector2i = Vector2i(-1, -1)


## 屏幕点打到 y = plane_y 平面的世界坐标；射线朝上或平行时返回 null。
static func ground_point(camera: Camera3D, screen_pos: Vector2, plane_y: float = 0.0) -> Variant:
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var direction: Vector3 = camera.project_ray_normal(screen_pos)
	if direction.y >= -0.0001:
		return null
	return origin + direction * ((plane_y - origin.y) / direction.y)


static func square_cell(point: Vector3, cell_size: float = 1.0) -> Vector2i:
	return Vector2i(floori(point.x / cell_size), floori(point.z / cell_size))


static func square_center(cell: Vector2i, cell_size: float = 1.0, height: float = 0.0) -> Vector3:
	return Vector3((cell.x + 0.5) * cell_size, height, (cell.y + 0.5) * cell_size)


static func hex_cell(point: Vector3, cell_size: float = 1.0) -> Vector2i:
	var column: int = floori(point.x / cell_size)
	return Vector2i(column, floori(point.z / cell_size - (0.5 if column & 1 else 0.0)))


static func hex_center(cell: Vector2i, cell_size: float = 1.0, height: float = 0.0) -> Vector3:
	return Vector3(
		(cell.x + 0.5) * cell_size,
		height,
		(cell.y + 0.5 + (0.5 if cell.x & 1 else 0.0)) * cell_size
	)


## screen_pos 是 camera 所在视口内的坐标；视口外、打不到地面或越出 bounds 时返回 (-1, -1)。
static func pick_square(
	camera: Camera3D, screen_pos: Vector2, bounds: Rect2i, cell_size: float = 1.0
) -> Vector2i:
	if not _inside_viewport(camera, screen_pos):
		return NONE
	var hit: Variant = ground_point(camera, screen_pos)
	if hit == null:
		return NONE
	var point: Vector3 = hit
	var cell: Vector2i = square_cell(point, cell_size)
	return cell if bounds.has_point(cell) else NONE


static func pick_hex(
	camera: Camera3D, screen_pos: Vector2, bounds: Rect2i, cell_size: float = 1.0
) -> Vector2i:
	if not _inside_viewport(camera, screen_pos):
		return NONE
	var hit: Variant = ground_point(camera, screen_pos)
	if hit == null:
		return NONE
	var point: Vector3 = hit
	var cell: Vector2i = hex_cell(point, cell_size)
	return cell if bounds.has_point(cell) else NONE


static func screen_of(camera: Camera3D, world: Vector3) -> Vector2:
	return camera.unproject_position(world)


## 世界点是否在镜头前方且投影落在视口内（拾取往返与可见性检查用）。
static func on_screen(camera: Camera3D, world: Vector3) -> bool:
	return (
		not camera.is_position_behind(world) and _inside_viewport(camera, screen_of(camera, world))
	)


static func _inside_viewport(camera: Camera3D, screen_pos: Vector2) -> bool:
	return Rect2(Vector2.ZERO, camera.get_viewport().get_visible_rect().size).has_point(screen_pos)
