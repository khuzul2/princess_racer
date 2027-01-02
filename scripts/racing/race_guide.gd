class_name RaceGuide
extends Node3D

## Optional Mario-Kart-inspired visual race guidance for Solo Race and Tailor Race:
## 1. Road chevron arrows ahead following the road curve (pre-allocated shared ArrayMesh).
## 2. Soft vertical light beam + crown ring over the next gate, visible from afar.
## 3. Off-screen gate edge marker with directional pointer + distance in metres.
## 4. Compact Refined Royal Glass minimap (RaceMinimap).
## 5. Clear "WRONG WAY" warning after heading against the race direction for > ~1.5 s.
## Colour is never the only signal: directional shapes, icons, and text carry every cue.

const CONFIG_PATH: String = "res://data/racing/race_guidance.json"
const ARROW_SHADER_PATH: String = "res://shaders/race_guide_arrow.gdshader"

var chevron_count: int = 7
var chevron_first_ahead_m: float = 22.0
var chevron_spacing_m: float = 7.6
var chevron_width_m: float = 3.05
var chevron_length_m: float = 2.65
var chevron_height_offset_m: float = 0.20
var chevron_pulse_speed_hz: float = 1.35

var beam_height_m: float = 56.0
var beam_radius_bottom_m: float = 3.8
var beam_radius_top_m: float = 1.8
var beam_ring_radius_m: float = 5.0
var beam_ring_height_m: float = 9.5

var edge_marker_margin_px: float = 56.0
var wrong_way_dot_threshold: float = -0.35
var wrong_way_delay_sec: float = 1.5
var wrong_way_vel_min_mps: float = 1.5
var minimap_size_px: float = 182.0
var minimap_padding_px: float = 14.0

var minimap: RaceMinimap = null
var gate_beam_root: Node3D = null
var chevron_nodes: Array[MeshInstance3D] = []

var _beam_ring_node: MeshInstance3D = null
var _chevron_mat: ShaderMaterial = null
var _hud_overlay: Control = null
var _race_hud_panel: Control = null
var _font_serif: Font = null
var _font_sans: Font = null
var _edge_pill_style: StyleBoxFlat = null
var _wrong_way_style: StyleBoxFlat = null

var _guide_active: bool = false
var _anim_time: float = 0.0
var _wrong_way_timer: float = 0.0
var _wrong_way_active: bool = false

var _edge_marker_visible: bool = false
var _edge_marker_pos: Vector2 = Vector2.ZERO
var _edge_marker_dir: Vector2 = Vector2.RIGHT
var _edge_marker_dist_m: float = 0.0
var _edge_marker_label: String = "NEXT GATE"


static func load_config(config_path: String = CONFIG_PATH) -> Dictionary:
	if config_path.is_empty() or not FileAccess.file_exists(config_path):
		return {}
	var f: FileAccess = FileAccess.open(config_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func apply_config(cfg: Dictionary) -> void:
	var g_raw: Variant = cfg.get("guide", {})
	if not (g_raw is Dictionary):
		return
	var g: Dictionary = g_raw as Dictionary
	chevron_count = clampi(int(g.get("chevron_count", 7)), 1, 16)
	chevron_first_ahead_m = maxf(2.0, float(g.get("chevron_first_ahead_m", 22.0)))
	chevron_spacing_m = maxf(3.0, float(g.get("chevron_spacing_m", 7.6)))
	chevron_width_m = maxf(1.0, float(g.get("chevron_width_m", 3.05)))
	chevron_length_m = maxf(0.6, float(g.get("chevron_length_m", 2.65)))
	chevron_height_offset_m = maxf(0.05, float(g.get("chevron_height_offset_m", 0.20)))
	chevron_pulse_speed_hz = maxf(0.2, float(g.get("chevron_pulse_speed_hz", 1.35)))
	beam_height_m = maxf(12.0, float(g.get("beam_height_m", 56.0)))
	beam_radius_bottom_m = maxf(1.0, float(g.get("beam_radius_bottom_m", 3.8)))
	beam_radius_top_m = maxf(0.5, float(g.get("beam_radius_top_m", 1.8)))
	beam_ring_radius_m = maxf(1.5, float(g.get("beam_ring_radius_m", 5.0)))
	beam_ring_height_m = maxf(3.0, float(g.get("beam_ring_height_m", 9.5)))
	edge_marker_margin_px = maxf(24.0, float(g.get("edge_marker_margin_px", 56.0)))
	wrong_way_dot_threshold = clampf(float(g.get("wrong_way_dot_threshold", -0.35)), -0.95, 0.0)
	wrong_way_delay_sec = maxf(0.2, float(g.get("wrong_way_delay_sec", 1.5)))
	wrong_way_vel_min_mps = maxf(0.2, float(g.get("wrong_way_vel_min_mps", 1.5)))
	minimap_size_px = clampf(float(g.get("minimap_size_px", 182.0)), 110.0, 260.0)
	minimap_padding_px = maxf(6.0, float(g.get("minimap_padding_px", 14.0)))


func setup(
	spline_track: TrackSplineRibbon3D,
	arch0_pos_ws: Vector3,
	hud_root: Control,
	font_serif: Font,
	font_sans: Font,
	config_path: String = CONFIG_PATH,
	race_hud_panel: Control = null
) -> void:
	apply_config(load_config(config_path))
	_font_serif = font_serif
	_font_sans = font_sans
	_race_hud_panel = race_hud_panel

	_build_chevron_pool()
	_build_gate_beam()
	_build_hud_elements(hud_root, spline_track, arch0_pos_ws)
	set_all_visible(false)


func reset_state() -> void:
	_wrong_way_timer = 0.0
	_wrong_way_active = false
	_edge_marker_visible = false
	_anim_time = 0.0
	if _hud_overlay != null:
		_hud_overlay.queue_redraw()


func set_all_visible(show_now: bool) -> void:
	_guide_active = show_now
	for ch: MeshInstance3D in chevron_nodes:
		if ch != null and is_instance_valid(ch):
			ch.visible = show_now
	if gate_beam_root != null and is_instance_valid(gate_beam_root):
		gate_beam_root.visible = show_now
	if minimap != null and is_instance_valid(minimap):
		minimap.visible = show_now
	if _hud_overlay != null and is_instance_valid(_hud_overlay):
		_hud_overlay.visible = show_now
		if not show_now:
			_edge_marker_visible = false
			_wrong_way_active = false
			_wrong_way_timer = 0.0


func is_guide_visible() -> bool:
	return _guide_active


func is_beam_visible() -> bool:
	return gate_beam_root != null and is_instance_valid(gate_beam_root) and gate_beam_root.visible


func get_visible_chevron_count() -> int:
	var n: int = 0
	for ch: MeshInstance3D in chevron_nodes:
		if ch != null and is_instance_valid(ch) and ch.visible:
			n += 1
	return n


func is_minimap_visible() -> bool:
	return minimap != null and is_instance_valid(minimap) and minimap.visible


func is_edge_marker_visible() -> bool:
	return _guide_active and _edge_marker_visible


func get_edge_marker_distance_m() -> float:
	return _edge_marker_dist_m


func get_edge_marker_screen_pos() -> Vector2:
	return _edge_marker_pos


func get_edge_marker_dir() -> Vector2:
	return _edge_marker_dir


func is_wrong_way_active() -> bool:
	return _guide_active and _wrong_way_active


func get_wrong_way_timer() -> float:
	return _wrong_way_timer


func update_guide(
	delta: float,
	enabled: bool,
	show_in_race: bool,
	is_racing: bool,
	paused: bool,
	racer: RacerEntity,
	camera: Camera3D,
	spline_track: TrackSplineRibbon3D,
	arch0_spline_s: float,
	total_len: float,
	player_lap_s: float,
	next_arch: TrackSpeedArch3D,
	next_gate_label: String,
	rivals: Array[TailorRaceRival],
	is_final_segment: bool = false
) -> void:
	var should_show: bool = enabled and show_in_race and racer != null and is_instance_valid(racer) and spline_track != null
	if not should_show:
		if _guide_active:
			set_all_visible(false)
		return

	if not _guide_active:
		_guide_active = true
		if minimap != null:
			minimap.visible = true
		if _hud_overlay != null:
			_hud_overlay.visible = true

	if not paused:
		_anim_time += delta

	# 1. Road chevron arrows ahead following the road curve & slope
	_update_chevrons(spline_track, arch0_spline_s, total_len, player_lap_s, is_final_segment)

	# 2. Soft light beam over the next gate
	var has_gate: bool = next_arch != null and is_instance_valid(next_arch)
	if gate_beam_root != null and is_instance_valid(gate_beam_root):
		gate_beam_root.visible = has_gate
		if has_gate:
			gate_beam_root.global_position = next_arch.global_position
			if _beam_ring_node != null and is_instance_valid(_beam_ring_node):
				_beam_ring_node.rotation.y = _anim_time * 1.1
				_beam_ring_node.position.y = beam_ring_height_m + sin(_anim_time * 2.4) * 0.45

	# 3. Off-screen gate edge marker
	_update_edge_marker(racer, camera, next_arch, next_gate_label)

	# 4. Minimap update
	if minimap != null and is_instance_valid(minimap):
		minimap.visible = true
		var fwd3: Vector3 = -racer.global_transform.basis.z
		var fwd_xz: Vector2 = Vector2(fwd3.x, fwd3.z)
		var rival_positions: Array[Vector3] = []
		for rv: TailorRaceRival in rivals:
			if rv != null and is_instance_valid(rv):
				rival_positions.append(rv.global_position)
		minimap.update_markers(
			racer.global_position,
			fwd_xz,
			next_arch.global_position if has_gate else Vector3.ZERO,
			has_gate,
			rival_positions,
			_anim_time
		)

	# 5. Wrong-way detection (> ~1.5 s heading against race direction while actively racing)
	if is_racing and not paused:
		var d_spline: float = fposmod(arch0_spline_s + player_lap_s, total_len)
		var frame: Dictionary = TailorRaceRival.sample_road_frame(spline_track, d_spline, total_len)
		var tang_ws: Vector3 = frame["tangent_ws"] as Vector3
		var tang_xz: Vector2 = Vector2(tang_ws.x, tang_ws.z)
		var is_against: bool = false
		if tang_xz.length_squared() > 1e-5:
			tang_xz = tang_xz.normalized()
			var r_fwd: Vector3 = -racer.global_transform.basis.z
			var r_fwd_xz: Vector2 = Vector2(r_fwd.x, r_fwd.z)
			if r_fwd_xz.length_squared() > 1e-5 and r_fwd_xz.normalized().dot(tang_xz) < wrong_way_dot_threshold:
				is_against = true
			else:
				var vel_xz: Vector2 = Vector2(racer.velocity.x, racer.velocity.z)
				if vel_xz.length() >= wrong_way_vel_min_mps and vel_xz.normalized().dot(tang_xz) < wrong_way_dot_threshold:
					is_against = true
		if is_against:
			_wrong_way_timer += delta
			if _wrong_way_timer >= wrong_way_delay_sec:
				_wrong_way_active = true
		else:
			_wrong_way_timer = 0.0
			_wrong_way_active = false
	elif not is_racing:
		_wrong_way_timer = 0.0
		_wrong_way_active = false

	if _hud_overlay != null and is_instance_valid(_hud_overlay):
		_hud_overlay.visible = true
		_hud_overlay.queue_redraw()


func sample_arrow_surface_y(center_ws: Vector3) -> float:
	var terrain_y: float = RoyalProvingGrounds.sample_terrain_height(center_ws.x, center_ws.z)
	var base_y: float = maxf(center_ws.y, terrain_y)
	var surf_y: float = base_y + 0.038

	var w3d: World3D = get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(center_ws.x, base_y + 4.0, center_ws.z),
			Vector3(center_ws.x, base_y - 4.0, center_ws.z),
			PaintedLandscape.GROUND_LAYER
		)
		var hit: Dictionary = w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hy: float = (hit["position"] as Vector3).y
			if hy >= base_y - 0.6 and hy <= base_y + 3.0:
				surf_y = hy

	# At brook crossings (no bridge deck above water), float cleanly above the water surface.
	if center_ws.x < RoyalProvingGrounds.BROOK_EAST_X and absf(center_ws.z - RoyalProvingGrounds.sample_brook_center_z(center_ws.x)) < RoyalProvingGrounds.BROOK_HALF_M:
		if surf_y < RoyalProvingGrounds.WATER_SURFACE_Y:
			surf_y = RoyalProvingGrounds.WATER_SURFACE_Y

	return surf_y


func _update_chevrons(
	spline_track: TrackSplineRibbon3D,
	arch0_spline_s: float,
	total_len: float,
	player_lap_s: float,
	is_final_segment: bool = false
) -> void:
	if spline_track == null or total_len <= 0.01:
		return
	if _chevron_mat != null:
		_chevron_mat.set_shader_parameter("anim_time", _anim_time)

	for i: int in range(chevron_nodes.size()):
		var ch: MeshInstance3D = chevron_nodes[i]
		if ch == null or not is_instance_valid(ch):
			continue
		var ahead_s: float = player_lap_s + chevron_first_ahead_m + float(i) * chevron_spacing_m
		if is_final_segment and ahead_s > total_len - 2.0:
			ch.visible = false
			continue
		var d_spline: float = fposmod(arch0_spline_s + ahead_s, total_len)
		var sample: Dictionary = TailorRaceRival.sample_road_frame(spline_track, d_spline, total_len)
		var center_ws: Vector3 = sample["center_ws"] as Vector3
		var tangent_ws: Vector3 = sample["tangent_ws"] as Vector3
		var right_ws: Vector3 = sample["right_ws"] as Vector3

		# Sample exact road/bridge/water surface heights at d_spline and +/- 1.1 m so chevrons hug slopes, bridge & brook water at 0.20 m
		var sample_b: Dictionary = TailorRaceRival.sample_road_frame(spline_track, fposmod(d_spline - 1.1, total_len), total_len)
		var sample_f: Dictionary = TailorRaceRival.sample_road_frame(spline_track, fposmod(d_spline + 1.1, total_len), total_len)
		var cb: Vector3 = sample_b["center_ws"] as Vector3
		var cf: Vector3 = sample_f["center_ws"] as Vector3
		var yc: float = sample_arrow_surface_y(center_ws)
		var yb: float = sample_arrow_surface_y(cb)
		var yf: float = sample_arrow_surface_y(cf)
		var sloped_tang: Vector3 = Vector3(cf.x - cb.x, yf - yb, cf.z - cb.z)

		var tang_n: Vector3 = sloped_tang.normalized() if sloped_tang.length_squared() > 1e-5 else (tangent_ws.normalized() if tangent_ws.length_squared() > 1e-5 else Vector3.FORWARD)
		var right_n: Vector3 = tang_n.cross(Vector3.UP)
		if right_n.length_squared() > 1e-5:
			right_n = right_n.normalized()
		else:
			right_n = right_ws.normalized() if right_ws.length_squared() > 1e-5 else Vector3.RIGHT
		var up_n: Vector3 = right_n.cross(tang_n)
		if up_n.length_squared() > 1e-5:
			up_n = up_n.normalized()
			if up_n.y < 0.0:
				up_n = -up_n
		else:
			up_n = Vector3.UP
		right_n = tang_n.cross(up_n).normalized()

		# Keep center at exact chevron_height_offset_m above road/water (tiny cap in sharp concave dips so tips never clip)
		var concave_lift: float = clampf(0.5 * (yb + yf) - yc, 0.0, 0.05)
		var pos_y: float = yc + concave_lift + chevron_height_offset_m
		var pos_ws: Vector3 = Vector3(center_ws.x, pos_y, center_ws.z)

		var wave_phase: float = _anim_time * chevron_pulse_speed_hz * TAU - float(i) * 0.78
		var pulse_s: float = 1.0 + 0.035 * sin(wave_phase)
		var b: Basis = Basis(right_n, up_n, -tang_n).orthonormalized().scaled_local(Vector3(pulse_s, 1.0, pulse_s))
		ch.global_transform = Transform3D(b, pos_ws)
		ch.visible = true


func _update_edge_marker(
	racer: RacerEntity,
	camera: Camera3D,
	next_arch: TrackSpeedArch3D,
	next_gate_label: String
) -> void:
	_edge_marker_visible = false
	if next_arch == null or not is_instance_valid(next_arch) or camera == null or not is_instance_valid(camera):
		return
	if _hud_overlay == null:
		return

	var target_ws: Vector3 = next_arch.global_position + Vector3(0.0, 4.5, 0.0)
	_edge_marker_dist_m = racer.global_position.distance_to(next_arch.global_position)
	_edge_marker_label = next_gate_label

	var vp_sz: Vector2 = _hud_overlay.size
	if vp_sz.x < 64.0 or vp_sz.y < 64.0:
		var vpr: Rect2 = camera.get_viewport().get_visible_rect() if camera.get_viewport() != null else Rect2(0, 0, 1920, 1080)
		vp_sz = vpr.size

	var behind: bool = camera.is_position_behind(target_ws)
	var screen_p: Vector2 = camera.unproject_position(target_ws)
	var on_screen: bool = (not behind) and Rect2(Vector2(18.0, 18.0), vp_sz - Vector2(36.0, 36.0)).has_point(screen_p)
	if on_screen:
		return

	# Compute direction from screen center toward off-screen target
	var center: Vector2 = vp_sz * 0.5
	var dir_v: Vector2 = Vector2.RIGHT
	if behind:
		var cam_local: Vector3 = camera.global_transform.affine_inverse() * target_ws
		# Camera looks down -Z, +X is right, +Z is behind. Never point UP when the gate is behind.
		dir_v = Vector2(cam_local.x, maxf(0.25, cam_local.z)).normalized()
	else:
		dir_v = screen_p - center
		dir_v = dir_v.normalized() if dir_v.length_squared() > 1e-4 else Vector2.RIGHT

	var half_x: float = maxf(40.0, center.x - edge_marker_margin_px)
	var half_y: float = maxf(40.0, center.y - edge_marker_margin_px)
	var tx: float = half_x / maxf(0.001, absf(dir_v.x))
	var ty: float = half_y / maxf(0.001, absf(dir_v.y))
	var t_edge: float = minf(tx, ty)

	var badge_w: float = 126.0
	var badge_h: float = 42.0
	var raw_pos: Vector2 = center + dir_v * t_edge
	var bx: float = clampf(raw_pos.x - badge_w * 0.5, 28.0, maxf(28.0, vp_sz.x - badge_w - 28.0))
	var by: float = clampf(raw_pos.y - badge_h * 0.5, 68.0, maxf(68.0, vp_sz.y - badge_h - 68.0))
	var badge_rect: Rect2 = Rect2(Vector2(bx, by), Vector2(badge_w, badge_h))

	# Keep the edge marker clear of the top-center race clock capsule
	var clock_rect: Rect2 = Rect2(vp_sz.x * 0.5 - 224.0, 0.0, 448.0, 148.0)
	if _race_hud_panel != null and is_instance_valid(_race_hud_panel) and _race_hud_panel.visible:
		var cr: Rect2 = _race_hud_panel.get_rect()
		if cr.size.x > 40.0 and cr.size.y > 20.0:
			clock_rect = cr.grow(16.0)
	if badge_rect.intersects(clock_rect):
		by = minf(maxf(68.0, vp_sz.y - badge_h - 68.0), clock_rect.end.y + 4.0)
		badge_rect.position = Vector2(bx, by)

	# Keep the edge marker clear of the top-right minimap
	if minimap != null and is_instance_valid(minimap) and minimap.visible:
		var mm_rect: Rect2 = minimap.get_rect()
		if mm_rect.size.x <= 1.0:
			mm_rect = Rect2(vp_sz.x - minimap_size_px - 22.0, 66.0, minimap_size_px, minimap_size_px)
		var mm_pad: Rect2 = mm_rect.grow(18.0)
		if badge_rect.intersects(mm_pad):
			if absf(dir_v.x) >= absf(dir_v.y):
				by = minf(maxf(68.0, vp_sz.y - badge_h - 68.0), mm_pad.end.y + 4.0)
			else:
				bx = maxf(28.0, mm_pad.position.x - badge_w - 4.0)
			badge_rect.position = Vector2(bx, by)

	_edge_marker_dir = dir_v
	_edge_marker_pos = badge_rect.get_center()
	_edge_marker_visible = true


func _build_chevron_pool() -> void:
	for ch: MeshInstance3D in chevron_nodes:
		if ch != null and is_instance_valid(ch):
			ch.queue_free()
	chevron_nodes.clear()

	var halo_pad_m: float = 0.88
	var quad_half_w: float = chevron_width_m * 0.5 + halo_pad_m
	var quad_half_l: float = chevron_length_m * 0.5 + halo_pad_m
	var mesh: ArrayMesh = _create_chevron_quad_mesh(quad_half_w, quad_half_l)

	var sh: Shader = ResourceLoader.load(ARROW_SHADER_PATH) as Shader
	_chevron_mat = ShaderMaterial.new()
	_chevron_mat.shader = sh
	_chevron_mat.set_shader_parameter("quad_half_size_m", Vector2(quad_half_w, quad_half_l))
	_chevron_mat.set_shader_parameter("chevron_half_width_m", chevron_width_m * 0.5)
	_chevron_mat.set_shader_parameter("chevron_half_length_m", chevron_length_m * 0.5)
	_chevron_mat.set_shader_parameter("chevron_arm_length_m", chevron_length_m * 0.42)
	_chevron_mat.set_shader_parameter("pulse_speed_hz", chevron_pulse_speed_hz)
	_chevron_mat.set_shader_parameter("anim_time", 0.0)

	for i: int in range(chevron_count):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "GuideChevron_%d" % i
		mi.mesh = mesh
		mi.material_override = _chevron_mat
		mi.set_instance_shader_parameter("arrow_index", float(i))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.sorting_offset = 0.5
		mi.visible = false
		add_child(mi)
		chevron_nodes.append(mi)


func _create_chevron_quad_mesh(quad_half_w: float, quad_half_l: float) -> ArrayMesh:
	# Pooled 2-triangle quad in the XZ plane (y = 0) with UV (0,0) at (-X,-Z) and (1,1) at (+X,+Z).
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tl: Vector3 = Vector3(-quad_half_w, 0.0, -quad_half_l)
	var tr: Vector3 = Vector3(quad_half_w, 0.0, -quad_half_l)
	var bl: Vector3 = Vector3(-quad_half_w, 0.0, quad_half_l)
	var br: Vector3 = Vector3(quad_half_w, 0.0, quad_half_l)

	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(tr)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(br)

	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(br)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(bl)

	return st.commit()


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)


func _build_gate_beam() -> void:
	if gate_beam_root != null and is_instance_valid(gate_beam_root):
		gate_beam_root.queue_free()
	gate_beam_root = Node3D.new()
	gate_beam_root.name = "NextGateLightBeam"
	gate_beam_root.visible = false
	add_child(gate_beam_root)

	var beam_mat: StandardMaterial3D = StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.vertex_color_use_as_albedo = true
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var outer_mi: MeshInstance3D = MeshInstance3D.new()
	outer_mi.name = "OuterSoftBeam"
	outer_mi.mesh = _create_tapered_beam_mesh(beam_radius_bottom_m, beam_radius_top_m, beam_height_m, 24, Color(1.0, 0.86, 0.32, 0.34), Color(1.0, 0.92, 0.58, 0.0))
	outer_mi.material_override = beam_mat
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate_beam_root.add_child(outer_mi)

	var inner_mi: MeshInstance3D = MeshInstance3D.new()
	inner_mi.name = "InnerCoreBeam"
	inner_mi.mesh = _create_tapered_beam_mesh(beam_radius_bottom_m * 0.48, beam_radius_top_m * 0.42, beam_height_m * 0.85, 18, Color(1.0, 0.95, 0.68, 0.54), Color(1.0, 0.90, 0.48, 0.0))
	inner_mi.material_override = beam_mat
	inner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate_beam_root.add_child(inner_mi)

	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.90, 0.46, 0.82)
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_beam_ring_node = MeshInstance3D.new()
	_beam_ring_node.name = "GateCrownRing"
	_beam_ring_node.mesh = _create_halo_ring_mesh(beam_ring_radius_m, beam_ring_radius_m + 0.42, 24)
	_beam_ring_node.material_override = ring_mat
	_beam_ring_node.position = Vector3(0.0, beam_ring_height_m, 0.0)
	_beam_ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate_beam_root.add_child(_beam_ring_node)


func _create_tapered_beam_mesh(r_bot: float, r_top: float, height: float, segs: int, c_bot: Color, c_top: Color) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var p00: Vector3 = Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var p10: Vector3 = Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var p01: Vector3 = Vector3(cos(a0) * r_top, height, sin(a0) * r_top)
		var p11: Vector3 = Vector3(cos(a1) * r_top, height, sin(a1) * r_top)
		_add_tri(st, p00, p10, p11, c_bot, c_bot, c_top)
		_add_tri(st, p00, p11, p01, c_bot, c_top, c_top)
	return st.commit()


func _create_halo_ring_mesh(r_in: float, r_out: float, segs: int) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col: Color = Color(1.0, 0.90, 0.46, 0.85)
	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var i0: Vector3 = Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var i1: Vector3 = Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var o0: Vector3 = Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var o1: Vector3 = Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		_add_tri(st, i0, o0, o1, col, col, col)
		_add_tri(st, i0, o1, i1, col, col, col)
	return st.commit()


func _build_hud_elements(hud_root: Control, spline_track: TrackSplineRibbon3D, arch0_pos_ws: Vector3) -> void:
	if hud_root == null:
		return

	_edge_pill_style = RoyalAtelierThemeBuilder.make_glass_box(
		RoyalAtelierThemeBuilder.GLASS_MODAL_BG,
		RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
		2,
		10,
		0.0,
		0.0,
		10
	)
	_wrong_way_style = RoyalAtelierThemeBuilder.make_glass_box(
		Color(0.24, 0.05, 0.11, 0.94),
		Color(1.0, 0.84, 0.42, 0.98),
		2,
		12,
		0.0,
		0.0,
		14
	)

	minimap = RaceMinimap.new()
	minimap.name = "RaceMinimap"
	minimap.setup(minimap_size_px, minimap_padding_px, _font_sans)
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.anchor_top = 0.0
	minimap.anchor_bottom = 0.0
	minimap.offset_left = -(minimap_size_px + 22.0)
	minimap.offset_right = -22.0
	minimap.offset_top = 66.0
	minimap.offset_bottom = 66.0 + minimap_size_px
	minimap.visible = false
	minimap.configure_track(spline_track, arch0_pos_ws)
	hud_root.add_child(minimap)

	_hud_overlay = Control.new()
	_hud_overlay.name = "RaceGuideHudOverlay"
	_hud_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_overlay.visible = false
	_hud_overlay.draw.connect(_draw_hud_overlay)
	hud_root.add_child(_hud_overlay)


func _draw_hud_overlay() -> void:
	if _hud_overlay == null or not _guide_active:
		return
	var vp_sz: Vector2 = _hud_overlay.size

	# 1. Off-screen gate edge marker (shape + arrow + distance in metres)
	if _edge_marker_visible:
		var badge_w: float = 126.0
		var badge_h: float = 42.0
		var bx: float = clampf(_edge_marker_pos.x - badge_w * 0.5, 28.0, maxf(28.0, vp_sz.x - badge_w - 28.0))
		var by: float = clampf(_edge_marker_pos.y - badge_h * 0.5, 68.0, maxf(68.0, vp_sz.y - badge_h - 68.0))
		var rect: Rect2 = Rect2(Vector2(bx, by), Vector2(badge_w, badge_h))
		_hud_overlay.draw_style_box(_edge_pill_style, rect)

		# Directional pointer triangle outside the badge pointing toward the off-screen gate
		var center_b: Vector2 = rect.get_center()
		var d_n: Vector2 = _edge_marker_dir.normalized() if _edge_marker_dir.length_squared() > 1e-4 else Vector2.RIGHT
		var p_n: Vector2 = Vector2(-d_n.y, d_n.x)
		var base_c: Vector2 = center_b + Vector2(d_n.x * (badge_w * 0.5 + 4.0), d_n.y * (badge_h * 0.5 + 4.0))
		var tip_p: Vector2 = base_c + d_n * 13.0
		var tri: PackedVector2Array = PackedVector2Array([
			tip_p,
			base_c - p_n * 8.0,
			base_c + p_n * 8.0,
		])
		_hud_overlay.draw_colored_polygon(tri, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE)
		var tri_ol: PackedVector2Array = PackedVector2Array([tri[0], tri[1], tri[2], tri[0]])
		_hud_overlay.draw_polyline(tri_ol, Color(0.08, 0.04, 0.10, 0.96), 1.6, true)

		var dist_txt: String = "%d m" % int(roundf(_edge_marker_dist_m))
		if _font_serif != null:
			_hud_overlay.draw_string(
				_font_serif,
				Vector2(bx + 8.0, by + 18.0),
				_edge_marker_label,
				HORIZONTAL_ALIGNMENT_CENTER,
				badge_w - 16.0,
				11,
				RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
			)
		if _font_sans != null:
			_hud_overlay.draw_string(
				_font_sans,
				Vector2(bx + 8.0, by + 35.0),
				dist_txt,
				HORIZONTAL_ALIGNMENT_CENTER,
				badge_w - 16.0,
				13,
				RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
			)

	# 2. Wrong-way warning banner (U-turn icon + bold text + pulse, never colour-only)
	if _wrong_way_active:
		var pulse: float = 0.5 + 0.5 * sin(_anim_time * 7.5)
		var bw: float = 340.0
		var bh: float = 72.0
		var bx2: float = (vp_sz.x - bw) * 0.5
		var by2: float = 204.0
		var w_rect: Rect2 = Rect2(Vector2(bx2, by2), Vector2(bw, bh))
		_hud_overlay.draw_style_box(_wrong_way_style, w_rect)

		# Drawn U-turn icon on the left side of the banner
		var ic: Vector2 = Vector2(bx2 + 38.0, by2 + bh * 0.5)
		var ic_col: Color = Color(1.0, 0.92, 0.56, 0.85 + pulse * 0.15)
		_hud_overlay.draw_arc(ic + Vector2(0.0, -4.0), 12.0, PI, TAU, 16, ic_col, 3.2, true)
		_hud_overlay.draw_line(ic + Vector2(12.0, -4.0), ic + Vector2(12.0, 14.0), ic_col, 3.2, true)
		_hud_overlay.draw_line(ic + Vector2(-12.0, -4.0), ic + Vector2(-12.0, 8.0), ic_col, 3.2, true)
		var u_tip: PackedVector2Array = PackedVector2Array([
			ic + Vector2(-12.0, 16.0),
			ic + Vector2(-19.0, 5.0),
			ic + Vector2(-5.0, 5.0),
		])
		_hud_overlay.draw_colored_polygon(u_tip, ic_col)

		if _font_serif != null:
			_hud_overlay.draw_string(
				_font_serif,
				Vector2(bx2 + 64.0, by2 + 34.0),
				"WRONG WAY!",
				HORIZONTAL_ALIGNMENT_LEFT,
				bw - 76.0,
				24,
				Color(1.0, 0.94, 0.72, 0.88 + pulse * 0.12)
			)
		if _font_sans != null:
			_hud_overlay.draw_string(
				_font_sans,
				Vector2(bx2 + 64.0, by2 + 56.0),
				"Turn around to face the course",
				HORIZONTAL_ALIGNMENT_LEFT,
				bw - 76.0,
				13,
				RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
			)
