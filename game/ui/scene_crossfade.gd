# 战斗转场淡化（主导 10-26，海战缺口第 2 项）：海上进海战、接舷转单挑、单挑回海战、海战回海上原先都是硬切。
# 换场景前把当前画面截成静帧盖在最上层，SECONDS 内淡出露出新画面。只是表现：规则不等它、不读不改状态。
# 演出速度为 0、画质低档（Hd2dStage.preferred_tier）或拿不到画面（无头运行）时跳过，照旧硬切。
# 新画面的地形是后台建的：给了 shown 时静帧先盖着，等它返回 true 再淡出，最多等 MAX_WAIT 秒，超时照常淡出并记警告。
class_name SceneCrossfade
extends CanvasLayer

const SECONDS: float = 0.35
## 盖在战斗视图（5、6）与界面面板之上。
const LAYER: int = 90
## 等新画面就绪的上限（秒，主导 10-26）。
const MAX_WAIT: float = 1.5

var cover_rect: TextureRect
## 新画面是否已可见；无效（未给或对象已释放）时不等。同帧内由调用方设置，下一帧起生效。
var shown: Callable = Callable()
var waited: float = 0.0


## 截下 parent 所在视口的当前画面并开始淡出；跳过时返回 null。
static func cover(parent: Node, speed: float) -> SceneCrossfade:
	if not wanted(parent, speed) or BattleFxParticles.headless():
		return null
	var image: Image = parent.get_viewport().get_texture().get_image()
	return cover_image(parent, image)


static func wanted(parent: Node, speed: float) -> bool:
	return (
		speed > 0.0
		and Hd2dStage.preferred_tier > Hd2dStage.TIER_LOW
		and parent != null
		and parent.is_inside_tree()
	)


## 用给定静帧盖住画面并淡出（测试可直接给图）。
static func cover_image(parent: Node, image: Image) -> SceneCrossfade:
	if image == null or image.is_empty():
		return null
	var fade: SceneCrossfade = SceneCrossfade.new()
	fade.name = "SceneCrossfade"
	fade.layer = LAYER
	fade.cover_rect = TextureRect.new()
	fade.cover_rect.texture = ImageTexture.create_from_image(image)
	fade.cover_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.cover_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.cover_rect.stretch_mode = TextureRect.STRETCH_SCALE
	fade.cover_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.add_child(fade.cover_rect)
	parent.add_child(fade)
	fade._begin.call_deferred()
	return fade


func _begin() -> void:
	while shown.is_valid() and not _is_shown():
		if waited >= MAX_WAIT:
			push_warning("SceneCrossfade：新画面 %.1f 秒内未就绪，照常淡出" % MAX_WAIT)
			break
		await get_tree().process_frame
		waited += get_process_delta_time()
	var tween: Tween = create_tween()
	tween.tween_property(cover_rect, "modulate:a", 0.0, SECONDS)
	tween.tween_callback(queue_free)


func _is_shown() -> bool:
	var value: bool = shown.call()
	return value
