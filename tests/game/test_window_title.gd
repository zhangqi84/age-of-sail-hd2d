# 验收：无（用户 11-18 改名“大航海时代Ⅱ RE”；工程名保持 NewKoukai2，窗口标题按界面语言取本地化名）
extends GutTest


func test_title_follows_interface_language() -> void:
	assert_eq(WindowTitle.text(&"zh_Hans"), "大航海时代Ⅱ RE")
	assert_eq(WindowTitle.text(&"zh_Hant"), "大航海時代Ⅱ RE")


## 读工程文件本身：测试运行器会为每轮改写运行时的 custom_user_dir_name 做隔离。
func test_project_name_stays_ascii_for_package_files() -> void:
	var config: ConfigFile = ConfigFile.new()
	assert_eq(config.load("res://project.godot"), OK)
	var project: String = config.get_value("application", "config/name", "")
	assert_eq(project, "NewKoukai2", "macOS 包内可执行文件与 .pck 随工程名，保持 ASCII")
	var user_dir: String = config.get_value("application", "config/custom_user_dir_name", "")
	assert_eq(user_dir, "Godot/app_userdata/NewKoukai2", "存档目录不随改名")
