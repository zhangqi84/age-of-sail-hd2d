# gdlint: disable=max-public-methods
# hd2d.md §11.4 V0/V1：HD-2D 城市视图。几何由图块组映射表（content/hd2d/tileset_<n>.json）生成，
# 门旁挂设施挂牌（content/hd2d/city_signs.json）；主角用 hero_sprite，NPC 按港口文化区
# 请求 hd2d:npc:*（缺图时为剪影占位）；通行与门只读 core（CityMapRules、CityMapDef.doors），不复制规则。
class_name Hd2dCityView
extends CityViewBase
signal animation_finished

const HERO_COLOR: Color = Color("e9e2cf")
const ACTOR_COLORS: Array[Color] = [Color("8fb0c8"), Color("c49a6c")]
## 路人按槽号奇偶取两种外观（core 的 CityActorRules）；站位人物按类型 0–3（类型 2 为码头卫兵）。
const WALKER_ROLES: Array[String] = ["walker_a", "walker_b"]
const STAND_ROLES: Array[String] = ["stand_0", "stand_1", "guard", "stand_3"]
const WALKER_SLOTS: int = 4
## 人物挪出建筑格（_actor_point）：离盒体南沿的距离（米）与最多往南找几行（再远就不挪，按原位画）。
## 用户 2026-11-07 看 0.3 米时嫌“人和墙贴得太紧，像纸片”：留到脚下接触影（深 0.4 米）整个落在街面、离墙还有空。
const ACTOR_CLEARANCE: float = 0.75
const ACTOR_PUSH_ROWS: int = 3
## 门贴花缺图时的门格占位色。
const DOOR_COLOR: Color = Color(0.95, 0.72, 0.25, 0.85)
## 遮挡半透明圆：以主角身体中心为圆心，半径按米折算到屏幕（主角身高约 1.5 米）。
## 着色器在半径 45% 以内全强度、往外渐弱到圆边。原为 2.4 米（全强度区约 1.1 米，刚罩住主角）；
## 日本港街道只有 4 格宽，南边 5.5 米的屋顶整片压在主角上，只开一个小洞像站在屋顶里（港 98，C5 美术报），
## 加到 3.6 米让门、挂牌与主角周围一圈都透出来。只淡出比主角近的面，宽街上不受影响。
const FADE_CENTER_HEIGHT: float = 0.75
const FADE_RADIUS_METERS: float = 3.6
## 挂牌另用一个以主角头部为圆心的小圆（2026-10-25 主导定）：人物按俯角拉伸后（hd2d.md §5），站在挂牌正下方时
## 头部与牌板在画面上重叠，牌板比头部近，挡住脸。头高按未拉伸的 SIGN_FADE_HEAD_M 乘人物当前的竖直倍数；
## 半径小，只在牌板盖到头部附近时淡出，站在门口旁边不受影响。
const SIGN_FADE_HEAD_M: float = 1.3
const SIGN_FADE_RADIUS_METERS: float = 0.9
## 主角正前方（以南）这几米处的地面点也当树的遮挡目标（主导 2026-11-18 看印度果阿、锡兰进城图：近处椰子树
## 树冠横在主角脚前，路看不见）：视线穿过的树整棵半透明，同 RC-045；房子不加，免得街对面整排都透。
const TREE_FRONT_METERS: Array[float] = [1.5, 3.0, 4.5]
## 镜头焦点在主角以北这么多米（主导 2026-10-27 看逐港门口图）：44° 俯看时主角站在门前，南边的房子屋顶占去
## 画面下半、门与主角挤在上沿；焦点往北挪，门与主角落到画面中部，前景屋顶少占一截。
const CAMERA_LEAD_M: float = 1.5
## 主角身边的暖光（RC-073 复看）：夜里、黄昏点亮，照亮人物与脚下约四米的路；挂在主角身上随人走。
const HERO_LIGHT_ENERGY: Dictionary = {&"night": 3.0, &"evening": 1.5}
const HERO_LIGHT_COLOR: Color = Color("ffc58a")
const HERO_LIGHT_HEIGHT_M: float = 1.8
const HERO_LIGHT_RANGE_M: float = 5.0
## DEC-MOVE-CONTINUOUS 第 2 期（RC-095）：主角在画面上连续移动（Hd2dCityWalker），按下当帧走、松手当帧停，
## 越过格界才向规则交一步。continuous_default 为新视图的缺省；关掉时回到逐格补间（夹具与旧用例）。
static var continuous_default: bool = true
var session: GameSession
var resolver: ArtResolver
var animation_speed: float = 1.0
## 本视图是否连续移动（缺省取 continuous_default，见上）。
var continuous_walk: bool = continuous_default
var walker: Hd2dCityWalker = Hd2dCityWalker.new()
## 空闲帧（#783）：主角站着等输入时每 CityActorRules.IDLE_FRAME_MODERN_MSEC 毫秒交一次 idle（原版 132 毫秒，
## DEC-MODERNIZE-CITY-IDLE 放慢到 250 毫秒），路人照原版规则走动。
## 关掉时不交（夹具与按步驱动的旧用例）。
var idle_frames: bool = true
var stage: Hd2dStage
var controls: TravelInput
var walk: CityWalkState
var hero: Hd2dCharacter
## 主角身边的暖光（set_hero_light）。
var hero_light: OmniLight3D
## 挂牌的遮挡半透明材质（不与城市盒体共用圆心与半径，见 SIGN_FADE_HEAD_M）。
var sign_fade_materials: Array[ShaderMaterial] = []
var actors: Node3D
## 当前港口的文化区（content/hd2d/culture_regions.json）。
var region: StringName = &"south_europe"
## 一个逻辑格在世界中的米数（hd2d.md §5：原版 32 像素精灵占 2 米，即 1 格 = 1 米）。
var cell_size: float = 1.0
var desc_reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
var geometry: Hd2dCityGeometry
## 港内水面（复用海上水面着色器，Hd2dCityHarbor）；每帧推进浪的时钟。
var harbor: Hd2dCityHarbor
var signs: Node3D
## A2 视图侧（悬停命中、名签挂点、指引标、落点圈）；Hd2dCityWayfinding.active() 为假（开关关）时为空。
var wayfinding: Hd2dCityWayfinding
## A2“菜单让位”：开命令列时主角让到画面左 1/4（set_menu_yield）；王宫区镜头拉远（RC-457，用户 2026-12-05 批准）。
var menu_yield: Hd2dCityMenuYield = Hd2dCityMenuYield.new()
var zoom: Hd2dCityCameraZoom = Hd2dCityCameraZoom.new()
## 搭几何时给开窗算牌板范围的挂牌（Hd2dCitySigns.bind_to）；几何在后台线程搭，要一直保住。
var _slot_maker: Hd2dCitySigns
var _geometry: Node3D
## 挡住主角的房子、树整片淡出的渐变（RCW-0041）与最近一次对焦的遮挡圆 [屏幕位置, 半径, 视深]。
var _house_fades: Hd2dCityFadeRamp = Hd2dCityFadeRamp.new()
var _tree_fades: Hd2dCityFadeRamp = Hd2dCityFadeRamp.new()
var _fade_focus: Array = [Vector2(0.5, 0.5), 0.0, 0.0, -1.0e6]
var _loaded_map: int = -1
var _position: Vector2i = Vector2i(-1, -1)
var _tween: Tween
## 上一帧主角的朝向（Hd2dCityWalker.facing，-1 为站着）：变了才切动作，免得每帧重启走路帧。
var _walk_key: String = ""
## 点选寻路的终点格（RC-042）；没有点选目标时为 (-1, -1)。
var _goal: Vector2i = Vector2i(-1, -1)
var _active: bool = true
var _light_key: Vector2i = Vector2i(-1, -1)
## 当前光照预设名（night、day 等），几何搭好后据此点亮窗里的烛光（9.13.7）。
var _light_name: StringName = &"day"
var _title: Label
var _title_text: String = ""
var _hero_prefix: String = ""
## 场景描述 sprites 段（人物材质与接触影，hd2d-character-walk.md E1、E2、E7）与当前光照预设的人物调色。
var _sprites_desc: Dictionary = {}
var _sprite_tint: Color = Color.WHITE
var _actor_nodes: Dictionary = {}
## 路人的定速走（按槽号，Hd2dCityStroll；RC-162）。
var _strolls: Dictionary = {}
## 空闲帧计时（毫秒）；为负表示还没开始计时（刚进入站着等输入的那一帧不计入）。
var _idle_msec: float = -1.0
## 后台搭建中的几何（background_build）；没有在搭时为空。
var _job: Hd2dCityBuildJob


func configure(owner: GameSession, art: ArtResolver, speed: float = 1.0) -> void:
	_active = true
	session = owner
	resolver = art
	animation_speed = maxf(0.0, speed)
	if hero != null:
		hero.time_scale = animation_speed
	if stage != null:
		stage.art = resolver
		stage.set_tier(Hd2dStage.preferred_tier)
	if wayfinding != null:
		wayfinding.set_art(resolver)


func _ready() -> void:
	stage = Hd2dStage.new()
	stage.name = "Stage"
	stage.art = resolver
	add_child(stage)
	if Hd2dCityWayfinding.active():
		wayfinding = Hd2dCityWayfinding.new()
		wayfinding.setup(self)
		stage.world.add_child(wayfinding)
	var scene_desc: Dictionary = desc_reader.scene(&"city")
	stage.configure(scene_desc)
	cell_size = maxf(0.25, Hd2dSceneDesc.number(scene_desc, "cell_meters", cell_size))
	# 窗口宽高比变了，取景限位的余量跟着变（hd2d.md §6）。
	get_viewport().size_changed.connect(_refocus)
	_sprites_desc = Hd2dSceneDesc.section(scene_desc, "sprites")
	_geometry = Node3D.new()
	_geometry.name = "Geometry"
	stage.world.add_child(_geometry)
	actors = Node3D.new()
	actors.name = "Actors"
	stage.world.add_child(actors)
	hero = Hd2dCharacter.new()
	hero.name = "Hero"
	hero.setup(null, "", Hd2dPlaceholder.figure(HERO_COLOR))
	hero.time_scale = animation_speed
	hero.dress(_sprites_desc)
	hero.set_xray(true)
	stage.world.add_child(hero)
	hero_light = OmniLight3D.new()
	hero_light.name = "HeroLight"
	hero_light.position = Vector3(0.0, HERO_LIGHT_HEIGHT_M, 0.3)
	hero_light.omni_range = HERO_LIGHT_RANGE_M
	hero_light.light_color = HERO_LIGHT_COLOR
	hero_light.visible = false
	hero.add_child(hero_light)
	controls = TravelInput.new()
	controls.city_items = true
	controls.continuous = continuous_walk
	add_child(controls)
	controls.target_selected.connect(_target)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_title = Label.new()
	_title.position = Vector2(8, 4)
	_title.text = _title_text
	layer.add_child(_title)


func enter(_port_id: int, state: CityWalkState) -> void:
	_active = true
	walk = state
	# 进城、出设施一律清掉 walker 里没结算的步（线 2 规则审查 #777）：同一帧越过两条格界、第一步就进了门，
	# 第二步还留在队列里；回城落点恰好是那一格时 refresh 不重摆，那一步会在城里多交一次。
	if state != null:
		walker.place(state.position())
	refresh()
	if continuous_walk and hero != null:
		hero.position = _shown_point()
		_focus(hero.position)


func refresh() -> void:
	if session == null or session.ctx == null or stage == null:
		return
	walk = session.ctx.services.city.get_walk_state()
	if walk == null:
		return
	if _loaded_map != walk.map.map_id:
		_loaded_map = walk.map.map_id
		var port: PortDef = session.ctx.data.port(walk.port_id)
		region = desc_reader.culture_region(port.key if port != null else "")
		_build_geometry()
		# 换港时本地光照修正（Hd2dLightPreset.local_tweak）可能不同：下面照常重选一次光照。
		_light_key = Vector2i(-1, -1)
		_clear_actors()
		for role: String in WALKER_ROLES + STAND_ROLES:
			Hd2dCharacter.warm(resolver, "hd2d:npc:%s:%s" % [region, role])
	_setup_hero()
	var city: CityService = session.ctx.services.city
	var selection: Vector2i = city.get_palette_selection(session.ctx.services.calendar.get_clock())
	if selection != _light_key:
		_light_key = selection
		var presets: Dictionary = desc_reader.lights()
		var tweak: Dictionary = Hd2dLightPreset.local_tweak(presets, walk.map.map_id, region)
		var preset: Hd2dLightPreset = (
			Hd2dLightPreset.from_desc(presets, Hd2dLightPreset.key_for(selection)).tweaked(tweak)
		)
		stage.apply_light(preset)
		stage.apply_local(tweak)
		_light_name = preset.key
		set_hero_light(_light_name)
		if geometry != null:
			geometry.houses.set_glow(_light_name)
		_sprite_tint = preset.sprite_tint
		hero.set_sprite_tint(_sprite_tint)
		for slot: Variant in _actor_nodes.keys():
			var sprite: Hd2dCharacter = _actor_nodes[slot]
			sprite.set_sprite_tint(_sprite_tint)
	_build_actors()
	_position = walk.position()
	if continuous_walk:
		# 正好 45° 穿过格角时一帧越过两条格界，画面比规则快一格，这里拉回格心会丢路径。
		if walker.body.cell() != _position and not walker.settling(_position):
			walker.place(_position)
			hero.position = _shown_point()
			_focus(hero.position)
	elif _tween == null or not _tween.is_running():
		hero.position = feet_point(_position)
		_focus(hero.position)


## 原版按设施门摆开局人物（CityActorRules.initial_actors）；补给港地图除码头外的门都写 0/0 占位，
## 跟着这些门的人站在地图左上角的林子里（RC-254，线 6 发布模式盘点 b/160、b/161）。玩家走不到那里，
## 也没有设施可进，画面不画；core 的人物表与随机序列不变。
func _placeholder_actor(actor: CityActor) -> bool:
	var anchor: Vector2i = CityActorRules.door(walk.map, CityActorRules.PAIRS[actor.slot & 3])
	return anchor == Vector2i.ZERO and maxi(actor.position.x, actor.position.y) <= 3


## 人物左上格 → 脚底着地点：两脚在左上格的下一行（CityMapRules.is_blocked），取两脚之间。
func feet_point(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 1.0) * cell_size, 0.0, (cell.y + 1.5) * cell_size)


## 门面底边中点（米，地面高 0）：与挂牌同一墙面前沿；还没搭城时按两脚格的南沿。点门判定用（Hd2dCityClick）。
func door_front(door: Vector2i) -> Vector3:
	var point: Vector3 = Vector3((door.x + 1.0) * cell_size, 0.0, (door.y + 2.0) * cell_size)
	if _slot_maker != null:
		point.z = _slot_maker.anchor(door).z
	return point


## 路人与站位人物的脚底点：原版把门左右两格的人放在门所在那一行（建筑格），2D 里画在图块上面没问题，
## 3D 里脚点落在墙线上或房子里，半身或整个人被墙挡住（用户 2026-11-06 指出马六甲）。两脚下的格是盒体时
## 往南挪到盒体南沿外 ACTOR_CLEARANCE 米；只改画面，core 的格子、碰撞与对话判定不变。
func _actor_point(cell: Vector2i) -> Vector3:
	var point: Vector3 = feet_point(cell)
	if geometry == null:
		return point
	var row: int = cell.y + 1
	var limit: int = mini(row + ACTOR_PUSH_ROWS, geometry.map.height)
	while (
		row < limit
		and (
			geometry.is_solid(Vector2i(cell.x, row)) or geometry.is_solid(Vector2i(cell.x + 1, row))
		)
	):
		row += 1
	if row == cell.y + 1 or row >= limit:
		return point
	point.z = maxf(point.z, row * cell_size + ACTOR_CLEARANCE)
	return point


## 有效门位 → 门贴花键：有挂牌的设施门用 door_gate，其余（如学者家）用 door_house。
## 只按共用地图的门数据推导，无效门（如 255,255）跳过。
static func door_decals(map: CityMapDef, sign_maker: Hd2dCitySigns) -> Dictionary:
	var decals: Dictionary = {}
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		var cell: Vector2i = Vector2i(x, y)
		if not Hd2dCitySigns.is_valid_door(map, cell, building):
			continue
		var facility: bool = not sign_maker.key_for(building, map.tileset_id).is_empty()
		decals[cell] = "door_gate" if facility else "door_house"
	return decals


## 整城几何在主线程同步搭要几百毫秒（进港长帧，docs/release/perf.md）。background_build 时改在
## WorkerThreadPool 上搭（节点树挂进场景之前可以在线程里建），搭好后由 _process 在主线程挂上，
## 期间舞台的世界节点先隐藏，只露出背景色。
func _build_geometry() -> void:
	_drop_pending_build()
	for child: Node in _geometry.get_children():
		_geometry.remove_child(child)
		child.queue_free()
	geometry = null
	var map: CityMapDef = walk.map
	var building: Hd2dCityGeometry = _new_geometry()
	harbor = Hd2dCityHarbor.for_port(session, walk.port_id, resolver, stage.tier)
	if not background_build:
		var root: Node3D = building.build()
		harbor.add_to(root, building)
		_attach_geometry(building, root)
		return
	stage.world.visible = false
	LoadTrace.stage("city.warm map=%d" % map.map_id)
	Hd2dCityMooredShips.warm(resolver, building.prop_rules)
	Hd2dCityHouseModels.warm(resolver, building.prop_rules, map.map_id, region)
	_job = Hd2dCityBuildJob.new(building)
	_job.harbor = harbor
	_job.rebuild_with = _new_geometry
	_job.start()


## 本港的整城几何（未搭）：图块表、挂牌（同时换上新的挂牌生成器）与道具规则配好。线程搭建撞上缺项时
## BuildJob 用它在主线程重搭一份（RC-409）。
func _new_geometry() -> Hd2dCityGeometry:
	var map: CityMapDef = walk.map
	var table: Dictionary = desc_reader.tileset(map.tileset_id)
	if table.is_empty():
		Hd2dPlaceholder.warn(&"city_tileset", {"tileset": map.tileset_id})
	var building: Hd2dCityGeometry = Hd2dCityGeometry.new(map, table, cell_size, resolver, region)
	_slot_maker = _sign_maker()
	building.door_decals = door_decals(map, _slot_maker)
	Hd2dCitySigns.bind_to(_slot_maker, building)
	building.prop_rules = desc_reader.city_props()
	building.detail = stage.tier
	return building


func _exit_tree() -> void:
	_drop_pending_build()


func _process(delta: float) -> void:
	_walk_frame(delta)
	if not is_inside_tree():
		return  # RC-437：交步当帧走完城市流程并换了阶段（进府邸出结局），本视图已被移出场景树，不能再碰视口。
	_idle_frame(delta)
	_stroll_frame(delta)
	if wayfinding != null:
		var idle: bool = _active and controls != null and not controls.paused
		wayfinding.update(get_viewport().get_mouse_position(), idle, idle and controls.waiting)
	if zoom.advance(delta, self, menu_yield.advance(delta)):
		_refocus()
	if harbor != null and geometry != null:
		harbor.advance(delta)
	var houses_changed: bool = _house_fades.advance(delta)
	if _tree_fades.advance(delta) or houses_changed:
		_push_fades()
	if stage != null and stage.sprite_sharp():
		_update_sharp_sprites()
	if _job == null or not _job.is_done():
		return
	var job: Hd2dCityBuildJob = _job
	_job = null
	_attach_geometry(job.geometry, job.take_root())
	LoadTrace.stage("city.attached")
	stage.world.visible = true
	_refocus()


## 人物免模糊（post.sprite_sharp）：主角与可见路人当前帧贴图及其在屏幕上的矩形交给移轴着色器。
func _update_sharp_sprites() -> void:
	var rects: Array[Rect2] = []
	var textures: Array[Texture2D] = []
	var camera: Camera3D = stage.camera()
	var size: Vector2 = get_viewport().get_visible_rect().size
	var sprites: Array[Hd2dCharacter] = []
	if hero != null:
		sprites.append(hero)
	if actors != null:
		for node: Node in actors.get_children():
			var sprite: Hd2dCharacter = node as Hd2dCharacter
			if sprite != null and sprite.visible:
				sprites.append(sprite)
	for sprite: Hd2dCharacter in sprites:
		var rect: Rect2 = sprite.screen_quad(camera, size)
		if rect.has_area() and sprite.texture != null:
			rects.append(rect)
			textures.append(sprite.texture)
	stage.set_sharp_sprites(rects, textures)


## 换图、离开港口、视图释放时丢掉仍在后台搭的几何：不等任务，交给弃置清单（见 Hd2dCityBuildJob）。
func _drop_pending_build() -> void:
	if _job == null:
		return
	_job.abandon()
	_job = null
	if stage != null:
		stage.world.visible = true


## 城市几何还没挂上场景时为真。靠港时切舞台那一刻漫步状态已清空、还没开始搭（自动存档之后 city.entered 才搭），
## 这段也算：组合根据此挂读取遮罩，否则 HUD 下面露空舞台（RC-024）。离开后为假。
func is_building() -> bool:
	return _job != null or (_active and geometry == null)


func _sign_maker() -> Hd2dCitySigns:
	return Hd2dCitySigns.new(desc_reader.city_signs(), resolver, cell_size)


func _attach_geometry(built: Hd2dCityGeometry, root: Node3D) -> void:
	geometry = built
	_house_fades = Hd2dCityFadeRamp.new()
	_tree_fades = Hd2dCityFadeRamp.new()
	geometry.houses.set_glow(_light_name)
	var map: CityMapDef = geometry.map
	# 取景限位到整张地图（hd2d.md §6）：靠边时主角不居中，画面不露出地图外。
	stage.rig.bounds = Rect2(0.0, 0.0, map.width * cell_size, map.height * cell_size)
	var sign_maker: Hd2dCitySigns = _sign_maker()
	_geometry.add_child(root)
	Hd2dCitySigns.bind_to(sign_maker, geometry)
	sign_fade_materials = []
	sign_maker.fade_materials = sign_fade_materials
	signs = sign_maker.build(map)
	_geometry.add_child(signs)
	Hd2dCityGhost.attach_city(root, signs, geometry, sign_fade_materials)
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		if not Hd2dCitySigns.is_valid_door(map, Vector2i(x, y), building):
			continue
		# HD2D-21、ART-27：门由门贴花 door_gate/door_house 与挂牌表现；贴花有图时不再画门格占位方块，
		# 只在开发期缺图时画黄色方块提示门位。
		var key: String = geometry.door_decals.get(
			Vector2i(x, y), Hd2dCityGeometry.DRAWN_DOOR_DECAL
		)
		if geometry.art_texture("decal", key) != null:
			continue
		var mark: MeshInstance3D = Hd2dPlaceholder.marker(DOOR_COLOR, cell_size * 2.0)
		mark.name = "DoorMark_%d_%d" % [x, y]
		mark.position = feet_point(Vector2i(x, y)) + Vector3(0, 0.03, 0)
		_geometry.add_child(mark)


## 主角帧序列：玩家所选主角的 original:person:{n}（hero_sprite）。
func _setup_hero() -> void:
	var player: PlayerState = session.ctx.state.player if session.ctx.state != null else null
	var prefix: String = "original:person:%d" % (player.hero_id if player != null else 0)
	if prefix != _hero_prefix:
		_hero_prefix = prefix
		Hd2dCharacter.warm(resolver, prefix)
		hero.setup(resolver, prefix, Hd2dPlaceholder.figure(HERO_COLOR))
		walker.facing_side_bias = hero.facing_side_bias()


## 人物节点按槽号复用，只更新位置与朝向；core 判定的人物表就是画面上的人物表，
## 只有跟着占位门站在地图左上角的人不画（_placeholder_actor）。
func _build_actors() -> void:
	var present: Dictionary = {}
	for actor: CityActor in walk.actors:
		if _placeholder_actor(actor):
			continue
		present[actor.slot] = true
		var sprite: Hd2dCharacter = _actor_nodes.get(actor.slot)
		var prefix: String = actor_id_prefix(actor)
		if sprite == null or sprite.base_id != prefix:
			if sprite != null:
				sprite.queue_free()
			sprite = Hd2dCharacter.new()
			sprite.name = "Actor%d" % actor.slot
			sprite.setup(
				resolver, prefix, Hd2dPlaceholder.figure(ACTOR_COLORS[posmod(actor.slot, 2)])
			)
			sprite.dress(_sprites_desc)
			sprite.set_sprite_tint(_sprite_tint)
			actors.add_child(sprite)
			_actor_nodes[actor.slot] = sprite
		# 站位人物只有朝下 idle（hd2d-city.md 第 4.6 节）；路人按 core 的朝向。
		sprite.time_scale = animation_speed
		var walker: bool = actor.slot < WALKER_SLOTS
		var facing: StringName = (
			Hd2dSpriteAnimator.direction_name(actor.direction) if walker else &"down"
		)
		var last: Vector2i = sprite.get_meta(&"cell", actor.position)
		var offset: Vector2i = actor.position - last
		sprite.set_meta(&"cell", actor.position)
		# CITY-20：路人走一格（core 的 CityActorRules 每步至多一格）时排进定速走的队列（RC-162，Hd2dCityStroll）；
		# 新出现、换外观、跳格或关掉动画时直接落位并播 idle。还在走或宽限期里的路人刷新时不打断。
		var stroll: Hd2dCityStroll = _strolls.get(actor.slot)
		if stroll == null or stroll.sprite != sprite:
			stroll = Hd2dCityStroll.new(sprite)
			_strolls[actor.slot] = stroll
		if walker and maxi(absi(offset.x), absi(offset.y)) == 1 and step_duration() > 0.0:
			stroll.push(_actor_point(actor.position), facing)
		elif offset != Vector2i.ZERO or not stroll.walking():
			stroll.place(_actor_point(actor.position))
			sprite.play(Hd2dSpriteAnimator.IDLE, facing)
			sprite.position = _actor_point(actor.position)
	for slot: Variant in _actor_nodes.keys():
		if not present.has(slot):
			var gone: Hd2dCharacter = _actor_nodes[slot]
			gone.queue_free()
			_actor_nodes.erase(slot)
			_strolls.erase(slot)


## 路人沿各自的队列走 delta 秒（RC-162）。
func _stroll_frame(delta: float) -> void:
	for stroll: Hd2dCityStroll in _strolls.values():
		stroll.advance(delta, cell_size, step_duration(), snap_point)


## E9：镜头焦点取整时（camera.snap_focus），人物位置按 1/64 米取整，与焦点同一网格，行走时像素不游动；
## 不取整时（城市，P0 用户试玩“走路地图闪烁”）人物照插值位置走，与镜头同步平滑平移。
func snap_point(point: Vector3) -> Vector3:
	if stage != null and not stage.rig.snap_focus:
		return point
	return Hd2dCameraRig.snap(point, Hd2dBillboard.MODERN_PIXELS_PER_METER)


## NPC 的稳定 ID 前缀 hd2d:npc:{r}:{role}（hd2d-city.md 第 4.6 节）。
func actor_id_prefix(actor: CityActor) -> String:
	var role: String = (
		WALKER_ROLES[posmod(actor.slot, WALKER_ROLES.size())]
		if actor.slot < WALKER_SLOTS
		else STAND_ROLES[posmod(actor.type, STAND_ROLES.size())]
	)
	return "hd2d:npc:%s:%s" % [region, role]


func _clear_actors() -> void:
	for slot: Variant in _actor_nodes.keys():
		var sprite: Hd2dCharacter = _actor_nodes[slot]
		sprite.queue_free()
	_actor_nodes.clear()
	_strolls.clear()


func play_step(from: Vector2i, to: Vector2i, direction: int) -> void:
	if hero == null:
		return
	if continuous_walk:
		# 画面已经连续走到了（Hd2dCityWalker），只核对规则走到的格；不补间、不等帧，城市流程同一帧接着等输入。
		walker.settled(to)
		return
	_cancel_animation(false)
	hero.play(Hd2dSpriteAnimator.WALK, Hd2dSpriteAnimator.direction_name(direction))
	hero.position = feet_point(from)
	_tween = create_tween()
	_tween.tween_method(
		_move_hero.bind(feet_point(from), feet_point(to)), 0.0, 1.0, step_duration()
	)
	_tween.finished.connect(_step_finished.bind(feet_point(to)), CONNECT_ONE_SHOT)
	await animation_finished
	# 不在本节点的信号发射栈内交还调用方，避免调用方立即释放被锁节点。
	await get_tree().process_frame


func _move_hero(weight: float, start: Vector3, target: Vector3) -> void:
	var previous: Vector3 = hero.position
	hero.position = snap_point(start.lerp(target, weight))
	hero.advance(previous.distance_to(hero.position) * Hd2dBillboard.MODERN_PIXELS_PER_METER)
	_focus(hero.position)


func _step_finished(target: Vector3) -> void:
	# 不在这里落回 idle：连续走格时相位要跨格累计（§5），等待玩家输入时才停步。
	hero.position = target
	_focus(target)
	animation_finished.emit()


## A2：港内命令列开、关时镜头让位（主角到画面左 1/4，地图边夹住时挪到极限），SECONDS 秒缓动。
func set_menu_yield(on: bool) -> void:
	menu_yield.target = 1.0 if on else 0.0


func _refocus() -> void:
	if hero != null and stage != null:
		_focus(hero.position)


## 镜头跟随主角，并把主角的屏幕位置交给城市盒体的遮挡半透明与移轴焦带（E6：焦带对准主角身体所在行）。
func _focus(point: Vector3) -> void:
	# 取景避让界面（hd2d.md §6）：顶栏、右侧命令列占去的像素不算在主角的安全框里。
	stage.rig.insets = Hd2dCameraRig.insets_from(
		GameHud.reserved_rects(), get_viewport().get_visible_rect().size
	)
	stage.focus_on(point - Vector3(0, 0, CAMERA_LEAD_M) + menu_yield.offset(stage.rig))
	var camera: Camera3D = stage.camera()
	var size: Vector2 = get_viewport().get_visible_rect().size
	var body: Vector3 = point + Vector3(0, FADE_CENTER_HEIGHT, 0)
	if size.y <= 0 or camera.is_position_behind(body):
		if geometry != null:
			geometry.set_focus(Vector2(0.5, 0.5), 0.0, 0.0)
		return
	var screen: Vector2 = camera.unproject_position(body)
	stage.set_tilt_focus(screen.y / size.y)
	var head: Vector3 = point + Vector3(0, SIGN_FADE_HEAD_M * hero.height_scale(), 0)
	var sign_focus: Array = fade_focus(camera, head, SIGN_FADE_RADIUS_METERS, size)
	for material: ShaderMaterial in sign_fade_materials:
		material.set_shader_parameter(&"focus_uv", sign_focus[0])
		material.set_shader_parameter(&"focus_radius", sign_focus[1])
		material.set_shader_parameter(&"focus_depth", sign_focus[2])
	if geometry == null:
		return
	var focus: Array = fade_focus(camera, body, FADE_RADIUS_METERS, size)
	var focus_uv: Vector2 = focus[0]
	var focus_radius: float = focus[1]
	var focus_depth: float = focus[2]
	# 挡住主角身体或头顶的房子整栋半透明（RC-073），树整棵半透明（RC-045 复看）。
	var targets: Array[Vector3] = [body, head]
	var eye: Vector3 = camera.global_position
	var cuts: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(
		geometry.houses.occluder_houses(),
		eye,
		targets,
		point,
		geometry.houses.tower_size(),
		geometry.leftover_boxes,
		Hd2dSceneDesc.number(
			Hd2dSceneDesc.section(geometry.prop_rules, "houses"),
			"cutaway_m",
			Hd2dCityOccluders.NO_CUT
		),
		Hd2dSceneDesc.flag(
			Hd2dSceneDesc.section(geometry.prop_rules, "houses"), "occlusion_cut", true
		)
	)
	var hit: Array[AABB] = []
	hit.assign(cuts.keys())
	_house_fades.want(hit, cuts)
	var tree_targets: Array[Vector3] = targets.duplicate()
	tree_targets.append_array(Hd2dCityOccluders.front_ground(point, TREE_FRONT_METERS))
	_tree_fades.want(Hd2dCityOccluders.trees(geometry.tree_spots, eye, tree_targets))
	_fade_focus = [focus_uv, focus_radius, focus_depth, point.z]
	_push_fades()


## 整片淡出的盒子按当前权重交给几何体（渐升渐降由 _process 推进，RCW-0041）。
func _push_fades() -> void:
	if geometry == null:
		return
	var houses: Array[AABB] = _house_fades.boxes()
	var trees: Array[AABB] = _tree_fades.boxes()
	var uv: Vector2 = _fade_focus[0]
	var radius: float = _fade_focus[1]
	var depth: float = _fade_focus[2]
	geometry.set_focus(
		uv,
		radius,
		depth,
		houses,
		trees,
		_house_fades.weights(houses),
		_tree_fades.weights(trees),
		_house_fades.cuts(houses)
	)
	# 屏幕圆只淡出主角脚下以南的面（RC-163：贴门时身后的立面不再大片抖动透明）。
	var feet_z: float = _fade_focus[3]
	for material: ShaderMaterial in geometry.fade_materials + geometry.tree_fade_materials:
		material.set_shader_parameter(&"focus_z", feet_z)


## 淡出渐变直接跳到终态（截图夹具）。
func _settle_fades() -> void:
	_house_fades.settle()
	_tree_fades.settle()
	_push_fades()


## 主角身边的暖光（RC-073 复看：夜里人和脚下的路要看得清）：按光照预设名取 HERO_LIGHT_ENERGY，没有时关。
func set_hero_light(key: StringName) -> void:
	if hero_light == null:
		return
	var energy: float = HERO_LIGHT_ENERGY.get(key, 0.0)
	hero_light.light_energy = energy
	hero_light.visible = energy > 0.0


## 遮挡半透明的圆：[屏幕位置（0–1）、半径（屏幕高度为 1）、视深（米）]；点在镜头后面时半径为 0。
static func fade_focus(camera: Camera3D, center: Vector3, radius_m: float, size: Vector2) -> Array:
	if size.y <= 0 or camera.is_position_behind(center):
		return [Vector2(0.5, 0.5), 0.0, 0.0]
	var screen: Vector2 = camera.unproject_position(center)
	var edge: Vector2 = camera.unproject_position(center + camera.global_basis.x * radius_m)
	var depth: float = -(camera.global_transform.affine_inverse() * center).z
	return [screen / size, screen.distance_to(edge) / size.y, depth]


func pick_cell(screen_pos: Vector2) -> Vector2i:
	if stage == null or walk == null:
		return Vector2i(-1, -1)
	return Hd2dPicker.pick_square(
		stage.camera(), screen_pos, Rect2i(0, 0, walk.map.width, walk.map.height), cell_size
	)


## 逻辑格在屏幕上的位置（格中心落地点）；拾取往返与触屏测试用。
func cell_screen_position(cell: Vector2i) -> Vector2:
	return Hd2dPicker.screen_of(stage.camera(), Hd2dPicker.square_center(cell, cell_size))


func focus_on(_cell: Vector2i) -> void:
	refresh()


func request_input() -> CityCommand:
	var result: CityCommand = CityCommand.new()
	var owner: FlowContext = session.ctx if session != null else null
	while _tween != null and _tween.is_running():
		await animation_finished
	refresh()
	if not _active or owner == null or session.ctx != owner or walk == null:
		result.cancelled = true
		return result
	if continuous_walk:
		return await _continuous_input(result, owner)
	var direction: int = controls.next_direction(walk.position())
	if direction < 0 and _goal.x >= 0 and walk.position() != _goal:
		# 路人走进了路径（RC-042）：按当前站位重算一次，绕开人物继续走；绕不过去就停下。
		if controls.set_destination(walk.position(), _goal, _passable):
			direction = controls.next_direction(walk.position())
	if direction >= 0 and _crowded_door(walk.position() + CityWalkRules.DIRECTIONS[direction]):
		# 门口站着人：停在跟前等人走开，不去撞他（原版撞人侧滑会把主角沿街推进别家的门）。
		controls.stop_path()
		direction = -1
	if direction >= 0:
		result.action = &"move"
		result.value = direction
		return result
	_goal = Vector2i(-1, -1)
	# 没有自动路径、等待玩家输入：主角停步回 idle。
	hero.settle()
	while true:
		controls.waiting = true
		var answer: Array = await controls.answered
		if not _active or session.ctx != owner:
			result.cancelled = true
			return result
		if answer[0] not in [&"move", &"cancel", &"side_menu", &"return_title", &"idle"]:
			continue
		result.cancelled = answer[0] == &"cancel"
		result.action = answer[0]
		result.value = answer[1]
		return result
	return result


## 连续移动时的等输入：有越过格界的步就立刻交给规则；否则等玩家（方向由 _process 推进主角，越界时交步）。
func _continuous_input(result: CityCommand, owner: FlowContext) -> CityCommand:
	var direction: int = walker.next()
	if direction >= 0:
		result.action = &"move"
		result.value = direction
		return result
	while true:
		controls.waiting = true
		var answer: Array = await controls.answered
		if not _active or session.ctx != owner:
			result.cancelled = true
			return result
		if answer[0] not in [&"move", &"cancel", &"side_menu", &"return_title", &"idle"]:
			continue
		result.cancelled = answer[0] == &"cancel"
		result.action = answer[0]
		result.value = answer[1]
		return result
	return result


## 连续移动：主角显示位置（世界坐标，脚底），与 feet_point 同一换算（格心 x + 0.5 → 世界 x + 1 格）。
func _shown_point() -> Vector3:
	var at: Vector2 = walker.shown()
	return Vector3((at.x + 0.5) * cell_size, 0.0, (at.y + 1.0) * cell_size)


## 连续移动每帧：城市流程在等输入时按方向输入（或点选路径）推进主角，越过格界就交一步；
## 不在等输入（对话、菜单、进门）时原地停下。主角动画按速度朝向切换走与站。
func _walk_frame(delta: float) -> void:
	if not continuous_walk or hero == null or walk == null or not _active or session == null:
		return
	var can_move: bool = controls.waiting and not controls.paused
	var solid: Callable = _blocked if not walker.follower.active() else _not_passable
	var wish: Vector2 = controls.move_vector()
	walker.run = controls.running() if wish != Vector2.ZERO else walker.path_run
	walker.update(delta, wish, solid, can_move)
	walk.fraction = walker.body.fraction()
	var key: String = hero.steer_key(walker.facing(), walker.heading(), walker.top_speed())
	if key != _walk_key:
		hero.steer(key)
		_walk_key = key
	var point: Vector3 = snap_point(_shown_point())
	if point != hero.position:
		# 走路帧按走过的距离推进（与逐格补间 _move_hero 相同）。
		hero.advance(
			hero.position.distance_to(point) * Hd2dBillboard.MODERN_PIXELS_PER_METER, delta
		)
		hero.position = point
		_focus(point)
	if controls.waiting and walker.pending():
		var step: int = walker.next()
		controls.waiting = false
		controls.answered.emit(&"move", step)


## 键盘、手柄连续移动时挡路的格：地形不可走，或在路人的占格里（撞人由推不动时交步交给规则）。
func _blocked(cell: Vector2i) -> bool:
	if session == null or walk == null or not session.ctx.services.city.is_walkable(cell):
		return true
	# 门格不算路人占格（DEC-MOVE-CONTINUOUS 附则 1，CityWalkRules.door_walkthrough）。
	if CityWalkRules.door_walkthrough(walk.map, cell):
		return false
	return CityActorRules.occupied(walk, cell) != 0


## 空闲帧（#783，中文 1fea:BAC6）：城市流程在等输入、主角站着、没有方向输入也没有点选路径时，
## 每 CityActorRules.IDLE_FRAME_MODERN_MSEC 毫秒交一次 idle，由 CityActorRules 更新路人。走步、开面板（暂停）、
## 不在等输入（进出设施、对话、菜单）时不计时，计时清零。
func _idle_frame(delta: float) -> void:
	if not _idle_ready():
		_idle_msec = -1.0
		return
	if _idle_msec < 0.0:
		# 刚开始站着等输入：这一帧的时长里大半是开始等待之前的事（搭城、上一步的补间），从下一帧起计时。
		_idle_msec = 0.0
		return
	_idle_msec += delta * 1000.0
	if _idle_msec < CityActorRules.IDLE_FRAME_MODERN_MSEC:
		return
	# 掉帧时不补发：一帧里最多交一次。
	_idle_msec = fmod(_idle_msec, float(CityActorRules.IDLE_FRAME_MODERN_MSEC))
	controls.waiting = false
	controls.answered.emit(&"idle", 0)


func _idle_ready() -> bool:
	if not idle_frames or not _active or controls == null or walk == null or session == null:
		return false
	if not controls.waiting or controls.paused or controls.move_vector() != Vector2.ZERO:
		return false
	if continuous_walk:
		return walker.facing() < 0 and not walker.pending() and not walker.follower.active()
	if not controls.path.is_empty() or _goal.x >= 0:
		return false
	return _tween == null or not _tween.is_running()


func _not_passable(cell: Vector2i) -> bool:
	return not _passable(cell)


## #326：港内侧栏（键位 / * + = 与按钮列）→ TravelInput 提交 side_menu（MENU26..29）。
func request_sidebar(action: StringName) -> void:
	if _active and controls != null and not controls.paused:
		controls.action_pressed(action)


## 左键点地面、门、挂牌、房子或人物（Hd2dCityClick 换成目标格），寻路走过去；去不了时在点处打红叉。
## 点地不可达：A2 开着时放 C10 红叉切图，否则照旧（Hd2dCityClick.refuse）。
func _refuse(point: Vector2) -> void:
	if wayfinding != null:
		wayfinding.mark_blocked(point)
	else:
		Hd2dCityClick.refuse(self, point)


func _target(point: Vector2) -> void:
	if not controls.waiting or walk == null or session == null:
		return
	var cell: Vector2i = Hd2dCityClick.goal(self, point)
	if cell == walk.position():
		return
	_goal = cell
	if cell.x < 0 or not controls.set_destination(walk.position(), cell, _passable):
		_goal = Vector2i(-1, -1)
		_refuse(point)
		return
	if wayfinding != null:
		wayfinding.mark_goal(cell)
	if continuous_walk:
		# 按格寻路拉直成路点，当帧起步（_walk_frame 跟着路点走，越过格界照常交步）。
		var cells: Array[Vector2i] = Hd2dCityClick.short_of_crowd(self, _goal, controls.path)
		controls.stop_path()
		if cells.is_empty():
			# 门格上站着人、主角已在他跟前（RCW-0181）：不去撞人，原地打红叉等他走开。
			stop_path()
			_refuse(point)
			return
		walker.path_run = controls.target_run
		walker.follower.set_points(
			PathSmoother.smooth(walker.body.position, cells, walker.body.radius, _not_passable)
		)
		return
	var direction: int = controls.next_direction(walk.position())
	if direction >= 0 and _crowded_door(walk.position() + CityWalkRules.DIRECTIONS[direction]):
		stop_path()
		_refuse(point)
		return
	if direction >= 0:
		controls.waiting = false
		controls.answered.emit(&"move", direction)


func stop_path() -> void:
	_goal = Vector2i(-1, -1)
	walker.follower.clear()
	if controls != null:
		controls.stop_path()


## 点选寻路能走的格（RC-042）：地形可走、不是别的设施门格，且不在人物的占格里（终点格与所点人物自己的占格除外）。
## 原来只看地形：门前站着人时主角撞人侧滑一格，下次又直线规划回来，原地来回，每撞 10 次还弹一次台词。
func _passable(cell: Vector2i) -> bool:
	if session == null or walk == null or not session.ctx.services.city.is_walkable(cell):
		return false
	if cell == _goal:
		return true
	# 别的设施门格不走：一踩上就进那家设施（伊斯坦布尔点造船厂，绕人时穿过旅馆门进了旅馆）。
	if CityMapRules.door_at(walk.map, cell) >= 0:
		return false
	# 点的是人物时，他自己周围那一圈不算挡（人物占站位四周 3×3，CityActorRules.occupied）。
	var excluded: int = -1
	for actor: CityActor in walk.actors:
		if actor.position == _goal:
			excluded = actor.slot
	return CityActorRules.occupied(walk, cell, excluded) == 0


## 点的是门、门格上又站着人时，next 是否落在那人的占格里（寻路时把他当作所点人物放行了，迈步前要拦下）。
func _crowded_door(next: Vector2i) -> bool:
	return (
		not CityWalkRules.door_walkthrough(walk.map, next)
		and _goal.x >= 0
		and CityMapRules.door_at(walk.map, _goal) >= 0
		and CityActorRules.occupied(walk, next) != 0
	)


func on_event(event: GameEvent) -> void:
	if wayfinding != null and event.type in Hd2dCityWayfinding.OFF_STREET_EVENTS:
		wayfinding.leave_street()  # RC-347：进门、剧情开头当帧收起指引层。
	if event.type == &"city.moved":
		var before: Vector2i = _position
		refresh()
		if walk == null:
			stop_path()
			return
		if not event.data.get("moved", false):
			stop_path()
		play_step(before if before.x >= 0 else _position, _position, walk.direction)
	elif event.type == &"city.entered":
		refresh()
	elif event.type == &"city.door":
		stop_path()
		if controls != null:
			controls.release_held()


func leave() -> void:
	_active = false
	_drop_pending_build()
	stop_path()
	if controls != null:
		var was_waiting: bool = controls.is_waiting()
		controls.set_paused(false)
		controls.waiting = false
		if was_waiting:
			controls.answered.emit(&"cancel", 0)
	_cancel_animation()


func _cancel_animation(notify: bool = true) -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
		if notify:
			animation_finished.emit()


# 港名由协调器经 TextRef/TextService 格式化；V1 改为界面层的港名牌。
func set_port_title(text: String) -> void:
	_title_text = text
	if _title != null:
		_title.text = text


func set_input_paused(value: bool) -> void:
	if controls != null:
		controls.set_paused(value)


func step_duration() -> float:
	return 0.0 if animation_speed <= 0.0 else 0.8 / animation_speed
