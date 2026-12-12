# 验收：无（RC-253：澳门道观设施标题图标为空，严格模式记缺 ui:icon.facility.church_taoist）
# 设施图标取 HD 图标（像素图标随像素皮肤退役删除，C1）；没登记就空着。
# RC-256（#1126 补图，本次补索引）：学者住宅也有图标，和其他设施一样每个图块组都要取得到。
extends GutTest


func test_every_facility_icon_resolves_to_an_indexed_key() -> void:
	var art: ArtResolver = ArtResolver.new()
	var kinds: Array[StringName] = []
	kinds.assign(FacilityMenuFlow.BUILDINGS)
	kinds.append(&"supply_port")
	for kind: StringName in kinds:
		for tileset: int in 6:
			var key: String = String(FacilityView.icon_key(kind, tileset))
			var hd: StringName = StringName("ui:hd2d.icon.facility." + key)
			assert_true(FacilityView.indexed(art, hd), "%s 图块组 %d 没有图标：%s" % [kind, tileset, key])
	assert_not_null(FacilityView._facility_icon(art, &"church_taoist"), "道观取得到 HD 图标")
	art.strict = true
	assert_not_null(FacilityView._facility_icon(art, &"scholar"), "学者住宅取得到图标（RC-256）")
	assert_eq(art.strict_report().size(), 0, "不记缺图")
