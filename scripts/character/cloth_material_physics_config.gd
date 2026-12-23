@tool
class_name ClothMaterialPhysicsConfig
extends Resource

## First-class Editor-tunable Option W1-GPU + W3 Hybrid Continuum Cloth Material Physics Configuration.
## Organizes all 6 FabricMaterialClass presets into Inspector @export_group blocks
## with live emit_changed() hot-reload and runtime user:// override persistence.

const DEFAULT_TRES_PATH: String = "res://data/physics/cloth_material_physics_config.tres"
const USER_OVERRIDE_JSON: String = "user://cloth_physics_overrides.json"

# =============================================================================
# 1. Silk Poplin (FabricMaterialClass.SILK_POPLIN = 0) — Alt 3 Silk Pennant & Tight Leg-Wrap
# =============================================================================
@export_group("1. Silk Poplin")
@export_range(0.1, 3.0, 0.01) var silk_mass_density: float = 0.18:
	set(v): silk_mass_density = v; emit_changed()
@export_range(0.05, 0.98, 0.01) var silk_bending_stiffness: float = 0.18:
	set(v): silk_bending_stiffness = v; emit_changed()
@export_range(0.05, 0.85, 0.01) var silk_air_drag: float = 0.22:
	set(v): silk_air_drag = v; emit_changed()
@export_range(0.1, 2.0, 0.01) var silk_gravity_scale: float = 0.82:
	set(v): silk_gravity_scale = v; emit_changed()
@export_range(5.0, 80.0, 0.5) var silk_max_swing_deg: float = 64.0:
	set(v): silk_max_swing_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var silk_hoop_memory: float = 0.22:
	set(v): silk_hoop_memory = v; emit_changed()
@export_range(0.002, 0.025, 0.0005) var silk_shell_thickness_m: float = 0.0080:
	set(v): silk_shell_thickness_m = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var silk_compliance: float = 0.84:
	set(v): silk_compliance = v; emit_changed()
@export_range(0.0, 2.0, 0.01) var silk_gpu_flutter_scale: float = 0.95:
	set(v): silk_gpu_flutter_scale = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var silk_drag_coeff: float = 1.68:
	set(v): silk_drag_coeff = v; emit_changed()
@export_range(0.1, 3.0, 0.02) var silk_lift_coeff: float = 1.30:
	set(v): silk_lift_coeff = v; emit_changed()
@export_range(0.0005, 0.25, 0.0005) var silk_bend_compliance: float = 0.0480:
	set(v): silk_bend_compliance = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var silk_wave_k: float = 14.5:
	set(v): silk_wave_k = v; emit_changed()
@export_range(2.0, 32.0, 0.2) var silk_wave_omega: float = 24.5:
	set(v): silk_wave_omega = v; emit_changed()
@export_range(0.0, 1.2, 0.02) var silk_vortex_amp: float = 0.64:
	set(v): silk_vortex_amp = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var silk_multi_harmonic: float = 0.56:
	set(v): silk_multi_harmonic = v; emit_changed()
@export_range(0.0, 4.0, 0.05) var silk_spanwise_twist: float = 2.60:
	set(v): silk_spanwise_twist = v; emit_changed()
@export_range(0.0, 0.8, 0.02) var silk_hem_ripple_amp: float = 0.38:
	set(v): silk_hem_ripple_amp = v; emit_changed()
@export_range(0.0, 12.0, 1.0) var silk_hem_flute_count: float = 8.0:
	set(v): silk_hem_flute_count = v; emit_changed()
@export_range(-25.0, 30.0, 0.5) var silk_max_elev_deg: float = -2.0:
	set(v): silk_max_elev_deg = v; emit_changed()
@export_range(0, 1, 1) var silk_lattice_res_tier: float = 1.0:
	set(v): silk_lattice_res_tier = v; emit_changed()

# =============================================================================
# 2. Royal Brocade (FabricMaterialClass.ROYAL_BROCADE = 1) — Alt 1 Balanced Tailored Couture
# =============================================================================
@export_group("2. Royal Brocade")
@export_range(0.1, 3.0, 0.01) var brocade_mass_density: float = 0.26:
	set(v): brocade_mass_density = v; emit_changed()
@export_range(0.05, 0.98, 0.01) var brocade_bending_stiffness: float = 0.45:
	set(v): brocade_bending_stiffness = v; emit_changed()
@export_range(0.05, 0.85, 0.01) var brocade_air_drag: float = 0.30:
	set(v): brocade_air_drag = v; emit_changed()
@export_range(0.1, 2.0, 0.01) var brocade_gravity_scale: float = 0.96:
	set(v): brocade_gravity_scale = v; emit_changed()
@export_range(5.0, 80.0, 0.5) var brocade_max_swing_deg: float = 58.0:
	set(v): brocade_max_swing_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var brocade_hoop_memory: float = 0.62:
	set(v): brocade_hoop_memory = v; emit_changed()
@export_range(0.002, 0.025, 0.0005) var brocade_shell_thickness_m: float = 0.0120:
	set(v): brocade_shell_thickness_m = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var brocade_compliance: float = 0.35:
	set(v): brocade_compliance = v; emit_changed()
@export_range(0.0, 2.0, 0.01) var brocade_gpu_flutter_scale: float = 0.58:
	set(v): brocade_gpu_flutter_scale = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var brocade_drag_coeff: float = 1.42:
	set(v): brocade_drag_coeff = v; emit_changed()
@export_range(0.1, 3.0, 0.02) var brocade_lift_coeff: float = 1.15:
	set(v): brocade_lift_coeff = v; emit_changed()
@export_range(0.0005, 0.25, 0.0005) var brocade_bend_compliance: float = 0.0180:
	set(v): brocade_bend_compliance = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var brocade_wave_k: float = 8.4:
	set(v): brocade_wave_k = v; emit_changed()
@export_range(2.0, 32.0, 0.2) var brocade_wave_omega: float = 14.2:
	set(v): brocade_wave_omega = v; emit_changed()
@export_range(0.0, 1.2, 0.02) var brocade_vortex_amp: float = 0.44:
	set(v): brocade_vortex_amp = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var brocade_multi_harmonic: float = 0.34:
	set(v): brocade_multi_harmonic = v; emit_changed()
@export_range(0.0, 4.0, 0.05) var brocade_spanwise_twist: float = 1.40:
	set(v): brocade_spanwise_twist = v; emit_changed()
@export_range(0.0, 0.8, 0.02) var brocade_hem_ripple_amp: float = 0.22:
	set(v): brocade_hem_ripple_amp = v; emit_changed()
@export_range(0.0, 12.0, 1.0) var brocade_hem_flute_count: float = 5.0:
	set(v): brocade_hem_flute_count = v; emit_changed()
@export_range(-25.0, 30.0, 0.5) var brocade_max_elev_deg: float = -6.0:
	set(v): brocade_max_elev_deg = v; emit_changed()
@export_range(0, 1, 1) var brocade_lattice_res_tier: float = 0.0:
	set(v): brocade_lattice_res_tier = v; emit_changed()

# =============================================================================
# 3. Plush Velvet Drape (FabricMaterialClass.PLUSH_VELVET_DRAPE = 2) — Alt 4 Heavy Royal Velvet
# =============================================================================
@export_group("3. Plush Velvet Drape")
@export_range(0.1, 3.0, 0.01) var velvet_mass_density: float = 0.44:
	set(v): velvet_mass_density = v; emit_changed()
@export_range(0.05, 0.98, 0.01) var velvet_bending_stiffness: float = 0.68:
	set(v): velvet_bending_stiffness = v; emit_changed()
@export_range(0.05, 0.85, 0.01) var velvet_air_drag: float = 0.48:
	set(v): velvet_air_drag = v; emit_changed()
@export_range(0.1, 2.0, 0.01) var velvet_gravity_scale: float = 1.02:
	set(v): velvet_gravity_scale = v; emit_changed()
@export_range(5.0, 80.0, 0.5) var velvet_max_swing_deg: float = 52.0:
	set(v): velvet_max_swing_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var velvet_hoop_memory: float = 0.30:
	set(v): velvet_hoop_memory = v; emit_changed()
@export_range(0.002, 0.025, 0.0005) var velvet_shell_thickness_m: float = 0.0160:
	set(v): velvet_shell_thickness_m = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var velvet_compliance: float = 0.52:
	set(v): velvet_compliance = v; emit_changed()
@export_range(0.0, 2.0, 0.01) var velvet_gpu_flutter_scale: float = 0.50:
	set(v): velvet_gpu_flutter_scale = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var velvet_drag_coeff: float = 1.48:
	set(v): velvet_drag_coeff = v; emit_changed()
@export_range(0.1, 3.0, 0.02) var velvet_lift_coeff: float = 0.92:
	set(v): velvet_lift_coeff = v; emit_changed()
@export_range(0.0005, 0.25, 0.0005) var velvet_bend_compliance: float = 0.0070:
	set(v): velvet_bend_compliance = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var velvet_wave_k: float = 6.2:
	set(v): velvet_wave_k = v; emit_changed()
@export_range(2.0, 32.0, 0.2) var velvet_wave_omega: float = 8.4:
	set(v): velvet_wave_omega = v; emit_changed()
@export_range(0.0, 1.2, 0.02) var velvet_vortex_amp: float = 0.38:
	set(v): velvet_vortex_amp = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var velvet_multi_harmonic: float = 0.18:
	set(v): velvet_multi_harmonic = v; emit_changed()
@export_range(0.0, 4.0, 0.05) var velvet_spanwise_twist: float = 1.10:
	set(v): velvet_spanwise_twist = v; emit_changed()
@export_range(0.0, 0.8, 0.02) var velvet_hem_ripple_amp: float = 0.20:
	set(v): velvet_hem_ripple_amp = v; emit_changed()
@export_range(0.0, 12.0, 1.0) var velvet_hem_flute_count: float = 4.0:
	set(v): velvet_hem_flute_count = v; emit_changed()
@export_range(-25.0, 30.0, 0.5) var velvet_max_elev_deg: float = -12.0:
	set(v): velvet_max_elev_deg = v; emit_changed()
@export_range(0, 1, 1) var velvet_lattice_res_tier: float = 0.0:
	set(v): velvet_lattice_res_tier = v; emit_changed()

# =============================================================================
# 4. Supple Leather (FabricMaterialClass.SUPPLE_LEATHER = 3) — Alt 1 Sleek Riding Duster
# =============================================================================
@export_group("4. Supple Leather")
@export_range(0.1, 3.0, 0.01) var leather_mass_density: float = 0.32:
	set(v): leather_mass_density = v; emit_changed()
@export_range(0.05, 0.98, 0.01) var leather_bending_stiffness: float = 0.58:
	set(v): leather_bending_stiffness = v; emit_changed()
@export_range(0.05, 0.85, 0.01) var leather_air_drag: float = 0.38:
	set(v): leather_air_drag = v; emit_changed()
@export_range(0.1, 2.0, 0.01) var leather_gravity_scale: float = 1.04:
	set(v): leather_gravity_scale = v; emit_changed()
@export_range(5.0, 80.0, 0.5) var leather_max_swing_deg: float = 54.0:
	set(v): leather_max_swing_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var leather_hoop_memory: float = 0.45:
	set(v): leather_hoop_memory = v; emit_changed()
@export_range(0.002, 0.025, 0.0005) var leather_shell_thickness_m: float = 0.0140:
	set(v): leather_shell_thickness_m = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var leather_compliance: float = 0.22:
	set(v): leather_compliance = v; emit_changed()
@export_range(0.0, 2.0, 0.01) var leather_gpu_flutter_scale: float = 0.36:
	set(v): leather_gpu_flutter_scale = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var leather_drag_coeff: float = 1.32:
	set(v): leather_drag_coeff = v; emit_changed()
@export_range(0.1, 3.0, 0.02) var leather_lift_coeff: float = 1.05:
	set(v): leather_lift_coeff = v; emit_changed()
@export_range(0.0005, 0.25, 0.0005) var leather_bend_compliance: float = 0.0120:
	set(v): leather_bend_compliance = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var leather_wave_k: float = 7.4:
	set(v): leather_wave_k = v; emit_changed()
@export_range(2.0, 32.0, 0.2) var leather_wave_omega: float = 12.2:
	set(v): leather_wave_omega = v; emit_changed()
@export_range(0.0, 1.2, 0.02) var leather_vortex_amp: float = 0.34:
	set(v): leather_vortex_amp = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var leather_multi_harmonic: float = 0.24:
	set(v): leather_multi_harmonic = v; emit_changed()
@export_range(0.0, 4.0, 0.05) var leather_spanwise_twist: float = 1.15:
	set(v): leather_spanwise_twist = v; emit_changed()
@export_range(0.0, 0.8, 0.02) var leather_hem_ripple_amp: float = 0.14:
	set(v): leather_hem_ripple_amp = v; emit_changed()
@export_range(0.0, 12.0, 1.0) var leather_hem_flute_count: float = 4.0:
	set(v): leather_hem_flute_count = v; emit_changed()
@export_range(-25.0, 30.0, 0.5) var leather_max_elev_deg: float = -6.0:
	set(v): leather_max_elev_deg = v; emit_changed()
@export_range(0, 1, 1) var leather_lattice_res_tier: float = 0.0:
	set(v): leather_lattice_res_tier = v; emit_changed()

# =============================================================================
# 5. Forged Plate Metal (FabricMaterialClass.FORGED_PLATE_METAL = 4) — Articulated Plate Tassets
# =============================================================================
@export_group("5. Forged Plate Metal")
@export_range(0.1, 3.0, 0.01) var plate_mass_density: float = 0.95:
	set(v): plate_mass_density = v; emit_changed()
@export_range(0.05, 0.98, 0.01) var plate_bending_stiffness: float = 0.90:
	set(v): plate_bending_stiffness = v; emit_changed()
@export_range(0.05, 0.85, 0.01) var plate_air_drag: float = 0.58:
	set(v): plate_air_drag = v; emit_changed()
@export_range(0.1, 2.0, 0.01) var plate_gravity_scale: float = 1.45:
	set(v): plate_gravity_scale = v; emit_changed()
@export_range(5.0, 80.0, 0.5) var plate_max_swing_deg: float = 15.0:
	set(v): plate_max_swing_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var plate_hoop_memory: float = 0.92:
	set(v): plate_hoop_memory = v; emit_changed()
@export_range(0.002, 0.025, 0.0005) var plate_shell_thickness_m: float = 0.0180:
	set(v): plate_shell_thickness_m = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var plate_compliance: float = 0.00:
	set(v): plate_compliance = v; emit_changed()
@export_range(0.0, 2.0, 0.01) var plate_gpu_flutter_scale: float = 0.00:
	set(v): plate_gpu_flutter_scale = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var plate_drag_coeff: float = 0.42:
	set(v): plate_drag_coeff = v; emit_changed()
@export_range(0.1, 3.0, 0.02) var plate_lift_coeff: float = 0.16:
	set(v): plate_lift_coeff = v; emit_changed()
@export_range(0.0005, 0.25, 0.0005) var plate_bend_compliance: float = 0.0008:
	set(v): plate_bend_compliance = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var plate_wave_k: float = 3.0:
	set(v): plate_wave_k = v; emit_changed()
@export_range(2.0, 32.0, 0.2) var plate_wave_omega: float = 4.0:
	set(v): plate_wave_omega = v; emit_changed()
@export_range(0.0, 1.2, 0.02) var plate_vortex_amp: float = 0.00:
	set(v): plate_vortex_amp = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var plate_multi_harmonic: float = 0.00:
	set(v): plate_multi_harmonic = v; emit_changed()
@export_range(0.0, 4.0, 0.05) var plate_spanwise_twist: float = 0.00:
	set(v): plate_spanwise_twist = v; emit_changed()
@export_range(0.0, 0.8, 0.02) var plate_hem_ripple_amp: float = 0.00:
	set(v): plate_hem_ripple_amp = v; emit_changed()
@export_range(0.0, 12.0, 1.0) var plate_hem_flute_count: float = 0.0:
	set(v): plate_hem_flute_count = v; emit_changed()
@export_range(-25.0, 30.0, 0.5) var plate_max_elev_deg: float = -20.0:
	set(v): plate_max_elev_deg = v; emit_changed()
@export_range(0, 1, 1) var plate_lattice_res_tier: float = 0.0:
	set(v): plate_lattice_res_tier = v; emit_changed()

# =============================================================================
# 6. Glass Organza & Lace (FabricMaterialClass.GLASS_ORGANZA_LACE = 5) — Alt 2 + Alt 3 Gossamer
# =============================================================================
@export_group("6. Glass Organza & Lace")
@export_range(0.1, 3.0, 0.01) var organza_mass_density: float = 0.13:
	set(v): organza_mass_density = v; emit_changed()
@export_range(0.05, 0.98, 0.01) var organza_bending_stiffness: float = 0.14:
	set(v): organza_bending_stiffness = v; emit_changed()
@export_range(0.05, 0.85, 0.01) var organza_air_drag: float = 0.18:
	set(v): organza_air_drag = v; emit_changed()
@export_range(0.1, 2.0, 0.01) var organza_gravity_scale: float = 0.46:
	set(v): organza_gravity_scale = v; emit_changed()
@export_range(5.0, 80.0, 0.5) var organza_max_swing_deg: float = 74.0:
	set(v): organza_max_swing_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var organza_hoop_memory: float = 0.12:
	set(v): organza_hoop_memory = v; emit_changed()
@export_range(0.002, 0.025, 0.0005) var organza_shell_thickness_m: float = 0.0100:
	set(v): organza_shell_thickness_m = v; emit_changed()
@export_range(0.0, 1.0, 0.01) var organza_compliance: float = 1.00:
	set(v): organza_compliance = v; emit_changed()
@export_range(0.0, 2.0, 0.01) var organza_gpu_flutter_scale: float = 1.25:
	set(v): organza_gpu_flutter_scale = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var organza_drag_coeff: float = 1.72:
	set(v): organza_drag_coeff = v; emit_changed()
@export_range(0.1, 3.0, 0.02) var organza_lift_coeff: float = 1.55:
	set(v): organza_lift_coeff = v; emit_changed()
@export_range(0.0005, 0.25, 0.0005) var organza_bend_compliance: float = 0.0680:
	set(v): organza_bend_compliance = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var organza_wave_k: float = 14.8:
	set(v): organza_wave_k = v; emit_changed()
@export_range(2.0, 32.0, 0.2) var organza_wave_omega: float = 25.5:
	set(v): organza_wave_omega = v; emit_changed()
@export_range(0.0, 1.2, 0.02) var organza_vortex_amp: float = 0.62:
	set(v): organza_vortex_amp = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var organza_multi_harmonic: float = 0.54:
	set(v): organza_multi_harmonic = v; emit_changed()
@export_range(0.0, 4.0, 0.05) var organza_spanwise_twist: float = 2.20:
	set(v): organza_spanwise_twist = v; emit_changed()
@export_range(0.0, 0.8, 0.02) var organza_hem_ripple_amp: float = 0.34:
	set(v): organza_hem_ripple_amp = v; emit_changed()
@export_range(0.0, 12.0, 1.0) var organza_hem_flute_count: float = 7.0:
	set(v): organza_hem_flute_count = v; emit_changed()
@export_range(-25.0, 30.0, 0.5) var organza_max_elev_deg: float = 2.0:
	set(v): organza_max_elev_deg = v; emit_changed()
@export_range(0, 1, 1) var organza_lattice_res_tier: float = 1.0:
	set(v): organza_lattice_res_tier = v; emit_changed()


const CLASS_PREFIXES: PackedStringArray = [
	"silk",
	"brocade",
	"velvet",
	"leather",
	"plate",
	"organza",
]

const CLASS_DISPLAY_NAMES: PackedStringArray = [
	"Silk Poplin",
	"Royal Brocade",
	"Plush Velvet",
	"Supple Leather",
	"Forged Plate",
	"Glass Organza",
]

const FIELD_NAMES: PackedStringArray = [
	"mass_density",
	"bending_stiffness",
	"air_drag",
	"gravity_scale",
	"max_swing_deg",
	"hoop_memory",
	"shell_thickness_m",
	"compliance",
	"gpu_flutter_scale",
	"drag_coeff",
	"lift_coeff",
	"bend_compliance",
	"wave_k",
	"wave_omega",
	"vortex_amp",
	"multi_harmonic",
	"spanwise_twist",
	"hem_ripple_amp",
	"hem_flute_count",
	"max_elev_deg",
	"lattice_res_tier",
]

const PRESET_IDS: PackedStringArray = [
	"royal_couture",
	"anime_sakuga",
	"crisp_duelist",
	"gossamer_float",
	"ceremonial_drape",
	"storm_valkyrie",
]

const PRESET_DISPLAY_NAMES: PackedStringArray = [
	"Royal Couture",
	"Anime Sakuga",
	"Crisp Duelist",
	"Gossamer Float",
	"Ceremonial Drape",
	"Storm Valkyrie",
]

const PRESET_DESCRIPTIONS: PackedStringArray = [
	"Balanced canonical tailoring across all 6 royal fabrics.",
	"Expressive anime billow, vivid Karman waves & lively hem flutes.",
	"Disciplined low-drag combat pleats with crisp hoop recovery.",
	"Weightless low-gravity fairy & ballgown drift with soft ripples.",
	"Rich weighty court velvet & brocade swells with damped settle.",
	"High-speed slipstream cape loft & stable mounted racing drape.",
]

var active_preset_id: String = "royal_couture"
var _suppress_preset_dirty: bool = false


static func get_preset_index(preset_id: String) -> int:
	return PRESET_IDS.find(preset_id)


static func get_preset_description(preset_id: String) -> String:
	var idx: int = PRESET_IDS.find(preset_id)
	if idx >= 0 and idx < PRESET_DESCRIPTIONS.size():
		return PRESET_DESCRIPTIONS[idx]
	return "Custom per-fabric physics tuning."


static func get_preset_class_params(preset_id: String, fabric_class: int) -> Dictionary:
	var ci: int = clampi(fabric_class, 0, 5)
	var fresh: ClothMaterialPhysicsConfig = ClothMaterialPhysicsConfig.new()
	var p: Dictionary = fresh.get_class_params(ci)
	var is_plate: bool = (ci == 4)

	match preset_id:
		"royal_couture", "":
			return p
		"anime_sakuga":
			if is_plate:
				p["lift_coeff"] = clampf(float(p["lift_coeff"]) * 1.25, 0.10, 0.35)
				p["max_swing_deg"] = 20.0
				return p
			p["mass_density"] = clampf(float(p["mass_density"]) * 0.88, 0.11, 2.50)
			p["lift_coeff"] = clampf(float(p["lift_coeff"]) * 1.32, 0.15, 2.45)
			p["drag_coeff"] = clampf(float(p["drag_coeff"]) * 1.14, 0.25, 2.80)
			p["air_drag"] = clampf(float(p["air_drag"]) * 0.82, 0.08, 0.80)
			p["gravity_scale"] = clampf(float(p["gravity_scale"]) * 0.88, 0.25, 1.80)
			p["bend_compliance"] = clampf(float(p["bend_compliance"]) * 1.35, 0.0008, 0.1000)
			p["wave_k"] = clampf(float(p["wave_k"]) * 1.16, 2.5, 18.0)
			p["wave_omega"] = clampf(float(p["wave_omega"]) * 1.22, 4.0, 30.0)
			p["vortex_amp"] = clampf(float(p["vortex_amp"]) * 1.34, 0.0, 0.96)
			p["multi_harmonic"] = clampf(float(p["multi_harmonic"]) + 0.14, 0.0, 0.92)
			p["spanwise_twist"] = clampf(float(p["spanwise_twist"]) * 1.26, 0.0, 3.40)
			p["hem_ripple_amp"] = clampf(float(p["hem_ripple_amp"]) * 1.32, 0.0, 0.62)
			p["hem_flute_count"] = clampf(roundf(float(p["hem_flute_count"]) + 1.0), 0.0, 10.0)
			p["max_elev_deg"] = clampf(float(p["max_elev_deg"]) + 6.0, -20.0, 14.0)
		"crisp_duelist":
			if is_plate:
				p["hoop_memory"] = 0.96
				p["air_drag"] = 0.64
				return p
			p["mass_density"] = clampf(float(p["mass_density"]) * 1.12, 0.14, 2.60)
			p["bending_stiffness"] = clampf(float(p["bending_stiffness"]) * 1.25, 0.10, 0.95)
			p["hoop_memory"] = clampf(float(p["hoop_memory"]) + 0.18, 0.18, 0.92)
			p["lift_coeff"] = clampf(float(p["lift_coeff"]) * 0.80, 0.12, 2.20)
			p["drag_coeff"] = clampf(float(p["drag_coeff"]) * 0.86, 0.25, 2.40)
			p["air_drag"] = clampf(float(p["air_drag"]) * 1.24, 0.12, 0.82)
			p["gravity_scale"] = clampf(float(p["gravity_scale"]) * 1.12, 0.35, 1.80)
			p["bend_compliance"] = clampf(float(p["bend_compliance"]) * 0.58, 0.0008, 0.0800)
			p["vortex_amp"] = clampf(float(p["vortex_amp"]) * 0.68, 0.0, 0.85)
			p["multi_harmonic"] = clampf(float(p["multi_harmonic"]) * 0.65, 0.0, 0.80)
			p["spanwise_twist"] = clampf(float(p["spanwise_twist"]) * 0.72, 0.0, 2.80)
			p["hem_ripple_amp"] = clampf(float(p["hem_ripple_amp"]) * 0.65, 0.0, 0.50)
			p["max_elev_deg"] = clampf(float(p["max_elev_deg"]) - 6.0, -22.0, 6.0)
		"gossamer_float":
			if is_plate:
				p["gravity_scale"] = 1.25
				return p
			p["mass_density"] = clampf(float(p["mass_density"]) * 0.74, 0.10, 2.20)
			p["gravity_scale"] = clampf(float(p["gravity_scale"]) * 0.66, 0.24, 1.40)
			p["air_drag"] = clampf(float(p["air_drag"]) * 1.15, 0.12, 0.78)
			p["lift_coeff"] = clampf(float(p["lift_coeff"]) * 1.26, 0.15, 2.40)
			p["hoop_memory"] = clampf(float(p["hoop_memory"]) * 0.78, 0.08, 0.85)
			p["bend_compliance"] = clampf(float(p["bend_compliance"]) * 1.42, 0.0010, 0.1000)
			p["wave_k"] = clampf(float(p["wave_k"]) * 0.90, 2.5, 17.0)
			p["wave_omega"] = clampf(float(p["wave_omega"]) * 0.78, 3.5, 26.0)
			p["vortex_amp"] = clampf(float(p["vortex_amp"]) * 1.18, 0.0, 0.92)
			p["multi_harmonic"] = clampf(float(p["multi_harmonic"]) + 0.18, 0.0, 0.95)
			p["hem_ripple_amp"] = clampf(float(p["hem_ripple_amp"]) * 1.25, 0.0, 0.60)
			p["max_elev_deg"] = clampf(float(p["max_elev_deg"]) + 5.0, -18.0, 12.0)
		"ceremonial_drape":
			if is_plate:
				p["gravity_scale"] = 1.55
				p["hoop_memory"] = 0.95
				return p
			p["mass_density"] = clampf(float(p["mass_density"]) * 1.32, 0.16, 2.80)
			p["gravity_scale"] = clampf(float(p["gravity_scale"]) * 1.22, 0.45, 1.80)
			p["air_drag"] = clampf(float(p["air_drag"]) * 1.30, 0.15, 0.84)
			p["hoop_memory"] = clampf(float(p["hoop_memory"]) + 0.12, 0.15, 0.92)
			p["lift_coeff"] = clampf(float(p["lift_coeff"]) * 0.78, 0.12, 2.00)
			p["bend_compliance"] = clampf(float(p["bend_compliance"]) * 0.64, 0.0008, 0.0750)
			p["wave_k"] = clampf(float(p["wave_k"]) * 0.78, 2.2, 14.0)
			p["wave_omega"] = clampf(float(p["wave_omega"]) * 0.72, 3.0, 22.0)
			p["vortex_amp"] = clampf(float(p["vortex_amp"]) * 0.76, 0.0, 0.82)
			p["hem_flute_count"] = clampf(maxf(2.0, roundf(float(p["hem_flute_count"]) - 1.0)), 0.0, 10.0)
			p["max_elev_deg"] = clampf(float(p["max_elev_deg"]) - 7.0, -24.0, 2.0)
		"storm_valkyrie":
			if is_plate:
				p["lift_coeff"] = 0.22
				p["hoop_memory"] = 0.90
				return p
			p["mass_density"] = clampf(float(p["mass_density"]) * 0.96, 0.12, 2.60)
			p["lift_coeff"] = clampf(float(p["lift_coeff"]) * 1.20, 0.15, 2.35)
			p["drag_coeff"] = clampf(float(p["drag_coeff"]) * 1.22, 0.30, 2.75)
			p["air_drag"] = clampf(float(p["air_drag"]) * 0.94, 0.10, 0.80)
			p["hoop_memory"] = clampf(float(p["hoop_memory"]) + 0.08, 0.14, 0.90)
			p["wave_k"] = clampf(float(p["wave_k"]) * 1.24, 3.0, 18.0)
			p["wave_omega"] = clampf(float(p["wave_omega"]) * 1.30, 4.5, 30.0)
			p["vortex_amp"] = clampf(float(p["vortex_amp"]) * 1.22, 0.0, 0.94)
			p["spanwise_twist"] = clampf(float(p["spanwise_twist"]) * 1.18, 0.0, 3.30)
			p["shell_thickness_m"] = clampf(float(p["shell_thickness_m"]) + 0.0015, 0.0080, 0.0240)
			p["max_elev_deg"] = clampf(float(p["max_elev_deg"]) + 2.0, -20.0, 8.0)
	return p


func apply_preset(preset_id: String) -> void:
	var pid: String = preset_id if PRESET_IDS.has(preset_id) else "royal_couture"
	_suppress_preset_dirty = true
	for ci: int in range(6):
		var pref: String = CLASS_PREFIXES[ci]
		var params: Dictionary = get_preset_class_params(pid, ci)
		for fn: String in FIELD_NAMES:
			if params.has(fn):
				set(pref + "_" + fn, float(params[fn]))
	_suppress_preset_dirty = false
	active_preset_id = pid
	emit_changed()


func apply_preset_to_class(preset_id: String, fabric_class: int) -> void:
	var pid: String = preset_id if PRESET_IDS.has(preset_id) else "royal_couture"
	var ci: int = clampi(fabric_class, 0, 5)
	var pref: String = CLASS_PREFIXES[ci]
	var params: Dictionary = get_preset_class_params(pid, ci)
	_suppress_preset_dirty = true
	for fn: String in FIELD_NAMES:
		if params.has(fn):
			set(pref + "_" + fn, float(params[fn]))
	_suppress_preset_dirty = false
	active_preset_id = detect_matching_preset()
	emit_changed()


func reset_all_to_defaults() -> void:
	apply_preset("royal_couture")


func detect_matching_preset() -> String:
	for pid: String in PRESET_IDS:
		var matches_all: bool = true
		for ci: int in range(6):
			var target: Dictionary = get_preset_class_params(pid, ci)
			var cur: Dictionary = get_class_params(ci)
			for fn: String in FIELD_NAMES:
				if absf(float(cur.get(fn, 0.0)) - float(target.get(fn, 0.0))) > 0.0015:
					matches_all = false
					break
			if not matches_all:
				break
		if matches_all:
			return pid
	return "custom"


func get_class_params(fabric_class: int) -> Dictionary:
	var ci: int = clampi(fabric_class, 0, 5)
	var pref: String = CLASS_PREFIXES[ci]
	var out: Dictionary = {}
	for fn: String in FIELD_NAMES:
		out[fn] = float(get(pref + "_" + fn))
	return out


func set_class_param(fabric_class: int, field: String, value: float) -> void:
	var ci: int = clampi(fabric_class, 0, 5)
	var pref: String = CLASS_PREFIXES[ci]
	var prop_name: String = pref + "_" + field
	if FIELD_NAMES.has(field):
		set(prop_name, value)
		if not _suppress_preset_dirty:
			active_preset_id = detect_matching_preset()


func reset_class_to_defaults(fabric_class: int) -> void:
	apply_preset_to_class("royal_couture", fabric_class)


func to_dict() -> Dictionary:
	var d: Dictionary = {
		"version": 2,
		"active_preset_id": active_preset_id,
	}
	for ci: int in range(6):
		d[CLASS_PREFIXES[ci]] = get_class_params(ci)
	return d


func apply_dict(data: Dictionary) -> void:
	_suppress_preset_dirty = true
	for ci: int in range(6):
		var pref: String = CLASS_PREFIXES[ci]
		var sub: Variant = data.get(pref, null)
		if sub is Dictionary:
			var sd: Dictionary = sub as Dictionary
			for fn: String in FIELD_NAMES:
				if sd.has(fn):
					set(pref + "_" + fn, float(sd[fn]))
	_suppress_preset_dirty = false
	var saved_pid: String = str(data.get("active_preset_id", "")).strip_edges()
	active_preset_id = saved_pid if PRESET_IDS.has(saved_pid) else detect_matching_preset()


func save_overrides() -> Error:
	var err_json: Error = OK
	var f: FileAccess = FileAccess.open(USER_OVERRIDE_JSON, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(to_dict(), "\t"))
		f.close()
	else:
		err_json = FileAccess.get_open_error()

	if OS.has_feature("editor"):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/physics"))
		var err_tres: Error = ResourceSaver.save(self, DEFAULT_TRES_PATH)
		if err_tres != OK:
			return err_tres
	return err_json


static func load_active_config() -> ClothMaterialPhysicsConfig:
	var cfg: ClothMaterialPhysicsConfig = null
	if ResourceLoader.exists(DEFAULT_TRES_PATH):
		var res: Resource = ResourceLoader.load(DEFAULT_TRES_PATH)
		if res is ClothMaterialPhysicsConfig:
			cfg = (res as ClothMaterialPhysicsConfig).duplicate(true) as ClothMaterialPhysicsConfig
	if cfg == null:
		cfg = ClothMaterialPhysicsConfig.new()
	if FileAccess.file_exists(USER_OVERRIDE_JSON):
		var f: FileAccess = FileAccess.open(USER_OVERRIDE_JSON, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and int((parsed as Dictionary).get("version", 1)) >= 2:
				cfg.apply_dict(parsed as Dictionary)
	return cfg
