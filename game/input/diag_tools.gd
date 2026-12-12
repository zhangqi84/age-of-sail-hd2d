# 启动参数打开的诊断工具统一装配：输入诊断（InputDiag）与逐帧日志（FrameLog），都默认关闭。
class_name DiagTools
extends RefCounted


static func install(root: Window) -> void:
	var arguments: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	InputDiag.install_from(arguments, OS.get_environment(InputDiag.ENV), root)
	FrameLog.install_from(arguments, OS.get_environment(FrameLog.ENV), root)
