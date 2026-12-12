# 验收：ACC-X-WIDTH
# K01 F-1：ACC-X-WIDTH，期望值按二进制补码边界手写。
extends GutTest


## ACC-X-WIDTH-C01
func test_unsigned_widths() -> void:
	assert_eq(IntOps.u8(0), 0)
	assert_eq(IntOps.u8(255), 255)
	assert_eq(IntOps.u8(256), 0)
	assert_eq(IntOps.u8(-1), 255)
	assert_eq(IntOps.u16(0), 0)
	assert_eq(IntOps.u16(65535), 65535)
	assert_eq(IntOps.u16(65536), 0)
	assert_eq(IntOps.u16(-1), 65535)
	assert_eq(IntOps.u32(0), 0)
	assert_eq(IntOps.u32(4294967295), 4294967295)
	assert_eq(IntOps.u32(4294967296), 0)
	assert_eq(IntOps.u32(-1), 4294967295)


## ACC-X-WIDTH-C02
func test_signed_widths() -> void:
	assert_eq(IntOps.s8(0), 0)
	assert_eq(IntOps.s8(127), 127)
	assert_eq(IntOps.s8(128), -128)
	assert_eq(IntOps.s8(255), -1)
	assert_eq(IntOps.s8(256), 0)
	assert_eq(IntOps.s8(-129), 127)
	assert_eq(IntOps.s16(0), 0)
	assert_eq(IntOps.s16(32767), 32767)
	assert_eq(IntOps.s16(32768), -32768)
	assert_eq(IntOps.s16(65535), -1)
	assert_eq(IntOps.s16(65536), 0)
	assert_eq(IntOps.s16(-32769), 32767)
	assert_eq(IntOps.s32(0), 0)
	assert_eq(IntOps.s32(2147483647), 2147483647)
	assert_eq(IntOps.s32(2147483648), -2147483648)
	assert_eq(IntOps.s32(4294967295), -1)
	assert_eq(IntOps.s32(4294967296), 0)
	assert_eq(IntOps.s32(-2147483649), 2147483647)


## ACC-X-WIDTH-C03、ACC-X-WIDTH-C13
func test_division_and_remainder_signs() -> void:
	assert_eq(IntOps.div_trunc(7, 3), 2)
	assert_eq(IntOps.div_trunc(-7, 3), -2)
	assert_eq(IntOps.div_trunc(7, -3), -2)
	assert_eq(IntOps.div_trunc(-7, -3), 2)
	assert_eq(IntOps.mod_trunc(7, 3), 1)
	assert_eq(IntOps.mod_trunc(-7, 3), -1)
	assert_eq(IntOps.mod_trunc(7, -3), 1)
	assert_eq(IntOps.mod_trunc(-7, -3), -1)
	assert_eq(IntOps.div_trunc(0, 3), 0)
	assert_eq(IntOps.mod_trunc(0, 3), 0)
	# 超过浮点精确整数范围，确保没有经过 float。
	assert_eq(IntOps.div_trunc(9007199254740995, 3), 3002399751580331)
	assert_eq(IntOps.mod_trunc(9007199254740995, 3), 2)


## ACC-X-WIDTH-C04、ACC-X-WIDTH-C12
func test_clamp_and_operation_order() -> void:
	assert_eq(IntOps.clamp_range(-1, 0, 100), 0)
	assert_eq(IntOps.clamp_range(0, 0, 100), 0)
	assert_eq(IntOps.clamp_range(50, 0, 100), 50)
	assert_eq(IntOps.clamp_range(100, 0, 100), 100)
	assert_eq(IntOps.clamp_range(101, 0, 100), 100)
	# 基础契约 §1：先取低16位，再除，不能交换顺序。
	assert_eq(IntOps.div_trunc(IntOps.u16(65535 * 2), 100), 655)


## ACC-X-WIDTH-C14
func test_signed_product_low_word_then_divide_stage_vectors() -> void:
	# 手算：-100*300=-30000仍在s16内，IDIV向零为-300，u16位型65236。
	assert_eq(IntOps.div_trunc(IntOps.s16(-100 * 300), 100), -300)
	assert_eq(IntOps.u16(IntOps.div_trunc(IntOps.s16(-100 * 300), 100)), 65236)
	# 400*100=40000越过s16，低字解释为-25536，再除得-255（不是完整乘积的400）。
	assert_eq(IntOps.div_trunc(IntOps.s16(400 * 100), 100), -255)
	assert_eq(IntOps.div_trunc(400 * 100, 100), 400)
	# 无符号低字：700*100=70000，低16=4464，再除得44；先除后截断会得700。
	assert_eq(IntOps.div_trunc(IntOps.u16(700 * 100), 100), 44)
	assert_eq(IntOps.u16(IntOps.div_trunc(700 * 100, 100)), 700)
	# 奇数折半：向零截断，余下一半向上取整。
	assert_eq(IntOps.div_trunc(11, 2), 5)
	assert_eq(11 - IntOps.div_trunc(11, 2), 6)
	assert_eq(IntOps.div_trunc(-11, 2), -5)
