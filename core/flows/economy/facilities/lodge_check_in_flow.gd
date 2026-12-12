# 中文2DE48：提交休息bit80再退出父菜单；免费无随机，不在子命令推进时间。
# 无取消点；原行2映射OK+leave_facility，后续K13消费休息请求。
class_name LodgeCheckInFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	var world: WorldService = ctx.services.world
	world.request_lodge_rest()
	var result: FlowResult = FlowResult.make()
	result.data["leave_facility"] = true
	return result
