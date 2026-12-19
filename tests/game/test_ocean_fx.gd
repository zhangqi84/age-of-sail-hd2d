# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT（#1919 航行生态、海战船损与风暴飞沫）
# #1919 海上模型与材质只读，演出不占用游戏随机序列。
extends GutTest

const Shoal = preload("res://game/views/hd2d/sea/ocean/shoal.gd")
const Spray = preload("res://game/views/hd2d/sea/ocean/spray.gd")
const Rig = preload("res://game/views/hd2d/battle/battle_rig_damage.gd")
const WEAR_SHADER: Shader = preload("res://game/views/hd2d/battle/battle_ship_wear.gdshader")


func test_all_encounters_keep_the_original_painting() -> void:
	var overlay := SeaOverlay.new()
	overlay.resolver = ArtResolver.new()
	add_child_autofree(overlay)
	for k: int in SeaEventFlow.PICTURE_KEYS.size():
		var id := SeaEventFlow.picture_id(k)
		var msg := GameEvent.new()
		msg.type = &"world.sea_event"
		msg.data = {"kind": k, "picture_id": id}
		overlay.on_event(msg)
		assert_not_null(overlay.picture.texture, id)
		assert_same(overlay.picture.texture, overlay.resolver.resolve(id, &"shared"))
		assert_eq(overlay.picture.get_child_count(), 0)
		overlay.clear_picture()
		assert_null(overlay.picture.texture)


func test_habitat_and_limits() -> void:
	assert_eq(Shoal.choose(1.0, 0.1, 4), &"gull")
	assert_eq(Shoal.choose(6, 0.7, 2), &"whale")
	assert_eq(Shoal.choose(6, 0.22, 1), &"fish")
	assert_eq(Shoal.choose(6, 0.22, 2), &"dolphin")
	var pod := Shoal.new()
	add_child_autofree(pod)
	var water := Hd2dSeaSurface.new()
	add_child_autofree(water)
	water.set_weather(&"clear", 1, 3)
	for key: StringName in [&"gull", &"dolphin", &"fish", &"whale"]:
		pod.begin(key, Vector2.ZERO, Vector2.RIGHT, 2)
		pod.advance(0.15, Vector2.ZERO, Vector2.RIGHT, water, 0)
		assert_eq(pod.species, key)
		assert_lte(pod.members.size(), 6)
		assert_gt(pod.members.size(), 0)
		pod.advance(Shoal.DURATION, Vector2.ZERO, Vector2.RIGHT, water, 0)
		assert_true(pod.members.is_empty())
	water.set_tier(0)
	for i: int in 32:
		pod.advance(0.05, Vector2(i, 0), Vector2.RIGHT, water, 0)
	assert_true(pod.members.is_empty())


func test_gale_replaces_animals_and_clears_when_over() -> void:
	var spray := Spray.new()
	var pod := Shoal.new()
	var water := Hd2dSeaSurface.new()
	add_child_autofree(water)
	add_child_autofree(spray)
	add_child_autofree(pod)
	water.set_weather(&"clear", 0, 1)
	spray.step(water, Vector2.ZERO)
	assert_null(spray.mesh)
	pod.begin(&"gull", Vector2.ZERO, Vector2.RIGHT, 2)
	water.set_weather(&"storm", 3, 7)
	pod.advance(0.1, Vector2.ZERO, Vector2.RIGHT, water, 0)
	assert_eq(pod.species, &"")
	spray.step(water, Vector2.ZERO)
	assert_true(spray.visible)
	assert_eq(spray.mesh.get_surface_count(), 1)
	water.set_tier(0)
	spray.step(water, Vector2.ZERO)
	assert_false(spray.visible)
	water.set_tier(2)
	water.set_weather(&"clear", 0, 1)
	spray.step(water, Vector2.ZERO)
	assert_false(spray.visible)


func test_battle_damage_is_per_instance_and_reversible() -> void:
	var rig := Rig.new()
	for name_tag: String in ["canvas", "linen", "spar", "flag", "rope", "hull_side"]:
		var part := MeshInstance3D.new()
		add_child_autofree(part)
		var box := BoxMesh.new()
		var base := StandardMaterial3D.new()
		base.resource_name = name_tag
		box.material = base
		part.mesh = box
		rig.apply(part, 0.89, 12)
		var torn := part.get_active_material(0)
		assert_true(torn is ShaderMaterial, name_tag)
		assert_same(part.mesh.surface_get_material(0), base)
		rig.apply(part, 0.92, 12)
		assert_same(part.get_active_material(0), torn)
		rig.apply(part, 0, 12)
		assert_same(part.get_active_material(0), base)


func test_flying_fish_share_a_mesh_and_jump_in_staggered_groups() -> void:
	var pod := Shoal.new()
	var water := Hd2dSeaSurface.new()
	add_child_autofree(pod)
	add_child_autofree(water)
	pod.begin(&"fish", Vector2.ZERO, Vector2.RIGHT, Hd2dSeaQuality.HIGH)
	var mesh := pod.members[0].mesh as ArrayMesh
	assert_eq(mesh.get_surface_count(), 1)
	assert_lte(mesh.surface_get_array_index_len(0), 1800 * 3)
	assert_eq(pod.members.size(), 5)
	var closest := INF
	var peak := 0
	for frame: int in 63:
		pod.advance(.1, Vector2.ZERO, Vector2.RIGHT, water, 0)
		var swimming: Array[Vector3] = []
		for fish: MeshInstance3D in pod.members:
			if not fish.visible:
				continue
			for pos: Vector3 in swimming:
				closest = minf(closest, absf(pos.x - fish.position.x))
			swimming.append(fish.position)
		peak = maxi(peak, swimming.size())
		if frame == 1:
			assert_eq(swimming.size(), 1)
	assert_eq(peak, 5)
	assert_gt(closest, .88)
	for fish: MeshInstance3D in pod.members:
		assert_same(fish.mesh, mesh)
	pod.begin(&"fish", Vector2.ZERO, Vector2.UP, 1)
	assert_eq(pod.members.size(), 3)
	assert_same(pod.members[0].mesh, mesh)


## 只改变旗舰的运动。同一时刻的鱼群和鸥群应保持相同的海图坐标和姿态。
func test_fish_and_gulls_keep_their_route_when_ship_moves_or_turns() -> void:
	var water := Hd2dSeaSurface.new()
	var still := Shoal.new()
	var moving := Shoal.new()
	add_child_autofree(water)
	add_child_autofree(still)
	add_child_autofree(moving)
	water.set_weather(&"clear", 0, 4)
	var start := Vector2(116.5, 360.5)
	for kind: StringName in [&"fish", &"gull"]:
		for group: Shoal in [still, moving]:
			group.begin(kind, start, Vector2.RIGHT, Hd2dSeaQuality.HIGH)
		var ship := start
		var first: Vector3
		var visible_frames := 0
		for frame: int in 185:
			var dir := (
				Vector2.RIGHT if frame < 30 else (Vector2.DOWN if frame < 75 else Vector2.LEFT)
			)
			ship += dir * .055
			still.advance(1. / 30., start, Vector2.RIGHT, water, 0.)
			moving.advance(1. / 30., ship, dir, water, 0.)
			for i: int in still.members.size():
				var member := still.members[i]
				if not member.transform.is_equal_approx(moving.members[i].transform):
					fail_test("%s 跟船移动或转向，帧 %d，成员 %d" % [kind, frame, i])
					return
				if i == 0 and member.visible and moving.members[i].visible:
					visible_frames += 1
			if frame == 0:
				first = still.members[0].position
			if frame == 90:
				var step := still.members[0].position - first
				assert_gt(Vector2(step.x, step.z).length(), 4., "旗舰停船时仍须自行移动")
		assert_gt(visible_frames, 60)


## 同一起点的两群，旗舰分别停船、掉头并驶离。比较海图坐标和姿态，不比较屏幕坐标。
func test_dolphins_follow_their_own_track_when_the_ship_turns() -> void:
	var a := Shoal.new()
	var b := Shoal.new()
	var water := Hd2dSeaSurface.new()
	add_child_autofree(a)
	add_child_autofree(b)
	add_child_autofree(water)
	water.set_weather(&"clear", 0, 4)
	var start := Vector2(116.5, 360.5)
	for pod: Shoal in [a, b]:
		pod.begin(&"dolphin", start, Vector2.RIGHT, Hd2dSeaQuality.HIGH)
	var first: Vector3
	var last: Vector3
	var previous_height: float = -1.
	var jumps: int = 0
	var dives: int = 0
	for frame: int in 185:
		var t: float = frame / 30.
		var heading := Vector2.RIGHT if t < 1. else Vector2.LEFT
		var ship := start + Vector2.RIGHT * (t if t < 1. else 2. - t)
		a.advance(1. / 30., start, Vector2.RIGHT, water, 0.)
		b.advance(1. / 30., ship, heading, water, 0.)
		for i: int in a.members.size():
			if not a.members[i].transform.is_equal_approx(b.members[i].transform):
				fail_test("转向后海豚跟船移动，帧 %d，成员 %d" % [frame, i])
				return
		var leader := a.members[0]
		var p := leader.position
		if frame == 0:
			first = p
		else:
			var step := p - last
			if step.dot(leader.basis.x.normalized()) < .04 or step.length() > .14:
				fail_test("海豚停滞、倒游或突跳，帧 %d，位移 %s" % [frame, step])
				return
		var level := p.y - water.swell.at(Vector2(p.x, p.z)).z - water.swell.amp_sum
		if level > .2 and previous_height <= .2:
			jumps += 1
		if level < -.3 and previous_height >= -.3:
			dives += 1
		previous_height = level
		last = p
	assert_gt(absf(last.z - first.z), 8., "横穿航线，停船时仍游出多倍体长")
	assert_gte(jumps, 2)
	assert_gte(dives, 2)


func test_dolphin_splash_expands_at_contact_and_expires() -> void:
	var pod := Shoal.new()
	var water := Hd2dSeaSurface.new()
	add_child_autofree(pod)
	add_child_autofree(water)
	water.set_weather(&"clear", 3, 2)
	pod.begin(&"dolphin", Vector2.ZERO, Vector2.RIGHT, Hd2dSeaQuality.MEDIUM)
	assert_eq(pod.members.size(), 2)
	var leader := pod.members[0]
	var ring := leader.get_child(0) as MeshInstance3D
	pod.advance(.1, Vector2.ZERO, Vector2.RIGHT, water, 0.)
	assert_false(ring.visible)
	pod.advance(1.1, Vector2.ZERO, Vector2.LEFT, water, 0.)
	assert_true(ring.is_visible_in_tree())
	var at := ring.global_position
	var radius := ring.global_basis.x.length()
	var from := leader.position
	pod.advance(.35, Vector2.UP * .5, Vector2.UP, water, 0.)
	assert_almost_eq(ring.global_position, at, Vector3.ONE * .001)
	assert_almost_eq(ring.global_basis.y, Vector3.UP, Vector3.ONE * .001)
	assert_gt(ring.global_basis.x.length(), radius)
	assert_gt(leader.position.distance_to(from), .6)
	pod.advance(.3, Vector2.UP * .5, Vector2.UP, water, 0.)
	assert_false(ring.visible)
	pod.advance(.01, Vector2(30., 100.), Vector2.UP, water, 0.)
	assert_true(pod.members.is_empty())
	assert_false(ring.is_visible_in_tree())


func test_whale_keeps_course_breathes_and_dives() -> void:
	var pod := Shoal.new()
	var water := Hd2dSeaSurface.new()
	add_child_autofree(pod)
	add_child_autofree(water)
	pod.begin(&"whale", Vector2.ZERO, Vector2.RIGHT, Hd2dSeaQuality.HIGH)
	var whale := pod.members[0]
	var mesh := whale.mesh as ArrayMesh
	assert_eq(mesh.get_surface_count(), 1)
	assert_lte(mesh.surface_get_array_index_len(0), 4000 * 3)
	var jet := whale.get_child(0) as MeshInstance3D
	var foam := whale.get_child(1) as MeshInstance3D
	pod.advance(.7, Vector2.ZERO, Vector2.RIGHT, water, 0)
	var start := whale.position
	assert_false(jet.visible)
	pod.advance(1.4, Vector2.ZERO, Vector2.LEFT, water, 0)
	assert_true(jet.is_visible_in_tree())
	assert_true(foam.is_visible_in_tree())
	assert_gt(whale.position.x, start.x)
	assert_gt(whale.position.z, 0.0)
	assert_almost_eq(foam.global_basis.y, Vector3.UP, Vector3.ONE * .001)
	pod.advance(3.3, Vector2.ZERO, Vector2.LEFT, water, 0)
	assert_false(jet.visible)
	assert_lt(whale.position.y, start.y)
	pod.advance(.01, Vector2.ZERO, Vector2.LEFT, water, .9)
	assert_false(whale.visible)
	assert_true(pod.members.is_empty())


func test_battle_damage_folds_wear_without_next_pass_and_survives_rescorch() -> void:
	var rig := Rig.new()
	var part := MeshInstance3D.new()
	add_child_autofree(part)
	var box := BoxMesh.new()
	var base := StandardMaterial3D.new()
	base.resource_name = "hull_side"
	base.albedo_color = Color(0.9, 0.2, 0.2)
	box.material = base
	part.mesh = box
	var wear := ShaderMaterial.new()
	wear.shader = WEAR_SHADER
	wear.set_shader_parameter("seed", 1.0)
	for amount: float in [0.25, 0.5, 0.85, 0.0, 0.9]:
		wear.set_shader_parameter("wear", amount)
		BattleUnitLayer._scorch_hull(part, wear)
		rig.apply(part, amount, 1)
		var active := part.get_active_material(0)
		assert_same(part.mesh.surface_get_material(0), base)
		assert_null(base.next_pass)
		if amount > 0.38:
			var sm := active as ShaderMaterial
			assert_not_null(sm)
			assert_null(sm.next_pass, "裁切破损材质折叠焦黑后不得保留 next_pass")
			assert_true(BattleUnitLayer.is_scorched(sm, wear))
			var damage_val: float = sm.get_shader_parameter("damage")
			var wear_val: float = sm.get_shader_parameter("wear")
			assert_almost_eq(damage_val, amount, 0.001)
			assert_almost_eq(wear_val, amount, 0.001)
		else:
			assert_true(active is StandardMaterial3D)
			assert_same(active.next_pass, wear)


func test_stage_prepare_pair_guards_detached_and_tree_exiting() -> void:
	var art := ArtResolver.new()
	var detached := Hd2dStage.new()
	detached.art = art
	Hd2dSeaDaylight.prepare_luts(detached)
	assert_true(detached._pending_pairs.is_empty(), "未入树舞台不应提交后台任务")
	detached.free()

	var stage := Hd2dStage.new()
	stage.art = art
	var saw_exit: Array[bool] = [false]
	stage.tree_exiting.connect(
		func() -> void:
			saw_exit[0] = true
			Hd2dSeaDaylight.prepare_luts(stage)
	)
	add_child(stage)
	remove_child(stage)
	assert_true(saw_exit[0])
	assert_true(stage._pending_pairs.is_empty(), "离树及 tree_exiting 回调后不得残留未回收任务")
	assert_true(stage._lut_blends.is_empty(), "tree_exiting 回调期间不应提交新任务")
	# 再次入树应恢复接收，退出时回收干净。
	add_child(stage)
	Hd2dSeaDaylight.prepare_luts(stage)
	assert_gt(stage._pending_pairs.size(), 0)
	remove_child(stage)
	assert_true(stage._pending_pairs.is_empty())
	assert_gt(stage._lut_blends.size(), 0)
	stage.free()


func test_spray_refreshes_on_swell_change_and_shoal_handles_zero_dir() -> void:
	var spray := Spray.new()
	var water := Hd2dSeaSurface.new()
	add_child_autofree(water)
	add_child_autofree(spray)
	water.set_weather(&"storm", 2, 7)
	spray.step(water, Vector2.ZERO)
	var before_rest: float = spray.material.get_shader_parameter("rest")
	water.swell.configure(Hd2dSeaSwell.STORM, water.wind_dir, 0.5, 0.37)
	spray.step(water, Vector2.ZERO)
	var after_rest: float = spray.material.get_shader_parameter("rest")
	assert_almost_eq(after_rest, water.swell.amp_sum, 0.001)
	assert_lt(after_rest, before_rest * 0.7)

	var pod := Shoal.new()
	add_child_autofree(pod)
	water.set_weather(&"clear", 0, 2)
	pod.begin(&"dolphin", Vector2.ZERO, Vector2.ZERO, Hd2dSeaQuality.HIGH)
	pod.advance(0.2, Vector2.ZERO, Vector2.ZERO, water, 0.0)
	assert_true(pod.members[0].position.is_finite())
	assert_true(pod.members[0].visible)


func test_shoal_prepare_models_covers_all_species_spray_and_exits_cleanly() -> void:
	var pod := Shoal.new()
	var spray := Spray.new()
	add_child_autofree(pod)
	add_child_autofree(spray)
	spray.ensure_mesh()
	assert_not_null(spray.mesh)
	pod.prepare_models(Vector2(10.0, 20.0), spray.mesh, spray.material)
	for key: StringName in [&"whale", &"fish", &"dolphin", &"gull", &"wing", &"spray"]:
		assert_true(pod._models.has(key), "预热必须预先建好全部生态网格：" + String(key))
	assert_not_null(pod._foam, "预热必须建好水花圈网格")
	var is_headless: bool = DisplayServer.get_name() == "headless"
	if is_headless:
		assert_true(pod.is_warmed(true))
	else:
		assert_not_null(pod._warm_batch)
		for _i: int in 4:
			await get_tree().process_frame
		assert_true(pod.is_warmed(true), "窗口模式下可见两帧后应完成预热")
		assert_null(pod._warm_batch)
		assert_false(RenderingServer.frame_post_draw.is_connected(pod._on_warm_post_draw))

	var batch: Node3D = pod._build_warm_batch(Vector2(10.0, 20.0), spray.mesh, spray.material)
	var opaque_dolphin := false
	var fade_dolphin := false
	var has_spray := false
	var has_breath := false
	var has_foam := false
	for child: Node in batch.get_children():
		var item := child as MeshInstance3D
		assert_not_null(item)
		assert_gte(item.extra_cull_margin, 1000.0, "预热网格不得被视锥裁剪跳过管线编译")
		assert_eq(item.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if item.mesh == pod._models[&"dolphin"]:
			if is_zero_approx(item.transparency):
				opaque_dolphin = true
			elif item.transparency > 0.1:
				fade_dolphin = true
		elif item.mesh == pod._models[&"spray"]:
			has_breath = true
		elif item.mesh == pod._foam:
			has_foam = true
		elif item.mesh == spray.mesh:
			var sm := item.material_override as ShaderMaterial
			assert_not_null(sm)
			assert_same(sm.shader, spray.material.shader)
			var warm_strength: float = sm.get_shader_parameter("strength")
			assert_almost_eq(warm_strength, 0.0, 0.0001, "预热风暴飞沫强度应为 0 以免闪烁")
			has_spray = true
	assert_true(opaque_dolphin, "预热必须覆盖海豚不透明管线")
	assert_true(fade_dolphin, "预热必须覆盖海豚淡入淡出半托管线（RCW-0272）")
	assert_true(has_breath)
	assert_true(has_foam)
	assert_true(has_spray, "预热必须覆盖风暴飞沫着色器")
	batch.free()

	# 视口 disable_3d=true 时不得误判可绘制或消耗预热。
	var vp := get_viewport()
	var prev_disable: bool = vp.disable_3d
	vp.disable_3d = true
	assert_false(Shoal.can_render_3d(pod))
	var blocked := Shoal.new()
	add_child(blocked)
	if not is_headless:
		blocked.prepare_models(Vector2.ZERO, spray.mesh, spray.material)
		assert_null(blocked._warm_batch, "disable_3d=true 时不应建预热批次")
		assert_false(blocked.is_warmed(false), "disable_3d=true 时不应消耗预热状态")
	remove_child(blocked)
	blocked.free()
	vp.disable_3d = prev_disable

	# 未完成两帧绘制即离树：必须断连释放且不标记已完成，确保下次可重新预热。
	var live := Shoal.new()
	add_child(live)
	if is_headless:
		live.prepare_models(Vector2.ZERO, spray.mesh, spray.material)
		live._warmed = false
		live._warm_spray = false
		live._warm_batch = live._build_warm_batch(Vector2.ZERO, spray.mesh, spray.material)
		live.add_child(live._warm_batch)
		live._warm_in_flight_spray = true
		live._warm_frames = 2
		RenderingServer.frame_post_draw.connect(live._on_warm_post_draw)
	else:
		live.prepare_models(Vector2.ZERO, spray.mesh, spray.material)
		assert_not_null(live._warm_batch)
		assert_true(RenderingServer.frame_post_draw.is_connected(live._on_warm_post_draw))
	remove_child(live)
	assert_false(RenderingServer.frame_post_draw.is_connected(live._on_warm_post_draw))
	assert_null(live._warm_batch)
	assert_false(live.is_warmed(false), "未完成可见绘制即离树应允许下次重新预热")
	live.free()


func test_battle_rig_damage_prime_covers_cut_and_wear_shaders() -> void:
	var holder: Node3D = Rig._make_prime_holder(Vector3(3.0, 0.0, 4.0))
	assert_eq(holder.get_child_count(), 2)
	var saw_cut := false
	var saw_wear := false
	for child: Node in holder.get_children():
		var item := child as MeshInstance3D
		assert_not_null(item)
		assert_gte(item.extra_cull_margin, 1000.0)
		assert_eq(item.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		var mat := item.get_active_material(0)
		if Rig.is_damage_material(mat):
			assert_true(Rig.has_folded_wear(mat), "裁切预热材质应启用首遍折叠焦黑")
			saw_cut = true
		elif mat is StandardMaterial3D and mat.next_pass is ShaderMaterial:
			var np := mat.next_pass as ShaderMaterial
			assert_same(np.shader, WEAR_SHADER)
			saw_wear = true
	assert_true(saw_cut, "预热必须覆盖 battle_rig_damage.gdshader")
	assert_true(saw_wear, "预热必须覆盖 battle_ship_wear.gdshader")
	holder.free()

	# 隐藏/停更的子视口不得启动或误耗海战船损预热。
	var host := SubViewportContainer.new()
	host.size = Vector2(256, 256)
	var svp := SubViewport.new()
	svp.size = Vector2i(256, 256)
	svp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	svp.disable_3d = true
	host.add_child(svp)
	var parent := Node3D.new()
	svp.add_child(parent)
	add_child_autofree(host)
	assert_false(Rig.can_render_3d(parent))
	var done_flag: Array[bool] = [false]
	var mark_done := func() -> void: done_flag[0] = true
	if DisplayServer.get_name() == "headless":
		assert_null(Rig.prime(parent, Vector3.ZERO, mark_done))
		assert_true(done_flag[0], "无头模式下预热应直接回调完成且不留节点")
		assert_eq(parent.get_child_count(), 0)
	else:
		assert_null(Rig.prime(parent, Vector3.ZERO, mark_done), "停更子视口不应启动预热")
		assert_false(done_flag[0], "停更子视口不得误消费完成标志")
		assert_eq(parent.get_child_count(), 0)
		svp.disable_3d = false
		svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		assert_true(Rig.can_render_3d(parent))
		var primer: Node3D = Rig.prime(parent, Vector3.ZERO, mark_done)
		assert_not_null(primer)
		assert_eq(parent.get_child_count(), 1)
		for _i: int in 4:
			await get_tree().process_frame
		assert_true(done_flag[0], "子视口可绘制两帧后应完成预热回调")
		assert_eq(parent.get_child_count(), 0, "预热完成后应自动清理节点")
