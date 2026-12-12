# 海战舰栏的一艘船（§6.8）：只读快照，由视图从查询结果填好。上限为 0 时只写数值、不画比例。
class_name CombatHudUnit
extends RefCounted

var display_name: String = ""
## 船长的人物 id；面板经 UiSkinHd.hero_face 取头像，-1 或无图时留空框。
var captain_id: int = -1
## 船长全名（A2 目标卡第二行）；空串不写。
var captain_name: String = ""
var durability: int = 0
var max_durability: int = 0
var crew: int = 0
var max_crew: int = 0
var cannons: int = 0
var max_cannons: int = 0
