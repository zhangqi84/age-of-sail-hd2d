# hd2d.md §11.2：阶段场景的唯一选择点。组合根与 CombatViewHost 只向这里取场景，不写死路径。
# C1 第二步起忠实 2D 视图已删，只有 HD-2D 一套；旧命令行参数 --view=classic 忽略并记诊断。
class_name ViewSet
extends RefCounted

const HD2D: StringName = &"hd2d"
const RELEASE_FEATURE: String = ArtResolver.RELEASE_FEATURE
const OVERRIDE_PREFIX: String = "--view="
## 各阶段场景。
const HD2D_SCENES: Dictionary = {
	&"title": "res://game/scenes/title.tscn",
	&"port": "res://game/scenes/hd2d/port.tscn",
	&"sea": "res://game/scenes/hd2d/sea.tscn",
	&"battle": "res://game/scenes/hd2d/battle.tscn",
	&"duel": "res://game/scenes/hd2d/duel.tscn",
	&"ending": "res://game/scenes/hd2d/ending.tscn",
}

## 导出特性查询；测试可替换以模拟 art_release，不在正式代码里改。
static var feature_probe: Callable = OS.has_feature
## 发布导出：缺场景时记错误而非警告。
var release: bool = false
var _warned: Dictionary = {}


func _init(is_release: bool = false) -> void:
	release = is_release


static func from_environment() -> ViewSet:
	check_args(OS.get_cmdline_user_args())
	var is_release: bool = feature_probe.call(RELEASE_FEATURE)
	return ViewSet.new(is_release)


## 旧参数 --view=：hd2d 是唯一的视图，照旧接受；别的取值（如旧的 classic）忽略，记一条诊断。
static func check_args(arguments: PackedStringArray) -> void:
	for argument: String in arguments:
		if argument.begins_with(OVERRIDE_PREFIX):
			var value: String = argument.trim_prefix(OVERRIDE_PREFIX)
			if value != String(HD2D):
				Diagnostics.warn(&"view.option_retired", {"value": value})


static func stage_for_phase(phase: int) -> StringName:
	match phase:
		GameFlow.Phase.PORT:
			return &"port"
		GameFlow.Phase.SEA:
			return &"sea"
		GameFlow.Phase.ENDING:
			return &"ending"
	return &"title"


## 该阶段使用的视图套，恒为 hd2d。阶段没有场景时诊断一次（发布记错误），场景退回标题。
func kind_for(stage: StringName) -> StringName:
	if not HD2D_SCENES.has(stage) and not _warned.has(stage):
		_warned[stage] = true
		if release:
			Diagnostics.error(&"view.hd2d_scene_missing", {"stage": stage})
		else:
			Diagnostics.warn(&"view.hd2d_scene_missing", {"stage": stage})
	return HD2D


func scene_path(stage: StringName) -> String:
	kind_for(stage)
	return HD2D_SCENES.get(stage, HD2D_SCENES[&"title"])


func load_scene(stage: StringName) -> PackedScene:
	return load(scene_path(stage)) as PackedScene
