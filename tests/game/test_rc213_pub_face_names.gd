# 验收：无（RC-213：红鲸亭筹资剧情卡蕾珞娃、路琪亚没有名牌；脸谱号 97 起按酒馆女侍记录印名字）
# 真实内容、HD 皮肤：SNR1:00000036 没有说话人表，名牌按头像号认人；脸谱 97、98 是酒馆女侍 0、1 号。
extends UiWalkTest

const ENTRY: String = "dos-zh:SNR1.DAT:event:00000036"
const CARLOTA: int = 97
const LUCIA: int = 98


func test_pub_faces_name_the_waitress() -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	for face: int in [CARLOTA, LUCIA]:
		var npc: PubNpc = PubWaitressRules.find(state, face - PortraitIds.PUB_NPC_KAO)
		assert_not_null(npc, "脸谱 %d 对应的女侍记录" % face)
		if npc == null:
			continue
		var expected: String = main.ui.label(TextRef.of(StringName(npc.name_text_id)))
		assert_false(expected.is_empty())
		assert_eq(_shown(face, false), expected, "脸谱 %d 印女侍名字" % face)
		assert_eq(_shown(face, true), expected, "回想同名")
	assert_eq(_shown(CARLOTA, false), "卡蕾珞娃")
	assert_eq(_shown(LUCIA, false), "路琪亚")
	assert_eq(_shown(97 + 4096, false), "", "查不到女侍记录时照旧不出名牌")


## C4：名牌由核心 StageResolver 解析（按头像认女侍）、main._cue_label 显示。
func _shown(face: int, replaying: bool) -> String:
	var story: StoryService = session.ctx.services.story
	var cue: StageCue = story.stage.story_line(
		session.ctx.state, data, StageResolver.event_key(ENTRY), 1, face, "t:x", "", replaying
	)
	return main._cue_label(cue)
