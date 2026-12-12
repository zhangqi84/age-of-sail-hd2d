# R7 #312：复用dos-colony-description/parallel-dos-printf-colony-buffer冻结证据。
# 原卡名称和说明由离线目录提供；运行期不读取COLONY原件、不计算记录偏移。
class_name DiscoveryPresentation
extends RefCounted


## 399A0/39A19/39A90：以选中地点ID查名称及说明，不使用宝图content字段。
static func project(
	id: int, names: Dictionary[int, String], descriptions: Dictionary[int, String]
) -> Dictionary:
	var name_id: String = names.get(id, "")
	var description_id: String = descriptions.get(id, "")
	var title: TextRef = TextRef.of(StringName(name_id))
	if name_id.is_empty():
		# 扩展或合成夹具缺目录时保留地点身份，但不称此为已绑定原卡。
		Diagnostics.warn(&"world.discovery_text_unbound", {"id": id, "field": "name"})
		title = TextRef.ui("world.discovery_name_unbound", [id])
	var description: TextRef = TextRef.of(StringName(description_id))
	if description_id.is_empty():
		Diagnostics.warn(&"world.discovery_text_unbound", {"id": id, "field": "description"})
		description = TextRef.ui("world.discovery_description_unbound")
	var fields: Array[Dictionary] = [{"key": &"description", "label": null, "value": description}]
	return {"valid": true, "title": title, "fields": fields}
