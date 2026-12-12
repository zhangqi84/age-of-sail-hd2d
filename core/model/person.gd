# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:persons
class_name Person
extends RefCounted

enum FleetLink { NONE, FLEET, RESERVED_FE, DANGLING }
enum Post { UNEMPLOYED, ADMIRAL, CAPTAIN, FIRST_MATE, ACCOUNTANT, CHIEF_NAVIGATOR, UNASSIGNED }
const FLEET_LINK_KEYS: Array[String] = ["none", "fleet", "reserved_fe", "dangling"]
const POST_KEYS: Array[String] = [
	"unemployed", "admiral", "captain", "first_mate", "accountant", "chief_navigator", "unassigned"
]

## 现代身份/派生；写入者 K09
var id: int = 0
## persons:00；写入者 K09
var first_name_text_id: String = ""
## persons:0D；写入者 K09
var last_name_text_id: String = ""
## 现代身份/派生；写入者 K09
var custom_name: String = ""
## 中文1B6B7/1B6E0/1B706 两段13字节姓名的现代文本覆盖；写入者 K09
var custom_first_name: String = ""
## 中文1B6B7/1B6E0/1B706 两段13字节姓名的现代文本覆盖；写入者 K09
var custom_last_name: String = ""
## persons:1A；写入者 K09
var portrait_selector: int = 0
## persons:1C；写入者 K09
var leadership: int = 0
## persons:1D；写入者 K09
var seamanship: int = 0
## persons:1E；写入者 K09
var knowledge: int = 0
## persons:1F；写入者 K09
var intuition: int = 0
## persons:20；写入者 K09
var courage: int = 0
## persons:21；写入者 K09
var swordplay: int = 0
## persons:22；写入者 K09
var charm: int = 0
## persons:23；写入者 K09
var luck: int = 0
## persons:24；写入者 K09
var nav_level: int = 0
## persons:25；写入者 K09
var battle_level: int = 0
## persons:26；写入者 K09
var nav_exp: int = 0
## persons:28；写入者 K09
var battle_exp: int = 0
## persons:2A；写入者 K09
var age: int = 0
## persons:2B；写入者 K09
var loyalty: int = 0
## persons:2C；写入者 K09
var fleet_link: FleetLink = FleetLink.NONE
## persons:2C；写入者 K09
var raw_fleet_index: int = 0
## persons:2C；写入者 K09
var fleet_uid: int = 0
## persons:2D；写入者 K09
var port_id: int = 0
## persons:2E；写入者 K09
var post: Post = Post.UNEMPLOYED
## persons:2F；写入者 K09
var affinity_group: int = 0
## persons:2F；写入者 K09
var rival_gift_eligible: bool = false
## persons:2F；写入者 K09
var alternate_speech: bool = false
## persons:2F；写入者 K09
var pub_visible: bool = false
## persons:2F；写入者 K09
var pursuit_roll_variant: bool = false
## persons:2F；写入者 K09
var treat_bonus: bool = false
## persons:2F；写入者 K09
var guard_roll_variant: bool = false
## persons:30；写入者 K09
var skills: Array[String] = []
## persons:31；写入者 K09
var nation_id: int = 0
## persons:31；写入者 K09
var national_command_modifier: bool = false
## persons:31；写入者 K09
var fleet_interaction_eligible: bool = false
## persons:31；写入者 K09
var stationary_unemployed: bool = false
## persons:31；写入者 K09
var wage_arrears: bool = false

var first_name: TextRef:
	get:
		return TextRef.of(StringName(first_name_text_id))


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["first_name_text_id"] = first_name_text_id
	result["last_name_text_id"] = last_name_text_id
	result["custom_name"] = custom_name
	if not custom_first_name.is_empty():
		result["custom_first_name"] = custom_first_name
	if not custom_last_name.is_empty():
		result["custom_last_name"] = custom_last_name
	result["portrait_selector"] = portrait_selector
	result["leadership"] = leadership
	result["seamanship"] = seamanship
	result["knowledge"] = knowledge
	result["intuition"] = intuition
	result["courage"] = courage
	result["swordplay"] = swordplay
	result["charm"] = charm
	result["luck"] = luck
	result["nav_level"] = nav_level
	result["battle_level"] = battle_level
	result["nav_exp"] = nav_exp
	result["battle_exp"] = battle_exp
	result["age"] = age
	result["loyalty"] = loyalty
	result["fleet_link"] = FLEET_LINK_KEYS[fleet_link]
	result["raw_fleet_index"] = raw_fleet_index
	result["fleet_uid"] = fleet_uid
	result["port_id"] = port_id
	result["post"] = POST_KEYS[post]
	result["affinity_group"] = affinity_group
	result["rival_gift_eligible"] = rival_gift_eligible
	result["alternate_speech"] = alternate_speech
	result["pub_visible"] = pub_visible
	result["pursuit_roll_variant"] = pursuit_roll_variant
	result["treat_bonus"] = treat_bonus
	result["guard_roll_variant"] = guard_roll_variant
	result["skills"] = skills.duplicate()
	result["nation_id"] = nation_id
	result["national_command_modifier"] = national_command_modifier
	result["fleet_interaction_eligible"] = fleet_interaction_eligible
	result["stationary_unemployed"] = stationary_unemployed
	result["wage_arrears"] = wage_arrears
	return result


static func from_dict(data: Dictionary) -> Person:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["Person"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var link: String = data["fleet_link"]
	var fleet: int = data["fleet_uid"]
	if (link == "fleet" and fleet < 1) or (link != "fleet" and fleet != -1):
		Diagnostics.error(&"model.fleet_link")
		return null
	var result: Person = Person.new()
	result.id = data["id"]
	result.first_name_text_id = data["first_name_text_id"]
	result.last_name_text_id = data["last_name_text_id"]
	result.custom_name = data["custom_name"]
	result.custom_first_name = data.get("custom_first_name", "")
	result.custom_last_name = data.get("custom_last_name", "")
	result.portrait_selector = data["portrait_selector"]
	result.leadership = data["leadership"]
	result.seamanship = data["seamanship"]
	result.knowledge = data["knowledge"]
	result.intuition = data["intuition"]
	result.courage = data["courage"]
	result.swordplay = data["swordplay"]
	result.charm = data["charm"]
	result.luck = data["luck"]
	result.nav_level = data["nav_level"]
	result.battle_level = data["battle_level"]
	result.nav_exp = data["nav_exp"]
	result.battle_exp = data["battle_exp"]
	result.age = data["age"]
	result.loyalty = data["loyalty"]
	var fleet_link_key: String = data["fleet_link"]
	result.fleet_link = FLEET_LINK_KEYS.find(fleet_link_key) as FleetLink
	result.raw_fleet_index = data["raw_fleet_index"]
	result.fleet_uid = data["fleet_uid"]
	result.port_id = data["port_id"]
	var post_key: String = data["post"]
	result.post = POST_KEYS.find(post_key) as Post
	result.affinity_group = data["affinity_group"]
	result.rival_gift_eligible = data["rival_gift_eligible"]
	result.alternate_speech = data["alternate_speech"]
	result.pub_visible = data["pub_visible"]
	result.pursuit_roll_variant = data["pursuit_roll_variant"]
	result.treat_bonus = data["treat_bonus"]
	result.guard_roll_variant = data["guard_roll_variant"]
	var skills_values: Array = data["skills"]
	result.skills.assign(skills_values)
	result.nation_id = data["nation_id"]
	result.national_command_modifier = data["national_command_modifier"]
	result.fleet_interaction_eligible = data["fleet_interaction_eligible"]
	result.stationary_unemployed = data["stationary_unemployed"]
	result.wage_arrears = data["wage_arrears"]
	return result
