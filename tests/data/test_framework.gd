# 验收：无（测试框架自检）
# K16 TS-1：仅使用人工合成数据验证测试目录发现。
extends GutTest


func test_synthetic_json() -> void:
	var parser: JSON = JSON.new()
	assert_eq(parser.parse('{"id": 7}'), OK)
	var row: Dictionary = parser.data
	var identifier: float = row["id"]
	assert_eq(int(identifier), 7)
