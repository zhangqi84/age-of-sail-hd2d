# 需求：单挑甲板读招界面（docs/art/duel-deck-ui.md）   验收：无（用户 11-14 RC11 实机反馈回归）
# 出处：发布导出（ModernArtExport）只按美术清单带 content/art 下的原始 PNG，不带引擎导入的纹理；
# 单挑甲板界面原先用 ResourceLoader.exists/load 取切图，发布包里全部取不到，牌面成占位、名牌课名条结算卡没底，
# 文字叠成一团（用户：“单挑教学文字说明和底图都是错乱的”）。改为经 PackFiles 读原始字节。
extends GutTest

const DIR: String = "user://test_duel_deck_art_release"
const SOURCES: Array[String] = [
	"res://game/ui/combat/hd_duel_deck_art.gd",
	"res://game/ui/combat/hd_duel_deck_frame.gd",
	"res://game/ui/combat/hd_duel_deck_tutorial.gd",
	"res://game/ui/combat/hd_duel_deck_round.gd",
	"res://game/ui/combat/hd_duel_deck_card.gd",
	"res://game/ui/combat/hd_duel_deck_board.gd",
]


func after_each() -> void:
	HdDuelDeckArt.reset()


## 没有 .import 的原始 PNG（发布包里的样子）也能读成纹理。
func test_png_reads_raw_file_without_import() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = DIR.path_join("raw.png")
	var image: Image = Image.create(8, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.6, 0.4, 0.2, 1.0))
	image.save_png(path)
	assert_false(ResourceLoader.exists(path), "前提：引擎资源加载器认不出这张图")
	assert_true(HdDuelDeckArt.png_exists(path))
	var texture: Texture2D = HdDuelDeckArt.png(path)
	assert_not_null(texture, "按原始字节读出纹理")
	if texture != null:
		assert_eq(texture.get_size(), Vector2(8, 4))
	assert_null(HdDuelDeckArt.png(DIR.path_join("missing.png")), "没有的图返回空")


## 入库切图经同一条路读到（不是临时占位）。
func test_committed_cuts_resolve() -> void:
	for name: String in ["tray", "card/thrust", "nameplate", "tutorial/bubble"]:
		assert_true(HdDuelDeckArt.has(name), "%s 有正式切图" % name)
		assert_not_null(HdDuelDeckArt.tex(name), "%s 读得到" % name)


## game/ 全目录：content/art 下的路径（含先存进常量再用的）不交给 ResourceLoader、load、preload。
## 发布包里那些图没有导入纹理，这样写会静默退回占位（主导 11-14 要求加防再犯检查）。
## 只放过 HdDuelDeckArt.png：它先经 PackFiles 读原始字节，ResourceLoader 只是兜底。
func test_game_never_loads_content_art_through_resource_loader() -> void:
	var offenders: Array[String] = []
	for source: String in _scripts("res://game"):
		if source.ends_with("hd_duel_deck_art.gd"):
			continue
		var lines: PackedStringArray = FileAccess.get_file_as_string(source).split("\n")
		var names: Array[String] = []
		for line: String in lines:
			var code: String = line.get_slice("#", 0)
			if code.begins_with("const ") and code.contains("res://content/art"):
				names.append(
					code.trim_prefix("const ").get_slice(":", 0).get_slice("=", 0).strip_edges()
				)
		for number: int in lines.size():
			var code: String = lines[number].get_slice("#", 0)
			var loads: bool = (
				code.contains("ResourceLoader.")
				or code.contains(" load(")
				or code.contains("(load(")
				or code.contains("preload(")
				or code.begins_with("load(")
			)
			if not loads:
				continue
			var hit: bool = code.contains("content/art")
			for name: String in names:
				hit = hit or code.contains(name)
			if hit:
				offenders.append("%s:%d %s" % [source, number + 1, code.strip_edges()])
	assert_eq(offenders, [] as Array[String], "content/art 的图要经 ArtResolver / PackFiles 读")


func _scripts(directory: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(directory):
		if file.ends_with(".gd"):
			found.append(directory.path_join(file))
	for child: String in DirAccess.get_directories_at(directory):
		found.append_array(_scripts(directory.path_join(child)))
	return found
