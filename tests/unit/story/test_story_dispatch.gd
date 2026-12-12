# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-M09-BINDING、ACC-X-STORY-STATIC
extends GutTest


## ACC-M09-VM-C01
## ACC-M09-VM-C02
func test_wildcard_domain_and_first_match() -> void:
	var wildcard: Dictionary = {
		"id": "wild",
		"scope": "personal",
		"chapter": 0,
		"section": 0,
		"trigger": {"kind": "town_context", "params": {}},
		"start": "reject"
	}
	var exact: Dictionary = wildcard.duplicate(true)
	exact["id"] = "exact"
	exact["trigger"]["params"] = {"port": {"kind": "port", "_id": 100}}
	var trigger: Dictionary = {
		"kind": "town_context", "params": {"port": {"kind": "port", "_id": 100}}
	}
	var selected: Dictionary = EntrySelector.select([wildcard, exact], "personal", 0, 0, trigger)
	var selected_id: String = selected.get("id", "")
	assert_eq(selected_id, "exact")
	trigger["params"]["port"]["_id"] = 99
	selected = EntrySelector.select([wildcard, exact], "personal", 0, 0, trigger)
	selected_id = selected.get("id", "")
	assert_eq(selected_id, "wild")
	assert_true(EntrySelector.select([wildcard], "personal", 0, 0, trigger, false).is_empty())
	wildcard["scope"] = "public"
	trigger["params"]["port"]["_id"] = 129
	assert_false(EntrySelector.select([wildcard], "public", 0, 0, trigger).is_empty())
	trigger["params"]["port"]["_id"] = 130
	assert_true(EntrySelector.select([wildcard], "public", 0, 0, trigger).is_empty())


## ACC-M09-VM-C11
## ACC-M09-BINDING-C24
func test_exit_requests_section_before_chapter_and_public_reset() -> void:
	var story: StoryState = StoryState.new()
	story.personal_phase = 0x0502
	story.personal_flags.resize(64)
	story.personal_flags.fill(true)
	var exit: ExitRequests = ExitRequests.new()
	exit.next_section = true
	exit.next_chapter = true
	exit.normal_return = false
	exit.apply(story, "personal")
	assert_eq(story.personal_phase, 3)
	assert_false(story.personal_flags[31])
	assert_true(story.personal_flags[32])
	story.public_phase = 0x0401
	story.public_flags.resize(64)
	exit.apply(story, "public")
	assert_eq(story.public_phase, 0)


## ACC-M09-VM-C09
func test_json_entity_id_matches_numeric_leaf_but_rejects_other_structures() -> void:
	var entry: Dictionary = JSON.parse_string(
		JSON.stringify(
			{
				"scope": "personal",
				"chapter": 0,
				"section": 0,
				"id": "json",
				"trigger": {"kind": "town_context", "params": {"port": {"kind": "port", "_id": 0}}}
			}
		)
	)
	var trigger: Dictionary = {
		"kind": "town_context", "params": {"port": {"kind": "port", "_id": 0}}
	}
	assert_false(EntrySelector.select([entry], "personal", 0, 0, trigger).is_empty())
	for value: Variant in [1, false, true, "0", null, 0.25]:
		trigger["params"]["port"]["_id"] = value
		assert_true(EntrySelector.select([entry], "personal", 0, 0, trigger).is_empty())
	entry["trigger"]["params"]["port"]["_id"] = 1
	trigger["params"]["port"]["_id"] = true
	assert_true(EntrySelector.select([entry], "personal", 0, 0, trigger).is_empty())
	entry["trigger"]["params"]["port"]["_id"] = 0
	trigger["params"]["port"] = {"kind": "port", "_id": 0, "extra": 0}
	assert_true(EntrySelector.select([entry], "personal", 0, 0, trigger).is_empty())
	entry["trigger"]["params"]["port"] = {"values": [0.25, null, {"id": 3.0}]}
	trigger["params"]["port"] = {"values": [0.25, null, {"id": 3}]}
	assert_false(EntrySelector.select([entry], "personal", 0, 0, trigger).is_empty())
	trigger["params"]["port"]["values"] = [null, 0.25, {"id": 3}]
	assert_true(EntrySelector.select([entry], "personal", 0, 0, trigger).is_empty())
