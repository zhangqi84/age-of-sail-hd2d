# gdlint: disable=max-public-methods
# K15 表现层 · 剧情演出层接口（#204，DEC-STORY-MODERN，取代空的 EventStageBase）。
# 需求：REQ-M13-PRESENT   R8：B 级叠加实现与将来的 HD-2D 实现是同一接口的两套实现。
# 演出层只播放画面，不读写游戏状态、不做规则判断、不碰随机；
# 调用顺序由 StoryDirector 按 core 事件（story.window/portrait/illustration 等）决定。
class_name StoryPresenterBase
extends Node

## 玩家用确认动作或点击热区要求推进对话（文字打完则确认，未打完则快进）。
signal advance_requested
## A 级演出中玩家要求跳过。
signal skip_requested

## 演出级别：B 为叠加对话（压暗、说话人轻推），A 为全屏过场，C 为系统性提示（同 B 的版式，不压暗、不推镜）。
const TIER_B: StringName = &"B"
const TIER_A: StringName = &"A"
const TIER_C: StringName = &"C"
## 立绘站位；窗口槽到站位的映射由实现决定。
const STAND_NONE: StringName = &""
const STAND_LEFT: StringName = &"left"
const STAND_CENTER: StringName = &"center"
const STAND_RIGHT: StringName = &"right"


## 注入美术解析器与文字框；文字框负责打字节奏与控制符，演出层只决定版式。
func configure(_art: ArtResolver, _box: GameTextBox) -> void:
	pass


## “跳过”按钮文字由导演组件按当前语言提供（表现层不拼成品字符串）。
func set_skip_label(_text: String) -> void:
	pass


## A 级底幕（StoryPresentation.BACKDROP_*），在 begin_event 之前设定；没有描述时为沿用舞台。
func set_backdrop(_backdrop: StringName) -> void:
	pass


## RC-301：回想重看没有现场舞台，铺解锁时记下的底图（null 收起）。现场演出不用。
func set_backdrop_picture(_texture: Texture2D) -> void:
	pass


## 事件开始：建立演出层。skippable 只对 A 级生效。
func begin_event(_entry: String, _tier: StringName, _skippable: bool) -> void:
	pass


## 事件结束：收起演出层（立绘、插图、压暗）。未经确认的文字页由导演组件处理。
func end_event() -> void:
	pass


## C0：打开或重选窗口 slot（成为当前窗口）；stack 为 core 窗口栈（栈满时 slot 可不在栈中）。
func open_window(_slot: int, _stack: Array[int]) -> void:
	pass


## C5：切换到已在栈中的窗口。
func select_window(_slot: int, _stack: Array[int]) -> void:
	pass


## C3：弹出窗口 slot（-1 表示空栈弹出），current 为此后的当前窗口。
func pop_window(_slot: int, _current: int, _stack: Array[int]) -> void:
	pass


## C4：关闭全部窗口。
func close_windows() -> void:
	pass


## CC/CD：在窗口 slot 显示 KAO 成员 member 的立绘。
func show_portrait(_slot: int, _member: int) -> void:
	pass


## CB 或 A 级描述：显示一张插图（美术 ID），transition 为转场方式。
func show_illustration(_art_id: StringName, _transition: StringName, _seconds: float) -> void:
	pass


## 插图淡出，回到当前舞台。
func hide_illustration(_seconds: float) -> void:
	pass


## A 级镜头：作用于当前插图或场景（推拉、平移、保持）。
func apply_camera(_camera: Dictionary) -> void:
	pass


## 第 2 版：换到 HD-2D 舞台（港口外景、海上预设、室内场景）。3D 实景只用在没有插图的镜头：
## 有插图盖着时实现只记下请求、不加载舞台，插图淡出后再搭（用户与主导 2026-10-22 定）。
## 2D 实现没有 3D 舞台，只记录请求，画面照旧（压暗的当前舞台或全黑底幕，RC-049）。
func show_stage(_stage: Dictionary, _seconds: float) -> void:
	pass


## 第 2 版：收起 HD-2D 舞台，回到底幕。
func hide_stage(_seconds: float) -> void:
	pass


## 第 2 版：在当前舞台上摆放、移动人物（站位、朝向、走到某格、播现成动作）。
func place_actors(_actors: Array[Dictionary]) -> void:
	pass


## RC-175：这一句改由 KAO 成员 member 说（站到当前窗口的位置上），-1 撤回上一句的改挂。
func recast_line(_member: int) -> void:
	pass


## C4：这一句的统一解析结果（核心 StageResolver）；头像改挂、收起与名牌都照它。
func apply_cue(_cue: StageCue) -> void:
	pass


## 未经 C7 确认的文字页因窗口切换而封存：文字留在原窗口旁，下一段文字另起一页。
func seal_page(_slot: int, _text: String) -> void:
	pass


## 文字框版式随当前窗口变化；waiting 为是否在等待玩家确认。
func set_waiting(_waiting: bool) -> void:
	pass


## 跳过时立即完成所有转场，使最终画面与逐步播放一致。
func finish_transitions() -> void:
	pass


## RC-381：剧情中途开打（E8 单挑等）时整层让出画面、不收跳过；全部打完、剧情未完再放回来。
func set_yielded(_yielded: bool) -> void:
	pass


## 只读快照，供测试与调试核对窗口、立绘、插图的出现与关闭。
func snapshot() -> Dictionary:
	return {}
