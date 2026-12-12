# 验收：无（#179 测试用户目录隔离基础设施）
extends GutTest


func test_gut_has_unique_user_directory_before_tests_run() -> void:
	var custom: bool = ProjectSettings.get_setting("application/config/use_custom_user_dir", false)
	assert_true(custom)
	var name: String = ProjectSettings.get_setting("application/config/custom_user_dir_name", "")
	assert_true(name.begins_with("NewKoukai2-tests/"))
	assert_true(name.contains(str(OS.get_process_id()) + "-"))
	assert_eq(ProjectSettings.globalize_path("user://"), OS.get_user_data_dir() + "/")
