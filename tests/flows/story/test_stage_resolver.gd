# 需求：REQ-M09-VM   验收：无（C4 剧情演出统一解析）
# StageResolver 的认人顺序：逐句换人表 → 事件说话人表 → 剧本默认表 → 按头像认（主角、女侍、君主）→〔署名〕→ 旁白。
# 说话人表用手写小表，人物、女侍、君主用真实初态。
extends GutTest

const JOAO: int = 0
const CATALINA: int = 1
const EVENT: String = "SNR1:00000032"

var _data: GameData


func before_all() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if not root.is_empty():
		_data = GameData.load_from(root)


func _state(hero: int = JOAO) -> GameState:
	var state: GameState = GameState.new_game(_data, hero)
	state.player.hero_id = hero
	return state


func _resolver() -> StageResolver:
	var tables: StageTables = (
		StageTables
		. from_dict(
			{
				"format_version": 1,
				"events":
				{
					EVENT:
					[
						{"face": 0, "hero": true},
						{"face": 6, "name": "story:speaker.mac"},
						{"face": 18, "window": 2, "name": "story:speaker.prince_albert"},
						{"face": 18, "name": "story:speaker.duke_ferreira"},
						{"face": 40, "name": null},
					]
				},
				"defaults": {"SNR1": [{"face": 19, "name": "story:speaker.duchess_ferreira"}]},
				"overrides":
				{
					"t:attendant": {"speaker": "attendant"},
					"t:face6": {"face": 6},
					"ui:pub.message#123": {"speaker": "advisor_mate_first"},
					"t:king": {"speaker": "king"},
					"t:stowaway": {"name": "story:speaker.stowaway"},
					"t:hush": {"name": null},
					"t:aside": {"speaker": "narration"},
				}
			}
		)
	)
	return StageResolver.new(tables)


func _ready_or_pending() -> bool:
	if _data == null:
		pending("本机原版转换数据未配置")
		return false
	return true


func test_tables_reject_wrong_format() -> void:
	assert_null(StageTables.from_dict({"format_version": 2}))
	assert_null(StageTables.from_dict({"format_version": 1, "events": []}))


func test_override_title_beats_everything() -> void:
	if not _ready_or_pending():
		return
	var cue: StageCue = _resolver().story_line(_state(), _data, EVENT, 1, 0, "t:attendant")
	assert_eq(cue.kind, StageCue.Kind.TITLE)
	assert_eq(cue.source, StageCue.SOURCE_OVERRIDE)
	assert_eq(cue.face, -1, "称呼只挂名牌，不画头像")
	assert_eq(_name_id(cue), &"ui:dialog.palace_attendant")


func test_override_face_redraws_and_names_by_table() -> void:
	if not _ready_or_pending():
		return
	var cue: StageCue = _resolver().story_line(_state(), _data, EVENT, 1, -1, "t:face6")
	assert_eq(cue.face, 6, "原版没画头像的这句改画 6 号")
	assert_eq(cue.kind, StageCue.Kind.NAMED)
	assert_eq(cue.source, StageCue.SOURCE_OVERRIDE)
	assert_eq(_name_id(cue), &"story:speaker.mac")


func test_event_table_window_row_wins_over_face_row() -> void:
	if not _ready_or_pending():
		return
	var resolver: StageResolver = _resolver()
	var left: StageCue = resolver.story_line(_state(), _data, EVENT, 2, 18, "t:x")
	assert_eq(_name_id(left), &"story:speaker.prince_albert")
	assert_eq(left.stand, StageCue.STAND_LEFT)
	var right: StageCue = resolver.story_line(_state(), _data, EVENT, 1, 18, "t:x")
	assert_eq(_name_id(right), &"story:speaker.duke_ferreira")
	assert_eq(right.stand, StageCue.STAND_RIGHT)
	assert_eq(right.source, StageCue.SOURCE_EVENT)


func test_script_default_then_silent_row() -> void:
	if not _ready_or_pending():
		return
	var resolver: StageResolver = _resolver()
	var duchess: StageCue = resolver.story_line(_state(), _data, "SNR1:00000999", 1, 19, "t:x")
	assert_eq(duchess.source, StageCue.SOURCE_DEFAULT)
	assert_eq(_name_id(duchess), &"story:speaker.duchess_ferreira")
	var silent: StageCue = resolver.story_line(_state(), _data, EVENT, 1, 40, "t:x")
	assert_eq(silent.kind, StageCue.Kind.SILENT)
	assert_false(silent.has_name())
	assert_eq(silent.face, 40, "不挂名牌的人头像照画")


func test_hero_row_is_current_hero_but_replay_goes_by_face() -> void:
	if not _ready_or_pending():
		return
	var resolver: StageResolver = _resolver()
	var playing: StageCue = resolver.story_line(_state(CATALINA), _data, EVENT, 2, 0, "t:x")
	assert_eq(playing.kind, StageCue.Kind.HERO)
	assert_eq(playing.id, CATALINA, "表里写主角：正常游玩取当前主角")
	var replay: StageCue = resolver.story_line(
		_state(CATALINA), _data, EVENT, 2, 0, "t:x", "", true
	)
	assert_eq(replay.id, JOAO, "回想按头像认这段剧情的主角")
	assert_eq(replay.kind, StageCue.Kind.PERSON)


func test_faces_outside_tables() -> void:
	if not _ready_or_pending():
		return
	var resolver: StageResolver = _resolver()
	var state: GameState = _state(JOAO)
	var catalina_face: int = state.person(CATALINA).portrait_selector
	var other_hero: StageCue = resolver.story_line(
		state, _data, "SNR2:00000001", 1, catalina_face, "t:x"
	)
	assert_eq(other_hero.kind, StageCue.Kind.PERSON)
	assert_eq(other_hero.id, CATALINA)
	assert_eq(other_hero.source, StageCue.SOURCE_HERO_FACE)
	if not state.pub_npcs.is_empty():
		var npc: PubNpc = state.pub_npcs[0]
		var waitress: StageCue = resolver.story_line(
			state, _data, "SNR2:00000001", 1, StageResolver.WAITRESS_FACE_BASE + npc.id, "t:x"
		)
		assert_eq(waitress.kind, StageCue.Kind.WAITRESS)
		assert_eq(waitress.id, npc.id)
	var king: Notable = StageResolver._notable(state, DialogPortrait.king_notable(0))
	var monarch: StageCue = resolver.story_line(
		state, _data, "SNR2:00000001", 1, king.portrait_id, "t:x"
	)
	assert_eq(monarch.kind, StageCue.Kind.NOTABLE)
	assert_eq(monarch.id, king.id)
	assert_eq(monarch.source, StageCue.SOURCE_MONARCH_FACE)
	var nobody: StageCue = resolver.story_line(state, _data, "SNR2:00000001", 1, 96, "t:x", "无署名")
	assert_eq(nobody.kind, StageCue.Kind.UNKNOWN)
	assert_false(nobody.signed)
	var signed: StageCue = resolver.story_line(state, _data, "SNR2:00000001", 1, 96, "t:x", "〔老板〕好")
	assert_eq(signed.source, StageCue.SOURCE_SIGNATURE)
	assert_true(signed.signed, "认不出的人有〔署名〕就拿它当名牌")


func test_narration_and_signed_narration() -> void:
	if not _ready_or_pending():
		return
	var resolver: StageResolver = _resolver()
	var plain: StageCue = resolver.story_line(_state(), _data, EVENT, 0, -1, "t:x", "海风很大。")
	assert_eq(plain.kind, StageCue.Kind.NARRATION)
	assert_eq(plain.stand, StageCue.STAND_NONE)
	assert_false(plain.has_name())
	var signed: StageCue = resolver.story_line(_state(), _data, EVENT, -1, -1, "t:x", "〔水手〕喂！")
	assert_eq(signed.kind, StageCue.Kind.NAMED)
	assert_true(signed.signed)


func test_facility_lines() -> void:
	if not _ready_or_pending():
		return
	var resolver: StageResolver = _resolver()
	var state: GameState = _state()
	var king: StageCue = resolver.facility_line(state, DialogPortrait.Kind.KING, 2, "t:x")
	assert_eq(king.kind, StageCue.Kind.NOTABLE)
	assert_eq(king.id, DialogPortrait.king_notable(2))
	assert_eq(king.dialog_kind, DialogPortrait.Kind.KING)
	var patron: StageCue = resolver.facility_line(state, DialogPortrait.Kind.RANDOM, 0xC000, "t:x")
	assert_eq(patron.kind, StageCue.Kind.TITLE)
	assert_eq(_name_id(patron), &"ui:dialog.random_patron")
	var hero: StageCue = resolver.facility_line(state, DialogPortrait.Kind.HERO, 0, "t:x")
	assert_eq(hero.kind, StageCue.Kind.HERO)
	assert_eq(hero.id, JOAO)
	var recast: StageCue = resolver.facility_line(
		state, DialogPortrait.Kind.KING, 0, "t:king", -1, 3
	)
	assert_eq(recast.source, StageCue.SOURCE_OVERRIDE)
	assert_eq(recast.dialog_kind, DialogPortrait.Kind.KING)
	assert_eq(recast.dialog_id, 3, "逐句换成国王时取当前港口所属国")
	var variant: StageCue = resolver.facility_line(
		state, DialogPortrait.Kind.FACE, 5, "ui:pub.message", 123
	)
	assert_eq(variant.dialog_kind, DialogPortrait.Kind.ADVISOR_MATE_FIRST, "按“键#变体号”换人")
	var none: StageCue = resolver.facility_line(state, DialogPortrait.Kind.NONE, -1, "t:x")
	assert_eq(none.kind, StageCue.Kind.NARRATION)


func test_story_building_precedence() -> void:
	assert_eq(
		StageResolver.story_building(&"pub", 3, 1),
		{"building": -1, "facility": &"pub", "residence": false},
		"有设施会话时用会话"
	)
	var door: Dictionary = StageResolver.story_building(&"", 3, 1)
	var door_building: int = door["building"]
	assert_eq(door_building, 3, "其次刚走进的门")
	var trigger: Dictionary = StageResolver.story_building(&"", -1, 1)
	var trigger_building: int = trigger["building"]
	assert_eq(trigger_building, 1, "再次剧情触发的城内活动")
	var residence: Dictionary = StageResolver.story_building(&"", -1, 7)
	var tries_residence: bool = residence["residence"]
	assert_true(tries_residence, "7 号门先试府邸底图")


func test_event_key() -> void:
	assert_eq(StageResolver.event_key("dos-zh:SNR1.DAT:event:00000032"), "SNR1:00000032")
	assert_eq(StageResolver.event_key("pack:x"), "")


func test_override_name_keeps_face() -> void:
	if not _ready_or_pending():
		return
	var resolver: StageResolver = _resolver()
	var stowaway: StageCue = resolver.story_line(_state(), _data, EVENT, 1, 6, "t:stowaway")
	assert_eq(stowaway.face, 6, "头像照原版画")
	assert_eq(stowaway.kind, StageCue.Kind.NAMED)
	assert_eq(_name_id(stowaway), &"story:speaker.stowaway", "名牌改挂，不按事件表")
	var hush: StageCue = resolver.story_line(_state(), _data, EVENT, 1, 6, "t:hush")
	assert_eq(hush.kind, StageCue.Kind.SILENT)
	assert_eq(hush.face, 6)
	assert_false(hush.has_name())


func test_override_narration_hides_portrait() -> void:
	if not _ready_or_pending():
		return
	var cue: StageCue = _resolver().story_line(_state(), _data, EVENT, 1, 96, "t:aside")
	assert_eq(cue.kind, StageCue.Kind.NARRATION)
	assert_eq(cue.face, -1, "原版画错的头像收起")
	assert_eq(cue.stand, StageCue.STAND_NONE)
	assert_false(cue.has_name())


static func _name_id(cue: StageCue) -> StringName:
	if cue.name is TextRef:
		var ref: TextRef = cue.name
		return ref.id
	return &""
