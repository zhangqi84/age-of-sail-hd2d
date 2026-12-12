# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-character-walk.md E4、E5（#535，2026-10-24 用户决定 D1–D4）；hd2d.md §5。
# 地图人物：idle 按时间轮帧（frame_durations 可让极限帧多停，速度 0 时不动）；
# 停步先在最近的双脚着地帧停 SETTLE_SECONDS，再切 idle；着地帧可由条目给，缺省时 8 帧走路取 0 与 4。
extends GutTest


func _textures(count: int) -> Array[Texture2D]:
	var result: Array[Texture2D] = []
	for index: int in count:
		var image: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		image.fill(Color(index / 8.0, 0.0, 0.0, 1.0))
		result.append(ImageTexture.create_from_image(image))
	return result


## 不进场景树：_process 只由测试手动调用，不依赖帧率。
func _character(sequences: Dictionary) -> Hd2dCharacter:
	var character: Hd2dCharacter = Hd2dCharacter.new()
	autofree(character)
	character.setup(null, "", null)
	for key: String in sequences:
		character._sequences[key] = sequences[key]
	# setup 已按“朝下 idle”缓存了空序列；先转到别的方向，后面的 play 才会按注入的序列重新配置。
	character.play(Hd2dSpriteAnimator.IDLE, &"up")
	return character


func test_idle_cycles_by_time_with_frame_durations() -> void:
	var idle: Array[Texture2D] = _textures(4)
	var character: Hd2dCharacter = _character(
		{"idle:down": {"textures": idle, "frame_durations": [0.5, 0.25, 0.25, 0.25]}}
	)
	character.play(Hd2dSpriteAnimator.IDLE, &"down")
	assert_eq(character.texture, idle[0])
	character._process(0.4)
	assert_eq(character.animator.frame, 0, "第 0 帧停 0.5 秒")
	character._process(0.2)
	assert_eq(character.animator.frame, 1)
	assert_eq(character.texture, idle[1], "站着也按时间换帧")
	# 帧时长 0.5、0.25、0.25、0.25，一循环 1.25 秒；取样都避开帧边界。时钟 0.6 秒在第 1 帧。
	character.play(Hd2dSpriteAnimator.IDLE, &"down")
	character._process(0.2)
	assert_eq(character.animator.frame, 2, "重复 play 同方向 idle 不重启时钟（重启则为第 0 帧）")
	character._process(0.5)
	assert_eq(character.animator.frame, 0, "1.3 秒：1.25 秒一循环，回到第 0 帧")
	character._process(0.6)
	assert_eq(character.animator.frame, 1)
	character.time_scale = 0.0
	character._process(5.0)
	assert_eq(character.animator.frame, 1, "动画速度 0 时不动")


func test_idle_frame_timing_rules() -> void:
	var even: Array[float] = Hd2dCharacter.frame_durations({}, 4)
	assert_eq(even, [0.25, 0.25, 0.25, 0.25] as Array[float], "缺省每帧 IDLE_FRAME_SECONDS")
	assert_eq(Hd2dCharacter.frame_durations({"frame_durations": [1, 2]}, 4), even, "条数不符时用缺省")
	assert_eq(Hd2dCharacter.frame_durations({"frame_durations": [1, 0, 1, 1]}, 4), even, "非正时长用缺省")
	assert_eq(Hd2dCharacter.idle_frame_at(0.74, even), 2)
	assert_eq(Hd2dCharacter.idle_frame_at(1.0, even), 0, "循环")
	assert_eq(Hd2dCharacter.idle_frame_at(3.0, [1.0] as Array[float]), 0, "单帧不动")


func test_settle_holds_nearest_rest_frame_then_idles() -> void:
	var walk: Array[Texture2D] = _textures(8)
	var idle: Array[Texture2D] = _textures(4)
	var character: Hd2dCharacter = _character(
		{"walk:right": {"textures": walk}, "idle:right": {"textures": idle}}
	)
	character.play(Hd2dSpriteAnimator.WALK, &"right")
	assert_eq(character.animator.rest_frames, [0, 4] as Array[int], "8 帧走路缺省着地帧 0 与 4")
	# 缺省 128 像素一循环、每帧 16 像素：48 像素在第 3 帧，离着地帧 4 最近。
	assert_eq(character.animator.advance(48.0), 3)
	character.settle()
	assert_eq(character.animator.state, Hd2dSpriteAnimator.IDLE)
	assert_true(character.is_settling())
	assert_eq(character.texture, walk[4], "先落到最近的双脚着地帧")
	character._process(Hd2dCharacter.SETTLE_SECONDS * 0.5)
	assert_eq(character.texture, walk[4], "停留未满不换")
	character._process(Hd2dCharacter.SETTLE_SECONDS)
	assert_false(character.is_settling())
	assert_eq(character.texture, idle[0], "停留满后切 idle")
	character.time_scale = 0.0
	character.play(Hd2dSpriteAnimator.WALK, &"right")
	character.settle()
	assert_false(character.is_settling(), "动画速度 0 时直接切 idle")
	assert_eq(character.texture, idle[0])


func test_rest_frames_from_entry_or_default() -> void:
	assert_eq(
		Hd2dCharacter.rest_frames({"rest_frames": [2, 6]}, Hd2dSpriteAnimator.WALK, 8),
		[2, 6] as Array[int]
	)
	assert_eq(
		Hd2dCharacter.rest_frames({}, Hd2dSpriteAnimator.WALK, 6), [0, 3] as Array[int], "偶数帧取半程"
	)
	assert_eq(Hd2dCharacter.rest_frames({}, Hd2dSpriteAnimator.WALK, 3), [0] as Array[int])
	assert_eq(Hd2dCharacter.rest_frames({}, Hd2dSpriteAnimator.IDLE, 4), [0] as Array[int])


func test_frame_weights_split_cycle_by_share() -> void:
	# 份额 5,3,4,3,2,5,2,3（和 27），每循环 54 像素：每份 2 像素，帧界在 10、16、24、30、34、44、48。
	var weights: Array[int] = [5, 3, 4, 3, 2, 5, 2, 3]
	var expect: Dictionary = {
		0.0: 0, 9.0: 0, 10.0: 1, 15.0: 1, 16.0: 2, 33.0: 4, 34.0: 5, 47.0: 6, 53.0: 7, 54.0: 0
	}
	for distance: float in expect:
		var want: int = expect[distance]
		assert_eq(
			Hd2dSpriteAnimator.weighted_frame_for(distance, 54.0, weights), want, "d=%s" % distance
		)
	var animator: Hd2dSpriteAnimator = Hd2dSpriteAnimator.new()
	animator.start(Hd2dSpriteAnimator.WALK, &"left")
	animator.configure(8, 54.0, [0, 4], weights)
	assert_eq(animator.advance(34.0), 5, "按份额换帧")
	animator.configure(8, 54.0, [0, 4], [1, 2] as Array[int])
	assert_true(animator.frame_weights.is_empty(), "份额条数不符时等分")
	assert_eq(animator.frame, Hd2dSpriteAnimator.frame_for(34.0, 54.0, 8))
	assert_eq(Hd2dCharacter.frame_weights({"frame_weights": [5, 3.0]}), [5, 3] as Array[int])
	assert_true(Hd2dCharacter.frame_weights({"frame_weights": [5, "x"]}).is_empty())
	assert_true(Hd2dCharacter.frame_weights({}).is_empty())


## 主导 2026-11-24：motion 为 as_drawn 的帧不加代码起伏、换帧跟位移不限循环；没写的照旧。
func test_as_drawn_has_no_bob_and_no_cycle_cap() -> void:
	var offsets: Array[float] = []
	var frames: Array[int] = []
	for motion: String in ["", "as_drawn"]:
		var entry: Dictionary = {
			"textures": _textures(16), "distance_per_cycle_px": 64.0, "rest_frames": [5, 13]
		}
		if not motion.is_empty():
			entry["motion"] = motion
		var character: Hd2dCharacter = _character({"walk:right": entry})
		character.play(Hd2dSpriteAnimator.WALK, &"right")
		# 一秒走 128 像素＝2 个循环，再多 8 像素（2 帧）；上限 1.6 循环时只走到第 9 帧。
		character.advance(136.0, 1.0)
		frames.append(character.animator.frame)
		offsets.append(character.offset.y)
	assert_eq(frames, [9, 2] as Array[int])
	assert_almost_eq(offsets[0] - offsets[1], float(Hd2dCharacter.walk_bob_px), 0.0001, "只有旧帧抬高")
