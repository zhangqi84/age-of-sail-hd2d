# 验收：无（RC-378 工具脚本退出收尾，纯工具；主导 2026-12-06 定做法 b）
# ToolQuit 能在任意深度找到 GameMain（拍图脚本有的把 GameMain 挂在包装节点下），没有时不误报。
extends GutTest


func test_finds_game_main_at_any_depth() -> void:
	var holder: Node = Node.new()
	var wrapper: Node = Node.new()
	var direct: GameMain = GameMain.new()
	var nested: GameMain = GameMain.new()
	holder.add_child(wrapper)
	holder.add_child(direct)
	wrapper.add_child(nested)
	var found: Array[GameMain] = ToolQuit._mains(holder)
	assert_eq(found.size(), 2, "直接挂的与包在节点下的 GameMain 都要收尾")
	assert_true(found.has(direct) and found.has(nested))
	holder.free()


func test_no_game_main_means_nothing_to_unwind() -> void:
	var holder: Node = Node.new()
	holder.add_child(Node.new())
	assert_eq(ToolQuit._mains(holder).size(), 0)
	assert_false(ToolQuit.quitting(), "只查找不触发退出")
	holder.free()
