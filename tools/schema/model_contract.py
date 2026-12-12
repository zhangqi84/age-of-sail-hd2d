"""T5a：有名字段的离线映射；原地址仅用于导入，运行时不重建 DOS 布局。

来源：state-catalog/dos-v1..v6、研究缺口补充排查、批次 #28 的预先决定。
schema 表达存储范围；业务计算在各规则领域实现，不能根据初值收窄范围。
"""

from typing import Any


MODELS: dict[str, dict[str, Any]] = {}
ORIGINAL_NONE_BYTE = 0xFF


def model(name: str, family: str, owner: str) -> dict:
    result = {"family": family, "owner": owner, "fields": {}}
    MODELS[name] = result
    return result["fields"]


def integer(
    offset: int | None,
    width: int = 1,
    signed: bool = False,
    *,
    maximum: int | None = None,
    minimum: int | None = None,
    count: int | None = None,
    mask: int | None = None,
    shift: int = 0,
    reference: str | None = None,
    owner: str | None = None,
    none_byte: bool = False,
    sentinel_values: tuple[int, ...] = (),
) -> dict:
    high = (1 << (width * 8 - int(signed))) - 1
    low = -(1 << (width * 8 - 1)) if signed else 0
    result = {
        "type": "integer",
        "minimum": low if minimum is None else minimum,
        "maximum": high if maximum is None else maximum,
        "offset": offset,
        "width": width,
        "signed": signed,
    }
    if count is not None:
        result["count"] = count
    if mask is not None:
        result.update(mask=mask, shift=shift)
        result["maximum"] = min(result["maximum"], mask >> shift)
    if reference:
        result.update(reference=reference, minimum=-1)
        if none_byte:
            result["none_byte"] = True
        if sentinel_values:
            result["sentinel_values"] = list(sentinel_values)
    if owner:
        result["owner"] = owner
    return result


def boolean(offset: int, mask: int, *, owner: str | None = None) -> dict:
    return {"type": "boolean", "offset": offset, "mask": mask, "owner": owner}


def text(offset: int | None = None) -> dict:
    return {"type": "string", "offset": offset, "minLength": 1}


def identity(fields: dict, reusable: bool = False) -> None:
    fields["id" if not reusable else "slot"] = integer(None, 2)
    if reusable:
        fields["uid"] = integer(None, 4, minimum=1)


f = model("Person", "persons", "K09")
identity(f)
f.update(first_name_text_id=text(0), last_name_text_id=text(13), custom_name=text())
# #106预批准：中文35CC8两次AL=6；35935按字符槽计数，2*6+1=13字节。
# 现代Unicode覆盖与input_name统一限制六字符，不能把六当作UTF-8字节上限。
# 空提交不写；旧档缺键保持原Text ID。
for name_part in ("custom_first_name", "custom_last_name"):
    f[name_part] = {
        "type": "string",
        "minLength": 0,
        "maxLength": 6,
        "optional_empty": True,
        "owner": "K09",
        "origin": "中文1B6B7/1B6E0/1B706 两段13字节姓名的现代文本覆盖",
    }

f["portrait_selector"] = integer(26, 2)
for offset, name in enumerate(
    "leadership seamanship knowledge intuition courage swordplay charm luck nav_level battle_level".split(),
    28,
):
    # #86裁定6209957711：中文39D74..39E53掠夺魅力u8下溢是保留玩法。
    # #86裁定6210342008：中文1DEA3/1DEE0追赶等级也是BYTE，不存在100上限。
    f[name] = integer(
        offset, maximum=255 if name in {"charm", "nav_level", "battle_level"} else 100
    )
f.update(nav_exp=integer(38, 2, True), battle_exp=integer(40, 2, True))
f.update(age=integer(42), loyalty=integer(43, maximum=100))
f["fleet_link"] = {
    "type": "string",
    "enum": ["none", "fleet", "reserved_fe", "dangling"],
    "offset": 44,
}
f["raw_fleet_index"] = integer(44)
f["fleet_uid"] = integer(44, reference="fleets", maximum=4294967295)
# #264：中文SNR1 1026/1880写FF、110E/2E14写FE；保留原非港值，不赋退场语义。
f["port_id"] = integer(45, reference="ports", maximum=129, sentinel_values=(0xFE, 0xFF))
f["post"] = {
    "type": "string",
    "offset": 46,
    "enum": [
        "unemployed",
        "admiral",
        "captain",
        "first_mate",
        "accountant",
        "chief_navigator",
        "unassigned",
    ],
}
f["affinity_group"] = integer(47, mask=3)
for bit, name in [
    (4, "rival_gift_eligible"),
    (8, "alternate_speech"),
    (16, "pub_visible"),
    (32, "pursuit_roll_variant"),
    (64, "treat_bonus"),
    (128, "guard_roll_variant"),
]:
    f[name] = boolean(47, bit)
f["skills"] = {
    "type": "string",
    "count": 5,
    "variable_length": True,
    "offset": 48,
    "enum": ["negotiation", "accounting", "gunnery", "cartography", "survey"],
}
f["nation_id"] = integer(49, mask=15, maximum=15)
for bit, name in [
    (16, "national_command_modifier"),
    (32, "fleet_interaction_eligible"),
    (64, "stationary_unemployed"),
    (128, "wage_arrears"),
]:
    f[name] = boolean(49, bit)

f = model("NationState", "countries", "K10")
identity(f)
f.update(
    guild_profit=integer(0, 2),
    target_nation=integer(2),
    strategy_mode=integer(3),
    merchant_port_id=integer(4, reference="ports", maximum=129),
    gold_aid_thousands=integer(5),
    aid_accumulator=integer(6),
    aid_ship_type_id=integer(7, reference="ship_types", maximum=24),
    aid_ship_count=integer(8),
    aggression=integer(9),
    capital_port_id=integer(10, reference="ports", maximum=129),
    relations=integer(11, count=7),
)
# #84 中文国家+19..1F：外交事件港口；FF为空，保留全部byte异常值。
f["event_port_ids"] = integer(25, count=7)
f["relation_modes"] = integer(18, count=7, mask=15)
f["allied"] = {**boolean(18, 32), "count": 7}
f["blockaded"] = {**boolean(18, 16), "count": 7}
# 无废位证明，保留中性布尔；不添加外交行为。
f["relation_condition_64"] = {**boolean(18, 64), "count": 7}
f["relation_condition_128"] = {**boolean(18, 128), "count": 7}

f = model("HeroFame", "protagonist-fame", "K10")
identity(f)
f.update(
    trade=integer(0, 2),
    piracy=integer(2, 2),
    adventure=integer(4, 2),
    relations=integer(6, count=7),
    rank=integer(13),
)

f = model("Notable", "notables", "K10")
identity(f)
f.update(
    name_text_id=text(0),
    category=integer(17),
    portrait_id=integer(18, 2),
    port_id=integer(21, reference="ports", maximum=129),
)
for bit in range(8):
    # TODO(needs-research): 契约标志的完整业务名待 K10 收口，保留独立条件位。
    f[f"contract_condition_{bit}"] = boolean(20, 1 << bit)

f = model("PubNpc", "port-NPCs", "K08")
identity(f)
f.update(
    name_text_id=text(0),
    age=integer(13, owner="K05"),
    port_id=integer(14, reference="ports", maximum=129),
    favor=integer(15, maximum=100),
    investigation_target=integer(16, mask=15, minimum=-1),
    investigation_class=integer(16, mask=240, shift=4, minimum=-1),
    investigation_days=integer(17),
    role=integer(18, mask=1),
    eligible=boolean(18, 8),
    level=integer(18, mask=48, shift=4),
    excluded=boolean(18, 64),
)
# TODO(needs-research): MOD03 dos-v5 fields/units 的 02/04/80 明确要求原样保留，未赋业务含义。
for bit in (2, 4, 128):
    f[f"unresolved_condition_{bit:02x}"] = {**boolean(18, bit), "needs_research": True}

f = model("PortState", "port-economy", "K08")
identity(f)
f.update(
    commerce=integer(0, 2),
    commerce_investment=integer(2, 2),
    industry=integer(4, 2),
    industry_investment=integer(6, 2),
    support=integer(8, count=6),
    market_rates=integer(14, count=10),
    specialty_price=integer(24, 2, True),
    specialty_goods_id=integer(26, reference="goods", maximum=45),
    specialty_threshold_tens=integer(27),
    geography_id=integer(28),
    shop_item_ids=integer(29, count=3, reference="items", maximum=99),
    secret_item_id=integer(32, reference="items", maximum=99),
    trade_region_id=integer(33, reference="trade_regions", maximum=12),
    ship_stock_selector=integer(34),
    order_days=integer(35),
    drink_selector=integer(36),
)

f = model("PortLocation", "port-locations", "K10")
identity(f)
f["custom_name"] = {
    # 原记录+04名称域的可写字符串投影，与name_text_id指向同一名字。
    # 来源SNR1:2AC8/five-string-writer-proof；不是第二个数值字段offset。
    "type": "string",
    "minLength": 0,
    "optional_empty": True,
    "origin": "0x04 名称域可写投影；SNR1:2AC8 / five-string-writer-proof",
}
f.update(
    world_x=integer(0, 2),
    world_y=integer(2, 2),
    name_text_id=text(4),
    nation_id=integer(21, mask=7),
)
for bit, name in [
    (8, "selected"),
    (16, "known"),
    (32, "lookout_excluded"),
    (64, "visited"),
    (128, "colonial_label"),
]:
    f[name] = boolean(21, bit)

f = model("DiscoveryState", "discoveries", "K10")
identity(f)
f.update(
    world_x=integer(0, 2),
    world_y=integer(2, 2),
    content=integer(4),
    difficulty=integer(5),
    category=integer(6, mask=7),
    reported=boolean(6, 16),
    discovered=boolean(6, 32),
    rumor=boolean(6, 64),
    excluded=boolean(6, 128),
)
# TODO(needs-research): MOD03:DOS-CH:FIELD:discoveries:06:BIT:0008，显式保留未知位。
f["unresolved_condition_08"] = {**boolean(6, 8), "needs_research": True}

f = model("ItemState", "items", "K08")
identity(f)
f.update(
    name_text_id=text(0),
    image_selector=integer(15),
    price_hundreds=integer(16, 2),
    rating_or_discovery=integer(18),
    category=integer(19, mask=15),
    equipped=boolean(19, 16, owner="K09"),
)
# TODO(needs-research): MOD03 dos-v5 fields/units 的 20/40/80 不得解释为新物品状态。
for bit in (32, 64, 128):
    f[f"unresolved_condition_{bit:02x}"] = {**boolean(19, bit), "needs_research": True}

f = model("Ship", "ship-instances", "K09")
identity(f, True)
f.update(
    name_text_id=text(0),
    custom_name=text(),
    type_id=integer(
        15, reference="ship_types", maximum=ORIGINAL_NONE_BYTE, none_byte=True
    ),
    material=integer(16, mask=7),
    wind_floor_disabled=boolean(16, 16),
    cannon_capacity=integer(17),
    crew_capacity=integer(18, 2, True),
    cargo_capacity=integer(20, 2, True),
)
# 未核标志保守保留，不给它们添加游戏行为。
for bit in (8, 32, 64, 128):
    f[f"navigation_condition_{bit}"] = boolean(16, bit)

f = model("ShipInventory", "ship-inventory", "K09")
identity(f, True)
f["ship_uid"] = integer(None, 4, reference="ships")
for offset, name in [
    (0, "water"),
    (2, "food"),
    (4, "materials"),
    (6, "ammunition"),
    (10, "load_cache"),
]:
    f[name] = integer(offset, 2, True)
f.update(
    secondary_crew_percent=integer(8, maximum=100, owner="K09"),
    sailing_crew_percent=integer(9, maximum=100, owner="K09"),
    cargo_amounts=integer(12, 2, count=5),
    cargo_goods_ids=integer(22, count=5, reference="goods", maximum=45),
    captain_id=integer(27, reference="persons", maximum=119, owner="K09"),
    delivery_port_id=integer(27, reference="ports", maximum=129, owner="K09"),
    crew_health=integer(28, maximum=100, owner="K09"),
    figurehead=integer(29, owner="K09"),
)

f = model("FleetShip", "reserve-ship-slots", "K09")
identity(f, True)
f["ship_link"] = {"type": "string", "enum": ["ship", "dangling"], "offset": None}
f.update(
    crew=integer(0, 2, True),
    durability=integer(2),
    max_durability=integer(3),
    rudder=integer(4),
    sails=integer(5),
    cannons=integer(6),
    raw_ship_index=integer(7),
    ship_uid=integer(7, reference="ships", maximum=4294967295),
    cannon_type=integer(8, mask=7),
    activity=integer(8, mask=48, shift=4),
)
for bit in (8, 64, 128):
    f[f"equipment_condition_{bit}"] = boolean(8, bit)

f = model("Fleet", "fleets", "K07")
identity(f, True)
for offset, name in [
    (0, "world_x"),
    (2, "world_y"),
    (4, "target_x"),
    (6, "target_y"),
    (8, "waypoint_x"),
    (10, "waypoint_y"),
    (14, "step_error"),
]:
    f[name] = integer(offset, 2, True)
f["route_slot"] = integer(12, 2, mask=7)
f["route_filled"] = {**boolean(12, 16), "count": 4, "bit_array": True, "width": 2}
for bit, name in [
    (8, "route_reserved_a"),
    (256, "route_view_preserved"),
    (512, "reset_step"),
    (1024, "route_reserved_b"),
    (2048, "route_reaches_destination"),
    (4096, "route_reserved_c"),
    (8192, "exact_target"),
    (16384, "rebuild_route"),
    (32768, "waypoint_active"),
]:
    f[name] = {**boolean(12, bit), "width": 2}
f.update(
    route_nodes=integer(16, 2, True, count=4),
    fraction_x=integer(24),
    fraction_y=integer(25),
    heading=integer(26),
    objective=integer(27, owner="K10"),
    objective_argument=integer(28, owner="K10"),
    item_ids=integer(29, count=4, reference="items", maximum=99, owner="K10"),
    goods_id=integer(33, reference="goods", maximum=45, owner="K10"),
    goods_amount=integer(34, 2, True, owner="K10"),
    money_hundreds=integer(36, 2, owner="K10"),
    home_port_id=integer(38, reference="ports", maximum=129, owner="K10"),
    port_wait_days=integer(39, owner="K10"),
    strength=integer(40, owner="K10"),
    admiral_id=integer(
        42, reference="persons", maximum=ORIGINAL_NONE_BYTE, owner="K09", none_byte=True
    ),
)
for bit in range(8):
    f[f"status_condition_{bit}"] = boolean(41, 1 << bit, owner="K10")
f["ships"] = {
    "type": "object",
    "model": "FleetShip",
    "count": 10,
    "offset": 43,
    "stride": 9,
    "variable_length": True,
    "owner": "K09",
}

f = model("UsedShipStock", "region-aux", "K09")
identity(f)
f.update(
    ship_type_ids=integer(0, count=5, reference="ship_types", maximum=24),
    port_id=integer(5, reference="ports", maximum=129),
)

f = model("TradeRegionDef", "regions", "K03")
identity(f)
f.update(
    sell_prices=integer(0, 2, True, count=46),
    buy_prices=integer(92, 2, True, count=9),
    goods_ids=integer(110, count=9, reference="goods", maximum=45),
    commerce_thresholds_tens=integer(119, count=9),
)

f = model("ShipTypeDef", "ship-types", "K03")
identity(f)
f["name_text_id"] = text()
# 中文 MAIN 30E18/310D8：选型后造船厂老板念的船型介绍（DS:B2C0[船型] 给 MESSAGE 号）。
f["description_text_id"] = text()
for offset, name in enumerate(
    "industry_requirement_factor base_durability base_rudder base_sails max_crew_tens min_crew".split()
):
    f[name] = integer(offset)
f.update(
    capacity=integer(6, 2, True),
    cannon_slots=integer(8),
    wind_matrix_column=integer(9, maximum=7),
    base_price_units=integer(10, 2, True),
)

# 单例的片段来源在映射生成器中补上独立基址，不复制原始内存。
f = model("PlayerState", "money-player-identity", "K13")
f.update(
    money=integer(0, 4, owner="K08"),
    bank_hundreds=integer(4, 2, True, owner="K08"),
    bank_remainder=integer(6, owner="K08"),
    hero_id=integer(7, maximum=5),
    custom_name=text(),
)
f = model("PartyState", "player-party-inventory", "K09")
f.update(
    days_at_sea=integer(0, owner="K05"),
    water_percent=integer(1, maximum=100),
    food_percent=integer(2, maximum=100),
    person_ids=integer(3, count=30, reference="persons", maximum=119),
    wages_tens=integer(33, count=30),
    item_ids=integer(63, count=20, reference="items", maximum=99, owner="K08"),
)

COLLECTIONS = {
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
    "used_ship_stock": "UsedShipStock",
}

f = model("Calendar", "prefix", "K05")
# 中文1B37C/1BA1A：CAA→532年、CAB→533月、CAC→534日、CAD→535 tick（RC-079）。
f.update(year_offset=integer(6), month=integer(7), day=integer(8), tick=integer(9))
f = model("DailyState", "prefix", "K08")
for bit in (1, 2, 64, 128):
    # TODO(needs-research): 保留已证读写条件，不臆定具体设施名称。
    f[f"action_condition_{bit}"] = boolean(
        12, bit, owner="K10" if bit == 128 else "K08"
    )
f = model("VoyageControl", "prefix", "K07")
f.update(
    wind_speed=integer(13, mask=7),
    wind_direction=integer(13, mask=56, shift=3),
    wind_region=integer(13, mask=192, shift=6),
    current_speed=integer(14, mask=7),
    current_direction=integer(14, mask=56, shift=3),
    current_weather_region=integer(14, mask=192, shift=6),
    anomaly=integer(15, mask=15),
    rats=boolean(15, 16),
    scurvy=boolean(15, 32),
    announcement_pending=boolean(15, 64),
    announced=boolean(15, 128),
    landing_kind=integer(0x361, mask=24, shift=3),
    anchored=boolean(0x361, 32),
    auto_navigation=boolean(0x361, 128),
    balm_days=integer(0x402),
)
# #308：现代地点独立字段；原DS8246与地点99字节别名仍留原版导入边界。
# 无地点省略以保留旧快照形状；扩展ID不限制为原100地点域，不猜水域。
f["current_landing_site_id"] = {
    "type": "integer",
    "minimum": -1,
    "maximum": 2147483647,
    "default": -1,
    "optional_default": True,
    "owner": "K07",
    "origin": "R6:DOS-CH:LANDING:SITE 中文DS8246的现代持久地点",
    "reference": "discoveries",
}
# NAV-20：原WORD DSB8DE在存档块外，现代档持久化，读档后重开登陆菜单仍按原水域抽泉水。
f["current_landing_water"] = {
    "type": "integer",
    "minimum": -1,
    "maximum": 1,
    "default": -1,
    "optional_default": True,
    "owner": "K07",
    "origin": "R6:DOS-CH:LANDING:WATER 中文DSB8DE的现代持久水域（1有水、0沙漠）",
}
f = model("SessionSettings", "prefix", "K13")
f.update(
    text_delay=integer(1),
    sea_delay=integer(2),
    mouse_speed=integer(4),
    scroll_range=integer(5),
)
f["text_delay"]["origin"] = (
    "0x01（DS:CA5）；ESC W 计时系数，不是文字速度（MOD-13:EFFECTIVE:R04）"
)
for bit in range(8):
    f[f"enabled_option_{bit}"] = boolean(0, 1 << bit)
for bit in (1, 6):
    # #101评审11：中文F4清CA4的02/40位，K11只获准结局清位。
    f[f"enabled_option_{bit}"]["owner"] = "K13/K11（F4清位）"
f = model("WorldState", "prefix", "K10")
# #112批准6219893975：中文1BAEA/DS1006..1008，旧档缺字段保守重建。
for origin_field, origin_max in (("saved_sea_x", 2159), ("saved_sea_y", 1079)):
    f[origin_field] = {
        "type": "integer",
        "minimum": -1,
        "maximum": origin_max,
        "default": -1,
        "optional_default": True,
        "owner": "K10",
        "origin": "中文1BAEA 海窗原点 DS1006/1008",
    }
# RC-151 现代化改动（DEC-MODERNIZE，用户选“存进存档”）：补给港沿用的定价港（原版 DS:C776 不进存档），
# 旧档缺字段为 -1，照旧按读档时所在港定价。
f["supply_price_port_id"] = {
    "type": "integer",
    "minimum": -1,
    "maximum": 32767,
    "default": -1,
    "optional_default": True,
    "owner": "K13",
    "origin": "中文 DS:C776 补给港沿用的上次普通港（原版不进存档，现代化改为存档）",
}
f.update(
    current_port_id=integer(10, reference="ports", maximum=129, owner="K13"),
    loaded_port_id=integer(11, reference="ports", maximum=129, owner="K13"),
    charted_cells={"type": "boolean", "count": 4320, "offset": 0x144, "bitmap": True},
    charted_nodes={"type": "boolean", "count": 622, "offset": 0x3A2, "bitmap": True},
    total_charted=integer(0x36A, 2),
    unreported_charted=integer(0x36C, 2),
    # 研究缺口补充：DS1012..1044 十条坐标日志，保留坐标/类型，不猜业务触发。
    event_x=integer(0x36E, 2, count=10),
    event_y=integer(0x370, 2, count=10),
    event_types=integer(0x396, count=10),
    event_cursor=integer(0x3A0),
)
f["event_x"]["stride"] = 4
f["event_y"]["stride"] = 4
f = model("StoryState", "prefix", "K11")
f.update(
    personal_phase=integer(0x30, 2),
    public_phase=integer(0xBA, 2),
    personal_flags={"type": "boolean", "count": 64, "offset": 0x32, "bitmap": True},
    public_flags={"type": "boolean", "count": 64, "offset": 0xBC, "bitmap": True},
    personal_values=integer(0x3A, 2, count=64),
    public_values=integer(0xC4, 2, count=64),
)
# TODO(needs-research): K11 接入前仅装载模板数字槽，不解释/执行原版字节码或地址。
# #321 中文1C4B8分配句柄DS:C8E（768字节，不在DS块内）；1BB90新游戏全填FF，
# 1BE4C/1C0B1随存档主体读写0x300字节。48条×16字节，日期WORD为FFFF即结束；
# 23485追加：首个FFFF槽，满48条先整体左移一条再写末槽。现代只存有效条目
# （先后顺序），空列表即全FF初值。+12..+15从不写入（恒为FF），不建模。
# 各字段含义随kind不同（docs/research/voyage-log.md）。
f = model("VoyageLogEntry", "voyage-log", "K10")
f.update(
    date_code=integer(0, 2),
    kind=integer(2, 2),
    subject=integer(4, 2),
    detail=integer(6, 2),
    price_low=integer(8, 2),
    quantity=integer(10, 2),
)
f["date_code"]["origin"] = "0x00 (12×年偏移+月)×31+日，233FF按WORD回绕"
f["kind"]["origin"] = "0x02 0入港 1出航 2海战 9发现港口 12购买；其他kind显示时只印日期"
f["subject"]["origin"] = "0x04 kind0/1天数、2对手舰队槽、9港口、12商品"
f["detail"]["origin"] = "0x06 kind0/1港口、2结果(0胜/1/2)、12单价高WORD；其余写0"
f["price_low"]["origin"] = "0x08 kind12单价低WORD；其余写0"
f["quantity"]["origin"] = "0x0A kind12购入量；其余写0"

SINGLETONS = {
    "player": "PlayerState",
    "party": "PartyState",
    "calendar": "Calendar",
    "daily": "DailyState",
    "voyage": "VoyageControl",
    "settings": "SessionSettings",
    "world": "WorldState",
    "story": "StoryState",
}

# 固定实体数来自 dos-v1/state/schemas.json；槽位与 uid 是不同概念。
LAYOUTS = {
    "countries": (0x117A, 7, 32),
    "discoveries": (0x7F8C, 100, 7),
    "fleets": (0x2E76, 70, 133),
    "items": (0x8248, 100, 20),
    "money-player-identity": (0x12AE, 1, 8),
    "notables": (0x2A26, 20, 22),
    "persons": (0x12B6, 120, 50),
    "player-party-inventory": (0x2E18, 1, 94),
    "port-NPCs": (0x2BDE, 30, 19),
    "port-economy": (0x6A80, 100, 37),
    "port-locations": (0x5F54, 130, 22),
    "protagonist-fame": (0x125A, 6, 14),
    "region-aux": (0x7F74, 3, 8),
    "regions": (0x78F4, 13, 128),
    "reserve-ship-slots": (0x5784, 30, 9),
    "ship-instances": (0x5892, 65, 22),
    "ship-inventory": (0x52D4, 40, 30),
    "ship-types": (0x5E28, 25, 12),
    "prefix": (0xCA4, 1, 0x4D6),
    # #321：独立句柄区，不在DS块内，base记0仅占位；容量48、条长16。
    "voyage-log": (0, 48, 16),
}
# #321：GameState.voyage_log，不进COLLECTIONS（无原DS记录、无id/uid、导入器另行置空）。
VOYAGE_LOG = ("voyage_log", "VoyageLogEntry", 48)
# 本批（库存槽残留健康度）：GameState.inventory_slot_health[n] 是逻辑库存槽 n 在没有有效库存时
# 原记录 +1C（ShipInventory.crew_health）的残留值。中文 2FD9:AF82 建船不初始化 +1C，复用槽沿用旧值；
# 槽数取模板 ShipInventory 记录族容量（LAYOUTS），不写死（R9）。
INVENTORY_SLOT_HEALTH = ("inventory_slot_health", "ShipInventory", "crew_health")
UID_BASES = {
    "fleets": 1000,
    "ships": 2000,
    "inventories": 3000,
    "fleet_ships": 4000,
    "reserve_ships": 5000,
}

for description in MODELS.values():
    if "custom_name" in description["fields"]:
        description["fields"]["custom_name"]["minLength"] = 0

# 固定实体 ID 与可复用槽容量独立于整数存储位宽。
for description in MODELS.values():
    fields = description["fields"]
    capacity = LAYOUTS[description["family"]][1]
    for identity_key in ("id", "slot"):
        if identity_key in fields:
            fields[identity_key]["maximum"] = capacity - 1

COLLECTION_LIMITS = {
    key: (
        0 if "uid" in MODELS[name]["fields"] else LAYOUTS[MODELS[name]["family"]][1],
        LAYOUTS[MODELS[name]["family"]][1],
    )
    for key, name in COLLECTIONS.items()
}

# 定义表仅含不随存档变化的属性；运行状态只由 initial_state/存档承载。
STATIC_MODELS = {
    "ports": ("PortDef", "PortLocation"),
    "persons": ("PersonDef", "Person"),
    "items": ("ItemDef", "ItemState"),
    "discoveries": ("DiscoveryDef", "DiscoveryState"),
    "ship_types": ("ShipTypeDef", "ShipTypeDef"),
    "trade_regions": ("TradeRegionDef", "TradeRegionDef"),
}
STATIC_FIELDS = {
    "ports": ("id", "world_x", "world_y", "name_text_id"),
    "persons": ("id", "first_name_text_id", "last_name_text_id", "portrait_selector"),
    "items": (
        "id",
        "name_text_id",
        "image_selector",
        "price_hundreds",
        "rating_or_discovery",
        "category",
    ),
    "discoveries": ("id", "world_x", "world_y", "content", "difficulty", "category"),
    "ship_types": tuple(MODELS["ShipTypeDef"]["fields"]),
    "trade_regions": tuple(MODELS["TradeRegionDef"]["fields"]),
}

# #30：以 writer 为准拆分静态和动态。身份 id 是关联键，不是重复业务值。
# persons:00/0D/1A：dos-v3/fields/rules.json generic-sailor，通用水手改名/头像。
# port-locations:04：dos-v2/lifecycle/five-string-writer-proof.json，SNR1 2AC8 写港74名称。
# discoveries:04 / items:12：dos-v1/lifecycle/shared-initialization-loops.json 第三循环。
STATIC_FIELDS["ports"] = ("id", "world_x", "world_y")
STATIC_FIELDS["persons"] = ("id",)
STATIC_FIELDS["items"] = (
    "id",
    "name_text_id",
    "image_selector",
    "price_hundreds",
    "category",
)
STATIC_FIELDS["discoveries"] = ("id", "world_x", "world_y", "difficulty", "category")
for table, (definition, source) in list(STATIC_MODELS.items()):
    if definition == source:
        continue
    original_model = MODELS[source]
    MODELS[definition] = {
        "family": original_model["family"],
        "owner": "K03静态定义（无已证运行写入者）",
        "fields": {key: original_model["fields"][key] for key in STATIC_FIELDS[table]},
    }
    original_model["fields"] = {
        key: field
        for key, field in original_model["fields"].items()
        if key == "id" or key not in STATIC_FIELDS[table]
    }
    STATIC_MODELS[table] = (definition, definition)

# #42：离线身份键只属于定义；原始数值位宽和动态初态保持不变。
for table in ("persons", "items", "ports", "ship_types", "discoveries"):
    definition = STATIC_MODELS[table][0]
    MODELS[definition]["fields"]["key"] = {"type": "string", "minLength": 1}
    STATIC_FIELDS[table] = (*STATIC_FIELDS[table], "key")
MODELS["ItemDef"]["fields"]["permit_nation_id"] = {
    "type": "integer",
    "minimum": -1,
    "maximum": 5,
    "reference": "nations",
}
STATIC_FIELDS["items"] = (*STATIC_FIELDS["items"], "permit_nation_id")

# #49：资源选择必须显式，扩展港口不能用ID范围推断原版回退。
for name in ("map_id", "tileset_id"):
    MODELS["PortDef"]["fields"][name] = {
        "type": "integer",
        "minimum": 0,
        "maximum": 2147483647,
    }
STATIC_FIELDS["ports"] = (*STATIC_FIELDS["ports"], "map_id", "tileset_id")

# MOD07 B01/B02：原实例40..64的创建模板静态化，扩展船型走相同显式字段。
SHIP_TEMPLATE_FIELDS = (
    "name_text_id",
    "material",
    "crew_capacity",
    "wind_floor_disabled",
    "navigation_condition_8",
    "navigation_condition_32",
    "navigation_condition_64",
    "navigation_condition_128",
)
for name in SHIP_TEMPLATE_FIELDS:
    source = MODELS["Ship"]["fields"][name]
    MODELS["ShipTypeDef"]["fields"]["template_" + name] = {
        key: value
        for key, value in source.items()
        if key in ("type", "minimum", "maximum", "minLength")
    }
STATIC_FIELDS["ship_types"] += tuple(
    "template_" + name for name in SHIP_TEMPLATE_FIELDS
)

# #121：现代姓名按Unicode格计；原二进制字节布局保持在导入证据里。
for model_name, field_name, cells in [
    ("Person", "custom_first_name", 6),
    ("Person", "custom_last_name", 6),
    ("Ship", "custom_name", 7),
    ("PortLocation", "custom_name", 8),
]:
    MODELS[model_name]["fields"][field_name].update(
        maxLength=cells, pattern=r"^[^\x00-\x1f\x7f-\x9f]*(?![\s\S])"
    )
