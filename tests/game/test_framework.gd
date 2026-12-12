# 验收：无（测试框架自检）
# K16 TS-1：验证无头模式可以管理场景节点，使用合成节点。
extends GutTest


func test_node_lifecycle() -> void:
	var node: Node = Node.new()
	add_child_autofree(node)
	assert_true(node.is_inside_tree())
