# 海战沉没演出（打磨第 11 项，hd2d-battle.md §3 combat.ship_sunk“船倾斜下沉，气泡与漩涡，残骸漂浮”；
# 用户 2026-10-31 在 10-30 版上小改：去掉船身周围的漩涡，换成泡沫与水花，烟火跟着船一起收掉）：
# battle.json sink 段的参数，与漂在水面的程序残骸（断木板、断桅杆、木桶、木箱、破帆）。只是画面：残骸的位置、朝向按船号散列，
# 不碰规则随机流；动画速度 0 时不放残骸。不写 sink 段时与旧演出相同（一段 1.1 秒同时倾斜下沉，没有残骸，事件队列等到沉完）。
class_name BattleSinkFx
extends RefCounted

## 残骸贴图边长（像素）与配色。
const SIZE: int = 64
const WOOD_DARK: Color = Color("502d1c")
const WOOD_MID: Color = Color("7d502d")
const WOOD_LIGHT: Color = Color("af8255")
const FOAM: Color = Color(0.93, 0.96, 0.98)

static var _textures: Array[Texture2D] = []
## 后台画残骸图的任务（-1 为未开始）与画好的图；主线程取用时等它画完再建贴图。
static var _task: int = -1
static var _images: Array[Image] = []
static var _lock: Mutex = Mutex.new()

## 下沉总秒数（1 倍速）；前 heel_share 的时间先横倾，之后船头扎下去。
var seconds: float = 1.1
var heel_share: float = 0.0
var heel_degrees: float = 18.0
var pitch_degrees: float = 28.0
## 事件队列等沉没演出的秒数（1 倍速，负数为等到船完全沉下）：之后玩家即可下令，船在背景里沉完（主导 10-29：
## 演出加长不能拖慢回合、挡住输入）。
var block_seconds: float = -1.0
## 旧漩涡序列帧的宽（格，0 为原尺寸）与不透明度；不透明度 0 时不放漩涡。
var vortex_cells: float = 0.0
var vortex_alpha: float = 1.0
## 泡沫与水花：下沉过程中船身周围冒起的小水柱次数、水柱高（船高的倍数），船心两次落水白沫的宽（格）。
var splashes: int = 0
var splash_height: float = 0.45
var foam_cells: float = 1.3
## 船上的冒烟、着火停发后跟着船身沉下、在下沉结束前散尽（假时立即摘掉）。
var smoke_follow: bool = false
## 残骸块数、漂浮秒数、残骸大小（格）与向外漂出的最远距离（船长的倍数）。
var debris: int = 0
var debris_seconds: float = 3.0
var debris_cells: float = 0.3
var debris_reach: float = 0.7


static func from_desc(desc: Dictionary) -> BattleSinkFx:
	var look: BattleSinkFx = BattleSinkFx.new()
	look.seconds = maxf(0.1, Hd2dSceneDesc.number(desc, "seconds", look.seconds))
	look.heel_share = clampf(Hd2dSceneDesc.number(desc, "heel_share", look.heel_share), 0.0, 0.9)
	look.heel_degrees = Hd2dSceneDesc.number(desc, "heel_degrees", look.heel_degrees)
	look.pitch_degrees = Hd2dSceneDesc.number(desc, "pitch_degrees", look.pitch_degrees)
	look.block_seconds = Hd2dSceneDesc.number(desc, "block_seconds", look.block_seconds)
	look.vortex_cells = maxf(0.0, Hd2dSceneDesc.number(desc, "vortex_cells", look.vortex_cells))
	look.vortex_alpha = clampf(Hd2dSceneDesc.number(desc, "vortex_alpha", 1.0), 0.0, 1.0)
	look.splashes = maxi(0, int(Hd2dSceneDesc.number(desc, "splashes", 0.0)))
	look.splash_height = maxf(0.0, Hd2dSceneDesc.number(desc, "splash_height", look.splash_height))
	look.foam_cells = maxf(0.0, Hd2dSceneDesc.number(desc, "foam_cells", look.foam_cells))
	look.smoke_follow = Hd2dSceneDesc.flag(desc, "smoke_follow", false)
	look.debris = maxi(0, int(Hd2dSceneDesc.number(desc, "debris", 0.0)))
	look.debris_seconds = maxf(0.1, Hd2dSceneDesc.number(desc, "debris_seconds", 3.0))
	look.debris_cells = maxf(0.05, Hd2dSceneDesc.number(desc, "debris_cells", look.debris_cells))
	look.debris_reach = maxf(0.0, Hd2dSceneDesc.number(desc, "debris_reach", look.debris_reach))
	return look


## 事件队列要等的秒数（1 倍速）：不超过下沉总长。
func blocking() -> float:
	return seconds if block_seconds < 0.0 else minf(block_seconds, seconds)


## 在 parent 下、point（水面上的船心）周围放残骸：从船身处向外漂、随浪轻晃、慢慢转，最后淡出后释放。
## delay 为下沉开始到残骸浮出的秒数；speed 为动画速度。返回放下的残骸（测试用）。
func spawn_debris(
	parent: Node3D, point: Vector3, length: float, uid: int, cell: float, delay: float, speed: float
) -> Array[Sprite3D]:
	var result: Array[Sprite3D] = []
	if debris <= 0 or speed <= 0.0 or not parent.is_inside_tree():
		return result
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(uid, 0x5E1C))
	var textures: Array[Texture2D] = BattleSinkFx.debris_textures()
	var life: float = debris_seconds / speed
	for index: int in debris:
		var sprite: Sprite3D = BattleSinkFx._sprite(textures[rng.randi() % textures.size()])
		sprite.name = "SinkDebris%d" % index
		sprite.pixel_size = cell * debris_cells * rng.randf_range(0.8, 1.2) / (SIZE * 0.8)
		var angle: float = TAU * (index + rng.randf_range(-0.3, 0.3)) / debris
		var direction: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var start: Vector3 = point + direction * length * rng.randf_range(0.05, 0.25)
		var end: Vector3 = point + direction * length * debris_reach * rng.randf_range(0.6, 1.0)
		var yaw: float = rng.randf_range(0.0, TAU)
		var spin: float = rng.randf_range(-0.6, 0.6)
		var phase: float = rng.randf_range(0.0, TAU)
		sprite.position = start
		sprite.rotation = Vector3(-PI / 2.0, yaw, 0.0)
		sprite.modulate.a = 0.0
		parent.add_child(sprite)
		var drift: Callable = func(weight: float) -> void:
			var eased: float = 1.0 - pow(1.0 - weight, 2.0)
			var bob: float = sin(phase + weight * life * 3.0) * cell * 0.015
			sprite.position = start.lerp(end, eased) + Vector3(0.0, 0.03 * cell + bob, 0.0)
			sprite.rotation.y = yaw + spin * weight * life
			# 前 15% 浮出，最后 35% 淡出。
			sprite.modulate.a = clampf(minf(weight / 0.15, (1.0 - weight) / 0.35), 0.0, 1.0)
		var tween: Tween = sprite.create_tween()
		tween.tween_interval(delay / speed * rng.randf_range(0.8, 1.2))
		tween.tween_method(drift, 0.0, 1.0, life)
		tween.tween_callback(sprite.queue_free)
		result.append(sprite)
	return result


## 开战时（特效播放器 configure）在后台线程先画好残骸图：逐像素噪声在 GDScript 里要几百毫秒，放到第一次沉船时
## 现画会让画面卡住（打磨第 11 项录像核对）。重复调用只画一次。
static func warm() -> void:
	if _task >= 0 or not _textures.is_empty():
		return
	_task = WorkerThreadPool.add_task(BattleSinkFx._draw_all, false, "battle sink debris")


static func _draw_all() -> void:
	var images: Array[Image] = _render_all()
	_lock.lock()
	_images = images
	_lock.unlock()


static func _render_all() -> Array[Image]:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 0x5E1C
	noise.frequency = 0.08
	var images: Array[Image] = []
	for kind: int in 5:
		images.append(_draw(kind, noise))
	return images


## 开战时在 point（画面内）放一组几乎透明的残骸精灵，画几帧后释放：让渲染器先编好这种材质的管线，第一次沉船时
## 不再卡住（打磨第 11 项录像：macOS 上首次沉船画面冻住约 0.7 秒）。
static func prime(parent: Node3D, point: Vector3) -> void:
	if not parent.is_inside_tree():
		return
	var textures: Array[Texture2D] = BattleSinkFx.debris_textures()
	for index: int in textures.size():
		var sprite: Sprite3D = BattleSinkFx._sprite(textures[index])
		sprite.name = "DebrisPrime%d" % index
		sprite.position = point
		sprite.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
		sprite.modulate.a = 0.004
		parent.add_child(sprite)
		var tween: Tween = sprite.create_tween()
		tween.tween_interval(0.2)
		tween.tween_callback(sprite.queue_free)


static func _sprite(texture: Texture2D) -> Sprite3D:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = texture
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sprite.shaded = false
	sprite.double_sided = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sprite


## 五种残骸（断木板、断桅杆、木桶、木箱、破帆）的程序贴图，SIZE 像素见方，平放水面从上往下看；只画一次。
## 用平滑画法（线性过滤）：木色取自海战船模的船身（暗 50,2d,1c、中 7d,50,2d、亮 af,82,55），木纹与边缘按噪声
## 起伏，边缘柔和；四周一圈碎白沫把残骸“放进”水里（打磨第 11 项，主导 10-29：不要程序味的方块）。
static func debris_textures() -> Array[Texture2D]:
	if _textures.is_empty():
		warm()
		var task: int = _task
		_task = -1
		var ready: Array[Image] = []
		# RC-485 审计：只回收一次 _task；若等待超时放手，则不碰后台仍在写的 _images，改在主线程现画兜底。
		if task >= 0 and Hd2dTaskWait.join(task, "海战残骸贴图"):
			_lock.lock()
			ready = _images
			_images = []
			_lock.unlock()
		if ready.is_empty():
			ready = _render_all()
		for image: Image in ready:
			_textures.append(ImageTexture.create_from_image(image))
	return _textures


static func _draw(kind: int, noise: FastNoiseLite) -> Image:
	var image: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(SIZE, SIZE) * 0.5
	var offset: float = kind * 97.0
	for y: int in SIZE:
		for x: int in SIZE:
			var p: Vector2 = Vector2(x + 0.5, y + 0.5) - center
			var n: float = noise.get_noise_2d(x + offset, y + offset)
			var shape: Vector2 = _shape(kind, p, n, noise, offset)
			var inside: float = shape.x
			var tone: float = shape.y
			var color: Color = _tint(kind, tone)
			# 边缘一像素半柔化；外面 4 像素内是碎白沫（噪声打散）。
			var body: float = clampf(0.5 - inside / 1.5, 0.0, 1.0)
			var foam: float = 0.0
			if inside > 0.0 and inside < 4.0:
				foam = (1.0 - inside / 4.0) * clampf(0.5 + n * 1.6, 0.0, 1.0) * 0.55
			var out: Color = FOAM.lerp(color, body)
			out.a = maxf(body, foam)
			image.set_pixel(x, y, out)
	return image


## 残骸形状：返回 (到轮廓的有向距离（像素，里面为负）, 明暗 0–1)。
static func _shape(kind: int, p: Vector2, n: float, noise: FastNoiseLite, offset: float) -> Vector2:
	match kind:
		0:
			# 断木板：长条，一端断口参差；木纹顺着长边。
			var half: Vector2 = Vector2(23.0 + 4.0 * noise.get_noise_1d(p.y * 3.0 + offset), 5.0)
			var d: Vector2 = p.abs() - half
			var grain: float = noise.get_noise_2d(p.x * 0.3 + offset, p.y * 4.0)
			return Vector2(maxf(d.x, d.y), 0.5 + grain * 0.5 - absf(p.y) / 20.0 + 0.12)
		1:
			# 断桅杆：细圆木，横向按圆柱明暗（上亮下暗）。
			var half: Vector2 = Vector2(25.0 + 3.0 * noise.get_noise_1d(p.y * 5.0 + offset), 3.5)
			var d: Vector2 = p.abs() - half
			return Vector2(maxf(d.x, d.y), 0.75 - (p.y + 3.5) / 9.0 + n * 0.15)
		2:
			# 木桶：圆盖，木条按角度分界、两道铁箍。
			var r: float = p.length()
			var tone: float = 0.6 - r / 30.0 + n * 0.15
			if fposmod(atan2(p.y, p.x) * 12.0 / TAU, 1.0) < 0.12:
				tone -= 0.4
			if absf(r - 7.5) < 1.0 or absf(r - 11.0) < 1.0:
				tone = -1.0
			return Vector2(r - 12.0 + n * 0.8, tone)
		3:
			# 木箱：方框，盖板横向接缝，四边框条稍亮，一道对角撑条。
			var d: Vector2 = p.abs() - Vector2(11.0, 11.0)
			var tone: float = 0.45 + n * 0.2
			if fposmod(p.y, 5.5) < 0.9:
				tone -= 0.3
			if maxf(d.x, d.y) > -2.5 or absf(p.x - p.y) < 1.6:
				tone += 0.25
			return Vector2(maxf(d.x, d.y) + n * 0.6, tone)
		_:
			# 破帆：横长的一片布，边缘按噪声撕开，斜向褶皱明暗。
			var q: Vector2 = Vector2(p.x / 1.5, p.y)
			var edge: float = 5.0 * noise.get_noise_1d(atan2(q.y, q.x) * 6.0 + offset)
			var fold: float = 0.2 * sin(p.x * 0.45 + p.y * 0.3)
			return Vector2(q.length() - 11.0 - edge, 0.65 + n * 0.3 + fold)


## 明暗 → 颜色：木头按船身三色插值，帆布偏暖的米白；tone < 0 为铁箍。
static func _tint(kind: int, tone: float) -> Color:
	if tone < -0.5:
		return Color("3e3a36")
	var t: float = clampf(tone, 0.0, 1.0)
	if kind == 4:
		return Color("9c968a").lerp(Color("e6dfcc"), t)
	if t < 0.5:
		return WOOD_DARK.lerp(WOOD_MID, t * 2.0)
	return WOOD_MID.lerp(WOOD_LIGHT, t * 2.0 - 1.0)
