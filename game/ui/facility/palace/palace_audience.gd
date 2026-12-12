# A3 ⑥ 王-03 晋见国王（定稿帧 02，用户问题 2 选 B）：点“晋见国王”、出“势力状况／私掠许可证／免税证”菜单时
# 推近王座——王宫背景以中心放大 1.25 倍，君主胸像以下沿中点放大 1.25 倍（胸像本就居中），0.3 秒推入；
# 回到王宫根菜单或离开设施时 0.3 秒拉回。菜单照根菜单画、末行写“退下”（FacilityChrome.ROOT_LIKE）。
# RC-351：推近时立绘换成国王，拉回时换回大臣（进门台词是大臣说的）。
# RC-362：君主在晋见菜单之前先说首句 453；他一开口（FacilityView.monarch_speaking 变真）就推近换立绘，
# 名牌、像章、大立绘同一句起一起换。
# 只看菜单、不接管：present 永远返回 false，菜单照常由 GameUi 画；规则层与作答不变。
class_name PalaceAudience
extends UiScreen

## 推近这一层的菜单（PalaceGrantFlow）。
const AUDIENCE: StringName = &"palace.grant"
## 回到这一层就拉回（王宫根菜单）。
const ROOT: StringName = &"facility.palace"
const ZOOM: float = 1.25
const SECONDS: float = 0.3

var zoomed: bool = false
var _tween: Tween
## 上一帧君主是否在说话；只在开口那一刻推近，拉回后他仍挂着也不再推。
var _monarch: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func present(menu: MenuSpec) -> bool:
	var view: FacilityView = host.facility_view if host != null else null
	if not is_instance_valid(view):
		return false
	var in_palace: bool = view.visible and view.facility == &"palace"
	if menu.id == AUDIENCE and in_palace:
		if not zoomed:  # RC-362：君主首句已推近时不重启补间。
			_zoom(view, true)
	elif zoomed and (menu.id == ROOT or not in_palace):
		_zoom(view, false)
	return false


## 离开设施时宿主可能不再出菜单：每帧核一次，设施已关就立即还原，不把放大留给下一个设施。
func _process(_delta: float) -> void:
	if host == null:
		return
	var view: FacilityView = host.facility_view
	var speaking: bool = (
		is_instance_valid(view)
		and view.visible
		and view.facility == &"palace"
		and view.monarch_speaking
	)
	var opened: bool = speaking and not _monarch
	_monarch = speaking
	if opened and not zoomed:
		_zoom(view, true)
		return
	if not zoomed:
		return
	if not is_instance_valid(view) or not view.visible or view.facility != &"palace":
		_zoom(view, false, true)


func _zoom(view: FacilityView, inward: bool, instant: bool = false) -> void:
	zoomed = inward
	if is_instance_valid(_tween):
		_tween.kill()
	if not is_instance_valid(view):
		return
	# RC-351：谒见时立绘换成国王，拉回王宫根菜单换回大臣（进门台词是大臣说的）。
	view.palace_audience = inward
	var scale_to: Vector2 = Vector2.ONE * (ZOOM if inward else 1.0)
	view.background.pivot_offset = view.background.size * 0.5
	view.clerk.pivot_offset = Vector2(view.clerk.size.x * 0.5, view.clerk.size.y)
	if instant or not is_inside_tree():
		view.background.scale = scale_to
		view.clerk.scale = scale_to
		return
	_tween = create_tween().set_parallel()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(view.background, ^"scale", scale_to, SECONDS)
	_tween.tween_property(view.clerk, ^"scale", scale_to, SECONDS)
