# hd2d.md §11.4 V5 BattleFxPlayer、hd2d-battle.md §2 事件演出：combat.shot、boarded、ship_sunk 的特效序列，
# 以及耐久低时船上持续冒烟、着火（DEC-HD2D-DETAILS 第 7 条，阈值在场景描述 battle.json 的 damage 段）。
# 序列帧取 hd2d:fx:{key}（横排，帧数 = 图宽 ÷ 帧宽），缺图时用 BattleFxSheets 的同规格程序帧并记一次占位诊断。
# 着火、冒烟、炮烟、炮口火光有粒子版素材（hd2d:fx:particle_*）时改用 BattleFxParticles（用户 2026-10-24 嫌单张序列帧不自然）。
# 只播放、不改状态：演出时长只受动画速度影响（DEC-PRESENT-TIME），速度 0 时立即完成；画面散列用固定种子，
# 不碰规则随机流。
class_name BattleFxPlayer
extends Node3D

## 帧宽（像素）÷ 每格像素 = 特效尺寸（格）；需求文档 §4.1 一格 128 像素。
const PIXELS_PER_CELL: float = 128.0
## 画面放大：需求规格按一格 128 像素画，船按原版比例缩小后特效要放大才看得清（场景描述 fx_scale 可调）。
const DEFAULT_SCALE: float = 2.0
## 清单没写帧率时的默认值；美术图按 content/art/hd2d/fx/manifest.json 的 fps、loop、anchor 播放（#443）。
const FPS: float = 14.0
const MANIFEST: String = "hd2d/fx/manifest.json"
## 缺图时程序帧的锚点：水柱、火焰、黑烟从落点长出来，其余居中。
const BOTTOM_KEYS: Array[String] = ["splash", "fire", "damage_smoke"]
## 未命中落点的散布（格，沿船长方向的半幅与横向的最远处）与离船舷的最小净距（格）。
const MISS_SPREAD: float = 0.45
const MISS_CLEARANCE: float = 0.15
const RIG_DAMAGE = preload("battle_rig_damage.gd")

var projection: BattleHexProjection = BattleHexProjection.new()
var units: BattleUnitLayer
var terrain: BattleTerrain
var resolver: ArtResolver
var animation_speed: float = 1.0
## 冒烟、着火阈值（耐久百分比，整数；表现参数，不影响规则）。
var smoke_percent: int = 50
var fire_percent: int = 25
## 炮弹每格飞行秒数与弧高（格）。
var flight_per_cell: float = 0.07
var arc_cells: float = 0.6
## 受损外观起点（battle.json damage.wear_percent）：耐久低于此百分比起船身出现焦黑斑块；0 关闭。
var wear_from: float = 0.0
var fx_scale: float = DEFAULT_SCALE
## 粒子特效整体放大（battle.json shot.particle_scale）；1080p 下按原规格偏小。
var particle_scale: float = 1.0
## 命中时目标船抖动幅度（格，battle.json shot.hit_shake_cells）；0 不抖。
var hit_shake: float = 0.0
## 沉没演出（battle.json sink 段，打磨第 11 项）。
var sink_look: BattleSinkFx = BattleSinkFx.new()
## 镜头跟随（battle.json camera_follow，打磨第二档）：开炮、接舷时镜头向动作处偏 lean 比例，最多 max_cells 格，
## 接舷时正交视野再收 board_zoom；演完回位。0 关闭。
var follow_lean: float = 0.0
var follow_max_cells: float = 0.8
var follow_board_zoom: float = 1.0
var _follow_tween: Tween
var _sink_primed: bool = false
var _board_primed: bool = false
var _damage_primed: bool = false
var _damage_primer: Node3D
var _follow_size: float = 0.0
## uid → {"damage_smoke": Node3D, "fire": Node3D}（单张序列帧为 Sprite3D，粒子版为 CPUParticles3D）
var _damage: Dictionary = {}
var _sheets: Dictionary = {}
var _warned: bool = false
## 特效清单：键 → 清单条目（frame_w、frames、fps、loop、anchor）；读不到为空。
var _manifest: Dictionary = {}
var _manifest_read: bool = false
## 粒子版（四套序列帧都在时用）。
var _particles: BattleFxParticles
var _particles_on: bool = true


func configure(
	hex: BattleHexProjection,
	layer: BattleUnitLayer,
	ground: BattleTerrain,
	art: ArtResolver,
	desc: Dictionary
) -> void:
	projection = hex
	units = layer
	terrain = ground
	resolver = art
	var damage: Dictionary = Hd2dSceneDesc.section(desc, "damage")
	smoke_percent = int(Hd2dSceneDesc.number(damage, "smoke_percent", smoke_percent))
	wear_from = Hd2dSceneDesc.number(damage, "wear_percent", wear_from)
	fire_percent = int(Hd2dSceneDesc.number(damage, "fire_percent", fire_percent))
	var shot: Dictionary = Hd2dSceneDesc.section(desc, "shot")
	flight_per_cell = Hd2dSceneDesc.number(shot, "flight_seconds_per_cell", flight_per_cell)
	arc_cells = Hd2dSceneDesc.number(shot, "arc_cells", arc_cells)
	fx_scale = Hd2dSceneDesc.number(shot, "fx_scale", fx_scale)
	var follow: Dictionary = Hd2dSceneDesc.section(desc, "camera_follow")
	follow_lean = Hd2dSceneDesc.number(follow, "lean", follow_lean)
	follow_max_cells = Hd2dSceneDesc.number(follow, "max_cells", follow_max_cells)
	follow_board_zoom = Hd2dSceneDesc.number(follow, "board_zoom", follow_board_zoom)
	particle_scale = Hd2dSceneDesc.number(shot, "particle_scale", particle_scale)
	hit_shake = Hd2dSceneDesc.number(shot, "hit_shake_cells", hit_shake)
	_particles_on = Hd2dSceneDesc.flag(shot, "particles", true)
	sink_look = BattleSinkFx.from_desc(Hd2dSceneDesc.section(desc, "sink"))
	if sink_look.debris > 0:
		BattleSinkFx.warm()
	_make_particles()


## 开战时在后台画的残骸图要在离开海战前收回任务（没沉船也要等，WorkerThreadPool 不许留下没等的任务）。
func _exit_tree() -> void:
	_clear_damage_primer()
	if sink_look != null and sink_look.debris > 0:
		BattleSinkFx.debris_textures()


func _make_particles() -> void:
	var quality: int = terrain.tier if terrain != null else Hd2dStage.TIER_HIGH
	# 粒子的大小、偏移、速度都按格算：按 particle_scale 放大格长即整体等比放大（打磨第一档“炮击可读性”）。
	_particles = BattleFxParticles.new(resolver, projection.cell_size * particle_scale, quality)
	# battle.json shot.particles = false 时仍用单张序列帧（替换前后对比用）。
	if not _particles.available() or not _particles_on:
		_particles = null


## 单挑期间（海战视图休眠，线 6 10-25 显存）摘掉所有冒烟、着火，放掉粒子与序列帧贴图；
## restore 后下一次 update_damage 按耐久重新挂上。
func release() -> void:
	_clear_damage_primer()
	for uid: int in _damage.keys():
		_drop_damage(uid)
	_particles = null
	_sheets.clear()


func restore() -> void:
	if _particles == null:
		_make_particles()


## 是否在用粒子版（测试与截图核对用）。
func uses_particles() -> bool:
	return _particles != null


## 序列帧：{"texture", "frames", "size"（帧宽高，像素）, "fps", "anchor", "art"}。美术图优先，帧宽、帧数、
## 帧率、锚点按清单；缺图用 BattleFxSheets 的同规格程序帧。
func sheet(key: String) -> Dictionary:
	if _sheets.has(key):
		return _sheets[key]
	var spec: Array = BattleFxSheets.SPECS.get(key, [64, 64, 1])
	var width: int = spec[0]
	var height: int = spec[1]
	var frames: int = spec[2]
	var entry: Dictionary = _entry(key)
	var texture: Texture2D = null
	if resolver != null:
		texture = resolver.resolve(StringName("hd2d:fx:%s" % key), &"hd2d") as Texture2D
	var art: bool = texture != null
	if art:
		width = int(Hd2dSceneDesc.number(entry, "frame_w", width))
		width = clampi(width, 1, texture.get_width())
		frames = int(Hd2dSceneDesc.number(entry, "frames", texture.get_width() / width))
		height = texture.get_height()
	else:
		texture = BattleFxSheets.sheet(key)
		if not _warned:
			_warned = true
			Hd2dPlaceholder.warn(&"battle_fx", {"stage": &"battle"})
	var fallback_anchor: String = "bottom_center" if key in BOTTOM_KEYS else "center"
	var result: Dictionary = {
		"texture": texture,
		"frames": maxi(1, frames),
		"size": Vector2i(width, height),
		"fps": maxf(1.0, Hd2dSceneDesc.number(entry, "fps", FPS)),
		"anchor": Hd2dSceneDesc.text(entry, "anchor", fallback_anchor),
		"art": art,
	}
	_sheets[key] = result
	return result


func _entry(key: String) -> Dictionary:
	if not _manifest_read:
		_manifest_read = true
		if resolver != null:
			var path: String = resolver.art_directory.path_join(MANIFEST)
			var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
			if parsed is Dictionary:
				var root: Dictionary = parsed
				var assets: Variant = root.get("assets", {})
				if assets is Dictionary:
					_manifest = assets
	var raw: Variant = _manifest.get(key, {})
	return raw if raw is Dictionary else {}


## combat.shot：射击方朝目标那一舷的炮口火光与炮烟，三发炮弹依次飞出；damage > 0 时命中木屑，否则落水水柱。
## fired 在第一发炮口火光出现时调，landed 在第一发炮弹落点时调（视图借此把原版炮声、命中声对到画面上）。
func play_shot(
	attacker: int,
	target: int,
	damage: int,
	fired: Callable = Callable(),
	landed: Callable = Callable()
) -> void:
	if animation_speed <= 0.0 or not units.has_unit(attacker) or not units.has_unit(target):
		return
	_lean(units.unit_point(attacker).lerp(units.unit_point(target), 0.5), 1.0)
	var from: Vector3 = units.unit_point(attacker)
	var to: Vector3 = units.unit_point(target)
	var forward: Vector2 = units.unit_forward(attacker)
	var toward: Vector2 = Vector2(to.x - from.x, to.z - from.z).normalized()
	# 舷侧：船头方向的左右法线里朝向目标的一侧。
	var side: Vector2 = Vector2(-forward.y, forward.x)
	if side.dot(toward) < 0.0:
		side = -side
	var length: float = units.unit_length(attacker)
	var cell: float = projection.cell_size
	var rng: RandomNumberGenerator = _visual_rng(attacker, target)
	for gun: int in 3:
		var along: float = (gun - 1) * length * 0.22
		var muzzle: Vector3 = (
			from
			+ Vector3(side.x, 0.0, side.y) * cell * 0.22
			+ Vector3(forward.x, 0.0, forward.y) * along
			+ Vector3(0.0, cell * 0.12, 0.0)
		)
		if _particles != null:
			var seed_value: int = rng.randi()
			_burst(_particles.muzzle_flash(seed_value, side, _screen_angle(muzzle, side)), muzzle)
			_burst(
				_particles.cannon_smoke(side, 1.0, seed_value),
				muzzle + Vector3(side.x, 0.0, side.y) * cell * 0.1
			)
		else:
			_spawn("muzzle_flash", muzzle, 1.0)
			_spawn("cannon_smoke", muzzle + Vector3(side.x, 0.0, side.y) * cell * 0.15, 1.0, 0.6)
		if gun == 0 and fired.is_valid():
			fired.call()
		var target_forward: Vector2 = units.unit_forward(target)
		var half_beam: float = units.unit_half_beam(target)
		var miss: Vector3 = miss_offset(rng, target_forward, half_beam, cell)
		var hit: bool = (
			damage > 0 or inside_hull(miss, target_forward, units.unit_length(target), half_beam)
		)
		var landing: Vector3 = to + (Vector3.ZERO if damage > 0 else miss)
		_fly(muzzle, landing, hit, target, landed if gun == 0 else Callable())
		await _wait(0.07)
	await _wait(flight_per_cell * maxf(1.0, from.distance_to(to) / cell) + 0.35)
	_lean(Vector3.ZERO, 0.0)


## combat.boarded：攻方船向目标靠拢，两船之间三轮烟尘与刀光，然后退回原位。
func play_boarding(attacker: int, target: int) -> void:
	if animation_speed <= 0.0 or not units.has_unit(attacker) or not units.has_unit(target):
		return
	var from: Vector3 = units.unit_point(attacker)
	var to: Vector3 = units.unit_point(target)
	var middle: Vector3 = from.lerp(to, 0.5) + Vector3(0.0, projection.cell_size * 0.2, 0.0)
	var entry: BattleUnitLayer.Entry = units.entries[attacker]
	var home: Vector3 = entry.root.position
	var offset: Vector3 = (to - from) * 0.28
	offset.y = 0.0
	# 整组（船、识别环、旗徽）一起靠拢；补间期间船只层不改它的位置。
	var was_busy: bool = entry.busy
	entry.busy = true
	_lean(middle, follow_board_zoom)
	var tween: Tween = create_tween()
	tween.tween_property(entry.root, "position", home + offset, _scaled(0.25))
	await tween.finished
	var rng: RandomNumberGenerator = _visual_rng(attacker, target)
	if _particles == null:
		for round_index: int in 3:
			var jitter: Vector3 = Vector3(
				rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(-0.2, 0.2)
			)
			_spawn("boarding", middle + jitter * projection.cell_size, 1.2)
			await _wait(0.32)
	else:
		await _board_melee(from + offset, to, middle, rng)
	if is_instance_valid(entry.root):
		var back: Tween = create_tween()
		back.tween_property(entry.root, "position", home, _scaled(0.25))
		await back.finished
	entry.busy = was_busy
	_lean(Vector3.ZERO, 0.0)


## 接舷第二、三段（打磨第一档）：两三根抓钩抛到对面后收紧，随后三轮刀光闪点与人群烟尘（灰白低矮的烟团）。
func _board_melee(near: Vector3, far: Vector3, middle: Vector3, rng: RandomNumberGenerator) -> void:
	var cell: float = projection.cell_size
	var deck: Vector3 = Vector3(0.0, cell * 0.12, 0.0)
	var ends: Array[Array] = []
	var ropes: Array[Node3D] = []
	for index: int in 3:
		var spread: Vector3 = Vector3(
			rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.25, 0.25)
		)
		ends.append([near + deck + spread * cell, far + deck + spread * cell * 0.6])
		ropes.append(_rope(ends[index], cell * 0.18))
		await _wait(0.08)
	await _wait(0.12)
	# 收紧：按浅得多的下垂重建（绳头不动）。
	for index: int in ropes.size():
		ropes[index].queue_free()
		ropes[index] = _rope(ends[index], cell * 0.04)
	for round_index: int in 3:
		var dust: Vector3 = middle + Vector3(rng.randf_range(-0.2, 0.2), -0.1, 0.0) * cell
		_burst(
			_particles.cannon_smoke(Vector2.from_angle(rng.randf() * TAU), 0.5, rng.randi()), dust
		)
		for flash: int in 2:
			var at: Vector3 = (
				middle
				+ (
					Vector3(
						rng.randf_range(-0.3, 0.3),
						rng.randf_range(0.0, 0.2),
						rng.randf_range(-0.3, 0.3)
					)
					* cell
				)
			)
			_flash_slash(at, rng.randf_range(-PI, PI))
			await _wait(0.1)
		await _wait(0.12)
	for rope: Node3D in ropes:
		rope.queue_free()


func _rope(ends: Array, sag: float) -> Node3D:
	var started: int = FrameLog.begin()
	var start: Vector3 = ends[0]
	var finish: Vector3 = ends[1]
	var rope: Node3D = BattleBoardingFx.rope(start, finish, sag, projection.cell_size * 0.02)
	add_child(rope)
	FrameLog.lap(&"battle_board_rope", started)
	return rope


## RC-412（RC20 复测：敌方接舷开播那一帧 151 ms，脚本建节点无头实测不到 2 ms，疑为首次绘制编管线，未验证）：
## 第一次刷新单位时在 point 处放一组看不见的接舷部件——缩到千分之一的抓钩绳、几乎全透明的刀光与人群烟尘，
## 画几帧后释放，让渲染器先备好这几种材质。同 BattleSinkFx.prime。
func _prime_boarding(point: Vector3) -> void:
	var started: int = FrameLog.begin()
	var cell: float = projection.cell_size
	var rope: Node3D = BattleBoardingFx.rope(
		point, point + Vector3(cell, 0, 0), cell * 0.04, cell * 0.02
	)
	rope.name = "BoardPrimeRope"
	rope.scale = Vector3.ONE * 0.001
	rope.position = point * (1.0 - 0.001)
	add_child(rope)
	var sprite: Sprite3D = BattleBoardingFx.slash(cell * 0.9, 0.0)
	sprite.name = "BoardPrimeSlash"
	sprite.position = point
	sprite.modulate.a = 0.004
	add_child(sprite)
	for node: Node in [rope, sprite]:
		var tween: Tween = node.create_tween()
		tween.tween_interval(0.2)
		tween.tween_callback(node.queue_free)
	if _particles != null:
		var smoke: Node3D = _particles.cannon_smoke(Vector2.RIGHT, 0.5, 0)
		smoke.name = "BoardPrimeSmoke"
		for emitter: CPUParticles3D in BattleFxParticles.emitters_of(smoke):
			emitter.color.a *= 0.004
		_burst(smoke, point)
	FrameLog.lap(&"battle_board_prime", started)


func _flash_slash(point: Vector3, angle: float) -> void:
	var started: int = FrameLog.begin()
	var sprite: Sprite3D = BattleBoardingFx.slash(projection.cell_size * 0.9, angle)
	sprite.position = point
	add_child(sprite)
	var tween: Tween = sprite.create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, _scaled(0.16)).from(1.0)
	tween.parallel().tween_property(sprite, "scale", Vector3.ONE * 1.3, _scaled(0.16)).from(
		Vector3.ONE * 0.6
	)
	tween.tween_callback(sprite.queue_free)
	FrameLog.lap(&"battle_board_slash", started)


## combat.ship_sunk：船倾斜下沉后移除；船身周围冒泡沫与水花，船上的烟火跟着船一起收掉，水面漂起残骸（sink_look）。
func play_sink(uid: int) -> void:
	if not units.has_unit(uid):
		return
	if animation_speed <= 0.0:
		_drop_damage(uid)
		await units.sink(uid, 0.0)
		return
	var seconds: float = _scaled(sink_look.seconds)
	if sink_look.smoke_follow:
		_sink_damage(uid, seconds)
	else:
		_drop_damage(uid)
	var point: Vector3 = units.unit_point(uid)
	var entry: BattleUnitLayer.Entry = units.entries[uid]
	if sink_look.vortex_alpha > 0.0:
		_vortex(point)
	_churn(uid, point, entry.length, seconds)
	sink_look.spawn_debris(
		self,
		Vector3(point.x, 0.0, point.z),
		entry.length,
		uid,
		projection.cell_size,
		sink_look.seconds * maxf(sink_look.heel_share, 0.3),
		animation_speed
	)
	# 事件队列只等 blocking() 秒，船在背景里沉完再移除；之后的事件照常演、玩家照常下令。
	var sinking: Callable = func() -> void: await units.sink(uid, seconds, sink_look)
	sinking.call()
	await _wait(sink_look.blocking())


## 旧漩涡序列帧（sink.vortex_alpha > 0 时才放；10-31 起 battle.json 不再用）。
func _vortex(point: Vector3) -> void:
	var vortex: Sprite3D = _spawn("sink", point + Vector3(0.0, 0.15, 0.0), 1.0, 0.8, false)
	var size: Vector2i = sheet("sink")["size"]
	if sink_look.vortex_cells > 0.0 and size.x > 0:
		vortex.pixel_size = sink_look.vortex_cells * projection.cell_size / size.x
	vortex.modulate.a = sink_look.vortex_alpha
	vortex.set_meta(&"alpha", sink_look.vortex_alpha)


## 泡沫与水花（用户 2026-10-31：去掉漩涡）：开沉和沉到一半时船心各铺一圈落水白沫（splash_ring，宽 foam_cells 格），
## 下沉过程中船身周围按进度冒 splashes 次小水柱（splash，高为船高的 splash_height 倍）。落点按船号散列，不抽规则随机。
func _churn(uid: int, point: Vector3, length: float, seconds: float) -> void:
	var water: Vector3 = Vector3(point.x, 0.0, point.z)
	var height: float = units.unit_height(uid)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(uid, 0x5A1A))
	var plans: Array[Array] = []
	if sink_look.foam_cells > 0.0:
		plans.append([0.0, "foam", water])
		plans.append([seconds * 0.55, "foam", water])
	for index: int in sink_look.splashes:
		var angle: float = TAU * (index + rng.randf_range(-0.3, 0.3)) / maxi(1, sink_look.splashes)
		var reach: float = length * rng.randf_range(0.15, 0.45)
		var at: Vector3 = water + Vector3(cos(angle), 0.0, sin(angle)) * reach
		plans.append(
			[
				seconds * (index + rng.randf_range(0.0, 0.7)) / maxi(1, sink_look.splashes),
				"splash",
				at
			]
		)
	for plan: Array in plans:
		var delay: float = plan[0]
		var kind: String = plan[1]
		var at: Vector3 = plan[2]
		var show: Callable = func() -> void:
			if is_inside_tree():
				_churn_one(kind, at, height)
		if delay <= 0.0:
			show.call()
		else:
			get_tree().create_timer(delay).timeout.connect(show)


func _churn_one(kind: String, at: Vector3, height: float) -> void:
	if kind == "foam":
		if resolver == null or resolver.asset_path(&"hd2d:fx:splash_ring", &"hd2d").is_empty():
			return
		var ring: Sprite3D = _spawn("splash_ring", at + Vector3(0.0, 0.02, 0.0), 1.0)
		var ring_size: Vector2i = sheet("splash_ring")["size"]
		if ring_size.x > 0:
			ring.pixel_size = sink_look.foam_cells * projection.cell_size / ring_size.x
		ring.name = "SinkFoam"
		return
	var entry: Dictionary = _entry("splash")
	var frames: int = sheet("splash")["frames"]
	var fade: float = clampf(
		Hd2dSceneDesc.number(entry, "fade_frames", 0.0) / maxi(1, frames), 0.0, 1.0
	)
	var column: Sprite3D = _spawn("splash", at, 1.0, fade)
	var size: Vector2i = sheet("splash")["size"]
	if size.y > 0:
		column.pixel_size = sink_look.splash_height * height / size.y
		# 底边贴水面：序列帧锚点在中心，抬半个图高。
		column.position.y = at.y + size.y * column.pixel_size * 0.5
	column.name = "SinkSplash"


## 沉没时船上的冒烟、着火挂到船身上跟着沉下：粒子停发，已发出的加快放完（在 seconds 内散尽），
## 序列帧随下沉淡掉；船移除时一并释放。
func _sink_damage(uid: int, seconds: float) -> void:
	var slots: Dictionary = _damage.get(uid, {})
	_damage.erase(uid)
	var entry: BattleUnitLayer.Entry = units.entries[uid]
	for key: String in slots:
		var held: Variant = slots[key]
		if not is_instance_valid(held):
			continue
		var node: Node3D = held
		node.reparent(entry.ship)
		var emitters: Array[CPUParticles3D] = BattleFxParticles.emitters_of(node)
		for emitter: CPUParticles3D in emitters:
			emitter.emitting = false
			emitter.speed_scale = maxf(
				maxf(animation_speed, 0.0001), emitter.lifetime / maxf(seconds * 0.8, 0.05)
			)
		if emitters.is_empty() and node is Sprite3D:
			node.create_tween().tween_property(node, "modulate:a", 0.0, seconds * 0.8)


## 每次刷新单位后调：耐久低于阈值的船挂上循环的冒烟、着火；回升或消失的摘掉。
func update_damage() -> void:
	# 第一次刷新单位时在第一艘船处放残骸预热精灵（首次沉船不卡画面，BattleSinkFx.prime）。
	if not _sink_primed and sink_look.debris > 0 and not units.entries.is_empty():
		_sink_primed = true
		var first: int = units.entries.keys()[0]
		BattleSinkFx.prime(self, units.unit_point(first))
	if not _board_primed and not units.entries.is_empty():
		_board_primed = true
		var anchor: int = units.entries.keys()[0]
		_prime_boarding(units.unit_point(anchor))
	_try_prime_damage()
	for uid: int in _damage.keys():
		if not units.has_unit(uid):
			_drop_damage(uid)
	for uid: int in units.entries:
		var entry: BattleUnitLayer.Entry = units.entries[uid]
		if entry.sinking or entry.max_durability <= 0:
			continue
		var percent_x100: int = entry.durability * 100
		var smoke: bool = percent_x100 < entry.max_durability * smoke_percent
		var fire: bool = percent_x100 < entry.max_durability * fire_percent
		# 受损外观：耐久低于 wear_from% 起焦黑斑块由少到多，到 0 时最重。
		var ratio: float = float(entry.durability) / entry.max_durability
		units.set_wear(
			uid, clampf((wear_from / 100.0 - ratio) / maxf(wear_from / 100.0, 0.01), 0.0, 1.0)
		)
		var slots: Dictionary = _damage.get(uid, {})
		_loop(slots, "damage_smoke", smoke, entry, Vector3(-0.12, 0.45, 0.0))
		_loop(slots, "fire", fire, entry, Vector3(0.1, 0.28, 0.05))
		if slots.is_empty():
			_damage.erase(uid)
		else:
			_damage[uid] = slots


func damage_effects(uid: int) -> Array[String]:
	var result: Array[String] = []
	for key: String in _damage.get(uid, {}):
		result.append(key)
	return result


func _loop(
	slots: Dictionary, key: String, wanted: bool, entry: BattleUnitLayer.Entry, at: Vector3
) -> void:
	# 船沉没、单位层重建时挂在船身下的特效已随之释放；释放的实例不能赋给带类型变量。
	var held: Variant = slots.get(key)
	var existing: Node3D = null
	if is_instance_valid(held):
		existing = held
	if wanted and existing == null:
		var node: Node3D = null
		if _particles != null:
			_particles.wind = terrain.wind_vector() if terrain != null else Vector2.ZERO
			var seed_value: int = hash(Vector2i(entry.uid, key.length()))
			node = (
				_particles.damage_smoke(seed_value)
				if key == "damage_smoke"
				else _particles.fire(seed_value)
			)
			# 着火是多层容器（火苗、火上暗烟、火星），各层一起调速、预热。
			for emitter: CPUParticles3D in BattleFxParticles.emitters_of(node):
				emitter.speed_scale = maxf(animation_speed, 0.0)
				emitter.preprocess = emitter.lifetime
		else:
			node = _sprite(key, 1.0)
		node.position = at * projection.cell_size
		entry.root.add_child(node)
		node.set_meta(&"loop", true)
		slots[key] = node
	elif not wanted and slots.has(key):
		if existing != null:
			existing.queue_free()
		slots.erase(key)


func _drop_damage(uid: int) -> void:
	var slots: Dictionary = _damage.get(uid, {})
	for key: String in slots:
		var node: Variant = slots[key]
		if is_instance_valid(node):
			var live: Node = node
			live.queue_free()
	_damage.erase(uid)


## 炮弹：抛物线飞到落点，落点按命中与否放木屑或水柱。
func _fly(
	start: Vector3, landing: Vector3, hit: bool, target: int = -1, landed: Callable = Callable()
) -> void:
	var ball: Sprite3D = _sprite("cannonball", 1.0)
	add_child(ball)
	var cells: float = maxf(1.0, start.distance_to(landing) / projection.cell_size)
	var seconds: float = _scaled(flight_per_cell * cells)
	var height: float = arc_cells * projection.cell_size * minf(1.0, cells / 4.0)
	var arc: Callable = func(weight: float) -> void:
		ball.position = start.lerp(landing, weight) + Vector3(0.0, sin(weight * PI) * height, 0.0)
	# 补间挂在炮弹上：炮弹随画面释放时补间一起停，回调不会拿到已释放的炮弹。
	var tween: Tween = ball.create_tween()
	tween.tween_method(arc, 0.0, 1.0, seconds)
	await tween.finished
	if not is_instance_valid(ball):
		return
	ball.queue_free()
	if landed.is_valid():
		landed.call()
	if hit:
		_spawn("hit_debris", landing + Vector3(0.0, projection.cell_size * 0.2, 0.0), 1.0)
		_shake(target)
		var smoke_at: Vector3 = landing + Vector3(0.0, projection.cell_size * 0.15, 0.0)
		if _particles != null:
			var away: Vector2 = Vector2(landing.x - start.x, landing.z - start.z).normalized()
			_burst(_particles.cannon_smoke(away, 0.7, hash(landing)), smoke_at)
		else:
			_spawn("cannon_smoke", smoke_at, 0.7, 0.5)
	else:
		_splash(landing, target)


## 镜头跟随：zoom > 0 时向 point 偏（相对当前焦点的 follow_lean 比例，限 follow_max_cells 格），正交视野乘 zoom；
## zoom 为 0 时回位。补间 0.35 秒（按演出速度），只动镜头偏移，不改规则视窗焦点。
func _lean(point: Vector3, zoom: float) -> void:
	var rig: Hd2dCameraRig = _rig()
	if rig == null or follow_lean <= 0.0 or animation_speed <= 0.0:
		return
	if _follow_size <= 0.0:
		_follow_size = rig.ortho_size
	var offset: Vector3 = Vector3.ZERO
	var size: float = _follow_size
	if zoom > 0.0:
		offset = (point - rig.focus) * follow_lean
		offset.y = 0.0
		offset = offset.limit_length(follow_max_cells * projection.cell_size)
		size = _follow_size * zoom
	if _follow_tween != null and _follow_tween.is_valid():
		_follow_tween.kill()
	# 补间挂在镜头支架上（回调捕获 rig），支架先释放时补间随之停。
	_follow_tween = rig.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_follow_tween.tween_property(rig, "shake_offset", offset, _scaled(0.35))
	_follow_tween.parallel().tween_method(
		func(value: float) -> void:
			rig.ortho_size = value
			rig.focus_on(rig.focus),
		rig.ortho_size,
		size,
		_scaled(0.35)
	)


func _rig() -> Hd2dCameraRig:
	var node: Node = get_parent()
	while node != null and not node is Hd2dStage:
		node = node.get_parent()
	return (node as Hd2dStage).rig if node != null else null


## 命中时目标船短促横抖（hit_shake 格，约 0.3 秒衰减到零），只动画面，不改船只层记录的位置。
func _shake(target: int) -> void:
	if hit_shake <= 0.0 or animation_speed <= 0.0 or not units.entries.has(target):
		return
	var entry: BattleUnitLayer.Entry = units.entries[target]
	if entry.busy or entry.sinking or not is_instance_valid(entry.root):
		return
	entry.busy = true
	var home: Vector3 = entry.root.position
	var side: Vector3 = Vector3(projection.cell_size * hit_shake, 0.0, 0.0)
	# 补间挂在船节点上：抖动中船被击沉移除时补间随之释放，不再写已释放的节点。
	var tween: Tween = entry.root.create_tween()
	for step: int in 4:
		var sign_value: float = 1.0 if step % 2 == 0 else -1.0
		tween.tween_property(
			entry.root, "position", home + side * sign_value * (1.0 - step * 0.25), _scaled(0.06)
		)
	tween.tween_property(entry.root, "position", home, _scaled(0.06))
	await tween.finished
	if units.entries.get(target) == entry and not entry.sinking:
		entry.busy = false


## 落水水花（美术 10-25 第二轮）：水柱 splash（底边贴水面）与落水圈 splash_ring（平贴水面，锚点 center_flat）
## 同一时刻起播、按各自帧数同步推进。尺寸按清单：splash 的 height_ship 为水柱高占船高的比例，splash_ring 的
## width_cells 为落水圈宽（格）；没写时按原来的像素比例。lift_cells 为离落点的上移（格，默认 0.25），
## fade_frames 为水柱最后几帧线性淡出。
## 没有落水圈图时只放水柱。target 为被瞄准的船（船高按它算）。
func _splash(landing: Vector3, target: int) -> void:
	var entry: Dictionary = _entry("splash")
	var lift: float = Hd2dSceneDesc.number(entry, "lift_cells", 0.25) * projection.cell_size
	# fade_frames：最后几帧淡出（美术 10-26：最后的泡沫堆不透明，播完直接消失像一块硬边白板）。
	var frames: int = sheet("splash")["frames"]
	var fade: float = clampf(
		Hd2dSceneDesc.number(entry, "fade_frames", 0.0) / maxi(1, frames), 0.0, 1.0
	)
	var column: Sprite3D = _spawn("splash", landing + Vector3(0.0, lift, 0.0), 1.0, fade)
	var size: Vector2i = sheet("splash")["size"]
	var ratio: float = Hd2dSceneDesc.number(entry, "height_ship", 0.0)
	if ratio > 0.0 and size.y > 0:
		var height: float = units.unit_height(target) if units != null else projection.cell_size
		column.pixel_size = ratio * height / size.y
	if resolver == null or resolver.asset_path(&"hd2d:fx:splash_ring", &"hd2d").is_empty():
		return
	var ring_entry: Dictionary = _entry("splash_ring")
	var ring: Sprite3D = _spawn("splash_ring", landing + Vector3(0.0, 0.02, 0.0), 1.0)
	var ring_size: Vector2i = sheet("splash_ring")["size"]
	var width: float = Hd2dSceneDesc.number(ring_entry, "width_cells", 0.0)
	if width > 0.0 and ring_size.x > 0:
		ring.pixel_size = width * projection.cell_size / ring_size.x


## 一次性序列帧：在 point 播放 key 一遍后释放。scale 为相对规格的缩放；fade 为最后几帧淡出比例。
func _spawn(
	key: String, point: Vector3, scale_factor: float, fade: float = 0.0, billboard: bool = true
) -> Sprite3D:
	var sprite: Sprite3D = _sprite(key, scale_factor, billboard)
	sprite.position = point
	add_child(sprite)
	var frames: int = sprite.hframes
	var fps: float = sprite.get_meta(&"fps", FPS)
	var seconds: float = _scaled(frames / fps)
	var play: Callable = func(weight: float) -> void:
		sprite.frame = mini(frames - 1, int(weight * frames))
		if fade > 0.0:
			# meta alpha：调用方给的峰值不透明度（沉没漩涡 sink.vortex_alpha）。
			var peak: float = sprite.get_meta(&"alpha", 1.0)
			sprite.modulate.a = clampf((1.0 - weight) / fade, 0.0, 1.0) * peak
	# 补间挂在序列帧精灵上，精灵先被释放时补间随之停。
	var tween: Tween = sprite.create_tween()
	tween.tween_method(play, 0.0, 1.0, seconds)
	tween.tween_callback(sprite.queue_free)
	return sprite


## 一次性粒子（单个发射器或容器）：放在 point 发射一轮，最长的寿命结束后释放（动画速度按 animation_speed）。
func _burst(node: Node3D, point: Vector3) -> void:
	var started: int = FrameLog.begin()
	_particles.wind = terrain.wind_vector() if terrain != null else Vector2.ZERO
	node.position = point
	add_child(node)
	if not is_inside_tree():
		node.queue_free()
		return
	var longest: float = 0.0
	for emitter: CPUParticles3D in BattleFxParticles.emitters_of(node):
		emitter.speed_scale = maxf(animation_speed, 0.0001)
		emitter.emitting = true
		longest = maxf(longest, emitter.lifetime)
	get_tree().create_timer(_scaled(longest) + 0.2).timeout.connect(node.queue_free)
	FrameLog.lap(&"battle_fx_burst", started)


## 世界水平方向 heading 在 point 处投到画面上的角度（度，0 朝右、顺时针为正，即公告板粒子的转角约定）；
## 没有镜头时按俯视（世界 x 朝右、z 朝下）。
func _screen_angle(point: Vector3, heading: Vector2) -> float:
	var delta: Vector2 = heading
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		var tip: Vector3 = point + Vector3(heading.x, 0.0, heading.y)
		delta = camera.unproject_position(tip) - camera.unproject_position(point)
	return rad_to_deg(atan2(delta.y, delta.x))


func _sprite(key: String, scale_factor: float, billboard: bool = true) -> Sprite3D:
	var data: Dictionary = sheet(key)
	var sprite: Sprite3D = Sprite3D.new()
	sprite.name = key
	sprite.texture = data["texture"]
	sprite.hframes = data["frames"]
	sprite.pixel_size = projection.cell_size / PIXELS_PER_CELL * scale_factor * fx_scale
	# 美术特效是平滑画法（不是像素风），线性过滤；程序帧保持最近邻。
	var art: bool = data["art"]
	sprite.texture_filter = (
		BaseMaterial3D.TEXTURE_FILTER_LINEAR if art else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	)
	var fps: float = data["fps"]
	sprite.set_meta(&"fps", fps)
	sprite.shaded = false
	sprite.double_sided = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var anchor: String = data["anchor"]
	# 锚点 center_flat：平贴水面（落水圈），不做公告板。
	if billboard and anchor != "center_flat":
		sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	else:
		sprite.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	# 锚点 bottom_center：序列帧底边对齐落点（水柱、火焰从水面、甲板长出来）；平放的漩涡居中。
	sprite.centered = true
	var size: Vector2i = data["size"]
	if billboard and anchor == "bottom_center":
		sprite.offset = Vector2(0.0, size.y * 0.5)
	return sprite


func _try_prime_damage() -> void:
	if _damage_primed or units == null or units.entries.is_empty():
		return
	if _damage_primer != null and is_instance_valid(_damage_primer):
		return
	_damage_primer = null
	var anchor: int = units.entries.keys()[0]
	_damage_primer = RIG_DAMAGE.prime(self, units.unit_point(anchor), _on_damage_primed)


func _on_damage_primed() -> void:
	_damage_primed = true
	_damage_primer = null


func _clear_damage_primer() -> void:
	if _damage_primer != null and is_instance_valid(_damage_primer):
		_damage_primer.queue_free()
	_damage_primer = null


## 循环特效逐帧推进（冒烟、着火挂在船上）。
func _process(delta: float) -> void:
	_try_prime_damage()
	var speed: float = delta * maxf(animation_speed, 0.0)
	for uid: int in _damage:
		var slots: Dictionary = _damage[uid]
		for key: String in slots:
			var held: Variant = slots[key]
			if not is_instance_valid(held):
				continue
			var node: Node3D = held
			var particles: Array[CPUParticles3D] = BattleFxParticles.emitters_of(node)
			if not particles.is_empty():
				for emitter: CPUParticles3D in particles:
					emitter.speed_scale = maxf(animation_speed, 0.0)
				continue
			var sprite: Sprite3D = node
			var before: float = sprite.get_meta(&"progress", 0.0)
			var fps: float = sprite.get_meta(&"fps", FPS)
			var progress: float = before + speed * fps
			sprite.set_meta(&"progress", progress)
			sprite.frame = int(progress) % sprite.hframes


func _scaled(seconds: float) -> float:
	return seconds / maxf(animation_speed, 0.0001)


func _wait(seconds: float) -> void:
	if animation_speed > 0.0 and is_inside_tree():
		await get_tree().create_timer(_scaled(seconds)).timeout


## 画面散列：只由事件双方编号决定，不抽规则随机。
## 未命中的落点（相对目标船中心，世界单位）：沿船长方向在 ±MISS_SPREAD 格内随机，横向离船身中线至少
## 半个船宽再加 MISS_CLEARANCE 格（美术 10-25 核对：落点太近时水花回落的白沫压在船身侧面）。
static func miss_offset(
	rng: RandomNumberGenerator, forward: Vector2, half_beam: float, cell: float
) -> Vector3:
	var along: float = rng.randf_range(-MISS_SPREAD, MISS_SPREAD) * cell
	var near: float = half_beam + MISS_CLEARANCE * cell
	var across: float = rng.randf_range(
		near, maxf(near, MISS_SPREAD * cell) + MISS_CLEARANCE * cell
	)
	if rng.randf() < 0.5:
		across = -across
	var side: Vector2 = Vector2(-forward.y, forward.x)
	var flat: Vector2 = forward * along + side * across
	return Vector3(flat.x, 0.0, flat.y)


## 落点（相对船中心）是否在船身范围内：在船身范围内的按命中放木屑，不放水花。
static func inside_hull(offset: Vector3, forward: Vector2, length: float, half_beam: float) -> bool:
	var flat: Vector2 = Vector2(offset.x, offset.z)
	var side: Vector2 = Vector2(-forward.y, forward.x)
	return absf(flat.dot(forward)) <= length * 0.5 and absf(flat.dot(side)) <= half_beam


static func _visual_rng(first: int, second: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(first, second))
	return rng
