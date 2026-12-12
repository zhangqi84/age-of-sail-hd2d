# 需求：REQ-M13-HELP   验收：ACC-M13-HELP
# #326 线 4：致谢页与许可证页（THIRD_PARTY_NOTICES.md）。
extends GutTest

const CREDITS: Array[String] = [
	"FluidR3 (original version) by Frank Wen, Copyright (c) 2000-02",
	"Mono conversion (FluidR3Mono) by Michael Cowgill, Copyright (c) 2014-17",
	"Adaptation for MuseScore_General.sf2 by S. Christian Collins, Copyright (c) 2018-19",
	"Temple Blocks instrument provided by Ethan Winer, Copyright (c) 2002",
	"Drumline Cymbals provided by Michael Schorsch, Copyright (c) 2016",
]


func _open(locale: String) -> ModernHelp:
	var help: ModernHelp = ModernHelp.new()
	add_child_autofree(help)
	var text: TextService = TextService.load_from("res://content/text")
	text.set_locale(StringName(locale))
	help.open(text, &"classic")
	return help


func test_credits_page_shows_engine_font_and_soundfont_acknowledgements() -> void:
	for locale: String in ["zh_Hans", "zh_Hant"]:
		var help: ModernHelp = _open(locale)
		help.turn_page(ModernHelp.PAGES.find("credits"))
		for token: String in ["Godot Engine", "Fusion Pixel Font", "MuseScore_General"]:
			assert_string_contains(help._body.text, token, "%s 致谢页" % locale)
		for line: String in CREDITS:
			assert_string_contains(help._body.text, line, "%s 原样保留音色库致谢" % locale)


func test_licenses_page_contains_bundled_texts_and_engine_notices() -> void:
	var help: ModernHelp = _open("zh_Hans")
	help.turn_page(ModernHelp.PAGES.size())
	assert_eq(ModernHelp.PAGES[help.page], "licenses")
	var body: String = help._body.text
	assert_true(PackFiles.exists(ModernHelp.LICENSES_PATH), "许可全文随工程入库")
	assert_string_contains(body, PackFiles.read_text(ModernHelp.LICENSES_PATH))
	assert_string_contains(body, "SIL OPEN FONT LICENSE Version 1.1")
	assert_string_contains(body, Engine.get_license_text().strip_edges())
	for component: Dictionary in Engine.get_copyright_info():
		assert_string_contains(body, str(component.get("name", "")))
	assert_false(body.contains(help._label("licenses_missing")))
