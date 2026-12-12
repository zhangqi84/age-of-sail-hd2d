# #72：跨服务入口只传实体uid；采样器提供按原活动缓冲接口取得的6×6地形。
class_name BattleSetup
extends RefCounted

var attacker_fleet_uid: int = -1
var defender_fleet_uid: int = -1
var terrain_samples: PackedByteArray = []
