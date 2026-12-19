# gdlint: disable=max-public-methods
# hd2d.md §5：地图人物公告板。按“动作 × 方向”经 ArtResolver.resolve_frames 取帧序列
# （主角 original:person:{n}:{state}:{dir}，NPC hd2d:npc:{r}:{role}:{state}:{dir}），
# walk、run 的帧号由 Hd2dSpriteAnimator 按移动距离决定；缺序列时 run → walk → idle 依次退让，全缺时用程序剪影。
# hd2d-character-walk.md E4：idle 按时间轮帧（条目可给 frame_durations 让极限帧多停）；
# E5：停步先在最近的双脚着地帧停 SETTLE_SECONDS 再切 idle（条目可给 rest_frames）。
# 重做帧（行走专项，用户 2026-11-10 看 v8 录像：“可以，推广”）：条目带 fps（固定帧率）与 contact_frames、
# transition_frames 时按固定帧率换帧、换朝向或换动作从第 0 帧重播、起伏画在帧里（代码不再抬高）、停在触地帧时
# 先落后面最近的过渡帧再切 idle；条目的 gait 段给朝向偏置、播 run 的速度门槛与过渡帧停留秒数（角色 manifest 的 gait）。
# 没带这些字段的旧帧（没重做的主角、路人）照旧按丙的规则（下面的静态开关）。
# dress()（E1、E2、E7）：换用人物材质（朝主镜头投影、原色与受光混合）并挂脚下接触影。
# 贴图密度按条目的 pixels_per_meter（城市镜头 D 档起正式帧为 32，用户 2026-10-25 选定），缺省与剪影按 64；
# 运动量 distance_per_cycle_px 与 advance() 的像素都按每米 64 个单位计，与贴图密度无关。
class_name Hd2dCharacter
extends Hd2dBillboard

## 帧序列没给每循环移动量时的默认值（每米 64 个单位）。
const DEFAULT_CYCLE_PX: float = 128.0
## idle 条目没给 frame_durations 时每帧的秒数。
const IDLE_FRAME_SECONDS: float = 0.25
## 停步时在双脚着地帧停留的秒数。
const SETTLE_SECONDS: float = 0.1
const AS_DRAWN: String = "as_drawn"
## 重做帧停在触地帧时，在后面过渡帧停留的缺省秒数（gait.settle_transition_s 可改）。
const SETTLE_TRANSITION_SECONDS: float = 0.08
const SPRITE_SHADER: Shader = preload("res://game/views/hd2d/common/hd2d_character_sprite.gdshader")
const OUTLINE_SHADER: Shader = preload(
	"res://game/views/hd2d/common/hd2d_character_outline.gdshader"
)
const XRAY_SHADER: Shader = preload("res://game/views/hd2d/common/hd2d_character_xray.gdshader")
## 接触影缺省：比单挑（宽 1.0、深 0.5、0.45）小而淡，与真投影叠加（D1）。
const CONTACT_SIZE: Vector2 = Vector2(0.8, 0.4)
const CONTACT_OPACITY: float = 0.28
## 原色份额缺省（D4 维持受光）。
const UNLIT_MIX: float = 0.3
## 俯角补偿（sprites.lean，2026-10-25 用户批准 stretch）：stretch 时竖直方向按 1 / cos(俯角) 拉伸主绘制，
## 抵消 44° 素材竖立后再被俯角压扁一次；off 不补偿。cos 的下限防止近乎垂直俯视时无限拉高。
const LEAN_DEFAULT: String = "stretch"
const MIN_COS_PITCH: float = 0.2
## 行走专项 B1（用户 2026-11-10：“人物精灵走动的效果太差”）的走路手感参数，对旧帧的 walk、run 生效（重做帧按条目）。
## 缺省为用户选定的方案丙（2026-11-10：“看起都是丙比较好”）：换帧上限 1.6、起伏 1 像素、帧等分，步幅不放大。
## 换帧频率上限（每秒循环数，0 不限）：速度快时腿不再倒腾，接受轻微滑步。
static var walk_cycle_cap_hz: float = 1.6
## 每循环移动量的倍数（步幅放大，换帧随之变慢）。
static var walk_stride_scale: float = 1.0
## 上下起伏（贴图像素）：离双脚着地帧至少一帧时整身抬高这么多；0 不起伏。
static var walk_bob_px: int = 1
## 为真时不用清单的 frame_weights，各帧等分一个循环。
static var walk_even_frames: bool = true
## 行走重启（用户 2026-11-22 晚批准、主导定）的两项引擎改动，默认关；新建人物时取这两个缺省。
## 逐角色开：角色 manifest 的 gait.motion_drive、gait.eight_directions 为真时 setup 打开（用户 11-23 定 D 路线，
## 若昂 run 8 向接入后若昂打开；其余角色没有 8 向帧，保持现行）。
## motion_drive：重做帧按实际位移换帧（起停、斜走都跟位移），走跑按实际速度判（steer_key）。
## eight_directions：速度方向落在有帧的斜向（Hd2dSpriteAnimator.DIRECTIONS8）上就取斜向，缺帧退回 4 方向。
static var motion_drive_default: bool = false
static var eight_directions_default: bool = false
var resolver: ArtResolver
## 稳定 ID 前缀，后接 ":{state}:{dir}"。
var base_id: String = ""
var fallback: Texture2D
var animator: Hd2dSpriteAnimator = Hd2dSpriteAnimator.new()
var motion_drive: bool = motion_drive_default
var eight_directions: bool = eight_directions_default
## 时钟倍率（视图的动画速度）：为 0 时 idle 停在第 0 帧、停步直接切 idle。
var time_scale: float = 1.0
## dress() 之后才有：人物材质与脚下接触影。
var sprite_material: ShaderMaterial
var xray_material: ShaderMaterial
var contact_shadow: MeshInstance3D
## dress() 按 sprites.lean 设定；为真时 _process 按当前镜头更新材质的 height_scale。
var lean_stretch: bool = false
## 城市主角材质顺序为人物、可选外轮廓、被挡时的剪影。
var _outline_material: ShaderMaterial
var _idle_clock: float = 0.0
var _hold_seconds: float = 0.0
var _height_scale: float = -1.0
var _sequences: Dictionary = {}
var _current: Dictionary = {}
## motion_drive：上次停步落在第几个并脚（_feet_together 的下标），下次起步从这里接着迈。
var _rest_side: int = 0


func setup(art: ArtResolver, id_prefix: String, placeholder: Texture2D) -> void:
	resolver = art
	base_id = id_prefix
	fallback = placeholder
	_sequences.clear()
	# 先 play 再读开关：读开关会把各方向条目缓存进 _sequences，先读会让 play 的“已在同方向 idle”判断提前返回。
	play(Hd2dSpriteAnimator.IDLE, animator.direction)
	apply_gait_switches()


## 按角色 gait 段开关 motion_drive、eight_directions（缺省取两个静态缺省值）。
func apply_gait_switches() -> void:
	var switches: Dictionary = _gait_of_any()
	motion_drive = motion_drive_default or Hd2dSceneDesc.flag(switches, "motion_drive", false)
	eight_directions = (
		eight_directions_default or Hd2dSceneDesc.flag(switches, "eight_directions", false)
	)


## 角色的 gait 段（manifest 顶层，经索引带在每个条目上）：取第一个有帧的待机、走、跑条目的。
func _gait_of_any() -> Dictionary:
	for state: StringName in [
		Hd2dSpriteAnimator.WALK, Hd2dSpriteAnimator.RUN, Hd2dSpriteAnimator.IDLE
	]:
		for direction: StringName in Hd2dSpriteAnimator.DIRECTIONS:
			var entry: Dictionary = declared_sequence(state, direction)
			if not entry.is_empty():
				return Hd2dSceneDesc.section(entry, "gait")
	return {}


## 预读 prefix 的待机、走路四个方向的帧序列：第一次转向、路人第一次出现时才在主线程解码建贴图，
## 走路会出几十到上百毫秒的长帧（P0 用户试玩“卡顿”）。ArtResolver 按文件缓存贴图，预读后各人物再取只核对文件。
static func warm(art: ArtResolver, prefix: String) -> void:
	if art == null or prefix.is_empty():
		return
	# RC-409：进港时主线程在城市后台搭建期间逐个预读人物帧，载入日志记下预读到哪一组（只在换港、换主角时调）。
	LoadTrace.stage("npc.warm %s" % prefix)
	# 城市连续行走播的是 run（主角速度 3.33 米/秒不低于跑的门槛），一并预读；斜向没有帧时 has_frames 为假。
	var states: Array[StringName] = [
		Hd2dSpriteAnimator.IDLE, Hd2dSpriteAnimator.WALK, Hd2dSpriteAnimator.RUN
	]
	for state: StringName in states:
		for direction: StringName in Hd2dSpriteAnimator.DIRECTIONS8:
			var id: StringName = StringName("%s:%s:%s" % [prefix, state, direction])
			if art.has_frames(id, &"hd2d"):
				art.resolve_frames(id, &"hd2d")


## 是否显示的是正式帧（不是程序剪影）。
func has_art() -> bool:
	return not _current.is_empty()


## 切换动作与方向；缺该动作时依次退到 walk、idle。已在同方向 idle 时不重启（不打断待机轮帧与停步落帧）。
func play(state: StringName, direction: StringName) -> void:
	if (
		state == Hd2dSpriteAnimator.IDLE
		and animator.state == Hd2dSpriteAnimator.IDLE
		and animator.direction == direction
		and _sequences.has("%s:%s" % [state, direction])
	):
		return
	_hold_seconds = 0.0
	if state != animator.state:
		_idle_clock = 0.0
	var chosen: StringName = state
	var diagonal: bool = not direction in Hd2dSpriteAnimator.DIRECTIONS
	var entry: Dictionary = (
		declared_sequence(state, direction) if diagonal else sequence(state, direction)
	)
	if entry.is_empty() and diagonal:
		# 斜向缺帧：走跑互借同一斜向（若昂只有 run 有 8 向，加速那一下判成 walk 时借 run），
		# 再退回 4 方向（左右优先）；待机只有 4 向，停在斜向时取左右。
		var other: StringName = (
			Hd2dSpriteAnimator.RUN if state == Hd2dSpriteAnimator.WALK else Hd2dSpriteAnimator.WALK
		)
		var borrowed: Dictionary = declared_sequence(other, direction)
		if state != Hd2dSpriteAnimator.IDLE and not borrowed.is_empty():
			chosen = other
			entry = borrowed
		else:
			direction = Hd2dSpriteAnimator.four_of(direction)
			entry = sequence(state, direction)
	# 只向“更慢”的动作退让：run → walk → idle；idle 缺图直接用剪影。
	var order: Array[StringName] = [
		Hd2dSpriteAnimator.RUN, Hd2dSpriteAnimator.WALK, Hd2dSpriteAnimator.IDLE
	]
	for retreat: StringName in order.slice(order.find(state) + 1):
		if not entry.is_empty():
			break
		chosen = retreat
		entry = sequence(retreat, direction)
	var changed: bool = chosen != animator.state or direction != animator.direction
	var carried: float = _carried_phase(chosen, entry) if changed else -1.0
	_current = entry
	animator.start(chosen, direction)
	if changed and chosen != Hd2dSpriteAnimator.IDLE and fixed_fps(entry) > 0.0:
		animator.distance_px = 0.0
	if entry.is_empty():
		animator.configure(1, DEFAULT_CYCLE_PX)
		set_pixels_per_meter(MODERN_PIXELS_PER_METER)
		show_texture(fallback)
		return
	var textures: Array = entry["textures"]
	var per_cycle: float = Hd2dSceneDesc.number(entry, "distance_per_cycle_px", DEFAULT_CYCLE_PX)
	var weights: Array[int] = frame_weights(entry)
	if chosen != Hd2dSpriteAnimator.IDLE:
		per_cycle *= maxf(0.1, walk_stride_scale)
		if walk_even_frames:
			weights.clear()
	animator.configure(
		textures.size(), per_cycle, rest_frames(entry, chosen, textures.size()), weights
	)
	if carried >= 0.0:
		animator.seek(carried)
	if chosen == Hd2dSpriteAnimator.IDLE:
		animator.frame = idle_frame_at(_idle_clock, frame_durations(entry, textures.size()))
	_show(animator.frame)


## motion_drive 的重做帧换动作、换朝向时接上的相位（用户 2026-11-24：走和跑“需要无缝切换”）：走跑互换按并脚帧
## 对应、着地脚不变，转向沿用原相位；从待机起步接着上次停步的并脚帧迈。其余情形 -1（照旧从第 0 帧）。
func _carried_phase(chosen: StringName, entry: Dictionary) -> float:
	if not motion_drive or chosen == Hd2dSpriteAnimator.IDLE or fixed_fps(entry) <= 0.0:
		return -1.0
	var to: Array[float] = _feet_together(entry)
	if animator.state == Hd2dSpriteAnimator.IDLE:
		return to[posmod(_rest_side, to.size())]
	if fixed_fps(_current) <= 0.0:
		return -1.0
	return Hd2dSpriteAnimator.map_phase(animator.phase(), _feet_together(_current), to)


## 条目的并脚（过渡帧）相位，升序。
static func _feet_together(entry: Dictionary) -> Array[float]:
	var textures: Array = entry["textures"]
	var result: Array[float] = []
	for value: Variant in _list(entry, "transition_frames"):
		if value is int or value is float:
			var index: float = value
			result.append(fposmod(index / maxf(1.0, textures.size()), 1.0))
	result.sort()
	return result


## 精灵移动了 delta_px 个单位（每米 64 个，与贴图密度无关）；seconds 为这段移动用的秒数（给了且设了
## walk_cycle_cap_hz 时，换帧按每秒不超过这么多个循环推进）。
func advance(delta_px: float, seconds: float = -1.0) -> void:
	var fps: float = fixed_fps(_current)
	if fps > 0.0 and animator.state != Hd2dSpriteAnimator.IDLE:
		# 重做帧：固定帧率，与走得多快无关（一帧走 distance_per_cycle_px ÷ 帧数）；motion_drive 时按实际位移。
		if seconds >= 0.0 and not motion_drive:
			delta_px = (
				fps * seconds * animator.distance_per_cycle_px / maxi(1, animator.frame_count)
			)
	elif walk_cycle_cap_hz > 0.0 and seconds >= 0.0 and not as_drawn(_current):
		delta_px = minf(delta_px, walk_cycle_cap_hz * animator.distance_per_cycle_px * seconds)
	_show(animator.advance(delta_px))


## 停步：落到离当前相位最近的双脚着地帧，停 SETTLE_SECONDS 后切到当前方向的 idle。
func settle() -> void:
	if animator.state != Hd2dSpriteAnimator.IDLE and fixed_fps(_current) > 0.0:
		_settle_redo()
		return
	var rest: Texture2D = null
	var baseline: float = -1.0
	if animator.state != Hd2dSpriteAnimator.IDLE and not _current.is_empty():
		var textures: Array = _current["textures"]
		rest = textures[posmod(animator.settle(), textures.size())]
		baseline = Hd2dSceneDesc.number(_current, "baseline_px", -1.0)
	play(Hd2dSpriteAnimator.IDLE, animator.direction)
	if rest != null and time_scale > 0.0:
		_hold_seconds = SETTLE_SECONDS
		_apply_density()
		show_texture(rest, baseline)


## 重做帧停步：停在触地帧（contact_frames）时先换后面最近的过渡帧（transition_frames），停
## gait.settle_transition_s 秒再切 idle；其他帧直接切 idle。motion_drive 时取前后最近的过渡帧，不跨半个循环。
func _settle_redo() -> void:
	var textures: Array = _current["textures"]
	var frame: int = posmod(animator.frame, textures.size())
	var contacts: Array = _list(_current, "contact_frames")
	var transitions: Array = _list(_current, "transition_frames")
	var hold: Texture2D = null
	if motion_drive:
		hold = _nearest_feet_together(frame, textures)
	elif contacts.has(frame) or contacts.has(float(frame)):
		for ahead: int in range(1, textures.size() + 1):
			var next: int = posmod(frame + ahead, textures.size())
			if transitions.has(next) or transitions.has(float(next)):
				hold = textures[next]
				break
	var baseline: float = Hd2dSceneDesc.number(_current, "baseline_px", -1.0)
	var seconds: float = Hd2dSceneDesc.number(
		gait(), "settle_transition_s", SETTLE_TRANSITION_SECONDS
	)
	play(Hd2dSpriteAnimator.IDLE, animator.direction)
	if hold != null and time_scale > 0.0 and seconds > 0.0:
		_hold_seconds = seconds
		_apply_density()
		show_texture(hold, baseline)


## 离 frame 最近的并脚帧的贴图（一样近取后面的），并记住是第几个并脚；本来就在并脚帧上时为空。
func _nearest_feet_together(frame: int, textures: Array) -> Texture2D:
	var sides: Array[float] = _feet_together(_current)
	var count: int = textures.size()
	var best: int = frame
	var best_gap: int = count
	for side: int in sides.size():
		var index: int = roundi(sides[side] * count)
		var ahead: int = posmod(index - frame, count)
		var gap: int = mini(ahead, count - ahead)
		if gap < best_gap or (gap == best_gap and ahead == gap):
			best = index
			best_gap = gap
			_rest_side = side
	return textures[best] if best != frame else null


## 条目是否重做帧：带正的 fps 与过渡帧表时返回 fps，否则 0（按旧帧的距离驱动）。
static func fixed_fps(entry: Dictionary) -> float:
	var fps: float = Hd2dSceneDesc.number(entry, "fps", 0.0)
	if fps <= 0.0 or _list(entry, "transition_frames").is_empty():
		return 0.0
	return fps


## 条目写了 motion: as_drawn 的帧照画的样子走（红纱丽路人，主导 2026-11-24）：落脚高低与步幅已画在帧里，
## 不加代码起伏，换帧完全跟位移、不受 walk_cycle_cap_hz 限制。
static func as_drawn(entry: Dictionary) -> bool:
	return Hd2dSceneDesc.text(entry, "motion", "") == AS_DRAWN


## 角色的行走参数（manifest 的 gait 段，经索引带在每个条目上）：取 walk 的条目，没有时为空。
func gait() -> Dictionary:
	var entry: Dictionary = declared_sequence(Hd2dSpriteAnimator.WALK, animator.direction)
	if entry.is_empty():
		entry = _current
	return Hd2dSceneDesc.section(entry, "gait")


## 朝向偏置（Hd2dCityWalker.facing_side_bias）：重做帧角色的 gait.facing_side_bias，旧帧为 -1（按滞回）。
func facing_side_bias() -> float:
	var walk: Dictionary = declared_sequence(
		Hd2dSpriteAnimator.WALK, Hd2dSpriteAnimator.DIRECTIONS[0]
	)
	if fixed_fps(walk) <= 0.0:
		return -1.0
	return Hd2dSceneDesc.number(gait(), "facing_side_bias", -1.0)


## 以 speed（米/秒）移动时播的动作：重做帧有 run、且速度不低于 gait.run_min_speed_mps 时播 run，否则 walk。
func move_state(speed: float, direction: StringName) -> StringName:
	var run: Dictionary = declared_sequence(Hd2dSpriteAnimator.RUN, direction)
	if fixed_fps(run) > 0.0:
		var threshold: float = Hd2dSceneDesc.number(gait(), "run_min_speed_mps", -1.0)
		if threshold >= 0.0 and speed >= threshold:
			return Hd2dSpriteAnimator.RUN
	return Hd2dSpriteAnimator.WALK


## 城市连续行走本帧该播的“动作:朝向”，静止为空串。facing 为规则 4 向下标（-1 静止），velocity 为画面速度
## （米/秒，x 东、y 南），top_speed 为最高速度。开关都关时与改前相同：朝向取 4 向、走跑按 top_speed 判；
## motion_drive 时按实际速度判；eight_directions 时速度方向落在有帧的斜向上取斜向（缺帧退回 4 向）。
func steer_key(facing: int, velocity: Vector2, top_speed: float) -> String:
	if facing < 0:
		return ""
	var heading: StringName = Hd2dSpriteAnimator.direction_name(facing)
	if eight_directions and velocity.length() > 0.01:
		var eight: StringName = Hd2dSpriteAnimator.direction_from_vector(velocity)
		var known: bool = not declared_sequence(Hd2dSpriteAnimator.WALK, eight).is_empty()
		if known or not declared_sequence(Hd2dSpriteAnimator.RUN, eight).is_empty():
			heading = eight
	var speed: float = velocity.length() if motion_drive else top_speed
	# 已在跑、这一档仍是跑：点选到终点那一帧只走剩下的一点、速度变小，不为这一帧换成走。
	if motion_drive and animator.state == Hd2dSpriteAnimator.RUN:
		speed = maxf(speed, top_speed)
	return "%s:%s" % [move_state(speed, heading), heading]


## 按 steer_key 的结果换动作：空串停步（settle），否则播那个动作与朝向。
func steer(key: String) -> void:
	if key.is_empty():
		settle()
		return
	play(StringName(key.get_slice(":", 0)), StringName(key.get_slice(":", 1)))


## 按城市场景描述的 sprites 段换用人物材质并挂接触影：cast_shadow（缺省投影）、unlit_mix、lean（缺省 stretch）、
## pixel_aa、pixel_snap（缺省开）、
## contact_shadow.width_m / depth_m / opacity（不透明度 0 时不挂）。可重复调用。
func dress(sprites: Dictionary) -> void:
	if sprite_material == null:
		sprite_material = ShaderMaterial.new()
		sprite_material.shader = SPRITE_SHADER
		material_override = sprite_material
	sprite_material.set_shader_parameter("sprite_texture", texture)
	sprite_material.set_shader_parameter(
		"unlit_mix", clampf(Hd2dSceneDesc.number(sprites, "unlit_mix", UNLIT_MIX), 0.0, 1.0)
	)
	lean_stretch = Hd2dSceneDesc.text(sprites, "lean", LEAN_DEFAULT) == "stretch"
	# 描边闪动修正（着色器注释）：像素画抗锯齿取样与原点对齐屏幕像素，缺省都开。
	sprite_material.set_shader_parameter("pixel_aa", Hd2dSceneDesc.flag(sprites, "pixel_aa", true))
	sprite_material.set_shader_parameter(
		"pixel_snap", Hd2dSceneDesc.flag(sprites, "pixel_snap", true)
	)
	_update_height_scale()
	if _outline_material != null:
		_sync_outline()
	if xray_material != null:
		xray_material.set_shader_parameter(
			"pixel_snap", sprite_material.get_shader_parameter("pixel_snap")
		)
	cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if Hd2dSceneDesc.flag(sprites, "cast_shadow", true)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	var contact: Dictionary = Hd2dSceneDesc.section(sprites, "contact_shadow")
	var size: Vector2 = Vector2(
		Hd2dSceneDesc.number(contact, "width_m", CONTACT_SIZE.x),
		Hd2dSceneDesc.number(contact, "depth_m", CONTACT_SIZE.y)
	)
	var opacity: float = Hd2dSceneDesc.number(contact, "opacity", CONTACT_OPACITY)
	if contact_shadow != null:
		contact_shadow.free()
		contact_shadow = null
	if opacity > 0.0 and size.x > 0.0 and size.y > 0.0:
		contact_shadow = Hd2dIndexedSprite.blob_shadow(size, opacity)
		add_child(contact_shadow)


## 仅由城市主角换人时调用，按角色清单在本体和遮挡剪影之间插入或卸下外轮廓。
func apply_map_outline() -> void:
	if sprite_material == null:
		return
	var enabled: bool = Hd2dSceneDesc.flag(_gait_of_any(), "map_outline", false)
	if enabled and _outline_material == null:
		_outline_material = ShaderMaterial.new()
		_outline_material.shader = OUTLINE_SHADER
		_sync_outline()
		_outline_material.next_pass = sprite_material.next_pass
		sprite_material.next_pass = _outline_material
	elif not enabled and _outline_material != null:
		sprite_material.next_pass = _outline_material.next_pass
		_outline_material.next_pass = null
		_outline_material = null


## 初始化或换装时对齐本体。之后只在换帧、镜头俯角改变时同步相应参数。
func _sync_outline() -> void:
	_outline_material.set_shader_parameter("sprite_texture", texture)
	_outline_material.set_shader_parameter("height_scale", height_scale())
	for key: StringName in [&"pixel_snap", &"pixel_aa"]:
		_outline_material.set_shader_parameter(key, sprite_material.get_shader_parameter(key))


## 被房子、树挡住时透出剪影（RC-073 复看，hd2d_character_xray.gdshader）；未 dress 时不做。
func set_xray(enabled: bool) -> void:
	if sprite_material == null:
		return
	if enabled and xray_material == null:
		xray_material = ShaderMaterial.new()
		xray_material.shader = XRAY_SHADER
		xray_material.render_priority = 1
		xray_material.set_shader_parameter("sprite_texture", texture)
		xray_material.set_shader_parameter("height_scale", maxf(_height_scale, 1.0))
		xray_material.set_shader_parameter(
			"pixel_snap", sprite_material.get_shader_parameter("pixel_snap")
		)
	var tail: ShaderMaterial = _outline_material if _outline_material != null else sprite_material
	tail.next_pass = xray_material if enabled else null


## 受光混合的调色（光照预设 sprite_tint）；未 dress 时不做。
func set_sprite_tint(tint: Color) -> void:
	if sprite_material != null:
		sprite_material.set_shader_parameter("unlit_tint", tint)


## 换帧时人物材质跟着换贴图（材质取代了 Sprite3D 内建材质，贴图要自己传）。
func show_texture(value: Texture2D, baseline_px: float = -1.0) -> void:
	super.show_texture(value, baseline_px)
	if sprite_material != null:
		sprite_material.set_shader_parameter("sprite_texture", value)
	if _outline_material != null:
		_outline_material.set_shader_parameter("sprite_texture", value)
	if xray_material != null:
		xray_material.set_shader_parameter("sprite_texture", value)


## 停步落帧倒计时与 idle 按时间轮帧；walk、run 仍按距离由 advance 推进。
func _process(delta: float) -> void:
	_update_height_scale()
	if _hold_seconds > 0.0:
		_hold_seconds -= delta * time_scale
		if _hold_seconds <= 0.0:
			_hold_seconds = 0.0
			_show(animator.frame)
		return
	if animator.state != Hd2dSpriteAnimator.IDLE or _current.is_empty() or time_scale <= 0.0:
		return
	var textures: Array = _current["textures"]
	if textures.size() <= 1:
		return
	_idle_clock += delta * time_scale
	var next: int = idle_frame_at(_idle_clock, frame_durations(_current, textures.size()))
	if next != animator.frame:
		animator.frame = next
		_show(next)


## 俯角补偿的竖直倍数：1 / cos(俯角)，cos 取镜头前向在水平面上的长度；没有镜头时为 1。
static func stretch_scale(camera: Camera3D) -> float:
	if camera == null:
		return 1.0
	var forward: Vector3 = -camera.global_transform.basis.z.normalized()
	return 1.0 / maxf(Vector2(forward.x, forward.z).length(), MIN_COS_PITCH)


## 主绘制时当前帧贴图整张画布在屏幕上的矩形（UV，0–1，左上到右下）：按着色器的朝向（只绕竖轴朝主镜头）
## 与竖直倍数投影左上、右下两角，原点对齐的半像素偏移忽略。移轴的人物免模糊用它把屏幕坐标换到贴图坐标。
func screen_quad(camera: Camera3D, size: Vector2) -> Rect2:
	if texture == null or camera == null or size.x <= 0 or size.y <= 0:
		return Rect2()
	var right: Vector3 = Vector3.UP.cross(camera.global_basis.z).normalized()
	var up: Vector3 = Vector3.UP * height_scale()
	var left_m: float = offset.x * pixel_size
	var right_m: float = (offset.x + texture.get_width()) * pixel_size
	var bottom_m: float = offset.y * pixel_size
	var top_m: float = (offset.y + texture.get_height()) * pixel_size
	var top_left: Vector3 = global_position + right * left_m + up * top_m
	var bottom_right: Vector3 = global_position + right * right_m + up * bottom_m
	if camera.is_position_behind(top_left) or camera.is_position_behind(bottom_right):
		return Rect2()
	var start: Vector2 = camera.unproject_position(top_left) / size
	var end: Vector2 = camera.unproject_position(bottom_right) / size
	return Rect2(start, end - start)


## 主绘制当前的竖直倍数（不拉伸或还没算过时为 1）；城市视图据此把挂牌淡出的圆心放到拉伸后的头部。
func height_scale() -> float:
	return _height_scale if _height_scale > 0.0 else 1.0


## 主绘制的竖直倍数随镜头更新（俯角可变的场景跟着算）；阴影绘制在着色器里不乘，影子按原高。
func _update_height_scale() -> void:
	if sprite_material == null:
		return
	var value: float = 1.0
	if lean_stretch and is_inside_tree():
		value = stretch_scale(get_viewport().get_camera_3d())
	if not is_equal_approx(_height_scale, value):
		_height_scale = value
		sprite_material.set_shader_parameter("height_scale", value)
		if _outline_material != null:
			_outline_material.set_shader_parameter("height_scale", value)
		if xray_material != null:
			xray_material.set_shader_parameter("height_scale", value)


## 是否正停在停步落帧上（还没切到 idle 帧）。
func is_settling() -> bool:
	return _hold_seconds > 0.0


## 双脚着地帧：条目给了 rest_frames 用它；否则偶数帧且不少于 4 帧的 walk、run 取首帧与半程帧，其余取首帧。
## 缺省的“首帧与半程帧”是假设（8 帧走路取 0、4），美术逐角色标注 rest_frames 后以标注为准（#535 A2）。
static func rest_frames(entry: Dictionary, state: StringName, count: int) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in _list(entry, "rest_frames"):
		if value is int or value is float:
			var number: float = value
			result.append(posmod(roundi(number), maxi(1, count)))
	if not result.is_empty():
		return result
	result.append(0)
	if state != Hd2dSpriteAnimator.IDLE and count >= 4 and count % 2 == 0:
		@warning_ignore("integer_division")
		result.append(count / 2)
	return result


## 各帧时长（秒）：条目的 frame_durations 与帧数一致且都为正时用它，否则每帧 IDLE_FRAME_SECONDS。
static func frame_durations(entry: Dictionary, count: int) -> Array[float]:
	var result: Array[float] = []
	var given: Array = _list(entry, "frame_durations")
	if given.size() == count:
		for value: Variant in given:
			var seconds: float = value if value is int or value is float else 0.0
			if seconds <= 0.0:
				result.clear()
				break
			result.append(seconds)
	if result.is_empty():
		for index: int in count:
			result.append(IDLE_FRAME_SECONDS)
	return result


## 每帧份额：条目的 frame_weights（整数）；缺或含非数时为空（等分），帧数是否一致由动画器核对。
static func frame_weights(entry: Dictionary) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in _list(entry, "frame_weights"):
		if not (value is int or value is float):
			result.clear()
			return result
		var weight: float = value
		result.append(roundi(weight))
	return result


## 条目里的数组字段；缺或不是数组时为空。
static func _list(entry: Dictionary, key: String) -> Array:
	var result: Array = []
	if entry.get(key) is Array:
		result = entry[key]
	return result


## 按时钟取帧：clock 秒落在循环里的哪一帧（各帧时长可不等）。
static func idle_frame_at(clock: float, durations: Array[float]) -> int:
	var total: float = 0.0
	for seconds: float in durations:
		total += seconds
	if durations.size() <= 1 or total <= 0.0:
		return 0
	var phase: float = fposmod(clock, total)
	for index: int in durations.size():
		if phase < durations[index]:
			return index
		phase -= durations[index]
	return durations.size() - 1


## 探测用：索引里声明过这个动作与方向才取（同 sequence），没声明的返回空、不记缺图（RC-370：站立路人只有朝下待机）。
## 没声明的不进 _sequences：真要播时 sequence 仍会记缺图。
func declared_sequence(state: StringName, direction: StringName) -> Dictionary:
	var key: String = "%s:%s" % [state, direction]
	if _sequences.has(key):
		return _sequences[key]
	if resolver == null or base_id.is_empty():
		return {}
	if not resolver.has_frames(StringName("%s:%s" % [base_id, key]), &"hd2d"):
		return {}
	return sequence(state, direction)


func sequence(state: StringName, direction: StringName) -> Dictionary:
	var key: String = "%s:%s" % [state, direction]
	if not _sequences.has(key):
		var found: Dictionary = {}
		if resolver != null and not base_id.is_empty():
			found = resolver.resolve_frames(StringName("%s:%s" % [base_id, key]), &"hd2d")
		_sequences[key] = found
	return _sequences[key]


func _show(frame: int) -> void:
	if _current.is_empty():
		return
	var textures: Array = _current["textures"]
	var image: Texture2D = textures[posmod(frame, textures.size())]
	_apply_density()
	show_texture(image, Hd2dSceneDesc.number(_current, "baseline_px", -1.0))
	if (
		walk_bob_px > 0
		and animator.state != Hd2dSpriteAnimator.IDLE
		and not _at_rest(frame)
		and fixed_fps(_current) <= 0.0
		and not as_drawn(_current)
	):
		offset.y += walk_bob_px


## frame 是否双脚着地帧（起伏时这几帧不抬高）。
func _at_rest(frame: int) -> bool:
	return animator.rest_frames.has(posmod(frame, animator.frame_count))


## 按当前帧序列条目的贴图密度设像素大小；条目没给时按 64 像素/米。
func _apply_density() -> void:
	set_pixels_per_meter(
		Hd2dSceneDesc.number(_current, "pixels_per_meter", MODERN_PIXELS_PER_METER)
	)
