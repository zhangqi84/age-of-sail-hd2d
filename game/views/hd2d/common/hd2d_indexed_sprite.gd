# gdlint: disable=max-public-methods
# 索引色帧序列播放器（单挑人物，hd2d-battle.md §4.3；hd2d.md §5 公告板）。
# 每个角色只有一张 L8 贴图（画布为全部动作帧相对锚点的并集），逐帧把当前帧的序号贴进画布再 update；
# 着色器按序号最近邻取 129×1 色板，序号 0 透明。内存里只存各帧压缩原文（动作包的 deflate 块或 PNG），播到哪帧解哪帧，
# 显存约为画布字节数加色板（若昂 721×405，约 0.28 MiB），内存约为压缩原文合计（若昂约 8 MiB）。
# 节点位置就是双脚接地中点（清单 anchor_rule）；播放速度按 speed 缩放，不影响规则（hd2d.md §8）。
# 钉脚（用户 2026-10-25）：近身攻击的步伐在视频帧里，清单逐帧给 pin（整帧平移，抵消着地脚的滑动）与 planted；
# 人物网格与影子按 pin 左右平移。play 可给身体前沿与刀尖的上限（离对手至少一段间隙、刀尖最多咬入一段），
# 超出的部分整段后撤，后撤量只在换脚帧（planted 为假）变化，着地脚不会被拖动。
class_name Hd2dIndexedSprite
extends Node3D
## 播到命中帧（清单 hit_frame，攻击动作伸到最远的一帧）。
signal hit_reached(state: StringName)
## 播到收招帧（清单 return_frame，姿态回到待机的一帧）。
signal returned(state: StringName)
## 不循环的动作播完最后一帧。
signal finished(state: StringName)

const SHADER: Shader = preload("res://game/views/hd2d/common/hd2d_indexed_sprite.gdshader")
const SHADOW_SHADER: Shader = preload("res://game/views/hd2d/common/hd2d_blob_shadow.gdshader")
## 脚下椭圆影子（用户 2026-10-22 定）：宽、深（米）与离地高度（避开与地面深度打架）。
const SHADOW_SIZE: Vector2 = Vector2(1.0, 0.5)
const SHADOW_LIFT: float = 0.01
const SHADOW_OPACITY: float = 0.45
## 单挑人物的身高（米）：按清单 height_px 换算每像素的米数（Q 版，与地图精灵同一头身比）。
const HEIGHT_METERS: float = 1.5
## 闪避后撤在最远处停留的帧数。
const DODGE_HOLD: int = 4
## 刀尖上限只管到命中帧之后这么多帧（0：劈落后的帧刀尖越过对手，否则整段后撤会让命中帧够不着）。
const TIP_HOLD: int = 0
## 动画速度倍率（设置里的动画速度）；0 时停在当前帧。
var speed: float = 1.0
var state: StringName = &""
var frame: int = -1
var facing_right: bool = true:
	set(value):
		facing_right = value
		_apply_facing()
var _sequences: Dictionary = {}
var _origin: Vector2i = Vector2i.ZERO
var _canvas: Image
var _texture: ImageTexture
var _palette: ImageTexture
var _material: ShaderMaterial
var _quad: QuadMesh
var _mesh: MeshInstance3D
var _shadow: MeshInstance3D
var _elapsed: float = 0.0
var _playing: bool = false
var _source_facing_right: bool = true
var _pixel_meters: float = 0.0
## 当前动作逐帧的后撤量（米，朝后为正）；没有前沿上限时为空。
var _retreat: PackedFloat32Array = PackedFloat32Array()
## 过渡段播完要接的动作（play_through）；空为没有。
var _then: StringName = &""
## 循环换段（单挑起手动作，duel-cards.md §12）：排队的循环在当前循环回到第 0 帧时接上；
## _hold 为接上后要在循环里停住的一段 [起始帧, 帧数]（没有专门素材时用待机冻结帧代替“停住呼吸”）。
var _next_loop: StringName = &""
var _next_hold: Vector2i = Vector2i(-1, 0)
var _hold: Vector2i = Vector2i(-1, 0)
var _shown: int = -1
## 当前循环已经播完几圈（跨圈即“回到第 0 帧”，一次跨过整圈也算）。
var _lap: int = 0


## 读入一个角色的动作（id 为 prefix + ":" + 动作键，如 original:person:0:duel:idle）。
## states 任何一个缺失都返回假且不建节点，视图退回占位；optional 里的动作索引里有才读（如受击过渡段）。
func load_sequences(
	resolver: ArtResolver,
	prefix: String,
	states: Array[StringName],
	optional: Array[StringName] = []
) -> bool:
	var loaded: Dictionary = {}
	for name: StringName in states:
		var sequence: Dictionary = resolver.resolve_palette_frames(StringName(prefix + ":" + name))
		if sequence.is_empty():
			return false
		loaded[name] = sequence
	for name: StringName in optional:
		var id: StringName = StringName(prefix + ":" + name)
		if resolver.has_frames(id):
			var extra: Dictionary = resolver.resolve_palette_frames(id)
			if not extra.is_empty():
				loaded[name] = extra
	if loaded.is_empty():
		return false
	_sequences = loaded
	var low: Vector2i = Vector2i(1 << 30, 1 << 30)
	var high: Vector2i = -low
	for sequence: Dictionary in _sequences.values():
		var offsets: Array[Vector2i] = sequence["offsets"]
		var sizes: Array[Vector2i] = sequence["sizes"]
		for index: int in offsets.size():
			low = low.min(offsets[index])
			high = high.max(offsets[index] + sizes[index])
	_origin = low
	var first: Dictionary = _sequences[states[0]]
	_canvas = Image.create_empty(high.x - low.x, high.y - low.y, false, Image.FORMAT_L8)
	_texture = ImageTexture.create_from_image(_canvas)
	var palette: Image = first["palette"]
	_palette = ImageTexture.create_from_image(palette)
	_source_facing_right = first["facing"] != "left"
	var height: float = first["height_px"]
	_pixel_meters = HEIGHT_METERS / maxf(1.0, height)
	_build_mesh()
	return true


func has_state(name: StringName) -> bool:
	return _sequences.has(name)


## 从头播放一个动作；循环动作一直播，不循环的播完停在最后一帧并发 finished。
## front_limit、tip_limit 为身体前沿、刀尖离锚点的上限（米，朝前为正）；超出时按 _plan_retreat 后撤。
## back 为闪避时额外的后撤距离（米），按 _dodge_curve 在架势帧达到最大、收招帧前回到原位。
## from 为起播帧（踹的前几帧是上步，可以跳过；默认从头）。
## advance_max 大于 0 时（踹）：命中帧刀尖（靴尖）够不到 advance_to 就补前送，最多 advance_max 米，
## 按 _step_curve 只在迈步的帧里送、收脚迈回的帧里退。
func play(
	name: StringName,
	front_limit: float = INF,
	tip_limit: float = INF,
	back: float = 0.0,
	from: int = 0,
	advance_max: float = 0.0,
	advance_to: float = INF
) -> void:
	if not _sequences.has(name):
		return
	var sequence: Dictionary = _sequences[name]
	_retreat = _plan_retreat(sequence, front_limit, tip_limit)
	if back > 0.0:
		_retreat = _dodge_curve(sequence, back)
	var frames: Array = sequence["frames"]
	var start: int = clampi(from, 0, maxi(frames.size() - 1, 0))
	var advance: float = 0.0
	if advance_max > 0.0 and not is_inf(advance_to):
		var reaches: Array[int] = sequence.get("reaches", [] as Array[int])
		var hit: int = sequence.get("hit_frame", -1)
		if hit >= 0 and hit < reaches.size():
			advance = clampf(advance_to - reaches[hit] * _pixel_meters, 0.0, advance_max)
	if advance > 0.0:
		var forward: PackedFloat32Array = _step_curve(sequence, advance, start)
		if _retreat.size() < forward.size():
			_retreat.resize(forward.size())
		for index: int in forward.size():
			_retreat[index] -= forward[index]
	_start(name, start)


## 先播过渡段 lead_in，播完从清单 join_frame 接着播 then（受击：从防御架势过渡到 hit 中段，2026-10-30）。
## 当前帧的后撤量（闪避后撤）在过渡段里平滑归零，人物不会瞬移回原位。没有过渡段时从头播 then。
func play_through(lead_in: StringName, then: StringName) -> void:
	if not _sequences.has(lead_in) or not _sequences.has(then):
		play(then)
		return
	var carried: float = _retreat[frame] if frame >= 0 and frame < _retreat.size() else 0.0
	var lead: Dictionary = _sequences[lead_in]
	var lead_frames: Array = lead["frames"]
	var count: int = lead_frames.size()
	_retreat = PackedFloat32Array()
	if carried != 0.0:
		_retreat.resize(count)
		for index: int in count:
			_retreat[index] = (
				carried * (1.0 - smoothstep(0.0, float(maxi(1, count - 1)), float(index)))
			)
	_start(lead_in, 0)
	_then = then


func _start(name: StringName, at: int) -> void:
	if name != state or not _sequences[name]["loop"]:
		_hold = Vector2i(-1, 0)
	state = name
	_then = &""
	_next_loop = &""
	_shown = -1
	_lap = 0
	frame = at - 1
	var sequence: Dictionary = _sequences[name]
	var fps: float = sequence["fps"]
	_elapsed = at / fps
	_playing = true
	_step_to(at)


## 换成另一段循环动作（待机与其起手变体同长、首尾同帧）：正在播循环时排到下一次回到第 0 帧再换，
## 不在循环里或速度为 0 时立刻换；速度为 0 时直接显示变体的架势帧（清单 key_frame，没有时为停住的那一帧）。
## hold_from、hold_frames：换上后在循环里把 [hold_from, hold_from + hold_frames) 都显示成 hold_from。
## 没有这段动作时什么都不做（调用方先用 has_state 决定退回哪一段）。
func queue_loop(name: StringName, hold_from: int = -1, hold_frames: int = 0) -> void:
	if not _sequences.has(name):
		return
	var frames: Array = _sequences[name]["frames"]
	if hold_from < 0 or hold_from >= frames.size():
		hold_from = -1
		hold_frames = 0
	var looping: bool = _playing and _sequences.has(state) and _sequences[state]["loop"] == true
	if looping and speed > 0.0:
		_next_loop = name
		_next_hold = Vector2i(hold_from, hold_frames)
		return
	var still: int = key_frame(name)
	if still < 0:
		still = maxi(hold_from, 0)
	_start(name, still if speed <= 0.0 else 0)
	_hold = Vector2i(hold_from, hold_frames)


## 画面上正在显示的帧（循环里停住时与 frame 不同）。
func shown_frame() -> int:
	return _shown if _shown >= 0 else frame


## 当前排着的下一段循环；没有时为空。
func queued_loop() -> StringName:
	return _next_loop


func is_playing() -> bool:
	return _playing


## 推进 delta 秒（_process 每帧调用；测试直接调用以按时间验证信号时序）。
## 一次跨过多帧时逐帧经过，命中帧与收招帧的信号不会漏发。
func advance(delta: float) -> void:
	if not _playing or not _sequences.has(state):
		return
	var sequence: Dictionary = _sequences[state]
	var frames: Array = sequence["frames"]
	var count: int = frames.size()
	var fps: float = sequence["fps"]
	_elapsed += delta * speed
	var reached: int = floori(_elapsed * fps)
	if sequence["loop"]:
		var looped: int = reached % count
		var lap: int = floori(float(reached) / count)
		if lap > _lap and _next_loop != &"":
			# 回到循环开头：接上排着的那一段（同长同首帧，衔接不跳）。
			state = _next_loop
			_hold = _next_hold
			_next_loop = &""
			sequence = _sequences[state]
			var next_frames: Array = sequence["frames"]
			count = next_frames.size()
			looped = looped % count
			_shown = -1
		_lap = lap
		if looped != frame or _shown < 0:
			frame = looped
			var shown: int = looped
			if _hold.y > 0 and looped >= _hold.x and looped < _hold.x + _hold.y:
				shown = _hold.x
			if shown != _shown:
				_shown = shown
				_draw(sequence, shown)
		return
	_step_to(mini(reached, count - 1))
	if reached >= count:
		if _then != &"":
			var next: Dictionary = _sequences[_then]
			var next_frames: Array = next["frames"]
			var join: int = sequence.get("join_frame", 0)
			join = clampi(join, 0, next_frames.size() - 1)
			_retreat = PackedFloat32Array()
			_start(_then, join)
			return
		_playing = false
		finished.emit(state)


func _process(delta: float) -> void:
	advance(delta)


## 当前显存估算（字节）：L8 画布加 RGBA8 色板。
func video_bytes() -> int:
	if _canvas == null:
		return 0
	return _canvas.get_width() * _canvas.get_height() + _palette.get_width() * 4


## 当前内存估算（字节）：各帧压缩原文、画布与色板。
func memory_bytes() -> int:
	var total: int = video_bytes()
	for sequence: Dictionary in _sequences.values():
		for bytes: PackedByteArray in sequence["frames"]:
			total += bytes.size()
	return total


## 画布（L8 序号）；测试用来与清单逐像素比对。
func canvas() -> Image:
	return _canvas


func canvas_origin() -> Vector2i:
	return _origin


## 按色板把 L8 序号图还原成 RGBA8（序号 0 为全透明）；与着色器同一规则，供测试与校验用。
static func to_rgba(indices: Image, palette: Image) -> Image:
	var result: Image = Image.create_empty(
		indices.get_width(), indices.get_height(), false, Image.FORMAT_RGBA8
	)
	for y: int in indices.get_height():
		for x: int in indices.get_width():
			var index: int = indices.get_pixel(x, y).r8
			if index > 0 and index < palette.get_width():
				result.set_pixel(x, y, palette.get_pixel(index, 0))
	return result


## 解出某动作某帧的 L8 图（动作包为 deflate 解压，逐帧文件为 PNG 解码）。
func decode(name: StringName, index: int) -> Image:
	var sequence: Dictionary = _sequences.get(name, {})
	if sequence.is_empty():
		return null
	var frames: Array[PackedByteArray] = sequence["frames"]
	if index < 0 or index >= frames.size():
		return null
	if sequence.get("encoding", "png") == "deflate":
		var sizes: Array[Vector2i] = sequence["sizes"]
		var size: Vector2i = sizes[index]
		var pixels: PackedByteArray = frames[index].decompress(
			size.x * size.y, FileAccess.COMPRESSION_DEFLATE
		)
		if size.x <= 0 or pixels.size() != size.x * size.y:
			return null
		return Image.create_from_data(size.x, size.y, false, Image.FORMAT_L8, pixels)
	var image: Image = Image.new()
	if image.load_png_from_buffer(frames[index]) != OK:
		return null
	if image.get_format() != Image.FORMAT_L8:
		image.convert(Image.FORMAT_L8)
	return image


func _step_to(target: int) -> void:
	if target == frame:
		return
	var sequence: Dictionary = _sequences[state]
	var hit: int = sequence["hit_frame"]
	var back: int = sequence["return_frame"]
	while frame < target:
		frame += 1
		if frame == hit:
			hit_reached.emit(state)
		if frame == back:
			returned.emit(state)
	_draw(sequence, frame)


func _draw(sequence: Dictionary, index: int) -> void:
	var image: Image = decode(state, index)
	if image == null:
		return
	var offsets: Array[Vector2i] = sequence["offsets"]
	_canvas.fill(Color(0, 0, 0))
	_canvas.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), offsets[index] - _origin)
	_texture.update(_canvas)
	var toward: float = 1.0 if facing_right else -1.0
	var shift: float = _shift(sequence, index, index) * toward
	_mesh.position.x = shift
	_shadow.position.x = shift + _feet(sequence, index) * toward


## 身体前沿（米，相对节点原点，朝前为正，含 pin 与后撤）；name 为空时取当前动作的当前帧。
func front_meters(name: StringName = &"", index: int = -1) -> float:
	if name == &"":
		name = state
		index = frame
	var sequence: Dictionary = _sequences.get(name, {})
	var fronts: Array[int] = sequence.get("fronts", [] as Array[int])
	if index < 0 or index >= fronts.size():
		return 0.0
	return fronts[index] * _pixel_meters + _shift(sequence, index if name == state else -1, index)


## 动作的架势帧（清单 key_frame，防御姿势最大的一帧）；没有时为 -1。
func key_frame(name: StringName) -> int:
	var sequence: Dictionary = _sequences.get(name, {})
	var value: int = sequence.get("key_frame", -1)
	return value


## 动作的命中帧（清单 hit_frame）；没有时为 -1。
func hit_frame(name: StringName) -> int:
	var sequence: Dictionary = _sequences.get(name, {})
	var value: int = sequence.get("hit_frame", -1)
	return value


## 当前帧的剑身（刀根、刀尖）：精灵像素，节点局部平面内 x 向右、y 向上，已含翻转与 pin、后撤平移；
## 当前动作没有剑身数据或这一帧量不准时为空（单挑剑影在这里断开，hd2d-duel-trail.md §1）。
func blade_points() -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	if not _sequences.has(state) or frame < 0 or _pixel_meters <= 0.0:
		return result
	var sequence: Dictionary = _sequences[state]
	var blades: Array[PackedVector2Array] = sequence.get("blades", [] as Array[PackedVector2Array])
	if frame >= blades.size() or blades[frame].size() != 2:
		return result
	var flip: float = -1.0 if facing_right != _source_facing_right else 1.0
	var toward: float = 1.0 if facing_right else -1.0
	var shift: float = _shift(sequence, frame, frame) * toward / _pixel_meters
	for point: Vector2 in blades[frame]:
		result.append(Vector2(point.x * flip + shift, -point.y))
	return result


## 某动作某帧人物实际所占的范围（米，节点局部平面：x 朝右、y 向上，含翻转与 pin 平移，不含后撤）；
## index 为 -1 取最后一帧（倒地后停住的那帧）。没有这个动作时为空矩形。
func frame_bounds(name: StringName, index: int = -1) -> Rect2:
	var sequence: Dictionary = _sequences.get(name, {})
	if sequence.is_empty():
		return Rect2()
	var offsets: Array[Vector2i] = sequence["offsets"]
	var sizes: Array[Vector2i] = sequence["sizes"]
	var at: int = offsets.size() - 1 if index < 0 else mini(index, offsets.size() - 1)
	var left: float = offsets[at].x
	var right: float = left + sizes[at].x
	if facing_right != _source_facing_right:
		var swap: float = left
		left = -right
		right = -swap
	var shift: float = _shift(sequence, -1, at) * (1.0 if facing_right else -1.0)
	var bottom: float = -(offsets[at].y + sizes[at].y) * _pixel_meters
	return Rect2(
		left * _pixel_meters + shift,
		bottom,
		(right - left) * _pixel_meters,
		sizes[at].y * _pixel_meters
	)


## 整段动作所有帧实际画出范围的并集（米，同 frame_bounds 的坐标）：按它判遮挡，位置不随帧抖。
func sequence_bounds(name: StringName) -> Rect2:
	var sequence: Dictionary = _sequences.get(name, {})
	if sequence.is_empty():
		return Rect2()
	var offsets: Array[Vector2i] = sequence["offsets"]
	var merged: Rect2 = frame_bounds(name, 0)
	for index: int in range(1, offsets.size()):
		merged = merged.merge(frame_bounds(name, index))
	return merged


## 当前这一帧实际画出的范围（同 frame_bounds，另含本次播放的后撤；出招帧前沿超限时整段后撤，不算后撤会偏前）。
## RC-096 用例按它逐帧量亮牌压不压人。
func drawn_bounds() -> Rect2:
	var box: Rect2 = frame_bounds(state, frame)
	if frame >= 0 and frame < _retreat.size():
		box.position.x -= _retreat[frame] * (1.0 if facing_right else -1.0)
	return box


## 每精灵像素的米数（按清单 height_px 换算）。
func pixel_meters() -> float:
	return _pixel_meters


## 当前帧人物相对节点原点的平移（米，朝前为正）。
func body_shift() -> float:
	if not _sequences.has(state) or frame < 0:
		return 0.0
	var sequence: Dictionary = _sequences[state]
	return _shift(sequence, frame, frame)


## 第 index 帧双脚中点离锚点的距离（米，朝前为正）：迈步攻击时脚在帧里往前走，影子跟着脚。
func _feet(sequence: Dictionary, index: int) -> float:
	var feet: Array[float] = sequence.get("feet", [] as Array[float])
	return feet[index] * _pixel_meters if index < feet.size() else 0.0


## 第 index 帧的平移：pin 减去本次播放的后撤量（retreat_index 为 -1 时不算后撤）。
func _shift(sequence: Dictionary, retreat_index: int, index: int) -> float:
	var pins: Array[float] = sequence.get("pins", [] as Array[float])
	var value: float = pins[index] * _pixel_meters if index < pins.size() else 0.0
	if retreat_index >= 0 and retreat_index < _retreat.size():
		value -= _retreat[retreat_index]
	return value


## 前沿或刀尖超出上限的帧按“着地段”整段后撤（刀尖只管到命中帧后 TIP_HOLD 帧，之后刀已落下，不再因刀尖后撤）：相邻两帧都着地（planted）的帧连成一段，段内取最大超出量，
## 段与段之间只在换脚帧变化，着地脚不会被拖动。
static func _plan_retreat(
	sequence: Dictionary, front_limit: float, tip_limit: float = INF
) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	if is_inf(front_limit) and is_inf(tip_limit):
		return result
	var fronts: Array[int] = sequence.get("fronts", [] as Array[int])
	var reaches: Array[int] = sequence.get("reaches", [] as Array[int])
	var hit: int = sequence.get("hit_frame", -1)
	var pins: Array[float] = sequence.get("pins", [] as Array[float])
	var planted: Array[bool] = sequence.get("planted", [] as Array[bool])
	var height: float = sequence.get("height_px", 0.0)
	var meters: float = HEIGHT_METERS / maxf(1.0, height)
	var count: int = fronts.size()
	result.resize(count)
	var start: int = 0
	while start < count:
		var stop: int = start + 1
		while stop < count and stop < planted.size() and planted[stop]:
			stop += 1
		var need: float = 0.0
		for index: int in range(start, stop):
			var pin: float = pins[index] if index < pins.size() else 0.0
			need = maxf(need, (fronts[index] + pin) * meters - front_limit)
			if index < reaches.size() and (hit < 0 or index <= hit + TIP_HOLD):
				need = maxf(need, (reaches[index] + pin) * meters - tip_limit)
		for index: int in range(start, stop):
			result[index] = need
		start = stop
	return result


## 踹的前送（主导 11-11：动作自带迈步、引擎钉脚，不许整张平移）：只在双脚中点往前走的帧（迈步、脚离地）
## 按走的量分摊 amount，命中帧到齐；命中后只在双脚中点往回走的帧（收脚迈回）按量退回。支撑脚着地不动的帧不送不退。
## 起播帧之前为 0。动作里没有往前迈的帧时不送（返回全 0）。
static func _step_curve(sequence: Dictionary, amount: float, from: int) -> PackedFloat32Array:
	var feet: Array[float] = sequence.get("feet", [] as Array[float])
	var hit: int = sequence.get("hit_frame", -1)
	var count: int = feet.size()
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(count)
	if hit <= from or hit >= count:
		return result
	var ahead: float = 0.0
	for index: int in range(from + 1, hit + 1):
		ahead += maxf(0.0, feet[index] - feet[index - 1])
	if ahead <= 0.0:
		return result
	var back: float = 0.0
	for index: int in range(hit + 1, count):
		back += maxf(0.0, feet[index - 1] - feet[index])
	var moved: float = 0.0
	for index: int in range(from + 1, count):
		var step: float = feet[index] - feet[index - 1]
		if index <= hit:
			moved += maxf(0.0, step) / ahead
			result[index] = amount * moved
		elif back > 0.0:
			moved -= maxf(0.0, -step) / back
			result[index] = amount * maxf(0.0, moved)
		else:
			result[index] = amount
	return result


## 闪避后撤（用户 2026-10-26：闪避要往后躲开，引擎补一点后撤位移）：0 帧到架势帧缓入到 back，
## 停 DODGE_HOLD 帧，再在收招帧前缓出回 0。整个人连脚一起平移，距离小，看起来像退了半步。
static func _dodge_curve(sequence: Dictionary, back: float) -> PackedFloat32Array:
	var frames: Array = sequence.get("frames", [])
	var count: int = frames.size()
	var key: int = sequence.get("key_frame", -1)
	var back_frame: int = sequence.get("return_frame", -1)
	if key < 1:
		key = int(count / 3.0)
	if back_frame <= key + DODGE_HOLD:
		back_frame = count - 1
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(count)
	for index: int in count:
		var amount: float = 0.0
		if index <= key:
			amount = smoothstep(0.0, float(key), float(index))
		elif index <= key + DODGE_HOLD:
			amount = 1.0
		elif index < back_frame:
			amount = 1.0 - smoothstep(float(key + DODGE_HOLD), float(back_frame), float(index))
		result[index] = back * amount
	return result


func _build_mesh() -> void:
	if _mesh == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_quad = QuadMesh.new()
		_mesh = MeshInstance3D.new()
		_mesh.mesh = _quad
		_mesh.material_override = _material
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh)
		_shadow = _blob_shadow()
		add_child(_shadow)
	_material.set_shader_parameter("indices", _texture)
	_material.set_shader_parameter("palette", _palette)
	_quad.size = Vector2(_canvas.get_width(), _canvas.get_height()) * _pixel_meters
	_apply_facing()


## 脚下的半透明椭圆：平放在锚点（双脚接地中点）略上方，随 pin 平移并跟着每帧双脚中点走，翻转时左右对称不用改。
static func _blob_shadow() -> MeshInstance3D:
	return blob_shadow(SHADOW_SIZE, SHADOW_OPACITY)


## 程序椭圆接触影（单挑与城市人物共用）：size 为宽 × 深（米），opacity 为中心不透明度。
static func blob_shadow(size: Vector2, opacity: float) -> MeshInstance3D:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = size
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADOW_SHADER
	material.set_shader_parameter("opacity", opacity)
	var shadow: MeshInstance3D = MeshInstance3D.new()
	shadow.name = "Shadow"
	shadow.mesh = plane
	shadow.material_override = material
	shadow.position = Vector3(0.0, SHADOW_LIFT, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shadow


## 锚点在节点原点：画布中心相对锚点的位置换成米（图像 y 向下，世界 y 向上），翻转时 x 取反。
func _apply_facing() -> void:
	if _quad == null:
		return
	var flipped: bool = facing_right != _source_facing_right
	var center: Vector2 = Vector2(_origin) + Vector2(_canvas.get_size()) * 0.5
	_quad.center_offset = Vector3(
		(-center.x if flipped else center.x) * _pixel_meters, -center.y * _pixel_meters, 0.0
	)
	_material.set_shader_parameter("flip_h", flipped)
