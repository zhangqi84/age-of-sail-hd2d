# 需求：REQ-M06-SERVICE   验收：ACC-M06-DISPATCH
# #318：207C1/2FAE8算值的宽度与截断。
extends GutTest


## ACC-M06-DISPATCH-C08
func test_port_score_is_sixteen_bit_but_palace_score_wraps_byte() -> void:
	assert_eq(HostileEntryRules.port_escape_score(10, 0), 10)
	assert_eq(HostileEntryRules.port_escape_score(55, 37), 55 + 20)
	assert_eq(HostileEntryRules.port_escape_score(100, 200), 300)
	assert_eq(HostileEntryRules.palace_escape_score(55, 37), 75)
	assert_eq(HostileEntryRules.palace_escape_score(100, 200), 44)


## ACC-M06-DISPATCH-C08
func test_confiscation_uses_thirty_two_bit_wrap_and_signed_division() -> void:
	assert_eq(HostileEntryRules.port_confiscation(1000), 750)
	assert_eq(HostileEntryRules.port_confiscation(3), 2)
	# 现金*3越过32位：低32位0x20000000再除4。
	assert_eq(HostileEntryRules.port_confiscation(0x60000000), 0x08000000)
	assert_eq(HostileEntryRules.palace_money_delta(1000), -800)
	assert_eq(HostileEntryRules.palace_money_delta(4), -3)


## ACC-M06-DISPATCH-C08
func test_palace_bank_keeps_one_fifth_with_word_and_byte_writeback() -> void:
	assert_eq(HostileEntryRules.palace_bank_after(10, 50), [2, 10] as Array[int])
	assert_eq(HostileEntryRules.palace_bank_after(0, 4), [0, 1] as Array[int])
	assert_eq(HostileEntryRules.palace_bank_after(32767, 99), [6553, 60] as Array[int])
