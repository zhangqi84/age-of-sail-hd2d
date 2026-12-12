# 需求：REQ-M11-APP   验收：ACC-M11-APP、ACC-M13-AUDIO
extends GutTest


func test_published_settings_location_is_fixed_in_code() -> void:
	var script: GDScript = load("res://core/persist/app_settings.gd")
	var constants: Dictionary = script.get_script_constant_map()
	assert_true(constants.has("DIRECTORY"))
	assert_true(constants.has("NAME"))
	if not constants.has("DIRECTORY") or not constants.has("NAME"):
		return
	var directory: String = constants["DIRECTORY"]
	var logical_name: String = constants["NAME"]
	var backend: UserDirSaveBackend = UserDirSaveBackend.new(directory, [logical_name])
	assert_eq(backend._directory.path_join(logical_name + ".json"), "user://settings/settings.json")
	# 实写正式逻辑路径；完整保存/恢复原有文件，不把测试偏好留给真实用户。
	var snapshots: Dictionary[String, PackedByteArray] = {}
	var paths: Array[String] = []
	for suffix: String in [".json", ".bak", ".json.tmp", ".bak.tmp"]:
		var path: String = directory.path_join(logical_name + suffix)
		paths.append(path)
		if PackFiles.exists(path):
			snapshots[path] = PackFiles.read_bytes(path)
	var settings: AppSettings = AppSettings.new(backend)
	assert_eq(settings.save_settings(AppSettings.defaults()), OK)
	assert_true(PackFiles.exists("user://settings/settings.json"))
	check_locale(settings.load_settings(), "zh_hans")
	for path: String in paths:
		if snapshots.has(path):
			var restore: FileAccess = FileAccess.open(path, FileAccess.WRITE)
			assert_not_null(restore)
			if restore != null:
				restore.store_buffer(snapshots[path])
				restore.close()
				assert_eq(PackFiles.read_bytes(path), snapshots[path])
		elif PackFiles.exists(path):
			assert_eq(DirAccess.remove_absolute(path), OK)


func test_real_settings_atomic_backup_and_isolated_whitelist() -> void:
	var directory: String = "user://tests/m3_f_settings"
	var backend: UserDirSaveBackend = UserDirSaveBackend.new(directory, ["settings"])
	var settings: AppSettings = AppSettings.new(backend)
	assert_eq(backend.write_atomic("slot_01", []), ERR_INVALID_PARAMETER)
	assert_eq(backend.write_atomic("../settings", []), ERR_INVALID_PARAMETER)
	assert_eq(backend.write_atomic("settings.bak", []), ERR_INVALID_PARAMETER)
	assert_true(backend.read("../settings.bak").is_empty())
	assert_true(backend.read("slot_01.bak").is_empty())
	assert_true(backend.read("settings.bak.bak").is_empty())
	assert_eq(backend.remove("settings.bak.bak"), ERR_INVALID_PARAMETER)
	assert_eq(backend.remove("../settings.bak"), ERR_INVALID_PARAMETER)
	var document: Dictionary = AppSettings.defaults()
	document["locale"] = "zh_hant"
	assert_eq(settings.save_settings(document), OK)
	document["locale"] = "zh_hans"
	assert_eq(settings.save_settings(document), OK)
	assert_false(backend.read("settings.bak").is_empty())
	var file: FileAccess = FileAccess.open(directory + "/settings.json", FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	var recovered: Dictionary = settings.load_settings()
	check_locale(recovered, "zh_hant")
	# #164批准：白名单名称的单层备份支持删除；主文件及其他路径不受影响。
	var primary: PackedByteArray = backend.read("settings")
	assert_eq(backend.remove("settings.bak"), OK)
	assert_true(backend.read("settings.bak").is_empty())
	assert_eq(backend.read("settings"), primary)
	assert_eq(backend.remove("settings.bak"), ERR_FILE_NOT_FOUND)
	assert_eq(SaveStore.new(backend).list().size(), 0)
	var saves: UserDirSaveBackend = UserDirSaveBackend.new("user://tests/m3_f_saves")
	assert_eq(saves.write_atomic("settings", []), ERR_INVALID_PARAMETER)
	assert_true(saves.read("settings").is_empty())
	assert_true(backend.read("slot_01").is_empty())
	var invalid: UserDirSaveBackend = UserDirSaveBackend.new(
		directory, ["../evil", "a/b", "Bad", ""]
	)
	assert_eq(invalid.write_atomic("../evil", []), ERR_INVALID_PARAMETER)
	assert_eq(invalid.write_atomic("", []), ERR_INVALID_PARAMETER)
	assert_eq(invalid.write_atomic("a/b", []), ERR_INVALID_PARAMETER)
	assert_eq(invalid.write_atomic("Bad", []), ERR_INVALID_PARAMETER)
	for suffix: String in [".json", ".bak", ".json.tmp", ".bak.tmp"]:
		var path: String = directory + "/settings" + suffix
		if PackFiles.exists(path):
			DirAccess.remove_absolute(path)
	assert_true(backend.read("settings.bak").is_empty())


func check_locale(document: Dictionary, expected: String) -> void:
	var actual: String = document["locale"]
	assert_eq(actual, expected)


func test_preference_migration_is_per_instance_not_save_schema() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = '{"settings_version":0,"old_locale":"zh_hant"}'.to_utf8_buffer()
	var migration: AppSettingsMigrations = AppSettingsMigrations.new()
	assert_true(migration.register(0, migrate_preference))
	check_locale(AppSettings.new(backend, migration).load_settings(), "zh_hant")
	check_locale(AppSettings.new(backend).load_settings(), "zh_hans")
	assert_eq(SaveData.SAVE_VERSION, 6)


func migrate_preference(old: Dictionary) -> Dictionary:
	old["locale"] = old["old_locale"]
	old["settings_version"] = 1
	return old
