# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-X-STORY-STATIC
# K11 ST-2：变量覆盖与入口生命周期，不把共享槽分成独立P/V。
extends GutTest


func state() -> StoryState:
	var result: StoryState = StoryState.new()
	result.public_values.resize(64)
	result.personal_values.resize(64)
	result.public_flags.resize(64)
	result.personal_flags.resize(64)
	return result


## ACC-M09-BINDING-C01、ACC-M03-LIFETIME-C05
func test_shared_slot_copy_overwrite_and_save_restore() -> void:
	var original: StoryState = state()
	var bank: StoryVars = StoryVars.new(original, "public")
	var reference: Dictionary = {
		"entity": {"kind": "person", "id": 18, "identity": "id"},
		"view":
		{"owner_policy": "capture_entity", "parts": [{"field": "Person.loyalty", "width_bits": 8}]}
	}
	bank.write("v3", reference)
	bank.write("v4", bank.read("v3"))
	bank.write("v3", 65537)
	var matches_1: bool = bank.read("v3") == 1
	assert_true(matches_1)
	var matches_2: bool = bank.read("v4") == reference
	assert_true(matches_2)
	var restored: StoryState = StoryState.from_dict(original.to_dict())
	assert_not_null(restored)
	if restored != null:
		var loaded: StoryVars = StoryVars.new(restored, "public")
		var matches_3: bool = loaded.read("v4") == reference
		assert_true(matches_3)
		loaded.write("v4", 7)
		var matches_4: bool = loaded.read("v4") == 7
		assert_true(matches_4)


## ACC-M09-BINDING-C02、ACC-M09-BINDING-C24、ACC-M03-LIFETIME-C06、ACC-M03-LIFETIME-C07
func test_enter_only_clears_63_and_chapter_clears_four_flag_bytes() -> void:
	var original: StoryState = state()
	original.personal_values[2] = 51
	original.personal_values[63] = 9
	original.personal_flags.fill(true)
	var bank: StoryVars = StoryVars.new(original, "personal")
	bank.enter()
	var matches_5: bool = bank.read("v63") == 0
	assert_true(matches_5)
	var matches_6: bool = bank.read("v2") == 51
	assert_true(matches_6)
	bank.clear_chapter_flags()
	assert_false(original.personal_flags[31])
	assert_true(original.personal_flags[32])


## ACC-M09-BINDING-C20
func test_named_extension_slots_are_persistent_and_bank_isolated() -> void:
	var original: StoryState = state()
	var bank: StoryVars = StoryVars.new(original, "ext_demo:personal")
	bank.write("greeting_seen", 9)
	var restored: StoryState = StoryState.from_dict(original.to_dict())
	var matches_7: bool = StoryVars.new(restored, "ext_demo:personal").read("greeting_seen") == 9
	assert_true(matches_7)
	var matches_8: bool = StoryVars.new(restored, "personal").read("greeting_seen") == 0
	assert_true(matches_8)


## ACC-M09-BINDING-C19
func test_old_numeric_state_round_trip_and_bad_reference_rejected() -> void:
	var original: StoryState = state()
	original.public_values[4] = 345
	var legacy: Dictionary = original.to_dict()
	assert_false(legacy.has("runtime_slots"))
	var restored: StoryState = StoryState.from_dict(legacy)
	assert_not_null(restored)
	var again: StoryState = StoryState.from_dict(restored.to_dict())
	assert_eq(again.public_values[4], 345)
	assert_eq(again.to_dict(), legacy)
	legacy["runtime_slots"] = [
		{
			"bank": "public",
			"name": "v4",
			"kind": "reference",
			"value": 0,
			"reference": {"address": 42}
		}
	]
	assert_null(StoryState.from_dict(legacy))
	legacy["runtime_slots"] = [
		{"bank": "pack:public", "name": "test", "kind": "number", "value": 1, "reference": {}},
		{"bank": "pack:public", "name": "test", "kind": "number", "value": 2, "reference": {}}
	]
	assert_null(StoryState.from_dict(legacy))
