# 验收：无（RC-043 缺陷回归，RCW-0011）
# 舰队栏、海战、单挑的头像框：六位主角用主角脸；其他人按头像号取立绘脸，不把人物号当头像号，
# 也不让严格模式把没出的变体记成缺图。
extends GutTest


func _state(person_id: int, selector: int) -> GameState:
	var state: GameState = GameState.new()
	var person: Person = Person.new()
	person.id = person_id
	person.portrait_selector = selector
	state.persons.append(person)
	return state


func test_hero_uses_hero_face() -> void:
	var art: ArtResolver = ArtResolver.new()
	var face: Texture2D = UiSkinHd.person_face(art, _state(0, 0), 0)
	assert_not_null(face)
	assert_eq(face, art.resolve(&"original:person:0:face", &"shared"))


func test_non_hero_uses_portrait_selector_not_person_id() -> void:
	var art: ArtResolver = ArtResolver.new()
	art.strict = true
	# RCW-0011：劳伦斯人物号 75、头像号 36；人物号 75 当头像号会取到别人的脸或空框。
	var face: Texture2D = UiSkinHd.person_face(art, _state(75, 36), 75)
	assert_not_null(face, "按头像号 36 取到脸")
	var bust: Texture2D = art.resolve(&"original:portrait:36", &"shared")
	var crop: AtlasTexture = face as AtlasTexture
	if crop != null:
		assert_eq(crop.atlas, bust, "没有 face 变体时裁头像 36 的立绘")
	assert_eq(art.strict_report(), [] as Array[Dictionary], "试探不记缺图")


func test_unknown_person_is_empty() -> void:
	var art: ArtResolver = ArtResolver.new()
	assert_null(UiSkinHd.person_face(art, GameState.new(), 75))
	assert_null(UiSkinHd.person_face(art, null, -1))
