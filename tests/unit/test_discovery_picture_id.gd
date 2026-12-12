# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
# NAV-12 / HD2D-33：发现卡图片 ID 按 docs/art/discoveries.md 3.1 由 key 推出，不写死 0..99。
extends GutTest


func test_original_discovery_uses_numeric_picture_id() -> void:
	var definition: DiscoveryDef = DiscoveryDef.new({"id": 26, "key": "original:discovery:26"})
	assert_eq(definition.picture_id, &"discovery:26")


func test_pack_discovery_uses_key_card_alias() -> void:
	var definition: DiscoveryDef = DiscoveryDef.new({"id": 100, "key": "pack1:discovery:atlantis"})
	assert_eq(definition.picture_id, &"pack1:discovery:atlantis:card")


func test_sea_event_picture_ids_follow_handler_order() -> void:
	assert_eq(SeaEventFlow.picture_id(0), &"sea_event:sirens")
	assert_eq(SeaEventFlow.picture_id(9), &"sea_event:ghost_ship")
	assert_eq(SeaEventFlow.picture_id(10), &"")
