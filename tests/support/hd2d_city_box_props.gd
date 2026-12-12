# 不接管分户建筑的城市道具规则（houses.maps 清空）。B2 起里斯本默认全城分户（hd2d-city.md 9.11.9），
# 测按格立盒体的立面贴花、烟囱与材质的用例用这份规则；分户建筑见 test_hd2d_city_houses.gd。
class_name Hd2dCityBoxProps
extends RefCounted


static func rules() -> Dictionary:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props().duplicate(true)
	var houses: Dictionary = Hd2dSceneDesc.section(rules, "houses")
	houses["maps"] = {}
	rules["houses"] = houses
	return rules
