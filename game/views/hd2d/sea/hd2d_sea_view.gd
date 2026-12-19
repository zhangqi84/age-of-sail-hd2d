# gdlint: disable=max-public-methods
# hd2d.md §11.4 V3：HD-2D 海上视图。地面 Hd2dSeaGround（runtime/ 区块地形与浪涌海面，无数据时占位）、
# 天气 Hd2dSeaWeatherFx、舰队 Hd2dSeaFleetLayer（只画 list_visible_fleets()）、港口 Hd2dPortMarkerLayer、
# 村落 Hd2dSeaVillageLayer；旗舰与舰队是 Hd2dSeaShip。迁自航行 demo（主导 10-22）：地貌光照、区块徽标与夜灯、
# 目的地标记与光标、港名牌、载入遮罩、闪电提曝光；镜头与画面参数在 sea.json（用户 10-20 确认）。
# 只读 core 的海上状态；可航行判定只来自 VoyageService；输入与侧栏接法同 classic 海上视图（TravelInput 等）。
class_name Hd2dSeaView
extends SeaViewBase
signal course_accepted
signal picked(choice: Choice)
signal animation_finished
## 画面就绪：进入海上后遮罩已揭、旗舰处地形已载好、地貌光照已到位时发一次（截图、自动化等它再拍）。
signal presentation_ready

const PLAYER_COLOR: Color = Color("f2efe6")
const GLARE_SHADER: String = """
shader_type canvas_item;
render_mode blend_add;
uniform float strength = 0.0;
uniform vec3 tint = vec3(1.0, 0.85, 0.6);
void fragment() {
	float d = length((UV - vec2(0.12, -0.15)) * vec2(1.0, 1.4));
	COLOR = vec4(tint * strength * pow(1.0 - smoothstep(0.0, 0.95, d), 1.6), 1.0);
}
"""
const VIGNETTE_SHADER: String = """
shader_type canvas_item;
uniform float strength = 0.35;
void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.0, 0.8);
	COLOR = vec4(0.02, 0.03, 0.05, smoothstep(0.3, 0.75, length(d)) * strength);
}
"""
## 可点选目的地的范围：core 视窗（sea_origin 起 24×24）再向外多出的格数。
const MARGIN: int = 12
## core 视窗边长与地图选择框（中文 0..22 选框），取自 WorldService。
const WINDOW: int = WorldService.SEA_VIEW_CELLS
const PICK_SPAN: int = WorldService.MAP_PICK_CELLS
## NAV-8：松手漂航的周期多出 海上速度（CA6 sea_delay，0..10）× 本值（秒），与补间并行；自动航行不加。
## 原版向宿主计时器传 CA6 标量，计时单位研究未定（mod03-semantic-prefix：不猜单位），这里每级 0.1 秒是临时映射（主导 10-24 定），待定是否登记为产品差异。
const IDLE_UNIT_SECONDS: float = 0.1
## RC-403：暂停中（设置、退出确认）重新计时至少隔这么久；航海速度 0 时按 0 秒走延迟调用会当场再交空拍，同一帧无限循环撑爆消息队列。
const PAUSED_RECHECK_SECONDS: float = 0.1
## 没有目的地时 _destination_cell 的返回值（格坐标可以为负，不能拿负数当“没有”）。
const NO_DESTINATION: Vector2i = Vector2i(-0x7fffffff, -0x7fffffff)
## 区块根目录（全局）；空时用美术目录下的 hd2d/sea/chunks。截图、本地验证在切到海上前指到别处。
static var chunk_root: String = ""
var session: GameSession
var resolver: ArtResolver
var animation_speed: float = 1.0
var stage: Hd2dStage
var controls: TravelInput
var player: Hd2dSeaShip
var wind := WindPennant.Wind.new()
var ground: Hd2dSeaGround
## 天气特效；暴风镜头摇晃是偏好项（默认关），由组合根调 weather_fx.set_shake_enabled。
var weather_fx: Hd2dSeaWeatherFx
var fleets: Hd2dSeaFleetLayer
var ports: Hd2dPortMarkerLayer
## 目的地标记与选格光标；selector 即光标节点（与旧接口同名）。
var markers: Hd2dSeaMarkers
var selector: MeshInstance3D
## 港名牌（屏幕空间，画在逆光层之上、载入遮罩之下）。
var port_labels: Hd2dSeaPortLabels
var biome: Hd2dSeaBiomeLight = Hd2dSeaBiomeLight.new()
var villages: Hd2dSeaVillageLayer = Hd2dSeaVillageLayer.new()
var daylight: Hd2dSeaDaylight = Hd2dSeaDaylight.new()
## 载入遮罩：正式区块地形在旗舰处还没载好时盖住画面。
var cover: Hd2dSeaLoadingCover
## 本次进入海上后是否已就绪（presentation_ready 已发）；enter 时清零。
var presented: bool = false
## 最近一次叠层（海战、单挑）离开后，从重新载入区块到遮罩揭开的耗时（毫秒）；没发生过为 −1。
var reload_ms: float = -1.0
## 港口夜灯的屏幕暖光晕（画在 3D 之后，不受夜间 LUT 压色）。
var port_glow: Hd2dSeaPortGlow
var cell_size: float = 1.0
var desc_reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
var origin: Vector2i = Vector2i.ZERO
## RC-416：点到别的 720 格段时替玩家逐步开过去的远目标。
var seam: Hd2dSeaSeamClick = Hd2dSeaSeamClick.new()
## 滚轮平滑缩放（0.7×–2.2×，中键或 Home 复位 1.0×）。
var zoom: Hd2dSeaZoom = Hd2dSeaZoom.new()
## 舰队外观查询替身 func(uid) -> Dictionary（ship_type、nation、affiliation），测试注入；空时用 fleet_look。
var look: Callable = Callable()
## NAV-8：等待输入超时后交空命令（core 当无输入步：续航、锚泊过时、自动航行一步）；截图等可关。
var idle_steps: bool = true
## 节奏计时的时钟（无输入步计时、补间周期）；用例换成手动推进的时钟。
var clock: SeaClock = SeaClock.new()
var _ports_data: GameData
var _position: Vector2i = Vector2i(-1, -1)
var _heading: int = 0
## 下一次 refresh 把画面船头直接对准规则航向（进入海上时）；之后由每步的实际位移方向平滑转（RC-098）
var _yaw_snap: bool = true
var _tween: Tween
var _tween_goal: Vector3 = Vector3.ZERO
## 按键、点海面、下锚当帧生效：截断补间、停住与追赶（DEC-MOVE-CONTINUOUS，见 Hd2dSeaStepPace）
var _pace: Hd2dSeaStepPace = Hd2dSeaStepPace.new()
var _pick: MapPickSpec
var _pick_cursor: Vector2i = Vector2i.ZERO
## NAV-18：点海面选好的格，等任意点航行流程打开选点时直接选中；没有时为 (-1, -1)。
var _queued_pick: Vector2i = Vector2i(-1, -1)
## 无输入计时的代号：每次重新计时加一，过期的计时不再生效。
var _idle_token: int = 0
## 镜头跟随规则视窗中心（HD2D-26、APP-16）。
var _camera: Hd2dSeaCameraFollow = Hd2dSeaCameraFollow.new()
var _active: bool = true
## 场景描述的 fog 段（是否开距离雾）：距离雾归舞台管，密度由视图按天气与地貌设定。
var _scene_fog: Dictionary = {}
## 景深参数（post.dof）与画面宽（格）：远近焦距按画面宽的比例，按俯角折算。
var _dof: Dictionary = {}
var _view_cells: float = 34.0
var _weather: StringName = &"clear"
## 天气贴图（雨、闪电、雾噪声）的美术 id 与天气层的取景参数（weather 段）。
var _weather_desc: Dictionary = {}
var _weather_ready: bool = false
## 本步移动的速度比（0 停、1 补间中），给海面的航迹与船首浪。
var _ships_desc: Dictionary = {}
var _scene_desc: Dictionary = {}
var _art_ready: bool = false
var _preset: Hd2dLightPreset
## 地貌光照：目标值、当前值（每帧靠向目标）与下次重算目标的倒计时。
var _light_goal: Dictionary = {}
var _light_now: Dictionary = {}
var _biome_clock: float = 0.0
var _biome_refresh: float = 0.5
var _biome_rate: float = 2.0
var _tilt_base: float = 2.0
var _fog_factor: float = 1.0
var _flash_exposure: float = 0.8
var _glare: ShaderMaterial
## 叠层整屏盖住海上舞台（Hd2dOverlayViewport 把主视口 disable_3d）期间区块已释放。
var _covered: bool = false:
	set(value):
		_covered = value
		set_input_paused(_input_paused)
## 偏好、退出询问与全屏战斗可嵌套，解除其一不能打开另一层的输入门。
var _input_paused: bool = false
var _combat_pending: bool = false
var _reload_started: int = -1


func configure(owner: GameSession, art: ArtResolver, speed: float = 1.0) -> void:
	_active = true
	session = owner
	resolver = art
	animation_speed = maxf(0.0, speed)
	if stage != null:
		stage.art = resolver
		set_tier(Hd2dStage.preferred_tier)
		_configure_art()


## 画质档位（Hd2dStage 的低、中、高）：舞台先换，各层随后；低档要能在 Mobile 渲染器下跑。
func set_tier(value: int) -> void:
	stage.set_tier(value)
	ground.set_tier(stage.tier)
	fleets.configure_wind(wind, player, stage.tier)
	weather_fx.set_tier(stage.tier)
	_apply_fog()
	_apply_shadow()


func _ready() -> void:
	stage = Hd2dStage.new()
	stage.name = "Stage"
	stage.art = resolver
	add_child(stage)
	var scene_desc: Dictionary = desc_reader.scene(&"sea")
	_scene_desc = scene_desc
	stage.configure(scene_desc)
	_tilt_base = Hd2dSceneDesc.number(
		Hd2dSceneDesc.section(scene_desc, "post"), "tilt_strength", _tilt_base
	)
	cell_size = maxf(0.25, Hd2dSceneDesc.number(scene_desc, "cell_meters", cell_size))
	ground = Hd2dSeaGround.new()
	ground.name = "Ground"
	stage.world.add_child(ground)
	ground.configure(scene_desc, cell_size)
	ports = Hd2dPortMarkerLayer.new()
	ports.name = "Ports"
	stage.world.add_child(ports)
	ports.configure(scene_desc, cell_size, desc_reader)
	ground.chunk_ready.connect(ports.attach_chunk)
	villages.mount(scene_desc, cell_size, ground)
	fleets = Hd2dSeaFleetLayer.new()
	fleets.name = "Fleets"
	stage.world.add_child(fleets)
	fleets.configure(scene_desc, cell_size, ground.ship_pose)
	weather_fx = Hd2dSeaWeatherFx.new()
	weather_fx.name = "Weather"
	stage.world.add_child(weather_fx)
	_weather_desc = Hd2dSceneDesc.section(scene_desc, "weather")
	_flash_exposure = Hd2dSceneDesc.number(_weather_desc, "flash_exposure", _flash_exposure)
	var light_desc: Dictionary = Hd2dSceneDesc.section(scene_desc, "biome_light")
	_biome_refresh = Hd2dSceneDesc.number(light_desc, "refresh_seconds", _biome_refresh)
	_biome_rate = Hd2dSceneDesc.number(light_desc, "blend_rate", _biome_rate)
	weather_fx.set_shake_enabled(Hd2dSceneDesc.flag(_weather_desc, "shake_default", false))
	_scene_fog = Hd2dSceneDesc.section(scene_desc, "fog")
	_dof = Hd2dSceneDesc.section(Hd2dSceneDesc.section(scene_desc, "post"), "dof")
	_view_cells = Hd2dSceneDesc.number(_weather_desc, "view_cells", _view_cells)
	zoom.configure(_view_cells)
	Hd2dSeaShadow.configure(stage, Hd2dSceneDesc.section(scene_desc, "shadow"), _view_cells)
	_ships_desc = Hd2dSceneDesc.section(scene_desc, "ships")
	player = Hd2dSeaShip.new()
	player.name = "Player"
	player.show_placeholder(PLAYER_COLOR)
	stage.world.add_child(player)
	markers = Hd2dSeaMarkers.new()
	markers.name = "Markers"
	stage.world.add_child(markers)
	_build_overlays(scene_desc)
	controls = TravelInput.new()
	controls.sea = true
	add_child(controls)
	controls.target_selected.connect(_target)
	controls.interrupted.connect(Hd2dSeaClick.interrupt.bind(self))
	controls.map_direction.connect(_map_direction)
	controls.map_confirmed.connect(_map_confirm)
	controls.map_cancelled.connect(_map_cancel)
	Hd2dSeaWayfinding.attach(self)  # A2 视图侧 7 样（缺省关）；排在 controls 之后，登陆点击先于寻路


## 逆光层（加色叠加，强度随地貌）、暗角（post.vignette）与载入遮罩；都在界面层之下、移轴层之上。
func _build_overlays(scene_desc: Dictionary) -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Overlays"
	layer.layer = -9
	add_child(layer)
	var glare: ColorRect = ColorRect.new()
	glare.name = "Glare"
	glare.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = Shader.new()
	shader.code = GLARE_SHADER
	_glare = ShaderMaterial.new()
	_glare.shader = shader
	glare.material = _glare
	layer.add_child(glare)
	var strength: float = Hd2dSceneDesc.number(
		Hd2dSceneDesc.section(scene_desc, "post"), "vignette", 0.0
	)
	if strength > 0.0:
		var vignette: ColorRect = ColorRect.new()
		vignette.name = "Vignette"
		vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vignette_shader: Shader = Shader.new()
		vignette_shader.code = VIGNETTE_SHADER
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = vignette_shader
		material.set_shader_parameter("strength", strength)
		vignette.material = material
		layer.add_child(vignette)
	port_glow = Hd2dSeaPortGlow.new()
	port_glow.name = "PortGlow"
	port_glow.configure(
		Hd2dSceneDesc.section(
			Hd2dSceneDesc.section(Hd2dSceneDesc.section(scene_desc, "ports"), "night_light"), "halo"
		)
	)
	layer.add_child(port_glow)
	villages.attach_glow(port_glow)
	port_labels = Hd2dSeaPortLabels.new()
	port_labels.name = "PortLabels"
	layer.add_child(port_labels)
	var loading: Dictionary = Hd2dSceneDesc.section(scene_desc, "loading")
	cover = Hd2dSeaLoadingCover.new()
	cover.hold_frames = int(Hd2dSceneDesc.number(loading, "hold_frames", cover.hold_frames))
	cover.color = Hd2dSceneDesc.color(loading, "color", Color("0b1e3a"))
	layer.add_child(cover)


## 要解析美术的部分在拿到解析器后搭一次：标记贴图、地貌权重场、港口徽标。
func _configure_art() -> void:
	if _art_ready or resolver == null:
		return
	_art_ready = true
	Hd2dSeaDaylight.prepare_luts(stage)
	markers.configure(Hd2dSceneDesc.section(_scene_desc, "markers"), resolver, cell_size)
	selector = markers.cursor
	biome.configure(Hd2dSceneDesc.section(_scene_desc, "biome_light"), resolver)
	ports.resolver = resolver
	villages.use_art(resolver, biome)
	port_labels.configure(Hd2dSceneDesc.section(_scene_desc, "port_labels"), resolver)


## 港名文字由界面层格式化（GameUi.label）；换了格式化入口后重排名牌。
func set_label_resolver(labeler: Callable) -> void:
	port_labels.labeler = labeler
	var loading: String = labeler.call(TextRef.ui("startup.loading"))
	cover.set_text(loading)
	refresh()


func enter(_state: GameState) -> void:
	_active = true
	_track_overlay()
	set_input_paused(_input_paused)
	presented = false
	_camera.snap = true
	_yaw_snap = true
	_pace.reset()
	if ground != null:
		ground.reset_ambient()
	zoom.configure(zoom.base_view_cells)
	refresh()
	zoom.apply(self)


## 还盖着载入遮罩（GameMain 据此挂“读取中”，叠层整屏盖着时不算）。
func is_building() -> bool:
	return _active and not _covered and cover != null and cover.visible


## 画面此刻是否就绪：遮罩已揭、旗舰处区块地形已载好、地貌光照已靠到目标（不会再明显变色）。
func _is_presentable() -> bool:
	if not _active or stage == null:
		return false
	if cover != null and cover.visible:
		return false
	if ground != null and ground.is_streaming() and not ground.is_ready_at(_position):
		return false
	return _light_settled()


func _light_settled() -> bool:
	if _light_goal.is_empty() or _light_now.is_empty():
		return true
	for key: String in ["exposure", "saturation", "sun_energy", "fog"]:
		var now: float = _light_now.get(key, 0.0)
		var goal: float = _light_goal.get(key, 0.0)
		if absf(now - goal) > 0.01:
			return false
	return true


func refresh(snap_ship: bool = true) -> void:
	if session == null or session.ctx == null or stage == null:
		return
	_configure_art()
	var world: WorldService = session.ctx.services.world
	origin = world.sea_origin
	if session.ctx.data != _ports_data:
		_ports_data = session.ctx.data
		ports.build(_ports_data)
		villages.build(_ports_data)
	villages.sync_state(session.ctx.state)
	_position = session.ctx.services.voyage.get_player_position()
	ground.build(Hd2dSeaGround.chunk_root(chunk_root, resolver), world, _position)
	_configure_weather()
	var voyage: VoyageControl = session.ctx.state.voyage
	var kind: StringName = world.sea_weather()
	ground.set_weather(kind, voyage.wind_direction, voyage.wind_speed)
	_weather = kind
	_update_daylight(0.0)
	weather_fx.set_weather(kind, daylight.night_amount() > 0.5)
	_apply_fog()
	fleets.resolver = resolver
	# 船型与国别只经 WorldService.fleet_look 拿（R1–R6）；look 可由测试注入替身。
	var query: Callable = look if look.is_valid() else world.fleet_look
	fleets.look = query
	fleets.place = _berth_point
	fleets.ports = ports
	fleets.step_seconds = _pace.period(step_duration())
	wind.sync(voyage, ground.surface, fleets, _position)
	fleets.sync(world)
	var flagship: Fleet = session.ctx.state.player_fleet()
	_heading = flagship.heading
	var info: Dictionary = query.call(flagship.uid)
	player.show_flagship(resolver, _ships_desc, info, wind, _heading, _yaw_snap)
	ports.player_heading = _heading
	_yaw_snap = false
	_camera.aim(origin, _position, cell_size)
	if snap_ship and (_tween == null or not _tween.is_running()):
		player.position = _pace.shown_for(_flagship_point())
		_aim_camera()
	# 地面、船首浪跟画面船位，不跟规则格：跟规则格时每 tick 有一帧船首浪画在格上，一闪一闪（用户 2026-11-14）。
	_follow_point(player.position)
	_update_destination()
	_update_port_labels()
	_update_cover()


## 阴影开关：档位允许且当前预设投影（暴风、雾天不投影）。
func _apply_shadow() -> void:
	stage.sun.shadow_enabled = (
		Hd2dStage.SHADOWS[stage.tier] and (_preset == null or _preset.shadows)
	)


## 昼夜与天气光照连续渐变（Hd2dSeaDaylight）：画面时刻追规则 tick，光照预设、港口夜灯与光晕随之插值。
func _update_daylight(delta: float) -> void:
	if session == null or session.ctx == null or stage == null:
		return
	if daylight.presets.is_empty():
		daylight.presets = Hd2dSeaDaylight.merged_presets(desc_reader.lights(), _scene_desc)
	var forced: StringName = Hd2dSeaDaylight.forced_key(_weather)
	var seconds: float = _pace.period(step_duration())
	if not daylight.advance(delta, session.ctx.state.calendar.tick, seconds, forced):
		return
	_preset = daylight.preset()
	stage.apply_light(_preset)
	var night: float = daylight.night_amount()
	ports.set_night_amount(night)
	villages.set_light(night, _preset.exposure)
	if port_glow != null:
		port_glow.modulate = Color(night, night, night)
	_aim_light(daylight.snapped)


## 地貌光照目标：按旗舰中心处的地貌权重修正当前预设；instant 时立即到位（换昼夜、换天气、进入海上）。
func _aim_light(instant: bool) -> void:
	if _preset == null:
		return
	var center: Vector2 = Vector2(_position) + Vector2.ONE
	if player != null and player.is_inside_tree():
		center = Vector2(player.position.x, player.position.z) / cell_size
	_light_goal = biome.target(_preset, biome.weights_at(center), _weather, daylight)
	if instant or _light_now.is_empty():
		_light_now = _light_goal.duplicate()
		_write_light()


## 把当前光照值写到舞台：阳光、环境光、背景、曝光、饱和度、移轴强度、逆光与距离雾倍数。
func _write_light() -> void:
	if _light_now.is_empty():
		return
	stage.sun.light_color = _light_now["sun_color"]
	stage.sun.light_energy = _light_now["sun_energy"]
	stage.environment.ambient_light_color = _light_now["ambient_color"]
	stage.environment.background_color = _light_now["background_color"]
	stage.environment.tonemap_exposure = _light_now["exposure"]
	var saturation: float = _light_now["saturation"]
	stage.environment.adjustment_saturation = saturation
	if not is_equal_approx(saturation, 1.0):
		stage.environment.adjustment_enabled = true
	var tilt: float = _light_now["tilt"]
	(stage.tilt.material as ShaderMaterial).set_shader_parameter("strength", _tilt_base * tilt)
	Hd2dSeaBiomeLight.write_dof(stage, _dof, _view_cells, tilt)
	var glare_color: Color = _light_now["glare_color"]
	_glare.set_shader_parameter("strength", _light_now["glare"])
	_glare.set_shader_parameter("tint", Vector3(glare_color.r, glare_color.g, glare_color.b))
	if ground.surface != null:
		var spark_gain: float = _light_now["spark_gain"]
		ground.surface.set_reflections(glare_color, spark_gain)
	var fog: float = _light_now["fog"]
	if not is_equal_approx(fog, _fog_factor):
		_fog_factor = fog
		_apply_fog()


## 目的地标记：点海面的路径终点，或自动航行的舰队目标格（world-map.md §4.5）；都没有时隐藏。
func _update_destination() -> void:
	if markers == null or controls == null:
		return
	var goal: Vector2i = _destination_cell()
	markers.show_destination(ship_point(goal), goal != NO_DESTINATION)


## 当前目的地格；没有时为 NO_DESTINATION。选点过程中不算（那时画光标）。
func _destination_cell() -> Vector2i:
	return Hd2dSeaClick.current_destination(self)


## 港名牌（Hd2dSeaPortLabels.update）：旗舰接近才显示（DEC-SEA-PORT-LABEL-NEAR），选点光标指着的港例外。
func _update_port_labels() -> void:
	if port_labels == null or _ports_data == null or session == null or session.ctx == null:
		return
	var focus: Vector2i = origin + _pick_cursor if _pick != null else _destination_cell()
	port_labels.cursor_pick = _pick != null
	port_labels.update(
		_ports_data,
		session.ctx.state.port_locations,
		Rect2i(origin, Vector2i(WINDOW, WINDOW)),
		_position,
		focus if focus != NO_DESTINATION else Vector2i(-1, -1),
		focus != NO_DESTINATION,
		_weather == &"fog",
		cell_size
	)


## 海战、单挑叠层整屏盖住海上舞台时（主视口关 3D，见 Hd2dOverlayViewport.arrange）释放区块贴图，
## 叠层离开后重新载入；载好前盖载入遮罩，不露出空白海面（主导 2026-10-24：海战显存超预算）。
func _track_overlay() -> void:
	var covered: bool = _active and get_viewport() != null and get_viewport().disable_3d
	if covered == _covered:
		return
	_covered = covered
	if cover != null:
		cover.reset_timer()
	if covered:
		ground.suspend()
		if ground.is_streaming() and cover != null:
			cover.hold()
	else:
		ground.resume()
		_reload_started = Time.get_ticks_usec()
		reload_ms = -1.0


## 载入遮罩：正式区块地形在旗舰处画不出来时盖住，载好后再留几帧（见 Hd2dSeaLoadingCover）。
func _update_cover() -> void:
	if cover == null or ground == null:
		return
	var needed: bool = ground.is_streaming() and not ground.is_ready_at(_position)
	match cover.step(needed, _covered):
		Hd2dSeaLoadingCover.Step.TIMED_OUT:
			# 兜底：一直没载好，强制揭开，改显示离旗舰最近的已载区块（RC-078：原来只露出整屏背景色）
			var shown: String = ground.show_nearest()
			var timeout: int = cover.timeout_ms
			print(
				(
					"NK2_SEA_COVER_TIMEOUT ms=%d at=%s loaded=%d shown=%s chunks=%s"
					% [timeout, _position, ground.loaded_chunks(), shown, ground.describe()]
				)
			)
			push_warning("海上载入遮罩超时 %d 毫秒，已强制揭开" % timeout)
		Hd2dSeaLoadingCover.Step.REVEALED:
			if _reload_started >= 0:
				reload_ms = (Time.get_ticks_usec() - _reload_started) / 1000.0
				_reload_started = -1


## 地面、天气跟到旗舰的连续位置（补间中每帧给）：区块按船中心流式加载，海面画航迹与船首浪。
func _follow_point(point: Vector3) -> void:
	var center: Vector2 = Vector2(point.x, point.z) / cell_size
	var cell: Vector2i = Vector2i((center - Vector2.ONE).floor())
	var direction: Vector2 = player.facing()
	ground.follow(cell, center, direction)
	ground.set_ship(center, direction, _pace.wake, Hd2dSeaGround.ship_length(player, _ships_desc))
	weather_fx.set_focus_point(point)


## 天气层第一次用时配置：贴图 id 在 sea.json 的 weather.textures（S1 美术登记前解析为空，严格模式记缺图），
## 画面宽（格）与镜头俯角取场景描述。
func _configure_weather() -> void:
	if _weather_ready:
		return
	_weather_ready = true
	var textures: Dictionary = {}
	var ids: Dictionary = Hd2dSceneDesc.section(_weather_desc, "textures")
	for key: Variant in ids:
		var id: String = Hd2dSceneDesc.text(ids, str(key), "")
		textures[str(key)] = resolver.resolve(StringName(id), &"hd2d") if resolver != null else null
	var view_cells: float = Hd2dSceneDesc.number(_weather_desc, "view_cells", 40.0)
	var camera: Dictionary = Hd2dSceneDesc.section(desc_reader.scene(&"sea"), "camera")
	weather_fx.configure(textures, view_cells, Hd2dSceneDesc.number(camera, "pitch_degrees", 55.0))
	weather_fx.set_fog_params(Hd2dSeaFog.layer_params(_weather_desc))


## 距离雾归舞台管：各天气的密度、雾天的深度雾与上限见 Hd2dSeaFog（场景描述 weather 段）。
func _apply_fog() -> void:
	var base: bool = Hd2dStage.FOG[stage.tier] and Hd2dSceneDesc.flag(_scene_fog, "enabled", true)
	Hd2dSeaFog.apply(
		stage.environment, _weather_desc, _weather, base, stage.rig.distance, _fog_factor
	)


## 每帧：天气摇晃、闪电提曝光、地貌光照靠向目标、旗舰随浪起伏，目的地标记与载入遮罩跟着状态走。
func _process(delta: float) -> void:
	if weather_fx == null or ground == null:
		return
	wind.advance(delta)
	var shake: Vector3 = weather_fx.camera_shake()
	if shake != stage.rig.shake_offset:
		stage.rig.shake_offset = shake
	stage.attributes.exposure_multiplier = 1.0 + weather_fx.flash_amount() * _flash_exposure
	if not _light_goal.is_empty():
		_biome_clock -= delta
		if _biome_clock <= 0.0:
			_biome_clock = _biome_refresh
			_aim_light(false)
		var k: float = 1.0 - exp(-_biome_rate * delta)
		_light_now = Hd2dSeaBiomeLight.blend(_light_now, _light_goal, k)
		_write_light()
	_update_daylight(delta)
	zoom.step(self, delta)
	if _camera.step(delta, _pace.period(step_duration()), cell_size):
		_aim_camera()
	_update_destination()
	_track_overlay()
	weather_fx.place_fog_clear(stage.camera())
	if port_labels != null:
		port_labels.place(stage.camera())
		if port_labels.sync_hover(self):
			_update_port_labels()
			port_labels.place(stage.camera())
	_update_cover()
	if _active and not presented and _is_presentable():
		presented = true
		presentation_ready.emit()
	if port_glow != null and (ports.night or port_glow.glow_count() > 0):
		port_glow.update_glow(stage.camera(), ports.glow_points())
		villages.update_glow(stage.camera())
	if ground.terrain != null:
		ports.light_chunks(
			ground.terrain.visible_chunks(), player.position if player != null else Vector3.ZERO
		)
	if player != null:
		var center: Vector2 = Vector2(player.position.x, player.position.z) / cell_size
		var direction: Vector2 = player.facing()
		var length: float = Hd2dSeaGround.ship_length(player, _ships_desc)
		player.set_pose(ground.ship_pose(center, direction, length))
		if _active and presented and not _covered and animation_speed > 0:
			ground.animate_water(delta, center, direction, ports.night_amount)
		if _pace.ease_wake(delta, _tween != null and _tween.is_running()):
			ground.set_ship(center, direction, _pace.wake, length)


## 镜头对准旗舰加偏移（偏移靠向规则视窗中心，见 Hd2dSeaCameraFollow）。
func _aim_camera() -> void:
	stage.focus_on(player.position + _camera.offset)


## 船的表现位置：停港时让到徽标旁边的海面上（Hd2dPortMarkerLayer.berth，key 缺省为旗舰），其余同 ship_point。
func _berth_point(cell: Vector2i, length_cells: float, key: int = -2, heading: int = -1) -> Vector3:
	var map: WorldMapDef = _ports_data.world_map() if _ports_data != null else null
	return ship_point(ports.berth(cell, map, length_cells, key, heading) if ports else cell)


func ship_point(cell: Vector2i) -> Vector3:
	return Hd2dSeaFleetLayer.ship_point(cell, cell_size)


func visible_fleet_count() -> int:
	return fleets.drawn.size() if fleets != null else 0


## 旗舰的表现位置（停港让位，在海上按格内分数连续摆放，见 Hd2dSeaFleetLayer.fleet_point）。
func _flagship_point() -> Vector3:
	var berth: Vector3 = _berth_point(_position, player.length_cells)
	return Hd2dSeaFleetLayer.fleet_point(session.ctx.state.player_fleet(), berth, cell_size)


func play_step(from: Vector2i, to: Vector2i, heading: int) -> void:
	var goal: Vector3 = (
		_flagship_point() if to == _position else _berth_point(to, player.length_cells)
	)
	_play_points(_berth_point(from, player.length_cells), goal, heading)
	await animation_finished
	# 不在本节点的信号发射栈内交还调用方，避免调用方立即释放被锁节点。
	await get_tree().process_frame


## 一步补间（只起不等，免得视图释放后协程恢复报错；要等走完用 play_step）：从 start 走到 goal，太远时直接落位。
func _play_points(start: Vector3, goal: Vector3, heading: int) -> void:
	_cancel_animation(false)
	_heading = heading
	player.set_heading(heading, false)
	if start.distance_to(goal) > Hd2dSeaFleetLayer.STEP_SNAP_CELLS * cell_size:
		start = goal
	var move: Callable = Hd2dSeaArc.motion(self, start, goal, heading)
	_place_ship(start)
	_tween_goal = goal
	var seconds: float = _pace.duration(start.distance_to(goal), _pace.period(step_duration()))
	_pace.shape(start, start.distance_to(goal), seconds, clock.now_usec())
	_tween = create_tween()
	_tween.tween_method(move, 0.0, 1.0, seconds)
	_tween.finished.connect(_step_finished.bind(goal), CONNECT_ONE_SHOT)
	# RC-180：补走上一段走完后等结算的停顿，船速连续（Hd2dSeaStepPace.carry）
	var carry: float = _pace.carry(start, seconds, 0.0, clock.now_usec())
	if carry > 0.0:
		_tween.custom_step(carry)


func _step_finished(target: Vector3) -> void:
	_pace.finished(target, clock.now_usec())
	_place_ship(target)
	animation_finished.emit()


func _place_ship(point: Vector3) -> void:
	player.position = point
	_aim_camera()
	_follow_point(point)
	Hd2dSeaWayfinding.sync_view_overlays(self)


func pick_cell(screen_pos: Vector2) -> Vector2i:
	if stage == null:
		return Vector2i(-1, -1)
	return Hd2dPicker.pick_square(
		stage.camera(), screen_pos, Hd2dSeaClick.pick_bounds(self), cell_size
	)


func cell_screen_position(cell: Vector2i) -> Vector2:
	return Hd2dPicker.screen_of(stage.camera(), Hd2dPicker.square_center(cell, cell_size))


func focus_on(_cell: Vector2i) -> void:
	refresh()


func request_input() -> SeaCommand:
	var result: SeaCommand = SeaCommand.new()
	var owner: FlowContext = session.ctx if session != null else null
	while _tween != null and _tween.is_running():
		await animation_finished
	refresh()
	if not _active or owner == null or session.ctx != owner:
		result.cancelled = true
		return result
	_track_overlay()  # 战斗结束和下一次请求可能在同一帧。
	var voyage: VoyageControl = owner.state.voyage
	var free: bool = controls.steering.enabled and not voyage.anchored
	var blocked: bool = controls.movement_blocked
	if not blocked and not controls.command_pending and not controls.paused:
		var direction: int = controls.next_direction(_position)
		var far: SeaCommand = null if direction >= 0 else seam.next(self)
		if direction >= 0 or far != null:
			_pace.begin_input(step_duration(), clock.now_usec(), free and direction >= 0)
			if direction >= 0:
				seam.clear()
				controls.steering.manual(result, _heading, controls.sea_goal(direction), voyage)
			return result if far == null else far
	controls.waiting = true  # 先开等待：补间中排队的按键、点击先刷出，再轮到无输入步（_arm_idle）
	var wait: float = _pace.idle_wait(clock.now_usec())
	_arm_idle(maxf(idle_seconds(), PAUSED_RECHECK_SECONDS) if controls.paused or blocked else wait)
	while true:
		controls.waiting = true
		var answer: Array = await controls.answered
		if not _active or session.ctx != owner:
			result.cancelled = true
			return result
		if answer[0] == &"idle":
			if answer[1] != _idle_token:
				continue
			if controls.paused or controls.movement_blocked:
				_pace.pause_gap()
				_arm_idle(maxf(idle_seconds(), PAUSED_RECHECK_SECONDS))
				continue
			# 空命令（at-sea.md:408）：自动航行与按住同速（step），松手漂航走整个周期 step + idle。
			controls.waiting = false
			var drift: float = 0.0 if session.ctx.state.voyage.auto_navigation else idle_seconds()
			_pace.begin_tick(step_duration() + drift, clock.now_usec())
			controls.steering.drift(result, _heading, voyage)
			return result
		if answer[0] not in Hd2dSeaClick.SEA_ACTIONS:
			continue
		seam.observe()
		_idle_token += 1
		result.action = answer[0]
		result.value = answer[1]
		# 跨段首步由 seam.aim 同步发出，observe 后远目标仍在，不能套手动转舵。
		var manual: bool = result.action == &"move" and not seam.active()
		_pace.begin_input(step_duration(), clock.now_usec(), free and manual)
		if manual:
			controls.steering.manual(result, _heading, controls.sea_goal(result.value), voyage)
		elif controls.steering.enabled:
			controls.release_held()
		return result

	return result


## 开始一次 seconds 秒的无输入计时，返回代号；关掉 idle_steps 时只换代号不计时。0 秒时延到本帧末交
## （补间走完当帧接下一 tick，不留静止帧；补间中排队的按键先一步延迟刷出，照样优先）。
func _arm_idle(seconds: float) -> int:
	_idle_token += 1
	if idle_steps and is_inside_tree() and seconds <= 0.0:
		_idle_elapsed.call_deferred(_idle_token)
	elif idle_steps and is_inside_tree():
		clock.after(get_tree(), seconds, _idle_elapsed.bind(_idle_token))
	return _idle_token


## 暂停中（偏好、退出确认）也把这一拍交回等待循环按暂停重新计时，否则计时不再重开、海上时间停住（RC-076）。
func _idle_elapsed(token: int) -> void:
	if token == _idle_token and controls != null and controls.is_waiting():
		controls.answered.emit(&"idle", token)


## 松手漂航多出的周期（秒）：海上速度 × IDLE_UNIT_SECONDS（自动航行不加，DEC-AUTOPILOT-PACE）。
func idle_seconds() -> float:
	if session == null or session.ctx == null or session.ctx.state.settings == null:
		return 0.0
	return clampi(session.ctx.state.settings.sea_delay, 0, 10) * IDLE_UNIT_SECONDS


func _target(point: Vector2) -> void:
	if controls.paused:
		return
	# 点到港名牌（徽标）或可见村落屋群优先按对应格算；名牌/屋群浮在地面上方，直接拾取可能落偏。
	var port: Vector2i = port_labels.hit_cell(point) if port_labels != null else Vector2i(-1, -1)
	if _pick != null:
		if _pick.id == &"voyage.destination":
			Hd2dSeaClick.pick_destination(self, point, Hd2dSeaClick.point_cell(self, point, port))
			return
		# RC-118（RCW-0209）：按下即从这里作答，也先按船体命中（原来点停港船报看不见船）；名牌优先。
		var hit: Fleet = Hd2dSeaFleetPick.fleet_at(self, point) if port.x < 0 else null
		var picked_cell: Vector2i = (
			NpcRules.position(hit) if hit != null else (port if port.x >= 0 else pick_cell(point))
		)
		_select_pointer_cell(picked_cell, hit)
		return
	if not controls.waiting or session == null:
		return
	if controls.steering.enabled:
		controls.release_held(true)
	# NAV-18（用户 2026-10-19 定 Q4-A，world-map.md §4.5）：点选框内的海面等于“打开任意点航行 + 选中这一格”，
	# 走原版 AutoPilotFlow.destination（入口置锚、港口/村落格偏移、到达后靠港或登陆确认）。
	var cell: Vector2i = seam.aim(self, point, Hd2dSeaClick.point_cell(self, point, port))
	if cell.x < 0:
		return
	course_accepted.emit()
	_queued_pick = cell
	controls.waiting = false
	controls.answered.emit(&"destination", 0)


func stop_path(release: bool = false) -> void:
	if controls != null:
		if release:
			controls.release_held(true)
		controls.steering.clear()
		controls.stop_path()


## 海上指令列开合：开列清方向、转向目标与旧路径并暂停漂航节奏；收列重设无输入计时。
func on_menu_toggled(opened: bool) -> void:
	Hd2dSeaClick.on_menu_toggled(self, opened)


func request_sidebar(action: StringName) -> void:
	if _active and controls != null and not controls.paused:
		controls.action_pressed(action)


func on_event(event: GameEvent) -> void:
	var started: int = FrameLog.begin()  # RC-443：视图处理事件计时（含 refresh）
	if event.type in [&"combat.started", &"combat.duel_started"]:
		_track_overlay()  # 战场已入树，同帧就隔离输入。
	if event.type in [&"combat.preparing", &"combat.ended"]:
		_combat_pending = event.type == &"combat.preparing"  # 投降、逃跑可能不经过 started。
		set_input_paused(_input_paused)
	if event.type == &"voyage.moved":
		if event.data.has("moved") and not event.data.get("moved", true):
			# 某个中间方向受阻时，仍允许下一拍转离岸线。
			if controls != null:
				controls.stop_path()
		var previous: Vector2i = _position
		var shown: Vector3 = player.position
		refresh(false)
		var heading: int = event.data.get("heading", _heading)
		if previous.x < 0:
			shown = _flagship_point()
		var direct: bool = Hd2dSeaArc.active(self)
		var snap: float = cell_size * Hd2dSeaSurface.CONTINUOUS_CELLS
		_play_points(shown, _pace.goal_for(_flagship_point(), snap, direct), heading)
	elif event.type == &"world.sea_view":
		refresh()
	elif event.type in Hd2dSeaClick.STOP_EVENTS:
		if event.type in [&"voyage.arrived", &"voyage.landed"]:
			seam.clear()
		stop_path()
		refresh()
	FrameLog.lap(&"sea_view_moved" if event.type == &"voyage.moved" else &"sea_view_event", started)


func leave() -> void:
	if ground != null:
		ground.reset_ambient()
	_active = false
	_combat_pending = false
	set_input_paused(false)  # 离场后即使仍在树内也不收输入。
	seam.clear()
	if _covered:
		_covered = false
		ground.resume()
	stop_path()
	if _pick != null:
		picked.emit(Choice.cancel())
	if controls != null:
		var was_waiting: bool = controls.is_waiting()
		controls.set_map_mode(false)
		if was_waiting:
			controls.answered.emit(&"cancel", 0)
	_cancel_animation()


func _cancel_animation(notify: bool = true) -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
		if notify:
			animation_finished.emit()


func pick_on_map(spec: MapPickSpec) -> Choice:
	if not _active or session == null or session.ctx == null:
		return Choice.cancel()
	var owner: FlowContext = session.ctx
	stop_path()
	controls.waiting = false
	controls.set_map_mode(true)
	_pick = spec
	# 光标从旗舰所在格起步（线 7 2026-11-15：登陆只选旗舰周围 8 格）；鼠标模式先不画，按方向或拖动时再出现。
	_set_cursor(_position - origin if _position.x >= 0 else Vector2i.ZERO)
	if markers.pointer:
		markers.hide_cursor()
	var result: Choice = Hd2dSeaClick.take_queued_pick(self, spec)
	if result == null:
		result = await picked
	if session.ctx != owner:
		result = Choice.cancel()
	_pick = null
	controls.set_map_mode(false)
	markers.hide_cursor()
	_update_port_labels()
	return result


## fleet_uid ≥ 0 时作答带上 MapPickSpec.FLEET 前缀的舰队 uid（侦察认点中的那艘）。
func select_map_cell(cell: Vector2i, fleet_uid: int = -1) -> bool:
	if _pick == null or controls.paused:
		return false
	for option: MenuOption in _pick.options:
		if not option.enabled or option.label == null or option.label.args.size() < 2:
			continue
		var x: int = option.label.args[0]
		var y: int = option.label.args[1]
		if cell == Vector2i(x, y):
			var answer: Choice = Choice.answer(option.value)
			if fleet_uid >= 0:
				answer.text = MapPickSpec.FLEET + str(fleet_uid)
			picked.emit(answer)
			return true
	return false


func _set_cursor(cursor: Vector2i) -> void:
	_pick_cursor = Vector2i(posmod(cursor.x, PICK_SPAN), posmod(cursor.y, PICK_SPAN))
	markers.show_cursor(ship_point(origin + _pick_cursor))
	_update_port_labels()


func _map_direction(direction: int) -> void:
	if _pick == null or direction not in [0, 2, 4, 6]:
		return
	_set_cursor(_pick_cursor + TravelInput.SEA_DIRS[direction])


func _map_confirm() -> void:
	if not select_map_cell(origin + _pick_cursor):
		controls.waiting = true


func _map_cancel() -> void:
	if _pick != null:
		picked.emit(Choice.cancel())


func _unhandled_input(event: InputEvent) -> void:
	if zoom.handle_input(self, event):
		return
	if _pick == null or controls.paused:
		return
	Hd2dSeaClick.handle_pick(self, event)


func _hover_pointer_cell(cell: Vector2i) -> void:
	if cell.x >= 0:
		_set_cursor((cell - origin).clamp(Vector2i.ZERO, Vector2i(PICK_SPAN - 1, PICK_SPAN - 1)))


## fleet：点中的舰队（随作答交回 uid，侦察据此认出点的是哪一艘）；没点中船为 null。
func _select_pointer_cell(cell: Vector2i, fleet: Fleet = null) -> void:
	# 原协议限 0..22 选框；RC-118（RCW-0209）：侦察窗口 24 格，框外的格只要是本次选项也照样作答。
	var uid: int = fleet.uid if fleet != null else -1
	if not Rect2i(origin, Vector2i(PICK_SPAN, PICK_SPAN)).has_point(cell):
		select_map_cell(cell, uid)
		return
	_set_cursor((cell - origin).clamp(Vector2i.ZERO, Vector2i(PICK_SPAN - 1, PICK_SPAN - 1)))
	if not select_map_cell(origin + _pick_cursor, uid):
		controls.waiting = true


func player_screen_rect() -> Rect2:
	if stage == null or not player.is_inside_tree():
		return Rect2()
	var center: Vector2 = Hd2dPicker.screen_of(stage.camera(), player.position)
	var top: Vector2 = Hd2dPicker.screen_of(stage.camera(), player.position + Vector3(0, 2, 0))
	var height: float = maxf(1.0, center.y - top.y)
	return Rect2(center - Vector2(height * 0.5, height), Vector2(height, height))


func set_input_paused(value: bool) -> void:
	_input_paused = value
	if controls != null:
		var interrupted: bool = _covered or _combat_pending or not _active
		if interrupted:
			_queued_pick = Vector2i(-1, -1)
			controls.steering.clear()
		controls.set_paused(value or interrupted)


func step_duration() -> float:
	return step_seconds(animation_speed)
