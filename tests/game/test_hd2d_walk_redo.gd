# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：行走专项（用户 2026-11-10：“人物精灵走动的效果太差”；看 v8 对比录像后“可以，推广”）。
# 重做帧（条目带 fps 与 transition_frames）：固定帧率、换朝向或换动作从第 0 帧重播、代码不加起伏、
# 停在触地帧先落后面的过渡帧再切 idle、满速播 run、朝向“前后 > 左右 + 偏置”；
# 没带这些字段的旧帧（路人）照旧按方案丙，两种格式可以并存。
extends GutTest

const DT: float = 1.0 / 60.0
const GAIT: Dictionary = {
	"facing_side_bias": 0.35, "run_min_speed_mps": 3.0, "settle_transition_s": 0.08
}


func _textures(count: int) -> Array[Texture2D]:
	var result: Array[Texture2D] = []
	for index: int in count:
		var image: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		image.fill(Color(index / 8.0, 0.0, 0.0, 1.0))
		result.append(ImageTexture.create_from_image(image))
	return result


func _redo(textures: Array[Texture2D], fps: float, contacts: Array) -> Dictionary:
	return {
		"textures": textures,
		"fps": fps,
		"contact_frames": contacts,
		"transition_frames": [0.0, 3.0],
		"distance_per_cycle_px": 128.0,
		"gait": GAIT,
	}


## 若昂式重做帧：四个方向 walk、run 各 6 帧，idle 1 帧；返回 [角色, walk 右的贴图, run 右的贴图, idle 右的贴图]。
func _redo_character() -> Array:
	var sequences: Dictionary = {}
	var walk: Array[Texture2D] = _textures(6)
	var run: Array[Texture2D] = _textures(6)
	var idle: Array[Texture2D] = _textures(1)
	for direction: StringName in Hd2dSpriteAnimator.DIRECTIONS:
		sequences["walk:%s" % direction] = _redo(walk, 20.0 / 3.0, [1.0, 4.0])
		sequences["run:%s" % direction] = _redo(run, 10.0, [1.0, 2.0, 4.0, 5.0])
		sequences["idle:%s" % direction] = {"textures": idle, "gait": GAIT}
	var character: Hd2dCharacter = Hd2dCharacter.new()
	autofree(character)
	character.setup(null, "", null)
	for key: String in sequences:
		character._sequences[key] = sequences[key]
	character.play(Hd2dSpriteAnimator.IDLE, &"up")
	return [character, walk, run, idle]


## 旧帧：8 帧走路，没有 fps（方案丙按距离换帧）。
func _old_character() -> Hd2dCharacter:
	var character: Hd2dCharacter = Hd2dCharacter.new()
	autofree(character)
	character.setup(null, "", null)
	var walk: Array[Texture2D] = _textures(8)
	for direction: StringName in Hd2dSpriteAnimator.DIRECTIONS:
		character._sequences["walk:%s" % direction] = {
			"textures": walk, "distance_per_cycle_px": 53.0
		}
		character._sequences["idle:%s" % direction] = {"textures": _textures(1)}
	character.play(Hd2dSpriteAnimator.IDLE, &"up")
	return character


func test_fixed_fps_requires_fps_and_transition_frames() -> void:
	assert_almost_eq(
		Hd2dCharacter.fixed_fps({"fps": 10.0, "transition_frames": [0, 3]}), 10.0, 0.0001
	)
	assert_eq(Hd2dCharacter.fixed_fps({"fps": 10.0}), 0.0, "没有过渡帧表按旧帧")
	assert_eq(Hd2dCharacter.fixed_fps({"transition_frames": [0, 3]}), 0.0)
	assert_eq(Hd2dCharacter.fixed_fps({}), 0.0)


## 固定帧率：一秒换 fps 帧，与走过多少距离无关。
func test_redo_frames_advance_at_fixed_rate() -> void:
	var made: Array = _redo_character()
	var character: Hd2dCharacter = made[0]
	character.play(Hd2dSpriteAnimator.RUN, &"right")
	assert_eq(character.animator.frame, 0)
	for tick: int in 7:
		character.advance(1000.0, DT)
	assert_eq(character.animator.frame, 1, "跑每秒 10 帧：约 0.1 秒换一帧，不管走了多远")
	character.advance(0.001, 0.2)
	assert_eq(character.animator.frame, 3)
	character.play(Hd2dSpriteAnimator.WALK, &"right")
	character.advance(5.0, 0.31)
	assert_eq(character.animator.frame, 2, "走每秒 20/3 帧：0.3 秒两帧")


## 换朝向、换动作从第 0 帧重播；同方向同动作再 play（路人每格都会调）不打断相位。
func test_redo_restarts_on_turn_but_not_on_same_play() -> void:
	var character: Hd2dCharacter = _redo_character()[0]
	character.play(Hd2dSpriteAnimator.WALK, &"right")
	character.advance(1.0, 0.46)
	assert_eq(character.animator.frame, 3)
	character.play(Hd2dSpriteAnimator.WALK, &"right")
	assert_eq(character.animator.frame, 3, "同方向不重播")
	character.play(Hd2dSpriteAnimator.WALK, &"up")
	assert_eq(character.animator.frame, 0, "换朝向从第 0 帧")
	character.advance(1.0, 0.3)
	character.play(Hd2dSpriteAnimator.RUN, &"up")
	assert_eq(character.animator.frame, 0, "走跑切换从第 0 帧")


## 重做帧的起伏画在帧里：代码不再抬高（旧帧非着地帧抬 walk_bob_px）。
func test_redo_frames_skip_code_bob() -> void:
	var character: Hd2dCharacter = _redo_character()[0]
	character.play(Hd2dSpriteAnimator.WALK, &"right")
	var ground: float = character.offset.y
	character.advance(1.0, 0.31)
	assert_eq(character.animator.frame, 2)
	assert_eq(character.offset.y, ground, "非过渡帧也不抬高")
	var old: Hd2dCharacter = _old_character()
	old.play(Hd2dSpriteAnimator.WALK, &"right")
	var rest: float = old.offset.y
	old.advance(53.0 / 8.0 * 2.5)
	assert_eq(old.animator.frame, 2)
	assert_eq(old.offset.y, rest + Hd2dCharacter.walk_bob_px, "旧帧照旧起伏")


## 停在触地帧：先显示后面最近的过渡帧 settle_transition_s 秒，再切 idle；停在其他帧直接切 idle。
func test_redo_settle_lands_on_next_transition_frame() -> void:
	var made: Array = _redo_character()
	var character: Hd2dCharacter = made[0]
	var run: Array[Texture2D] = made[2]
	var idle: Array[Texture2D] = made[3]
	character.play(Hd2dSpriteAnimator.RUN, &"right")
	character.advance(1.0, 0.11)
	assert_eq(character.animator.frame, 1, "迈腿中途（也算要先落地的帧）")
	character.settle()
	assert_eq(character.animator.state, Hd2dSpriteAnimator.IDLE)
	assert_eq(character.texture, run[3], "先落后面的过渡帧 3")
	assert_true(character.is_settling())
	character._process(0.05)
	assert_eq(character.texture, run[3], "80 毫秒内保持")
	character._process(0.05)
	assert_eq(character.texture, idle[0], "然后切 idle")
	character.play(Hd2dSpriteAnimator.RUN, &"right")
	character.advance(1.0, 0.51)
	assert_eq(character.animator.frame, 5)
	character.settle()
	assert_eq(character.texture, run[0], "触地帧 5 之后最近的过渡帧是 0")
	character.play(Hd2dSpriteAnimator.RUN, &"left")
	character.settle()
	assert_eq(character.texture, idle[0], "停在过渡帧 0：直接切 idle")
	assert_false(character.is_settling())


## 满速播 run：重做帧有 run 且速度不低于 gait.run_min_speed_mps；旧帧一律 walk。
func test_move_state_and_facing_bias_follow_gait() -> void:
	var character: Hd2dCharacter = _redo_character()[0]
	assert_eq(character.move_state(1.0 / 0.3, &"right"), Hd2dSpriteAnimator.RUN)
	assert_eq(character.move_state(2.0, &"right"), Hd2dSpriteAnimator.WALK)
	assert_almost_eq(character.facing_side_bias(), 0.35, 0.0001)
	var old: Hd2dCharacter = _old_character()
	assert_eq(old.move_state(1.0 / 0.3, &"right"), Hd2dSpriteAnimator.WALK)
	assert_eq(old.facing_side_bias(), -1.0, "旧帧按滞回")


## 旧帧与重做帧并存：旧帧仍按距离换帧（方案丙的换帧上限），重做帧按固定帧率。
func test_old_and_redo_frames_coexist() -> void:
	var old: Hd2dCharacter = _old_character()
	old.play(Hd2dSpriteAnimator.WALK, &"right")
	old.advance(1000.0, DT)
	assert_almost_eq(old.animator.distance_px, Hd2dCharacter.walk_cycle_cap_hz * 53.0 * DT, 0.0001)
	var character: Hd2dCharacter = _redo_character()[0]
	character.play(Hd2dSpriteAnimator.WALK, &"right")
	character.advance(1000.0, DT)
	assert_almost_eq(character.animator.distance_px, 20.0 / 3.0 * DT * 128.0 / 6.0, 0.0001)


## 朝向偏置：前后分量超过左右分量 + 偏置才用正面、背面帧；正斜向用侧面帧；无状态。
func test_walker_facing_side_bias() -> void:
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.facing_side_bias = 0.35
	var right: int = CityWalkRules.DIRECTIONS.find(Vector2i(1, 0))
	var left: int = CityWalkRules.DIRECTIONS.find(Vector2i(-1, 0))
	var down: int = CityWalkRules.DIRECTIONS.find(Vector2i(0, 1))
	var up: int = CityWalkRules.DIRECTIONS.find(Vector2i(0, -1))
	walker.body.velocity = Vector2(2.0, 2.0)
	assert_eq(walker.facing(), right, "正斜向用侧面帧")
	walker.body.velocity = Vector2(-2.0, -2.0)
	assert_eq(walker.facing(), left)
	walker.body.velocity = Vector2(0.55, 0.83)
	assert_eq(walker.facing(), right, "约 56°：0.83 < 0.55 + 0.35，仍是侧面")
	walker.body.velocity = Vector2(0.45, 0.89)
	assert_eq(walker.facing(), down, "约 63°：换正面")
	walker.body.velocity = Vector2(0.0, -3.0)
	assert_eq(walker.facing(), up)
	walker.body.velocity = Vector2(0.55, -0.83)
	assert_eq(walker.facing(), right, "无滞回：不因先前朝上而保持")


## 条目所属角色清单（条目 dir 为 characters/<角色>/<动作>/<方向>）。
func _hero_manifest(entry: Dictionary) -> Dictionary:
	var folder: String = Hd2dSceneDesc.text(entry, "dir", "")
	var path: String = (
		"res://content/art/hd2d"
		. path_join(folder.get_base_dir().get_base_dir())
		. path_join("manifest.json")
	)
	var raw: Variant = JSON.parse_string(PackFiles.read_text(path))
	return raw if raw is Dictionary else {}


func _manifest_frames(manifest: Dictionary, state: String) -> int:
	var spec: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(manifest, "states"), state)
	return int(Hd2dSceneDesc.number(spec, "frames_per_direction", -1.0))


## 真实素材：旧版核对四向走跑，高清 v2 核对八向待机、走跑和城市步速。
func test_all_heroes_use_redo_frames() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	for hero: int in 6:
		var up: Dictionary = art.resolve_frames(StringName("original:person:%d:walk:up" % hero))
		var manifest: Dictionary = _hero_manifest(up)
		var movement: Dictionary = Hd2dSceneDesc.section(manifest, "hd_movement")
		var v2: bool = movement.get("idle_version", 0) == 2
		var directions: Array[StringName] = (
			Hd2dSpriteAnimator.DIRECTIONS8 if v2 else Hd2dSpriteAnimator.DIRECTIONS
		)
		for direction: StringName in directions:
			var walk: Dictionary = art.resolve_frames(
				StringName("original:person:%d:walk:%s" % [hero, direction]), &"hd2d"
			)
			var walk_textures: Array = walk.get("textures", [])
			# 旧 6 帧与 D 路线 12 帧保留原步速。高清 v2 按城市半速每格 0.6 秒钉脚。
			var walk_speed: float = 1.0 / 0.3 if walk_textures.size() == 6 else 1.5
			if v2:
				walk_speed = 1.0 / 0.6
				assert_eq(walk_textures.size(), 8, "主角 %d walk %s" % [hero, direction])
				var idle: Dictionary = art.resolve_frames(
					StringName("original:person:%d:idle:%s" % [hero, direction])
				)
				var idle_textures: Array = idle.get("textures", [])
				assert_eq(idle_textures.size(), 1, "主角 %d idle %s" % [hero, direction])
			assert_eq(
				walk_textures.size(),
				_manifest_frames(manifest, "walk"),
				"主角 %d walk %s 帧数同清单" % [hero, direction]
			)
			var walk_m: float = (
				Hd2dSceneDesc.number(walk, "distance_per_cycle_px", 0.0)
				/ Hd2dBillboard.MODERN_PIXELS_PER_METER
			)
			assert_almost_eq(
				Hd2dCharacter.fixed_fps(walk) / maxi(1, walk_textures.size()) * walk_m,
				walk_speed,
				0.01,
				"主角 %d walk %s 的固定帧率" % [hero, direction]
			)
			var run: Dictionary = art.resolve_frames(
				StringName("original:person:%d:run:%s" % [hero, direction]), &"hd2d"
			)
			var run_textures: Array = run.get("textures", [])
			# 各版跑步都按城市速度 1 ÷ 0.3 米/秒钉脚。
			assert_eq(run_textures.size(), _manifest_frames(manifest, "run"))
			if v2:
				assert_eq(run_textures.size(), 8, "主角 %d run %s" % [hero, direction])
			else:
				assert_true(run_textures.size() in [6, 12], "主角 %d run %s" % [hero, direction])
			var cycle_m: float = (
				Hd2dSceneDesc.number(run, "distance_per_cycle_px", 0.0)
				/ Hd2dBillboard.MODERN_PIXELS_PER_METER
			)
			assert_almost_eq(
				Hd2dCharacter.fixed_fps(run) / maxi(1, run_textures.size()) * cycle_m,
				1.0 / 0.3,
				0.01,
				"主角 %d run %s 按城市速度钉脚" % [hero, direction]
			)
			assert_almost_eq(
				Hd2dSceneDesc.number(Hd2dSceneDesc.section(run, "gait"), "facing_side_bias", -1.0),
				0.35,
				0.0001
			)
