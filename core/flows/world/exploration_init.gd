# MOD08:DOS:EXPLORE:RULE:init：原版98点随机池，50次不重复清80，再十幅宝图。
# 仅提供K13显式新游戏调用，不在加载旧档或创建Services时重做随机初始化。
class_name ExplorationInit
extends RefCounted


static func run(ctx: FlowContext, world: WorldService) -> bool:
	var sites: Array[DiscoveryState] = []
	sites.resize(98)
	for identifier: int in ctx.data.pool(&"discoveries", &"original"):
		var key: String = ctx.data.key_of(&"discoveries", identifier)
		var suffix: String = key.get_slice(":", 2)
		if not key.begins_with("original:discovery:") or not suffix.is_valid_int():
			world.warn_once(&"world.exploration_init_key_invalid")
			return false
		var ordinal: int = suffix.to_int()
		if ordinal >= 0 and ordinal < 98:
			if sites[ordinal] != null:
				world.warn_once(&"world.exploration_init_duplicate_ordinal")
				return false
			sites[ordinal] = world.discovery(identifier)
	# 原版包完整性；扩展点不插入R98池，不静默缩小随机范围。
	if sites.size() != 98 or sites.has(null) or ctx.services.economy == null:
		world.warn_once(&"world.exploration_init_missing")
		return false
	var maps: Array[int] = []
	for index: int in 10:
		var map_id: int = ctx.data.id_of(StringName("original:item:%d" % (80 + index)))
		if map_id < 0:
			return false
		maps.append(map_id)
	# 不改损坏状态来避免死循环：正常初始98点content<90，异常模板拒绝并诊断。
	for site: DiscoveryState in sites:
		if site.content >= 90:
			world.warn_once(&"world.exploration_init_already_randomized")
			return false
	for site: DiscoveryState in sites:
		site.excluded = true
	var count: int = 0
	while count < 50:
		var site: DiscoveryState = sites[ctx.rng.main.roll(98, &"world.init.discovery")]
		if site.excluded:
			site.excluded = false
			count += 1
	count = 0
	while count < maps.size():
		var site: DiscoveryState = sites[ctx.rng.main.roll(98, &"world.init.treasure")]
		if site.excluded and site.content < 90:
			site.content = 90 + count
			ctx.services.economy.set_treasure_map_site(maps[count], site.id)
			count += 1
	return true
