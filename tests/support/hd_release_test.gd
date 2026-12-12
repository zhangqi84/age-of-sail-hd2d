# C2（规划 2026-11-10）：画面类用例按发布配置跑的共用基类。
# 发布包是 HD 皮肤加 art_release 特性：每个用例前打开发布特性（美术严格模式、发布视图、现代字库），
# 按给定画面尺寸摆窗口与界面倍率、注册输入动作；用例后检查严格模式记下的缺图，再把特性、窗口、
# 倍率还原，不污染同一分片后面的用例（#1201 踩过；global_defaults 另有兜底复位）。
# 点击一律经 RealInput 走真实输入路径。
class_name HdReleaseTest
extends GutTest

## 正式素材目录（ArtResolver 默认的美术根）；只核对指向这里的美术解析记下的缺图。
const ART_ROOT: String = "res://content/art"

## 各图集 index.json 的 assets（只读，按图集名缓存）。
static var _hd_index_cache: Dictionary = {}

## 默认画面尺寸；子类可在 before_each 前改，或在用例里调 use_size。
var screen: Vector2i = Vector2i(1280, 720)
## 索引里根本没有这个键的缺图（多为只在本地美术分支、还没进 main 的新图，调用方按设计回退旧样）
## 默认只记录不判失败；置真则一并判失败（在合并了美术分支的树上核对时用）。
var fail_unindexed: bool = false
var _hd_saved_window: Vector2i
var _hd_saved_probes: Array[Callable] = []
var _hd_diagnostics_mark: int = 0


## 发布导出的特性查询：只多认 art_release，其余照引擎。用静态函数而不是 lambda：特性查询会在
## 后台线程搭场景时调用，lambda 疑引发 recursive_mutex 崩溃（见 tests/art/release_story_ending_walk.gd）。
static func release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


## 把美术解析、视图选择、界面皮肤三处的特性查询切到发布导出；返回原值供 restore_release 还原。
## 不继承本类的脚本（如 SceneTree 走查）也可直接调用。
static func use_release() -> Array[Callable]:
	var saved: Array[Callable] = [
		ArtResolver.feature_probe, ViewSet.feature_probe, UiSkin.feature_probe
	]
	var probe: Callable = release_feature
	ArtResolver.feature_probe = probe
	ViewSet.feature_probe = probe
	UiSkin.feature_probe = probe
	return saved


static func restore_release(saved: Array[Callable]) -> void:
	if saved.size() != 3:
		return
	ArtResolver.feature_probe = saved[0]
	ViewSet.feature_probe = saved[1]
	UiSkin.feature_probe = saved[2]


## 缺图的键在所请求的图集或 shared 的索引里有没有（有键却载不到，才是接线或文件坏了）。
static func indexed(row: Dictionary) -> bool:
	var id: String = str(row.get("id", ""))
	for art_set: String in [str(row.get("requested", "")), "shared"]:
		if art_set.is_empty() or art_set == "classic":
			continue
		if _hd_index_assets(art_set).has(id):
			return true
	return false


static func _hd_index_assets(art_set: String) -> Dictionary:
	if not _hd_index_cache.has(art_set):
		var path: String = ART_ROOT.path_join(art_set).path_join("index.json")
		var assets: Variant = {}
		if PackFiles.exists(path):
			var raw: Variant = JSON.parse_string(PackFiles.read_text(path))
			if raw is Dictionary:
				var table: Dictionary = raw
				assets = table.get("assets", {})
		_hd_index_cache[art_set] = assets if assets is Dictionary else {}
	return _hd_index_cache[art_set]


static func _hd_ids(rows: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for row: Dictionary in rows:
		parts.append(
			"%s(%s/%s)" % [row.get("id", ""), row.get("requested", ""), row.get("reason", "")]
		)
	return ", ".join(parts)


func before_each() -> void:
	_hd_saved_window = get_window().size
	_hd_saved_probes = use_release()
	_hd_diagnostics_mark = Diagnostics.history().size()
	GameInputActions.ensure()
	await use_size(screen)


func after_each() -> void:
	_check_strict_missing()
	restore_release(_hd_saved_probes)
	get_window().size = _hd_saved_window
	UiScale.configure(1.0, 100)
	await wait_process_frames(2)


## 换画面尺寸（窗口与界面倍率一起改），等两帧让布局生效。
func use_size(size: Vector2i) -> void:
	screen = size
	get_window().size = size
	UiScale.configure(1.0, 100, Vector2(size))
	await wait_process_frames(2)


func click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await RealInput.click(get_tree(), get_viewport(), at, button)


func click_control(target: Control) -> bool:
	return await RealInput.click_control(get_tree(), target)


func move(at: Vector2) -> void:
	await RealInput.move(get_tree(), get_viewport(), at)


func hovered(at: Vector2) -> Control:
	return await RealInput.hovered(get_tree(), get_viewport(), at)


## 本用例期间严格模式记下的缺图（art.strict_missing），分成要判失败的和只记录的两组。
func strict_missing() -> Dictionary:
	return strict_missing_since(_hd_diagnostics_mark)


## mark 之后记下的缺图；用例中途清过诊断（历史比 mark 短）就从头看。
static func strict_missing_since(mark: int) -> Dictionary:
	var blocking: Array[Dictionary] = []
	var unindexed: Array[Dictionary] = []
	var history: Array[Dictionary] = Diagnostics.history()
	for index: int in range(0 if history.size() < mark else mark, history.size()):
		var entry: Dictionary = history[index]
		if entry.get("code", &"") != &"art.strict_missing":
			continue
		var row: Dictionary = entry.get("data", {})
		# 指向夹具目录的美术解析（如故意不放图、测占位回退的用例）不算正式素材缺图。
		if str(row.get("art_root", ART_ROOT)) != ART_ROOT:
			continue
		if str(row.get("reason", "")) == "missing" and not indexed(row):
			unindexed.append(row)
		else:
			blocking.append(row)
	return {"blocking": blocking, "unindexed": unindexed}


func _check_strict_missing() -> void:
	check_strict_missing(self, _hd_diagnostics_mark, fail_unindexed)


## 核对 mark 之后的缺图；不继承本类的底座（UiWalkTest）也用这一份。
static func check_strict_missing(test: GutTest, mark: int, with_unindexed: bool = false) -> void:
	var found: Dictionary = strict_missing_since(mark)
	var blocking: Array[Dictionary] = found["blocking"]
	var unindexed: Array[Dictionary] = found["unindexed"]
	if not unindexed.is_empty():
		test.gut.p("C2 发布模式：索引里无键的缺图 %d 项（只记录）：%s" % [unindexed.size(), _hd_ids(unindexed)])
		if with_unindexed:
			blocking.append_array(unindexed)
	test.assert_true(
		blocking.is_empty(), "C2 发布模式：严格模式缺图或用了原版图 %d 项：%s" % [blocking.size(), _hd_ids(blocking)]
	)
