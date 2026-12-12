# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# #292：旧画廊元数据只读兼容；持久记录以事件键存储，不需要更改存档格式。
extends GutTest

const METADATA: String = "user://r5_story_hero_alias.json"
const DIRECTORY: String = "user://r5_story_hero_descriptions"
const DESCRIPTION: String = "snr5_0000002a.json"


func after_each() -> void:
	DirAccess.remove_absolute(METADATA)
	DirAccess.remove_absolute(DIRECTORY.path_join(DESCRIPTION))
	DirAccess.remove_absolute(DIRECTORY)


func test_old_pietro_metadata_reads_as_pieter_and_keeps_unlocked_event() -> void:
	var document: Dictionary = JSON.parse_string(PackFiles.read_text(StoryGalleryCatalog.METADATA))
	for hero: Dictionary in document["heroes"]:
		if hero["script"] == "SNR5":
			hero["hero"] = "pietro"
	for event: Dictionary in document["events"]:
		var event_key: String = event["event"]
		if event_key.begins_with("SNR5:"):
			event["hero"] = "pietro"
	var output: FileAccess = FileAccess.open(METADATA, FileAccess.WRITE)
	output.store_string(JSON.stringify(document))
	output.close()
	# 当前并非所有 A 级事件都有已交付描述；使用合成描述隔离目录覆盖率。
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var description: Dictionary = {
		"format": 1, "event": "SNR5:0000002A", "tier": "A", "beats": [{"cue": "start"}]
	}
	var description_file: FileAccess = FileAccess.open(
		DIRECTORY.path_join(DESCRIPTION), FileAccess.WRITE
	)
	description_file.store_string(JSON.stringify(description))
	description_file.close()
	var catalog: StoryGalleryCatalog = StoryGalleryCatalog.new()
	catalog.directory = DIRECTORY
	catalog.metadata_path = METADATA
	var groups: Array[Dictionary] = catalog.groups()
	var found: bool = false
	for group: Dictionary in groups:
		if group["name"] != "story:gallery.hero.pietro":
			continue
		found = true
		var hero_key: String = group["hero"]
		assert_eq(hero_key, "pieter")
		var events: Array = group["events"]
		assert_gt(events.size(), 0)
		var event_key: String = events[0]["event"]
		var backend: MemorySaveBackend = MemorySaveBackend.new()
		var legacy: Dictionary = {
			"format": 1, "unlocked": {event_key: {"args": {"old:text": ["captain", 7]}}}
		}
		assert_eq(
			backend.write_atomic("story_gallery", JSON.stringify(legacy).to_utf8_buffer()), OK
		)
		var restored: StoryGalleryStore = StoryGalleryStore.new(backend)
		assert_true(restored.is_unlocked(event_key))
		assert_eq(restored.args_for(event_key, "old:text"), ["captain", 7])
	assert_true(found)
