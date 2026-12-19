# gdlint: disable=max-file-lines,max-line-length
# K03/C-8：无 K02 依赖的纯结构契约；正则保留单行，由 tools/schema/generate_models.py 生成。
class_name ContentSpecs
extends RefCounted

const DEFINITIONS: Dictionary = {
	"Person":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"first_name_text_id": {"type": "string", "minLength": 1},
			"last_name_text_id": {"type": "string", "minLength": 1},
			"custom_name": {"type": "string", "minLength": 0},
			"custom_first_name":
			{
				"type": "string",
				"minLength": 0,
				"maxLength": 6,
				"pattern": "^[^\\x00-\\x1f\\x7f-\\x9f]*(?![\\s\\S])"
			},
			"custom_last_name":
			{
				"type": "string",
				"minLength": 0,
				"maxLength": 6,
				"pattern": "^[^\\x00-\\x1f\\x7f-\\x9f]*(?![\\s\\S])"
			},
			"portrait_selector": {"type": "integer", "minimum": 0, "maximum": 65535},
			"leadership": {"type": "integer", "minimum": 0, "maximum": 100},
			"seamanship": {"type": "integer", "minimum": 0, "maximum": 100},
			"knowledge": {"type": "integer", "minimum": 0, "maximum": 100},
			"intuition": {"type": "integer", "minimum": 0, "maximum": 100},
			"courage": {"type": "integer", "minimum": 0, "maximum": 100},
			"swordplay": {"type": "integer", "minimum": 0, "maximum": 100},
			"charm": {"type": "integer", "minimum": 0, "maximum": 255},
			"luck": {"type": "integer", "minimum": 0, "maximum": 100},
			"nav_level": {"type": "integer", "minimum": 0, "maximum": 255},
			"battle_level": {"type": "integer", "minimum": 0, "maximum": 255},
			"nav_exp": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"battle_exp": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"age": {"type": "integer", "minimum": 0, "maximum": 255},
			"loyalty": {"type": "integer", "minimum": 0, "maximum": 100},
			"fleet_link": {"type": "string", "enum": ["none", "fleet", "reserved_fe", "dangling"]},
			"raw_fleet_index": {"type": "integer", "minimum": 0, "maximum": 255},
			"fleet_uid": {"type": "integer", "minimum": -1, "maximum": 4294967295},
			"port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"post":
			{
				"type": "string",
				"enum":
				[
					"unemployed",
					"admiral",
					"captain",
					"first_mate",
					"accountant",
					"chief_navigator",
					"unassigned"
				]
			},
			"affinity_group": {"type": "integer", "minimum": 0, "maximum": 3},
			"rival_gift_eligible": {"type": "boolean"},
			"alternate_speech": {"type": "boolean"},
			"pub_visible": {"type": "boolean"},
			"pursuit_roll_variant": {"type": "boolean"},
			"treat_bonus": {"type": "boolean"},
			"guard_roll_variant": {"type": "boolean"},
			"skills":
			{
				"type": "array",
				"items":
				{
					"type": "string",
					"enum": ["negotiation", "accounting", "gunnery", "cartography", "survey"]
				},
				"minItems": 0,
				"maxItems": 5,
				"uniqueItems": true
			},
			"nation_id": {"type": "integer", "minimum": 0, "maximum": 15},
			"national_command_modifier": {"type": "boolean"},
			"fleet_interaction_eligible": {"type": "boolean"},
			"stationary_unemployed": {"type": "boolean"},
			"wage_arrears": {"type": "boolean"}
		},
		"required":
		[
			"id",
			"first_name_text_id",
			"last_name_text_id",
			"custom_name",
			"portrait_selector",
			"leadership",
			"seamanship",
			"knowledge",
			"intuition",
			"courage",
			"swordplay",
			"charm",
			"luck",
			"nav_level",
			"battle_level",
			"nav_exp",
			"battle_exp",
			"age",
			"loyalty",
			"fleet_link",
			"raw_fleet_index",
			"fleet_uid",
			"port_id",
			"post",
			"affinity_group",
			"rival_gift_eligible",
			"alternate_speech",
			"pub_visible",
			"pursuit_roll_variant",
			"treat_bonus",
			"guard_roll_variant",
			"skills",
			"nation_id",
			"national_command_modifier",
			"fleet_interaction_eligible",
			"stationary_unemployed",
			"wage_arrears"
		],
		"additionalProperties": false,
		"allOf":
		[
			{
				"if": {"properties": {"fleet_link": {"const": "fleet"}}},
				"then": {"properties": {"fleet_uid": {"minimum": 1}}},
				"else": {"properties": {"fleet_uid": {"const": -1}}}
			}
		]
	},
	"NationState":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 6},
			"guild_profit": {"type": "integer", "minimum": 0, "maximum": 65535},
			"target_nation": {"type": "integer", "minimum": 0, "maximum": 255},
			"strategy_mode": {"type": "integer", "minimum": 0, "maximum": 255},
			"merchant_port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"gold_aid_thousands": {"type": "integer", "minimum": 0, "maximum": 255},
			"aid_accumulator": {"type": "integer", "minimum": 0, "maximum": 255},
			"aid_ship_type_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"aid_ship_count": {"type": "integer", "minimum": 0, "maximum": 255},
			"aggression": {"type": "integer", "minimum": 0, "maximum": 255},
			"capital_port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"relations":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 255},
				"minItems": 7,
				"maxItems": 7
			},
			"event_port_ids":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 255},
				"minItems": 7,
				"maxItems": 7
			},
			"relation_modes":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 15},
				"minItems": 7,
				"maxItems": 7
			},
			"allied": {"type": "array", "items": {"type": "boolean"}, "minItems": 7, "maxItems": 7},
			"blockaded":
			{"type": "array", "items": {"type": "boolean"}, "minItems": 7, "maxItems": 7},
			"relation_condition_64":
			{"type": "array", "items": {"type": "boolean"}, "minItems": 7, "maxItems": 7},
			"relation_condition_128":
			{"type": "array", "items": {"type": "boolean"}, "minItems": 7, "maxItems": 7}
		},
		"required":
		[
			"id",
			"guild_profit",
			"target_nation",
			"strategy_mode",
			"merchant_port_id",
			"gold_aid_thousands",
			"aid_accumulator",
			"aid_ship_type_id",
			"aid_ship_count",
			"aggression",
			"capital_port_id",
			"relations",
			"event_port_ids",
			"relation_modes",
			"allied",
			"blockaded",
			"relation_condition_64",
			"relation_condition_128"
		],
		"additionalProperties": false
	},
	"HeroFame":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 5},
			"trade": {"type": "integer", "minimum": 0, "maximum": 65535},
			"piracy": {"type": "integer", "minimum": 0, "maximum": 65535},
			"adventure": {"type": "integer", "minimum": 0, "maximum": 65535},
			"relations":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 255},
				"minItems": 7,
				"maxItems": 7
			},
			"rank": {"type": "integer", "minimum": 0, "maximum": 255}
		},
		"required": ["id", "trade", "piracy", "adventure", "relations", "rank"],
		"additionalProperties": false
	},
	"Notable":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 19},
			"name_text_id": {"type": "string", "minLength": 1},
			"category": {"type": "integer", "minimum": 0, "maximum": 255},
			"portrait_id": {"type": "integer", "minimum": 0, "maximum": 65535},
			"port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"contract_condition_0": {"type": "boolean"},
			"contract_condition_1": {"type": "boolean"},
			"contract_condition_2": {"type": "boolean"},
			"contract_condition_3": {"type": "boolean"},
			"contract_condition_4": {"type": "boolean"},
			"contract_condition_5": {"type": "boolean"},
			"contract_condition_6": {"type": "boolean"},
			"contract_condition_7": {"type": "boolean"}
		},
		"required":
		[
			"id",
			"name_text_id",
			"category",
			"portrait_id",
			"port_id",
			"contract_condition_0",
			"contract_condition_1",
			"contract_condition_2",
			"contract_condition_3",
			"contract_condition_4",
			"contract_condition_5",
			"contract_condition_6",
			"contract_condition_7"
		],
		"additionalProperties": false
	},
	"PubNpc":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 29},
			"name_text_id": {"type": "string", "minLength": 1},
			"age": {"type": "integer", "minimum": 0, "maximum": 255},
			"port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"favor": {"type": "integer", "minimum": 0, "maximum": 100},
			"investigation_target": {"type": "integer", "minimum": -1, "maximum": 15},
			"investigation_class": {"type": "integer", "minimum": -1, "maximum": 15},
			"investigation_days": {"type": "integer", "minimum": 0, "maximum": 255},
			"role": {"type": "integer", "minimum": 0, "maximum": 1},
			"eligible": {"type": "boolean"},
			"level": {"type": "integer", "minimum": 0, "maximum": 3},
			"excluded": {"type": "boolean"},
			"unresolved_condition_02": {"type": "boolean"},
			"unresolved_condition_04": {"type": "boolean"},
			"unresolved_condition_80": {"type": "boolean"}
		},
		"required":
		[
			"id",
			"name_text_id",
			"age",
			"port_id",
			"favor",
			"investigation_target",
			"investigation_class",
			"investigation_days",
			"role",
			"eligible",
			"level",
			"excluded",
			"unresolved_condition_02",
			"unresolved_condition_04",
			"unresolved_condition_80"
		],
		"additionalProperties": false
	},
	"PortState":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"commerce": {"type": "integer", "minimum": 0, "maximum": 65535},
			"commerce_investment": {"type": "integer", "minimum": 0, "maximum": 65535},
			"industry": {"type": "integer", "minimum": 0, "maximum": 65535},
			"industry_investment": {"type": "integer", "minimum": 0, "maximum": 65535},
			"support":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 255},
				"minItems": 6,
				"maxItems": 6
			},
			"market_rates":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 255},
				"minItems": 10,
				"maxItems": 10
			},
			"specialty_price": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"specialty_goods_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"specialty_threshold_tens": {"type": "integer", "minimum": 0, "maximum": 255},
			"geography_id": {"type": "integer", "minimum": 0, "maximum": 255},
			"shop_item_ids":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -1, "maximum": 2147483647},
				"minItems": 3,
				"maxItems": 3
			},
			"secret_item_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"trade_region_id": {"type": "integer", "minimum": -1, "maximum": 12},
			"ship_stock_selector": {"type": "integer", "minimum": 0, "maximum": 255},
			"order_days": {"type": "integer", "minimum": 0, "maximum": 255},
			"drink_selector": {"type": "integer", "minimum": 0, "maximum": 255}
		},
		"required":
		[
			"id",
			"commerce",
			"commerce_investment",
			"industry",
			"industry_investment",
			"support",
			"market_rates",
			"specialty_price",
			"specialty_goods_id",
			"specialty_threshold_tens",
			"geography_id",
			"shop_item_ids",
			"secret_item_id",
			"trade_region_id",
			"ship_stock_selector",
			"order_days",
			"drink_selector"
		],
		"additionalProperties": false
	},
	"PortLocation":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"custom_name":
			{
				"type": "string",
				"minLength": 0,
				"maxLength": 8,
				"pattern": "^[^\\x00-\\x1f\\x7f-\\x9f]*(?![\\s\\S])"
			},
			"name_text_id": {"type": "string", "minLength": 1},
			"nation_id": {"type": "integer", "minimum": 0, "maximum": 7},
			"selected": {"type": "boolean"},
			"known": {"type": "boolean"},
			"lookout_excluded": {"type": "boolean"},
			"visited": {"type": "boolean"},
			"colonial_label": {"type": "boolean"}
		},
		"required":
		[
			"id",
			"name_text_id",
			"nation_id",
			"selected",
			"known",
			"lookout_excluded",
			"visited",
			"colonial_label"
		],
		"additionalProperties": false
	},
	"DiscoveryState":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"content": {"type": "integer", "minimum": 0, "maximum": 255},
			"reported": {"type": "boolean"},
			"discovered": {"type": "boolean"},
			"rumor": {"type": "boolean"},
			"excluded": {"type": "boolean"},
			"unresolved_condition_08": {"type": "boolean"}
		},
		"required":
		["id", "content", "reported", "discovered", "rumor", "excluded", "unresolved_condition_08"],
		"additionalProperties": false
	},
	"ItemState":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"rating_or_discovery": {"type": "integer", "minimum": 0, "maximum": 255},
			"equipped": {"type": "boolean"},
			"unresolved_condition_20": {"type": "boolean"},
			"unresolved_condition_40": {"type": "boolean"},
			"unresolved_condition_80": {"type": "boolean"}
		},
		"required":
		[
			"id",
			"rating_or_discovery",
			"equipped",
			"unresolved_condition_20",
			"unresolved_condition_40",
			"unresolved_condition_80"
		],
		"additionalProperties": false
	},
	"Ship":
	{
		"type": "object",
		"properties":
		{
			"slot": {"type": "integer", "minimum": 0, "maximum": 64},
			"uid": {"type": "integer", "minimum": 1, "maximum": 4294967295},
			"name_text_id": {"type": "string", "minLength": 1},
			"custom_name":
			{
				"type": "string",
				"minLength": 0,
				"maxLength": 7,
				"pattern": "^[^\\x00-\\x1f\\x7f-\\x9f]*(?![\\s\\S])"
			},
			"type_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"material": {"type": "integer", "minimum": 0, "maximum": 7},
			"wind_floor_disabled": {"type": "boolean"},
			"cannon_capacity": {"type": "integer", "minimum": 0, "maximum": 255},
			"crew_capacity": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"cargo_capacity": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"navigation_condition_8": {"type": "boolean"},
			"navigation_condition_32": {"type": "boolean"},
			"navigation_condition_64": {"type": "boolean"},
			"navigation_condition_128": {"type": "boolean"}
		},
		"required":
		[
			"slot",
			"uid",
			"name_text_id",
			"custom_name",
			"type_id",
			"material",
			"wind_floor_disabled",
			"cannon_capacity",
			"crew_capacity",
			"cargo_capacity",
			"navigation_condition_8",
			"navigation_condition_32",
			"navigation_condition_64",
			"navigation_condition_128"
		],
		"additionalProperties": false
	},
	"ShipInventory":
	{
		"type": "object",
		"properties":
		{
			"slot": {"type": "integer", "minimum": 0, "maximum": 39},
			"uid": {"type": "integer", "minimum": 1, "maximum": 4294967295},
			"ship_uid": {"type": "integer", "minimum": -1, "maximum": 4294967295},
			"water": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"food": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"materials": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"ammunition": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"load_cache": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"secondary_crew_percent": {"type": "integer", "minimum": 0, "maximum": 100},
			"sailing_crew_percent": {"type": "integer", "minimum": 0, "maximum": 100},
			"cargo_amounts":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 65535},
				"minItems": 5,
				"maxItems": 5
			},
			"cargo_goods_ids":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -1, "maximum": 2147483647},
				"minItems": 5,
				"maxItems": 5
			},
			"captain_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"delivery_port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"crew_health": {"type": "integer", "minimum": 0, "maximum": 100},
			"figurehead": {"type": "integer", "minimum": 0, "maximum": 255}
		},
		"required":
		[
			"slot",
			"uid",
			"ship_uid",
			"water",
			"food",
			"materials",
			"ammunition",
			"load_cache",
			"secondary_crew_percent",
			"sailing_crew_percent",
			"cargo_amounts",
			"cargo_goods_ids",
			"captain_id",
			"delivery_port_id",
			"crew_health",
			"figurehead"
		],
		"additionalProperties": false,
		"allOf":
		[
			{
				"if": {"properties": {"captain_id": {"const": -1}}},
				"then": {},
				"else": {"properties": {"delivery_port_id": {"const": -1}}}
			}
		]
	},
	"FleetShip":
	{
		"type": "object",
		"properties":
		{
			"slot": {"type": "integer", "minimum": 0, "maximum": 29},
			"uid": {"type": "integer", "minimum": 1, "maximum": 4294967295},
			"ship_link": {"type": "string", "enum": ["ship", "dangling"]},
			"crew": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"durability": {"type": "integer", "minimum": 0, "maximum": 255},
			"max_durability": {"type": "integer", "minimum": 0, "maximum": 255},
			"rudder": {"type": "integer", "minimum": 0, "maximum": 255},
			"sails": {"type": "integer", "minimum": 0, "maximum": 255},
			"cannons": {"type": "integer", "minimum": 0, "maximum": 255},
			"raw_ship_index": {"type": "integer", "minimum": 0, "maximum": 255},
			"ship_uid": {"type": "integer", "minimum": -1, "maximum": 4294967295},
			"cannon_type": {"type": "integer", "minimum": 0, "maximum": 7},
			"activity": {"type": "integer", "minimum": 0, "maximum": 3},
			"equipment_condition_8": {"type": "boolean"},
			"equipment_condition_64": {"type": "boolean"},
			"equipment_condition_128": {"type": "boolean"}
		},
		"required":
		[
			"slot",
			"uid",
			"ship_link",
			"crew",
			"durability",
			"max_durability",
			"rudder",
			"sails",
			"cannons",
			"raw_ship_index",
			"ship_uid",
			"cannon_type",
			"activity",
			"equipment_condition_8",
			"equipment_condition_64",
			"equipment_condition_128"
		],
		"additionalProperties": false,
		"allOf":
		[
			{
				"if": {"properties": {"ship_link": {"const": "dangling"}}},
				"then":
				{"properties": {"ship_uid": {"const": -1}, "raw_ship_index": {"maximum": 254}}},
				"else": {"properties": {"ship_uid": {"minimum": 1}}}
			}
		]
	},
	"Fleet":
	{
		"type": "object",
		"properties":
		{
			"slot": {"type": "integer", "minimum": 0, "maximum": 69},
			"uid": {"type": "integer", "minimum": 1, "maximum": 4294967295},
			"world_x": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"world_y": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"target_x": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"target_y": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"waypoint_x": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"waypoint_y": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"step_error": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"route_slot": {"type": "integer", "minimum": 0, "maximum": 7},
			"route_filled":
			{"type": "array", "items": {"type": "boolean"}, "minItems": 4, "maxItems": 4},
			"route_reserved_a": {"type": "boolean"},
			"route_view_preserved": {"type": "boolean"},
			"reset_step": {"type": "boolean"},
			"route_reserved_b": {"type": "boolean"},
			"route_reaches_destination": {"type": "boolean"},
			"route_reserved_c": {"type": "boolean"},
			"exact_target": {"type": "boolean"},
			"rebuild_route": {"type": "boolean"},
			"waypoint_active": {"type": "boolean"},
			"route_nodes":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -32768, "maximum": 32767},
				"minItems": 4,
				"maxItems": 4
			},
			"fraction_x": {"type": "integer", "minimum": 0, "maximum": 255},
			"fraction_y": {"type": "integer", "minimum": 0, "maximum": 255},
			"heading": {"type": "integer", "minimum": 0, "maximum": 255},
			"objective": {"type": "integer", "minimum": 0, "maximum": 255},
			"objective_argument": {"type": "integer", "minimum": 0, "maximum": 255},
			"item_ids":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -1, "maximum": 2147483647},
				"minItems": 4,
				"maxItems": 4
			},
			"goods_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"goods_amount": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"money_hundreds": {"type": "integer", "minimum": 0, "maximum": 65535},
			"home_port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"port_wait_days": {"type": "integer", "minimum": 0, "maximum": 255},
			"strength": {"type": "integer", "minimum": 0, "maximum": 255},
			"admiral_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"status_condition_0": {"type": "boolean"},
			"status_condition_1": {"type": "boolean"},
			"status_condition_2": {"type": "boolean"},
			"status_condition_3": {"type": "boolean"},
			"status_condition_4": {"type": "boolean"},
			"status_condition_5": {"type": "boolean"},
			"status_condition_6": {"type": "boolean"},
			"status_condition_7": {"type": "boolean"},
			"ships":
			{
				"type": "array",
				"items": {"$ref": "#/$defs/FleetShip"},
				"minItems": 0,
				"maxItems": 10,
				"uniqueItems": true
			}
		},
		"required":
		[
			"slot",
			"uid",
			"world_x",
			"world_y",
			"target_x",
			"target_y",
			"waypoint_x",
			"waypoint_y",
			"step_error",
			"route_slot",
			"route_filled",
			"route_reserved_a",
			"route_view_preserved",
			"reset_step",
			"route_reserved_b",
			"route_reaches_destination",
			"route_reserved_c",
			"exact_target",
			"rebuild_route",
			"waypoint_active",
			"route_nodes",
			"fraction_x",
			"fraction_y",
			"heading",
			"objective",
			"objective_argument",
			"item_ids",
			"goods_id",
			"goods_amount",
			"money_hundreds",
			"home_port_id",
			"port_wait_days",
			"strength",
			"admiral_id",
			"status_condition_0",
			"status_condition_1",
			"status_condition_2",
			"status_condition_3",
			"status_condition_4",
			"status_condition_5",
			"status_condition_6",
			"status_condition_7",
			"ships"
		],
		"additionalProperties": false
	},
	"UsedShipStock":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2},
			"ship_type_ids":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -1, "maximum": 2147483647},
				"minItems": 5,
				"maxItems": 5
			},
			"port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647}
		},
		"required": ["id", "ship_type_ids", "port_id"],
		"additionalProperties": false
	},
	"TradeRegionDef":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 12},
			"sell_prices":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"properties":
					{
						"goods_id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
						"price": {"type": "integer", "minimum": 0, "maximum": 65535}
					},
					"required": ["goods_id", "price"],
					"additionalProperties": false
				}
			},
			"buy_prices":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -32768, "maximum": 32767},
				"minItems": 9,
				"maxItems": 9
			},
			"goods_ids":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -1, "maximum": 2147483647},
				"minItems": 9,
				"maxItems": 9
			},
			"commerce_thresholds_tens":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 255},
				"minItems": 9,
				"maxItems": 9
			}
		},
		"required": ["id", "sell_prices", "buy_prices", "goods_ids", "commerce_thresholds_tens"],
		"additionalProperties": false
	},
	"ShipTypeDef":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"name_text_id": {"type": "string", "minLength": 1},
			"description_text_id": {"type": "string", "minLength": 1},
			"industry_requirement_factor": {"type": "integer", "minimum": 0, "maximum": 255},
			"base_durability": {"type": "integer", "minimum": 0, "maximum": 255},
			"base_rudder": {"type": "integer", "minimum": 0, "maximum": 255},
			"base_sails": {"type": "integer", "minimum": 0, "maximum": 255},
			"max_crew_tens": {"type": "integer", "minimum": 0, "maximum": 255},
			"min_crew": {"type": "integer", "minimum": 0, "maximum": 255},
			"capacity": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"cannon_slots": {"type": "integer", "minimum": 0, "maximum": 255},
			"wind_matrix_column": {"type": "integer", "minimum": 0, "maximum": 7},
			"base_price_units": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"key": {"type": "string", "minLength": 1},
			"template_name_text_id": {"type": "string", "minLength": 1},
			"template_material": {"type": "integer", "minimum": 0, "maximum": 7},
			"template_crew_capacity": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"template_wind_floor_disabled": {"type": "boolean"},
			"template_navigation_condition_8": {"type": "boolean"},
			"template_navigation_condition_32": {"type": "boolean"},
			"template_navigation_condition_64": {"type": "boolean"},
			"template_navigation_condition_128": {"type": "boolean"}
		},
		"required":
		[
			"id",
			"name_text_id",
			"description_text_id",
			"industry_requirement_factor",
			"base_durability",
			"base_rudder",
			"base_sails",
			"max_crew_tens",
			"min_crew",
			"capacity",
			"cannon_slots",
			"wind_matrix_column",
			"base_price_units",
			"key",
			"template_name_text_id",
			"template_material",
			"template_crew_capacity",
			"template_wind_floor_disabled",
			"template_navigation_condition_8",
			"template_navigation_condition_32",
			"template_navigation_condition_64",
			"template_navigation_condition_128"
		],
		"additionalProperties": false
	},
	"PlayerState":
	{
		"type": "object",
		"properties":
		{
			"money": {"type": "integer", "minimum": 0, "maximum": 4294967295},
			"bank_hundreds": {"type": "integer", "minimum": -32768, "maximum": 32767},
			"bank_remainder": {"type": "integer", "minimum": 0, "maximum": 255},
			"hero_id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"custom_name": {"type": "string", "minLength": 0}
		},
		"required": ["money", "bank_hundreds", "bank_remainder", "hero_id", "custom_name"],
		"additionalProperties": false
	},
	"PartyState":
	{
		"type": "object",
		"properties":
		{
			"days_at_sea": {"type": "integer", "minimum": 0, "maximum": 255},
			"water_percent": {"type": "integer", "minimum": 0, "maximum": 100},
			"food_percent": {"type": "integer", "minimum": 0, "maximum": 100},
			"person_ids":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -1, "maximum": 2147483647},
				"minItems": 30,
				"maxItems": 30
			},
			"wages_tens":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 255},
				"minItems": 30,
				"maxItems": 30
			},
			"item_ids":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": -1, "maximum": 2147483647},
				"minItems": 20,
				"maxItems": 20
			}
		},
		"required":
		["days_at_sea", "water_percent", "food_percent", "person_ids", "wages_tens", "item_ids"],
		"additionalProperties": false
	},
	"Calendar":
	{
		"type": "object",
		"properties":
		{
			"year_offset": {"type": "integer", "minimum": 0, "maximum": 255},
			"month": {"type": "integer", "minimum": 0, "maximum": 255},
			"day": {"type": "integer", "minimum": 0, "maximum": 255},
			"tick": {"type": "integer", "minimum": 0, "maximum": 255}
		},
		"required": ["year_offset", "month", "day", "tick"],
		"additionalProperties": false
	},
	"DailyState":
	{
		"type": "object",
		"properties":
		{
			"action_condition_1": {"type": "boolean"},
			"action_condition_2": {"type": "boolean"},
			"action_condition_64": {"type": "boolean"},
			"action_condition_128": {"type": "boolean"}
		},
		"required":
		["action_condition_1", "action_condition_2", "action_condition_64", "action_condition_128"],
		"additionalProperties": false
	},
	"VoyageControl":
	{
		"type": "object",
		"properties":
		{
			"wind_speed": {"type": "integer", "minimum": 0, "maximum": 7},
			"wind_direction": {"type": "integer", "minimum": 0, "maximum": 7},
			"wind_region": {"type": "integer", "minimum": 0, "maximum": 3},
			"current_speed": {"type": "integer", "minimum": 0, "maximum": 7},
			"current_direction": {"type": "integer", "minimum": 0, "maximum": 7},
			"current_weather_region": {"type": "integer", "minimum": 0, "maximum": 3},
			"anomaly": {"type": "integer", "minimum": 0, "maximum": 15},
			"rats": {"type": "boolean"},
			"scurvy": {"type": "boolean"},
			"announcement_pending": {"type": "boolean"},
			"announced": {"type": "boolean"},
			"landing_kind": {"type": "integer", "minimum": 0, "maximum": 3},
			"anchored": {"type": "boolean"},
			"auto_navigation": {"type": "boolean"},
			"balm_days": {"type": "integer", "minimum": 0, "maximum": 255},
			"current_landing_site_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"current_landing_water": {"type": "integer", "minimum": -1, "maximum": 1}
		},
		"required":
		[
			"wind_speed",
			"wind_direction",
			"wind_region",
			"current_speed",
			"current_direction",
			"current_weather_region",
			"anomaly",
			"rats",
			"scurvy",
			"announcement_pending",
			"announced",
			"landing_kind",
			"anchored",
			"auto_navigation",
			"balm_days"
		],
		"additionalProperties": false
	},
	"SessionSettings":
	{
		"type": "object",
		"properties":
		{
			"text_delay": {"type": "integer", "minimum": 0, "maximum": 255},
			"sea_delay": {"type": "integer", "minimum": 0, "maximum": 255},
			"mouse_speed": {"type": "integer", "minimum": 0, "maximum": 255},
			"scroll_range": {"type": "integer", "minimum": 0, "maximum": 255},
			"enabled_option_0": {"type": "boolean"},
			"enabled_option_1": {"type": "boolean"},
			"enabled_option_2": {"type": "boolean"},
			"enabled_option_3": {"type": "boolean"},
			"enabled_option_4": {"type": "boolean"},
			"enabled_option_5": {"type": "boolean"},
			"enabled_option_6": {"type": "boolean"},
			"enabled_option_7": {"type": "boolean"}
		},
		"required":
		[
			"text_delay",
			"sea_delay",
			"mouse_speed",
			"scroll_range",
			"enabled_option_0",
			"enabled_option_1",
			"enabled_option_2",
			"enabled_option_3",
			"enabled_option_4",
			"enabled_option_5",
			"enabled_option_6",
			"enabled_option_7"
		],
		"additionalProperties": false
	},
	"WorldState":
	{
		"type": "object",
		"properties":
		{
			"saved_sea_x": {"type": "integer", "minimum": -1, "maximum": 2159},
			"saved_sea_y": {"type": "integer", "minimum": -1, "maximum": 1079},
			"supply_price_port_id": {"type": "integer", "minimum": -1, "maximum": 32767},
			"current_port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"loaded_port_id": {"type": "integer", "minimum": -1, "maximum": 2147483647},
			"charted_cells":
			{"type": "array", "items": {"type": "boolean"}, "minItems": 4320, "maxItems": 4320},
			"charted_nodes":
			{"type": "array", "items": {"type": "boolean"}, "minItems": 622, "maxItems": 622},
			"total_charted": {"type": "integer", "minimum": 0, "maximum": 65535},
			"unreported_charted": {"type": "integer", "minimum": 0, "maximum": 65535},
			"event_x":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 65535},
				"minItems": 10,
				"maxItems": 10
			},
			"event_y":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 65535},
				"minItems": 10,
				"maxItems": 10
			},
			"event_types":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 255},
				"minItems": 10,
				"maxItems": 10
			},
			"event_cursor": {"type": "integer", "minimum": 0, "maximum": 255}
		},
		"required":
		[
			"current_port_id",
			"loaded_port_id",
			"charted_cells",
			"charted_nodes",
			"total_charted",
			"unreported_charted",
			"event_x",
			"event_y",
			"event_types",
			"event_cursor"
		],
		"additionalProperties": false
	},
	"StoryState":
	{
		"type": "object",
		"properties":
		{
			"personal_phase": {"type": "integer", "minimum": 0, "maximum": 65535},
			"public_phase": {"type": "integer", "minimum": 0, "maximum": 65535},
			"personal_flags":
			{"type": "array", "items": {"type": "boolean"}, "minItems": 64, "maxItems": 64},
			"public_flags":
			{"type": "array", "items": {"type": "boolean"}, "minItems": 64, "maxItems": 64},
			"personal_values":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 65535},
				"minItems": 64,
				"maxItems": 64
			},
			"public_values":
			{
				"type": "array",
				"items": {"type": "integer", "minimum": 0, "maximum": 65535},
				"minItems": 64,
				"maxItems": 64
			},
			"runtime_slots":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"properties":
					{
						"bank": {"type": "string", "minLength": 1},
						"name": {"type": "string", "minLength": 1},
						"kind": {"enum": ["number", "reference"]},
						"value": {"type": "integer", "minimum": 0, "maximum": 65535},
						"reference":
						{
							"type": "object",
							"properties":
							{
								"entity":
								{
									"type": "object",
									"properties":
									{
										"kind":
										{
											"enum":
											[
												"nation",
												"hero",
												"player",
												"person",
												"notable",
												"pub_npc",
												"party",
												"fleet_ship",
												"fleet",
												"ship_inventory",
												"ship",
												"ship_type",
												"port",
												"trade_region",
												"used_ship_stock",
												"discovery",
												"item",
												"colony",
												"goods"
											]
										},
										"id":
										{"type": "integer", "minimum": 0, "maximum": 2147483647},
										"identity": {"enum": ["id", "uid", "ship_uid"]},
										"fleet_uid":
										{"type": "integer", "minimum": 0, "maximum": 2147483647}
									},
									"required": ["kind", "id", "identity"],
									"additionalProperties": false
								},
								"view":
								{
									"type": "object",
									"properties":
									{
										"owner_policy":
										{
											"enum":
											[
												"shared_loaded_colony",
												"goods_name_reference_cell",
												"capture_fleet_or_reserve_slot",
												"singleton",
												"capture_entity",
												"retain_captured_owner"
											]
										},
										"parts":
										{
											"type": "array",
											"items":
											{
												"type": "object",
												"properties":
												{
													"field": {"type": "string", "minLength": 1},
													"width_bits": {"enum": [8, 16, 32]},
													"signed": {"type": "boolean"},
													"mask":
													{
														"type": "integer",
														"minimum": 0,
														"maximum": 2147483647
													},
													"shift":
													{
														"type": "integer",
														"minimum": 0,
														"maximum": 2147483647
													},
													"value_kind":
													{
														"enum":
														[
															"integer",
															"boolean",
															"enum",
															"text",
															"text_reference",
															"array_end"
														]
													},
													"bit_array_count":
													{
														"type": "integer",
														"minimum": 0,
														"maximum": 2147483647
													},
													"codes":
													{
														"type": "object",
														"additionalProperties":
														{
															"type": "integer",
															"minimum": 0,
															"maximum": 2147483647
														}
													},
													"semantics": {"const": "needs-research"},
													"diagnostic": {"type": "string", "minLength": 1}
												},
												"required": ["field"],
												"additionalProperties": false
											},
											"minItems": 1
										}
									},
									"required": ["owner_policy", "parts"],
									"additionalProperties": false
								},
								"captured_index":
								{"type": "integer", "minimum": 0, "maximum": 2147483647},
								"selected_index":
								{"type": "integer", "minimum": 0, "maximum": 2147483647},
								"capture_key": {"type": "string", "minLength": 1}
							},
							"required": [],
							"additionalProperties": false
						}
					},
					"required": ["bank", "name", "kind", "value", "reference"],
					"additionalProperties": false,
					"allOf":
					[
						{
							"if": {"properties": {"kind": {"const": "reference"}}},
							"then":
							{
								"properties":
								{
									"reference": {"required": ["entity", "view"]},
									"value": {"const": 0}
								}
							},
							"else":
							{
								"properties":
								{
									"reference":
									{
										"type": "object",
										"properties": {},
										"additionalProperties": false
									}
								}
							}
						}
					]
				}
			}
		},
		"required":
		[
			"personal_phase",
			"public_phase",
			"personal_flags",
			"public_flags",
			"personal_values",
			"public_values"
		],
		"additionalProperties": false
	},
	"VoyageLogEntry":
	{
		"type": "object",
		"properties":
		{
			"date_code": {"type": "integer", "minimum": 0, "maximum": 65535},
			"kind": {"type": "integer", "minimum": 0, "maximum": 65535},
			"subject": {"type": "integer", "minimum": 0, "maximum": 65535},
			"detail": {"type": "integer", "minimum": 0, "maximum": 65535},
			"price_low": {"type": "integer", "minimum": 0, "maximum": 65535},
			"quantity": {"type": "integer", "minimum": 0, "maximum": 65535}
		},
		"required": ["date_code", "kind", "subject", "detail", "price_low", "quantity"],
		"additionalProperties": false
	},
	"PortDef":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"world_x": {"type": "integer", "minimum": 0, "maximum": 65535},
			"world_y": {"type": "integer", "minimum": 0, "maximum": 65535},
			"key": {"type": "string", "minLength": 1},
			"map_id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"tileset_id": {"type": "integer", "minimum": 0, "maximum": 2147483647}
		},
		"required": ["id", "world_x", "world_y", "key", "map_id", "tileset_id"],
		"additionalProperties": false
	},
	"PersonDef":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"key": {"type": "string", "minLength": 1},
			"hero_choice_text_id": {"type": "string", "minLength": 1},
			"hero_gender": {"type": "string", "enum": ["male", "female"]}
		},
		"required": ["id", "key"],
		"additionalProperties": false
	},
	"ItemDef":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"name_text_id": {"type": "string", "minLength": 1},
			"image_selector": {"type": "integer", "minimum": 0, "maximum": 255},
			"price_hundreds": {"type": "integer", "minimum": 0, "maximum": 65535},
			"category": {"type": "integer", "minimum": 0, "maximum": 15},
			"key": {"type": "string", "minLength": 1},
			"permit_nation_id": {"type": "integer", "minimum": -1, "maximum": 5}
		},
		"required":
		[
			"id",
			"name_text_id",
			"image_selector",
			"price_hundreds",
			"category",
			"key",
			"permit_nation_id"
		],
		"additionalProperties": false
	},
	"DiscoveryDef":
	{
		"type": "object",
		"properties":
		{
			"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
			"world_x": {"type": "integer", "minimum": 0, "maximum": 65535},
			"world_y": {"type": "integer", "minimum": 0, "maximum": 65535},
			"difficulty": {"type": "integer", "minimum": 0, "maximum": 255},
			"category": {"type": "integer", "minimum": 0, "maximum": 7},
			"key": {"type": "string", "minLength": 1}
		},
		"required": ["id", "world_x", "world_y", "difficulty", "category", "key"],
		"additionalProperties": false
	}
}

const INITIAL: Dictionary = {
	"type": "object",
	"properties":
	{
		"schema": {"const": "initial_state"},
		"schema_version": {"const": 1},
		"player": {"$ref": "#/$defs/PlayerState"},
		"party": {"$ref": "#/$defs/PartyState"},
		"calendar": {"$ref": "#/$defs/Calendar"},
		"daily": {"$ref": "#/$defs/DailyState"},
		"voyage": {"$ref": "#/$defs/VoyageControl"},
		"settings": {"$ref": "#/$defs/SessionSettings"},
		"world": {"$ref": "#/$defs/WorldState"},
		"story": {"$ref": "#/$defs/StoryState"},
		"persons": {"type": "array", "items": {"$ref": "#/$defs/Person"}},
		"nations":
		{"type": "array", "items": {"$ref": "#/$defs/NationState"}, "minItems": 7, "maxItems": 7},
		"hero_fame":
		{"type": "array", "items": {"$ref": "#/$defs/HeroFame"}, "minItems": 6, "maxItems": 6},
		"notables":
		{"type": "array", "items": {"$ref": "#/$defs/Notable"}, "minItems": 20, "maxItems": 20},
		"pub_npcs":
		{"type": "array", "items": {"$ref": "#/$defs/PubNpc"}, "minItems": 30, "maxItems": 30},
		"fleets":
		{"type": "array", "items": {"$ref": "#/$defs/Fleet"}, "minItems": 0, "maxItems": 70},
		"ships":
		{"type": "array", "items": {"$ref": "#/$defs/Ship"}, "minItems": 0, "maxItems": 65},
		"inventories":
		{
			"type": "array",
			"items": {"$ref": "#/$defs/ShipInventory"},
			"minItems": 0,
			"maxItems": 40
		},
		"reserve_ships":
		{"type": "array", "items": {"$ref": "#/$defs/FleetShip"}, "minItems": 0, "maxItems": 30},
		"ports": {"type": "array", "items": {"$ref": "#/$defs/PortState"}},
		"port_locations": {"type": "array", "items": {"$ref": "#/$defs/PortLocation"}},
		"discoveries": {"type": "array", "items": {"$ref": "#/$defs/DiscoveryState"}},
		"items": {"type": "array", "items": {"$ref": "#/$defs/ItemState"}},
		"used_ship_stock":
		{"type": "array", "items": {"$ref": "#/$defs/UsedShipStock"}, "minItems": 3, "maxItems": 3},
		"voyage_log":
		{"type": "array", "items": {"$ref": "#/$defs/VoyageLogEntry"}, "maxItems": 48},
		"inventory_slot_health":
		{"type": "array", "items": {"type": "integer", "minimum": 0, "maximum": 100}},
		"rng":
		{
			"type": "object",
			"properties":
			{
				"main": {"type": "integer", "minimum": 0, "maximum": 4294967295},
				"story": {"type": "integer", "minimum": 0, "maximum": 4294967295},
				"ext": {"type": "integer", "minimum": 0, "maximum": 4294967295}
			},
			"required": ["main", "story"],
			"additionalProperties": false
		},
		"meta":
		{
			"type": "object",
			"properties":
			{
				"next_uid": {"type": "integer", "minimum": 1},
				"hero": {"type": "integer", "minimum": 0, "maximum": 2147483647},
				"data_version": {"type": "string"},
				"rules_version": {"enum": ["2", "1"]},
				"content_packs":
				{
					"type": "array",
					"items":
					{
						"type": "object",
						"properties":
						{
							"id": {"type": "string", "pattern": "^[a-z][a-z0-9_]*$"},
							"version":
							{"type": "string", "pattern": "^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$"},
							"sha256": {"type": "string", "pattern": "^[a-f0-9]{64}$"}
						},
						"required": ["id", "version", "sha256"],
						"additionalProperties": false
					}
				}
			},
			"required": ["next_uid", "hero", "data_version", "rules_version"],
			"additionalProperties": false
		}
	},
	"required":
	[
		"schema",
		"schema_version",
		"player",
		"party",
		"calendar",
		"daily",
		"voyage",
		"settings",
		"world",
		"story",
		"persons",
		"nations",
		"hero_fame",
		"notables",
		"pub_npcs",
		"fleets",
		"ships",
		"inventories",
		"reserve_ships",
		"ports",
		"port_locations",
		"discoveries",
		"items",
		"used_ship_stock",
		"rng",
		"meta"
	],
	"additionalProperties": false
}

const CITY_MAP: Dictionary = {
	"$schema": "https://json-schema.org/draft/2020-12/schema",
	"additionalProperties": false,
	"properties":
	{
		"collision_meta":
		{
			"items": {"maximum": 255, "minimum": 0, "type": "integer"},
			"maxItems": 4,
			"minItems": 4,
			"type": "array"
		},
		"doors":
		{
			"items":
			{
				"additionalProperties": false,
				"properties":
				{
					"building_id": {"maximum": 11, "minimum": 0, "type": "integer"},
					"x": {"maximum": 255, "minimum": 0, "type": "integer"},
					"y": {"maximum": 255, "minimum": 0, "type": "integer"}
				},
				"required": ["building_id", "x", "y"],
				"type": "object"
			},
			"maxItems": 12,
			"minItems": 12,
			"type": "array"
		},
		"height": {"const": 96},
		"id": {"maximum": 2147483647, "minimum": 0, "type": "integer"},
		"map_id": {"maximum": 2147483647, "minimum": 0, "type": "integer"},
		"schema": {"const": "city_map"},
		"schema_version": {"const": 1},
		"tiles":
		{
			"items": {"maximum": 255, "minimum": 0, "type": "integer"},
			"maxItems": 9216,
			"minItems": 9216,
			"type": "array"
		},
		"tileset_id": {"maximum": 2147483647, "minimum": 0, "type": "integer"},
		"width": {"const": 96}
	},
	"required":
	[
		"schema",
		"schema_version",
		"id",
		"map_id",
		"tileset_id",
		"width",
		"height",
		"tiles",
		"collision_meta",
		"doors"
	],
	"type": "object"
}

const DOCUMENTS: Dictionary = {
	"initial_state":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "initial_state"},
			"schema_version": {"const": 1},
			"player": {"$ref": "#/$defs/PlayerState"},
			"party": {"$ref": "#/$defs/PartyState"},
			"calendar": {"$ref": "#/$defs/Calendar"},
			"daily": {"$ref": "#/$defs/DailyState"},
			"voyage": {"$ref": "#/$defs/VoyageControl"},
			"settings": {"$ref": "#/$defs/SessionSettings"},
			"world": {"$ref": "#/$defs/WorldState"},
			"story": {"$ref": "#/$defs/StoryState"},
			"persons": {"type": "array", "items": {"$ref": "#/$defs/Person"}},
			"nations":
			{
				"type": "array",
				"items": {"$ref": "#/$defs/NationState"},
				"minItems": 7,
				"maxItems": 7
			},
			"hero_fame":
			{"type": "array", "items": {"$ref": "#/$defs/HeroFame"}, "minItems": 6, "maxItems": 6},
			"notables":
			{"type": "array", "items": {"$ref": "#/$defs/Notable"}, "minItems": 20, "maxItems": 20},
			"pub_npcs":
			{"type": "array", "items": {"$ref": "#/$defs/PubNpc"}, "minItems": 30, "maxItems": 30},
			"fleets":
			{"type": "array", "items": {"$ref": "#/$defs/Fleet"}, "minItems": 0, "maxItems": 70},
			"ships":
			{"type": "array", "items": {"$ref": "#/$defs/Ship"}, "minItems": 0, "maxItems": 65},
			"inventories":
			{
				"type": "array",
				"items": {"$ref": "#/$defs/ShipInventory"},
				"minItems": 0,
				"maxItems": 40
			},
			"reserve_ships":
			{
				"type": "array",
				"items": {"$ref": "#/$defs/FleetShip"},
				"minItems": 0,
				"maxItems": 30
			},
			"ports": {"type": "array", "items": {"$ref": "#/$defs/PortState"}},
			"port_locations": {"type": "array", "items": {"$ref": "#/$defs/PortLocation"}},
			"discoveries": {"type": "array", "items": {"$ref": "#/$defs/DiscoveryState"}},
			"items": {"type": "array", "items": {"$ref": "#/$defs/ItemState"}},
			"used_ship_stock":
			{
				"type": "array",
				"items": {"$ref": "#/$defs/UsedShipStock"},
				"minItems": 3,
				"maxItems": 3
			},
			"voyage_log":
			{"type": "array", "items": {"$ref": "#/$defs/VoyageLogEntry"}, "maxItems": 48},
			"inventory_slot_health":
			{"type": "array", "items": {"type": "integer", "minimum": 0, "maximum": 100}},
			"rng":
			{
				"type": "object",
				"properties":
				{
					"main": {"type": "integer", "minimum": 0, "maximum": 4294967295},
					"story": {"type": "integer", "minimum": 0, "maximum": 4294967295},
					"ext": {"type": "integer", "minimum": 0, "maximum": 4294967295}
				},
				"required": ["main", "story"],
				"additionalProperties": false
			},
			"meta":
			{
				"type": "object",
				"properties":
				{
					"next_uid": {"type": "integer", "minimum": 1},
					"hero": {"type": "integer", "minimum": 0, "maximum": 2147483647},
					"data_version": {"type": "string"},
					"rules_version": {"enum": ["2", "1"]},
					"content_packs":
					{
						"type": "array",
						"items":
						{
							"type": "object",
							"properties":
							{
								"id": {"type": "string", "pattern": "^[a-z][a-z0-9_]*$"},
								"version":
								{
									"type": "string",
									"pattern": "^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$"
								},
								"sha256": {"type": "string", "pattern": "^[a-f0-9]{64}$"}
							},
							"required": ["id", "version", "sha256"],
							"additionalProperties": false
						}
					}
				},
				"required": ["next_uid", "hero", "data_version", "rules_version"],
				"additionalProperties": false
			}
		},
		"required":
		[
			"schema",
			"schema_version",
			"player",
			"party",
			"calendar",
			"daily",
			"voyage",
			"settings",
			"world",
			"story",
			"persons",
			"nations",
			"hero_fame",
			"notables",
			"pub_npcs",
			"fleets",
			"ships",
			"inventories",
			"reserve_ships",
			"ports",
			"port_locations",
			"discoveries",
			"items",
			"used_ship_stock",
			"rng",
			"meta"
		],
		"additionalProperties": false
	},
	"pack":
	{
		"type": "object",
		"additionalProperties": false,
		"required": ["id", "version", "requires", "id_ranges", "files"],
		"properties":
		{
			"id": {"type": "string", "pattern": "^[a-z][a-z0-9_]*$"},
			"version": {"type": "string", "pattern": "^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$"},
			"requires":
			{
				"type": "object",
				"required": ["original"],
				"additionalProperties":
				{"type": "string", "pattern": "^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$"}
			},
			"id_ranges":
			{
				"type": "object",
				"additionalProperties": false,
				"properties":
				{
					"persons":
					{
						"type": "array",
						"minItems": 2,
						"maxItems": 2,
						"items": {"type": "integer", "minimum": 1000, "maximum": 2147483647}
					},
					"goods":
					{
						"type": "array",
						"minItems": 2,
						"maxItems": 2,
						"items": {"type": "integer", "minimum": 1000, "maximum": 2147483647}
					},
					"items":
					{
						"type": "array",
						"minItems": 2,
						"maxItems": 2,
						"items": {"type": "integer", "minimum": 1000, "maximum": 2147483647}
					},
					"ports":
					{
						"type": "array",
						"minItems": 2,
						"maxItems": 2,
						"items": {"type": "integer", "minimum": 1000, "maximum": 2147483647}
					},
					"ship_types":
					{
						"type": "array",
						"minItems": 2,
						"maxItems": 2,
						"items": {"type": "integer", "minimum": 1000, "maximum": 2147483647}
					},
					"discoveries":
					{
						"type": "array",
						"minItems": 2,
						"maxItems": 2,
						"items": {"type": "integer", "minimum": 1000, "maximum": 2147483647}
					}
				}
			},
			"shipyards":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"additionalProperties": false,
					"required": ["ship_type_id", "port_id", "panel_model_id"],
					"properties":
					{
						"ship_type_id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
						"port_id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
						"panel_model_id": {"type": "integer", "minimum": 0, "maximum": 2147483647}
					}
				}
			},
			"files":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"additionalProperties": false,
					"required": ["path", "sha256"],
					"properties":
					{
						"path":
						{
							"type": "string",
							"pattern":
							"^(initial_state\\.json|tables/[a-z_]+\\.json|events/[a-z0-9_]+\\.json|text/zh_han[st]\\.json)$"
						},
						"sha256": {"type": "string", "pattern": "^[a-f0-9]{64}$"}
					}
				}
			}
		}
	},
	"ports":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "ports"},
			"schema_version": {"const": 1},
			"entries": {"type": "array", "items": {"$ref": "#/$defs/PortDef"}}
		},
		"required": ["schema", "schema_version", "entries"],
		"additionalProperties": false
	},
	"persons":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "persons"},
			"schema_version": {"const": 1},
			"entries": {"type": "array", "items": {"$ref": "#/$defs/PersonDef"}}
		},
		"required": ["schema", "schema_version", "entries"],
		"additionalProperties": false
	},
	"items":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "items"},
			"schema_version": {"const": 1},
			"entries": {"type": "array", "items": {"$ref": "#/$defs/ItemDef"}}
		},
		"required": ["schema", "schema_version", "entries"],
		"additionalProperties": false
	},
	"discoveries":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "discoveries"},
			"schema_version": {"const": 1},
			"entries": {"type": "array", "items": {"$ref": "#/$defs/DiscoveryDef"}}
		},
		"required": ["schema", "schema_version", "entries"],
		"additionalProperties": false
	},
	"ship_types":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "ship_types"},
			"schema_version": {"const": 1},
			"entries": {"type": "array", "items": {"$ref": "#/$defs/ShipTypeDef"}}
		},
		"required": ["schema", "schema_version", "entries"],
		"additionalProperties": false
	},
	"trade_regions":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "trade_regions"},
			"schema_version": {"const": 1},
			"entries": {"type": "array", "items": {"$ref": "#/$defs/TradeRegionDef"}}
		},
		"required": ["schema", "schema_version", "entries"],
		"additionalProperties": false
	},
	"goods":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "goods"},
			"schema_version": {"const": 1},
			"entries":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"properties":
					{
						"id": {"type": "integer", "minimum": 0, "maximum": 2147483647},
						"key": {"type": "string", "minLength": 1},
						"name_text_id": {"type": "string"},
						"category": {"type": "integer", "minimum": 0, "maximum": 9}
					},
					"required": ["id", "key", "name_text_id", "category"],
					"additionalProperties": false
				}
			}
		},
		"required": ["schema", "schema_version", "entries"],
		"additionalProperties": false
	},
	"manifest":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "manifest"},
			"schema_version": {"const": 1},
			"data_version": {"type": "string", "minLength": 1},
			"verified": {"type": "boolean"},
			"files":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"properties":
					{
						"path":
						{
							"type": "string",
							"pattern":
							"^(?:music/remaster/licenses/musescore_general_license\\.md|(?:tables/[a-z_]+|initial_state)\\.json|(?:maps|images|font|text|music|sfx|events|packs)/(?:[a-z0-9_-]+/)*[a-z0-9_-]+(?:\\.idx)?\\.(?:json|png|ogg))$"
						},
						"sha256": {"type": "string", "pattern": "^[a-f0-9]{64}$"}
					},
					"required": ["path", "sha256"],
					"additionalProperties": false
				}
			},
			"sources":
			{
				"type": "object",
				"additionalProperties": {"type": "string", "pattern": "^[a-f0-9]{64}$"}
			},
			"exceptions":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"properties":
					{
						"entity": {"type": "string"},
						"field": {"type": "string"},
						"raw": {},
						"reason": {"type": "string"}
					},
					"required": ["entity", "field", "raw", "reason"],
					"additionalProperties": false
				}
			},
			"limitations": {"type": "array", "items": {"type": "string"}},
			"synthetic": {"type": "boolean"}
		},
		"required":
		[
			"schema",
			"schema_version",
			"data_version",
			"verified",
			"files",
			"sources",
			"exceptions",
			"limitations"
		],
		"additionalProperties": false
	},
	"ending_sequences":
	{
		"type": "object",
		"properties":
		{
			"schema": {"const": "ending_sequences"},
			"schema_version": {"const": 1},
			"routes":
			{
				"type": "object",
				"minProperties": 1,
				"propertyNames": {"pattern": "^[0-9]+$"},
				"additionalProperties":
				{
					"type": "array",
					"items":
					{
						"type": "object",
						"properties":
						{
							"text_id": {"type": "string", "minLength": 1},
							"layout": {"type": "string", "enum": ["upper", "lower", "narration"]},
							"image": {"type": "integer", "minimum": -1},
							"source":
							{
								"type": "object",
								"properties":
								{
									"file": {"type": "string", "enum": ["END.EXE"]},
									"call_file_offset": {"type": "integer", "minimum": 0}
								},
								"required": ["file", "call_file_offset"],
								"additionalProperties": false
							}
						},
						"required": ["text_id", "layout", "image", "source"],
						"additionalProperties": false
					},
					"minItems": 1
				}
			},
			"history":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"properties":
					{
						"text_id": {"type": "string", "minLength": 1},
						"layout": {"type": "string", "enum": ["upper", "lower", "narration"]},
						"image": {"type": "integer", "minimum": -1},
						"source":
						{
							"type": "object",
							"properties":
							{
								"file": {"type": "string", "enum": ["END.EXE"]},
								"call_file_offset": {"type": "integer", "minimum": 0}
							},
							"required": ["file", "call_file_offset"],
							"additionalProperties": false
						}
					},
					"required": ["text_id", "layout", "image", "source"],
					"additionalProperties": false
				},
				"minItems": 1
			},
			"extra_175d":
			{
				"type": "array",
				"items":
				{
					"type": "object",
					"properties":
					{
						"text_id": {"type": "string", "minLength": 1},
						"layout": {"type": "string", "enum": ["upper", "lower", "narration"]},
						"image": {"type": "integer", "minimum": -1},
						"source":
						{
							"type": "object",
							"properties":
							{
								"file": {"type": "string", "enum": ["END.EXE"]},
								"call_file_offset": {"type": "integer", "minimum": 0}
							},
							"required": ["file", "call_file_offset"],
							"additionalProperties": false
						}
					},
					"required": ["text_id", "layout", "image", "source"],
					"additionalProperties": false
				},
				"minItems": 1
			}
		},
		"required": ["schema", "schema_version", "routes", "history", "extra_175d"],
		"additionalProperties": false
	}
}

# 仅校验原版保留 ID 集合，扩展不受此数量限制。
const ORIGINAL_COLLECTION_COUNTS: Dictionary = {
	"persons": 120, "ports": 100, "port_locations": 130, "discoveries": 100, "items": 100
}
