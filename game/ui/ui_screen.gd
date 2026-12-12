# 整屏视图的基类（选主角 APP-5、航海日志 §6.14）：GameUi 收到菜单、确认和输入时先逐个问它们接不接管，
# 接管的视图自己摆版面，回答仍经 GameUi.submit / cancel 交回规则层。
class_name UiScreen
extends Control

## RC-452：正显示的整屏视图（底边提示条按它们让位，HintGuard）。
static var _on_screen: Array[Control] = []

## 回答经它交回规则层（submit / cancel），由 GameUi 或组合根注入。
var host: GameUi


## 收到菜单：要接管就显示并返回 true，否则交回 GameUi 的通用菜单。
func present(_menu: MenuSpec) -> bool:
	return false


## 作答后是否留在画面上（只看不能点，下一个菜单打开时 GameUi 收起）；默认作答即收起。
func lingers(_choice: Choice) -> bool:
	return false


## 留着（lingers）时下一个输入是 kind（&"number" 等）还要不要继续显示；默认收起。
func keeps_for(_kind: StringName) -> bool:
	return false


## 收到确认：要就地确认就返回 true，否则照常弹是/否框。
func ask(_question: TextRef) -> bool:
	return false


## 显示时先拿到输入；处理了返回 true。
func handle_input(_event: InputEvent) -> bool:
	return false


## 显示时盖住设施对白框（造船详情、交易柜台）：设施画面的像章、名牌和留着的台词要让开（RC-250、RC-251）。
func covers_dialogue() -> bool:
	return false


## 自己带着一条正显示的按键提示条（RosterBoard 等）：外层 HUD、设施的提示条整条收起，不许两条并列（RC-458 B7）。
func owns_hints() -> bool:
	return false


## 盖着时设施提示条改放右下角（A3 码-04 定稿帧 15：补给表占满左半，提示条在右下，免得压住面板左下角）。
func hints_right() -> bool:
	return false


## 盖着时连对白框底也藏起来（A3 ⑧ 工作台：定稿帧 11、12 没有对白框）；只在 covers_dialogue 为真时看。
func hides_dialogue() -> bool:
	return false


## 正显示的整屏视图（已释放的剔除）。
static func on_screen() -> Array[Control]:
	var alive: Array[Control] = []
	for screen: Control in _on_screen:
		if is_instance_valid(screen):
			alive.append(screen)
	return alive


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_EXIT_TREE:
		_on_screen.erase(self)
		if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
			_on_screen.append(self)
	if what != NOTIFICATION_VISIBILITY_CHANGED or not covers_dialogue() or host == null:
		return
	if not is_instance_valid(host.facility_view):
		return
	var screens: Array[Control] = host.facility_view.covers.duplicate()
	screens.erase(self)
	if is_visible_in_tree():
		screens.append(self)
	host.facility_view.covers = screens


## 同一帧切换会话时，视图可能已经销毁。延迟回调绑定视图本身，释放后自动取消。
func _fit_when_ready() -> void:
	if is_inside_tree() and visible:
		PanelFit.fit_screen(self)
