# 验收：无（RC-360 设施背景按港口文化区细分，界面显示回归）
# RC15 旅顺：补给港柜台图画棕榈茅屋，街景是中式。设施背景先取 <底图>:<文化区>，登记了就用，没登记退回原底图；
# 气候、时段后缀加在细分后的底图上。
extends GutTest

var _temp: String = ""


func after_each() -> void:
	if not _temp.is_empty():
		DirAccess.remove_absolute(_temp.path_join("shared/index.json"))
		DirAccess.remove_absolute(_temp.path_join("shared"))
		DirAccess.remove_absolute(_temp)
		_temp = ""


## 临时美术目录：shared/index.json 只登记 ids。
func _art(ids: Array[String]) -> ArtResolver:
	_temp = OS.get_user_data_dir().path_join("rc360_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_temp.path_join("shared"))
	var assets: Dictionary = {}
	for id: String in ids:
		assets[id] = {"path": "facility/x.png"}
	var file: FileAccess = FileAccess.open(_temp.path_join("shared/index.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": assets}))
	file.close()
	var art: ArtResolver = ArtResolver.new()
	art.art_directory = _temp
	return art


func test_culture_regions_of_mismatched_supply_ports() -> void:
	var desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
	assert_eq(desc.culture_region("original:port:106", &""), &"china", "旅顺")
	assert_eq(desc.culture_region("original:port:110", &""), &"japan", "北海道")
	assert_eq(desc.culture_region("original:port:103", &""), &"south_europe", "贝尔格莱德")


func test_regional_backdrop_when_registered() -> void:
	var base: StringName = FacilityView.background_key(&"supply_port", 3)
	var art: ArtResolver = _art(
		[
			"facility:supply_port_3",
			"facility:supply_port_3:china",
			"facility:supply_port_3:china_night"
		]
	)
	var lushun: StringName = FacilityView.regional_background(art, base, &"original:port:106")
	assert_eq(lushun, &"facility:supply_port_3:china", "旅顺取中式补给港图")
	assert_eq(
		FacilityView.background_variant(art, lushun, &"", &"night"),
		&"facility:supply_port_3:china_night",
		"夜景后缀加在细分图上"
	)
	assert_eq(
		FacilityView.background_variant(art, lushun, &"", &"dusk"), lushun, "细分图缺黄昏时用细分白天图，不退回热带"
	)
	assert_eq(
		FacilityView.regional_background(art, base, &"original:port:110"), base, "北海道的日式图没登记时退回原底图"
	)
	assert_eq(FacilityView.regional_background(art, base, &""), base, "没有港口键时不细分")


func test_palace_not_regionalized() -> void:
	var palace: StringName = FacilityView.background_key(&"palace", 0, &"original:port:106")
	var art: ArtResolver = _art([String(palace), String(palace) + ":china"])
	assert_eq(FacilityView.regional_background(art, palace, &"original:port:106"), palace)
