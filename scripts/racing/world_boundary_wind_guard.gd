class_name WorldBoundaryWindGuard3D
extends Node3D

# Option B1 — Reusable Diegetic Royal Estate Wind-Current Boundary & Sky Ceiling Cushion.
# Prevents void escape on foot, ground mounts, and soaring sky-wing mounts without harsh invisible brick walls:
#   - 3 stacked champagne-gold calligraphic wind-current ribbon rings bloom softly as the player nears r = 185..224 m
#   - Smoothly banks flying & ground mounts inward along the valley breeze; cushions pitch near the upper cloud deck
#   - Hard perimeter + emergency void failsafe guarantee 0 escape under full boost in any direction.

signal boundary_warning_changed(is_active: bool, message: String)

@export var soft_radius_m: float = 204.0
@export var turnback_radius_m: float = 222.0
@export var hard_radius_m: float = 238.0
@export var failsafe_radius_m: float = 252.0
@export var ceiling_soft_y: float = 84.0
@export var ceiling_hard_y: float = 95.0
@export var void_min_y: float = -12.0
@export var safe_return_point: Vector3 = Vector3(0.0, 1.2, 6.2)

var _ribbon_mat: ShaderMaterial = null
var _ribbon_mi: MeshInstance3D = null
var _smoothed_ribbon_alpha: float = 0.0
var _warning_active: bool = false
var _warning_text: String = ""
var debug_force_preview_alpha: float = -1.0


func build_visual_ribbons(terrain_height_fn: Callable, center_xz: Vector2 = Vector2.ZERO) -> void:
	if _ribbon_mi != null and is_instance_valid(_ribbon_mi):
		_ribbon_mi.queue_free()
		_ribbon_mi = null

	var sh_path: String = "res://shaders/anime_boundary_wind_ribbon.gdshader"
	if not ResourceLoader.exists(sh_path):
		sh_path = "res://shaders/anime_wind_ribbon.gdshader"
	if not ResourceLoader.exists(sh_path):
		return

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 2 airy sweeping Option B1 champagne-ivory wind ribbons hugging the forested ridge (ZERO stacked fence/cloud wall!)
	var ring_specs: Array[Array] = [
		[212.0, 12.0, 3.8, 0.0],
		[217.5, 29.0, 4.4, 2.2],
	]
	var segs: int = 128
	for r_spec: Array in ring_specs:
		var rad_m: float = float(r_spec[0])
		var h_above: float = float(r_spec[1])
		var half_w: float = float(r_spec[2])
		var phase_off: float = float(r_spec[3])
		for i: int in range(segs):
			var u0: float = float(i) / float(segs)
			var u1: float = float(i + 1) / float(segs)
			var a0: float = u0 * TAU
			var a1: float = u1 * TAU

			var x0: float = center_xz.x + cos(a0) * rad_m
			var z0: float = center_xz.y + sin(a0) * rad_m
			var x1: float = center_xz.x + cos(a1) * rad_m
			var z1: float = center_xz.y + sin(a1) * rad_m

			var gy0: float = float(terrain_height_fn.call(x0, z0)) if terrain_height_fn.is_valid() else 0.0
			var gy1: float = float(terrain_height_fn.call(x1, z1)) if terrain_height_fn.is_valid() else 0.0
			# Strictly integer azimuth waves (4 & 7) -> C-infinity seamless sweeping arc along valley hills!
			var y0: float = gy0 + h_above + sin(a0 * 4.0 + phase_off) * 4.8 + cos(a0 * 7.0 - phase_off) * 2.1
			var y1: float = gy1 + h_above + sin(a1 * 4.0 + phase_off) * 4.8 + cos(a1 * 7.0 - phase_off) * 2.1

			var c0: Vector3 = Vector3(x0, y0, z0)
			var c1: Vector3 = Vector3(x1, y1, z1)
			# Ribbon spans vertically so it catches both ground riders and soaring mounts cleanly!
			var b0: Vector3 = c0 - Vector3(0.0, half_w, 0.0)
			var t0: Vector3 = c0 + Vector3(0.0, half_w, 0.0)
			var b1: Vector3 = c1 - Vector3(0.0, half_w, 0.0)
			var t1: Vector3 = c1 + Vector3(0.0, half_w, 0.0)
			var n0: Vector3 = Vector3(-cos(a0), 0.0, -sin(a0))
			var n1: Vector3 = Vector3(-cos(a1), 0.0, -sin(a1))

			# Continuous periodic UV.x across 0..6 matches exact 2*PI harmonics in anime_boundary_wind_ribbon.gdshader (0 wrap seam!)
			var uv_u0: float = u0 * 6.0
			var uv_u1: float = u1 * 6.0

			st.set_normal(n0); st.set_uv(Vector2(uv_u0, 0.0)); st.add_vertex(b0)
			st.set_normal(n0); st.set_uv(Vector2(uv_u0, 1.0)); st.add_vertex(t0)
			st.set_normal(n1); st.set_uv(Vector2(uv_u1, 1.0)); st.add_vertex(t1)

			st.set_normal(n0); st.set_uv(Vector2(uv_u0, 0.0)); st.add_vertex(b0)
			st.set_normal(n1); st.set_uv(Vector2(uv_u1, 1.0)); st.add_vertex(t1)
			st.set_normal(n1); st.set_uv(Vector2(uv_u1, 0.0)); st.add_vertex(b1)

	_ribbon_mat = ShaderMaterial.new()
	_ribbon_mat.shader = ResourceLoader.load(sh_path) as Shader
	_ribbon_mat.set_shader_parameter("gold_core_color", Color(1.26, 1.18, 0.86, 1.0))
	_ribbon_mat.set_shader_parameter("silk_veil_color", Color(1.08, 1.02, 0.86, 1.0))
	_ribbon_mat.set_shader_parameter("petal_color", Color(1.18, 0.76, 0.86, 1.0))
	_ribbon_mat.set_shader_parameter("flow_speed", 1.25)
	_ribbon_mat.set_shader_parameter("ribbon_intensity", 0.0)

	_ribbon_mi = MeshInstance3D.new()
	_ribbon_mi.name = "EstateWindBoundaryRibbons"
	_ribbon_mi.mesh = st.commit()
	_ribbon_mi.material_override = _ribbon_mat
	_ribbon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ribbon_mi.visible = false
	add_child(_ribbon_mi)


func step_guard(
	delta: float,
	active_racer: RacerEntity,
	explorer: OnFootExplorerController,
	terrain_height_fn: Callable
) -> void:
	var subject_pos: Vector3 = Vector3.ZERO
	var has_racer: bool = (active_racer != null and is_instance_valid(active_racer) and active_racer.is_player_controlled)
	var has_explorer: bool = (not has_racer and explorer != null and is_instance_valid(explorer) and explorer.is_active_explorer)

	if has_racer:
		subject_pos = active_racer.global_position
	elif has_explorer:
		subject_pos = explorer.global_position
	else:
		_update_visual_and_warning(delta, 0.0, 0.0)
		return

	var radial_xz: Vector2 = Vector2(subject_pos.x, subject_pos.z)
	var r_dist: float = radial_xz.length()
	var inward_xz: Vector2 = (-radial_xz / maxf(0.001, r_dist)) if r_dist > 0.01 else Vector2(0.0, 1.0)
	var inward_dir: Vector3 = Vector3(inward_xz.x, 0.0, inward_xz.y)

	var radial_t: float = clampf((r_dist - soft_radius_m) / maxf(1.0, turnback_radius_m - soft_radius_m), 0.0, 1.0)
	var ceiling_t: float = clampf((subject_pos.y - ceiling_soft_y) / maxf(1.0, ceiling_hard_y - ceiling_soft_y), 0.0, 1.0)

	# Emergency void recovery failsafe (guarantees zero falling through void or escaping past failsafe_radius_m!)
	if subject_pos.y < void_min_y or r_dist > failsafe_radius_m:
		var safe_r: float = minf(r_dist, soft_radius_m - 16.0)
		var safe_xz: Vector2 = radial_xz.normalized() * safe_r if r_dist > 1.0 else Vector2(safe_return_point.x, safe_return_point.z)
		var safe_gy: float = float(terrain_height_fn.call(safe_xz.x, safe_xz.y)) if terrain_height_fn.is_valid() else safe_return_point.y
		var recover_pos: Vector3 = Vector3(safe_xz.x, safe_gy + 1.2, safe_xz.y)
		var inward_yaw: float = atan2(-inward_dir.x, -inward_dir.z)
		if has_racer:
			var keep_fly: bool = (active_racer.locomotion != null and active_racer.locomotion.is_flying_active())
			active_racer.global_position = Vector3(recover_pos.x, maxf(recover_pos.y, minf(subject_pos.y, ceiling_soft_y - 6.0)) if keep_fly else recover_pos.y, recover_pos.z)
			active_racer.global_rotation.y = inward_yaw
			active_racer.velocity = inward_dir * 8.0
			if active_racer.locomotion != null and active_racer.locomotion.has_method("sync_heading_from_racer"):
				active_racer.locomotion.call("sync_heading_from_racer")
		elif has_explorer:
			explorer.global_position = recover_pos
			explorer.global_rotation.y = inward_yaw
			explorer.velocity = Vector3.ZERO
		_update_visual_and_warning(delta, 1.0, 0.0)
		return

	if has_racer:
		_enforce_on_racer(active_racer, inward_dir, r_dist, radial_t, ceiling_t, delta, terrain_height_fn)
	elif has_explorer:
		_enforce_on_explorer(explorer, inward_dir, r_dist, radial_t, delta, terrain_height_fn)

	# Smoothly bloom golden wind ribbons starting 26 m before soft_radius_m
	var vis_t: float = clampf((r_dist - (soft_radius_m - 26.0)) / 36.0, 0.0, 1.0)
	_update_visual_and_warning(delta, maxf(vis_t, radial_t), ceiling_t)


func _enforce_on_racer(
	racer: RacerEntity,
	inward_dir: Vector3,
	r_dist: float,
	radial_t: float,
	ceiling_t: float,
	delta: float,
	terrain_height_fn: Callable
) -> void:
	if (radial_t > 0.001 or ceiling_t > 0.001) and racer.locomotion != null:
		if racer.locomotion.has_method("apply_boundary_wind_turnback"):
			racer.locomotion.call("apply_boundary_wind_turnback", inward_dir, radial_t, ceiling_t, delta)

	# Smooth hard perimeter clamp (prevents overshoot even under full Dragon dive-boost!)
	var pos: Vector3 = racer.global_position
	var clamped: bool = false
	var r_now: float = Vector2(pos.x, pos.z).length()
	if r_now > hard_radius_m:
		var dir_out: Vector2 = Vector2(pos.x, pos.z) / maxf(0.001, r_now)
		pos.x = dir_out.x * hard_radius_m
		pos.z = dir_out.y * hard_radius_m
		var out_v: float = racer.velocity.x * dir_out.x + racer.velocity.z * dir_out.y
		if out_v > 0.0:
			racer.velocity.x -= dir_out.x * (out_v + 4.5)
			racer.velocity.z -= dir_out.y * (out_v + 4.5)
		clamped = true

	if pos.y > ceiling_hard_y:
		pos.y = ceiling_hard_y
		if racer.velocity.y > 0.0:
			racer.velocity.y = minf(racer.velocity.y, -2.0)
		clamped = true

	if clamped:
		if not (racer.locomotion != null and racer.locomotion.is_flying_active()) and terrain_height_fn.is_valid():
			var gy: float = float(terrain_height_fn.call(pos.x, pos.z))
			pos.y = maxf(pos.y, gy + 0.05)
		racer.global_position = pos


func _enforce_on_explorer(
	explorer: OnFootExplorerController,
	inward_dir: Vector3,
	r_dist: float,
	radial_t: float,
	delta: float,
	terrain_height_fn: Callable
) -> void:
	if radial_t > 0.01:
		var push_mps: float = lerpf(1.8, 9.5, radial_t * radial_t)
		explorer.velocity.x += inward_dir.x * push_mps * delta * 6.0
		explorer.velocity.z += inward_dir.z * push_mps * delta * 6.0
	if r_dist > turnback_radius_m:
		var pos: Vector3 = explorer.global_position
		var dir_out: Vector2 = Vector2(pos.x, pos.z).normalized()
		pos.x = dir_out.x * turnback_radius_m
		pos.z = dir_out.y * turnback_radius_m
		if terrain_height_fn.is_valid():
			pos.y = maxf(pos.y, float(terrain_height_fn.call(pos.x, pos.z)) + 0.04)
		explorer.global_position = pos
		var out_v: float = explorer.velocity.x * dir_out.x + explorer.velocity.z * dir_out.y
		if out_v > 0.0:
			explorer.velocity.x -= dir_out.x * out_v
			explorer.velocity.z -= dir_out.y * out_v


func _update_visual_and_warning(delta: float, radial_vis: float, ceiling_t: float) -> void:
	var target_alpha: float = debug_force_preview_alpha if debug_force_preview_alpha >= 0.0 else clampf(radial_vis * 1.15, 0.0, 1.25)
	_smoothed_ribbon_alpha = target_alpha if debug_force_preview_alpha >= 0.0 else lerpf(_smoothed_ribbon_alpha, target_alpha, minf(1.0, delta * 5.0))
	if _ribbon_mi != null and is_instance_valid(_ribbon_mi):
		_ribbon_mi.visible = (_smoothed_ribbon_alpha > 0.02)
		if _ribbon_mat != null and _ribbon_mi.visible:
			_ribbon_mat.set_shader_parameter("ribbon_intensity", _smoothed_ribbon_alpha)

	var next_active: bool = (radial_vis > 0.62 or ceiling_t > 0.55)
	var next_msg: String = ""
	if radial_vis > 0.62:
		next_msg = "✦ Royal Estate Wind Currents — Banking Back to Meadowbrook Valley"
	elif ceiling_t > 0.55:
		next_msg = "✦ Upper Cloud Deck — Descending Into Meadowbrook Skies"

	if next_active != _warning_active or next_msg != _warning_text:
		_warning_active = next_active
		_warning_text = next_msg
		boundary_warning_changed.emit(_warning_active, _warning_text)


func get_debug_limits() -> Dictionary:
	return {
		"soft_radius_m": soft_radius_m,
		"turnback_radius_m": turnback_radius_m,
		"hard_radius_m": hard_radius_m,
		"ceiling_soft_y": ceiling_soft_y,
		"ceiling_hard_y": ceiling_hard_y,
	}
