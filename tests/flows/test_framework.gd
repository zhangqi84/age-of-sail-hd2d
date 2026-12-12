# 验收：无（测试框架自检）
# K16 TS-1：验证测试运行器等待协程完成。
extends GutTest


func test_coroutine_completion() -> void:
	await wait_process_frames(2)
	assert_true(true, "协程已恢复")
