# 单挑甲板读招（B 羊皮纸方案）的切图来源（美术 2026-11-10 第一批 27 件，docs/art/duel-deck-ui.md §6）。
# 取图顺序：
#   1. 调版式开关：环境变量 NK2_DUEL_ART 或命令行 --duel-art=<绝对目录>，指向美术交付目录
#      local/duel-ui-mockups/cuts/out/（切图入库前用；按文件直接读 PNG，不经导入）；
#   2. 入库位置 res://content/art/shared/ui_hd2d/duel_deck/（美术 PR 合入后默认走这里）；
#   3. 都取不到时用从原型帧裁出的临时图（content/duel/placeholder/），再取不到由调用方退回占位画法。
# 入库切图一律经 png() 读原始 PNG 字节（PackFiles：先查资源包再读散放文件）：发布导出只按美术清单带原图、
# 不带引擎导入的纹理，ResourceLoader 在发布包里找不到 content/art 下的图（用户 11-14 RC11：牌面全成占位、
# 各层没底文字叠在一起）。
# 切图都是 2560 尺度（1920 设计 × 4/3）：画到设计坐标时乘 DESIGN_RATIO 再乘界面缩放。
class_name HdDuelDeckArt
extends RefCounted

const ROOT: String = "res://content/art/shared/ui_hd2d/duel_deck/"
## 名字以 ui/ 开头的切图在 ui_hd2d/ 下的别的目录（定稿 B 补切图：duel_end 终局牌、duel_top 顶栏）。
const UI_ROOT: String = "res://content/art/shared/ui_hd2d/"
const ENV: String = "NK2_DUEL_ART"
const ARG: String = "--duel-art="
const PLACEHOLDER: String = "res://content/duel/placeholder/%s.png"
## 切图像素 → 1920 设计坐标。
const DESIGN_RATIO: float = 0.75
## 切图名 → 临时图名（只有临时图里有的几件）。
const FALLBACK: Dictionary[String, String] = {
	"card/back": "card_back",
	"round_button": "disc",
	"tray": "tray",
	"tug_bar": "tug",
}
## 九宫边距（左、上、右、下，切图像素），照美术 README。
const MARGINS: Dictionary[String, Array] = {
	"tray": [120, 0, 120, 0],
	"nameplate": [150, 0, 70, 0],
	"tug_bar": [90, 0, 90, 0],
	"stance_tag": [40, 20, 24, 36],
	"result_banner": [160, 0, 160, 0],
	"trigger_tag": [40, 0, 40, 0],
	"end_scroll": [30, 60, 30, 90],
	"detail_card": [64, 92, 64, 64],
	"detail_rule": [40, 0, 40, 0],
	"tag_counter": [16, 14, 16, 14],
	"tag_weak": [16, 14, 16, 14],
	"tag_reach": [16, 14, 16, 14],
	"table_panel": [64, 64, 64, 64],
	# 定稿 B 补切图（美术 11-20 从 1920 定稿帧 1:1 抠，是 1920 尺度，nine() 传 ratio 1）。
	"ui/duel_end/plaque": [84, 52, 84, 52],
	"ui/duel_end/tray": [92, 0, 92, 0],
	"ui/duel_end/button_normal": [78, 0, 78, 0],
	"ui/duel_end/button_hover": [78, 0, 78, 0],
	"ui/duel_end/button_pressed": [78, 0, 78, 0],
	"ui/duel_end/button_disabled": [78, 0, 78, 0],
	"ui/duel_top/bar": [56, 14, 56, 16],
	"ui/duel_top/nameplate": [170, 0, 150, 0],
	"ui/duel_top/tug_bar": [132, 0, 132, 0],
	"ui/duel_tray/reveal_frame": [140, 60, 140, 100],
	"ui/duel_tray/table": [180, 60, 180, 80],
	# 定稿 B 第二批（美术 11-21 从 B/05、B/07 1:1 抠，1920 尺度）：已出框、出牌与取消木牌钮；圆钮不九宫。
	"ui/duel_deck2/used_frame": [24, 40, 24, 14],
	"ui/duel_deck2/play_normal": [36, 26, 36, 26],
	"ui/duel_deck2/play_hover": [36, 26, 36, 26],
	"ui/duel_deck2/play_pressed": [36, 26, 36, 26],
	"ui/duel_deck2/play_disabled": [36, 26, 36, 26],
	"ui/duel_deck2/cancel_normal": [36, 18, 36, 18],
	"ui/duel_deck2/cancel_hover": [36, 18, 36, 18],
	"ui/duel_deck2/cancel_pressed": [36, 18, 36, 18],
	# 新手引导（art_source/ui/hd2d/duel_tutorial/README.md）。
	"tutorial/bubble": [55, 55, 55, 55],
	"tutorial/highlight_ring": [48, 48, 48, 48],
	"tutorial/lesson_bar": [32, 0, 32, 0],
	"tutorial/result_bar": [38, 38, 38, 38],
	"tutorial/skip_sign": [24, 0, 24, 0],
	"tutorial/chart_row": [18, 18, 18, 18],
}

## 牌键 → 牌面切图名（不带 card/）。后退的牌键 back 与牌背切图 card/back 同名，牌面另叫 retreat（RC-335）。
const FACE_NAMES: Dictionary[StringName, String] = {&"back": "retreat"}

## 测试用：当作不存在的切图名，用来在有新图的合并树上也能显式构造“没有新图”的环境；正式运行始终为空。
static var hidden: PackedStringArray = []
static var _cache: Dictionary[String, Texture2D] = {}
static var _dev_root: String = ""
static var _dev_checked: bool = false


## name 不带扩展名，如 "tray"、"card/thrust"。
static func tex(name: String) -> Texture2D:
	if name in hidden:
		return null
	if _cache.has(name):
		return _cache[name]
	var found: Texture2D = _load(name)
	_cache[name] = found
	return found


## 有没有这件正式切图（不算临时图）：牌面按它决定用剪影切图还是空白框。
static func has(name: String) -> bool:
	if name in hidden:
		return false
	var dev: String = _dev()
	if not dev.is_empty() and FileAccess.file_exists(dev.path_join(name + ".png")):
		return true
	return png_exists(path(name))


## 切图名对应的资源路径：ui/ 开头的在 ui_hd2d/ 下，别的在 duel_deck/ 下。
static func path(name: String) -> String:
	if name.begins_with("ui/"):
		return UI_ROOT + name.trim_prefix("ui/") + ".png"
	return ROOT + name + ".png"


## 九宫拉伸的底（边距照 README）；scale 为界面缩放（设计 1920 下为 1），ratio 为切图像素到设计像素
## （duel_deck 下是 2560 尺度取 0.75，ui/ 下 1920 尺度的补切图取 1）。
static func nine(name: String, scale: float, ratio: float = DESIGN_RATIO) -> HdDuelDeckNine:
	var art: Texture2D = tex(name)
	if art == null:
		return null
	var style: HdDuelDeckNine = HdDuelDeckNine.new()
	style.texture = art
	style.margins = MARGINS.get(name, [0, 0, 0, 0])
	style.scale = ratio * scale
	return style


## 牌键对应的牌面切图路径（如 "card/thrust"）；有没有这张图由调用方查。
static func face_path(key: StringName) -> String:
	return "card/" + str(FACE_NAMES.get(key, key))


## 牌面切图名：基础牌按牌键；专属与奥义按内容表里的 art；还没解锁主角奥义时打出的通用奥义取 card/ultimate
## （RC-335：新档教学里的奥义就是通用版）；都没有图时专属用空白紫框、奥义用空白金框，别的用空白框。
static func card_face(key: StringName, row: Dictionary, special: bool) -> String:
	var own: String = str(row.get("art", ""))
	if not own.is_empty() and has("card/" + own):
		return "card/" + own
	if key == DeckDuelSide.ULTIMATE:
		return face_path(key) if has(face_path(key)) else "card/blank_ult"
	if not special and has(face_path(key)):
		return face_path(key)
	return "card/blank_ex" if special else "card/blank"


## 测试或换目录后清缓存。
static func reset() -> void:
	_cache.clear()
	_dev_checked = false
	_dev_root = ""


static func _load(name: String) -> Texture2D:
	var dev: String = _dev()
	if not dev.is_empty():
		var image: Image = Image.load_from_file(dev.path_join(name + ".png"))
		if image != null and not image.is_empty():
			image.generate_mipmaps()
			return ImageTexture.create_from_image(image)
	var found: Texture2D = png(path(name))
	if found == null and FALLBACK.has(name):
		found = png(PLACEHOLDER % FALLBACK[name])
	return found


## 读一张 PNG：包里或散放的原图字节优先（开发与发布同一条路），都没有再试引擎导入的资源。
static func png(path: String) -> Texture2D:
	if PackFiles.exists(path):
		var image: Image = Image.new()
		if ArtResolver.decode_image(image, PackFiles.read_bytes(path)) == OK:
			image.generate_mipmaps()
			return ImageTexture.create_from_image(image)
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


static func png_exists(path: String) -> bool:
	return PackFiles.exists(path) or ResourceLoader.exists(path)


static func _dev() -> String:
	if _dev_checked:
		return _dev_root
	_dev_checked = true
	var root: String = OS.get_environment(ENV)
	for arg: String in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with(ARG):
			root = arg.substr(ARG.length())
	if not root.is_empty() and DirAccess.dir_exists_absolute(root):
		_dev_root = root
	return _dev_root
