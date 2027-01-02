class_name FarmAnimal
extends Node3D

## Reusable animated farm animal (goat, sheep, or hen) with anime toon shading,
## 3 curated colour variants per species usable from code, zero-foot-slide walk
## speed matching, gentle rectangle wandering, grazing/pecking/extra behaviors,
## smooth turning, ground-height/slope tracking, peer avoidance, and obstacle avoidance.
## Contains zero physics pick bodies so it never blocks clicking on 3D places.

const TOON_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"

const SPECIES_CONFIG: Dictionary = {
	"goat": {
		"glb": "res://assets/creatures/farm/goat.glb",
		"walk_speed": 0.72,
		"turn_rate": 1.95,
		"body_radius": 0.44,
		"avoid_radius": 1.05,
		"min_step_m": 1.15,
		"graze_anim": "graze",
		"extra_anim": "head_shake",
		"variants": [
			{
				"name": "cream",
				"tints": {
					"mat_coat_primary": Color(0.97, 0.93, 0.85, 1.0),
					"mat_coat_secondary": Color(0.88, 0.78, 0.66, 1.0),
					"mat_horn_hoof": Color(0.86, 0.80, 0.72, 1.0),
				},
			},
			{
				"name": "chestnut",
				"tints": {
					"mat_coat_primary": Color(0.86, 0.62, 0.42, 1.0),
					"mat_coat_secondary": Color(0.38, 0.27, 0.20, 1.0),
					"mat_horn_hoof": Color(0.64, 0.58, 0.52, 1.0),
				},
			},
			{
				"name": "silver",
				"tints": {
					"mat_coat_primary": Color(0.84, 0.86, 0.90, 1.0),
					"mat_coat_secondary": Color(0.95, 0.94, 0.90, 1.0),
					"mat_horn_hoof": Color(0.56, 0.54, 0.52, 1.0),
				},
			},
		],
	},
	"sheep": {
		"glb": "res://assets/creatures/farm/sheep.glb",
		"walk_speed": 0.56,
		"turn_rate": 1.55,
		"body_radius": 0.48,
		"avoid_radius": 1.15,
		"min_step_m": 1.10,
		"graze_anim": "graze",
		"extra_anim": "look_up",
		"variants": [
			{
				"name": "ivory",
				"tints": {
					"mat_fleece": Color(0.97, 0.95, 0.88, 1.0),
					"mat_face_legs": Color(0.88, 0.80, 0.70, 1.0),
				},
			},
			{
				"name": "suffolk",
				"tints": {
					"mat_fleece": Color(0.96, 0.94, 0.90, 1.0),
					"mat_face_legs": Color(0.30, 0.27, 0.26, 1.0),
				},
			},
			{
				"name": "oatmeal",
				"tints": {
					"mat_fleece": Color(0.85, 0.79, 0.71, 1.0),
					"mat_face_legs": Color(0.56, 0.46, 0.40, 1.0),
				},
			},
		],
	},
	"hen": {
		"glb": "res://assets/creatures/farm/hen.glb",
		"walk_speed": 0.40,
		"turn_rate": 2.75,
		"body_radius": 0.24,
		"avoid_radius": 0.62,
		"min_step_m": 0.72,
		"graze_anim": "peck",
		"extra_anim": "flap",
		"variants": [
			{
				"name": "brown",
				"tints": {
					"mat_plumage_main": Color(0.76, 0.44, 0.25, 1.0),
					"mat_plumage_ruff": Color(0.86, 0.56, 0.29, 1.0),
					"mat_plumage_accent": Color(0.36, 0.21, 0.14, 1.0),
					"mat_plumage_speckle": Color(0.68, 0.38, 0.21, 1.0),
				},
			},
			{
				"name": "speckled_white",
				"tints": {
					"mat_plumage_main": Color(0.97, 0.95, 0.90, 1.0),
					"mat_plumage_ruff": Color(0.94, 0.91, 0.85, 1.0),
					"mat_plumage_accent": Color(0.32, 0.33, 0.38, 1.0),
					"mat_plumage_speckle": Color(0.36, 0.35, 0.40, 1.0),
				},
			},
			{
				"name": "black",
				"tints": {
					"mat_plumage_main": Color(0.28, 0.30, 0.36, 1.0),
					"mat_plumage_ruff": Color(0.38, 0.42, 0.50, 1.0),
					"mat_plumage_accent": Color(0.24, 0.34, 0.42, 1.0),
					"mat_plumage_speckle": Color(0.44, 0.43, 0.48, 1.0),
				},
			},
		],
	},
}

enum BehaviorState {
	IDLE = 0,
	WALK = 1,
	GRAZE = 2,
	EXTRA = 3,
}

@export_enum("goat", "sheep", "hen") var species: String = "sheep"
@export var color_variant: int = 0
@export var wander_rect: Rect2 = Rect2(-3.0, -3.0, 6.0, 6.0)
@export var auto_start: bool = true
@export var behavior_seed: int = 101

var _model_holder: Node3D = null
var _model_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _toon_mats: Array[ShaderMaterial] = []
var _mat_base_tints: Dictionary = {} # ShaderMaterial -> Color (unlit variant tint)

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _state: BehaviorState = BehaviorState.IDLE
var _state_timer: float = 1.5
var _current_anim: String = ""
var _target_xz: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _smooth_pitch: float = 0.0
var _smooth_roll: float = 0.0
var _target_pitch: float = 0.0
var _target_roll: float = 0.0
var _current_speed: float = 0.0
var _walk_stuck_time: float = 0.0
var _last_pos_xz: Vector2 = Vector2.ZERO
var _base_ground_y: float = 0.0
var _pending_tree_sync: bool = false
var _configured_start_xz: Vector2 = Vector2.ZERO
var _last_ground_xz: Vector2 = Vector2(INF, INF)
var _last_ground_yaw: float = INF
var _ground_snapped: bool = false

var _peers: Array[FarmAnimal] = []
var _cached_group_peers: Array[FarmAnimal] = []
var _peer_cache_timer: float = 0.0
var _ground_height_fn: Callable = Callable()
var _ground_normal_fn: Callable = Callable()
var _obstacle_blocked_fn: Callable = Callable()
var _is_configured: bool = false
var _zone_id: String = ""

# Cached lighting state so calling set_color_variant later keeps active night/sunset grading
var _lighting_tint_mul: Color = Color.WHITE
var _lighting_shadow_col: Color = Color(0.68, 0.76, 0.90, 1.0)
var _lighting_shadow_depth: float = 0.44
var _lighting_rim_col: Color = Color(1.0, 0.96, 0.88, 1.0)
var _lighting_rim_int: float = 0.18
var _lighting_hemi_sky: Color = Color(0.76, 0.88, 1.0, 1.0)
var _lighting_hemi_gnd: Color = Color(0.44, 0.54, 0.36, 1.0)
var _lighting_twilight: bool = false
var _lighting_night_lift: float = 0.0
var _lighting_night_lift_col: Color = Color(0.55, 0.68, 0.96, 1.0)


static func get_variant_count(sp: String) -> int:
	var cfg: Dictionary = SPECIES_CONFIG.get(sp, {}) as Dictionary
	var vars: Array = cfg.get("variants", []) as Array
	return vars.size()


static func get_species_walk_speed(sp: String) -> float:
	var cfg: Dictionary = SPECIES_CONFIG.get(sp, SPECIES_CONFIG["sheep"]) as Dictionary
	return float(cfg.get("walk_speed", 0.56))


static func get_species_body_radius(sp: String) -> float:
	var cfg: Dictionary = SPECIES_CONFIG.get(sp, SPECIES_CONFIG["sheep"]) as Dictionary
	return float(cfg.get("body_radius", 0.44))


func _ready() -> void:
	add_to_group("farm_animals")
	_model_holder = get_node_or_null("ModelHolder") as Node3D
	if _model_holder == null:
		_model_holder = Node3D.new()
		_model_holder.name = "ModelHolder"
		add_child(_model_holder)
	if _is_configured:
		if _pending_tree_sync:
			_pending_tree_sync = false
			_apply_configured_world_pose(_configured_start_xz)
	elif auto_start:
		call_deferred("_auto_start_if_unconfigured")


func _auto_start_if_unconfigured() -> void:
	if _is_configured or not auto_start or not is_inside_tree():
		return
	_rng.seed = behavior_seed
	var start_pos: Vector3 = global_position
	_base_ground_y = start_pos.y
	var start_xz: Vector2 = Vector2(start_pos.x, start_pos.z)
	if not wander_rect.has_point(start_xz):
		wander_rect = Rect2(wander_rect.position + start_xz, wander_rect.size)
	var fwd_w: Vector3 = -global_basis.z
	if Vector2(fwd_w.x, fwd_w.z).length_squared() > 0.0001:
		_yaw = atan2(-fwd_w.x, -fwd_w.z)
	else:
		_yaw = global_rotation.y
	_load_species_model()
	_last_pos_xz = start_xz
	_snap_to_ground(1.0, true)
	_enter_state(BehaviorState.IDLE, _rng.randf_range(0.8, 2.0))


func configure(
	sp: String,
	variant_idx: int,
	zone_rect: Rect2,
	start_xz: Vector2,
	start_yaw: float,
	rng_seed: int,
	zone_id: String = "",
	peers: Array[FarmAnimal] = [],
	ground_height_fn: Callable = Callable(),
	ground_normal_fn: Callable = Callable(),
	obstacle_blocked_fn: Callable = Callable(),
	initial_state: int = -1
) -> void:
	species = sp if SPECIES_CONFIG.has(sp) else "sheep"
	color_variant = variant_idx
	wander_rect = zone_rect
	behavior_seed = rng_seed
	_zone_id = zone_id
	_peers = peers
	_ground_height_fn = ground_height_fn
	_ground_normal_fn = ground_normal_fn
	_obstacle_blocked_fn = obstacle_blocked_fn
	_is_configured = true
	_rng.seed = rng_seed

	if _model_holder == null:
		_model_holder = get_node_or_null("ModelHolder") as Node3D
		if _model_holder == null:
			_model_holder = Node3D.new()
			_model_holder.name = "ModelHolder"
			add_child(_model_holder)

	_load_species_model()

	# Clamp & validate initial position cleanly inside the safe inset rectangle
	var safe_p: Vector2 = _find_clear_spawn_xz(start_xz)
	_configured_start_xz = safe_p
	_last_pos_xz = safe_p
	_yaw = start_yaw
	if is_inside_tree():
		_base_ground_y = global_position.y
		_pending_tree_sync = false
		_apply_configured_world_pose(safe_p)
	else:
		_base_ground_y = position.y
		position = Vector3(safe_p.x, _sample_ground_y(safe_p.x, safe_p.y), safe_p.y)
		rotation = Vector3(0.0, _yaw, 0.0)
		_pending_tree_sync = true

	# Stagger initial behavior so the flock looks immediately alive!
	var init_st: BehaviorState
	if initial_state >= 0 and initial_state <= int(BehaviorState.EXTRA):
		init_st = initial_state as BehaviorState
	else:
		var r: float = _rng.randf()
		if r < 0.42:
			init_st = BehaviorState.WALK
		elif r < 0.78:
			init_st = BehaviorState.GRAZE
		else:
			init_st = BehaviorState.IDLE

	if init_st == BehaviorState.WALK:
		_pick_next_target()
		_enter_state(BehaviorState.WALK, _rng.randf_range(2.5, 5.5))
	elif init_st == BehaviorState.GRAZE:
		_enter_state(BehaviorState.GRAZE, _rng.randf_range(2.2, 4.0))
	elif init_st == BehaviorState.EXTRA:
		_enter_state(BehaviorState.EXTRA, _get_anim_length(String(_cfg()["extra_anim"]), 1.6))
	else:
		_enter_state(BehaviorState.IDLE, _rng.randf_range(1.0, 2.4))

	# Randomize initial animation phase slightly so peers never bob in robotic unison
	if _anim_player != null and not _current_anim.is_empty() and _anim_player.has_animation(_current_anim):
		var alen: float = _anim_player.get_animation(_current_anim).length
		if alen > 0.1:
			_anim_player.seek(_rng.randf() * alen * 0.75, true)


func set_peers(peers: Array[FarmAnimal]) -> void:
	_peers = peers


func get_species() -> String:
	return species


func get_zone_id() -> String:
	return _zone_id


func get_color_variant() -> int:
	return color_variant


func get_behavior_state() -> BehaviorState:
	return _state


func get_current_animation_name() -> String:
	return _current_anim


func get_animation_names() -> PackedStringArray:
	if _anim_player == null:
		return PackedStringArray()
	return _anim_player.get_animation_list()


func get_walk_speed() -> float:
	return float(_cfg()["walk_speed"])


func get_body_radius() -> float:
	return float(_cfg()["body_radius"])


func get_triangle_count() -> int:
	if _model_root == null:
		return 0
	return _count_tris_recursive(_model_root)


func set_color_variant(variant_idx: int) -> void:
	var vars: Array = _cfg()["variants"] as Array
	if vars.is_empty():
		return
	color_variant = posmod(variant_idx, vars.size())
	_apply_variant_tints()
	_sync_material_lighting()


func set_color_variant_by_name(vname: String) -> bool:
	var vars: Array = _cfg()["variants"] as Array
	for i: int in range(vars.size()):
		if String((vars[i] as Dictionary).get("name", "")) == vname:
			set_color_variant(i)
			return true
	return false


func apply_castle_lighting(
	preset_id: String,
	shadow_col: Color,
	shadow_depth: float,
	rim_col: Color,
	rim_intensity: float,
	hemi_sky: Color,
	hemi_ground: Color,
	is_twilight: bool
) -> void:
	var pid: String = preset_id.to_lower()
	var is_moonlit: bool = pid.contains("moon")
	var is_sunset: bool = pid.contains("sunset")

	_lighting_shadow_col = shadow_col
	_lighting_shadow_depth = 0.42 if is_moonlit else (0.50 if is_twilight else (0.48 if is_sunset else clampf(shadow_depth * 0.90, 0.36, 0.50)))
	_lighting_rim_col = Color(0.76, 0.88, 1.0, 1.0) if is_moonlit else rim_col
	_lighting_rim_int = 0.34 if is_moonlit else (0.24 if is_twilight else clampf(rim_intensity * 0.55, 0.12, 0.28))
	_lighting_hemi_sky = Color(0.46, 0.60, 0.92, 1.0) if is_moonlit else hemi_sky
	_lighting_hemi_gnd = Color(0.24, 0.32, 0.52, 1.0) if is_moonlit else hemi_ground
	_lighting_twilight = is_twilight

	if is_moonlit:
		# Cool silver-moonlit grading while keeping coats/fleece/feathers clearly readable against dark grass!
		_lighting_tint_mul = Color(0.82, 0.88, 1.06, 1.0)
		_lighting_night_lift = 0.115
		_lighting_night_lift_col = Color(0.68, 0.80, 1.0, 1.0)
	elif is_twilight:
		_lighting_tint_mul = Color(0.90, 0.86, 0.98, 1.0)
		_lighting_night_lift = 0.035
		_lighting_night_lift_col = Color(0.76, 0.74, 0.95, 1.0)
	elif is_sunset:
		_lighting_tint_mul = Color(1.04, 0.97, 0.94, 1.0)
		_lighting_night_lift = 0.0
	else:
		_lighting_tint_mul = Color.WHITE
		_lighting_night_lift = 0.0

	_sync_material_lighting()


func _process(delta: float) -> void:
	if _model_root == null or not is_inside_tree():
		return
	var dt: float = minf(delta, 0.08)
	if dt <= 0.0:
		return

	if _peers.is_empty() and _peer_cache_timer > 0.0:
		_peer_cache_timer -= dt

	_state_timer -= dt
	match _state:
		BehaviorState.IDLE:
			_current_speed = 0.0
			if _state_timer <= 0.0:
				_choose_next_behavior_after_pause()
		BehaviorState.GRAZE:
			_current_speed = 0.0
			if _state_timer <= 0.0:
				_choose_next_behavior_after_pause()
		BehaviorState.EXTRA:
			_current_speed = 0.0
			if _state_timer <= 0.0:
				_choose_next_behavior_after_pause()
		BehaviorState.WALK:
			_step_walk(dt)

	_snap_to_ground(minf(1.0, dt * 8.0))


func _choose_next_behavior_after_pause() -> void:
	var roll: float = _rng.randf()
	if _state == BehaviorState.IDLE:
		if roll < 0.56:
			_pick_next_target()
			_enter_state(BehaviorState.WALK, _rng.randf_range(3.0, 6.5))
		elif roll < 0.86:
			var graze_len: float = _get_anim_length(String(_cfg()["graze_anim"]), 2.8)
			_enter_state(BehaviorState.GRAZE, graze_len * _rng.randf_range(1.0, 1.6))
		else:
			var extra_len: float = _get_anim_length(String(_cfg()["extra_anim"]), 1.6)
			_enter_state(BehaviorState.EXTRA, extra_len)
	elif _state == BehaviorState.GRAZE:
		if roll < 0.65:
			_pick_next_target()
			_enter_state(BehaviorState.WALK, _rng.randf_range(3.0, 6.5))
		elif roll < 0.85:
			var extra_len: float = _get_anim_length(String(_cfg()["extra_anim"]), 1.6)
			_enter_state(BehaviorState.EXTRA, extra_len)
		else:
			_enter_state(BehaviorState.IDLE, _rng.randf_range(1.2, 2.5))
	else:
		if roll < 0.62:
			_pick_next_target()
			_enter_state(BehaviorState.WALK, _rng.randf_range(3.0, 6.5))
		else:
			var graze_len: float = _get_anim_length(String(_cfg()["graze_anim"]), 2.8)
			_enter_state(BehaviorState.GRAZE, graze_len * _rng.randf_range(1.0, 1.4))


func _enter_state(next_state: BehaviorState, duration: float) -> void:
	_state = next_state
	_state_timer = maxf(0.4, duration)
	_walk_stuck_time = 0.0
	var anim_name: String = "idle"
	match next_state:
		BehaviorState.IDLE:
			anim_name = "idle"
		BehaviorState.WALK:
			anim_name = "walk"
		BehaviorState.GRAZE:
			anim_name = String(_cfg()["graze_anim"])
		BehaviorState.EXTRA:
			anim_name = String(_cfg()["extra_anim"])
	_play_anim(anim_name, 0.28)


func _play_anim(anim_name: String, blend_sec: float = 0.25) -> void:
	if _anim_player == null:
		return
	var target: String = anim_name if _anim_player.has_animation(anim_name) else "idle"
	if not _anim_player.has_animation(target):
		return
	if _current_anim == target and _anim_player.is_playing():
		return
	_current_anim = target
	_anim_player.speed_scale = 1.0
	_anim_player.play(target, blend_sec)


func _step_walk(dt: float) -> void:
	var cfg: Dictionary = _cfg()
	var walk_spd: float = float(cfg["walk_speed"])
	var turn_rate: float = float(cfg["turn_rate"])
	var body_r: float = float(cfg["body_radius"])
	var avoid_r: float = float(cfg["avoid_radius"])

	var pos_xz: Vector2 = Vector2(global_position.x, global_position.z)
	var to_tgt: Vector2 = _target_xz - pos_xz
	var dist_to_tgt: float = to_tgt.length()

	if dist_to_tgt < 0.22 or _state_timer <= 0.0:
		# Arrived smoothly: transition to grazing or brief idle!
		if _rng.randf() < 0.64:
			var graze_len: float = _get_anim_length(String(cfg["graze_anim"]), 2.8)
			_enter_state(BehaviorState.GRAZE, graze_len * _rng.randf_range(1.0, 1.5))
		elif _rng.randf() < 0.35:
			var extra_len: float = _get_anim_length(String(cfg["extra_anim"]), 1.6)
			_enter_state(BehaviorState.EXTRA, extra_len)
		else:
			_enter_state(BehaviorState.IDLE, _rng.randf_range(1.1, 2.4))
		return

	var desired_dir: Vector2 = to_tgt / maxf(dist_to_tgt, 0.001)

	# Smooth social avoidance from all peer FarmAnimals
	var sep_vec: Vector2 = Vector2.ZERO
	var peer_list: Array[FarmAnimal] = _get_peer_list()
	for peer: FarmAnimal in peer_list:
		if peer == self or not is_instance_valid(peer) or not peer.is_inside_tree():
			continue
		var delta_p: Vector2 = pos_xz - Vector2(peer.global_position.x, peer.global_position.z)
		var d_p: float = delta_p.length()
		var min_sep: float = maxf(avoid_r, body_r + peer.get_body_radius() + 0.38)
		if d_p < min_sep and d_p > 0.001:
			var push_w: float = (min_sep - d_p) / min_sep
			sep_vec += (delta_p / d_p) * (push_w * 2.2)

	# Gentle soft repulsion from wander rectangle edges so turns start smoothly before the border
	var safe_r: Rect2 = _get_safe_rect()
	var edge_buf: float = 0.35
	if pos_xz.x < safe_r.position.x + edge_buf:
		sep_vec.x += (safe_r.position.x + edge_buf - pos_xz.x) / edge_buf * 1.4
	elif pos_xz.x > safe_r.end.x - edge_buf:
		sep_vec.x -= (pos_xz.x - (safe_r.end.x - edge_buf)) / edge_buf * 1.4
	if pos_xz.y < safe_r.position.y + edge_buf:
		sep_vec.y += (safe_r.position.y + edge_buf - pos_xz.y) / edge_buf * 1.4
	elif pos_xz.y > safe_r.end.y - edge_buf:
		sep_vec.y -= (pos_xz.y - (safe_r.end.y - edge_buf)) / edge_buf * 1.4

	var steer_dir: Vector2 = (desired_dir + sep_vec).normalized()
	if steer_dir.length_squared() < 0.01:
		steer_dir = desired_dir

	# Short lookahead obstacle steering so animals curve smoothly around static obstacles
	var probe_dist: float = maxf(0.30, body_r * 0.85)
	if _is_point_blocked(_clamp_to_safe_rect(pos_xz + steer_dir * probe_dist), body_r):
		for ang_deg: float in [35.0, -35.0, 70.0, -70.0, 110.0, -110.0, 150.0, -150.0, 180.0]:
			var cand_dir: Vector2 = steer_dir.rotated(deg_to_rad(ang_deg))
			var probe_pt: Vector2 = pos_xz + cand_dir * probe_dist
			if safe_r.has_point(probe_pt) and not _is_point_blocked(probe_pt, body_r):
				steer_dir = cand_dir
				break

	# Local -Z is Godot forward -> heading (-sin(yaw), -cos(yaw)) -> yaw = atan2(-dir.x, -dir.y)
	var desired_yaw: float = atan2(-steer_dir.x, -steer_dir.y)
	var yaw_diff: float = wrapf(desired_yaw - _yaw, -PI, PI)
	var max_turn: float = turn_rate * dt
	var turn_step: float = clampf(yaw_diff, -max_turn, max_turn)
	_yaw = wrapf(_yaw + turn_step, -PI, PI)
	var rem_yaw_diff: float = wrapf(desired_yaw - _yaw, -PI, PI)

	var fwd_xz: Vector2 = Vector2(-sin(_yaw), -cos(_yaw))
	# Drop forward speed to 0 during sharp turns so animals pivot cleanly without stepping into obstacles/peers
	var align_factor: float = clampf((cos(rem_yaw_diff) - 0.15) / 0.85, 0.0, 1.0)
	var step_speed: float = walk_spd * align_factor
	var candidate_xz: Vector2 = _clamp_to_safe_rect(pos_xz + fwd_xz * (step_speed * dt))

	var step_blocked: bool = false
	if step_speed > 0.001:
		if _is_point_blocked(candidate_xz, body_r):
			step_blocked = true
		else:
			for peer2: FarmAnimal in peer_list:
				if peer2 == self or not is_instance_valid(peer2) or not peer2.is_inside_tree():
					continue
				var p2_xz: Vector2 = Vector2(peer2.global_position.x, peer2.global_position.z)
				var hard_min: float = body_r + peer2.get_body_radius() + 0.14
				var cur_d: float = pos_xz.distance_to(p2_xz)
				var next_d: float = candidate_xz.distance_to(p2_xz)
				if next_d < hard_min and next_d < cur_d:
					step_blocked = true
					break

	if step_blocked:
		candidate_xz = pos_xz
		_current_speed = 0.0
		if absf(rem_yaw_diff) < 0.7:
			_pick_next_target()
		_walk_stuck_time += dt
		if _anim_player != null and _current_anim == "walk":
			_anim_player.speed_scale = 0.45
		if _walk_stuck_time > 1.2:
			_pick_next_target()
			_enter_state(BehaviorState.IDLE, _rng.randf_range(0.6, 1.2))
		return

	var moved_m: float = candidate_xz.distance_to(pos_xz)
	_current_speed = moved_m / maxf(dt, 0.0001)
	global_position.x = candidate_xz.x
	global_position.z = candidate_xz.y

	# Lock walk animation speed_scale 1:1 with actual ground velocity (or gentle pivot speed when turning in place)
	if _anim_player != null and _current_anim == "walk":
		var turn_ratio: float = absf(turn_step) / maxf(max_turn, 0.0001)
		var anim_ratio: float = maxf(_current_speed / maxf(walk_spd, 0.05), turn_ratio * 0.45)
		_anim_player.speed_scale = clampf(anim_ratio, 0.35, 1.15)

	var is_pivoting: bool = align_factor < 0.15 and absf(rem_yaw_diff) > 0.2
	if moved_m < walk_spd * dt * 0.15 and not is_pivoting:
		_walk_stuck_time += dt
		if _walk_stuck_time > 0.65:
			_pick_next_target()
			_walk_stuck_time = 0.0
	else:
		_walk_stuck_time = 0.0
	_last_pos_xz = candidate_xz


func _pick_next_target() -> void:
	var cfg: Dictionary = _cfg()
	var body_r: float = float(cfg["body_radius"])
	var min_step: float = float(cfg["min_step_m"])
	var safe_r: Rect2 = _get_safe_rect()
	var cur_xz: Vector2 = _get_current_xz()
	var peer_list: Array[FarmAnimal] = _get_peer_list()

	var best_pt: Vector2 = cur_xz
	var best_score: float = -1e9
	for _attempt: int in range(18):
		var cand: Vector2 = Vector2(
			_rng.randf_range(safe_r.position.x, safe_r.end.x),
			_rng.randf_range(safe_r.position.y, safe_r.end.y)
		)
		if _is_point_blocked(cand, body_r + 0.08):
			continue
		var mid_pt: Vector2 = (cur_xz + cand) * 0.5
		if _is_point_blocked(mid_pt, body_r):
			continue
		var d_cur: float = cand.distance_to(cur_xz)
		var min_peer_d: float = 99.0
		var path_peer_penalty: float = 0.0
		for p_a: FarmAnimal in peer_list:
			if p_a == self or not is_instance_valid(p_a) or not p_a.is_inside_tree():
				continue
			var p_xz: Vector2 = Vector2(p_a.global_position.x, p_a.global_position.z)
			min_peer_d = minf(min_peer_d, cand.distance_to(p_xz))
			var seg_d: float = p_xz.distance_to(Geometry2D.get_closest_point_to_segment(p_xz, cur_xz, cand))
			var hard_min: float = body_r + p_a.get_body_radius() + 0.14
			if seg_d < hard_min:
				path_peer_penalty += 3.0
		var score: float = minf(min_peer_d, 2.5) * 2.0 + (1.2 if d_cur >= min_step else d_cur * 0.5) - path_peer_penalty
		if score > best_score:
			best_score = score
			best_pt = cand
	if best_score <= -1e8:
		var ctr: Vector2 = safe_r.get_center()
		if not _is_point_blocked(ctr, body_r):
			best_pt = ctr
		elif not _is_point_blocked(cur_xz, body_r):
			best_pt = cur_xz
	_target_xz = best_pt


func _get_current_xz() -> Vector2:
	if is_inside_tree():
		return Vector2(global_position.x, global_position.z)
	return _configured_start_xz


func _get_peer_list() -> Array[FarmAnimal]:
	if not _peers.is_empty():
		return _peers
	if not is_inside_tree():
		return _cached_group_peers
	if _peer_cache_timer <= 0.0:
		_peer_cache_timer = 0.5
		_cached_group_peers.clear()
		for n: Node in get_tree().get_nodes_in_group("farm_animals"):
			if n is FarmAnimal:
				_cached_group_peers.append(n as FarmAnimal)
	return _cached_group_peers


func _find_clear_spawn_xz(start_xz: Vector2) -> Vector2:
	var body_r: float = get_body_radius()
	var safe_r: Rect2 = _get_safe_rect()
	var base_p: Vector2 = _clamp_to_safe_rect(start_xz)
	if _is_spawn_clear(base_p, body_r):
		return base_p
	for ring: int in range(1, 5):
		var rad: float = float(ring) * 0.35
		for k: int in range(8):
			var ang: float = float(k) * (TAU / 8.0)
			var cand: Vector2 = _clamp_to_safe_rect(base_p + Vector2(cos(ang), sin(ang)) * rad)
			if _is_spawn_clear(cand, body_r):
				return cand
	for _i: int in range(16):
		var cand2: Vector2 = Vector2(
			_rng.randf_range(safe_r.position.x, safe_r.end.x),
			_rng.randf_range(safe_r.position.y, safe_r.end.y)
		)
		if _is_spawn_clear(cand2, body_r):
			return cand2
	return base_p


func _is_spawn_clear(p: Vector2, body_r: float) -> bool:
	if _is_point_blocked(p, body_r):
		return false
	for peer: FarmAnimal in _get_peer_list():
		if peer == self or not is_instance_valid(peer) or not peer.is_inside_tree():
			continue
		var hard_min: float = body_r + peer.get_body_radius() + 0.14
		if p.distance_to(Vector2(peer.global_position.x, peer.global_position.z)) < hard_min:
			return false
	return true


func _apply_configured_world_pose(p_xz: Vector2) -> void:
	global_position = Vector3(p_xz.x, _sample_ground_y(p_xz.x, p_xz.y), p_xz.y)
	global_rotation = Vector3(0.0, _yaw, 0.0)
	_snap_to_ground(1.0, true)


func _get_safe_rect() -> Rect2:
	var inset: float = get_body_radius() + 0.14
	var w: float = maxf(0.20, wander_rect.size.x - inset * 2.0)
	var h: float = maxf(0.20, wander_rect.size.y - inset * 2.0)
	var cx: float = wander_rect.position.x + wander_rect.size.x * 0.5
	var cz: float = wander_rect.position.y + wander_rect.size.y * 0.5
	return Rect2(cx - w * 0.5, cz - h * 0.5, w, h)


func _clamp_to_safe_rect(p: Vector2) -> Vector2:
	var sr: Rect2 = _get_safe_rect()
	return Vector2(clampf(p.x, sr.position.x, sr.end.x), clampf(p.y, sr.position.y, sr.end.y))


func _is_point_blocked(p: Vector2, rad: float) -> bool:
	if _obstacle_blocked_fn.is_valid():
		return bool(_obstacle_blocked_fn.call(p.x, p.y, rad))
	return false


func _sample_ground_y(x: float, z: float) -> float:
	if _ground_height_fn.is_valid():
		return float(_ground_height_fn.call(x, z))
	return _base_ground_y


func _sample_ground_normal(x: float, z: float) -> Vector3:
	if _ground_normal_fn.is_valid():
		return (_ground_normal_fn.call(x, z) as Vector3).normalized()
	return Vector3.UP


func _snap_to_ground(slope_blend: float, force: bool = false) -> void:
	if not is_inside_tree():
		return
	var x: float = global_position.x
	var z: float = global_position.z
	var pos_xz: Vector2 = Vector2(x, z)
	var moved_xz: bool = pos_xz.distance_squared_to(_last_ground_xz) > 1e-6
	var turned_yaw: bool = absf(_yaw - _last_ground_yaw) > 1e-4

	if force or not _ground_snapped or moved_xz or turned_yaw:
		if force or not _ground_snapped or moved_xz:
			global_position.y = _sample_ground_y(x, z)
		var nrm: Vector3 = _sample_ground_normal(x, z)
		# Project terrain normal into animal's world forward (-Z) and right (+X) axes
		# R_y(yaw)*R_x(pitch)*R_z(roll)*UP has fwd dot = -sin(pitch) and rt dot = -sin(roll)
		var fwd: Vector3 = Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var rt: Vector3 = Vector3(cos(_yaw), 0.0, -sin(_yaw))
		_target_pitch = clampf(asin(clampf(-nrm.dot(fwd), -0.45, 0.45)), -0.24, 0.24)
		_target_roll = clampf(asin(clampf(-nrm.dot(rt), -0.45, 0.45)), -0.22, 0.22)
		_last_ground_xz = pos_xz
		_last_ground_yaw = _yaw
		_ground_snapped = true
	elif absf(_smooth_pitch - _target_pitch) < 0.0005 and absf(_smooth_roll - _target_roll) < 0.0005:
		return

	_smooth_pitch = lerpf(_smooth_pitch, _target_pitch, slope_blend)
	_smooth_roll = lerpf(_smooth_roll, _target_roll, slope_blend)
	global_rotation = Vector3(_smooth_pitch, _yaw, _smooth_roll)


func _load_species_model() -> void:
	if _model_root != null and is_instance_valid(_model_root):
		if _model_root.get_parent() != null:
			_model_root.get_parent().remove_child(_model_root)
		_model_root.queue_free()
		_model_root = null
	_anim_player = null
	_toon_mats.clear()
	_mat_base_tints.clear()
	_current_anim = ""

	var cfg: Dictionary = _cfg()
	var glb_path: String = String(cfg["glb"])
	if not ResourceLoader.exists(glb_path):
		push_error("[FarmAnimal] Missing GLB for species '%s' at %s" % [species, glb_path])
		return
	var packed: PackedScene = ResourceLoader.load(glb_path) as PackedScene
	if packed == null:
		push_error("[FarmAnimal] Failed to load PackedScene from %s" % glb_path)
		return

	_model_root = packed.instantiate() as Node3D
	if _model_root == null:
		return
	_model_root.name = "SpeciesModel_%s" % species
	_model_holder.add_child(_model_root)

	_anim_player = _find_anim_player(_model_root)
	if _anim_player != null:
		# Ensure every looping animation is set to LOOP_LINEAR cleanly!
		for aname: StringName in _anim_player.get_animation_list():
			var anim: Animation = _anim_player.get_animation(aname)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR

	_bind_toon_materials(_model_root)
	_apply_variant_tints()
	_sync_material_lighting()


func _bind_toon_materials(node: Node) -> void:
	var toon_sh: Shader = ResourceLoader.load(TOON_SHADER_PATH) as Shader if ResourceLoader.exists(TOON_SHADER_PATH) else null
	if toon_sh == null:
		return
	_bind_toon_recursive(node, toon_sh)


func _bind_toon_recursive(node: Node, toon_sh: Shader) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var orig: Material = mi.mesh.surface_get_material(s)
				var mname: String = orig.resource_name if orig != null else ""
				var sm: ShaderMaterial = ShaderMaterial.new()
				sm.shader = toon_sh
				sm.set_meta("mat_name", mname)
				sm.set_shader_parameter("use_vertex_color", true)
				sm.set_shader_parameter("disable_ground_contact_ao", true)
				sm.set_shader_parameter("base_tint", Color.WHITE)
				sm.set_shader_parameter("cel_threshold", -0.08)
				sm.set_shader_parameter("cel_softness", 0.16)
				sm.set_shader_parameter("form_wrap_strength", 0.46)
				sm.set_shader_parameter("hemi_strength", 0.52)
				sm.set_shader_parameter("velvet_sheen", 0.14 if mname == "mat_fleece" else (0.42 if mname == "mat_eye" else 0.04))
				sm.set_shader_parameter("terminator_glow", 0.10 if mname != "mat_eye" else 0.0)
				sm.set_shader_parameter("shade_tint", 0.24)
				sm.set_shader_parameter("painterly_dapple_strength", 0.05 if mname != "mat_eye" else 0.0)
				mi.set_surface_override_material(s, sm)
				_toon_mats.append(sm)
				_mat_base_tints[sm] = Color.WHITE
	for ch: Node in node.get_children():
		_bind_toon_recursive(ch, toon_sh)


func _apply_variant_tints() -> void:
	var vars: Array = _cfg()["variants"] as Array
	if vars.is_empty():
		return
	var vidx: int = posmod(color_variant, vars.size())
	var tints: Dictionary = (vars[vidx] as Dictionary).get("tints", {}) as Dictionary
	for sm: ShaderMaterial in _toon_mats:
		if sm == null or not is_instance_valid(sm):
			continue
		var mname: String = String(sm.get_meta("mat_name", ""))
		var base_c: Color = tints.get(mname, Color.WHITE) as Color
		_mat_base_tints[sm] = base_c


func _sync_material_lighting() -> void:
	for sm: ShaderMaterial in _toon_mats:
		if sm == null or not is_instance_valid(sm):
			continue
		var mname: String = String(sm.get_meta("mat_name", ""))
		var base_c: Color = _mat_base_tints.get(sm, Color.WHITE) as Color
		var lit_c: Color = Color(
			minf(1.08, base_c.r * _lighting_tint_mul.r),
			minf(1.08, base_c.g * _lighting_tint_mul.g),
			minf(1.08, base_c.b * _lighting_tint_mul.b),
			base_c.a
		)
		sm.set_shader_parameter("base_tint", lit_c)
		sm.set_shader_parameter("shadow_color", _lighting_shadow_col)
		sm.set_shader_parameter("shadow_depth", 0.22 if mname == "mat_eye" else _lighting_shadow_depth)
		sm.set_shader_parameter("rim_color", _lighting_rim_col)
		sm.set_shader_parameter("backlight_rim_color", _lighting_rim_col)
		sm.set_shader_parameter("backlight_rim_intensity", 0.08 if mname == "mat_eye" else _lighting_rim_int)
		sm.set_shader_parameter("hemi_sky_color", _lighting_hemi_sky)
		sm.set_shader_parameter("hemi_ground_color", _lighting_hemi_gnd)
		sm.set_shader_parameter("theatrical_twilight_mode", _lighting_twilight)
		# Gentle moonlight readability floor at night (never glows neon, just keeps silhouette & fleece legible!)
		var emit_e: float = _lighting_night_lift * (0.35 if mname == "mat_eye" else 1.0)
		sm.set_shader_parameter("self_emission_color", Color(
			lit_c.r * _lighting_night_lift_col.r,
			lit_c.g * _lighting_night_lift_col.g,
			lit_c.b * _lighting_night_lift_col.b,
			1.0
		))
		sm.set_shader_parameter("self_emission_energy", emit_e)


func _cfg() -> Dictionary:
	return SPECIES_CONFIG.get(species, SPECIES_CONFIG["sheep"]) as Dictionary


func _get_anim_length(anim_name: String, fallback: float) -> float:
	if _anim_player != null and _anim_player.has_animation(anim_name):
		return maxf(0.4, _anim_player.get_animation(anim_name).length)
	return fallback


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch: Node in node.get_children():
		var found: AnimationPlayer = _find_anim_player(ch)
		if found != null:
			return found
	return null


func _count_tris_recursive(node: Node) -> int:
	var tot: int = 0
	if node is MeshInstance3D:
		var m: Mesh = (node as MeshInstance3D).mesh
		if m != null:
			for s: int in range(m.get_surface_count()):
				var arr: Array = m.surface_get_arrays(s)
				var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				if not idxs.is_empty():
					tot += idxs.size() / 3
				else:
					tot += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	for ch: Node in node.get_children():
		tot += _count_tris_recursive(ch)
	return tot
