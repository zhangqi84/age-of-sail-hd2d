# 验收：无（A2 海上 10、11、12 定稿帧：遭遇卡；只发表现事件，不改流程、文字与取随机）
# 侦察情报、交涉、被袭三选期间通知界面“现在面对的是哪支舰队”，界面据此画遭遇卡与目标船圈。
# 载荷：fleet_uid 舰队；layout 版式（row 底部横排／talk 对白上方横排／column 右上竖排）；
# hostile 对方来袭（红圈）；disguised 国籍按侦察口径显示（海盗未识破时显示伪装国，SeaScoutRules.shown_nation）。
class_name SeaEncounterCue
extends RefCounted

const SHOWN: StringName = &"sea.encounter_shown"
const HIDDEN: StringName = &"sea.encounter_hidden"
## 侦察选格范围：origin 为窗口左上角格，size 为边长（格）；size 为 0 表示收起。
const SCOUT_WINDOW: StringName = &"sea.scout_window"


static func show(
	ctx: FlowContext,
	fleet: Fleet,
	layout: StringName,
	hostile: bool = false,
	disguised: bool = true
) -> void:
	if ctx == null or ctx.events == null or fleet == null:
		return
	ctx.events.emit(
		SHOWN,
		{"fleet_uid": fleet.uid, "layout": layout, "hostile": hostile, "disguised": disguised}
	)


static func hide(ctx: FlowContext) -> void:
	if ctx != null and ctx.events != null:
		ctx.events.emit(HIDDEN)


static func scout_window(ctx: FlowContext, origin: Vector2i, size: int) -> void:
	if ctx != null and ctx.events != null:
		ctx.events.emit(SCOUT_WINDOW, {"x": origin.x, "y": origin.y, "size": size})
