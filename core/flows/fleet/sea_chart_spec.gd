# RC-121：航海图窗口的一屏（全图选格或 2×2 细图）。只读投影，表现层据此画图，回答交回 SeaChartFlow。
# 全图：回答 SeaChartRules.cell_value(所选单元)，取消退出；细图：任意回答回到全图。
class_name SeaChartSpec
extends InfoPanelSpec

const SELECT: StringName = &"fleet.information.chart"
const DETAIL: StringName = &"fleet.information.chart_detail"

## 光标左上格（测绘列、行）；细图时是所看 2×2 的左上格。
var cell: Vector2i = Vector2i.ZERO
var detail: bool = false
## 旗舰世界坐标（舰队标记）。
var fleet_position: Vector2i = Vector2i.ZERO
## WorldState.charted_cells 的副本（行宽 96）。
var charted: Array[bool] = []
## 细图四象限是否已测绘（SeaChartRules.quadrants）；全图时为空。
var quadrants: Array[bool] = []
## 已知港口的世界坐标。原版图上没有港口标记，这是主导 2026-10-30 定的现代补充（RC-121）。
var ports: Array[Vector2i] = []
## 与 ports 一一对应的港名：玩家改过名的用 port_custom，否则用 port_names 的原版港名文本。
## RC-181（DEC-MODERNIZE）：全图放大到自动取景那一档以上、以及细图写港名，密处避让（用户 2026-11-02 选 B，
## 取代 10-30 的“不写港名”）。
var port_names: Array[TextRef] = []
var port_custom: Array[String] = []
var map: WorldMapDef
