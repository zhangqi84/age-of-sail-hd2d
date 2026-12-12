# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# ART-12：按人物求立绘 ID（other-portraits.md 第 3 节）——固定头像取 KAO 号，随机头像走国籍通用池，
# 女侍取 KAO 97 + id、缺图退回文化区女侍；每次按当前 selector 现算，补员换人即换脸。
extends GutTest


func test_fixed_and_random_person_portraits() -> void:
	var person: Person = Person.new()
	person.portrait_selector = 63
	assert_eq(PortraitIds.person(person, 0), &"original:portrait:63")
	person.portrait_selector = 0xC824
	assert_eq(
		PortraitIds.person(person, 3),
		StringName("modern:portrait:generic:3:%d" % ((0xC824 & 0x3FFF) % 6)),
		"随机头像按国籍通用池"
	)
	person.portrait_selector = 31
	assert_eq(PortraitIds.person(person, 3), &"original:portrait:31", "同一槽位换人后按新 selector 取")


func test_notable_and_pub_npc_use_kao_numbers() -> void:
	var monarch: Notable = Notable.new()
	monarch.portrait_id = 27
	assert_eq(PortraitIds.notable(monarch), &"original:portrait:27")
	assert_eq(PortraitIds.pub_npc(0), &"original:portrait:97")
	assert_eq(PortraitIds.pub_npc(29), &"original:portrait:126")


func test_barmaid_prefers_own_portrait_then_region_clerk() -> void:
	var art: ArtResolver = _art_with(
		{"original:portrait:98": "a.png", "modern:clerk:barmaid:0": "b.png"}
	)
	var npc: PubNpc = PubNpc.new()
	npc.id = 1
	assert_eq(PortraitIds.barmaid(art, npc, 0, &""), &"original:portrait:98")
	npc.id = 5
	assert_eq(PortraitIds.barmaid(art, npc, 0, &""), &"modern:clerk:barmaid:0", "缺本人图退回文化区")
	assert_eq(PortraitIds.barmaid(art, npc, 3, &""), &"", "两者都没有时不显示")


func test_resident_caption_is_first_resident_of_the_port() -> void:
	var state: GameState = GameState.new()
	var other: Notable = Notable.new()
	other.port_id = 3
	other.name_text_id = "notable.other"
	var first: Notable = Notable.new()
	first.port_id = 7
	first.name_text_id = "notable.mercator"
	var second: Notable = Notable.new()
	second.port_id = 7
	second.name_text_id = "notable.second"
	state.notables.assign([other, first, second])
	var fallback: TextRef = TextRef.ui("facility.speaker")
	var named: TextRef = PortraitIds.resident_caption(state, 7, fallback)
	assert_eq(named.id, &"notable.mercator", "RC-048：同港第一位居民，和住宅流程取人一致")
	assert_eq(PortraitIds.resident_caption(state, 9, fallback).id, fallback.id, "这一港没有居民")
	first.name_text_id = ""
	assert_eq(PortraitIds.resident_caption(state, 7, fallback).id, fallback.id, "居民没有名字")


func test_barmaid_caption_is_her_own_name() -> void:
	var npc: PubNpc = PubNpc.new()
	npc.name_text_id = "pub_npc.lillian"
	assert_eq(PortraitIds.barmaid_caption(npc).id, &"pub_npc.lillian", "RC-235：不说话时也写本名")
	npc.name_text_id = ""
	assert_eq(PortraitIds.barmaid_caption(npc).id, TextRef.ui("facility.barmaid").id, "没有名字用通用称呼")
	assert_eq(PortraitIds.barmaid_caption(null).id, TextRef.ui("facility.barmaid").id, "这一港没有女侍")


func _art_with(assets: Dictionary) -> ArtResolver:
	var root: String = "user://test_portrait_ids"
	DirAccess.make_dir_recursive_absolute(root.path_join("shared"))
	var file: FileAccess = FileAccess.open(root.path_join("shared/index.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": assets}))
	file.close()
	return ArtResolver.new("res://data", root)


## 国籍规则：有名人物取自己的国籍，不论在不在舰队；无国籍的路人取所在港归属国，都没有用池 0。
func test_nation_rule_for_generic_pool() -> void:
	var person: Person = Person.new()
	person.nation_id = 4
	person.port_id = 7
	person.fleet_link = Person.FleetLink.FLEET
	var owner: Callable = func(port: int) -> int: return 2 if port == 7 else -1
	assert_eq(PortraitIds.nation(person, owner), 4)
	person.nation_id = -1
	assert_eq(PortraitIds.nation(person, owner), 2, "无国籍的路人取所在港归属国")
	person.port_id = 9
	assert_eq(PortraitIds.nation(person, owner), 0)


## 不在舰队的有名人物，在别国港口里仍是本国长相（不跟着港口归属国换池）。
func test_named_person_outside_fleet_keeps_own_nation_in_foreign_port() -> void:
	var person: Person = Person.new()
	person.nation_id = 4
	person.port_id = 7
	person.fleet_link = Person.FleetLink.NONE
	person.portrait_selector = 0xC824
	var owner: Callable = func(port: int) -> int: return 2 if port == 7 else -1
	assert_eq(PortraitIds.nation(person, owner), 4)
	assert_eq(
		PortraitIds.person(person, PortraitIds.nation(person, owner)),
		StringName("modern:portrait:generic:4:%d" % ((0xC824 & 0x3FFF) % PortraitIds.GENERIC_POOL))
	)
