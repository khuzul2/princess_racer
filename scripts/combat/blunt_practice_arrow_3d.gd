class_name BluntPracticeArrow3D
extends Node3D

## Ballistic Wooden Blunt Practice Arrow Projectile (`weapon_wooden_blunt_arrow.glb`).
## Uses swept Jolt raycast collision, renders a warm champagne-gold anime slipstream ribbon trail,
## and lodges cleanly into TrainingDummyTarget3D / ArcheryBullseyeTarget3D on impact!

const ARROW_GLB_PATH: String = "res://assets/weapons/weapon_wooden_blunt_arrow.glb"
const MAX_LODGED_ARROWS: int = 12

signal arrow_scored_hit(world_pos: Vector3, headline: String, subline: String, is_critical: bool)
signal arrow_struck_target(target: Node3D, hit_ws: Vector3, dir_ws: Vector3)

static var _lodged_arrows: Array[BluntPracticeArrow3D] = []

var velocity_ws: Vector3 = Vector3(0.0, 0.0, -38.0)
var gravity_mps2: float = 6.2
var base_damage: float = 28.0
var shooter_speed_mps: float = 0.0
var exclude_rids: Array[RID] = []
var charge_tier: int = 0
var pierce_remaining: int = 0
var is_focused_shot: bool = false

var _in_flight: bool = true
var _age_sec: float = 0.0
var _max_flight_sec: float = 4.5
var _lodge_lifetime_sec: float = 6.0
var _visual_holder: Node3D = null
var _trail_mi: MeshInstance3D = null
var _trail_mat: StandardMaterial3D = null
var _trail_pts_ws: Array[Vector3] = []


func setup_shot(
	origin_ws: Vector3,
	dir_ws: Vector3,
	launch_speed_mps: float,
	damage_val: float,
	carrier_speed_mps: float,
	ignored_rids: Array[RID] = [],
	in_charge_tier: int = 0,
	in_gravity_mps2: float = -1.0,
	in_focused: bool = false
) -> void:
	global_position = origin_ws
	var aim_d: Vector3 = dir_ws.normalized() if dir_ws.length_squared() > 1e-5 else Vector3.FORWARD
	velocity_ws = aim_d * maxf(14.0, launch_speed_mps)
	base_damage = damage_val
	shooter_speed_mps = carrier_speed_mps
	exclude_rids = ignored_rids.duplicate()
	charge_tier = clampi(in_charge_tier, 0, 2)
	is_focused_shot = in_focused
	pierce_remaining = 2 if (charge_tier >= 2 or is_focused_shot) else 0
	if in_gravity_mps2 >= 0.0:
		gravity_mps2 = in_gravity_mps2
	else:
		gravity_mps2 = 2.6 if charge_tier >= 2 else (4.6 if charge_tier == 1 else 6.2)
	_orient_along_velocity()


func _ready() -> void:
	_build_arrow_visuals()
	_trail_pts_ws.clear()
	_trail_pts_ws.append(global_position)


func _physics_process(delta: float) -> void:
	_age_sec += delta
	if not _in_flight:
		if _age_sec >= _lodge_lifetime_sec:
			_cleanup_self()
		return

	if _age_sec >= _max_flight_sec:
		_cleanup_self()
		return

	var prev_pos: Vector3 = global_position
	var prev_vy: float = velocity_ws.y
	velocity_ws.y -= gravity_mps2 * delta
	# Exact midpoint/Verlet integration for constant gravity -> 0.000m vertical Euler drift vs analytical ballistic solver!
	var step_vel: Vector3 = Vector3(velocity_ws.x, 0.5 * (prev_vy + velocity_ws.y), velocity_ws.z)
	var next_pos: Vector3 = prev_pos + step_vel * delta

	if is_inside_tree() and get_world_3d() != null:
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space != null:
			var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(prev_pos, next_pos)
			q.collide_with_areas = true
			q.collide_with_bodies = true
			q.exclude = exclude_rids
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				_handle_impact(hit)
				return

	global_position = next_pos
	_orient_along_velocity()
	_update_ribbon_trail()


func _orient_along_velocity() -> void:
	if velocity_ws.length_squared() < 0.01:
		return
	var fwd: Vector3 = velocity_ws.normalized()
	var up_ref: Vector3 = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	look_at_from_position(global_position, global_position + fwd, up_ref)


func _build_arrow_visuals() -> void:
	_visual_holder = Node3D.new()
	_visual_holder.name = "ArrowModelHolder"
	add_child(_visual_holder)

	if ResourceLoader.exists(ARROW_GLB_PATH):
		var pk: PackedScene = ResourceLoader.load(ARROW_GLB_PATH) as PackedScene
		if pk != null:
			var inst: Node3D = pk.instantiate() as Node3D
			# weapon_wooden_blunt_arrow.glb spans +Y (0.00 m nock -> +0.78 m padded blunt tip);
			# rotate -90 deg around X so +Y points along -Z (look_at forward) with tip at origin!
			inst.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			inst.position = Vector3(0.0, 0.0, 0.68)
			_style_arrow_meshes(inst)
			_visual_holder.add_child(inst)

	_trail_mi = MeshInstance3D.new()
	_trail_mi.name = "ArrowSlipstreamRibbon"
	_trail_mi.top_level = true
	_trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_mat = StandardMaterial3D.new()
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_mat.vertex_color_use_as_albedo = true
	_trail_mat.albedo_color = Color(1.0, 0.93, 0.72, 0.78)
	_trail_mi.material_override = _trail_mat
	add_child(_trail_mi)


func _style_arrow_meshes(root_n: Node3D) -> void:
	var pal: PackedColorArray = PackedColorArray([
		Color(0.839, 0.682, 0.471, 1.0),
		Color(0.659, 0.118, 0.227, 1.0),
		Color(0.910, 0.761, 0.369, 1.0),
	])
	var dummy_g: GarmentData = GarmentData.new()
	dummy_g.id = &"blunt_practice_arrow_proj"
	dummy_g.fabric_class = GarmentData.FabricMaterialClass.SUPPLE_LEATHER
	dummy_g.default_palette = pal
	var st: Array[Node] = [root_n]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				for si: int in range(mi.mesh.get_surface_count()):
					var om: Material = mi.get_active_material(si)
					var mn: String = om.resource_name.to_lower() if om != null else ""
					var smat: ShaderMaterial = PrincessCharacter.build_couture_garment_material(
						dummy_g, pal, mn.contains("metal"), false,
						0.30, Color(1.0, 0.94, 0.84, 1.0),
						0.82, Color(0.86, 0.72, 0.70, 1.0),
						0.0, 0.0, false,
						Color(0.86, 0.91, 1.0, 1.0), Color(0.46, 0.40, 0.56, 1.0), false
					)
					mi.set_surface_override_material(si, smat)
		for ch: Node in cur.get_children():
			st.append(ch)


func _update_ribbon_trail() -> void:
	if _trail_mi == null or not is_instance_valid(_trail_mi):
		return
	_trail_pts_ws.push_front(global_position)
	while _trail_pts_ws.size() > 9:
		_trail_pts_ws.pop_back()
	if _trail_pts_ws.size() < 2:
		return

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	var cam_pos: Vector3 = cam.global_position if cam != null else (global_position + Vector3(0.0, 2.0, 4.0))

	var left_pts: Array[Vector3] = []
	var right_pts: Array[Vector3] = []
	var cols: Array[Color] = []
	var n: int = _trail_pts_ws.size()
	for i: int in range(n):
		var u: float = 1.0 - (float(i) / float(maxi(1, n - 1)))
		var p: Vector3 = _trail_pts_ws[i]
		var tang: Vector3 = (_trail_pts_ws[maxi(0, i - 1)] - _trail_pts_ws[mini(n - 1, i + 1)]).normalized()
		if tang.length_squared() < 1e-4:
			tang = velocity_ws.normalized()
		var side: Vector3 = tang.cross((cam_pos - p).normalized()).normalized()
		if side.length_squared() < 1e-4:
			side = Vector3.RIGHT
		var hw: float = (0.056 if charge_tier >= 2 else (0.036 if charge_tier == 1 else 0.022)) * u
		left_pts.append(p - side * hw)
		right_pts.append(p + side * hw)
		if charge_tier >= 2 or is_focused_shot:
			cols.append(Color(1.0, 0.72, 0.44, 0.92 * u * u).lerp(Color(1.0, 0.95, 0.62, 0.95 * u), u))
		elif charge_tier == 1:
			cols.append(Color(1.0, 0.90, 0.46, 0.85 * u * u))
		else:
			cols.append(Color(1.0, 0.92, 0.68, 0.72 * u * u))

	for i: int in range(n - 1):
		st.set_color(cols[i]); st.add_vertex(left_pts[i])
		st.set_color(cols[i]); st.add_vertex(right_pts[i])
		st.set_color(cols[i + 1]); st.add_vertex(right_pts[i + 1])
		st.set_color(cols[i]); st.add_vertex(left_pts[i])
		st.set_color(cols[i + 1]); st.add_vertex(right_pts[i + 1])
		st.set_color(cols[i + 1]); st.add_vertex(left_pts[i + 1])
	_trail_mi.mesh = st.commit()


func _handle_impact(hit: Dictionary) -> void:
	var hit_pos: Vector3 = hit.get("position", global_position) as Vector3
	var collider: Object = hit.get("collider", null)
	var dir_n: Vector3 = velocity_ws.normalized()

	# Skip non-combat gameplay Area3D triggers (WindBellRing3D, ThermalUpdraftColumn3D, TrackSpeedArch3D) so arrows fly straight through them!
	if collider is Area3D:
		var is_combat_area: bool = false
		var check_n: Node = collider as Node
		while check_n != null:
			if (
				check_n is TrainingDummyTarget3D
				or check_n is ArcheryBullseyeTarget3D
				or check_n.has_method("is_aerial_target")
				or check_n.is_in_group(&"combat_targets")
			):
				is_combat_area = true
				break
			check_n = check_n.get_parent()
		if not is_combat_area:
			var col_rid: RID = hit.get("rid", RID()) as RID
			if col_rid.is_valid():
				exclude_rids.append(col_rid)
			global_position = hit_pos + dir_n * 0.12
			return

	var attach_parent: Node3D = null
	var hit_combat_target: bool = false
	var struck_target: Node3D = null
	var tier_tag: String = "SOVEREIGN PIERCER!" if charge_tier >= 2 else ("SUNLIT ARROW!" if charge_tier == 1 else "Recurve Bow")
	if is_focused_shot and charge_tier >= 2:
		tier_tag = "STARFALL PIERCER!"
	if collider is Node:
		var cur_n: Node = collider as Node
		while cur_n != null:
			if cur_n is ArcheryBullseyeTarget3D:
				var bull: ArcheryBullseyeTarget3D = cur_n as ArcheryBullseyeTarget3D
				var pts: int = bull.register_arrow_hit(hit_pos, dir_n, base_damage)
				var b_head: String = "ROYAL BULLSEYE! +50" if pts >= 50 else ("CRIMSON RING +30" if pts >= 30 else "OUTER RING +15")
				if charge_tier >= 2:
					b_head = "%s (%d DMG)" % [b_head, int(roundf(base_damage))]
				arrow_scored_hit.emit(hit_pos, b_head, tier_tag, pts >= 50 or charge_tier >= 2)
				attach_parent = bull.get_target_attach_pivot()
				hit_combat_target = true
				struck_target = bull
				break
			elif cur_n.has_method("is_aerial_target") and cur_n.has_method("receive_weapon_strike"):
				cur_n.call("receive_weapon_strike", hit_pos, dir_n, base_damage, maxf(14.0, velocity_ws.length()), tier_tag)
				var air_head: String = "AIR HIT! %d DMG" % int(roundf(base_damage))
				if charge_tier >= 2:
					air_head = "SKY PIERCER! %d DMG" % int(roundf(base_damage))
				arrow_scored_hit.emit(hit_pos, air_head, tier_tag, true)
				hit_combat_target = true
				struck_target = cur_n as Node3D
				break
			elif cur_n is TrainingDummyTarget3D:
				var dum: TrainingDummyTarget3D = cur_n as TrainingDummyTarget3D
				dum.receive_weapon_strike(hit_pos, dir_n, base_damage, maxf(8.0, shooter_speed_mps), tier_tag)
				var dum_head: String = "%s %d DMG" % ["CHARGED!" if charge_tier >= 1 else "", int(roundf(base_damage))]
				arrow_scored_hit.emit(hit_pos, dum_head.strip_edges(), tier_tag, charge_tier >= 1)
				attach_parent = dum.get_spring_pivot()
				hit_combat_target = true
				struck_target = dum
				break
			cur_n = cur_n.get_parent()
	if struck_target != null:
		arrow_struck_target.emit(struck_target, hit_pos, dir_n)

	# Tier 2 Sovereign Piercer arrows punch straight through up to 2 combat targets!
	if hit_combat_target and pierce_remaining > 0:
		pierce_remaining -= 1
		var hit_rid: RID = hit.get("rid", RID()) as RID
		if hit_rid.is_valid():
			exclude_rids.append(hit_rid)
		global_position = hit_pos + dir_n * 0.28
		return

	_in_flight = false
	_age_sec = 0.0
	if _trail_mi != null and is_instance_valid(_trail_mi):
		_trail_mi.visible = false
		_trail_mi.mesh = null

	global_position = hit_pos - dir_n * 0.04
	_orient_along_velocity()

	if attach_parent != null and is_instance_valid(attach_parent) and attach_parent.is_inside_tree():
		var saved_xf: Transform3D = global_transform
		if get_parent() != null:
			get_parent().remove_child(self)
		attach_parent.add_child(self)
		global_transform = saved_xf

	_lodged_arrows.append(self)
	while _lodged_arrows.size() > MAX_LODGED_ARROWS:
		var oldest: BluntPracticeArrow3D = _lodged_arrows.pop_front()
		if oldest != null and is_instance_valid(oldest) and oldest != self:
			oldest._cleanup_self()


func _cleanup_self() -> void:
	_lodged_arrows.erase(self)
	if _trail_mi != null and is_instance_valid(_trail_mi):
		_trail_mi.mesh = null
	queue_free()
