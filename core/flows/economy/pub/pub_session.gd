# MOD06 pub入口临时气氛：由设施父层begin/end管理；不写进人物或存档。
class_name PubSession
extends RefCounted

var port_id: int
var atmosphere: int
var extra_person_ids: Array[int] = []
## 中文DS:AEEE：本次进酒馆时决定的女侍，没有为null（PubWaitressRules.at_entry）。
var waitress: PubNpc


func _init(port: int, charm: int, declared: Array[int] = []) -> void:
	port_id = port
	atmosphere = IntOps.div_trunc(charm, 3)
	extra_person_ids = declared.duplicate()
