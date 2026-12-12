# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-M09-BINDING、ACC-X-SAVE-RECOVER
extends GutTest


## ACC-M09-BINDING-C19
## ACC-M09-VM-C53
func test_old_archive_roundtrip_and_reference_overlay_persistence() -> void:
	var current: GameState = GameState.from_dict(SyntheticData.state_dict())
	current.story.public_values[7] = 65535
	var old: Dictionary = SaveData.capture(current, 1).to_dict()
	var old_story: Dictionary = old["state"]["story"]
	old_story.erase("runtime_slots")
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	assert_eq(backend.write_atomic("slot_01", JSON.stringify(old).to_utf8_buffer()), OK)
	var store: SaveStore = SaveStore.new(backend)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_true(loaded.state.story.runtime_slots.is_empty())
	assert_eq(loaded.state.story.public_values[7], 65535)
	assert_eq(store.save("slot_01", SaveData.capture(loaded.state, 2)), OK)
	assert_eq(store.load("slot_01").state.to_dict(), loaded.state.to_dict())
	var bank: StoryVars = StoryVars.new(loaded.state.story, "personal")
	var reference: Dictionary = {
		"entity": {"kind": "person", "id": 0, "identity": "id"},
		"view":
		{"owner_policy": "capture_entity", "parts": [{"field": "Person.loyalty", "width_bits": 8}]}
	}
	bank.write("v4", reference)
	assert_eq(store.save("slot_01", SaveData.capture(loaded.state, 3)), OK)
	var restored: SaveLoadResult = store.load("slot_01")
	assert_eq(restored.error, OK, str(Diagnostics.history()))
	if restored.error != OK:
		return
	var readback: Dictionary = StoryVars.new(restored.state.story, "personal").read("v4")
	assert_eq(readback, reference)
	assert_eq(SaveData.SAVE_VERSION, 6)
