# #135：通知只同步转发；挂起写入完成之后桌面退出。
# #207 Android 返回键（主导已定）：交给 back_handler 判断——菜单里等于取消，最外层才询问退出；
# 确认退出时走 suspend_and_quit，与桌面关闭相同先写挂起保护。系统挂起通知照常写入。
class_name PlatformNotificationHook
extends Node
var platform: PlatformServices
var quit_callback: Callable
var audio_pause_callback: Callable
## 返回键处理；未设置时保持旧行为（直接挂起并退出），供无界面的组合使用。
var back_handler: Callable
## 主导 10-27：桌面关窗按钮与 Cmd+Q 先问“要退出游戏吗？”，答“是”再走 suspend_and_quit；
## 未设置时保持旧行为（直接挂起并退出）。
var close_handler: Callable


func setup(services: PlatformServices, quit_handler: Callable = Callable()) -> void:
	platform = services
	quit_callback = quit_handler
	if is_inside_tree() and platform.supports_quit():
		get_tree().set_auto_accept_quit(false)


func _ready() -> void:
	if platform != null and platform.supports_quit():
		get_tree().set_auto_accept_quit(false)


func _notification(what: int) -> void:
	if platform == null:
		return
	if audio_pause_callback.is_valid():
		if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
			audio_pause_callback.call(true)
		elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
			audio_pause_callback.call(false)
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and back_handler.is_valid():
		back_handler.call()
	elif (
		what == NOTIFICATION_WM_CLOSE_REQUEST
		and platform.supports_quit()
		and close_handler.is_valid()
	):
		close_handler.call()
	elif (
		what == NOTIFICATION_WM_GO_BACK_REQUEST
		or (what == NOTIFICATION_WM_CLOSE_REQUEST and platform.supports_quit())
	):
		suspend_and_quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		platform.notify_suspend()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		platform.notify_resume()


## 先同步写挂起保护（条件不符时由回调自行跳过），再退出。
func suspend_and_quit() -> void:
	platform.notify_suspend()
	if quit_callback.is_valid():
		quit_callback.call()
	else:
		get_tree().quit()
