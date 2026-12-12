# EC7访问旗标，不是永久日标志；K13进入/离开应显式begin/end。
class_name FacilitySession
extends RefCounted
var facility: StringName
var port_id: int
var prayed: bool = false


func _init(kind: StringName, port: int) -> void:
	facility = kind
	port_id = port
