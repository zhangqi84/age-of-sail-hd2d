# 单挑打击感（主线二打磨第二档，用户 2026-10-26 选定）：命中帧在接触点放一朵加色火花、双方顿帧约 3 帧、镜头横震；
# 分出胜负时镜头慢慢推近。只是画面：不改余额与事件时序，演出速度为 0 时全部跳过。
class_name DuelImpact
extends RefCounted

## 顿帧时长（秒，按 24 fps 约 3 帧）、横震幅度（米）与时长、胜负推近的视角缩小量（度）与时长。
const HIT_STOP: float = 0.125
const SHAKE_METERS: float = 0.08
const HIT_STOP_HEAVY: float = 0.21
const PUNCH_DEGREES: float = 3.0
const SHAKE_SECONDS: float = 0.18
const PUSH_DEGREES: float = 4.0
const PUSH_SECONDS: float = 0.8
const SPARK_COLOR: Color = Color(1.8, 1.55, 1.1)
## 火花直径（米）与存留秒数：1080p 下约为人物头部的两倍，才看得出命中。
const SPARK_METERS: float = 1.2
const SPARK_SECONDS: float = 0.22

static var _spark_texture: ImageTexture


## 命中：火花 + 顿帧 + 横震。at 为接触点（世界坐标），sprites 为双方精灵（可有空位）。
static func hit(
	world: Node3D, camera: Camera3D, at: Vector3, sprites: Array, speed: float, heavy: bool = false
) -> void:
	if speed <= 0.0 or world == null or not world.is_inside_tree():
		return
	var flash: Sprite3D = spark(at)
	if heavy:
		flash.scale = Vector3.ONE * 1.3
	world.add_child(flash)
	# RC-096 重命中（heavy，甲板读招的命中）：顿帧约 5 帧、横震加大、镜头往里一顶再回（视角收 3 度）。
	var stop: float = (HIT_STOP_HEAVY if heavy else HIT_STOP) / speed
	for entry: Variant in sprites:
		if entry is Hd2dIndexedSprite:
			var sprite: Hd2dIndexedSprite = entry
			_freeze(sprite, stop)
	if camera != null:
		var shake: float = SHAKE_METERS * (1.8 if heavy else 1.0)
		var tween: Tween = camera.create_tween()
		var step: float = SHAKE_SECONDS / 4.0 / speed
		for index: int in 3:
			var sign_value: float = 1.0 if index % 2 == 0 else -1.0
			tween.tween_property(camera, "h_offset", shake * sign_value * (1.0 - index * 0.3), step)
		tween.tween_property(camera, "h_offset", 0.0, step)
		if heavy:
			var fov: float = camera.fov
			var punch: Tween = camera.create_tween()
			punch.tween_property(camera, "fov", fov - PUNCH_DEGREES, 0.05 / speed)
			punch.tween_property(camera, "fov", fov, 0.22 / speed).set_trans(Tween.TRANS_SINE)


## 胜负：镜头视角慢慢收窄 PUSH_DEGREES（推近），焦点移向胜方一侧 shift 米。
static func push_in(camera: Camera3D, shift: float, speed: float) -> void:
	if speed <= 0.0 or camera == null or not camera.is_inside_tree():
		return
	var tween: Tween = camera.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(camera, "fov", camera.fov - PUSH_DEGREES, PUSH_SECONDS / speed)
	tween.parallel().tween_property(camera, "h_offset", shift, PUSH_SECONDS / speed)


## 一朵火花：加色星芒公告板，SPARK_SECONDS 内放大并淡出后自行释放。
static func spark(at: Vector3) -> Sprite3D:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.name = "HitSpark"
	sprite.texture = _texture()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.no_depth_test = true
	sprite.modulate = SPARK_COLOR
	sprite.pixel_size = SPARK_METERS / _spark_texture.get_width()
	sprite.position = at
	sprite.render_priority = 3
	sprite.ready.connect(
		func() -> void:
			var tween: Tween = sprite.create_tween()
			tween.tween_property(sprite, "scale", Vector3.ONE * 1.4, SPARK_SECONDS).from(
				Vector3.ONE * 0.6
			)
			var fade: PropertyTweener = tween.parallel().tween_property(
				sprite, "modulate:a", 0.0, SPARK_SECONDS
			)
			fade.from(1.0).set_ease(Tween.EASE_IN)
			tween.tween_callback(sprite.queue_free),
		CONNECT_ONE_SHOT
	)
	return sprite


static func _freeze(sprite: Hd2dIndexedSprite, seconds: float) -> void:
	if not sprite.is_inside_tree():
		return
	var before: float = sprite.speed
	sprite.speed = 0.0
	await sprite.get_tree().create_timer(seconds).timeout
	if is_instance_valid(sprite) and sprite.speed == 0.0:
		sprite.speed = before


static func _texture() -> ImageTexture:
	if _spark_texture != null:
		return _spark_texture
	var size: int = 64
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(size - 1, size - 1) * 0.5
	for y: int in size:
		for x: int in size:
			var offset: Vector2 = Vector2(x, y) - center
			var radius: float = offset.length() / (size * 0.5)
			# 四道主芒加四道细芒，中心亮核。
			var angle: float = offset.angle()
			var rays: float = (
				pow(absf(cos(angle * 2.0)), 24.0) + 0.5 * pow(absf(sin(angle * 2.0)), 40.0)
			)
			var core: float = exp(-radius * radius * 30.0)
			var value: float = clampf(core + rays * maxf(0.0, 1.0 - radius), 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, value))
	_spark_texture = ImageTexture.create_from_image(image)
	return _spark_texture
