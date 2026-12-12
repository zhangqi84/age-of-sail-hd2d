# 说话者ID由调用者提供；不由正文猜测人物。缺共享立绘回退指定KAO稳定ID。
class_name PortraitSlot
extends TextureRect
var resolver: ArtResolver


## #163/DEC-ART-MODERN：调用者提供实体身份与MOD03头像记录号。
func show_entity(entity_key: StringName, portrait_record: int, kao_id: StringName) -> void:
	texture = null
	if resolver == null:
		hide()
		return
	if not entity_key.is_empty():
		texture = resolver.resolve(entity_key, &"shared") as Texture2D
	if texture == null and portrait_record >= 0:
		var record_key: StringName = StringName("original:portrait:%d" % portrait_record)
		texture = resolver.resolve(record_key, &"shared") as Texture2D
	if texture == null and not kao_id.is_empty():
		texture = resolver.resolve(kao_id, &"classic") as Texture2D
	visible = texture != null


func show_speaker(stable_id: StringName, classic_id: StringName = &"") -> void:
	texture = null
	if stable_id.is_empty() or resolver == null:
		hide()
		return
	texture = resolver.resolve(stable_id, &"shared") as Texture2D
	if texture == null and not classic_id.is_empty():
		texture = resolver.resolve(classic_id, &"classic") as Texture2D
	visible = texture != null
