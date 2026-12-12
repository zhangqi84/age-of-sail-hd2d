# #98 FL-5：纯查询输出；历史来源英文DOS合同，中文锚点经M5-A原件独立绑定。
class_name FleetSummary
extends RefCounted
var valid: bool = true
# 中文22648..226A8：逐船u16战力；M5-A已核低16乘积与取整，保留历史诊断策略。
var battles: int = 0
# 中文225A1/225A6船员、22642/22645炮数u16累计，2274E..22758耐久最小值。
var crew: int = 0
var cannons: int = 0
var durability: int = 0
# 英文health-display合同；中文D5A0零DI改1、D5D8..D5E6加权除法锚定。
var health: int = 0
# 中文22743..2274B：面板估速严格小于选择第一艘限速船。
var bottleneck_ship_uid: int = -1
var panel_speed: int = -1
var tacking: int = 0
var power: int = 0
