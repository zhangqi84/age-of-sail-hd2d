# MOD-05 CT-2：临时漫步状态，不加入GameState；DEC-CITY-SAVE 城内档只经 CityService.capture_resume 记站位。
class_name CityWalkState
extends RefCounted
var map: CityMapDef
var port_id: int = -1
var camera: Vector2i
var relative: Vector2i
## 主角圆心的格内位置（1/60 格，0–59，同海上 MoveRules 的分数；缺省格心）。DEC-MOVE-CONTINUOUS：画面连续移动，
## 规则仍按 position() 这一格结算；城内档与挂起档经 SaveData.city 保存（DEC-CITY-SAVE）。
var fraction: Vector2i = Vector2i(30, 30)
var direction: int = 2
var phase: int = 0
var frame: int = 4
var actors: Array[CityActor] = []
var prompt_counter: int = 10
var prompt_selector: int = 0
## RC-072：触发提示的人物（槽号、类型），给台词挂名牌用；没有提示时槽号为 -1。
var prompt_slot: int = -1
var prompt_type: int = -1
var daylight: bool = true
## 夜间已按清门初态就位：连续夜间步进或空闲不再反复重建覆盖，避免主角经过路人时触发往返瞬移；转入白天后清零。
var night_actors_settled: bool = false


func position() -> Vector2i:
	return camera + relative
