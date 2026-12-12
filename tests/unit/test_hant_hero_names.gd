# 需求：REQ-M02-TEXT   验收：ACC-X-CONTENT
# 繁体主角译名统一为简体叫法（用户 2026-11-14 定）：若昂、皮耶特•孔蒂、阿蘭、斯皮諾拉，只改显示层；
# 同名的其他人物（約翰•戴維斯、另兩位皮耶德、果阿酒館女侍康迪）保持原版譯名。
extends GutTest

const MAIN: String = "dos-zh:MAIN.EXE:byte:"


func test_hant_hero_names_follow_simplified() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text.set_locale(&"zh_Hant")
	var expected: Dictionary = {
		"0003E606": "若昂",
		"0003E677": "斯皮諾拉",
		"0003E6CE": "皮耶特",
		"0003E6DB": "孔蒂",
		"0003F66E": "若昂",
		"0003F254": "約翰",
		"0003EA20": "皮耶德",
		"0003F0C4": "皮耶德",
		"00040109": "康迪",
	}
	for offset: String in expected:
		var name: String = text.plain(TextRef.of(StringName(MAIN + offset)))
		var want: String = str(expected[offset])
		assert_eq(name, want, offset)
	var line: String = text.plain(TextRef.of(&"dos-zh:SNR2.MES:byte:0000390C"))
	assert_true(line.contains("若昂") and not line.contains("約翰"), line)
	for key: String in ["story:speaker.joao_ferreira", "story:speaker.pieter_conti"]:
		var plate: String = text.plain(TextRef.of(StringName(key)))
		assert_false(plate.contains("約翰") or plate.contains("皮耶德"), plate)
	assert_eq(text.plain(TextRef.of(&"story:gallery.hero.al")), "阿蘭")
