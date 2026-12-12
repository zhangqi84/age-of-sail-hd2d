# 逐字段模型契约

M2-A #30 字段唯一归属（PR #29 裁决）：Person 姓名/头像由 dos-v3/fields/rules.json 通用水手 writer 写入，只留动态；PortLocation 名称有 dos-v2/lifecycle/five-string-writer-proof.json 的 SNR1:2AC8 写入，只留动态。港坐标无已证运行 writer，只留 PortDef。
DiscoveryState.content 与 ItemState.rating_or_discovery 由 dos-v1/lifecycle/shared-initialization-loops.json 第三循环写入，只留动态。物品名称/图像/价格/类别及发现物坐标/难度/类别在现有目录无运行 writer，只留定义。后续若补证 writer，再按接口变更流程调整，不能维持两份可写真相。
Person.DANGLING 与 RESERVED_FE 独立；FleetShip.ship_link=dangling（JSON 实际字符串 dangling）保留悬空目标，原始索引由 raw_fleet_index/raw_ship_index 保留；不伪造实体或运行行为。

由 `tools/schema/model_contract.py` 生成。每个字段只有一个写入领域；JSON Schema 是结构与范围的机器版本。

偏移只属于离线导入元数据。引用指向固定实体的 id 或可重用实体的 uid，空引用 -1。

## Person

原记录族：`persons`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K09|
|`first_name_text_id`|string |0x00|K09|
|`last_name_text_id`|string |0x0D|K09|
|`custom_name`|string |现代身份/派生|K09|
|`custom_first_name`|string |中文1B6B7/1B6E0/1B706 两段13字节姓名的现代文本覆盖|K09|
|`custom_last_name`|string |中文1B6B7/1B6E0/1B706 两段13字节姓名的现代文本覆盖|K09|
|`portrait_selector`|integer 0..65535|0x1A|K09|
|`leadership`|integer 0..100|0x1C|K09|
|`seamanship`|integer 0..100|0x1D|K09|
|`knowledge`|integer 0..100|0x1E|K09|
|`intuition`|integer 0..100|0x1F|K09|
|`courage`|integer 0..100|0x20|K09|
|`swordplay`|integer 0..100|0x21|K09|
|`charm`|integer 0..255|0x22|K09|
|`luck`|integer 0..100|0x23|K09|
|`nav_level`|integer 0..255|0x24|K09|
|`battle_level`|integer 0..255|0x25|K09|
|`nav_exp`|integer -32768..32767|0x26|K09|
|`battle_exp`|integer -32768..32767|0x28|K09|
|`age`|integer 0..255|0x2A|K09|
|`loyalty`|integer 0..100|0x2B|K09|
|`fleet_link`|string ['none', 'fleet', 'reserved_fe', 'dangling']|0x2C|K09|
|`raw_fleet_index`|integer 0..255|0x2C|K09|
|`fleet_uid`|integer -1..4294967295|0x2C|K09|
|`port_id`|integer -1..2147483647；原导入位宽另保留|0x2D|K09|
|`post`|string ['unemployed', 'admiral', 'captain', 'first_mate', 'accountant', 'chief_navigator', 'unassigned']|0x2E|K09|
|`affinity_group`|integer 0..3|0x2F mask=0x3|K09|
|`rival_gift_eligible`|boolean |0x2F mask=0x4|K09|
|`alternate_speech`|boolean |0x2F mask=0x8|K09|
|`pub_visible`|boolean |0x2F mask=0x10|K09|
|`pursuit_roll_variant`|boolean |0x2F mask=0x20|K09|
|`treat_bonus`|boolean |0x2F mask=0x40|K09|
|`guard_roll_variant`|boolean |0x2F mask=0x80|K09|
|`skills`|string[5] ['negotiation', 'accounting', 'gunnery', 'cartography', 'survey']|0x30|K09|
|`nation_id`|integer 0..15|0x31 mask=0xF|K09|
|`national_command_modifier`|boolean |0x31 mask=0x10|K09|
|`fleet_interaction_eligible`|boolean |0x31 mask=0x20|K09|
|`stationary_unemployed`|boolean |0x31 mask=0x40|K09|
|`wage_arrears`|boolean |0x31 mask=0x80|K09|

## NationState

原记录族：`countries`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..6|现代身份/派生|K10|
|`guild_profit`|integer 0..65535|0x00|K10|
|`target_nation`|integer 0..255|0x02|K10|
|`strategy_mode`|integer 0..255|0x03|K10|
|`merchant_port_id`|integer -1..2147483647；原导入位宽另保留|0x04|K10|
|`gold_aid_thousands`|integer 0..255|0x05|K10|
|`aid_accumulator`|integer 0..255|0x06|K10|
|`aid_ship_type_id`|integer -1..2147483647；原导入位宽另保留|0x07|K10|
|`aid_ship_count`|integer 0..255|0x08|K10|
|`aggression`|integer 0..255|0x09|K10|
|`capital_port_id`|integer -1..2147483647；原导入位宽另保留|0x0A|K10|
|`relations`|integer[7] 0..255|0x0B|K10|
|`event_port_ids`|integer[7] 0..255|0x19|K10|
|`relation_modes`|integer[7] 0..15|0x12 mask=0xF|K10|
|`allied`|boolean[7] |0x12 mask=0x20|K10|
|`blockaded`|boolean[7] |0x12 mask=0x10|K10|
|`relation_condition_64`|boolean[7] |0x12 mask=0x40|K10|
|`relation_condition_128`|boolean[7] |0x12 mask=0x80|K10|

## HeroFame

原记录族：`protagonist-fame`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..5|现代身份/派生|K10|
|`trade`|integer 0..65535|0x00|K10|
|`piracy`|integer 0..65535|0x02|K10|
|`adventure`|integer 0..65535|0x04|K10|
|`relations`|integer[7] 0..255|0x06|K10|
|`rank`|integer 0..255|0x0D|K10|

## Notable

原记录族：`notables`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..19|现代身份/派生|K10|
|`name_text_id`|string |0x00|K10|
|`category`|integer 0..255|0x11|K10|
|`portrait_id`|integer 0..65535|0x12|K10|
|`port_id`|integer -1..2147483647；原导入位宽另保留|0x15|K10|
|`contract_condition_0`|boolean |0x14 mask=0x1|K10|
|`contract_condition_1`|boolean |0x14 mask=0x2|K10|
|`contract_condition_2`|boolean |0x14 mask=0x4|K10|
|`contract_condition_3`|boolean |0x14 mask=0x8|K10|
|`contract_condition_4`|boolean |0x14 mask=0x10|K10|
|`contract_condition_5`|boolean |0x14 mask=0x20|K10|
|`contract_condition_6`|boolean |0x14 mask=0x40|K10|
|`contract_condition_7`|boolean |0x14 mask=0x80|K10|

## PubNpc

原记录族：`port-NPCs`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..29|现代身份/派生|K08|
|`name_text_id`|string |0x00|K08|
|`age`|integer 0..255|0x0D|K05|
|`port_id`|integer -1..2147483647；原导入位宽另保留|0x0E|K08|
|`favor`|integer 0..100|0x0F|K08|
|`investigation_target`|integer -1..15|0x10 mask=0xF|K08|
|`investigation_class`|integer -1..15|0x10 mask=0xF0|K08|
|`investigation_days`|integer 0..255|0x11|K08|
|`role`|integer 0..1|0x12 mask=0x1|K08|
|`eligible`|boolean |0x12 mask=0x8|K08|
|`level`|integer 0..3|0x12 mask=0x30|K08|
|`excluded`|boolean |0x12 mask=0x40|K08|
|`unresolved_condition_02`|boolean |0x12 mask=0x2；needs-research：原样保留，不赋业务含义|K08|
|`unresolved_condition_04`|boolean |0x12 mask=0x4；needs-research：原样保留，不赋业务含义|K08|
|`unresolved_condition_80`|boolean |0x12 mask=0x80；needs-research：原样保留，不赋业务含义|K08|

## PortState

原记录族：`port-economy`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K08|
|`commerce`|integer 0..65535|0x00|K08|
|`commerce_investment`|integer 0..65535|0x02|K08|
|`industry`|integer 0..65535|0x04|K08|
|`industry_investment`|integer 0..65535|0x06|K08|
|`support`|integer[6] 0..255|0x08|K08|
|`market_rates`|integer[10] 0..255|0x0E|K08|
|`specialty_price`|integer -32768..32767|0x18|K08|
|`specialty_goods_id`|integer -1..2147483647；原导入位宽另保留|0x1A|K08|
|`specialty_threshold_tens`|integer 0..255|0x1B|K08|
|`geography_id`|integer 0..255|0x1C|K08|
|`shop_item_ids`|integer[3] -1..2147483647；原导入位宽另保留|0x1D|K08|
|`secret_item_id`|integer -1..2147483647；原导入位宽另保留|0x20|K08|
|`trade_region_id`|integer -1..12|0x21|K08|
|`ship_stock_selector`|integer 0..255|0x22|K08|
|`order_days`|integer 0..255|0x23|K08|
|`drink_selector`|integer 0..255|0x24|K08|

## PortLocation

原记录族：`port-locations`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K10|
|`custom_name`|string |0x04 名称域可写投影；SNR1:2AC8 / five-string-writer-proof|K10|
|`name_text_id`|string |0x04|K10|
|`nation_id`|integer 0..7|0x15 mask=0x7|K10|
|`selected`|boolean |0x15 mask=0x8|K10|
|`known`|boolean |0x15 mask=0x10|K10|
|`lookout_excluded`|boolean |0x15 mask=0x20|K10|
|`visited`|boolean |0x15 mask=0x40|K10|
|`colonial_label`|boolean |0x15 mask=0x80|K10|

## DiscoveryState

原记录族：`discoveries`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K10|
|`content`|integer 0..255|0x04|K10|
|`reported`|boolean |0x06 mask=0x10|K10|
|`discovered`|boolean |0x06 mask=0x20|K10|
|`rumor`|boolean |0x06 mask=0x40|K10|
|`excluded`|boolean |0x06 mask=0x80|K10|
|`unresolved_condition_08`|boolean |0x06 mask=0x8；needs-research：原样保留，不赋业务含义|K10|

## ItemState

原记录族：`items`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K08|
|`rating_or_discovery`|integer 0..255|0x12|K08|
|`equipped`|boolean |0x13 mask=0x10|K09|
|`unresolved_condition_20`|boolean |0x13 mask=0x20；needs-research：原样保留，不赋业务含义|K08|
|`unresolved_condition_40`|boolean |0x13 mask=0x40；needs-research：原样保留，不赋业务含义|K08|
|`unresolved_condition_80`|boolean |0x13 mask=0x80；needs-research：原样保留，不赋业务含义|K08|

## Ship

原记录族：`ship-instances`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`slot`|integer 0..64|现代身份/派生|K09|
|`uid`|integer 1..4294967295|现代身份/派生|K09|
|`name_text_id`|string |0x00|K09|
|`custom_name`|string |现代身份/派生|K09|
|`type_id`|integer -1..2147483647；原导入位宽另保留|0x0F|K09|
|`material`|integer 0..7|0x10 mask=0x7|K09|
|`wind_floor_disabled`|boolean |0x10 mask=0x10|K09|
|`cannon_capacity`|integer 0..255|0x11|K09|
|`crew_capacity`|integer -32768..32767|0x12|K09|
|`cargo_capacity`|integer -32768..32767|0x14|K09|
|`navigation_condition_8`|boolean |0x10 mask=0x8|K09|
|`navigation_condition_32`|boolean |0x10 mask=0x20|K09|
|`navigation_condition_64`|boolean |0x10 mask=0x40|K09|
|`navigation_condition_128`|boolean |0x10 mask=0x80|K09|

## ShipInventory

原记录族：`ship-inventory`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`slot`|integer 0..39|现代身份/派生|K09|
|`uid`|integer 1..4294967295|现代身份/派生|K09|
|`ship_uid`|integer -1..4294967295|现代身份/派生|K09|
|`water`|integer -32768..32767|0x00|K09|
|`food`|integer -32768..32767|0x02|K09|
|`materials`|integer -32768..32767|0x04|K09|
|`ammunition`|integer -32768..32767|0x06|K09|
|`load_cache`|integer -32768..32767|0x0A|K09|
|`secondary_crew_percent`|integer 0..100|0x08|K09|
|`sailing_crew_percent`|integer 0..100|0x09|K09|
|`cargo_amounts`|integer[5] 0..65535|0x0C|K09|
|`cargo_goods_ids`|integer[5] -1..2147483647；原导入位宽另保留|0x16|K09|
|`captain_id`|integer -1..2147483647；原导入位宽另保留|0x1B|K09|
|`delivery_port_id`|integer -1..2147483647；原导入位宽另保留|0x1B|K09|
|`crew_health`|integer 0..100|0x1C|K09|
|`figurehead`|integer 0..255|0x1D|K09|

## FleetShip

原记录族：`reserve-ship-slots`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`slot`|integer 0..29|现代身份/派生|K09|
|`uid`|integer 1..4294967295|现代身份/派生|K09|
|`ship_link`|string ['ship', 'dangling']|现代身份/派生|K09|
|`crew`|integer -32768..32767|0x00|K09|
|`durability`|integer 0..255|0x02|K09|
|`max_durability`|integer 0..255|0x03|K09|
|`rudder`|integer 0..255|0x04|K09|
|`sails`|integer 0..255|0x05|K09|
|`cannons`|integer 0..255|0x06|K09|
|`raw_ship_index`|integer 0..255|0x07|K09|
|`ship_uid`|integer -1..4294967295|0x07|K09|
|`cannon_type`|integer 0..7|0x08 mask=0x7|K09|
|`activity`|integer 0..3|0x08 mask=0x30|K09|
|`equipment_condition_8`|boolean |0x08 mask=0x8|K09|
|`equipment_condition_64`|boolean |0x08 mask=0x40|K09|
|`equipment_condition_128`|boolean |0x08 mask=0x80|K09|

## Fleet

原记录族：`fleets`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`slot`|integer 0..69|现代身份/派生|K07|
|`uid`|integer 1..4294967295|现代身份/派生|K07|
|`world_x`|integer -32768..32767|0x00|K07|
|`world_y`|integer -32768..32767|0x02|K07|
|`target_x`|integer -32768..32767|0x04|K07|
|`target_y`|integer -32768..32767|0x06|K07|
|`waypoint_x`|integer -32768..32767|0x08|K07|
|`waypoint_y`|integer -32768..32767|0x0A|K07|
|`step_error`|integer -32768..32767|0x0E|K07|
|`route_slot`|integer 0..7|0x0C mask=0x7|K07|
|`route_filled`|boolean[4] |0x0C mask=0x10|K07|
|`route_reserved_a`|boolean |0x0C mask=0x8|K07|
|`route_view_preserved`|boolean |0x0C mask=0x100|K07|
|`reset_step`|boolean |0x0C mask=0x200|K07|
|`route_reserved_b`|boolean |0x0C mask=0x400|K07|
|`route_reaches_destination`|boolean |0x0C mask=0x800|K07|
|`route_reserved_c`|boolean |0x0C mask=0x1000|K07|
|`exact_target`|boolean |0x0C mask=0x2000|K07|
|`rebuild_route`|boolean |0x0C mask=0x4000|K07|
|`waypoint_active`|boolean |0x0C mask=0x8000|K07|
|`route_nodes`|integer[4] -32768..32767|0x10|K07|
|`fraction_x`|integer 0..255|0x18|K07|
|`fraction_y`|integer 0..255|0x19|K07|
|`heading`|integer 0..255|0x1A|K07|
|`objective`|integer 0..255|0x1B|K10|
|`objective_argument`|integer 0..255|0x1C|K10|
|`item_ids`|integer[4] -1..2147483647；原导入位宽另保留|0x1D|K10|
|`goods_id`|integer -1..2147483647；原导入位宽另保留|0x21|K10|
|`goods_amount`|integer -32768..32767|0x22|K10|
|`money_hundreds`|integer 0..65535|0x24|K10|
|`home_port_id`|integer -1..2147483647；原导入位宽另保留|0x26|K10|
|`port_wait_days`|integer 0..255|0x27|K10|
|`strength`|integer 0..255|0x28|K10|
|`admiral_id`|integer -1..2147483647；原导入位宽另保留|0x2A|K09|
|`status_condition_0`|boolean |0x29 mask=0x1|K10|
|`status_condition_1`|boolean |0x29 mask=0x2|K10|
|`status_condition_2`|boolean |0x29 mask=0x4|K10|
|`status_condition_3`|boolean |0x29 mask=0x8|K10|
|`status_condition_4`|boolean |0x29 mask=0x10|K10|
|`status_condition_5`|boolean |0x29 mask=0x20|K10|
|`status_condition_6`|boolean |0x29 mask=0x40|K10|
|`status_condition_7`|boolean |0x29 mask=0x80|K10|
|`ships`|FleetShip[10] |0x2B|K09|

## UsedShipStock

原记录族：`region-aux`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2|现代身份/派生|K09|
|`ship_type_ids`|integer[5] -1..2147483647；原导入位宽另保留|0x00|K09|
|`port_id`|integer -1..2147483647；原导入位宽另保留|0x05|K09|

## TradeRegionDef

原记录族：`regions`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..12|现代身份/派生|K03|
|`sell_prices`|Array[{goods_id:int,price:int}]；按 goods_id 升序 -32768..32767|0x00|K03|
|`buy_prices`|integer[9] -32768..32767|0x5C|K03|
|`goods_ids`|integer[9] -1..2147483647；原导入位宽另保留|0x6E|K03|
|`commerce_thresholds_tens`|integer[9] 0..255|0x77|K03|

## ShipTypeDef

原记录族：`ship-types`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K03|
|`name_text_id`|string |现代身份/派生|K03|
|`description_text_id`|string |现代身份/派生|K03|
|`industry_requirement_factor`|integer 0..255|0x00|K03|
|`base_durability`|integer 0..255|0x01|K03|
|`base_rudder`|integer 0..255|0x02|K03|
|`base_sails`|integer 0..255|0x03|K03|
|`max_crew_tens`|integer 0..255|0x04|K03|
|`min_crew`|integer 0..255|0x05|K03|
|`capacity`|integer -32768..32767|0x06|K03|
|`cannon_slots`|integer 0..255|0x08|K03|
|`wind_matrix_column`|integer 0..7|0x09|K03|
|`base_price_units`|integer -32768..32767|0x0A|K03|
|`key`|string |现代身份/派生|K03|
|`template_name_text_id`|string |现代身份/派生|K03|
|`template_material`|integer 0..7|现代身份/派生|K03|
|`template_crew_capacity`|integer -32768..32767|现代身份/派生|K03|
|`template_wind_floor_disabled`|boolean |现代身份/派生|K03|
|`template_navigation_condition_8`|boolean |现代身份/派生|K03|
|`template_navigation_condition_32`|boolean |现代身份/派生|K03|
|`template_navigation_condition_64`|boolean |现代身份/派生|K03|
|`template_navigation_condition_128`|boolean |现代身份/派生|K03|

## PlayerState

原记录族：`money-player-identity`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`money`|integer 0..4294967295|0x00|K08|
|`bank_hundreds`|integer -32768..32767|0x04|K08|
|`bank_remainder`|integer 0..255|0x06|K08|
|`hero_id`|integer 0..5|0x07|K13|
|`custom_name`|string |现代身份/派生|K13|

## PartyState

原记录族：`player-party-inventory`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`days_at_sea`|integer 0..255|0x00|K05|
|`water_percent`|integer 0..100|0x01|K09|
|`food_percent`|integer 0..100|0x02|K09|
|`person_ids`|integer[30] -1..2147483647；原导入位宽另保留|0x03|K09|
|`wages_tens`|integer[30] 0..255|0x21|K09|
|`item_ids`|integer[20] -1..2147483647；原导入位宽另保留|0x3F|K08|

## Calendar

原记录族：`prefix`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`year_offset`|integer 0..255|0x06|K05|
|`month`|integer 0..255|0x07|K05|
|`day`|integer 0..255|0x08|K05|
|`tick`|integer 0..255|0x09|K05|

## DailyState

原记录族：`prefix`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`action_condition_1`|boolean |0x0C mask=0x1|K08|
|`action_condition_2`|boolean |0x0C mask=0x2|K08|
|`action_condition_64`|boolean |0x0C mask=0x40|K08|
|`action_condition_128`|boolean |0x0C mask=0x80|K10|

## VoyageControl

原记录族：`prefix`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`wind_speed`|integer 0..7|0x0D mask=0x7|K07|
|`wind_direction`|integer 0..7|0x0D mask=0x38|K07|
|`wind_region`|integer 0..3|0x0D mask=0xC0|K07|
|`current_speed`|integer 0..7|0x0E mask=0x7|K07|
|`current_direction`|integer 0..7|0x0E mask=0x38|K07|
|`current_weather_region`|integer 0..3|0x0E mask=0xC0|K07|
|`anomaly`|integer 0..15|0x0F mask=0xF|K07|
|`rats`|boolean |0x0F mask=0x10|K07|
|`scurvy`|boolean |0x0F mask=0x20|K07|
|`announcement_pending`|boolean |0x0F mask=0x40|K07|
|`announced`|boolean |0x0F mask=0x80|K07|
|`landing_kind`|integer 0..3|0x361 mask=0x18|K07|
|`anchored`|boolean |0x361 mask=0x20|K07|
|`auto_navigation`|boolean |0x361 mask=0x80|K07|
|`balm_days`|integer 0..255|0x402|K07|
|`current_landing_site_id`|integer -1..2147483647；原导入位宽另保留|R6:DOS-CH:LANDING:SITE 中文DS8246的现代持久地点|K07|
|`current_landing_water`|integer -1..1|R6:DOS-CH:LANDING:WATER 中文DSB8DE的现代持久水域（1有水、0沙漠）|K07|

## SessionSettings

原记录族：`prefix`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`text_delay`|integer 0..255|0x01（DS:CA5）；ESC W 计时系数，不是文字速度（MOD-13:EFFECTIVE:R04）|K13|
|`sea_delay`|integer 0..255|0x02|K13|
|`mouse_speed`|integer 0..255|0x04|K13|
|`scroll_range`|integer 0..255|0x05|K13|
|`enabled_option_0`|boolean |0x00 mask=0x1|K13|
|`enabled_option_1`|boolean |0x00 mask=0x2|K13/K11（F4清位）|
|`enabled_option_2`|boolean |0x00 mask=0x4|K13|
|`enabled_option_3`|boolean |0x00 mask=0x8|K13|
|`enabled_option_4`|boolean |0x00 mask=0x10|K13|
|`enabled_option_5`|boolean |0x00 mask=0x20|K13|
|`enabled_option_6`|boolean |0x00 mask=0x40|K13/K11（F4清位）|
|`enabled_option_7`|boolean |0x00 mask=0x80|K13|

## WorldState

原记录族：`prefix`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`saved_sea_x`|integer -1..2159|中文1BAEA 海窗原点 DS1006/1008|K10|
|`saved_sea_y`|integer -1..1079|中文1BAEA 海窗原点 DS1006/1008|K10|
|`supply_price_port_id`|integer -1..32767|中文 DS:C776 补给港沿用的上次普通港（原版不进存档，现代化改为存档）|K13|
|`current_port_id`|integer -1..2147483647；原导入位宽另保留|0x0A|K13|
|`loaded_port_id`|integer -1..2147483647；原导入位宽另保留|0x0B|K13|
|`charted_cells`|boolean[4320] |0x144|K10|
|`charted_nodes`|boolean[622] |0x3A2|K10|
|`total_charted`|integer 0..65535|0x36A|K10|
|`unreported_charted`|integer 0..65535|0x36C|K10|
|`event_x`|integer[10] 0..65535|0x36E|K10|
|`event_y`|integer[10] 0..65535|0x370|K10|
|`event_types`|integer[10] 0..255|0x396|K10|
|`event_cursor`|integer 0..255|0x3A0|K10|

## StoryState

原记录族：`prefix`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`personal_phase`|integer 0..65535|0x30|K11|
|`public_phase`|integer 0..65535|0xBA|K11|
|`personal_flags`|boolean[64] |0x32|K11|
|`public_flags`|boolean[64] |0xBC|K11|
|`personal_values`|integer[64] 0..65535|0x3A|K11|
|`public_values`|integer[64] 0..65535|0xC4|K11|
|`runtime_slots`|可选 Array[{bank,name,kind,value,reference}]|有名实体/字段覆盖；缺省时仅数值槽；同一bank/name唯一。保留键 `system:sea_day_entry`（海上日入口同日去重：seen/year/month/day，缺省 0；读档后在海上补做一次当日检查，中文1B445→204C0，TIME-3）（CONTRACT 10）|K11|

## VoyageLogEntry

原记录族：`voyage-log`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`date_code`|integer 0..65535|0x00 (12×年偏移+月)×31+日，233FF按WORD回绕|K10|
|`kind`|integer 0..65535|0x02 0入港 1出航 2海战 9发现港口 12购买；其他kind显示时只印日期|K10|
|`subject`|integer 0..65535|0x04 kind0/1天数、2对手舰队槽、9港口、12商品|K10|
|`detail`|integer 0..65535|0x06 kind0/1港口、2结果(0胜/1/2)、12单价高WORD；其余写0|K10|
|`price_low`|integer 0..65535|0x08 kind12单价低WORD；其余写0|K10|
|`quantity`|integer 0..65535|0x0A kind12购入量；其余写0|K10|

## PortDef

原记录族：`port-locations`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K03静态定义（无已证运行写入者）|
|`world_x`|integer 0..65535|0x00|K03静态定义（无已证运行写入者）|
|`world_y`|integer 0..65535|0x02|K03静态定义（无已证运行写入者）|
|`key`|string |现代身份/派生|K03静态定义（无已证运行写入者）|
|`map_id`|integer 0..2147483647|现代身份/派生|K03静态定义（无已证运行写入者）|
|`tileset_id`|integer 0..2147483647|现代身份/派生|K03静态定义（无已证运行写入者）|

## PersonDef

原记录族：`persons`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K03静态定义（无已证运行写入者）|
|`key`|string |现代身份/派生|K03静态定义（无已证运行写入者）|

## ItemDef

原记录族：`items`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K03静态定义（无已证运行写入者）|
|`name_text_id`|string |0x00|K03静态定义（无已证运行写入者）|
|`image_selector`|integer 0..255|0x0F|K03静态定义（无已证运行写入者）|
|`price_hundreds`|integer 0..65535|0x10|K03静态定义（无已证运行写入者）|
|`category`|integer 0..15|0x13 mask=0xF|K03静态定义（无已证运行写入者）|
|`key`|string |现代身份/派生|K03静态定义（无已证运行写入者）|
|`permit_nation_id`|integer -1..5|现代身份/派生|K03静态定义（无已证运行写入者）|

## DiscoveryDef

原记录族：`discoveries`。

|字段|类型/表示范围|原记录偏移|写入者|
|---|---|---|---|
|`id`|integer 0..2147483647；原导入位宽另保留|现代身份/派生|K03静态定义（无已证运行写入者）|
|`world_x`|integer 0..65535|0x00|K03静态定义（无已证运行写入者）|
|`world_y`|integer 0..65535|0x02|K03静态定义（无已证运行写入者）|
|`difficulty`|integer 0..255|0x05|K03静态定义（无已证运行写入者）|
|`category`|integer 0..7|0x06 mask=0x7|K03静态定义（无已证运行写入者）|
|`key`|string |现代身份/派生|K03静态定义（无已证运行写入者）|

## 内容包与随机源（#42）

## EndingSequences（#157，只读内容表）

`tables/ending_sequences.json`：routes按原主角ID字符串索引；history与extra_175d均为有序数组。
每项text_id引用文本包；layout为upper/lower/narration；image为END图号或-1（未绑定）；source保留END.EXE调用文件偏移。
只存引用与顺序，不复制原文字。条数按内容遍历，不成为运行时上限。

- `RngSet.ext`：main 算法的独立 uint32 状态，JSON `rng.ext`；新游戏取 main 初值 XOR `0x5A5A5A5A`，不推进 main。
- `SaveMeta.content_packs`：`[{id,version,sha256}]`；保存已启用扩展包，原版由 `data_version` 绑定。
- 新游戏写入上述字段；旧格式缺省时推导 ext，但未使用 ext 前保留旧序列化形状，确保原版状态回归。
- 定义表的 `key` 是只读身份，动态记录继续仅使用 id，避免重复真相。
- `ItemDef.permit_nation_id`：-1 表示非免税证，0..5 表示六国；MOD06 EN29EB7 的原版物品0x23..0x28仅在导入器判断。

## StoryTextContext（事件临时视图，非 GameState 持久字段）

|字段|类型|写入者/生命周期|
|---|---|---|
|`colony_name_text_id`|text_id|K11；绑定殖民地时加载共享临时名称，再次绑定替换同一内容；不是固定实体快照|

原版 binding type18 的名称视图；来源 resource-catalog/dos-v1 fixed177-colony-record、binding-validity-ledger。
type19 通过 `GoodsDef.name_text_id` 的名称引用单元读取；引用单元与解引用后的文本必须区分。
