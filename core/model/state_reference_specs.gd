# K02：由字段契约生成的外键声明。
class_name StateReferenceSpecs
extends RefCounted

## #251：原版字节空引用；只适用于字段显式声明的 none_byte。
const NONE_BYTE: int = 255

const COLLECTIONS: Dictionary = {
	"persons": "Person",
	"nations": "NationState",
	"hero_fame": "HeroFame",
	"notables": "Notable",
	"pub_npcs": "PubNpc",
	"fleets": "Fleet",
	"ships": "Ship",
	"inventories": "ShipInventory",
	"reserve_ships": "FleetShip",
	"ports": "PortState",
	"port_locations": "PortLocation",
	"discoveries": "DiscoveryState",
	"items": "ItemState",
	"used_ship_stock": "UsedShipStock"
}
const SINGLETONS: Dictionary = {
	"player": "PlayerState",
	"party": "PartyState",
	"calendar": "Calendar",
	"daily": "DailyState",
	"voyage": "VoyageControl",
	"settings": "SessionSettings",
	"world": "WorldState",
	"story": "StoryState"
}
const REFERENCES: Dictionary = {
	"Person":
	{
		"fleet_uid": {"target": "fleets", "array": false},
		"port_id": {"target": "ports", "array": false, "sentinel_values": [254, 255]}
	},
	"NationState":
	{
		"merchant_port_id": {"target": "ports", "array": false},
		"aid_ship_type_id": {"target": "ship_types", "array": false},
		"capital_port_id": {"target": "ports", "array": false}
	},
	"HeroFame": {},
	"Notable": {"port_id": {"target": "ports", "array": false}},
	"PubNpc": {"port_id": {"target": "ports", "array": false}},
	"PortState":
	{
		"specialty_goods_id": {"target": "goods", "array": false},
		"shop_item_ids": {"target": "items", "array": true},
		"secret_item_id": {"target": "items", "array": false},
		"trade_region_id": {"target": "trade_regions", "array": false}
	},
	"PortLocation": {},
	"DiscoveryState": {},
	"ItemState": {},
	"Ship": {"type_id": {"target": "ship_types", "array": false, "none_byte": true}},
	"ShipInventory":
	{
		"ship_uid": {"target": "ships", "array": false},
		"cargo_goods_ids": {"target": "goods", "array": true},
		"captain_id": {"target": "persons", "array": false},
		"delivery_port_id": {"target": "ports", "array": false}
	},
	"FleetShip": {"ship_uid": {"target": "ships", "array": false}},
	"Fleet":
	{
		"item_ids": {"target": "items", "array": true},
		"goods_id": {"target": "goods", "array": false},
		"home_port_id": {"target": "ports", "array": false},
		"admiral_id": {"target": "persons", "array": false, "none_byte": true}
	},
	"UsedShipStock":
	{
		"ship_type_ids": {"target": "ship_types", "array": true},
		"port_id": {"target": "ports", "array": false}
	},
	"TradeRegionDef": {"goods_ids": {"target": "goods", "array": true}},
	"ShipTypeDef": {},
	"PlayerState": {},
	"PartyState":
	{
		"person_ids": {"target": "persons", "array": true},
		"item_ids": {"target": "items", "array": true}
	},
	"Calendar": {},
	"DailyState": {},
	"VoyageControl":
	{"current_landing_site_id": {"target": "discoveries", "array": false, "default": -1}},
	"SessionSettings": {},
	"WorldState":
	{
		"current_port_id": {"target": "ports", "array": false},
		"loaded_port_id": {"target": "ports", "array": false}
	},
	"StoryState": {},
	"VoyageLogEntry": {},
	"PortDef": {},
	"PersonDef": {},
	"ItemDef": {"permit_nation_id": {"target": "nations", "array": false}},
	"DiscoveryDef": {}
}
