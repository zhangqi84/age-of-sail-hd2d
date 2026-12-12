# 批准的OFL字体。繁体“原版点阵字形”选项不做（DEC-NO-ORIGINAL-GLYPHS，用户 2026-11-18 定）。
class_name FontResolver
extends RefCounted


func resolve(locale: StringName) -> Font:
	var raw: Variant = JSON.parse_string(
		PackFiles.read_text("res://content/fonts/font_config.json")
	)
	if not raw is Dictionary:
		return null
	var config: Dictionary = raw
	var path: String = config.get(String(locale), "")
	return load(path) as Font if not path.is_empty() else null


## HD-2D 界面字库（ui-hd2d.md §3）：简体 SC、繁体 TC，Medium 正文、Bold 标题。
## section 为 font_config.json 的段名：hd 为思源黑体子集，hd_serif 为羊皮纸卡片用的思源宋体子集。
## 子集只含游戏现有文字；扩展包新增的字回退到系统字体，不显示方块。
func resolve_hd(locale: StringName, bold: bool = false, section: String = "hd") -> Font:
	var raw: Variant = JSON.parse_string(
		PackFiles.read_text("res://content/fonts/font_config.json")
	)
	if not raw is Dictionary:
		return null
	var config: Dictionary = raw
	var hd: Dictionary = config.get(section, {})
	var weights: Dictionary = hd.get(String(locale), hd.get("zh_Hans", {}))
	var path: String = weights.get("bold" if bold else "medium", "")
	var font: FontFile = load(path) as FontFile if not path.is_empty() else null
	if font == null:
		return null
	var fallback: SystemFont = SystemFont.new()
	fallback.font_names = (
		["Songti SC", "SimSun", "Noto Serif CJK SC"]
		if section == "hd_serif"
		else ["PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC"]
	)
	font.fallbacks = [fallback]
	return font
