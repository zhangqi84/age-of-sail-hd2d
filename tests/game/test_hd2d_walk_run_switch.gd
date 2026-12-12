# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：用户 2026-11-24 看走跑录像：“走路跑步用的是一套动画，我们做了走路和跑步两套，需要无缝切换”。
# motion_drive 的重做帧：走跑换档按并脚帧接相位（差不超过一帧、着地脚不变），转向不回第 0 帧；
# 起步从并脚帧迈出，停步落到最近的并脚帧；1.67 米/秒播 walk、3.33 播 run。没开 motion_drive 的照旧。
extends GutTest

const WALK: StringName = Hd2dSpriteAnimator.WALK
const RUN: StringName = Hd2dSpriteAnimator.RUN
const IDLE: StringName = Hd2dSpriteAnimator.IDLE
const COUNT: int = 12
const WALK_CYCLE: float = 51.2
const RUN_CYCLE: float = 122.88
## 若昂 12 帧：并脚帧 walk 3、9，run 2、8；并脚之后到下一个并脚之前是同一只脚着地。
const WALK_FEET: Array[int] = [3, 9]
const RUN_FEET: Array[int] = [2, 8]


func _entry(cycle: float, feet: Array[int]) -> Dictionary:
	var textures: Array[Texture2D] = []
	for index: int in COUNT:
		textures.append(PlaceholderTexture2D.new())
	var contacts: Array = []
	for index: int in COUNT:
		if not feet.has(index):
			contacts.append(index)
	return {
		"textures": textures,
		"fps": 20.0,
		"contact_frames": contacts,
		"transition_frames": feet.duplicate(),
		"distance_per_cycle_px": cycle,
		"gait": {"run_min_speed_mps": 3.0, "settle_transition_s": 0.08, "motion_drive": true},
	}


func _character(drive: bool = true) -> Hd2dCharacter:
	var character: Hd2dCharacter = Hd2dCharacter.new()
	autofree(character)
	character.setup(null, "", null)
	for direction: StringName in Hd2dSpriteAnimator.DIRECTIONS:
		character._sequences["walk:%s" % direction] = _entry(WALK_CYCLE, WALK_FEET)
		character._sequences["run:%s" % direction] = _entry(RUN_CYCLE, RUN_FEET)
		character._sequences["idle:%s" % direction] = {"textures": [PlaceholderTexture2D.new()]}
	character.motion_drive = drive
	character.play(IDLE, &"up")
	return character


## 这一帧着地的是哪只脚：第一、第二个并脚之间为 0，其余为 1。
func _foot(frame: int, feet: Array[int]) -> int:
	return 0 if frame >= feet[0] and frame < feet[1] else 1


func _texture(character: Hd2dCharacter, key: String, index: int) -> Texture2D:
	var entry: Dictionary = character._sequences[key]
	var textures: Array[Texture2D] = entry["textures"]
	return textures[index]


func _gap(left: int, right: int) -> int:
	return mini(posmod(left - right, COUNT), posmod(right - left, COUNT))


func test_switch_keeps_phase_and_foot() -> void:
	for step: int in 200:
		var distance: float = step * 0.67
		var character: Hd2dCharacter = _character()
		character.play(WALK, &"right")
		character.advance(distance)
		var walk: int = character.animator.frame
		character.play(RUN, &"right")
		var run: int = character.animator.frame
		assert_lte(_gap(walk, run), 1, "走换跑 %s：%d → %d" % [distance, walk, run])
		assert_eq(_foot(run, RUN_FEET), _foot(walk, WALK_FEET), "着地脚不变 %d → %d" % [walk, run])
		character.advance(distance)
		run = character.animator.frame
		character.play(WALK, &"right")
		walk = character.animator.frame
		assert_lte(_gap(walk, run), 1, "跑换走 %s：%d → %d" % [distance, run, walk])
		assert_eq(_foot(walk, WALK_FEET), _foot(run, RUN_FEET), "着地脚不变 %d → %d" % [run, walk])


func test_repeated_switching_advances_smoothly() -> void:
	var character: Hd2dCharacter = _character()
	character.play(WALK, &"right")
	var state: StringName = WALK
	var last: int = posmod(character.animator.frame - WALK_FEET[0], COUNT)
	for tick: int in 120:
		if tick % 5 == 0:
			state = RUN if state == WALK else WALK
			character.play(state, &"right")
		# 30 帧/秒：走每帧 3.56 像素、跑 7.11 像素，都不到一帧的前进量加一。
		character.advance(7.11 if state == RUN else 3.56)
		var feet: Array[int] = RUN_FEET if state == RUN else WALK_FEET
		var now: int = posmod(character.animator.frame - feet[0], COUNT)
		assert_lte(posmod(now - last, COUNT), 2, "反复换档只往前走，不跳帧不倒退：%d → %d" % [last, now])
		last = now


func test_turn_keeps_phase() -> void:
	var character: Hd2dCharacter = _character()
	character.play(WALK, &"right")
	character.advance(20.0)
	var before: int = character.animator.frame
	character.play(WALK, &"down")
	assert_eq(character.animator.frame, before, "转向不回第 0 帧")
	character.play(RUN, &"left")
	assert_lte(_gap(character.animator.frame, before), 1, "转向同时换档")


func test_start_and_stop_use_feet_together_frames() -> void:
	var character: Hd2dCharacter = _character()
	character.play(RUN, &"right")
	assert_eq(character.animator.frame, RUN_FEET[0], "起步从并脚帧迈出")
	# 走到第 7 帧停：最近的并脚帧是 8，不是绕半圈。
	character.advance(RUN_CYCLE / COUNT * 5.0 + 1.0)
	assert_eq(character.animator.frame, 7)
	character.settle()
	assert_eq(character.animator.state, IDLE)
	assert_eq(character.texture, _texture(character, "run:right", 8), "停步落到最近的并脚帧")
	character.play(WALK, &"right")
	assert_eq(character.animator.frame, WALK_FEET[1], "再起步接着那只脚")
	# 第 10 帧停：往回一帧到 9，比往前到 3 近。
	character.advance(WALK_CYCLE / COUNT + 1.0)
	assert_eq(character.animator.frame, 10)
	character.settle()
	assert_eq(character.texture, _texture(character, "walk:right", 9))


func test_speed_picks_walk_or_run() -> void:
	var character: Hd2dCharacter = _character()
	assert_eq(character.steer_key(1, Vector2(1.667, 0.0), 3.333), "walk:right")
	assert_eq(character.steer_key(1, Vector2(3.333, 0.0), 1.667), "run:right")
	assert_eq(character.steer_key(1, Vector2(2.357, 2.357), 3.333), "run:right", "斜跑按合速度")
	character.play(RUN, &"right")
	assert_eq(character.steer_key(1, Vector2(2.7, 0.0), 3.333), "run:right", "跑到终点那一帧仍是跑")
	assert_eq(character.steer_key(1, Vector2(1.667, 0.0), 1.667), "walk:right", "换成走的档就走")


func test_without_motion_drive_restarts_as_before() -> void:
	var character: Hd2dCharacter = _character(false)
	character.play(WALK, &"right")
	character.advance(20.0)
	character.play(RUN, &"right")
	assert_eq(character.animator.frame, 0)
	character.advance(30.0)
	character.play(RUN, &"left")
	assert_eq(character.animator.frame, 0)


func test_map_phase_falls_back_when_anchors_differ() -> void:
	var one: Array[float] = [0.25]
	var two: Array[float] = [0.0, 0.5]
	assert_almost_eq(Hd2dSpriteAnimator.map_phase(0.3, one, two), 0.3, 0.0001)
	assert_almost_eq(
		Hd2dSpriteAnimator.map_phase(0.1, two, [0.2, 0.6] as Array[float]), 0.28, 0.0001
	)
	assert_almost_eq(
		Hd2dSpriteAnimator.map_phase(0.75, two, [0.2, 0.6] as Array[float]), 0.9, 0.0001
	)
