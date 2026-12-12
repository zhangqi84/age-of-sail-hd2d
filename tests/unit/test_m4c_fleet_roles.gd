# 需求：REQ-M07-PEOPLE   验收：ACC-M07-PEOPLE
extends GutTest


func test_all_slot_classifications_against_original_domains() -> void:
	# 中文142C6/14544/14A9E/1DE71：七组十槽，前六组为国家。
	for slot: int in range(-2, 100):
		assert_eq(BattleFleetRoles.original(slot), slot >= 0 and slot < 70)
		assert_eq(BattleFleetRoles.national(slot), slot >= 0 and slot < 60)
		assert_eq(BattleFleetRoles.national_front(slot), slot >= 0 and slot < 60 and slot % 10 < 5)
		assert_eq(BattleFleetRoles.rear_voyager(slot), slot >= 0 and slot < 70 and slot % 10 >= 7)


func test_each_slot_category_against_handwritten_source_table() -> void:
	# #102：中文142C6/14544/14A9E、16068..1617E、1819C..18248、
	# 1DE71..1E081、38A4E..38B20/38E2D..38E9D；按合同逐位置手写。
	# 列：商船、援军后排、六国前排、后3航海者、类别首尾、选择器移位、后排、护航位。
	var positions: Array[Array] = [
		[false, false, true, false, 5, 6, 4, false, true],
		[true, false, true, false, 1, 4, 8, false, true],
		[true, false, true, false, 1, 4, 8, false, true],
		[true, false, true, false, 1, 4, 8, false, true],
		[true, false, true, false, 1, 4, 8, false, true],
		[false, true, false, false, 5, 6, 4, true, true],
		[false, true, false, false, 5, 6, 4, true, true],
		[false, true, false, true, 7, 9, 0, true, false],
		[false, true, false, true, 7, 9, 0, true, false],
		[false, true, false, true, 7, 9, 0, true, false],
	]
	# 列：起始槽、国家组、六国、海盗；原版7组共70槽，非实体ID。
	var groups: Array[Array] = [
		[0, 0, true, false],
		[10, 1, true, false],
		[20, 2, true, false],
		[30, 3, true, false],
		[40, 4, true, false],
		[50, 5, true, false],
		[60, 6, false, true],
	]
	for group: Array in groups:
		for index: int in positions.size():
			var row: Array = positions[index]
			var slot: int = group[0] + index
			var national: bool = group[2]
			var pirate: bool = group[3]
			var merchant: bool = row[0]
			var support: bool = row[1]
			var front: bool = row[2]
			var voyager: bool = row[3]
			var first: int = row[4]
			var last: int = row[5]
			var shift: int = row[6]
			var rear: bool = row[7]
			var convoy: bool = row[8]
			var nation: int = group[1]
			assert_true(BattleFleetRoles.original(slot), str(slot))
			assert_eq(BattleFleetRoles.nation(slot), nation, str(slot))
			assert_eq(BattleFleetRoles.position(slot), index, str(slot))
			assert_eq(BattleFleetRoles.national(slot), national, str(slot))
			assert_eq(BattleFleetRoles.pirate(slot), pirate, str(slot))
			assert_eq(BattleFleetRoles.merchant(slot), merchant, str(slot))
			assert_eq(BattleFleetRoles.support_candidate(slot), support, str(slot))
			assert_eq(BattleFleetRoles.national_front(slot), national and front, str(slot))
			assert_eq(BattleFleetRoles.rear_voyager(slot), voyager, str(slot))
			assert_eq(BattleFleetRoles.class_range(slot), Vector2i(first, last), str(slot))
			assert_eq(BattleFleetRoles.selector_shift(slot), shift, str(slot))
			assert_eq(BattleFleetRoles.rear_position(slot), rear, str(slot))
			assert_eq(BattleFleetRoles.convoy_position(slot), convoy, str(slot))
			# 1F6A5..1F8D7严格排除首海盗槽60，其余原版海盗为61..69。
			assert_eq(BattleFleetRoles.reactive_pirate(slot), pirate and index != 0, str(slot))
