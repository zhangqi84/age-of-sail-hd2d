# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：行走重启（用户 2026-11-22 晚批准；主导定：按位移换帧、8 方向、预读 run，开关默认关，录像夹具里开着对比）。
# Hd2dCharacter.motion_drive：重做帧按实际位移换帧、走跑按实际速度判；eight_directions：有斜向帧时取 8 方向，
# 缺帧退回 4 方向。开关都关时城市连续行走的取帧与改前相同。
extends GutTest

const JOAO: String = "original:person:0"


func _hero() -> Hd2dCharacter:
	var hero: Hd2dCharacter = Hd2dCharacter.new()
	hero.setup(ArtResolver.new(), JOAO, Hd2dPlaceholder.figure(Color.WHITE))
	add_child_autofree(hero)
	return hero


## 画面速度 → 8 方向：45° 扇区，x 东、y 南。
func test_direction_from_vector() -> void:
	var cases: Dictionary = {
		Vector2(0, -1): &"up",
		Vector2(1, -1): &"up_right",
		Vector2(1, 0): &"right",
		Vector2(1, 1): &"down_right",
		Vector2(0, 1): &"down",
		Vector2(-1, 1): &"down_left",
		Vector2(-1, 0): &"left",
		Vector2(-1, -1): &"up_left",
		Vector2(1, 0.3): &"right",
		Vector2(0.3, 1): &"down",
	}
	for velocity: Vector2 in cases:
		var wanted: StringName = cases[velocity]
		assert_eq(Hd2dSpriteAnimator.direction_from_vector(velocity), wanted, str(velocity))


## 静态缺省两个开关都关（若昂按 gait 逐角色打开，见 test_gait_switches_per_character）；开关都关时 steer_key
## 同改前：4 向朝向，走跑按最高速度判（城市里若昂播 run），静止为空。
func test_switches_default_off_and_keep_old_choice() -> void:
	assert_false(Hd2dCharacter.motion_drive_default, "按位移换帧缺省关")
	assert_false(Hd2dCharacter.eight_directions_default, "8 方向缺省关")
	var hero: Hd2dCharacter = _hero()
	hero.motion_drive = false
	hero.eight_directions = false
	if hero.sequence(Hd2dSpriteAnimator.RUN, &"right").is_empty():
		pending("若昂的 run 帧没登记，跳过")
		return
	assert_eq(hero.steer_key(1, Vector2(0.5, 0.0), 1.0 / 0.3), "run:right", "慢速也按最高速度播 run")
	assert_eq(hero.steer_key(1, Vector2(2.3, 2.3), 1.0 / 0.3), "run:right", "斜走仍取 4 向")
	assert_eq(hero.steer_key(-1, Vector2.ZERO, 1.0 / 0.3), "", "静止为空")


## motion_drive：走跑按实际速度判（低于 run 门槛 3 米/秒播 walk）；重做帧换帧跟实际位移，原地不换帧。
func test_motion_drive() -> void:
	var hero: Hd2dCharacter = _hero()
	if hero.sequence(Hd2dSpriteAnimator.RUN, &"right").is_empty():
		pending("若昂的 run 帧没登记，跳过")
		return
	hero.motion_drive = true
	assert_eq(hero.steer_key(1, Vector2(1.5, 0.0), 1.0 / 0.3), "walk:right", "慢走播 walk")
	assert_eq(hero.steer_key(1, Vector2(1.0 / 0.3, 0.0), 1.0 / 0.3), "run:right", "全速播 run")
	hero.steer("run:right")
	var start: int = hero.animator.frame
	hero.advance(0.0, 0.5)
	assert_eq(hero.animator.frame, start, "原地半秒不换帧")
	var per_frame: float = hero.animator.distance_per_cycle_px / hero.animator.frame_count
	hero.advance(per_frame * 1.5, 0.05)
	assert_ne(hero.animator.frame, start, "走过一帧多的距离就换帧")


## 开关关时重做帧按固定帧率：原地半秒也换帧（同改前）。
func test_fixed_fps_when_off() -> void:
	var hero: Hd2dCharacter = _hero()
	if hero.sequence(Hd2dSpriteAnimator.RUN, &"right").is_empty():
		pending("若昂的 run 帧没登记，跳过")
		return
	hero.motion_drive = false
	hero.steer("run:right")
	var start: int = hero.animator.frame
	hero.advance(0.0, 0.25)
	assert_ne(hero.animator.frame, start, "固定帧率：时间走了就换帧")


## eight_directions：斜向有帧时取斜向；没有斜向帧（现行若昂）时退回 4 向。
func test_eight_directions_fall_back() -> void:
	var hero: Hd2dCharacter = _hero()
	if hero.sequence(Hd2dSpriteAnimator.RUN, &"right").is_empty():
		pending("若昂的 run 帧没登记，跳过")
		return
	hero.eight_directions = true
	hero._sequences["run:down_right"] = {}
	hero._sequences["walk:down_right"] = {}
	assert_eq(hero.steer_key(1, Vector2(2.3, 2.3), 1.0 / 0.3), "run:right", "缺斜向帧退回 4 向")
	var fake: Dictionary = hero.sequence(Hd2dSpriteAnimator.RUN, &"right").duplicate()
	hero._sequences["run:down_right"] = fake
	assert_eq(hero.steer_key(1, Vector2(2.3, 2.3), 1.0 / 0.3), "run:down_right", "有斜向帧取斜向")
	assert_eq(hero.steer_key(1, Vector2(3.3, 0.2), 1.0 / 0.3), "run:right", "偏离斜向的仍取正向")


## 逐角色开关（用户 11-23 定 D 路线）：gait.motion_drive、gait.eight_directions 为真的角色打开，其余保持关。
func test_gait_switches_per_character() -> void:
	var hero: Hd2dCharacter = _hero()
	if hero.sequence(Hd2dSpriteAnimator.RUN, &"right").is_empty():
		pending("若昂的 run 帧没登记，跳过")
		return
	var plain: Dictionary = hero.sequence(Hd2dSpriteAnimator.RUN, &"right").duplicate()
	plain["gait"] = {}
	hero._sequences.clear()
	hero._sequences["walk:up"] = plain
	hero.apply_gait_switches()
	assert_false(hero.motion_drive, "gait 没写开关时保持关")
	assert_false(hero.eight_directions, "gait 没写开关时保持关")
	var switched: Dictionary = plain.duplicate()
	switched["gait"] = {"motion_drive": true, "eight_directions": true}
	hero._sequences["walk:up"] = switched
	hero.apply_gait_switches()
	assert_true(hero.motion_drive, "gait.motion_drive 为真时打开")
	assert_true(hero.eight_directions, "gait.eight_directions 为真时打开")


## 斜向缺帧时：走借同一斜向的跑；待机没有斜向时退回左右（不显示剪影）。
func test_diagonal_fallbacks() -> void:
	var hero: Hd2dCharacter = _hero()
	if hero.sequence(Hd2dSpriteAnimator.RUN, &"right").is_empty():
		pending("若昂的 run 帧没登记，跳过")
		return
	var run: Dictionary = hero.sequence(Hd2dSpriteAnimator.RUN, &"right").duplicate()
	hero._sequences["run:down_right"] = run
	hero._sequences["walk:down_right"] = {}
	hero._sequences["idle:down_right"] = {}
	hero._sequences["idle:up_left"] = {}
	hero.play(Hd2dSpriteAnimator.WALK, &"down_right")
	assert_eq(hero.animator.state, Hd2dSpriteAnimator.RUN, "walk 斜向缺帧借 run")
	assert_eq(hero.animator.direction, &"down_right", "仍取斜向")
	assert_true(hero.has_art(), "显示正式帧")
	hero.play(Hd2dSpriteAnimator.IDLE, &"down_right")
	assert_eq(hero.animator.direction, &"right", "待机斜向退回右")
	assert_true(hero.has_art(), "待机显示正式帧，不是剪影")
	hero.play(Hd2dSpriteAnimator.IDLE, &"up_left")
	assert_eq(hero.animator.direction, &"left", "左上退回左")
	assert_eq(Hd2dSpriteAnimator.four_of(&"up_right"), &"right")
	assert_eq(Hd2dSpriteAnimator.four_of(&"down"), &"down")
