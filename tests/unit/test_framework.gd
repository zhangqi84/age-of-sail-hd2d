# 验收：无（测试框架自检）
# K16 TS-1：验证断言确实执行；此处不是游戏规则测试。
extends GutTest


func test_integer_assertion() -> void:
	assert_eq(2 + 2, 4)
