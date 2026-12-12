# 验收：无（#179 注入目录创建失败，验证真实 GUT 启动失败退出）
extends "res://tests/support/isolated_user_directory.gd"


func _create_directory(_path: String) -> Error:
	print("ISOLATION_CREATE_FAILED")
	return ERR_CANT_CREATE
