# RC-480：按预热清单 content/hd2d/city_prewarm.json 重烤形状顶点包 content/hd2d/city_prewarm_shapes.bin
# （格式与核对见 game/views/hd2d/common/hd2d_prewarm_bake.gd）。tools/hd2d/city_prewarm.gd 写完清单会顺带重烤；
# 只改了引擎版本或单独核对时用本脚本。不需要数据目录。在哪个桌面平台烤都可以（入库的是 macOS 无头烤的）：
# 不同平台三角函数末位不同，Windows 现场生成与包最大差 4.6e-20，画面无差别，用例按 1e-5 容差核对。
# 用法：godot --headless --path <工程> --script res://tools/hd2d/city_prewarm_bake.gd
extends SceneTree


func _initialize() -> void:
	quit(write_bake())


## 读清单、烤包、写文件；返回退出码（0 成功）。
static func write_bake() -> int:
	var list_text: String = FileAccess.get_file_as_string(Hd2dPrewarmBake.LIST)
	var keys: Array[String] = Hd2dPrewarmBake.listed_keys(list_text)
	if keys.is_empty():
		push_error("读不出 " + Hd2dPrewarmBake.LIST)
		return 2
	var data: PackedByteArray = Hd2dPrewarmBake.bake(list_text)
	var check: Dictionary = Hd2dPrewarmBake.unpack(data, keys)
	if not check.has("shapes"):
		push_error("烤出的包核对不过：" + str(check.get("reason", "")))
		return 1
	var out: FileAccess = FileAccess.open(Hd2dPrewarmBake.PATH, FileAccess.WRITE)
	if out == null:
		push_error("无法写入 " + Hd2dPrewarmBake.PATH)
		return 1
	out.store_buffer(data)
	out.close()
	print("形状 %d 种，包 %d 字节，已写 %s" % [keys.size(), data.size(), Hd2dPrewarmBake.PATH])
	return 0
