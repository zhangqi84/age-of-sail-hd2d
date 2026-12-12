# 需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
# 文本包（asset-packaging.md 第 9 节，线 3）：样例数据目录由 tools/tests/test_text_pack.py 用 Python 打包工具生成；
# TextService 经 PackFiles 从按语言的文本包读回，调用方目录与文本 ID 不变。期望值抄自生成脚本。
extends GutTest

const DATA := "res://tests/fixtures/nkp/text_data"


func before_each() -> void:
	Diagnostics.clear()
	PackFiles.unmount_all()


func after_each() -> void:
	PackFiles.unmount_all()


func test_text_service_reads_locale_packs() -> void:
	var service: TextService = TextService.load_from(DATA.path_join("text"))
	assert_true(PackFiles.is_packed(DATA.path_join("text/ui/zh_hans.json")), "界面键在简体包里")
	var locales: Array[StringName] = service.available_locales()
	assert_eq(locales.size(), 2, "原版繁体不列入可选语言")
	assert_has(locales, &"zh_Hans")
	assert_has(locales, &"zh_Hant")
	assert_eq(service.plain(TextRef.of(&"greeting", ["甲"])), "你好甲")
	assert_eq(service.plain(TextRef.ui("test.ok")), "确定")
	assert_eq(service.plain(TextRef.of(&"story:test.title")), "序章")
	service.set_locale(&"zh_Hant")
	assert_eq(service.plain(TextRef.ui("test.ok")), "確定")
	assert_eq(service.plain(TextRef.of(&"only_original")), "原版", "原版繁体单独成包，仍是回退终点")
	for entry: Dictionary in Diagnostics.history():
		var code: String = str(entry.get("code", ""))
		# 回退到原版繁体时照常记 text.fallback；读包不应再有别的文本诊断。
		assert_true(code == "text.fallback" or not code.begins_with("text."), str(entry))
