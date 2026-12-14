# 城内冷启动管线预热：进城遮罩还盖着、后台几何刚搭完时，把镜头短暂拉远覆盖整座城并点亮主角夜灯，
# 让整城的建筑、屋顶、王宫、树、挂牌与位置光组合在遮罩后面一次性进入视锥并编译完管线，
# 再把镜头与夜灯还原回主角正常视点，避免刚启动进城往城里跑动时边跑边补编管线卡顿。
class_name Hd2dCityPipelinePrewarm
extends RefCounted

## 概览视点停留帧数：让渲染管线完成提交与编译后再切回主角正常视点。
const SWEEP_FRAMES: int = 2
## 覆盖整座城市所需的概览距离相对地图长边的倍数（44° 俯角、24° 竖直视野下 2.3 倍可包住整张 96×96 图）。
const OVERVIEW_RATIO: float = 2.3
const META_KEY: StringName = &"_city_pipeline_prewarm"

## 无头测试开关：正式无头运行不拉镜头；单测置真以校验拉远与还原全链路。
static var allow_headless: bool = false


class State:
	extends RefCounted
	var geometry: Hd2dCityGeometry
	var active: bool = false
	var done: bool = false
	var frames_left: int = 0
	var bounds: Rect2 = Rect2()
	var distance: float = 0.0
	var far: float = 0.0


## 加载遮罩每帧调用：仍在后台搭建或正在做全城管线预热时返回真，遮罩继续保持不收。
static func pending(view: Node) -> bool:
	if view != null and view.has_method("is_building") and view.call("is_building"):
		return true
	return step(view)


## 加载遮罩每帧在城市几何搭完后调用；返回真表示仍在预热或刚切回主角视点，遮罩继续保持不收。
static func step(view: Node) -> bool:
	if not view is Hd2dCityView:
		return false
	if DisplayServer.get_name() == "headless" and not allow_headless:
		return false
	var city: Hd2dCityView = view as Hd2dCityView
	if city.stage == null or city.geometry == null or city.geometry.map == null:
		return false
	var state: State = _state_of(city)
	if state.geometry != city.geometry:
		if state.active:
			_restore(city, state)
		state.geometry = city.geometry
		state.done = false
	if state.done:
		return false
	if not state.active:
		_begin(city, state)
		return true
	state.frames_left -= 1
	if state.frames_left > 0:
		return true
	_restore(city, state)
	state.done = true
	return true


## 遮罩超时收起或切离舞台时兜底还原镜头与夜灯，确保画面不会停在拉远态。
static func finish(view: Node) -> void:
	if not view is Hd2dCityView:
		return
	var city: Hd2dCityView = view as Hd2dCityView
	if not city.has_meta(META_KEY):
		return
	var raw: Variant = city.get_meta(META_KEY)
	if raw is State:
		var state: State = raw
		if state.active:
			_restore(city, state)
			state.done = true


## 当前城市视图是否正处于全城概览预热态（供 Hd2dCityCameraZoom / _refocus 避让，防止读走概览距离）。
static func is_active(view: Node) -> bool:
	if not view is Hd2dCityView:
		return false
	var city: Hd2dCityView = view as Hd2dCityView
	if not city.has_meta(META_KEY):
		return false
	var raw: Variant = city.get_meta(META_KEY)
	if raw is State:
		var state: State = raw
		return state.active
	return false


static func _state_of(city: Hd2dCityView) -> State:
	if city.has_meta(META_KEY):
		var raw: Variant = city.get_meta(META_KEY)
		if raw is State:
			return raw
	var created: State = State.new()
	city.set_meta(META_KEY, created)
	return created


static func _begin(city: Hd2dCityView, state: State) -> void:
	if state.active:
		return
	if city.zoom != null:
		city.zoom.reset(city)
	var rig: Hd2dCameraRig = city.stage.rig
	var map: CityMapDef = city.geometry.map
	state.bounds = rig.bounds
	state.distance = city.stage.base_distance if city.stage.base_distance > 0.0 else rig.distance
	state.far = rig.camera.far
	state.frames_left = SWEEP_FRAMES
	state.active = true
	var span: float = maxf(float(map.width), float(map.height)) * city.cell_size
	var overview: float = maxf(state.distance, span * OVERVIEW_RATIO)
	rig.bounds = Rect2()
	rig.distance = overview
	rig.camera.far = maxf(state.far, overview * 2.0)
	city.stage.focus_on(
		Vector3(map.width * city.cell_size * 0.5, 0.0, map.height * city.cell_size * 0.5)
	)
	if city.hero_light != null and not city.hero_light.visible:
		city.hero_light.light_energy = 0.01
		city.hero_light.visible = true


static func _restore(city: Hd2dCityView, state: State) -> void:
	state.active = false
	if city.stage != null and city.stage.rig != null:
		city.stage.rig.bounds = state.bounds
		if state.distance > 0.0:
			city.stage.set_distance(state.distance, true, 1.0)
		else:
			city.stage.rig.distance = state.distance
		if city.stage.rig.camera != null:
			city.stage.rig.camera.far = state.far
	city.set_hero_light(city._light_name)
	if (
		city.is_inside_tree()
		and city.stage != null
		and city.stage.is_inside_tree()
		and city.stage.camera() != null
		and city.stage.camera().is_inside_tree()
		and city.get_viewport() != null
	):
		city._refocus()
