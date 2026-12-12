# 单挑甲板读招的余额拉锯条（B 方案）：木条两端红色船舷（切图 tug_bar，九宫只横向拉伸），黄铜标记（marker）在余额处；
# 余额推向右端是你占优。标记进了哪头的船舷区（rail 比例），那头叠红光。取不到切图时退回占位画法。
class_name HdDuelDeckTug
extends Control

const RAIL: Color = Color("9e2b25")
## 设计坐标：现状细木条；定稿 B/05 粗木板（ui:hd2d.duel_top.tug.bar，两端大块红皮护角，1920 尺度）
## 与方形铜扣（.tug.buckle，41×72）。
const BAR_RECT: Rect2 = Rect2(660, 50, 600, 56)
const PLANK_RECT: Rect2 = Rect2(587, 67, 701, 92)
const PLANK_ART: String = "ui/duel_top/tug_bar"
const BUCKLE_ART: String = "ui/duel_top/tug_buckle"

var value: int = 100
var top: int = 200
var rail: int = 40
## 进了船舷区叠红光提醒；单挑或引导结束后关掉（结束页上不留红块，主导 11-12）。
var warn: bool = true
## 界面缩放（设计 1920 下为 1），切图边宽随它。
var k: float = 1.0
## 定稿粗木板与方形铜扣到货就用，没有走现状（主导 11-20）。
var _plank: bool = HdDuelDeckArt.has(PLANK_ART)
var _buckle: bool = HdDuelDeckArt.has(BUCKLE_ART)
var _marker: Texture2D = HdDuelDeckArt.tex(BUCKLE_ART if _buckle else "marker")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 摆位（设计坐标）：有定稿粗木板时按 PLANK_RECT，否则照旧。
func rect() -> Rect2:
	return PLANK_RECT if _plank else BAR_RECT


func _draw() -> void:
	var area: Rect2 = Rect2(Vector2.ZERO, size)
	var zone: float = size.x * rail / maxf(top, 1)
	var style: HdDuelDeckNine = (
		HdDuelDeckArt.nine(PLANK_ART, k, 1.0) if _plank else HdDuelDeckArt.nine("tug_bar", k)
	)
	if style != null:
		draw_style_box(style, area)
	else:
		draw_rect(area.grow(4), Color(0, 0, 0, 0.35))
		draw_rect(area, Color("4a2e1a"))
		for side: int in 2:
			draw_rect(Rect2(0.0 if side == 0 else size.x - zone, 0, zone, size.y), RAIL)
	for side: int in 2:
		var danger: bool = warn and (value <= rail if side == 0 else value >= top - rail)
		if danger:
			var glow: Rect2 = Rect2(
				0.0 if side == 0 else size.x - zone, size.y * 0.15, zone, size.y * 0.7
			)
			draw_rect(glow, Color(1, 0.15, 0.1, 0.4))
	var x: float = size.x * clampf(float(value) / maxf(top, 1), 0.0, 1.0)
	if _marker != null:
		var ratio: float = 1.0 if _buckle else HdDuelDeckArt.DESIGN_RATIO
		var marker: Vector2 = _marker.get_size() * ratio * k
		draw_texture_rect(
			_marker, Rect2(Vector2(x - marker.x * 0.5, (size.y - marker.y) * 0.5), marker), false
		)
		return
	var knob: Vector2 = Vector2(x, size.y * 0.5)
	draw_circle(knob + Vector2(2, 3), size.y * 0.62, Color(0, 0, 0, 0.4))
	draw_circle(knob, size.y * 0.62, HdDuelDeckBoard.BRASS)
	draw_circle(knob, size.y * 0.36, Color("e8c66a"))
