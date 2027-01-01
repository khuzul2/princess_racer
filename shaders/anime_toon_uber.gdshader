shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_toon, specular_toon, ambient_light_disabled;

#include "res://shaders/anime_style_layers.gdshaderinc"
#include "res://shaders/painted_hair.gdshaderinc"
#include "res://shaders/cloth_arm_guard.gdshaderinc"
#include "res://shaders/mane_flow.gdshaderinc"

// Base Albedo & Palette Recoloring
group_uniforms BaseAlbedo;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 base_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool use_vertex_color = false;
uniform bool disable_ground_contact_ao = false;
uniform float painterly_dapple_strength : hint_range(0.0, 0.35, 0.01) = 0.0;
uniform vec4 self_emission_color : source_color = vec4(1.0, 0.85, 0.50, 1.0);
uniform float self_emission_energy : hint_range(0.0, 8.0, 0.05) = 0.0;
uniform float hover_highlight : hint_range(0.0, 1.5, 0.01) = 0.0;
uniform vec4 hover_highlight_color : source_color = vec4(1.0, 0.92, 0.62, 1.0);
uniform bool use_skin_mask = false;
uniform sampler2D skin_mask_tex : filter_linear, repeat_disable, hint_default_white;
uniform bool use_palette_mask = false;
uniform sampler2D palette_mask_tex : filter_linear_mipmap, hint_default_black;
uniform bool use_uv2_palette = false;
uniform bool invert_uv2_y = false;
uniform bool invert_flutter_v = false;
uniform int garment_pattern_id : hint_range(0, 9, 1) = 0;
uniform float garment_pattern_scale : hint_range(0.5, 2.0, 0.05) = 1.0;
uniform bool is_sheer_fabric = false;
uniform float sheer_opacity : hint_range(0.05, 1.0, 0.01) = 0.58;
uniform vec4 primary_color : source_color = vec4(0.86, 0.22, 0.36, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.97, 0.94, 0.89, 1.0);
uniform vec4 trim_color : source_color = vec4(0.92, 0.75, 0.30, 1.0);

// Milestone 2: GPU Secondary Aerodynamic Wind, Jump Billow & Hair-Under-Hat Crown Clamp
group_uniforms GarmentAeroAndHat;
uniform float wind_flutter_strength : hint_range(0.0, 2.0, 0.01) = 0.0;
uniform float weapon_charge_glow : hint_range(0.0, 2.5, 0.01) = 0.0;
uniform vec4 weapon_charge_color : source_color = vec4(1.0, 0.85, 0.36, 1.0);
uniform vec3 aero_wind_local = vec3(0.0, 0.0, 0.0);
uniform float aero_jump_billow : hint_range(-1.0, 2.0, 0.01) = 0.0;
uniform float hat_crown_compress : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float hat_brim_y_local : hint_range(-0.05, 0.25, 0.002) = 0.065;
uniform float hat_crown_radius : hint_range(0.05, 0.16, 0.002) = 0.098;

// Two-Band Cel Shading & Kogyakko Rim
group_uniforms CelShading;
uniform float cel_threshold : hint_range(-0.5, 0.8, 0.01) = 0.06;
uniform float cel_softness : hint_range(0.001, 0.25, 0.005) = 0.022;
uniform bool smooth_shade_side = false; // no stair steps from the shadow map in the shade colour and the metal gleam of surfaces that turn away from the light
uniform vec4 shadow_color : source_color = vec4(0.90, 0.74, 0.70, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.90, 1.0);
uniform float rim_power : hint_range(1.0, 12.0, 0.1) = 4.2;
uniform float rim_intensity : hint_range(0.0, 1.5, 0.01) = 0.20;
uniform float backlight_rim_intensity : hint_range(0.0, 2.0, 0.01) = 0.28;
uniform vec4 backlight_rim_color : source_color = vec4(1.0, 0.93, 0.82, 1.0);
uniform float painted_shade : hint_range(0.0, 1.0, 0.01) = 0.0; // 1: where the ILM picture's red is low, such as a mount's inner legs, the coat is one tone darker and has no rim light
uniform float shadow_depth : hint_range(0.2, 1.4, 0.01) = 1.0;
uniform float dapple_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float dapple_offset : hint_range(-1.0, 1.0, 0.01) = 0.0;

// Painterly Chromatic Hybrid (ALT 3) + Twilight Cinema (ALT 4) + Baked 3D ILM
group_uniforms PainterlyHybridILM;
uniform bool use_ilm_tex = false;
uniform sampler2D ilm_tex : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform bool theatrical_twilight_mode = false;
uniform float form_wrap_strength : hint_range(0.0, 1.0, 0.01) = 0.26;
uniform vec4 hemi_sky_color : source_color = vec4(0.82, 0.90, 1.0, 1.0);
uniform vec4 hemi_ground_color : source_color = vec4(0.42, 0.36, 0.62, 1.0);
uniform float hemi_strength : hint_range(0.0, 1.0, 0.01) = 0.28;
uniform float velvet_sheen : hint_range(0.0, 1.5, 0.01) = 0.26;
uniform float terminator_glow : hint_range(0.0, 1.0, 0.01) = 1.0; // warm light that shines through cloth and coat where the shade begins; 0 for leather and metal
uniform float shade_tint : hint_range(0.0, 1.0, 0.01) = 1.0; // how far the shade turns towards the colour of its surroundings and gains colour; browns go brick-red at 1
uniform float gold_gleam : hint_range(0.0, 1.0, 0.01) = 1.0; // white flash on gold trim in the sun; lower where the gold has its light painted in
uniform bool is_tack_gold_matcap = false;
uniform bool is_accent_gold = false;

// Optional Matcap Metallic Specular
group_uniforms MatcapSpecular;
uniform bool use_matcap = false;
uniform sampler2D matcap_tex : source_color, filter_linear_mipmap, hint_default_black;
uniform float matcap_intensity : hint_range(0.0, 2.0, 0.01) = 0.65;

// Couture Overhaul Extensions (Options A / B / C — 100% 3-Channel Shader Recolorable)
group_uniforms CoutureOverhaul;
uniform bool use_couture_atlas = false;
uniform int couture_style : hint_range(0, 2, 1) = 0;
uniform sampler2D couture_filigree_lace_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D couture_ilm_ao_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool use_couture_normal = false;
uniform sampler2D couture_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float couture_normal_depth : hint_range(0.0, 2.0, 0.05) = 0.85;
uniform bool use_couture_baked_ao = false;
uniform sampler2D couture_baked_ao_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool use_couture_lace_scissor = false;
uniform float couture_ink_intensity : hint_range(0.0, 1.5, 0.02) = 0.72;
uniform float couture_filigree_intensity : hint_range(0.0, 1.5, 0.02) = 0.92;
uniform float couture_damask_intensity : hint_range(0.0, 1.5, 0.02) = 0.55;
uniform float couture_silk_sheen : hint_range(0.0, 1.5, 0.02) = 0.55;
uniform float couture_velvet_fuzz : hint_range(0.0, 1.5, 0.02) = 0.0;
uniform float couture_glint_intensity : hint_range(0.0, 2.0, 0.05) = 0.0;
uniform vec2 couture_uv_scale = vec2(1.0, 1.0);

// Face SDF Lighting Branch (Option F2 Sculptural Hybrid Face SDF Default)
group_uniforms FaceSDF;
uniform bool is_face_sdf = false;
uniform int face_hybrid_mode : hint_range(0, 1, 1) = 1;
uniform sampler2D face_sdf_tex : filter_linear, repeat_disable, hint_default_white;
uniform vec3 head_forward_ws = vec3(0.0, 0.0, -1.0);
uniform vec3 head_right_ws = vec3(1.0, 0.0, 0.0);
uniform float sdf_softness : hint_range(0.001, 0.15, 0.002) = 0.025;

// RGBA Makeup & Facial Detail Branch
group_uniforms FaceMakeup;
uniform bool use_makeup_mask = false;
uniform sampler2D face_makeup_tex : filter_linear, repeat_disable, hint_default_black;
uniform vec4 blush_color : source_color = vec4(0.95, 0.48, 0.52, 1.0);
uniform float blush_intensity : hint_range(0.0, 1.0, 0.01) = 0.45;
uniform vec4 eyeshadow_color : source_color = vec4(0.76, 0.44, 0.58, 1.0);
uniform float eyeshadow_intensity : hint_range(0.0, 1.0, 0.01) = 0.25;
uniform vec4 lip_color : source_color = vec4(0.91, 0.52, 0.58, 1.0);
uniform float lip_intensity : hint_range(0.0, 1.0, 0.01) = 0.20;
uniform vec4 freckle_color : source_color = vec4(0.56, 0.35, 0.24, 1.0);
uniform float freckle_density : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float freckle_size : hint_range(0.6, 1.4, 0.01) = 1.0;
uniform int freckle_pattern : hint_range(0, 3, 1) = 0;
uniform int mole_selector : hint_range(0, 5, 1) = 0;
uniform int blush_style : hint_range(0, 3, 1) = 0;
uniform bool use_lip_detail = false;
uniform sampler2D lip_detail_tex : filter_linear, repeat_disable, hint_default_black;
uniform int mouth_style : hint_range(0, 7, 1) = 0;
uniform float lip_fullness : hint_range(0.0, 1.0, 0.01) = 0.25;
uniform float lip_gloss : hint_range(0.0, 1.0, 0.01) = 0.25;
uniform float mouth_line_shown : hint_range(0.0, 1.0, 0.01) = 1.0; // the painted line of the shut mouth; the living face fades it as it opens her lips
uniform bool use_face_features = false;
uniform sampler2D face_features_atlas : filter_linear, repeat_disable, hint_default_black;
uniform int nose_style : hint_range(0, 5, 1) = 1;
uniform float nose_ink_intensity : hint_range(0.0, 1.0, 0.01) = 0.75;
uniform float nose_sculpt_size : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float nose_sculpt_bridge : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float nose_sculpt_tilt : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float nose_sculpt_width : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float nose_sculpt_aquiline : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float sun_right_dot : hint_range(-1.0, 1.0, 0.01) = 0.45;
uniform int eye_lash_style : hint_range(0, 7, 1) = 0;
uniform int lash_style : hint_range(0, 2, 1) = 0;
uniform float lash_length : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float bangs_shadow_intensity : hint_range(0.0, 1.0, 0.01) = 0.65;

// 4-Style Vector Eyebrow Mask Branch (UV0_Face) with Live Arch / Tilt / Thickness / Height Warp
group_uniforms FaceBrows;
uniform bool use_brow_mask = false;
uniform sampler2D brow_styles_tex : filter_linear, repeat_disable, hint_default_black;
uniform int brow_style : hint_range(0, 3, 1) = 0;
uniform vec4 brow_color : source_color = vec4(0.30, 0.18, 0.14, 1.0);
uniform float brow_arch : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float brow_tilt : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float brow_thick : hint_range(-1.0, 1.0, 0.01) = 0.0;
uniform float brow_pos_y : hint_range(-1.0, 1.0, 0.01) = 0.0;

// Anime Hair Gradient, Stepped Strand Sheen & Shaved Velvet-Stubble / Bare Cranium
group_uniforms HairShading;
uniform bool is_hair = false;
uniform bool use_seamfree_fur_detail = false;
uniform float painted_light : hint_range(0.0, 1.0) = 0.0; // strand picture with the tone in red, light in green above it, shade and ink in blue below it
uniform vec3 hair_shade_power = vec3(1.0); // colour of the shade in a strand picture: above 1 a channel gets darker faster, (1, 1.3, 1.65) is a warm brown
uniform float hair_aurora : hint_range(0.0, 1.0) = 0.0; // painted hair only: root and tip meet in violet, the light turns from cream to mint, the shade is violet
uniform bool is_shaved_stubble = false;
uniform bool is_bare_cranium = false;
uniform vec4 stubble_skin_color : source_color = vec4(1.0, 0.94, 0.91, 1.0);
uniform bool use_hair_flow = false;
uniform sampler2D hair_flow_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 hair_root_color : source_color = vec4(0.45, 0.25, 0.14, 1.0);
uniform vec4 hair_tip_color : source_color = vec4(0.86, 0.62, 0.34, 1.0);
uniform vec4 hair_trim_color : source_color = vec4(0.86, 0.22, 0.36, 1.0);
uniform int hair_accent_mode : hint_range(0, 3, 1) = 0;
uniform bool use_head_space_angel_ring = false;
uniform vec4 hair_sheen_color : source_color = vec4(1.0, 0.96, 0.90, 1.0);
uniform float hair_sheen_intensity : hint_range(0.0, 1.5, 0.01) = 0.28;
uniform float hair_sheen_band_v : hint_range(0.05, 0.85, 0.01) = 0.34;
uniform float hair_sheen_band_width : hint_range(0.02, 0.25, 0.005) = 0.065;
uniform float hair_wave_amp = 0.0;
uniform float hair_wave_k = 8.0;
uniform float hair_wave_omega = 11.0;
uniform float hair_wave_time = 0.0;
uniform vec3 hair_wind_local = vec3(0.0, 0.0, 0.0);

// 7-Zone Body Occlusion Culling & V12 Solid Sub-Garment Micro-Shrink
group_uniforms BodyZoneCulling;
uniform bool use_body_zone_mask = false;
uniform sampler2D body_zones_tex : filter_nearest, repeat_disable, hint_default_black;
uniform int hidden_body_zones : hint_range(0, 127, 1) = 0;
uniform int body_shrink_zones : hint_range(0, 127, 1) = 0;

// Dual-Layer Selectable Undergarment Atlases (4x2 tiles: 8 Upper, 8 Lower + Style 8 String Bikini 2x1 Atlas)
group_uniforms Undergarments;
uniform bool use_undergarments = false;
uniform sampler2D under_tops_atlas : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D under_bottoms_atlas : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D under_bikini_atlas : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform int under_top_style : hint_range(-1, 8, 1) = 0;
uniform int under_bottom_style : hint_range(-1, 8, 1) = 0;
uniform vec4 under_top_primary : source_color = vec4(0.97, 0.94, 0.92, 1.0);
uniform vec4 under_top_trim : source_color = vec4(0.88, 0.66, 0.74, 1.0);
uniform vec4 under_bottom_primary : source_color = vec4(0.97, 0.94, 0.92, 1.0);
uniform vec4 under_bottom_trim : source_color = vec4(0.88, 0.66, 0.74, 1.0);

// Mount Coat/Scale Pattern Masks, Option T1 Surface Textures, 4-Zone Body Masks & Backlit Wing Translucency
group_uniforms MountPatternsAndWings;
uniform bool use_mount_body_zones = false;
uniform vec4 mount_muzzle_color : source_color = vec4(0.94, 0.88, 0.82, 1.0);
uniform vec4 mount_paw_tips_color : source_color = vec4(0.28, 0.20, 0.18, 1.0);
uniform float mount_stocking_height : hint_range(0.0, 1.0, 0.01) = 0.35;
uniform bool use_mount_surface_tex = false;
uniform sampler2D mount_surface_tex : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform int mount_surface_style : hint_range(0, 5, 1) = 1;
uniform float mount_texture_relief : hint_range(0.0, 1.0, 0.01) = 0.68;
uniform float mount_surface_uv_scale : hint_range(2.0, 40.0, 0.1) = 22.0;
uniform bool use_mount_pattern = false;
uniform bool use_mount_pattern_atlas = false;
uniform sampler2D mount_pattern_tex : filter_linear_mipmap, hint_default_black;
uniform int mount_pattern_style : hint_range(0, 9, 1) = 0;
uniform vec4 mount_pattern_color : source_color = vec4(0.98, 0.96, 0.92, 1.0);
uniform float mount_pattern_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float mount_pattern_scale : hint_range(0.5, 2.0, 0.02) = 1.0;
uniform float scale_sheen_intensity : hint_range(0.0, 2.0, 0.01) = 0.0;
uniform float wing_translucency_strength : hint_range(0.0, 2.0, 0.01) = 0.0;
uniform float wing_shadow_through : hint_range(0.0, 1.0, 0.01) = 0.0; // how much light passes thin wing skin where arm and fingers cast a shadow on it (palette_mask_tex.a)
uniform float covert_lift : hint_range(0.0, 0.08, 0.001) = 0.0; // metres by which the small feathers of a wing are drawn nearer to the camera (share per corner: COLOR.a), so that no flight feather below cuts through them
uniform bool disable_fur_pearl_ring = false;

// V5 Mounted Concentric Garment Collision Envelope (4 World-Space Mount+Saddle Capsules)
group_uniforms MountedCollisionEnvelope;
uniform bool mounted_envelope_active = false;
uniform float mounted_tier_offset : hint_range(0.0, 0.08, 0.001) = 0.012;
uniform vec3 mount_env_a0 = vec3(0.0, 0.72, -0.25);
uniform vec3 mount_env_b0 = vec3(0.0, 0.74, 0.65);
uniform float mount_env_r0 = 0.255;
uniform vec3 mount_env_a1 = vec3(0.0, 0.80, 0.00);
uniform vec3 mount_env_b1 = vec3(0.0, 0.80, 0.24);
uniform float mount_env_r1 = 0.235;
uniform vec3 mount_env_a2 = vec3(-0.06, 0.96, 0.34);
uniform vec3 mount_env_b2 = vec3(0.06, 0.96, 0.34);
uniform float mount_env_r2 = 0.130;
uniform vec3 mount_env_a3 = vec3(0.0, 1.02, -0.08);
uniform vec3 mount_env_b3 = vec3(0.0, 1.24, -0.52);
uniform float mount_env_r3 = 0.250;

// Option P3: Coherent 3D Rig-Space GPU Wind Field, Monotonic Outward Tier Bias & Bind-Space Covered-Torso Discard
group_uniforms ClothPhysicsField;
uniform int garment_layer_tier : hint_range(0, 5, 1) = 0; // 0=body/hair, 1=leg/inner, 2=glove, 3=bottom, 4=mid/shoe, 5=outer
uniform float material_flutter_scale : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform vec4 occluded_mid_top_profile = vec4(0.0, 0.0, 0.0, 0.0); // x=y_bot, y=y_top_front, z=y_top_side, w=y_top_back
uniform float occluded_mid_top_cup_arch = 0.0; // sweetheart breast-cup / V-neck arch lift off-center
uniform float occluded_bottom_max_y = -1.0; // bind-space lower-pelvis discard on INNER_TOP bodysuits/shirts under opaque BOTTOM
uniform float cloth_lattice_blend : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform sampler2D cloth_lattice_tex : filter_nearest, repeat_disable;
uniform vec4 cloth_lattice_dims = vec4(16.0, 10.0, 1.0, 0.0);
uniform bool use_outer_skirt_barrier = false;
uniform sampler2D outer_skirt_env_tex : filter_linear, repeat_enable;
uniform vec4 outer_skirt_env_bounds = vec4(0.0, 0.0, 0.05, 1.05); // x=nu, y=nv, z=is_cylindrical

// Phase B (Alt B2 — Balanced Royal Atelier, adapted from MIT-licensed azakhary/humanoit anime-materials/lighting & layer-light):
// Proportional linear dark-dye shadow floor + sunlit crest lift, 0.95x curvature-adaptive dyed garment crease ink, and 0.90x construction-ordered layer contact.
group_uniforms CoutureAtelierPolish;
uniform float dark_dye_fold_lift : hint_range(0.0, 1.5, 0.01) = 1.0;
uniform float curvature_crease_ink : hint_range(0.0, 2.0, 0.01) = 0.95;
uniform float layer_contact_strength : hint_range(0.0, 1.5, 0.01) = 0.90;
uniform vec4 layer_contact_bands = vec4(-10.0, -10.0, -10.0, 0.0); // x=hem/waist_y, y=bust_top_y, z=coat_open_half_x, w=role(1=leg,2=inner_top,3=bottom)

// Body Handle Sculpting Active-Zone Cel-Rim Highlight (0.0 alpha = disabled in gameplay)
group_uniforms SculptZoneHighlight;
uniform vec4 sculpt_zone_bounds = vec4(0.0, 0.0, 0.0, 0.0); // x=y_min, y=y_max, z=abs_x_min, w=abs_x_max
uniform vec4 sculpt_zone_color : source_color = vec4(0.32, 0.92, 0.68, 0.0);
uniform float sculpt_zone_z_mode : hint_range(-1.0, 1.0, 1.0) = 0.0; // -1.0=front(-Z), 0.0=all, +1.0=back(+Z)

// Procedural Per-Zone Anime Jewelry & Precious Metal Finishes (0=Shiny Metal, 1=Faceted Gem, 2=Smooth Pearl, 3=Rainbow Opal, 4=Glossy Enamel)
group_uniforms JewelryShading;
uniform bool is_jewelry_mode = false;
uniform ivec3 jewel_zone_mats = ivec3(0, 1, 0);

varying vec2 v_uv;
varying vec2 v_uv2;
varying vec3 v_local_pos;
varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_uv2_trim;
varying float v_uv2_x;
varying vec4 v_hair_c0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-5;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

// Chromatic Hue-Shifted Anime Shadow (eliminates muddy RGB green*purple = swamp brown & skin*violet = corpse gray)
vec3 compute_anime_chromatic_shadow(vec3 alb, vec3 env_shadow_tint, bool is_skin_surf, float sat_boost, float val_scale) {
	vec3 hsv = rgb2hsv(max(alb, vec3(0.002)));
	if (is_skin_surf) {
		// Skin: shift gently toward warm coral-rose / salmon-peach (~0.025), boost saturation +0.14, luminous anime warmth
		float target_h = 0.025;
		float dh = fract(target_h - hsv.x + 0.5) - 0.5;
		hsv.x = fract(hsv.x + dh * 0.55);
		hsv.y = clamp(hsv.y + 0.14, 0.0, 0.78);
		hsv.z = clamp(hsv.z * max(val_scale, 0.70), 0.16, 0.96);
		vec3 warm_skin_sh = hsv2rgb(hsv);
		return mix(warm_skin_sh, warm_skin_sh * env_shadow_tint, 0.18);
	}
	// Coat / Cloth / Scales / Hair: shift hue 14-20 deg toward cool sapphire/indigo (or biome shadow hue) & boost saturation
	vec3 env_hsv = rgb2hsv(max(env_shadow_tint, vec3(0.01)));
	float target_cool_h = (env_hsv.y > 0.08) ? env_hsv.x : 0.64;
	float dh_c = fract(target_cool_h - hsv.x + 0.5) - 0.5;
	// If near-white/achromatic (like Alicorn coat), adopt luminous periwinkle-lavender shadow chroma directly
	if (hsv.y < 0.14) {
		hsv.x = target_cool_h;
		hsv.y = clamp(hsv.y + sat_boost * 1.15 * shade_tint, 0.16 * shade_tint, 0.42);
	} else {
		float max_shift = 0.055 * shade_tint; // ~20 deg
		hsv.x = fract(hsv.x + clamp(dh_c, -max_shift, max_shift));
		hsv.y = clamp(hsv.y + sat_boost * shade_tint, 0.0, 0.92);
	}
	float v_floor = mix(0.08, min(0.08, hsv.z * 0.58), clamp(dark_dye_fold_lift, 0.0, 1.0));
	hsv.z = clamp(hsv.z * val_scale, max(0.0025, v_floor), 0.94);
	return hsv2rgb(hsv);
}

vec2 eval_komorebi_gobo(vec3 wp, float d_off) {
	// Diagonal 32-deg light-plane coordinates slicing across eye, cheek, collarbone & shoulder
	vec2 p = vec2(wp.x, wp.y - 1.44 + d_off * 0.35);
	float ca = 0.848048; // cos(32 deg)
	float sa = 0.529919; // sin(32 deg)
	vec2 d = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca);
	// Primary razor-crisp diagonal anime sunbeam (~11 cm wide) across left eye/cheek & opposite collarbone
	float main_beam = 1.0 - smoothstep(0.042, 0.068, abs(d.y - 0.015));
	// Secondary sunlit shoulder/chest shaft
	float sec_beam = 1.0 - smoothstep(0.048, 0.078, abs(d.y + 0.235));
	float hi_beam = 1.0 - smoothstep(0.036, 0.064, abs(d.y - 0.275));
	float leaf_wave = 0.5 + 0.30 * sin(d.x * 11.5 + d.y * 4.5) + 0.20 * cos(d.x * 21.0 - d.y * 15.0);
	float leaf_dapple = smoothstep(0.36, 0.56, leaf_wave);
	float beam_mask = smoothstep(0.38, 0.52, max(main_beam * (0.78 + 0.22 * leaf_wave), max(sec_beam * 0.88, hi_beam * 0.82) * (0.65 + 0.35 * leaf_wave)));
	return vec2(leaf_dapple, beam_mask);
}

float eval_mount_canopy_wave(vec3 wp, float d_off) {
	// Wide, stripe-free organic canopy modulation for 2.4m+ mounts & tack (eliminates 11cm parallel diagonal gobo stripes across mount barrels)
	return 0.93 + 0.07 * sin(wp.x * 0.92 + wp.z * 0.78 + d_off * 3.14159265);
}

vec2 atlas_tile_uv(vec2 base_uv, int idx) {
	int ci = clamp(idx, 0, 7);
	float col_f = float(ci % 4);
	float row_f = float(ci / 4);
	return vec2(col_f * 0.25, row_f * 0.5) + clamp(base_uv, vec2(0.001), vec2(0.999)) * vec2(0.25, 0.5);
}

vec2 bikini_tile_uv(vec2 base_uv, int half_idx) {
	float h_f = float(clamp(half_idx, 0, 1));
	return vec2(h_f * 0.5, 0.0) + clamp(base_uv, vec2(0.001), vec2(0.999)) * vec2(0.5, 1.0);
}

vec2 mouth_tile_uv(vec2 base_uv, int idx) {
	int ci = clamp(idx, 0, 7);
	vec2 win_uv = (base_uv - vec2(0.36, 0.66)) / vec2(0.28, 0.20);
	return vec2(float(ci % 4) * 0.25, float(ci / 4) * 0.5) + clamp(win_uv, vec2(0.002), vec2(0.998)) * vec2(0.25, 0.5);
}

vec2 face_feat_tile_uv(vec2 base_uv, int idx) {
	int ci = clamp(idx, 0, 7);
	vec2 win_uv = (base_uv - vec2(0.18, 0.34)) / vec2(0.64, 0.48);
	return vec2(float(ci % 4) * 0.25, float(ci / 4) * 0.5) + clamp(win_uv, vec2(0.002), vec2(0.998)) * vec2(0.25, 0.5);
}

vec3 composite_undergarment(vec3 base_col, vec4 samp, vec3 prim_col, vec3 trim_col) {
	float a = clamp(samp.a, 0.0, 1.0);
	if (a <= 0.005) {
		return base_col;
	}
	float pw = clamp(samp.r, 0.0, 1.0);
	float tw = clamp(samp.g, 0.0, 1.0);
	float wsum = pw + tw;
	vec3 fabric = (wsum > 0.001) ? ((prim_col * pw + trim_col * tw) / wsum) : prim_col;
	// B channel: 0.5 = flat fabric; 0..0.42 = crisp dark anime seams/ink; 0.58..1.0 = rib/gather highlights
	float ink_m = smoothstep(0.45, 0.12, samp.b);
	float hi_m = smoothstep(0.55, 0.90, samp.b);
	fabric = mix(fabric, fabric * 0.36, ink_m * 0.78);
	fabric = mix(fabric, fabric * 1.14 + vec3(0.03), hi_m * 0.42);
	return mix(base_col, fabric, a);
}

void eval_cloth_lattice(vec4 c0, vec4 c1, out vec3 out_p, out vec3 out_n) {
	int nu_i = max(2, int(round(cloth_lattice_dims.x)));
	int nv_i = max(2, int(round(cloth_lattice_dims.y)));
	bool is_cyl = (cloth_lattice_dims.z > 0.5);
	float uu = is_cyl ? mod(c0.x, float(nu_i)) : clamp(c0.x, 0.0, float(nu_i - 1) - 0.0001);
	float vv = clamp(c0.y, 0.0, float(nv_i - 1) - 0.0001);
	int u0 = int(floor(uu));
	int v0 = int(floor(vv));
	int u1 = is_cyl ? ((u0 + 1) % nu_i) : min(u0 + 1, nu_i - 1);
	int v1 = min(v0 + 1, nv_i - 1);
	float fu = uu - float(u0);
	float fv = vv - float(v0);
	float w00 = (1.0 - fu) * (1.0 - fv);
	float w10 = fu * (1.0 - fv);
	float w01 = (1.0 - fu) * fv;
	float w11 = fu * fv;

	vec3 lp = texelFetch(cloth_lattice_tex, ivec2(u0, v0), 0).xyz * w00
		+ texelFetch(cloth_lattice_tex, ivec2(u1, v0), 0).xyz * w10
		+ texelFetch(cloth_lattice_tex, ivec2(u0, v1), 0).xyz * w01
		+ texelFetch(cloth_lattice_tex, ivec2(u1, v1), 0).xyz * w11;
	vec3 tu = normalize(
		texelFetch(cloth_lattice_tex, ivec2(u0, nv_i + v0), 0).xyz * w00
		+ texelFetch(cloth_lattice_tex, ivec2(u1, nv_i + v0), 0).xyz * w10
		+ texelFetch(cloth_lattice_tex, ivec2(u0, nv_i + v1), 0).xyz * w01
		+ texelFetch(cloth_lattice_tex, ivec2(u1, nv_i + v1), 0).xyz * w11
	);
	vec3 n00 = texelFetch(cloth_lattice_tex, ivec2(u0, nv_i * 3 + v0), 0).xyz;
	vec3 n10 = texelFetch(cloth_lattice_tex, ivec2(u1, nv_i * 3 + v0), 0).xyz;
	vec3 n01 = texelFetch(cloth_lattice_tex, ivec2(u0, nv_i * 3 + v1), 0).xyz;
	vec3 n11 = texelFetch(cloth_lattice_tex, ivec2(u1, nv_i * 3 + v1), 0).xyz;
	vec3 nrm = normalize(n00 * w00 + n10 * w10 + n01 * w01 + n11 * w11);
	tu = normalize(tu - nrm * dot(tu, nrm));
	vec3 tv = normalize(cross(nrm, tu));

	// Pillar 1: Curvature-safe negative inner-sublayer offset & shear compression
	float kap = 1.0 - min(dot(normalize(n00), normalize(n10)), dot(normalize(n00), normalize(n01)));
	float curv_comp = mix(1.0, 0.25, clamp(kap * 2.2, 0.0, 1.0));
	float safe_dn = (c0.w < 0.0) ? (c0.w * curv_comp) : c0.w;
	float safe_sh = mix(1.0, 0.55, clamp(kap * 2.0, 0.0, 1.0));
	out_p = lp + tu * (c1.x * safe_sh) + tv * (c1.y * safe_sh) + nrm * safe_dn;
	float n_sign = (c0.z >= 0.0) ? 1.0 : -1.0;
	float n_n = sqrt(max(0.0001, 1.0 - c1.z * c1.z - c1.w * c1.w)) * n_sign;
	out_n = normalize(tu * c1.z + tv * c1.w + nrm * n_n);
}

vec3 _push_out_capsule(vec3 wp, vec3 ca, vec3 cb, float rad) {
	vec3 ab = cb - ca;
	float ab2 = dot(ab, ab);
	float t = (ab2 > 1e-6) ? clamp(dot(wp - ca, ab) / ab2, 0.0, 1.0) : 0.0;
	vec3 cl = ca + ab * t;
	vec3 d = wp - cl;
	float dist = length(d);
	if (dist < rad) {
		float pen = 1.0 - (dist / max(rad, 1e-4));
		vec3 d_biased = vec3(d.x, d.y + pen * rad * 0.45, d.z);
		float bl = length(d_biased);
		vec3 nrm = (bl > 1e-5) ? (d_biased / bl) : vec3(0.0, 1.0, 0.0);
		return mix(wp, cl + nrm * rad, smoothstep(0.0, 0.18, pen));
	}
	return wp;
}

vec4 sample_mount_surface_tile(vec2 puv, int style_idx, float uv_scale) {
	int ti = clamp(style_idx, 0, 5);
	int col_i = ti % 4;
	int row_i = ti / 4;
	vec2 tile_origin = vec2(float(col_i) * 0.25, float(row_i) * 0.5);
	vec2 pad = vec2(32.0 / 2048.0, 32.0 / 2048.0);
	vec2 inner = vec2(448.0 / 2048.0, 960.0 / 2048.0);
	vec2 raw_s = puv * uv_scale;
	return textureGrad(mount_surface_tex, tile_origin + pad + fract(raw_s) * inner, dFdx(raw_s) * inner, dFdy(raw_s) * inner);
}

void vertex() {
	v_uv = UV;
	v_uv2 = UV2;
	v_local_pos = VERTEX;
	v_hair_c0 = CUSTOM0;
	v_uv2_trim = invert_uv2_y ? (1.0 - clamp(UV2.y, 0.0, 1.0)) : clamp(UV2.y, 0.0, 1.0);
	v_uv2_x = clamp(UV2.x, 0.0, 1.0);
	// V12 Solid Sub-Garment Micro-Shrink: keep torso/armpits/pelvis/arms/thighs 100% solid (zero see-through armpits!)
	// while gently recessing covered interior skin by -3.0 mm (smoothly tapered to 0 mm at armpit/shoulder/neck openings).
	if (use_body_zone_mask && body_shrink_zones > 0) {
		int z_v = int(round(textureLod(body_zones_tex, UV, 0.0).r * 255.0 / 32.0));
		if (z_v >= 1 && z_v <= 6 && ((body_shrink_zones >> (z_v - 1)) & 1) == 1) {
			float neck_gate = 1.0 - smoothstep(1.29, 1.36, v_local_pos.y);
			float armpit_band = smoothstep(1.08, 1.16, v_local_pos.y) * (1.0 - smoothstep(1.32, 1.38, v_local_pos.y));
			float armpit_lat = smoothstep(0.088, 0.142, abs(v_local_pos.x));
			float armpit_safe = 1.0 - 0.85 * armpit_band * armpit_lat;
			VERTEX -= NORMAL * (0.0030 * neck_gate * armpit_safe);
		}
	}
	if (cloth_lattice_blend > 0.001 && abs(CUSTOM0.z) > 0.001) {
		vec3 lat_p;
		vec3 lat_n;
		eval_cloth_lattice(CUSTOM0, CUSTOM1, lat_p, lat_n);
		float bw = clamp(abs(CUSTOM0.z) * cloth_lattice_blend, 0.0, 1.0);
		VERTEX = mix(VERTEX, lat_p, bw);
		NORMAL = normalize(mix(NORMAL, lat_n, bw));
	}
	if (use_undergarments) {
		float bot_a = (under_bottom_style == 8)
			? textureLod(under_bikini_atlas, bikini_tile_uv(UV, 1), 0.0).a
			: ((under_bottom_style >= 0) ? textureLod(under_bottoms_atlas, atlas_tile_uv(UV, under_bottom_style), 0.0).a : 0.0);
		float top_a = (under_top_style == 8)
			? textureLod(under_bikini_atlas, bikini_tile_uv(UV, 0), 0.0).a
			: ((under_top_style >= 0) ? textureLod(under_tops_atlas, atlas_tile_uv(UV, under_top_style), 0.0).a : 0.0);
		float cover_a = clamp(max(bot_a, top_a), 0.0, 1.0);
		VERTEX += NORMAL * (cover_a * 0.0012);
	}
	// Hair-Under-Hat Crown Clamp (HairRoot local space above hat_brim_y_local)
	if (is_hair && hat_crown_compress > 0.001) {
		float above_t = smoothstep(hat_brim_y_local, hat_brim_y_local + 0.036, VERTEX.y);
		if (above_t > 0.001) {
			vec2 xz = VERTEX.xz;
			float r_xz = length(xz);
			float y_excess = max(0.0, VERTEX.y - hat_brim_y_local);
			float y_ex_n = y_excess / 0.135;
			float dome_r = max(0.025, hat_crown_radius * sqrt(clamp(1.0 - y_ex_n * y_ex_n, 0.08, 1.0)));
			vec3 clamped_v = VERTEX;
			if (r_xz > dome_r) {
				clamped_v.xz = xz * (dome_r / max(r_xz, 0.0001));
			}
			clamped_v.y = min(clamped_v.y, hat_brim_y_local + 0.112);
			VERTEX = mix(VERTEX, clamped_v, above_t * hat_crown_compress);
		}
	}
	// Azimuth-aware upper-rim inward tuck on INNER_TOP right behind sealed MID_TOP piping (with sweetheart breast-cup arch, armhole-safe)
	if (occluded_mid_top_profile.y > occluded_mid_top_profile.x) {
		float h_sc_occ = clamp(occluded_mid_top_profile.z / 1.116, 0.85, 1.16);
		float y_span_occ = max(0.035, max(occluded_mid_top_profile.y, occluded_mid_top_profile.w) - occluded_mid_top_profile.z);
		float above_arm = clamp((v_local_pos.y - occluded_mid_top_profile.z) / y_span_occ, 0.0, 1.0);
		float max_occ_x = mix(0.102, 0.064, pow(above_arm, 0.60)) * h_sc_occ;
		if (abs(v_local_pos.x) < max_occ_x) {
			float rad_xz = max(length(v_local_pos.xz), 0.001);
			float cos_az = v_local_pos.x / rad_xz;
			float front_w = clamp(-v_local_pos.z / rad_xz, -1.0, 1.0);
			float az_blend = front_w * front_w;
			float y_top_az = (front_w >= 0.0)
				? mix(occluded_mid_top_profile.z, occluded_mid_top_profile.y, az_blend)
				: mix(occluded_mid_top_profile.z, occluded_mid_top_profile.w, az_blend);
			float cup_d_v = (abs(cos_az) - 0.42) / 0.25;
			y_top_az += occluded_mid_top_cup_arch * exp(-(cup_d_v * cup_d_v)) * max(0.0, front_w);
			if (v_local_pos.y >= y_top_az - 0.008 && v_local_pos.y <= y_top_az + 0.005) {
				float rim_t = smoothstep(y_top_az + 0.005, y_top_az - 0.006, v_local_pos.y);
				VERTEX -= NORMAL * (0.0070 * rim_t);
			}
		}
	}
	// Option W3 LOD1: 3D Convective Downstream Traveling-Wave GPU Wind Field (per-vertex lattice gated!)
	float lat_gate = 1.0 - clamp(abs(CUSTOM0.z) * cloth_lattice_blend, 0.0, 1.0);
	float eff_flutter = min(wind_flutter_strength, 1.5) * material_flutter_scale * lat_gate;
	float wind_mag = min(length(aero_wind_local), 4.0);
	float active_aero = smoothstep(0.02, 0.25, wind_mag + abs(aero_jump_billow) * 2.5);
	if (eff_flutter > 0.001 && active_aero > 0.001) {
		float flut_v = invert_flutter_v ? (1.0 - clamp(UV.y, 0.0, 1.0)) : clamp(UV.y, 0.0, 1.0);
		float w_flut = eff_flutter * pow(flut_v, 1.5);
		float s_down = clamp(1.38 - VERTEX.y, 0.0, 1.25);
		float conv_ph = 7.4 * s_down - TIME * (8.5 + wind_mag * 1.6) + VERTEX.x * 2.8;
		float ripple = sin(conv_ph) * 0.72 + cos(conv_ph * 1.65 - VERTEX.x * 4.2) * 0.28;
		if (garment_layer_tier >= 3 && aero_jump_billow > 0.05) {
			ripple = 0.15 + 0.85 * (0.5 + 0.5 * ripple);
		}
		vec3 rad_out = normalize(vec3(VERTEX.x, 0.0, VERTEX.z) + vec3(0.0001, 0.0, 0.0));
		vec3 flut_disp = NORMAL * (ripple * 0.0062 * (min(wind_mag, 3.0) * 0.55) * w_flut);
		flut_disp += (aero_wind_local / max(length(aero_wind_local), 1.0)) * (min(wind_mag, 3.0) * 0.0042 * w_flut);
		if (garment_layer_tier > 0) {
			float tier_guard = float(garment_layer_tier) * 0.0012 * clamp(wind_mag * 0.35 + abs(aero_jump_billow), 0.0, 1.5);
			flut_disp += rad_out * (tier_guard * flut_v);
		}
		if (abs(aero_jump_billow) > 0.001) {
			flut_disp += (rad_out * 0.016 + vec3(0.0, 0.010, 0.0)) * clamp(aero_jump_billow, -1.0, 1.2) * w_flut;
		}
		flut_disp *= active_aero;
		float disp_len = length(flut_disp);
		if (disp_len > 0.032) {
			flut_disp *= (0.032 / disp_len);
		}
		VERTEX += flut_disp;
	}
	// Pillar 4: Per-vertex GPU Outer-Surface Skirt Barrier for OUTER_COAT (preserves outer-shell vs inner-lining thickness)
	if (use_outer_skirt_barrier && abs(CUSTOM0.z) > 0.01 && VERTEX.y < outer_skirt_env_bounds.w) {
		vec2 d_xz = VERTEX.xz - outer_skirt_env_bounds.xy;
		float r_cur = length(d_xz);
		if (r_cur > 0.001) {
			vec2 r_dir = d_xz / r_cur;
			float az_b = atan(d_xz.x, -d_xz.y);
			float u_b = fract(0.5 + az_b / 6.2831853);
			float v_b = clamp((outer_skirt_env_bounds.w - VERTEX.y) / max(outer_skirt_env_bounds.w - outer_skirt_env_bounds.z, 0.1), 0.0, 1.0);
			float r_env = textureLod(outer_skirt_env_tex, vec2(u_b, v_b), 0.0).r;
			float layer_thick = clamp(CUSTOM0.w, -0.002, 0.025) + ((dot(NORMAL.xz, r_dir) >= 0.0) ? 0.0055 : 0.0010);
			float r_min_shell = r_env + layer_thick;
			float y_gate = smoothstep(outer_skirt_env_bounds.w, outer_skirt_env_bounds.w - 0.04, VERTEX.y);
			float r_target = mix(r_cur, max(r_cur, r_min_shell), y_gate);
			if (r_target > r_cur) {
				VERTEX.xz = outer_skirt_env_bounds.xy + r_dir * r_target;
			}
		}
	}
	if (arm_guard_elbow_l.w > 0.0) {
		vec3 arm_pos = VERTEX;
		vec3 arm_nrm = NORMAL;
		lay_over_arms(arm_pos, arm_nrm, 1.0 - lat_gate);
		VERTEX = arm_pos;
		NORMAL = arm_nrm;
	}
	if (mounted_envelope_active) {
		// What fits the body stays on it: trousers, a vest or a tucked blouse would open and show the skin if the saddle or the
		// rider's own back (the fourth capsule) pushed them. Cloth hangs where it is bound to the lattice, also while that
		// rests, as under short skirts and at a distance
		float hangs = clamp(abs(CUSTOM0.z), 0.0, 1.0);
		vec3 wp_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float toff = mounted_tier_offset;
		for (int iter_m = 0; iter_m < 2; iter_m++) {
			wp_m = _push_out_capsule(wp_m, mount_env_a0, mount_env_b0, mount_env_r0 + toff);
			wp_m = _push_out_capsule(wp_m, mount_env_a1, mount_env_b1, mount_env_r1 + toff);
			wp_m = _push_out_capsule(wp_m, mount_env_a2, mount_env_b2, mount_env_r2 + toff);
			wp_m = mix(wp_m, _push_out_capsule(wp_m, mount_env_a3, mount_env_b3, mount_env_r3 + toff), hangs);
		}
		VERTEX = mix(VERTEX, (inverse(MODEL_MATRIX) * vec4(wp_m, 1.0)).xyz, hangs);
	}
	if (mane_flow > 0.0) {
		VERTEX += mane_flow_offset(v_local_pos, CUSTOM0.y);
	} else if (is_hair && CUSTOM0.y > 0.001 && (hair_wave_amp > 0.0001 || (use_seamfree_fur_detail && abs(aero_jump_billow) > 0.001))) {
		float hw_flex = clamp(CUSTOM0.y, 0.0, 1.0);
		float hw_wmag = length(hair_wind_local);
		float hw_env = clamp(hw_wmag / 14.0, 0.0, 1.35) * hw_flex;
		vec3 hw_disp = vec3(0.0);
		if (use_seamfree_fur_detail) {
			// Welded closed-manifold fur (Alt FM2): evaluate C-infinity continuous 3D spatial wave purely from welded v_local_pos
			// (zero atan2/fposmod wrap jumps, zero UV-seam split-normal tears, strictly outward-flared over ears/breastplate/pommel!)
			vec3 fur_rad = normalize(vec3(v_local_pos.x * 1.35, max(0.08, v_local_pos.y - 0.86) * 0.72, 0.0) + vec3(0.0001, 0.0001, 0.0));
			vec3 fur_lat = normalize(vec3(-fur_rad.y * 0.45, fur_rad.x * 0.45, 0.85));
			float ph1 = hair_wave_k * (v_local_pos.z * 1.30 - v_local_pos.y * 0.85) - hair_wave_omega * hair_wave_time + v_local_pos.x * 3.8;
			float ph2 = hair_wave_k * (v_local_pos.y * 1.40 + v_local_pos.z * 0.70) - hair_wave_omega * 1.22 * hair_wave_time - v_local_pos.x * 4.6;
			float tip_w = smoothstep(0.04, 0.78, hw_flex);
			hw_disp = (fur_rad * (0.24 + 0.76 * sin(ph1)) * 0.70 + vec3(0.0, sin(ph2), 0.0) * 0.78 + fur_lat * cos(ph2) * 0.50) * (min(hair_wave_amp, 0.042) * clamp(hw_wmag / 12.0, 0.0, 1.35) * tip_w);
			if (hw_wmag > 0.05) {
				vec3 hw_wdir = hair_wind_local / max(hw_wmag, 0.001);
				vec3 fur_bend = hw_wdir * (clamp(hw_wmag / 19.0, 0.0, 1.25) * 0.024 * tip_w);
				float in_r = dot(fur_bend, fur_rad);
				if (in_r < 0.0) {
					fur_bend -= fur_rad * in_r;
				}
				fur_bend += fur_rad * (clamp(hw_wmag / 20.0, 0.0, 1.0) * 0.010 * tip_w);
				hw_disp += fur_bend;
			}
			if (abs(aero_jump_billow) > 0.001) {
				float jb = clamp(aero_jump_billow, -1.05, 1.40);
				// Smooth top-to-bottom fur cascade: lower cheek & sternum brisket locks whip with subtle vertical phase lag!
				float tier_lag = clamp((1.30 - v_local_pos.y) / 0.85, 0.0, 1.0);
				float cascade = (hair_wave_time > 0.0001) ? (0.38 * sin(hair_wave_omega * hair_wave_time - tier_lag * 2.15) * abs(jb)) : 0.0;
				float jb_eff = jb + cascade;
				vec3 out_lift = (jb_eff >= 0.0)
					? (fur_rad * 0.024 + vec3(0.0, 0.038, 0.0)) * jb_eff
					: (fur_rad * 0.006 + vec3(0.0, 0.032, 0.012)) * jb_eff;
				hw_disp += out_lift * tip_w;
			}
			float is_clump = clamp(CUSTOM0.w, 0.0, 1.0);
			if (is_clump > 0.5) {
				float cl_phi = CUSTOM0.x;
				float act_cl = clamp(hw_wmag / 10.5 + abs(aero_jump_billow) * 0.92, 0.0, 1.40);
				float cl_s1 = sin(hair_wave_omega * hair_wave_time - cl_phi);
				float cl_s2 = cos(hair_wave_omega * 2.0 * hair_wave_time - cl_phi * 1.37);
				vec3 peel_dir = normalize(fur_rad * 0.84 + vec3(0.0, 0.42, 0.0));
				vec3 clump_peel = peel_dir * ((0.012 + 0.024 * max(0.0, cl_s1)) * act_cl);
				vec3 clump_whip = (fur_rad * (cl_s1 * 0.014) + vec3(0.0, cl_s1 * 0.026, 0.0) + fur_lat * (cl_s2 * 0.016)) * act_cl;
				hw_disp += (clump_peel + clump_whip) * tip_w;
			}
			// Never push inward past -2.0 mm along outward radial fur vector (keeps ears, breastplate & skull 100% clip-free!)
			float rad_proj = dot(hw_disp, fur_rad);
			if (rad_proj < -0.0020 * tip_w) {
				hw_disp -= fur_rad * (rad_proj + 0.0020 * tip_w);
			}
			float max_d = 0.064;
			float d_len = length(hw_disp);
			if (d_len > max_d) {
				hw_disp *= (max_d / d_len);
			}
		} else {
			float hw_phi = CUSTOM0.x;
			float hw_v = clamp(UV.y, 0.0, 1.0);
			float hw_ph = hair_wave_k * hw_v - hair_wave_omega * hair_wave_time + hw_phi;
			float hw_s1 = sin(hw_ph);
			float hw_s2 = cos(hw_ph * 1.55 + hw_phi * 1.7);
			vec3 hw_lat = normalize(cross(NORMAL, vec3(0.0, 1.0, 0.0)) + vec3(0.0001, 0.0, 0.0));
			hw_disp = (NORMAL * hw_s1 * 0.68 + hw_lat * hw_s2 * 0.58) * (hair_wave_amp * hw_env);
		}
		VERTEX += hw_disp;
	}
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (covert_lift > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) { // along the line of sight, so that nothing moves in the picture; the shadow map of the sun keeps the real place
		vec3 sight = CAMERA_POSITION_WORLD - v_world_pos;
		float far = max(length(sight), 0.0001);
		float lift = min(covert_lift, far * 0.1) * COLOR.a * smoothstep(-0.02, 0.06, dot(v_world_normal, sight / far));
		VERTEX += (inverse(MODEL_MATRIX) * vec4(sight / far * lift, 0.0)).xyz;
	}
}

void fragment() {
	// Keep strict backface culling on base body/face meshes, while allowing hair, wings, and modular garments
	// (open coat linings, flared skirts, fairy shawls) to render shaded undersides cleanly.
	// The inside of her cheeks and the lips where they turn inwards (UV2 of her living face), seen in her open mouth
	bool in_mouth = is_face_sdf && mouth_line_shown < 0.98 && (!FRONT_FACING || v_uv2.x > 0.3);
	// Thin wing skin (`wing_shadow_through`, without an outline: COLOR.a) has a sheet of its own for each side, and only the one whose side looks at the
	// camera may show. The single face tells which: the carried normal looks away from the real side where a folding wing swings the skin far round an arm bone.
	bool thin_skin = wing_shadow_through > 0.001 && COLOR.a < 0.02;
	vec3 skin_normal = NORMAL;
	if (wing_shadow_through > 0.001) { // the whole wing, not `thin_skin` alone: dFdx needs four neighbouring pixels that all come this way
		skin_normal = normalize((VIEW_MATRIX * vec4(v_world_normal, 0.0)).xyz + vec3(0.0, 0.0, 0.00001));
		vec3 flat_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
		flat_normal *= dot(flat_normal, VIEW) < 0.0 ? -1.0 : 1.0;
		skin_normal = normalize(mix(flat_normal, skin_normal, smoothstep(0.0, 0.5, dot(flat_normal, skin_normal)))); // there the real surface lights it
	}
	if (!is_hair && !use_uv2_palette && !is_sheer_fabric && !use_vertex_color && (wing_translucency_strength <= 0.001 || wing_shadow_through > 0.001) && !FRONT_FACING && !in_mouth) {
		discard;
	}
	// Flip view-space NORMAL on two-sided garment inner linings, wings & sculpted fur/hair locks so Fresnel rim, velvet fuzz & ndotl evaluate cleanly!
	if (thin_skin) {
		NORMAL = skin_normal;
	} else if ((use_uv2_palette || is_hair || wing_translucency_strength > 0.001) && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// Compute glTF V-aware trim weight once so lace, tartan, quilted, and ermine all match UV2 convention
	float uv2_trim = invert_uv2_y ? (1.0 - clamp(UV2.y, 0.0, 1.0)) : clamp(UV2.y, 0.0, 1.0);
	// 0. Opaque-pass sheer / Chantilly lace / tinted lens Interleaved Gradient Noise dither
	// (Skipped when use_couture_lace_scissor handles clean MSAA floral lace cutouts!)
	if (is_sheer_fabric && !use_couture_lace_scissor) {
		float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		float eff_op = sheer_opacity;
		if (garment_pattern_id == 2) {
			vec2 luv = fract(UV * vec2(18.0, 18.0)) - vec2(0.5);
			float r_l = length(luv);
			float petal = 0.24 + 0.09 * cos(atan(luv.y, luv.x) * 6.0);
			float lace_solid = smoothstep(petal + 0.04, petal - 0.04, r_l);
			float net = max(1.0 - smoothstep(0.02, 0.06, abs(luv.x)), 1.0 - smoothstep(0.02, 0.06, abs(luv.y)));
			eff_op = clamp(max(lace_solid * 0.92, net * 0.45) * max(sheer_opacity, 0.45) + uv2_trim * 0.65, 0.08, 1.0);
		}
		if (ign > eff_op) {
			discard;
		}
	}
	if (occluded_bottom_max_y > 0.0 && v_local_pos.y < occluded_bottom_max_y) {
		discard;
	}
	// 0b. Azimuth-aware covered-torso fragment discard (INNER_TOP strictly inside sealed MID_TOP + sweetheart cup arch, armhole-safe)
	if (occluded_mid_top_profile.y > occluded_mid_top_profile.x) {
		float h_sc_occ = clamp(occluded_mid_top_profile.z / 1.116, 0.85, 1.16);
		float y_span_occ = max(0.035, max(occluded_mid_top_profile.y, occluded_mid_top_profile.w) - occluded_mid_top_profile.z);
		float above_arm = clamp((v_local_pos.y - occluded_mid_top_profile.z) / y_span_occ, 0.0, 1.0);
		float max_occ_x = mix(0.102, 0.064, pow(above_arm, 0.60)) * h_sc_occ;
		if (abs(v_local_pos.x) < max_occ_x) {
			float rad_xz = max(length(v_local_pos.xz), 0.001);
			float cos_az = v_local_pos.x / rad_xz;
			float front_w = clamp(-v_local_pos.z / rad_xz, -1.0, 1.0);
			float az_blend = front_w * front_w;
			float y_top_az = (front_w >= 0.0)
				? mix(occluded_mid_top_profile.z, occluded_mid_top_profile.y, az_blend)
				: mix(occluded_mid_top_profile.z, occluded_mid_top_profile.w, az_blend);
			float cup_d_f = (abs(cos_az) - 0.42) / 0.25;
			y_top_az += occluded_mid_top_cup_arch * exp(-(cup_d_f * cup_d_f)) * max(0.0, front_w);
			if (v_local_pos.y >= occluded_mid_top_profile.x && v_local_pos.y <= y_top_az - 0.006) {
				discard;
			}
		}
	}
	// 1. 7-Zone quantized body occlusion discard
	if (use_body_zone_mask && hidden_body_zones > 0) {
		int zone_id = int(round(texture(body_zones_tex, UV).r * 255.0 / 32.0));
		if (zone_id >= 1 && zone_id <= 7 && ((hidden_body_zones >> (zone_id - 1)) & 1) == 1) {
			discard;
		}
	}

	// 2. Base albedo, hair gradient, skin-only tint mask & 3-channel RGB palette recoloring
	vec4 tex_albedo = texture(albedo_tex, UV);
	if (is_face_sdf) {
		// Neutralize VRoid's baked orange mouth-corner paint [200,79,51] inside mouth UV region so
		// our canonical lip_detail_tex & face_makeup_tex paint on a 100% clean neutral skin canvas.
		float mx = smoothstep(0.42, 0.45, UV.x) * (1.0 - smoothstep(0.55, 0.58, UV.x));
		float my = smoothstep(0.71, 0.73, UV.y) * (1.0 - smoothstep(0.78, 0.81, UV.y));
		float mouth_clean_w = mx * my;
		tex_albedo.rgb = mix(tex_albedo.rgb, vec3(0.943, 0.890, 0.867), mouth_clean_w);
	}
	vec3 col = tex_albedo.rgb;
	if (is_bare_cranium) {
		discard;
	} else if (is_shaved_stubble) {
		// Clean uniform sculpted hairline fade + true-skin razor slits + stochastic follicle stipple
		float v_lim = 0.96;
		if (UV.y > v_lim) {
			discard;
		}
		if (UV.x >= 0.27 && UV.x <= 0.37 && UV.y >= 0.50 && UV.y <= 0.76) {
			float diag = (UV.x - 0.32) * 1.45 + (UV.y - 0.63) * 0.85;
			float s1 = 1.0 - smoothstep(0.004, 0.0085, abs(diag - 0.022));
			float s2 = 1.0 - smoothstep(0.004, 0.0085, abs(diag + 0.022));
			float win = smoothstep(0.275, 0.295, UV.x) * (1.0 - smoothstep(0.345, 0.365, UV.x))
				* smoothstep(0.51, 0.54, UV.y) * (1.0 - smoothstep(0.72, 0.75, UV.y));
			if (max(s1, s2) * win > 0.35) {
				discard;
			}
		}
		vec2 cell = floor(UV * vec2(320.0, 240.0));
		float grain = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		float fade_t = clamp((v_lim - UV.y) / 0.12, 0.0, 1.0);
		if (fade_t < 0.99 && grain > fade_t) {
			discard;
		}
		vec3 skin_canvas = stubble_skin_color.rgb * vec3(0.875, 0.770, 0.725);
		float stipple = 0.76 + 0.24 * grain;
		vec3 buzz_col = mix(skin_canvas, hair_root_color.rgb, 0.66);
		col = mix(skin_canvas, buzz_col, clamp((0.35 + 0.65 * fade_t) * stipple, 0.0, 0.94));
		if (painted_hair && g_anime_shader_style == 0) {
			col = stubble_paint(skin_canvas, hair_root_color.rgb, clamp((0.35 + 0.65 * fade_t) * stipple, 0.0, 0.94));
		}
		if (tex_albedo.r < 0.45) {
			discard;
		}
	} else if (is_hair) {
		if (use_seamfree_fur_detail) {
			float det_r = clamp(tex_albedo.r, 0.14, 1.0);
			float tip_lum = dot(hair_tip_color.rgb, vec3(0.299, 0.587, 0.114));
			vec3 hair_base = mix(hair_root_color.rgb, hair_tip_color.rgb, smoothstep(0.18, 0.62, det_r));
			float warm_crev_w = clamp((hair_root_color.r - hair_root_color.b) / 0.14, 0.0, 1.0);
			vec3 cool_light_crev = hair_root_color.rgb * vec3(0.80, 0.85, 0.98);
			vec3 warm_light_crev = hair_root_color.rgb * vec3(0.93, 0.84, 0.72);
			vec3 light_crev = mix(cool_light_crev, warm_light_crev, warm_crev_w);
			vec3 dark_crev = max(hair_root_color.rgb * 0.78, vec3(0.045, 0.016, 0.009));
			vec3 crev_col = mix(dark_crev, light_crev, smoothstep(0.32, 0.58, tip_lum));
			col = mix(crev_col, hair_base, smoothstep(0.16, 0.50, det_r));
			float dark_w = 1.0 - smoothstep(0.05, 0.22, tip_lum);
			vec3 matte_ridge = hair_tip_color.rgb * 1.15 + vec3(0.04, 0.02, 0.01);
			col = mix(col, matte_ridge, smoothstep(0.54, 0.88, det_r) * dark_w * 0.55);
			if (painted_light > 0.0) {
				float tone = smoothstep(0.18, 0.62, tex_albedo.r);
				vec3 drawn = mix(hair_root_color.rgb, hair_tip_color.rgb, tone);
				drawn.g *= 1.0 - hair_aurora * 0.42 * tone * (1.0 - tone);
				vec3 lit_strand = mix(sqrt(drawn), vec3(1.0), 0.3) * mix(vec3(1.0), mix(vec3(1.04, 0.98, 0.82), vec3(0.88, 1.03, 0.98), tone), hair_aurora);
				drawn = mix(drawn, lit_strand, clamp((tex_albedo.g - tex_albedo.r) / max(1.0 - tex_albedo.r, 0.02), 0.0, 1.0));
				drawn *= pow(vec3(mix(0.22, 1.0, clamp(tex_albedo.b / max(tex_albedo.r, 0.02), 0.0, 1.0))), mix(vec3(1.0), vec3(1.0, 1.10, 0.84), hair_aurora) * hair_shade_power);
				col = mix(col, drawn, painted_light);
			}
			if (use_hair_flow) {
				vec4 hflow_sf = texture(hair_flow_tex, vec2(fract(UV.x * 0.55), clamp(UV.y, 0.0, 1.0)));
				col *= mix(0.95, 1.03, hflow_sf.r) * mix(0.93, 1.0, hflow_sf.b);
			}
			if (!FRONT_FACING) {
				col *= 0.90;
			}
		} else {
			vec3 hair_grad = mix(hair_root_color.rgb, hair_tip_color.rgb, clamp(UV.y, 0.0, 1.0));
			col = tex_albedo.rgb * hair_grad;
			if (hair_accent_mode > 0) {
				float streak_w = 0.0;
				if (hair_accent_mode == 1) {
					streak_w = smoothstep(0.44, 0.86, UV.y) * smoothstep(0.095, -0.025, v_local_pos.y);
				} else if (hair_accent_mode == 2) {
					streak_w = clamp(v_hair_c0.z, 0.0, 1.0) * smoothstep(0.06, 0.28, UV.y);
				} else if (hair_accent_mode == 3) {
					float temple_x = smoothstep(0.050, 0.068, abs(v_local_pos.x));
					float front_z = smoothstep(0.032, -0.012, v_local_pos.z);
					float below_crown = smoothstep(0.072, 0.015, v_local_pos.y);
					streak_w = temple_x * front_z * below_crown * smoothstep(0.05, 0.24, UV.y);
				}
				vec3 streak_rgb = tex_albedo.rgb * hair_trim_color.rgb * mix(0.88, 1.06, clamp(UV.y, 0.0, 1.0));
				col = mix(col, streak_rgb, clamp(streak_w * 0.92, 0.0, 0.94));
			}
			if (use_hair_flow) {
				vec4 hflow = texture(hair_flow_tex, vec2(fract(UV.x * 0.42), clamp(UV.y, 0.0, 1.0)));
				col *= mix(0.90, 1.03, hflow.r);
				col *= mix(0.84, 1.0, hflow.b);
				float v_groove = 1.0 - smoothstep(0.015, 0.085, abs(abs(UV.x - 0.5) - 0.16));
				col *= (1.0 - 0.055 * v_groove * smoothstep(0.05, 0.35, UV.y));
				col = mix(col, hair_root_color.rgb * 0.48, clamp(hflow.a * 0.12, 0.0, 0.16));
			}
			if (!FRONT_FACING) {
				col *= 0.72;
			}
		}
	} else {
		vec3 effective_tint = use_skin_mask ? mix(vec3(1.0), base_tint.rgb, texture(skin_mask_tex, UV).r) : base_tint.rgb;
		if (is_tack_gold_matcap && use_palette_mask) { // only plain leather: what the palette and, by a quarter of alpha, the tack's own colours leave over
			vec4 share = texture(palette_mask_tex, UV);
			float black = 1.0 - clamp(share.r + share.g + share.b, 0.0, 1.0);
			effective_tint = mix(vec3(1.0), base_tint.rgb, clamp((black - 4.0 * share.a) / max(black, 0.01), 0.0, 1.0));
		}
		col = tex_albedo.rgb * effective_tint;
		if (use_vertex_color) {
			col *= COLOR.rgb;
			if (painterly_dapple_strength > 0.001) {
				vec3 wp = v_world_pos;
				float b1 = sin(wp.x * 0.72 + cos(wp.z * 0.64 + wp.y * 0.45)) * cos(wp.z * 0.68 - sin(wp.x * 0.58));
				float b2 = sin(wp.x * 2.35 - wp.z * 1.95 + wp.y * 1.80) * cos(wp.z * 2.65 + wp.x * 1.45);
				float brush = b1 * 0.62 + b2 * 0.38;
				col *= vec3(1.0 + brush * painterly_dapple_strength * 0.85, 1.0 + brush * painterly_dapple_strength * 0.95, 1.0 - brush * painterly_dapple_strength * 0.45);
			}
		}
	}

	float muz_w = 0.0;
	float paw_w = 0.0;
	if (use_mount_body_zones) {
		vec4 bzones = texture(palette_mask_tex, UV);
		float paw_cut = clamp(1.0 - mount_stocking_height * 0.88, 0.06, 0.98);
		paw_w = (mount_stocking_height > 0.005) ? (smoothstep(paw_cut - 0.03, paw_cut + 0.03, bzones.b) * smoothstep(0.005, 0.03, bzones.b)) : 0.0;
		float belly_w = clamp(bzones.r, 0.0, 1.0);
		muz_w = clamp(bzones.g, 0.0, 1.0);
		float trim_w = clamp(bzones.a, 0.0, 1.0) * (1.0 - max(muz_w, paw_w));
		vec3 zc = primary_color.rgb;
		zc = mix(zc, secondary_color.rgb, belly_w);
		zc = mix(zc, trim_color.rgb, trim_w);
		zc = mix(zc, mount_muzzle_color.rgb, muz_w);
		zc = mix(zc, mount_paw_tips_color.rgb, paw_w);
		col = zc * max(tex_albedo.rgb, vec3(0.001));
	} else if (use_palette_mask) {
		vec3 pmask = texture(palette_mask_tex, UV).rgb;
		float raw_sum = pmask.r + pmask.g + pmask.b;
		float total_w = clamp(raw_sum, 0.0, 1.0);
		vec3 recolored = (pmask.r * primary_color.rgb + pmask.g * secondary_color.rgb + pmask.b * trim_color.rgb) / max(raw_sum, 0.0001);
		col = mix(col, recolored * max(tex_albedo.rgb, vec3(0.001)), total_w);
	}

	if (use_uv2_palette) {
		vec3 pal = mix(primary_color.rgb, secondary_color.rgb, clamp(UV2.x, 0.0, 1.0));
		pal = mix(pal, trim_color.rgb, uv2_trim);
		float pat_inv = 1.0 / max(garment_pattern_scale, 0.40);
		float body_gate = 1.0 - uv2_trim;
		// Procedural fabric & anime dress-up patterns (0=Plain, 1=Plaid, 2=Lace, 3=Maille, 4=Diamonds, 5=Ermine, 6=Polka Dots, 7=Stars, 8=Hearts, 9=Stripes)
		if (garment_pattern_id == 1) {
			vec2 puv = fract(UV * (10.0 * pat_inv));
			float sx = step(0.18, puv.x) * (1.0 - step(0.30, puv.x)) + step(0.68, puv.x) * (1.0 - step(0.76, puv.x));
			float sy = step(0.18, puv.y) * (1.0 - step(0.30, puv.y)) + step(0.68, puv.y) * (1.0 - step(0.76, puv.y));
			float plaid = clamp((sx + sy) * 0.55, 0.0, 1.0);
			float thin_g = (1.0 - smoothstep(0.015, 0.032, abs(puv.x - 0.5))) + (1.0 - smoothstep(0.015, 0.032, abs(puv.y - 0.5)));
			pal = mix(pal, secondary_color.rgb * 0.82, plaid * 0.65 * body_gate);
			pal = mix(pal, trim_color.rgb, clamp(thin_g, 0.0, 1.0) * 0.52 * body_gate);
		} else if (garment_pattern_id == 2) {
			vec2 luv = fract(UV * (18.0 * pat_inv)) - vec2(0.5);
			float r_l = length(luv);
			float petal = 0.24 + 0.08 * cos(atan(luv.y, luv.x) * 6.0);
			float flor = 1.0 - smoothstep(petal - 0.04, petal + 0.04, r_l);
			pal = mix(pal, mix(secondary_color.rgb, vec3(1.0), 0.25), flor * 0.48 * body_gate);
		} else if (garment_pattern_id == 3) {
			vec2 cuv = fract(UV * (28.0 * pat_inv)) - vec2(0.5);
			float ring = 1.0 - smoothstep(0.04, 0.09, abs(length(cuv) - 0.32));
			pal = mix(pal * 0.74, pal * 1.18 + vec3(0.06), ring);
		} else if (garment_pattern_id == 4) {
			vec2 d_grid = vec2(UV.x + UV.y, UV.x - UV.y) * (8.5 * pat_inv);
			vec2 d_id = floor(d_grid);
			vec2 quv = fract(d_grid) - vec2(0.5);
			float checker = mod(d_id.x + d_id.y, 2.0);
			float seam = 1.0 - smoothstep(0.02, 0.055, min(0.5 - abs(quv.x), 0.5 - abs(quv.y)));
			pal = mix(pal, secondary_color.rgb, checker * 0.62 * body_gate);
			pal = mix(pal, trim_color.rgb, seam * 0.45 * body_gate);
		} else if (garment_pattern_id == 5) {
			vec2 euv = fract(UV * (14.0 * pat_inv)) - vec2(0.5);
			float spot = 1.0 - smoothstep(0.07, 0.13, length(euv * vec2(1.4, 0.85)));
			float ermine_zone = clamp(UV2.x + uv2_trim * 0.4, 0.0, 1.0);
			pal = mix(pal, vec3(0.09, 0.07, 0.10), spot * ermine_zone * 0.85);
		} else if (garment_pattern_id == 6) {
			vec2 g_dot = UV * (13.0 * pat_inv);
			float row_odd = mod(floor(g_dot.y), 2.0);
			vec2 duv = fract(vec2(g_dot.x + row_odd * 0.5, g_dot.y)) - vec2(0.5);
			float dot_m = 1.0 - smoothstep(0.21, 0.25, length(duv));
			pal = mix(pal, secondary_color.rgb, dot_m * 0.90 * body_gate);
		} else if (garment_pattern_id == 7) {
			vec2 g_st = UV * (10.5 * pat_inv);
			float st_odd = mod(floor(g_st.y), 2.0);
			vec2 suv = fract(vec2(g_st.x + st_odd * 0.5, g_st.y)) - vec2(0.5);
			float astroid = pow(abs(suv.x * 2.9), 0.58) + pow(abs(suv.y * 2.9), 0.58);
			float star_m = 1.0 - smoothstep(0.86, 1.02, astroid);
			vec2 muv = fract(vec2(g_st.x + st_odd * 0.5 + 0.5, g_st.y + 0.48)) - vec2(0.5);
			float mini_s = 1.0 - smoothstep(0.05, 0.085, length(muv));
			pal = mix(pal, secondary_color.rgb, mini_s * 0.78 * body_gate);
			pal = mix(pal, trim_color.rgb * 1.08, star_m * 0.92 * body_gate);
		} else if (garment_pattern_id == 8) {
			vec2 g_ht = UV * (11.0 * pat_inv);
			float ht_odd = mod(floor(g_ht.y), 2.0);
			vec2 huv = (fract(vec2(g_ht.x + ht_odd * 0.5, g_ht.y)) - vec2(0.5)) * vec2(2.6, -2.6);
			if (invert_flutter_v) {
				huv.y = -huv.y;
			}
			huv.y -= 0.16;
			float h_y = huv.y - 0.52 * sqrt(max(abs(huv.x), 0.001));
			float h_d = length(vec2(huv.x, h_y));
			float heart_fill = 1.0 - smoothstep(0.52, 0.59, h_d);
			float heart_rim = (1.0 - smoothstep(0.58, 0.65, h_d)) * (1.0 - heart_fill);
			pal = mix(pal, trim_color.rgb, heart_rim * 0.75 * body_gate);
			pal = mix(pal, secondary_color.rgb, heart_fill * 0.90 * body_gate);
		} else if (garment_pattern_id == 9) {
			float su = fract(UV.x * (16.0 * pat_inv));
			float ribbon = smoothstep(0.22, 0.26, su) * (1.0 - smoothstep(0.74, 0.78, su));
			float pin = (1.0 - smoothstep(0.015, 0.04, abs(su - 0.16))) + (1.0 - smoothstep(0.015, 0.04, abs(su - 0.84)));
			pal = mix(pal, secondary_color.rgb, ribbon * 0.82 * body_gate);
			pal = mix(pal, trim_color.rgb, clamp(pin, 0.0, 1.0) * 0.68 * body_gate);
		}
		if (!FRONT_FACING) {
			pal *= 0.78;
		}
		col = pal * max(tex_albedo.rgb, vec3(0.001));
	}

	// 2b. Couture Overhaul Packed Atlases (Filigree, Rose-Damask Brocade, MSAA Lace Scissor, Calligraphic Ink, Normal & Crevice AO)
	if (use_couture_atlas) {
		vec2 cuv = UV * couture_uv_scale;
		vec4 c_fl = texture(couture_filigree_lace_tex, cuv);
		vec4 c_ilm = texture(couture_ilm_ao_tex, cuv);
		if (use_couture_lace_scissor) {
			// Crisp anti-aliased scalloped Chantilly floral lace cutouts (zero IGN static noise!)
			float lace_solid = max(c_fl.b, max(c_fl.r * 0.9, uv2_trim));
			if (lace_solid < 0.42) {
				discard;
			}
		}
		// Woven Rose-Damask Jacquard brocade sheen modulation on primary fabric (readable on both lit & shadow sides)
		if (couture_damask_intensity > 0.001) {
			float dam = c_fl.g * (1.0 - uv2_trim);
			vec3 dam_col = mix(col * 0.74, col * 1.22 + vec3(0.04, 0.015, 0.025), dam);
			col = mix(col, dam_col, clamp(couture_damask_intensity * 0.82, 0.0, 1.0));
		}
		// Razor-sharp Baroque Gold Filigree scrollwork & rose-vine embroidery -> trim_color
		float fil_m = clamp(c_fl.r * couture_filigree_intensity, 0.0, 1.0);
		if (fil_m > 0.01) {
			col = mix(col, trim_color.rgb * 1.06, fil_m);
		}
		// Under-ruffle / under-swag / seam contact AO + optional cloth-drape baked AO
		float ao_gate = (couture_filigree_intensity > 0.001 || couture_ink_intensity > 0.001 || use_couture_baked_ao) ? 0.75 : 0.0;
		if (ao_gate > 0.01) {
			float c_ao = clamp(c_ilm.g, 0.35, 1.0);
			if (use_couture_baked_ao) {
				c_ao *= clamp(texture(couture_baked_ao_tex, cuv).r, 0.42, 1.0);
			}
			vec3 ao_tint = mix(col * vec3(0.56, 0.42, 0.54), col, smoothstep(0.25, 1.0, c_ao));
			col = mix(col, ao_tint, ao_gate);
		}
		// Calligraphic anime inner seam, corset boning & pleat crease ink lines (rich dark rose-burgundy)
		if (couture_ink_intensity > 0.001 && c_fl.a > 0.04) {
			vec3 ink_col = mix(col * vec3(0.32, 0.14, 0.22), vec3(0.18, 0.05, 0.10), 0.38);
			col = mix(col, ink_col, clamp(c_fl.a * couture_ink_intensity, 0.0, 0.85));
		}
		// Tangent-space brocade / cloth-drape normal map (+ subtle micro-thread relief in Option C)
		if (use_couture_normal) {
			vec3 n_sample = texture(couture_normal_tex, cuv).rgb;
			if (couture_style == 2) {
				vec2 weave = sin(UV * vec2(180.0, 180.0)) * 0.045;
				n_sample.rg = clamp(n_sample.rg + weave, vec2(0.0), vec2(1.0));
			}
			NORMAL_MAP = n_sample;
			NORMAL_MAP_DEPTH = couture_normal_depth;
		}
	}

	// Infinity Nikki Tactile Couture Micro-Weave Thread Normal (mip-safe analytic 2/2 Jacquard Satin-Twill on ALL Style 0 UV2 garments + fine brushed fur on Style 0 mounts!)
	if (g_anime_shader_style == 0 && !is_jewelry_mode && !is_face_sdf && !is_hair) {
		if (use_uv2_palette) {
			vec2 w_uv = UV * 155.0;
			vec2 fw = fwidth(w_uv);
			float weave_fade = 1.0 - smoothstep(0.16, 0.68, max(fw.x, fw.y));
			if (weave_fade > 0.01) {
				float wx = sin(w_uv.x * 6.2831853 + sin(w_uv.y * 6.2831853) * 0.45);
				float wy = cos(w_uv.y * 6.2831853 - cos(w_uv.x * 6.2831853) * 0.45);
				float twill = sin((w_uv.x + w_uv.y) * 3.14159265) * 0.38;
				vec2 wn = vec2(wx + twill, wy - twill) * (0.115 * weave_fade * (1.0 - uv2_trim * 0.50));
				if (use_couture_normal) {
					vec3 cn = texture(couture_normal_tex, UV * couture_uv_scale).rgb;
					NORMAL_MAP = vec3(clamp(cn.r + wn.x, 0.0, 1.0), clamp(cn.g + wn.y, 0.0, 1.0), cn.b);
					NORMAL_MAP_DEPTH = max(couture_normal_depth, 0.92);
				} else {
					NORMAL_MAP = vec3(0.5 + wn.x, 0.5 + wn.y, 1.0);
					NORMAL_MAP_DEPTH = 0.95;
				}
				col *= (1.0 + twill * 0.055 * weave_fade * (1.0 - uv2_trim * 0.6));
			}
		}
	}

	// Royal Tack Craft Relief: 3D Diamond-Quilted Velvet Shabrack (u in [0.36..0.64], G channel) + Supple Calfskin Saddle Leather (u < 0.36, R channel)
	if (is_tack_gold_matcap && use_palette_mask) {
		vec4 tk_tex = texture(palette_mask_tex, UV);
		vec3 tk_mask = tk_tex.rgb * step(0.5, tk_tex.a); // tack with a drawing of its own has a low alpha and takes no woven relief
		if (tk_mask.g > 0.45 && UV.x >= 0.36 && UV.x <= 0.64) {
			vec2 s_uv = clamp(vec2((UV.x - 0.40) / 0.20, (UV.y - 0.06) / 0.88), vec2(0.0), vec2(1.0));
			vec2 q_grid = s_uv * vec2(7.0, 9.0);
			vec2 d_uv = vec2(q_grid.x + q_grid.y, q_grid.x - q_grid.y);
			vec2 fw_q = fwidth(d_uv);
			float q_fade = 1.0 - smoothstep(0.22, 0.75, max(fw_q.x, fw_q.y));
			if (q_fade > 0.01) {
				vec2 cell_f = fract(d_uv) - vec2(0.5);
				float edge_d = min(0.5 - abs(cell_f.x), 0.5 - abs(cell_f.y));
				float groove = (1.0 - smoothstep(0.018, 0.095, edge_d)) * q_fade;
				float stitch_line = (1.0 - smoothstep(0.010, 0.042, edge_d)) * q_fade;
				float dome_lift = (1.0 - clamp(length(cell_f) * 1.75, 0.0, 1.0)) * q_fade;
				col *= mix(1.0, 1.16, dome_lift) * mix(1.0, 0.52, groove);
				float border_d = min(min(s_uv.x, 1.0 - s_uv.x), min(s_uv.y, 1.0 - s_uv.y));
				float inner_frame = (1.0 - smoothstep(0.009, 0.024, abs(border_d - 0.080))) * q_fade;
				float dash_w = 0.45 + 0.55 * smoothstep(0.20, 0.75, 0.5 + 0.5 * sin((d_uv.x - d_uv.y) * 31.4159));
				float gold_thread = clamp(inner_frame * 0.85 + stitch_line * dash_w * 0.52, 0.0, 0.90);
				col = mix(col, trim_color.rgb * 1.05, gold_thread);
				vec2 q_norm = -cell_f * (0.52 * q_fade);
				NORMAL_MAP = vec3(clamp(0.5 + q_norm.x, 0.05, 0.95), clamp(0.5 + q_norm.y, 0.05, 0.95), 1.0);
				NORMAL_MAP_DEPTH = 0.98;
			}
		} else if (tk_mask.r > 0.45 && UV.x < 0.36) {
			vec2 l_uv = UV * vec2(140.0, 140.0);
			vec2 fw_l = fwidth(l_uv);
			float l_fade = 1.0 - smoothstep(0.20, 0.75, max(fw_l.x, fw_l.y));
			if (l_fade > 0.01) {
				float lx = sin(l_uv.x * 6.2831853 + cos(l_uv.y * 5.1) * 0.7) * 0.045 * l_fade;
				float ly = cos(l_uv.y * 6.2831853 - sin(l_uv.x * 5.1) * 0.7) * 0.045 * l_fade;
				NORMAL_MAP = vec3(0.5 + lx, 0.5 + ly, 1.0);
				NORMAL_MAP_DEPTH = 0.34;
			}
		}
	}

	vec2 m_puv = (dot(v_uv2, v_uv2) > 0.00001) ? v_uv2 : v_uv;
	if (use_mount_pattern && mount_pattern_style > 0 && mount_pattern_intensity > 0.001) {
		if (use_mount_pattern_atlas) {
			int ti = clamp(mount_pattern_style - 1, 0, 8);
			int p_col = ti % 4;
			int p_row = ti / 4;
			vec2 tile_origin = vec2(float(p_col) * 0.25, float(p_row) * 0.25);
			vec2 pad = vec2(32.0 / 2048.0);
			vec2 inner = vec2(448.0 / 2048.0);
			vec2 raw_pat = m_puv * (1.65 / max(mount_pattern_scale, 0.45));
			vec4 mpat = textureGrad(mount_pattern_tex, tile_origin + pad + fract(raw_pat) * inner, dFdx(raw_pat) * inner, dFdy(raw_pat) * inner);
			float pat_env = use_mount_body_zones ? clamp(1.0 - 0.75 * muz_w - 0.65 * paw_w, 0.0, 1.0) : 1.0;
			vec3 pat_rgb = mix(mount_pattern_color.rgb, mix(mount_pattern_color.rgb, primary_color.rgb, 0.42) * 1.12, clamp(mpat.g, 0.0, 1.0));
			col = mix(col, pat_rgb, clamp(mpat.r * mount_pattern_intensity * pat_env, 0.0, 1.0));
		} else {
			vec4 mpat = texture(mount_pattern_tex, UV);
			float pat_w = (mount_pattern_style == 1) ? mpat.r : ((mount_pattern_style == 2) ? mpat.g : mpat.b);
			col = mix(col, mount_pattern_color.rgb, clamp(pat_w * mount_pattern_intensity, 0.0, 1.0));
		}
	}

	if (use_mount_surface_tex && mount_surface_style > 0 && mount_texture_relief > 0.001) {
		vec4 msurf = sample_mount_surface_tile(m_puv, mount_surface_style, mount_surface_uv_scale);
		float m_lum = dot(col, vec3(0.299, 0.587, 0.114));
		float w_boost = mix(1.0, 1.75, smoothstep(0.68, 0.92, m_lum));
		float grain_str = ((mount_surface_style >= 4) ? 0.072 : 0.052) * w_boost;
		if (m_lum > 0.70) {
			col *= mix(1.0 - grain_str * 1.35 * mount_texture_relief, 1.0 + grain_str * 0.40 * mount_texture_relief, clamp(msurf.r, 0.0, 1.0));
		} else {
			col *= (1.0 + (msurf.r - 0.5) * 2.0 * grain_str * mount_texture_relief);
		}
		if (mount_surface_style == 3) {
			float hatch_ink = clamp(msurf.a * 0.42 * mount_texture_relief, 0.0, 0.45);
			col = mix(col, col * vec3(0.45, 0.36, 0.48), hatch_ink);
		}
		if (!use_couture_normal) {
			NORMAL_MAP = vec3(msurf.gb, 1.0);
			NORMAL_MAP_DEPTH = mount_texture_relief * ((mount_surface_style >= 4) ? 0.34 : 0.22);
		}
	}

	if (!FRONT_FACING && wing_translucency_strength > 0.001) {
		col *= 0.88;
	}

	// 3. RGBA Makeup & facial detail compositing (melanin-aware linear luminance adaptation)
	float skin_lum = dot(col, vec3(0.299, 0.587, 0.114));
	float lum_adapt = mix(clamp(skin_lum * 2.2, 0.12, 1.0), 1.0, smoothstep(0.10, 0.65, skin_lum));
	float f_win = smoothstep(0.18, 0.195, UV.x) * (1.0 - smoothstep(0.805, 0.82, UV.x))
		* smoothstep(0.34, 0.355, UV.y) * (1.0 - smoothstep(0.805, 0.82, UV.y));

	if (use_makeup_mask) {
		vec4 mk = texture(face_makeup_tex, UV);
		vec3 target_blush = mix(col * vec3(1.18, 0.76, 0.80), blush_color.rgb * lum_adapt, clamp(skin_lum * 1.15, 0.22, 1.0));
		vec3 target_eyeshadow = mix(col * vec3(0.75, 0.62, 0.72), eyeshadow_color.rgb * lum_adapt, clamp(skin_lum * 1.15, 0.30, 1.0));

		float blush_m = mk.r;
		if (blush_style > 0 && use_face_features) {
			blush_m = texture(face_features_atlas, face_feat_tile_uv(UV, blush_style)).a * f_win;
		}
		col = mix(col, target_blush, clamp(blush_m * blush_intensity, 0.0, 1.0));
		col = mix(col, target_eyeshadow, clamp(mk.g * eyeshadow_intensity, 0.0, 1.0));
		// Warm upper-forehead/temple bangs cast shadow encoded in mk.b above UV.y < 0.48
		if (is_face_sdf && UV.y < 0.48 && bangs_shadow_intensity > 0.001) {
			float f_sh = mk.b * bangs_shadow_intensity * (1.0 - smoothstep(0.43, 0.48, UV.y));
			col *= mix(vec3(1.0), vec3(0.90, 0.76, 0.72), clamp(f_sh, 0.0, 0.85));
		}
		if (!use_lip_detail) {
			vec3 target_lip_fb = mix(col * vec3(1.06, 0.74, 0.80), lip_color.rgb * lum_adapt, clamp(skin_lum * 1.10, 0.22, 1.0));
			col = mix(col, target_lip_fb, clamp(mk.b * lip_intensity, 0.0, 1.0));
		}

		// Soft true-alpha watercolor subsurface melanin freckles via face_features_atlas Tiles 4..7 (ZERO binary edges)
		if (use_face_features && freckle_density > 0.001 && f_win > 0.001) {
			int f_pat = clamp((freckle_pattern > 0) ? freckle_pattern : 2, 1, 3);
			float cheek_gate = smoothstep(0.24, 0.30, UV.x) * (1.0 - smoothstep(0.70, 0.76, UV.x))
				* smoothstep(0.40, 0.46, UV.y) * (1.0 - smoothstep(0.71, 0.77, UV.y)) * f_win;
			if (cheek_gate > 0.001) {
				float raw_f = texture(face_features_atlas, face_feat_tile_uv(UV, 3 + f_pat)).a;
				float sun_veil = texture(face_features_atlas, face_feat_tile_uv(UV, 7)).a * cheek_gate;
				float hue_var = texture(face_features_atlas, face_feat_tile_uv(UV, 6)).r;

				col = mix(col, col * vec3(1.01, 0.91, 0.85), sun_veil * freckle_density * 0.42);
				float gamma_sz = mix(1.42, 0.72, clamp((freckle_size - 0.6) / 0.8, 0.0, 1.0));
				float soft_f = pow(clamp(raw_f, 0.0, 1.0), gamma_sz) * cheek_gate;

				vec3 natural_melanin = mix(vec3(0.46, 0.23, 0.13), vec3(0.48, 0.20, 0.15), clamp(hue_var, 0.0, 1.0));
				vec3 user_lin = clamp(freckle_color.rgb / max(max(freckle_color.r, max(freckle_color.g, freckle_color.b)), 0.12), vec3(0.20), vec3(1.0));
				vec3 freckle_pigment = col * mix(natural_melanin, user_lin * vec3(0.50, 0.25, 0.16), 0.45);

				float f_alpha = clamp(soft_f * freckle_density * 1.25, 0.0, 0.76);
				col = mix(col, freckle_pigment, f_alpha);
			}
		}

		// 5 discrete beauty mark selections in alpha >= 0.92 using exact canonical UV coordinates
		if (mole_selector > 0 && mk.a >= 0.92) {
			bool m_ule = distance(UV, vec2(0.66146, 0.60528)) < 0.022;
			bool m_ure = distance(UV, vec2(0.34099, 0.60528)) < 0.022;
			bool m_rll = distance(UV, vec2(0.44846, 0.78065)) < 0.022;
			bool m_lcb = distance(UV, vec2(0.68295, 0.64485)) < 0.022;
			bool show_m = (mole_selector == 1 && m_ule)
				|| (mole_selector == 2 && m_ure)
				|| (mole_selector == 3 && m_rll)
				|| (mole_selector == 4 && m_lcb)
				|| (mole_selector == 5 && (m_ule || m_rll));
			if (show_m) {
				col = mix(col, min(freckle_color.rgb * 0.42, col * 0.30), 0.90);
			}
		}
	}

	// 3a. V3 Multi-Style Anime Mouth, Dynamic Lip Fullness, Style-Locked Wet-Lip Gloss & Yaeba Fang
	if (use_lip_detail) {
		float m_win = smoothstep(0.39, 0.42, UV.x) * (1.0 - smoothstep(0.58, 0.61, UV.x))
			* smoothstep(0.68, 0.71, UV.y) * (1.0 - smoothstep(0.82, 0.85, UV.y));
		if (m_win > 0.001) {
			vec4 ld = texture(lip_detail_tex, mouth_tile_uv(UV, mouth_style));
			float eff_lip_op = clamp(max(lip_intensity, lip_gloss * 0.52), 0.0, 1.0);
			float sdf_t = mix(0.62, 0.22, max(lip_fullness, lip_gloss * 0.35));
			float lip_pad = smoothstep(sdf_t - 0.09, sdf_t + 0.11, ld.g) * m_win;
			vec3 target_lip = mix(col * vec3(1.06, 0.74, 0.80), lip_color.rgb * lum_adapt, clamp(skin_lum * 1.10, 0.22, 1.0));
			col = mix(col, target_lip, clamp(lip_pad * eff_lip_op, 0.0, 1.0));

			// Under-lip cel shadow tick (B < 0.46)
			float under_sh = smoothstep(0.46, 0.12, ld.b) * (0.26 + 0.44 * lip_fullness) * m_win;
			col = mix(col, col * vec3(0.74, 0.66, 0.72), clamp(under_sh, 0.0, 0.75));

			// Style-locked twin anime wet-lip gloss catchlights encoded in B > 0.53 (exact 0.0 when lip_gloss == 0.0)
			if (lip_gloss > 0.001) {
				float gloss_hi = smoothstep(0.53, 0.80, ld.b) * m_win;
				float wet_band = lip_pad * (1.0 - smoothstep(0.15, 0.35, ld.r)) * 0.26;
				vec3 gloss_col = mix(vec3(1.0, 0.98, 0.99), lip_color.rgb * 0.55 + vec3(0.65), 0.20);
				float gw = clamp((gloss_hi * 0.96 + wet_band) * lip_gloss, 0.0, 1.0);
				col = mix(col, gloss_col, gw);
				EMISSION += gloss_col * (gloss_hi * lip_gloss * 0.42);
			}

			// Crisp 4K calligraphy rose-umber genga mouth-slit & fang border ink
			vec3 mouth_ink = mix(col * vec3(0.46, 0.27, 0.30), vec3(0.18, 0.08, 0.10), 0.32);
			col = mix(col, mouth_ink, clamp(ld.r * 0.62 * m_win * mouth_line_shown, 0.0, 0.65));

			// Crisp ivory Yaeba Canine Fang interior fill on Style 6
			if (ld.a > 0.05) {
				float fang_w = clamp(ld.a * m_win * mouth_line_shown, 0.0, 1.0);
				col = mix(col, vec3(0.99, 0.97, 0.95), fang_w);
				col = mix(col, vec3(0.24, 0.13, 0.16), clamp(ld.r * 0.58 * m_win * mouth_line_shown, 0.0, 0.58));
			}
		}
	}

	// 3a2. V3.4 Option N2 Semi-3D Sculpted Anime Noses (R/G + dorsal bridge/alar wings) & Futa-e + Lash Spikes (B)
	if (use_face_features && f_win > 0.001) {
		vec2 n_center = vec2(0.5, 0.66629);
		float n_sx = mix(0.62, 1.62, clamp(nose_sculpt_width * 0.5 + 0.5, 0.0, 1.0)) * (1.0 + 0.22 * nose_sculpt_size);
		float n_sy = clamp(1.0 + 0.30 * nose_sculpt_size + 0.16 * nose_sculpt_bridge, 0.55, 1.75);
		vec2 d_n = UV - n_center;
		d_n.y += nose_sculpt_tilt * 0.015;
		float aq_dy = (d_n.y + 0.022) / 0.018;
		float aq_curve = nose_sculpt_aquiline * 0.0045 * exp(-(aq_dy * aq_dy)) * sign(d_n.x);
		vec2 nose_uv = clamp(n_center + vec2((d_n.x - aq_curve) / max(n_sx, 0.35), d_n.y / max(n_sy, 0.35)), vec2(0.181, 0.341), vec2(0.819, 0.819));

		float nose_u_sh = (sun_right_dot < 0.0) ? (1.0 - nose_uv.x) : nose_uv.x;
		float nose_sh_raw = texture(face_features_atlas, face_feat_tile_uv(vec2(nose_u_sh, nose_uv.y), nose_style)).r * f_win;
		float nose_sh_w = nose_sh_raw * (0.36 + 0.38 * smoothstep(0.04, 0.30, abs(sun_right_dot))) * nose_ink_intensity;
		col = mix(col, col * vec3(0.85, 0.70, 0.66), clamp(nose_sh_w, 0.0, 0.72));

		float nose_g = texture(face_features_atlas, face_feat_tile_uv(nose_uv, nose_style)).g;
		float nose_tick = smoothstep(0.46, 0.14, nose_g) * nose_ink_intensity * f_win;
		col = mix(col, col * vec3(0.45, 0.27, 0.25), clamp(nose_tick * 0.80, 0.0, 0.80));
		float nose_hi = smoothstep(0.54, 0.88, nose_g) * f_win;
		col = mix(col, col * 1.15 + vec3(0.05), clamp(nose_hi * (0.50 + 0.25 * max(nose_sculpt_bridge, 0.0)), 0.0, 0.70));

		// Option N2 Semi-3D Dorsal Bridge Shadow, Aquiline Crest & Symmetric Nostril-Wing Calligraphy
		float sun_s = (sun_right_dot >= 0.0) ? -1.0 : 1.0;
		float br_dx = (d_n.x * sun_s - 0.0085) / (0.008 * max(n_sx, 0.65));
		float br_dy = (d_n.y + 0.022) / (0.028 * max(n_sy, 0.65));
		float br_side = smoothstep(-0.002, 0.006, d_n.x * sun_s) * exp(-(br_dx * br_dx));
		float br_vert = exp(-(br_dy * br_dy));
		float br_str = clamp(0.16 + 0.34 * max(nose_sculpt_bridge, 0.0) + 0.32 * max(nose_sculpt_aquiline, 0.0) + 0.22 * max(nose_sculpt_size, 0.0), 0.0, 0.72);
		col = mix(col, col * vec3(0.84, 0.69, 0.65), br_side * br_vert * br_str * nose_ink_intensity * f_win);

		// Alar underside cel-shadow & symmetric nostril-wing ticks scaling with nose_sculpt_width
		float w_amp = clamp(0.28 + 0.62 * (nose_sculpt_width * 0.5 + 0.5) + 0.20 * max(nose_sculpt_size, 0.0), 0.0, 1.0);
		float wing_dx = mix(0.009, 0.0175, clamp(nose_sculpt_width * 0.5 + 0.5, 0.0, 1.0));
		float wing_dy = 0.0045 - nose_sculpt_tilt * 0.003;
		float w_dx1 = (abs(d_n.x) - wing_dx) / 0.0038;
		float w_dy1 = (d_n.y - wing_dy) / 0.0024;
		float a_dx1 = d_n.x / (wing_dx * 1.15);
		float a_dy1 = (d_n.y - (wing_dy + 0.0035)) / 0.0045;
		float wing_sym = exp(-(w_dx1 * w_dx1)) * exp(-(w_dy1 * w_dy1));
		float alar_pad = exp(-(a_dx1 * a_dx1)) * exp(-(a_dy1 * a_dy1));
		col = mix(col, col * vec3(0.84, 0.68, 0.65), alar_pad * w_amp * 0.42 * nose_ink_intensity * f_win);
		col = mix(col, col * vec3(0.46, 0.28, 0.26), wing_sym * smoothstep(0.18, 0.85, w_amp) * 0.68 * nose_ink_intensity * f_win);

		// Futa-e curved double-eyelid crease (UV.y < 0.562, crisp warm skin-umber) + outer/lower lash flicks (rich espresso)
		float lash_b = texture(face_features_atlas, face_feat_tile_uv(UV, eye_lash_style)).b * f_win;
		float lash_boost = (UV.y >= 0.562) ? (1.0 + 0.22 * lash_length) : 1.0;
		vec3 lid_or_lash_col = (UV.y < 0.562) ? (col * vec3(0.38, 0.23, 0.22)) : vec3(0.13, 0.07, 0.08);
		float lid_or_lash_str = (UV.y < 0.562) ? 0.85 : clamp(0.92 * lash_boost, 0.0, 0.98);
		col = mix(col, lid_or_lash_col, clamp(lash_b * lid_or_lash_str, 0.0, 0.96));

		// L2 Idol Spikes: 3 crisp dark-espresso lower-lid V-spikes sprouting directly from the lower eyelid rim
		if (lash_style == 1) {
			float ax = abs(UV.x - 0.5);
			if (ax > 0.105 && ax < 0.205 && UV.y > 0.580 && UV.y < 0.620) {
				float spike_len = mix(0.011, 0.018, lash_length);
				float dy_sp = UV.y - 0.587;
				if (dy_sp >= 0.0 && dy_sp <= spike_len) {
					float t_sp = dy_sp / spike_len;
					float half_w = mix(0.0040, 0.0004, t_sp);
					float s_hit = 0.0;
					s_hit = max(s_hit, 1.0 - smoothstep(half_w * 0.50, half_w, abs(ax - (0.130 + t_sp * 0.002))));
					s_hit = max(s_hit, 1.0 - smoothstep(half_w * 0.50, half_w, abs(ax - (0.156 + t_sp * 0.004))));
					s_hit = max(s_hit, 1.0 - smoothstep(half_w * 0.50, half_w, abs(ax - (0.182 + t_sp * 0.006))));
					col = mix(col, vec3(0.11, 0.06, 0.07), clamp(s_hit * 0.94, 0.0, 0.94));
				}
			}
		} else if (lash_style == 2) {
			// L3 Cat-Wing: bold calligraphy swallowtail wing flick extending outward & upward from outer canthus
			float ax = abs(UV.x - 0.5);
			float w_len = mix(0.030, 0.048, lash_length);
			float t_w = (ax - 0.194) / w_len;
			if (t_w >= 0.0 && t_w <= 1.0 && UV.y > 0.542 && UV.y < 0.592) {
				float curve_y = 0.576 - 0.020 * pow(t_w, 1.25);
				float wing_hw = mix(0.0075, 0.0006, pow(t_w, 0.85));
				float w_hit = 1.0 - smoothstep(wing_hw * 0.55, wing_hw, abs(UV.y - curve_y));
				col = mix(col, vec3(0.11, 0.06, 0.07), clamp(w_hit * 0.95, 0.0, 0.95));
			}
		}
	}

	// 3c. Dual-Layer Selectable Undergarment Compositor (Bottom first, then Top over Bottom; bare skin already tinted)
	float garment_cover_a = 0.0;
	if (use_undergarments) {
		if (under_bottom_style >= 0) {
			vec4 bot_s = (under_bottom_style == 8)
				? texture(under_bikini_atlas, bikini_tile_uv(UV, 1))
				: texture(under_bottoms_atlas, atlas_tile_uv(UV, under_bottom_style));
			garment_cover_a = max(garment_cover_a, bot_s.a);
			col = composite_undergarment(col, bot_s, under_bottom_primary.rgb, under_bottom_trim.rgb);
		}
		if (under_top_style >= 0) {
			vec4 top_s = (under_top_style == 8)
				? texture(under_bikini_atlas, bikini_tile_uv(UV, 0))
				: texture(under_tops_atlas, atlas_tile_uv(UV, under_top_style));
			garment_cover_a = max(garment_cover_a, top_s.a);
			col = composite_undergarment(col, top_s, under_top_primary.rgb, under_top_trim.rgb);
		}
	}

	// 3b. 4-Style Crisp Hair-Matched Vector Eyebrows with Live UV Arch / Tilt / Thickness / Height Warp
	if (use_brow_mask && UV.x >= 0.24 && UV.x <= 0.76 && UV.y >= 0.29 && UV.y <= 0.53) {
		float b_uc = (UV.x >= 0.5) ? 0.61236 : 0.39008;
		float b_vc = 0.41549;
		float u_b = clamp((abs(UV.x - 0.5) - abs(b_uc - 0.5)) / 0.07303, -1.35, 1.35);
		float u_b_d = (u_b - 0.15) / 0.58;
		float arch_bell = exp(-(u_b_d * u_b_d)) - 0.30;
		float dv = brow_arch * 0.026 * arch_bell + brow_tilt * 0.024 * u_b + brow_pos_y * 0.022;
		float t_scale = pow(1.85, brow_thick);
		vec2 warped_brow_uv = clamp(vec2(UV.x, b_vc + (UV.y - (b_vc - dv)) / t_scale), vec2(0.001), vec2(0.999));
		vec4 bm = texture(brow_styles_tex, warped_brow_uv);
		float brow_raw = (brow_style == 0) ? bm.r : ((brow_style == 1) ? bm.g : ((brow_style == 2) ? bm.b : bm.a));
		float sdf_lo = mix(0.38, 0.10, clamp(brow_thick * 0.5 + 0.5, 0.0, 1.0));
		float brow_alpha = smoothstep(sdf_lo, sdf_lo + 0.22, brow_raw);
		col = mix(col, brow_color.rgb, clamp(brow_alpha * 0.96, 0.0, 1.0));
	}

	// 4. Optional Matcap metallic specular (subdued on inner garment linings; analytic fallback when matcap_tex unbound)
	if (use_matcap && !is_jewelry_mode) {
		vec2 matcap_uv = NORMAL.xy * 0.5 + vec2(0.5);
		matcap_uv.y = 1.0 - matcap_uv.y;
		vec3 matcap_sample = texture(matcap_tex, clamp(matcap_uv, vec2(0.0), vec2(1.0))).rgb;
		float inner_mc_s = (use_uv2_palette && !FRONT_FACING) ? 0.10 : 1.0;
		EMISSION += matcap_sample * matcap_intensity * col * inner_mc_s;
	}

	// 4b. Procedural Per-Zone Anime Jewelry Albedo Polish (Faceted Gem Depth / Pearl Orient / Rainbow Opal Fire)
	if (is_jewelry_mode) {
		float jw2 = clamp(v_uv2_trim, 0.0, 1.0);
		float jw1 = clamp(v_uv2_x, 0.0, 1.0) * (1.0 - jw2);
		float jw0 = (1.0 - clamp(v_uv2_x, 0.0, 1.0)) * (1.0 - jw2);
		int jmat = jewel_zone_mats.x;
		if (jw1 >= jw0 && jw1 >= jw2) {
			jmat = jewel_zone_mats.y;
		} else if (jw2 > jw0 && jw2 > jw1) {
			jmat = jewel_zone_mats.z;
		}
		float ndv_j = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		if (jmat == 0) {
			// Shiny Metal: crisp anime dark-horizon reflection core + bright sunlit bevels
			float horizon_b = abs(NORMAL.y * 0.78 + NORMAL.x * 0.36);
			float dark_core = 1.0 - smoothstep(0.04, 0.24, horizon_b);
			float hi_band = smoothstep(0.52, 0.76, NORMAL.y * 0.72 - NORMAL.x * 0.42);
			col = mix(col * 1.12, col * 0.46, dark_core * 0.68);
			col = mix(col, mix(col * 1.38, vec3(1.0, 0.98, 0.92), 0.38), hi_band * 0.55);
		} else if (jmat == 1) {
			// Faceted Gem: deep saturated jewel crown + quantized facet prism planes + internal lower-hemisphere caustic bounce!
			vec3 q_n = normalize(floor(NORMAL * 5.5 + vec3(0.5)) + vec3(0.001));
			float facet_step = clamp(dot(q_n, normalize(vec3(-0.35, 0.62, 0.70))), 0.0, 1.0);
			float caustic_bounce = smoothstep(-0.05, 0.68, -NORMAL.y * 0.82 + NORMAL.x * 0.28) * smoothstep(0.15, 0.85, ndv_j);
			vec3 deep_core = compute_anime_chromatic_shadow(col, vec3(0.28, 0.18, 0.62), false, 0.28, 0.42);
			vec3 hot_caustic = col * 1.55 + vec3(0.20, 0.14, 0.18);
			col = mix(deep_core, col * 1.14, smoothstep(0.22, 0.78, facet_step));
			col = mix(col, hot_caustic, caustic_bounce * 0.66);
			EMISSION += hot_caustic * (caustic_bounce * 0.22);
		} else if (jmat == 2) {
			// Smooth Pearl: creamy satin body + iridescent rose-pink & aqua-cyan orient Fresnel halo
			float orient_ring = smoothstep(0.20, 0.58, 1.0 - ndv_j) * (1.0 - smoothstep(0.72, 0.98, 1.0 - ndv_j));
			vec3 rose_aqua = mix(vec3(1.0, 0.78, 0.88), vec3(0.76, 0.96, 1.0), clamp(NORMAL.x * 0.5 + 0.5, 0.0, 1.0));
			col = mix(col * 1.04 + vec3(0.04, 0.03, 0.03), mix(col, rose_aqua, 0.52), orient_ring * 0.74);
		} else if (jmat == 3) {
			// Rainbow Opal: milky translucent cabochon + view-shifting pastel rainbow spectral fire!
			float op_phase = dot(NORMAL, VIEW) * 7.2 + (v_local_pos.x * 52.0 + v_local_pos.y * 38.0) + NORMAL.x * 2.6;
			vec3 fire_rgb = 0.5 + 0.5 * cos(op_phase + vec3(0.0, 2.094, 4.188));
			vec3 pastel_opal = mix(vec3(0.98, 0.96, 1.0), fire_rgb, 0.62);
			float fire_mask = smoothstep(0.18, 0.86, 0.5 + 0.5 * sin(op_phase * 1.35));
			col = mix(mix(col, vec3(0.96, 0.95, 1.0), 0.42), pastel_opal, fire_mask * 0.78);
			EMISSION += fire_rgb * (fire_mask * 0.16);
		} else if (jmat == 4) {
			// Glossy Enamel: rich cloisonné lacquer pigment
			col = col * 1.06;
		}
	}

	// Subdue two-sided inner garment linings so open split-skirts & capes read as rich matte tailored lining
	if (use_uv2_palette && !FRONT_FACING) {
		col *= 0.70;
	}

	// Twilight Cinema (ALT 4): slightly desaturated theatrical base (0.85x saturation) on non-face surfaces
	if (theatrical_twilight_mode && !is_face_sdf) {
		float luma_tw = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma_tw), col, 0.85);
	}

	// Encode per-pixel skin classification into ROUGHNESS & inner garment lining into METALLIC for light()
	bool is_skin_pixel = is_face_sdf || use_skin_mask || (use_body_zone_mask && garment_cover_a < 0.5);

	// Phase B (Alt B2): Construction-ordered inter-layer garment contact shadow (0 extra draw calls)
	if (layer_contact_strength > 0.001 && layer_contact_bands.w > 0.5 && !is_face_sdf && !is_hair) {
		float c_occ = 0.0;
		if (layer_contact_bands.w < 1.5) {
			// Role 1: Stockings / Legs under Skirt, Skort, Bloomers or Breeches hem (x = skirt_hem_y)
			if (layer_contact_bands.x > 0.01) {
				float dy_sk = layer_contact_bands.x - v_local_pos.y;
				float under_hem = smoothstep(-0.014, 0.008, dy_sk) * (1.0 - smoothstep(0.012, 0.058, dy_sk));
				c_occ = max(c_occ, under_hem * 0.56);
			}
		} else if (layer_contact_bands.w < 2.5) {
			// Role 2: Inner Blouse under Mid Corset/Cuirass edge (y) & Open Outer Coat lapels (z)
			if (layer_contact_bands.y > 0.01) {
				float dy_top = v_local_pos.y - layer_contact_bands.y;
				float bust_edge = smoothstep(-0.008, 0.004, dy_top) * (1.0 - smoothstep(0.006, 0.036, dy_top));
				c_occ = max(c_occ, bust_edge * 0.52);
			}
			if (layer_contact_bands.z > 0.001) {
				float dx_lap = abs(v_local_pos.x) - layer_contact_bands.z;
				float lapel_band = smoothstep(-0.026, 0.004, dx_lap) * (1.0 - smoothstep(0.010, 0.042, dx_lap)) * smoothstep(0.92, 1.02, v_local_pos.y);
				c_occ = max(c_occ, lapel_band * 0.48);
			}
		} else {
			// Role 3: Skirt / Breeches under Mid Top waist peplum (x) & Open Outer Coat flanks (z)
			if (layer_contact_bands.x > 0.01) {
				float dy_waist = layer_contact_bands.x - v_local_pos.y;
				float waist_band = smoothstep(-0.010, 0.006, dy_waist) * (1.0 - smoothstep(0.008, 0.044, dy_waist));
				c_occ = max(c_occ, waist_band * 0.54);
			}
			if (layer_contact_bands.z > 0.001) {
				float coat_flank = smoothstep(layer_contact_bands.z - 0.015, layer_contact_bands.z + 0.028, abs(v_local_pos.x)) * smoothstep(-0.08, 0.03, v_local_pos.z);
				c_occ = max(c_occ, coat_flank * 0.36);
			}
		}
		vec3 occ_tint = col * vec3(0.42, 0.34, 0.54);
		col = mix(col, occ_tint, clamp(c_occ * layer_contact_strength, 0.0, 0.72));
	}

	// Phase B (Alt B2): Curvature-compensated screen-space dyed interior fold & ridge calligraphy ink (UV2 garments only; strictly off skin/face/hair/creature coats/jewelry)
	float eff_crease_ink = (g_anime_outline_mode <= 0 || is_jewelry_mode) ? 0.0 : (curvature_crease_ink * clamp(g_anime_outline_strength, 0.0, 1.5) * (g_anime_outline_mode == 3 ? 1.42 : (g_anime_outline_mode == 2 ? 1.12 : 1.0)));
	if (use_uv2_palette && eff_crease_ink > 0.001 && !is_skin_pixel && !is_hair && !is_face_sdf) {
		vec3 n_g = normalize((VIEW_MATRIX * vec4(normalize(v_world_normal), 0.0)).xyz);
		if (!FRONT_FACING) {
			n_g = -n_g;
		}
		float facing_c = clamp(dot(n_g, VIEW), 0.0, 1.0);
		vec3 dx_p = dFdx(-VERTEX);
		vec3 dy_p = dFdy(-VERTEX);
		vec2 across_c = n_g.xy / max(0.001, length(n_g.xy));
		vec2 grad_c = vec2(dFdx(facing_c), dFdy(facing_c));
		float denom_c = max(1.0e-5, length(across_c.x * dx_p + across_c.y * dy_p));
		float curv_c = -dot(across_c, grad_c) / denom_c;
		float px_m = sqrt(max(1.0e-9, abs(dot(cross(dx_p, dy_p), VIEW))));
		float stroke_m = clamp(1.45 * px_m, 0.0006, 0.0042) * eff_crease_ink;
		float ang_c = sqrt(2.0 * stroke_m * max(0.0, curv_c));
		float w_ang = clamp(ang_c, 0.06, 0.56);
		float aa_c = clamp(0.65 * length(grad_c), 0.035, 0.22);
		float cov_c = 1.0 - smoothstep(w_ang - aa_c, w_ang + aa_c, facing_c);
		float convex_c = -dot(across_c, grad_c) / max(length(grad_c), 0.0001);
		float graze_ink = cov_c * smoothstep(0.06, 0.52, convex_c) * smoothstep(0.02, 0.13, ang_c);
		vec3 dn_dx = dFdx(NORMAL);
		vec3 dn_dy = dFdy(NORMAL);
		float n_rate = (length(dn_dx) + length(dn_dy)) / max(px_m * 420.0, 0.35);
		float ridge_ink = smoothstep(0.42, 0.92, n_rate) * smoothstep(0.15, 0.55, facing_c) * 0.58 * clamp(eff_crease_ink, 0.0, 1.9);
		float ink_m = max(graze_ink, ridge_ink);
		vec3 dyed_ink = mix(col * vec3(0.30, 0.18, 0.28), vec3(0.045, 0.022, 0.044), 0.42);
		if (g_anime_outline_mode == 2) {
			dyed_ink = mix(col * 0.22, vec3(0.065, 0.042, 0.055), 0.76);
		} else if (g_anime_outline_mode == 3) {
			dyed_ink = mix(col * 0.14, vec3(0.025, 0.015, 0.030), 0.88);
		}
		col = mix(col, dyed_ink, clamp(ink_m * 0.88, 0.0, 0.92));
	}

	if (sculpt_zone_color.a > 0.001 && !is_hair && !is_face_sdf) {
		float wy = smoothstep(sculpt_zone_bounds.x - 0.032, sculpt_zone_bounds.x + 0.022, v_local_pos.y)
			* (1.0 - smoothstep(sculpt_zone_bounds.y - 0.022, sculpt_zone_bounds.y + 0.032, v_local_pos.y));
		float ax_l = abs(v_local_pos.x);
		float wx = smoothstep(sculpt_zone_bounds.z - 0.018, sculpt_zone_bounds.z + 0.016, ax_l)
			* (1.0 - smoothstep(sculpt_zone_bounds.w - 0.016, sculpt_zone_bounds.w + 0.024, ax_l));
		float wz = 1.0;
		if (sculpt_zone_z_mode < -0.5) {
			wz = smoothstep(0.012, -0.032, v_local_pos.z);
		} else if (sculpt_zone_z_mode > 0.5) {
			wz = smoothstep(-0.012, 0.032, v_local_pos.z);
		}
		float z_mask = wy * wx * wz;
		if (z_mask > 0.001) {
			float fres_z = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
			float band_z = clamp(0.20 + 0.80 * smoothstep(0.06, 0.72, fres_z), 0.0, 1.0) * z_mask * sculpt_zone_color.a;
			col = mix(col, mix(col, sculpt_zone_color.rgb, 0.65), band_z * 0.42);
			EMISSION += sculpt_zone_color.rgb * (band_z * 0.36);
		}
	}

	if (weapon_charge_glow > 0.001) {
		float fres_wc = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.45);
		float pulse_wc = 0.88 + 0.12 * sin(TIME * 18.0);
		float rim_wc = (0.58 + 1.10 * fres_wc) * weapon_charge_glow * pulse_wc;
		col = mix(col, mix(col, weapon_charge_color.rgb, 0.82), clamp(rim_wc * 0.56, 0.0, 0.82));
		EMISSION += weapon_charge_color.rgb * (rim_wc * 1.35);
	}

	if (self_emission_energy > 0.001) {
		EMISSION += self_emission_color.rgb * self_emission_energy;
	}

	if (hover_highlight > 0.001) {
		float fres_hh = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.95);
		float rim_hh = (0.08 + 1.05 * fres_hh) * hover_highlight;
		col = mix(col, col * 1.12 + hover_highlight_color.rgb * 0.04, clamp(hover_highlight * 0.22, 0.0, 0.26));
		EMISSION += hover_highlight_color.rgb * (rim_hh * 0.44);
	}

	ALBEDO = col;
	ROUGHNESS = is_skin_pixel ? 0.99 : 0.88;
	METALLIC = (use_uv2_palette && !FRONT_FACING) ? 0.5 : 0.0;
	SPECULAR = 0.04;
	if (is_face_sdf) {
		AO_LIGHT_AFFECT = 0.0;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (in_mouth) { // as dark as the rest of it, in any light
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.085, 0.012, 0.014);
		NORMAL = VIEW;
	}
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	if (use_vertex_color && !LIGHT_IS_DIRECTIONAL) {
		float omni_lit = smoothstep(-0.18, 0.55, ndotl) * ATTENUATION;
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * omni_lit * 0.95;
	} else {
	vec3 hair_c = vec3(0.0); // the painted colour of her hair, see painted_hair.gdshaderinc
	bool hair_sun = painted_hair && g_anime_shader_style == 0 && LIGHT_IS_DIRECTIONAL && dot(LIGHT_COLOR, LUMA) > DIMMEST_SUN && SPECULAR_LIGHT == vec3(0.0);
	float cel_lit = 0.0;
	float lit_factor = 0.0;
	float atten_band = 1.0;
	vec3 w_norm = normalize(v_world_normal);
	if (dot((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz, NORMAL) < 0.0) {
		w_norm = -w_norm;
	}
	bool is_skin_px = is_face_sdf || (ROUGHNESS > 0.94);
	bool is_mount_dapple = (use_mount_body_zones || use_mount_pattern || use_mount_surface_tex || is_tack_gold_matcap || wing_translucency_strength > 0.01);

	// Sample baked 3D ILM (R=Raycast AO, G=Mean Curvature, B=MatClass, A=CavityInk) when available
	vec4 ilm = use_ilm_tex ? texture(ilm_tex, v_uv) : vec4(1.0, 0.5, 0.25, 0.0);
	float ilm_ao = clamp(ilm.r, 0.12, 1.0);
	float ilm_curv = ilm.g;
	float ilm_matclass = ilm.b;
	float ilm_ink = ilm.a;
	float deep_shade = painted_shade * (1.0 - smoothstep(0.20, 0.75, ilm_ao));
	float drawn_black = painted_shade * (1.0 - smoothstep(0.02, 0.10, ilm.r)); // 0 in the picture's red: drawn in black, such as nostrils
	float rim_open = 1.0 - deep_shade;

	if (is_hair && use_seamfree_fur_detail) {
		float det_l = clamp(texture(albedo_tex, v_uv).r, 0.18, 1.0);
		ndotl += (det_l - 0.58) * 0.26;
	}

	vec4 msurf_l = vec4(0.5, 0.5, 0.5, 0.0);
	if (use_mount_surface_tex && mount_surface_style > 0 && mount_texture_relief > 0.001) {
		vec2 m_puv_l = (dot(v_uv2, v_uv2) > 0.00001) ? v_uv2 : v_uv;
		msurf_l = sample_mount_surface_tile(m_puv_l, mount_surface_style, mount_surface_uv_scale);
		float term_d = (ndotl - cel_threshold) / 0.19;
		float term_band = exp(-(term_d * term_d));
		ndotl += (msurf_l.r - 0.5) * 0.155 * term_band * mount_texture_relief;
	}

	vec4 c_fl_l = use_couture_atlas ? texture(couture_filigree_lace_tex, v_uv * couture_uv_scale) : vec4(0.0);
	vec4 c_ilm_l = use_couture_atlas ? texture(couture_ilm_ao_tex, v_uv * couture_uv_scale) : vec4(0.5, 1.0, 0.0, 0.0);
	if (use_couture_atlas) {
		// Pleat shadow-threshold bias (R: <0.5 deep pleat wedge, >0.5 raised ridge highlight)
		ndotl += (c_ilm_l.r - 0.5) * (couture_style == 0 ? 0.44 : 0.28);
		ilm_ao = min(ilm_ao, clamp(c_ilm_l.g, 0.35, 1.0));
	}

	if (is_face_sdf) {
		// Planar world-space light yaw relative to head basis (raw shadow-map attenuation filtered off face)
		vec3 light_ws = normalize((INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz);
		vec3 fwd = vec3(head_forward_ws.x, 0.0, head_forward_ws.z);
		vec3 right = vec3(head_right_ws.x, 0.0, head_right_ws.z);
		fwd = length(fwd) > 0.0001 ? normalize(fwd) : vec3(0.0, 0.0, 1.0);
		right = length(right) > 0.0001 ? normalize(right) : vec3(1.0, 0.0, 0.0);

		vec3 l_planar = vec3(light_ws.x, 0.0, light_ws.z);
		float l_len = length(l_planar);
		vec3 l_dir = l_len > 0.0001 ? (l_planar / l_len) : fwd;

		float f_dot = clamp(dot(l_dir, fwd), -1.0, 1.0);
		float r_dot = dot(l_dir, right);
		float yaw_norm = acos(f_dot) / PI;

		vec2 sdf_uv = vec2(r_dot < 0.0 ? (1.0 - v_uv.x) : v_uv.x, v_uv.y);
		float sdf_val = texture(face_sdf_tex, sdf_uv).r;
		float style_bias = (g_anime_shader_style == 4) ? 0.16 : ((g_anime_shader_style == 1) ? 0.05 : ((g_anime_shader_style == 3) ? -0.04 : 0.0));
		float tw_bias = (theatrical_twilight_mode ? 0.08 : 0.0) + style_bias;
		float eff_sdf_soft = sdf_softness;
		if (g_anime_shader_style == 1) {
			eff_sdf_soft = 0.003;
		} else if (g_anime_shader_style == 2) {
			eff_sdf_soft = 0.014;
		} else if (g_anime_shader_style == 3) {
			eff_sdf_soft = max(sdf_softness * 2.8, 0.075);
		} else if (g_anime_shader_style == 4) {
			eff_sdf_soft = 0.004;
		}
		cel_lit = smoothstep(yaw_norm + tw_bias - eff_sdf_soft, yaw_norm + tw_bias + eff_sdf_soft, sdf_val);

		if (dapple_intensity > 0.001) {
			vec2 gobo = eval_komorebi_gobo(v_world_pos, dapple_offset);
			float front_side = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
			float dapple_lit = clamp(cel_lit * gobo.x + gobo.y * (1.0 - cel_lit) * 0.96 * front_side, 0.0, 1.0);
			cel_lit = mix(cel_lit, dapple_lit, dapple_intensity);
		}

		atten_band = 1.0;
		float base_skin_val = theatrical_twilight_mode ? 0.44 : 0.60;
		if (g_anime_shader_style == 1) {
			base_skin_val = 0.45;
		} else if (g_anime_shader_style == 2) {
			base_skin_val = 0.58;
		} else if (g_anime_shader_style == 3) {
			base_skin_val = 0.74;
		} else if (g_anime_shader_style == 4) {
			base_skin_val = 0.32;
		}
		float eff_skin_val = clamp(mix(0.92, base_skin_val, shadow_depth), 0.18, 0.94);
		vec3 face_env_tint = (g_anime_shader_style == 4)
			? vec3(0.32, 0.24, 0.76)
			: ((g_anime_shader_style == 1) ? vec3(0.76, 0.48, 0.52) : shadow_color.rgb);
		vec3 face_shadow_rgb = compute_anime_chromatic_shadow(ALBEDO, face_env_tint, true, (g_anime_shader_style == 4) ? 0.32 : 0.20, eff_skin_val);

		vec3 composed_face = ALBEDO;
		vec3 face_sss = vec3(0.0);
		if (g_anime_shader_style == 1 || g_anime_shader_style == 4) {
			// Style 1 (90s Sakuga) & Style 4 (Dramatic): Pure flat 2D cel-painted Face SDF (zero 3D ellipsoid dome wash)
			lit_factor = cel_lit;
			vec3 hi_cel = (g_anime_shader_style == 1) ? (ALBEDO * vec3(1.04, 1.00, 0.93)) : (ALBEDO * 1.08);
			composed_face = mix(face_shadow_rgb, hi_cel, lit_factor);
			if (g_anime_shader_style == 4) {
				face_sss = vec3(0.24, 0.04, 0.06) * (cel_lit * (1.0 - cel_lit) * 4.0);
			}
		} else if (g_anime_shader_style == 2) {
			// Style 2 (Modern): 3-Band Stepped Face SDF with Vivid Rosy-Apricot Subsurface Mid-Band
			float mid_sdf = smoothstep(yaw_norm + tw_bias - 0.11 - eff_sdf_soft, yaw_norm + tw_bias - 0.11 + eff_sdf_soft, sdf_val);
			vec3 warm_mid_face = mix(face_shadow_rgb, ALBEDO * vec3(1.06, 0.76, 0.74), 0.62);
			composed_face = mix(face_shadow_rgb, warm_mid_face, mid_sdf);
			composed_face = mix(composed_face, ALBEDO * vec3(1.04, 1.04, 1.06), cel_lit);
			lit_factor = mix(mid_sdf * 0.45, 1.0, cel_lit);
		} else if (g_anime_shader_style == 3) {
			// Style 3 (Watercolor): Warm Paper-Tinted Storybook Face SDF + Wet-Edge Watercolor Fringe
			lit_factor = cel_lit;
			float wc_edge_f = cel_lit * (1.0 - cel_lit) * 4.0;
			vec3 paper_face = ALBEDO * vec3(1.03, 0.99, 0.93) + vec3(0.02, 0.015, 0.008);
			composed_face = mix(face_shadow_rgb, paper_face, lit_factor);
			composed_face = mix(composed_face, face_shadow_rgb * vec3(0.92, 0.68, 0.76), wc_edge_f * 0.46);
		} else if (face_hybrid_mode == 1) {
			// Style 0 (Royal Atelier — Option F2 Sculptural Hybrid Face SDF)
			float u_x = (v_uv.x - 0.5) * 2.4;
			float u_y = (0.58 - v_uv.y) * 2.2;
			float dome_z = sqrt(max(0.15, 1.0 - min(0.85, u_x * u_x + u_y * u_y)));
			vec3 n_dome_ws = normalize(head_right_ws * u_x + vec3(0.0, 1.0, 0.0) * u_y + head_forward_ws * dome_z);
			float dome_hl = clamp(dot(n_dome_ws, light_ws) * 0.5 + 0.5, 0.0, 1.0);
			float vol_hi = theatrical_twilight_mode ? 1.02 : 1.05;
			float lit_volume = mix(0.84, vol_hi, smoothstep(0.22, 0.94, dome_hl));
			float chin_hemi = mix(0.90, 1.02, smoothstep(-0.55, 0.45, u_y));
			vec3 lit_rgb = ALBEDO * (lit_volume * chin_hemi);
			vec3 sh_rgb = face_shadow_rgb * mix(0.90, 1.04, dome_hl);
			composed_face = mix(sh_rgb, lit_rgb, cel_lit);
			face_sss = vec3(0.16, 0.055, 0.042) * (cel_lit * (1.0 - cel_lit) * 4.0);
			lit_factor = cel_lit;
		} else {
			lit_factor = cel_lit;
			composed_face = mix(face_shadow_rgb, ALBEDO, lit_factor);
			face_sss = vec3(0.08, 0.028, 0.020) * (cel_lit * (1.0 - cel_lit) * 4.0);
		}
		composed_face = apply_anime_halftone_shadow(composed_face, face_shadow_rgb, lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, true, v_uv);
		DIFFUSE_LIGHT += (composed_face + face_sss) * LIGHT_COLOR * 0.96;

		// Deep-melanin velvety cheek/nose/brow sheen on Face SDF
		float alb_lum = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		float mel_w = 1.0 - smoothstep(0.14, 0.48, alb_lum);
		float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		DIFFUSE_LIGHT += vec3(0.09, 0.055, 0.048) * LIGHT_COLOR * (mel_w * ndotv * ndotv * (0.45 + 0.55 * lit_factor));

		if (use_lip_detail && lip_gloss > 0.001 && v_uv.x > 0.39 && v_uv.x < 0.61 && v_uv.y > 0.68 && v_uv.y < 0.85) {
			vec4 ld_l = texture(lip_detail_tex, mouth_tile_uv(v_uv, mouth_style));
			float l_wet = smoothstep(0.53, 0.82, ld_l.b) * lip_gloss;
			if (l_wet > 0.001) {
				vec3 half_l = normalize(LIGHT + VIEW);
				float spec_l = pow(clamp(dot(NORMAL, half_l), 0.0, 1.0), 28.0);
				SPECULAR_LIGHT += vec3(1.0, 0.96, 0.98) * LIGHT_COLOR * (l_wet * (0.28 + 0.85 * spec_l) * lit_factor);
			}
		}

		// Crisp outer-jaw shadow-side Kogyakko rim on Face SDF
		if (backlight_rim_intensity > 0.001) {
			float face_rim_gate = smoothstep(0.17, 0.25, abs(v_uv.x - 0.5));
			float rim_fres_f = (g_anime_shader_style == 1 || g_anime_shader_style == 4)
				? smoothstep(0.66, 0.70, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0))
				: smoothstep(0.52, 0.78, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float opp_side_f = smoothstep(-0.25, 0.55, dot(NORMAL, -LIGHT));
			float sh_gate_f = clamp(1.0 - lit_factor * 0.72, 0.0, 1.0);
			float rim_boost_f = (g_anime_shader_style == 4) ? 1.75 : ((g_anime_shader_style == 3) ? 0.55 : (theatrical_twilight_mode ? 1.55 : 1.20));
			SPECULAR_LIGHT += mix(ALBEDO * 1.25 + vec3(0.12), backlight_rim_color.rgb, 0.78) * LIGHT_COLOR * (rim_fres_f * opp_side_f * sh_gate_f * face_rim_gate * backlight_rim_intensity * rim_boost_f);
		}
	} else if (painted_hair && g_anime_shader_style == 0) {
		// into SPECULAR_LIGHT, because Godot multiplies DIFFUSE_LIGHT by ALBEDO once more
		if (hair_sun) {
			lit_factor = hair_lit(ndotl, ATTENUATION, cel_threshold);
			vec3 in_shade = mix(vec3(1.0), is_shaved_stubble ? STUBBLE_SHADE : HAIR_SHADE, clamp(shadow_depth, 0.0, 1.1));
			float depth = is_shaved_stubble ? 1.0 : hair_depth(ALBEDO, hair_root_color.rgb, hair_tip_color.rgb, v_hair_c0, v_uv.x);
			float glow = is_shaved_stubble ? 0.0 : hair_glow(v_hair_c0.y, ndotl, dot(-LIGHT, VIEW));
			hair_c = hair_paint(ALBEDO, depth, in_shade, lit_factor, ndotl, dot(NORMAL, VIEW), w_norm.y, backlight_rim_intensity * (theatrical_twilight_mode ? 2.4 : 1.5), glow, LIGHT_COLOR);
			hair_c = apply_anime_halftone_shadow(hair_c, hair_c * mix(1.0, 0.4, lit_factor), lit_factor, 1.0, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
			SPECULAR_LIGHT += light_for_picture(hair_c);
		} else if (dot(LIGHT_COLOR, LUMA) > (LIGHT_IS_DIRECTIONAL ? DIMMEST_SUN : 0.001)) { // a negative lamp is left out
			SPECULAR_LIGHT += hair_lamp(ALBEDO, LIGHT_COLOR, ATTENUATION, ndotl);
		}
	} else if (g_anime_shader_style == 1) {
		// =====================================================================
		// STYLE 1: 90s Sakuga (Retro OVA Technicolor Flat Cel + Saint Seiya Banded Metal)
		// =====================================================================
		atten_band = smoothstep(0.40, 0.46, ATTENUATION);
		float ndotl_s1 = ndotl * mix(0.62, 1.0, smoothstep(0.18, 0.70, ilm_ao));
		float cut_s1 = cel_threshold + 0.06;
		float cel_s1 = is_bare_cranium ? smoothstep(-0.70, 0.0, ndotl) : smoothstep(cut_s1 - 0.003, cut_s1 + 0.003, ndotl_s1);
		if (dapple_intensity > 0.001) {
			if (is_mount_dapple) {
				cel_s1 *= mix(1.0, eval_mount_canopy_wave(v_world_pos, dapple_offset), dapple_intensity * 0.30);
			} else {
				vec2 gobo1 = eval_komorebi_gobo(v_world_pos, dapple_offset);
				float front1 = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
				cel_s1 = mix(cel_s1, clamp(cel_s1 * gobo1.x + gobo1.y * (1.0 - cel_s1) * 0.96 * front1, 0.0, 1.0), dapple_intensity);
			}
		}
		lit_factor = cel_s1 * atten_band;
		if (smooth_shade_side) {
			atten_band *= smoothstep(cut_s1 - 0.003, cut_s1 + 0.003, ndotl_s1);
		}
		// Deep vintage cel-acetate shadow fill (zero 3D hemisphere gradient) + warm technicolor cel highlight
		float val_s1 = clamp(mix(0.88, is_skin_px ? 0.48 : 0.31, shadow_depth), 0.12, 0.90);
		vec3 sh_s1 = compute_anime_chromatic_shadow(ALBEDO, vec3(0.52, 0.38, 0.68), is_skin_px, 0.36, val_s1);
		sh_s1 *= step(0.32, ilm_ao) * 0.20 + 0.80;
		vec3 lit_s1 = ALBEDO * vec3(1.05, 1.01, 0.93);
		vec3 final_s1 = mix(sh_s1, lit_s1, lit_factor);
		if (use_ilm_tex && ilm_ink > 0.08) {
			final_s1 = mix(final_s1, sh_s1 * 0.45, step(0.20, ilm_ink) * 0.60);
		}
		final_s1 = apply_anime_halftone_shadow(final_s1, sh_s1, lit_factor, ilm_ao, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_s1 * LIGHT_COLOR * 0.97;

		if (!is_hair && !is_skin_px && !is_bare_cranium) {
			float back_s1 = (METALLIC > 0.25) ? 0.10 : 1.0;
			bool is_trim_g1 = (
				(is_tack_gold_matcap && use_palette_mask && texture(palette_mask_tex, v_uv).b > 0.35)
				|| (is_accent_gold && (!use_palette_mask || texture(palette_mask_tex, v_uv).g > 0.35 || texture(palette_mask_tex, v_uv).b > 0.35))
				|| (use_uv2_palette && v_uv2_trim > 0.45)
				|| (use_couture_atlas && (c_fl_l.r * couture_filigree_intensity) > 0.35)
			);
			if (use_matcap || is_trim_g1) {
				vec3 m_base1 = is_trim_g1
					? (use_uv2_palette ? mix(trim_color.rgb * 1.15, vec3(1.0, 0.86, 0.42), 0.52) : vec3(1.0, 0.84, 0.40))
					: (ALBEDO * 1.22 + vec3(0.06));
				SPECULAR_LIGHT += eval_sakuga_metal_bands(NORMAL, VIEW, m_base1) * LIGHT_COLOR * (0.60 + 0.40 * atten_band) * back_s1;
			} else {
				vec3 h_s1 = normalize(LIGHT + VIEW);
				// a small sharp glint in a lighter tone of the thing itself, never a white patch
				float cel_spec1 = smoothstep(0.962, 0.967, clamp(dot(NORMAL, h_s1), 0.0, 1.0)) * lit_factor;
				SPECULAR_LIGHT += (ALBEDO * 0.55 + vec3(0.10, 0.09, 0.07)) * LIGHT_COLOR * (cel_spec1 * 0.68 * back_s1);
			}
		}
		if (backlight_rim_intensity > 0.001 && !is_bare_cranium) {
			float rim_s1 = smoothstep(0.66, 0.685, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float opp_s1 = smoothstep(-0.10, 0.35, dot(NORMAL, -LIGHT));
			float sh_g1 = clamp(1.0 - lit_factor * 0.82, 0.0, 1.0);
			float up_g1 = smoothstep(-0.35, 0.35, w_norm.y + 0.25); // as in style 0: none on a belly
			SPECULAR_LIGHT += vec3(1.0, 0.96, 0.82) * LIGHT_COLOR * (rim_s1 * opp_s1 * sh_g1 * up_g1 * backlight_rim_intensity * 1.45 * rim_open);
		}
	} else if (g_anime_shader_style == 2) {
		// =====================================================================
		// STYLE 2: Modern (3-Band Stepped JRPG Ramp + Vivid Coral-Apricot Mid-Band + 360 Jewel Rim)
		// =====================================================================
		atten_band = is_skin_px ? smoothstep(0.12, 0.86, ATTENUATION) : smoothstep(0.20, 0.76, ATTENUATION);
		float ndotl_s2 = ndotl * mix(0.64, 1.0, smoothstep(0.16, 0.72, ilm_ao));
		float t_mid2 = cel_threshold - 0.22;
		float t_hi2 = cel_threshold + 0.22;
		float band_mid2 = is_bare_cranium ? 1.0 : (smoothstep(t_mid2 - 0.015, t_mid2 + 0.015, ndotl_s2) * atten_band);
		float band_lit2 = is_bare_cranium ? 1.0 : (smoothstep(t_hi2 - 0.015, t_hi2 + 0.015, ndotl_s2) * atten_band);
		if (dapple_intensity > 0.001) {
			if (is_mount_dapple) {
				band_lit2 *= mix(1.0, eval_mount_canopy_wave(v_world_pos, dapple_offset), dapple_intensity * 0.30);
			} else {
				vec2 gobo2 = eval_komorebi_gobo(v_world_pos, dapple_offset);
				float front2 = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
				band_lit2 = mix(band_lit2, clamp(band_lit2 * gobo2.x + gobo2.y * (1.0 - band_lit2) * 0.96 * front2, 0.0, 1.0), dapple_intensity);
				band_mid2 = max(band_mid2, band_lit2);
			}
		}
		lit_factor = mix(band_mid2 * 0.50, 1.0, band_lit2);
		float up_t2 = clamp(w_norm.y * 0.5 + 0.5, 0.0, 1.0);
		float core_val2 = clamp(mix(0.90, is_skin_px ? 0.58 : 0.44, shadow_depth), 0.16, 0.94);
		vec3 sh_cool2 = compute_anime_chromatic_shadow(ALBEDO, vec3(0.38, 0.52, 0.98), is_skin_px, 0.34, core_val2);
		sh_cool2 *= mix(0.74, 1.0, ilm_ao);
		// Clearly distinct warm rose-coral / golden-apricot subsurface mid-tone band
		vec3 warm_mid2 = mix(
			compute_anime_chromatic_shadow(ALBEDO, vec3(1.0, 0.42, 0.44), is_skin_px, 0.36, clamp(core_val2 + 0.24, 0.34, 0.94)),
			ALBEDO * vec3(1.10, 0.78, 0.76),
			0.52
		);
		vec3 lit_s2 = ALBEDO * vec3(1.06, 1.06, 1.09) * mix(vec3(1.0), hemi_sky_color.rgb, hemi_strength * 0.20 * up_t2);
		vec3 final_s2 = mix(sh_cool2, warm_mid2, band_mid2);
		final_s2 = mix(final_s2, lit_s2, band_lit2);
		if (use_ilm_tex) {
			final_s2 += (ALBEDO * 0.24 + vec3(0.04)) * smoothstep(0.58, 0.82, ilm_curv) * (0.35 + 0.65 * band_lit2);
		}
		final_s2 = apply_anime_halftone_shadow(final_s2, sh_cool2, lit_factor, ilm_ao, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_s2 * LIGHT_COLOR * 0.97;

		if (!is_hair && !is_skin_px && !is_bare_cranium) {
			float back_s2 = (METALLIC > 0.25) ? 0.10 : 1.0;
			bool is_trim_g2 = (
				(is_tack_gold_matcap && use_palette_mask && texture(palette_mask_tex, v_uv).b > 0.35)
				|| (is_accent_gold && (!use_palette_mask || texture(palette_mask_tex, v_uv).g > 0.35 || texture(palette_mask_tex, v_uv).b > 0.35))
				|| (use_uv2_palette && v_uv2_trim > 0.45)
				|| (use_couture_atlas && (c_fl_l.r * couture_filigree_intensity) > 0.35)
			);
			if (use_matcap || is_trim_g2) {
				float g1_2 = smoothstep(0.38, 0.50, NORMAL.x * 0.40 + NORMAL.y * 0.80);
				float g2_2 = smoothstep(0.70, 0.82, NORMAL.x * 0.30 + NORMAL.y * 0.90);
				vec3 gold_c2 = mix(is_trim_g2 ? trim_color.rgb * 1.22 : ALBEDO * 1.25, vec3(1.0, 0.98, 0.94), g2_2);
				SPECULAR_LIGHT += gold_c2 * LIGHT_COLOR * ((g1_2 * 0.52 + g2_2 * 0.98) * back_s2);
			} else {
				vec3 h_s2 = normalize(LIGHT + VIEW);
				float spec_b2 = smoothstep(0.925, 0.965, clamp(dot(NORMAL, h_s2), 0.0, 1.0)) * (0.25 + 0.75 * band_lit2);
				SPECULAR_LIGHT += (ALBEDO * 0.85 + vec3(0.08, 0.09, 0.11)) * LIGHT_COLOR * (spec_b2 * 0.52 * back_s2);
			}
		}
		// Signature 360-deg Modern JRPG Jewel Rim (cool azure-champagne silhouette gleam)
		if (backlight_rim_intensity > 0.001 && !is_bare_cranium) {
			float fres_j = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.8);
			float rim_j = smoothstep(0.28, 0.68, fres_j);
			float side_w = mix(0.42, 1.45, clamp(1.0 - band_lit2 * 0.75, 0.0, 1.0));
			vec3 jewel_rim = mix(ALBEDO * 1.25 + vec3(0.22, 0.38, 0.62), backlight_rim_color.rgb, 0.48);
			float up_g2 = smoothstep(-0.35, 0.35, w_norm.y + 0.25);
			SPECULAR_LIGHT += jewel_rim * LIGHT_COLOR * (rim_j * side_w * up_g2 * backlight_rim_intensity * 1.40 * rim_open);
		}
	} else if (g_anime_shader_style == 3) {
		// =====================================================================
		// STYLE 3: Watercolor (Warm Paper Aquarelle Wash + Wet Pigment Drying Fringe + Matte Gouache)
		// =====================================================================
		atten_band = smoothstep(0.05, 0.92, ATTENUATION);
		float brush_w = eval_watercolor_brush_wave(v_local_pos);
		float ndotl_wc = ndotl * mix(0.70, 1.0, smoothstep(0.14, 0.70, ilm_ao)) + brush_w * 0.22;
		float wc_soft = max(cel_softness, 0.145);
		float cel_wc = is_bare_cranium ? smoothstep(-0.70, 0.0, ndotl) : smoothstep(cel_threshold - 0.02 - wc_soft, cel_threshold - 0.02 + wc_soft, ndotl_wc);
		if (dapple_intensity > 0.001) {
			if (is_mount_dapple) {
				cel_wc *= mix(1.0, eval_mount_canopy_wave(v_world_pos, dapple_offset), dapple_intensity * 0.30);
			} else {
				vec2 gobo3 = eval_komorebi_gobo(v_world_pos, dapple_offset);
				float front3 = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
				cel_wc = mix(cel_wc, clamp(cel_wc * gobo3.x + gobo3.y * (1.0 - cel_wc) * 0.96 * front3, 0.0, 1.0), dapple_intensity);
			}
		}
		lit_factor = cel_wc * atten_band;
		float up_t3 = clamp(w_norm.y * 0.5 + 0.5, 0.0, 1.0);
		float half_wc = clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);

		// Airy high-key pastel cerulean/sage aquarelle wash with visible paper granulation
		float d_val3 = clamp(mix(0.94, is_skin_px ? 0.74 : 0.64, shadow_depth), 0.30, 0.96);
		float v_val3 = clamp(mix(0.90, is_skin_px ? 0.66 : 0.54, shadow_depth), 0.26, 0.93);
		vec3 sh_d3 = compute_anime_chromatic_shadow(ALBEDO, vec3(0.56, 0.78, 0.96), is_skin_px, 0.20, d_val3);
		vec3 sh_v3 = compute_anime_chromatic_shadow(ALBEDO, vec3(0.58, 0.74, 0.62), is_skin_px, 0.22, v_val3);
		vec3 sh_wc = mix(sh_v3, sh_d3, smoothstep(0.10, 0.90, up_t3)) * (0.94 + brush_w * 0.11);
		sh_wc = mix(sh_wc, vec3(0.95, 0.93, 0.88), 0.14);
		sh_wc *= mix(0.82, 1.0, ilm_ao);

		// Warm ivory watercolor-paper tint on sunlit planes
		vec3 lit_wc = (ALBEDO * mix(0.94, 1.04, half_wc)) * vec3(1.03, 0.99, 0.92) + vec3(0.024, 0.018, 0.010);
		vec3 final_wc = mix(sh_wc, lit_wc, lit_factor);

		// Signature wet-on-dry watercolor pigment-pooling ring along the brush-textured shadow terminator
		float pigment_fringe = pow(clamp(lit_factor * (1.0 - lit_factor) * 4.0, 0.0, 1.0), 1.35);
		vec3 fringe_col = compute_anime_chromatic_shadow(ALBEDO, vec3(0.78, 0.40, 0.66), is_skin_px, 0.34, d_val3 * 0.76);
		final_wc = mix(final_wc, fringe_col, clamp(pigment_fringe * 0.64, 0.0, 0.64));

		final_wc = apply_anime_halftone_shadow(final_wc, sh_wc, lit_factor, ilm_ao, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_wc * LIGHT_COLOR * 0.98;

		// Soft matte chalky gouache lift (zero sharp mirror specular)
		if (!is_hair && !is_skin_px && !is_bare_cranium) {
			float back_s3 = (METALLIC > 0.25) ? 0.10 : 1.0;
			float gouache_dome = smoothstep(0.32, 0.95, clamp(1.0 - length(NORMAL.xy - vec2(-0.16, 0.30)), 0.0, 1.0));
			SPECULAR_LIGHT += (ALBEDO * 0.80 + vec3(0.16, 0.15, 0.12)) * LIGHT_COLOR * (gouache_dome * lit_factor * 0.18 * back_s3);
		}
		if (backlight_rim_intensity > 0.001 && !is_bare_cranium) {
			float rim_wc = smoothstep(0.42, 0.90, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float sh_g3 = clamp(1.0 - lit_factor * 0.60, 0.0, 1.0);
			SPECULAR_LIGHT += vec3(1.0, 0.96, 0.88) * LIGHT_COLOR * (rim_wc * sh_g3 * backlight_rim_intensity * 0.45 * rim_open);
		}
	} else if (g_anime_shader_style == 4) {
		// =====================================================================
		// STYLE 4: Dramatic (ArcSys / Trigger High-Contrast Graphic Shadow + Vermilion Edge + Blazing Rim)
		// =====================================================================
		atten_band = smoothstep(0.30, 0.58, ATTENUATION);
		float ndotl_s4 = ndotl * mix(0.54, 1.0, smoothstep(0.18, 0.76, ilm_ao));
		float cut_s4 = cel_threshold + 0.32;
		float cel_s4 = is_bare_cranium ? smoothstep(-0.70, 0.0, ndotl) : smoothstep(cut_s4 - 0.006, cut_s4 + 0.006, ndotl_s4);
		if (dapple_intensity > 0.001) {
			if (is_mount_dapple) {
				cel_s4 *= mix(1.0, eval_mount_canopy_wave(v_world_pos, dapple_offset), dapple_intensity * 0.30);
			} else {
				vec2 gobo4 = eval_komorebi_gobo(v_world_pos, dapple_offset);
				float front4 = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
				cel_s4 = mix(cel_s4, clamp(cel_s4 * gobo4.x + gobo4.y * (1.0 - cel_s4) * 0.96 * front4, 0.0, 1.0), dapple_intensity);
			}
		}
		lit_factor = cel_s4 * atten_band;

		vec3 drama_env = vec3(0.22, 0.18, 0.74);
		float val_s4 = clamp(mix(0.80, is_skin_px ? 0.38 : 0.22, clamp(shadow_depth, 0.2, 1.15)), 0.08, 0.86);
		vec3 sh_s4 = compute_anime_chromatic_shadow(ALBEDO, drama_env, is_skin_px, 0.46, val_s4);
		sh_s4 *= mix(0.58, 1.0, ilm_ao);
		vec3 lit_s4 = ALBEDO * 1.11;
		vec3 final_s4 = mix(sh_s4, lit_s4, lit_factor);
		if (use_ilm_tex && ilm_ink > 0.04) {
			final_s4 = mix(final_s4, final_s4 * vec3(0.12, 0.09, 0.24), clamp(ilm_ink * 0.88, 0.0, 0.88));
		}
		// Signature Studio Trigger / ArcSys hot vermilion-rose terminator spark
		float edge_spark = smoothstep(cut_s4 - 0.045, cut_s4, ndotl_s4) * (1.0 - smoothstep(cut_s4, cut_s4 + 0.045, ndotl_s4));
		vec3 slash_sss = (!is_hair) ? (vec3(0.42, 0.07, 0.14) * edge_spark * atten_band) : vec3(0.0);
		final_s4 = apply_anime_halftone_shadow(final_s4, sh_s4, lit_factor, ilm_ao, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += (final_s4 + slash_sss) * LIGHT_COLOR * 0.96;

		if (!is_hair && !is_skin_px && !is_bare_cranium) {
			float back_s4 = (METALLIC > 0.25) ? 0.10 : 1.0;
			bool is_trim_g4 = (
				(is_tack_gold_matcap && use_palette_mask && texture(palette_mask_tex, v_uv).b > 0.35)
				|| (is_accent_gold && (!use_palette_mask || texture(palette_mask_tex, v_uv).g > 0.35 || texture(palette_mask_tex, v_uv).b > 0.35))
				|| (use_uv2_palette && v_uv2_trim > 0.45)
				|| (use_couture_atlas && (c_fl_l.r * couture_filigree_intensity) > 0.35)
			);
			if (use_matcap || is_trim_g4) {
				vec3 m_base4 = is_trim_g4 ? (trim_color.rgb * 1.24) : (ALBEDO * 1.26);
				SPECULAR_LIGHT += eval_sakuga_metal_bands(NORMAL, VIEW, m_base4) * LIGHT_COLOR * (1.22 * back_s4);
			} else {
				vec3 h_s4 = normalize(LIGHT + VIEW);
				float slash_sp = smoothstep(0.950, 0.957, clamp(dot(NORMAL, h_s4), 0.0, 1.0)) * lit_factor;
				SPECULAR_LIGHT += (ALBEDO * 0.90 + vec3(0.12, 0.09, 0.06)) * LIGHT_COLOR * (slash_sp * 0.82 * back_s4);
			}
		}
		if (backlight_rim_intensity > 0.001 && !is_bare_cranium) {
			float rim_s4 = smoothstep(0.56, 0.595, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float opp_s4 = smoothstep(-0.28, 0.42, dot(NORMAL, -LIGHT));
			float sh_g4 = clamp(1.0 - lit_factor * 0.65, 0.0, 1.0);
			vec3 hdr_rim4 = mix(backlight_rim_color.rgb, vec3(1.0, 0.82, 0.40), 0.52) * 1.60;
			float up_g4 = smoothstep(-0.35, 0.35, w_norm.y + 0.25);
			SPECULAR_LIGHT += hdr_rim4 * LIGHT_COLOR * (rim_s4 * opp_s4 * sh_g4 * up_g4 * backlight_rim_intensity * 1.90 * rim_open);
		}
	} else if (!theatrical_twilight_mode) {
		// ALT 3 / V3 — Style 0: Royal Atelier / Infinity Nikki Subsurface Couture & Velvety Creature Hybrid
		bool is_mount_coat = (use_mount_body_zones || use_mount_pattern || use_mount_surface_tex || wing_translucency_strength > 0.01 || (!is_hair && !is_skin_px && ilm_matclass > 0.45));
		atten_band = is_skin_px ? smoothstep(0.06, 0.94, ATTENUATION) : smoothstep(0.12, 0.88, ATTENUATION);
		if (use_mount_body_zones || wing_translucency_strength > 0.01) { // where light only grazes coat or wing, the shadow map shows as a hatch pattern
			float wing_a = wing_translucency_strength > 0.01 && use_palette_mask ? texture(palette_mask_tex, v_uv).a : 0.0;
			float wing_coat = smoothstep(0.02, 0.05, wing_a) * smoothstep(0.12, 0.08, wing_a); // the coat that runs up a wing is painted with this alpha: it takes nearly the whole shadow, or a pale ring stands around its root
			atten_band = mix(1.0, atten_band, max(0.8 * wing_coat, smoothstep(cel_threshold + 0.08, cel_threshold + 0.38, ndotl)));
			if (wing_shadow_through > 0.001) {
				atten_band = mix(atten_band, 1.0, wing_shadow_through * smoothstep(0.02, 0.30, wing_a));
			}
		}
		// Soft anatomical & couture shadow wrap (eliminates razor-hard 2-tone plastic steps on creature barrels & silk folds!)
		float nikki_soft = is_skin_px
			? max(cel_softness, 0.095)
			: (is_mount_coat ? max(cel_softness, 0.25) : max(cel_softness, 0.125));
		float cel_step = is_bare_cranium
			? smoothstep(-0.70, 0.0, ndotl)
			: smoothstep(cel_threshold - nikki_soft, cel_threshold + nikki_soft, ndotl * mix(0.64, 1.0, smoothstep(0.14, 0.74, ilm_ao)));
		if (dapple_intensity > 0.001) {
			if (is_mount_dapple) {
				cel_step *= mix(1.0, eval_mount_canopy_wave(v_world_pos, dapple_offset), dapple_intensity * 0.30);
			} else {
				vec2 gobo = eval_komorebi_gobo(v_world_pos, dapple_offset);
				float front_side = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
				float dapple_lit = clamp(cel_step * gobo.x + gobo.y * (1.0 - cel_step) * 0.96 * front_side, 0.0, 1.0);
				cel_step = mix(cel_step, dapple_lit, dapple_intensity);
			}
		}
		float half_lam = clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
		float up_t = clamp(w_norm.y * 0.5 + 0.5, 0.0, 1.0);
		lit_factor = cel_step * atten_band;
		if (smooth_shade_side) {
			atten_band *= smoothstep(cel_threshold - 0.05, cel_threshold + 0.25, ndotl);
		}

		// Continuous Disney-Burley / Half-Lambert sculptural volume roll-off + soft highlight shoulder on snow-white coats/feathers & porcelain skin (0% RGB 255 clipping!)
		float wrap_amt = is_mount_coat ? 0.96 : clamp(max(form_wrap_strength, 0.28) / 0.30, 0.0, 1.0);
		float lit_sculpt = mix(1.0, mix(0.70, 0.98, smoothstep(0.12, 0.96, half_lam)), wrap_amt);
		float high_white = smoothstep(0.62, 0.96, dot(ALBEDO, vec3(0.299, 0.587, 0.114)));
		vec3 base_soft_alb = mix(ALBEDO, ALBEDO * 0.74 + vec3(0.025), high_white * 0.88);
		if (is_hair) {
			// Natural warm chestnut-amber hair harmony in Style 0 (prevents radioactive neon-orange crown saturation!)
			float hair_luma = dot(base_soft_alb, vec3(0.299, 0.587, 0.114));
			base_soft_alb = mix(vec3(hair_luma), base_soft_alb, 0.84) * 0.88;
		}
		vec3 lit_rgb = base_soft_alb * lit_sculpt * mix(vec3(1.0), hemi_sky_color.rgb, hemi_strength * 0.16 * up_t);
		if (dark_dye_fold_lift > 0.001 && !is_skin_px && !is_hair) {
			float alb_luma_dd = dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722));
			float dark_dd = (1.0 - smoothstep(0.006, 0.095, alb_luma_dd)) * dark_dye_fold_lift;
			float crest_dd = smoothstep(0.38, 0.92, half_lam) * ilm_ao;
			lit_rgb = lit_rgb * (1.0 + 0.34 * dark_dd * crest_dd) + vec3(0.018, 0.016, 0.028) * (dark_dd * (0.28 + 0.72 * crest_dd));
		}

		// Luminous Pastel-Periwinkle & Warm Ground-Bounce GI Shadows (never muddy charcoal!)
		float dorsal_val = clamp(mix(0.93, is_skin_px ? 0.68 : 0.56, shadow_depth), 0.20, 0.95);
		float ventral_val = clamp(mix(0.90, is_skin_px ? 0.58 : 0.44, shadow_depth), 0.16, 0.92);
		vec3 sh_dorsal = compute_anime_chromatic_shadow(ALBEDO, shadow_color.rgb, is_skin_px, 0.22, dorsal_val);
		vec3 sh_ventral = compute_anime_chromatic_shadow(ALBEDO, hemi_ground_color.rgb, is_skin_px, 0.24, ventral_val);
		vec3 sh_rgb = mix(sh_ventral, sh_dorsal, smoothstep(0.14, 0.86, up_t));
		sh_rgb *= mix(0.74, 1.0, ilm_ao) * mix(0.80, 1.0, atten_band);

		vec3 final_c = mix(sh_rgb, lit_rgb, lit_factor);
		// V4 Ground-Contact AO under hooves, paws & riding boots (grounds steeds & Princess organically onto sunlit flagstones!)
		if (!disable_ground_contact_ao && !is_face_sdf && !is_hair && !is_jewelry_mode && wing_translucency_strength <= 0.001) {
			float ground_prox = smoothstep(0.01, 0.16, max(0.0, v_local_pos.y));
			final_c *= mix(0.76, 1.0, ground_prox);
		}

		// Subtle 3D ILM Curvature muscle/feather ridge definition (protected from white blowout)
		if (use_ilm_tex) {
			float white_guard = 1.0 - smoothstep(0.72, 0.95, dot(ALBEDO, vec3(0.333))) * 0.65;
			float ridge_hl = smoothstep(0.55, 0.82, ilm_curv) * (0.24 + 0.76 * lit_factor) * white_guard;
			final_c += (ALBEDO * 0.18 + vec3(0.028)) * ridge_hl;
			if (ilm_ink > 0.04) {
				vec3 wc_ink = compute_anime_chromatic_shadow(ALBEDO, shadow_color.rgb, is_skin_px, 0.26, 0.42);
				final_c = mix(final_c, wc_ink, clamp(ilm_ink * 0.48, 0.0, 0.48));
			}
			final_c *= mix(vec3(1.0), vec3(0.56, 0.55, 0.60), deep_shade) * (1.0 - 0.62 * drawn_black);
		}

		// Porcelain Subsurface Skin Terminator Band + Backlit Couture Chiffon/Petticoat Hem Translucency!
		vec3 sss3 = (!is_hair)
			? ((is_skin_px ? vec3(0.20, 0.072, 0.058) : vec3(0.11, 0.042, 0.036) * terminator_glow) * (cel_step * (1.0 - cel_step) * 4.0) * atten_band)
			: vec3(0.0);
		if (!is_skin_px && !is_hair && (garment_layer_tier >= 1 || use_uv2_palette)) {
			float back_cloth = max(0.0, dot(-NORMAL, LIGHT));
			float view_through = 0.35 + 0.65 * smoothstep(-0.15, 0.85, dot(-LIGHT, VIEW));
			vec3 hem_glow = (ALBEDO * vec3(1.18, 0.96, 0.92) + vec3(0.10, 0.06, 0.06)) * (back_cloth * view_through * 0.28 * atten_band);
			sss3 += hem_glow;
		}
		final_c = apply_anime_halftone_shadow(final_c, sh_rgb, lit_factor, ilm_ao, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		// Smooth Reinhard highlight shoulder so sunlit white fur, feathers, and porcelain skin NEVER clip to flat RGB(255,255,255)!
		vec3 diff_tot = final_c + sss3;
		diff_tot = diff_tot / (vec3(1.0) + max(vec3(0.0), diff_tot - vec3(0.58)) * 0.55);
		DIFFUSE_LIGHT += diff_tot * LIGHT_COLOR * 0.94;

		// Infinity Nikki Tactile Speculars: Real Half-Vector Anisotropic Brushed Equine Fur + Velvety Asperity Fuzz + Woven Couture Sheen (ZERO camera-locked plastic MatCap blobs!)
		if (!is_hair && !is_skin_px && !is_bare_cranium) {
			float back_spec_scale = (METALLIC > 0.25) ? 0.10 : 1.0;
			float mc_dome = clamp(1.0 - length(NORMAL.xy - vec2(-0.18, 0.32)), 0.0, 1.0);
			bool is_trim_gold = (
				(is_tack_gold_matcap && use_palette_mask && texture(palette_mask_tex, v_uv).b > 0.35)
				|| (is_accent_gold && (!use_palette_mask || texture(palette_mask_tex, v_uv).g > 0.35 || texture(palette_mask_tex, v_uv).b > 0.35))
				|| (use_uv2_palette && v_uv2_trim > 0.45)
				|| (use_couture_atlas && (c_fl_l.r * couture_filigree_intensity) > 0.35)
			);
			bool is_gold_metal = (use_matcap || is_trim_gold);
			if (is_gold_metal) {
				vec3 h_gold = normalize(LIGHT + VIEW);
				float ndh_g = clamp(dot(NORMAL, h_gold), 0.0, 1.0);
				float g1 = smoothstep(0.42, 0.62, NORMAL.x * 0.38 + NORMAL.y * 0.80);
				float g2 = pow(max(0.0001, ndh_g), 24.0) * 0.85 + smoothstep(0.76, 0.90, NORMAL.x * 0.30 + NORMAL.y * 0.88) * 0.55;
				vec3 metal_base = is_trim_gold
					? (use_uv2_palette ? mix(trim_color.rgb * 1.15, vec3(1.0, 0.88, 0.52), 0.45) : vec3(1.0, 0.86, 0.48))
					: (ALBEDO * 1.22 + vec3(0.06));
				vec3 gold_c = mix(metal_base, vec3(1.0, 0.98, 0.93), clamp(g2, 0.0, 1.0));
				float metal_str = use_matcap ? max(matcap_intensity, 0.72) : 0.78 * (is_trim_gold ? gold_gleam : 1.0);
				SPECULAR_LIGHT += gold_c * LIGHT_COLOR * ((g1 * 0.38 + g2 * 0.78) * metal_str * (0.38 + 0.62 * atten_band) * back_spec_scale);
			} else if (!disable_fur_pearl_ring && is_mount_coat) {
				// V4 Velvety Brushed Equine/Feline Groom Sheen: Anisotropic satin muscle gleam + warm peach-gold grazing peach-fuzz (white_damp prevents RGB 255 blowout on snow-white Unicorn/Pegasus/Alicorn!)
				vec3 h_fur = normalize(LIGHT + VIEW);
				float ndh_f = clamp(dot(NORMAL, h_fur), 0.0, 1.0);
				float ndv_f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
				float white_damp = 1.0 - smoothstep(0.60, 0.92, dot(ALBEDO, vec3(0.333))) * 0.88;
				// Broad directional satin muscle-groom highlight + velvety golden silhouette peach-fuzz scatter (V4 Pillar 4!)
				float aniso_band = smoothstep(0.50, 0.88, ndh_f) * (0.65 + 0.35 * sin(v_uv.x * 18.0 + NORMAL.y * 4.0));
				float coat_luma_f = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
				white_damp *= 1.0 - drawn_black;
				float coat_sheen = (pow(max(0.0001, ndh_f), 8.0) * 0.28 + aniso_band * 0.12) * lit_factor * white_damp;
				float fur_fuzz = pow(max(0.0001, 1.0 - ndv_f), 3.1) * (0.28 + 0.72 * lit_factor) * 0.24 * white_damp;
				vec3 coat_rim_tint = backlight_rim_color.rgb * mix(ALBEDO * 2.10 + vec3(0.055, 0.030, 0.014), vec3(1.0), smoothstep(0.22, 0.72, coat_luma_f));
				vec3 coat_col = mix(ALBEDO * 1.32 + vec3(0.045, 0.026, 0.010), coat_rim_tint, 0.32);
				SPECULAR_LIGHT += coat_col * LIGHT_COLOR * ((coat_sheen + fur_fuzz) * back_spec_scale);
			} else if (!use_couture_atlas) {
				// Woven Couture Garment Satin & Grazing Velvet Fuzz
				vec3 h_cl = normalize(LIGHT + VIEW);
				float ndh_c = clamp(dot(NORMAL, h_cl), 0.0, 1.0);
				float ndv_c = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
				float cloth_sheen = pow(max(0.0001, ndh_c), 14.0) * lit_factor * velvet_sheen * 0.52;
				float velvet_rim = pow(max(0.0001, 1.0 - ndv_c), 3.6) * (0.30 + 0.70 * lit_factor) * velvet_sheen * 0.45;
				SPECULAR_LIGHT += (ALBEDO * 1.20 + vec3(0.06, 0.04, 0.05)) * LIGHT_COLOR * ((cloth_sheen + velvet_rim) * back_spec_scale);
			}

			// Couture Option B/C Anisotropic Silk/Satin Sheen, Plush Velvet Peach-Fuzz & Crystal Micro-Glints
			if (use_couture_atlas) {
				if (couture_silk_sheen > 0.001) {
					vec3 h_silk = normalize(LIGHT + VIEW);
					float ndoth = clamp(dot(NORMAL, h_silk), 0.0, 1.0);
					float dam_spec = mix(0.45, 1.0, max(c_ilm_l.b, c_fl_l.g * couture_damask_intensity));
					float silk_band = smoothstep(0.72, 0.93, ndoth) * dam_spec * (0.30 + 0.70 * lit_factor);
					float dark_satin_dd = (1.0 - smoothstep(0.006, 0.095, dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722)))) * dark_dye_fold_lift;
					vec3 silk_tint = mix(ALBEDO * (1.28 + 1.35 * dark_satin_dd) + vec3(0.06, 0.03, 0.05) * (1.0 - 0.55 * dark_satin_dd), vec3(1.0, 0.95, 0.90), mix(0.28, 0.07, dark_satin_dd));
					SPECULAR_LIGHT += silk_tint * LIGHT_COLOR * (silk_band * couture_silk_sheen * 0.48 * back_spec_scale);
				}
				if (couture_velvet_fuzz > 0.001) {
					float graz = pow(max(0.0001, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0)), 3.6);
					vec3 fuzz_col = ALBEDO * 1.42 + vec3(0.12, 0.06, 0.09);
					SPECULAR_LIGHT += fuzz_col * LIGHT_COLOR * (graz * (0.35 + 0.65 * lit_factor) * couture_velvet_fuzz * 0.55 * back_spec_scale);
				}
				float glint_mask = max(c_ilm_l.a, smoothstep(0.45, 0.95, couture_glint_intensity) * 0.82);
				if (couture_glint_intensity > 0.001 && glint_mask > 0.12) {
					vec3 h_gl = normalize(LIGHT + VIEW);
					float sparkle_wave = sin(v_uv.x * 260.0 + VIEW.x * 24.0) * cos(v_uv.y * 260.0 + VIEW.y * 24.0);
					float glint = smoothstep(0.68, 0.94, sparkle_wave) * smoothstep(0.38, 0.88, dot(NORMAL, h_gl)) * glint_mask;
					SPECULAR_LIGHT += vec3(1.0, 0.97, 0.88) * LIGHT_COLOR * (glint * couture_glint_intensity * 1.65 * back_spec_scale);
				}
			}
		}

		// Crisp Opposite-Quarter Shadow-Side Kogyakko Rim (coat-proportional chromatic tint prevents AgX chalk-white blowout on dark bay/tawny coats!)
		if (backlight_rim_intensity > 0.001 && !is_bare_cranium) {
			float ndv_rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			float rim_fres = is_mount_coat ? smoothstep(0.60, 0.90, ndv_rim) : smoothstep(0.55, 0.78, ndv_rim);
			float opp_side = smoothstep(-0.22, 0.50, dot(NORMAL, -LIGHT));
			float up_gate = smoothstep(-0.35, 0.35, w_norm.y + 0.25);
			float sh_gate = clamp(1.0 - lit_factor * 0.70, 0.0, 1.0);
			float coat_luma_r = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
			float mount_white_rim_guard = is_mount_coat ? (1.0 - smoothstep(0.62, 0.92, coat_luma_r) * 0.52) : 1.0;
			vec3 mount_rim_tint = backlight_rim_color.rgb * mix(ALBEDO * 2.15 + vec3(0.06, 0.032, 0.014), vec3(1.0), smoothstep(0.22, 0.72, coat_luma_r));
			vec3 rim_col = is_mount_coat
				? mix(ALBEDO * 1.34 + vec3(0.035, 0.020, 0.008), mount_rim_tint, 0.42)
				: mix(ALBEDO * 1.25 + vec3(0.14), backlight_rim_color.rgb, 0.78);
			float rim_scale = is_mount_coat ? (0.48 * mount_white_rim_guard) : 1.0;
			SPECULAR_LIGHT += rim_col * LIGHT_COLOR * (rim_fres * opp_side * up_gate * sh_gate * backlight_rim_intensity * (is_hair ? 1.35 : 1.0) * 1.28 * rim_scale * rim_open);
		}
	} else {
		// ALT 4 — Twilight Cinema (60% Shadow Coverage + Deep Cobalt-Indigo + Blazing 1.75x HDR Rim)
		atten_band = is_skin_px ? smoothstep(0.12, 0.88, ATTENUATION) : smoothstep(0.22, 0.72, ATTENUATION);
		float cel_step = is_bare_cranium
			? smoothstep(-0.70, 0.0, ndotl)
			: smoothstep(0.28 - 0.025, 0.28 + 0.025, ndotl * mix(0.58, 1.0, smoothstep(0.18, 0.74, ilm_ao)));
		if (dapple_intensity > 0.001) {
			if (is_mount_dapple) {
				cel_step *= mix(1.0, eval_mount_canopy_wave(v_world_pos, dapple_offset), dapple_intensity * 0.30);
			} else {
				vec2 gobo = eval_komorebi_gobo(v_world_pos, dapple_offset);
				float front_side = smoothstep(0.05, 0.25, dot(NORMAL, VIEW));
				float dapple_lit = clamp(cel_step * gobo.x + gobo.y * (1.0 - cel_step) * 0.96 * front_side, 0.0, 1.0);
				cel_step = mix(cel_step, dapple_lit, dapple_intensity);
			}
		}
		lit_factor = cel_step * atten_band;
		if (smooth_shade_side) {
			atten_band *= smoothstep(0.28 - 0.05, 0.28 + 0.25, ndotl);
		}

		vec3 indigo_env = vec3(0.24, 0.28, 0.72);
		float tw_val = clamp(mix(0.86, is_skin_px ? 0.50 : 0.38, clamp(shadow_depth, 0.0, 1.08)), 0.32, 0.90);
		vec3 sh_col = compute_anime_chromatic_shadow(ALBEDO, indigo_env, is_skin_px, 0.32, tw_val);
		if (!is_skin_px) {
			vec3 base_hsv = rgb2hsv(max(ALBEDO, vec3(0.002)));
			if (base_hsv.y < 0.15) {
				vec3 sh_hsv = rgb2hsv(max(sh_col, vec3(0.002)));
				sh_hsv.x = rgb2hsv(indigo_env).x;
				sh_hsv.y = max(sh_hsv.y, 0.32);
				float tw_floor = mix(0.36, min(0.36, max(0.006, base_hsv.z * 0.72)), clamp(dark_dye_fold_lift, 0.0, 1.0));
				sh_hsv.z = max(sh_hsv.z, tw_floor);
				sh_col = hsv2rgb(sh_hsv);
			}
		}
		sh_col *= mix(0.72, 1.0, ilm_ao) * mix(0.80, 1.0, atten_band);
		vec3 lit_col = ALBEDO * 1.04;
		vec3 final_c = mix(sh_col, lit_col, lit_factor);
		if (use_ilm_tex && ilm_ink > 0.05) {
			final_c = mix(final_c, final_c * vec3(0.24, 0.20, 0.36), clamp(ilm_ink * 0.68, 0.0, 0.68));
		}
		final_c = apply_anime_halftone_shadow(final_c, sh_col, lit_factor, ilm_ao, FRAGCOORD.xy, VIEWPORT_SIZE, false, v_uv);
		DIFFUSE_LIGHT += final_c * LIGHT_COLOR * 0.94;

		// Blazing 1.75x Golden-Amber HDR Kogyakko Rim
		if (backlight_rim_intensity > 0.001 && !is_bare_cranium) {
			float rim_fres = smoothstep(0.48, 0.74, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
			float opp_side = smoothstep(-0.30, 0.45, dot(NORMAL, -LIGHT));
			float sh_gate = clamp(1.0 - lit_factor * 0.64, 0.0, 1.0);
			vec3 hdr_rim = mix(backlight_rim_color.rgb, vec3(1.0, 0.82, 0.46), 0.45) * 1.45;
			SPECULAR_LIGHT += hdr_rim * LIGHT_COLOR * (rim_fres * opp_side * sh_gate * backlight_rim_intensity * 1.75 * rim_open);
		}
	}

	// Alt HR2: Head-space crown angel-ring + sculpted M-ridge jewel flecks (with UV.y fallback for non-head-space hair/fur)
	if (is_hair && hair_sheen_intensity > 0.001) {
		vec4 hflow = use_hair_flow ? texture(hair_flow_tex, vec2(fract(v_uv.x * 0.42), clamp(v_uv.y, 0.0, 1.0))) : vec4(0.85, 0.5, 1.0, 0.0);
		float view_elev = clamp(VIEW.y, -0.45, 0.45);
		bool crisp_hair_spec = (g_anime_shader_style == 1 || g_anime_shader_style == 4);
		float hl_band = 0.0;
		if (use_head_space_angel_ring) {
			float lock_stagger = sin(v_hair_c0.x * 1.7 + 0.6) * 0.011;
			float ax_u = abs(v_uv.x - 0.5);
			float m_crest = 1.0 - smoothstep(0.02, 0.24, ax_u);
			float m_lobe = 1.0 - smoothstep(0.02, 0.16, abs(ax_u - 0.31));
			float m_groove = 1.0 - smoothstep(0.01, 0.075, abs(ax_u - 0.16));
			float ridge_mask = clamp(max(m_crest, m_lobe * 0.88) * (1.0 - 0.72 * m_groove), 0.0, 1.0);
			float crown_y = 0.076 - 0.038 * view_elev + lock_stagger + (hflow.g - 0.5) * 0.014 + (m_crest - 0.45 * m_groove) * 0.009;
			float crown_gate = smoothstep(-0.045, 0.012, v_local_pos.y) * (1.0 - smoothstep(0.142, 0.182, v_local_pos.y));
			float dy_c = abs(v_local_pos.y - crown_y);
			float main_c = crisp_hair_spec
				? (smoothstep(0.016, 0.012, dy_c) * step(0.24, hflow.r * (0.55 + 0.55 * ridge_mask)))
				: (smoothstep(0.026, 0.008, dy_c) * smoothstep(0.14, 0.42, hflow.r) * mix(0.42, 1.08, ridge_mask));
			float sub_c = crisp_hair_spec
				? (smoothstep(0.008, 0.005, abs(v_local_pos.y - (crown_y - 0.028))) * 0.62 * ridge_mask)
				: (smoothstep(0.014, 0.004, abs(v_local_pos.y - (crown_y - 0.030))) * 0.28 * ridge_mask);
			float lower_flow = (1.0 - smoothstep(-0.035, 0.025, v_local_pos.y)) * (1.0 - smoothstep(0.76, 0.94, v_uv.y));
			float lower_crest = ridge_mask * smoothstep(0.26, 0.58, hflow.r) * 0.24 * lower_flow;
			hl_band = clamp(max(main_c, sub_c) * crown_gate + lower_crest, 0.0, 1.0);
		} else {
			float ring_y = hair_sheen_band_v + (hflow.g - 0.5) * 0.032 + 0.08 * view_elev;
			float tip_fade = 1.0 - smoothstep(0.62, 0.80, v_uv.y);
			float main_hl = crisp_hair_spec
				? (smoothstep(0.024, 0.020, abs(v_uv.y - ring_y)) * step(0.26, hflow.r))
				: (smoothstep(0.038, 0.014, abs(v_uv.y - ring_y)) * smoothstep(0.20, 0.42, hflow.r));
			float sub_hl = crisp_hair_spec
				? (smoothstep(0.010, 0.007, abs(v_uv.y - (ring_y + 0.052))) * 0.65)
				: (smoothstep(0.018, 0.006, abs(v_uv.y - (ring_y + 0.056))) * 0.24);
			hl_band = clamp(max(main_hl, sub_hl), 0.0, 1.0) * tip_fade;
		}
		vec3 half_vec = LIGHT + VIEW;
		half_vec = dot(half_vec, half_vec) > 0.000001 ? normalize(half_vec) : vec3(0.0); // no shine when the sun stands exactly behind her
		float spec_gate = crisp_hair_spec
			? smoothstep(0.66, 0.71, clamp(dot(NORMAL, half_vec), 0.0, 1.0))
			: smoothstep(0.50, 0.84, clamp(dot(NORMAL, half_vec), 0.0, 1.0));
		float style_hair_mult = (g_anime_shader_style == 3) ? 0.50 : ((g_anime_shader_style == 0) ? 0.58 : (crisp_hair_spec ? 1.35 : 1.05));
		float sheen = hl_band * spec_gate * clamp(lit_factor, 0.0, 1.0) * hair_sheen_intensity * style_hair_mult;
		if (painted_hair && g_anime_shader_style == 0) {
			sheen = 0.0;
			if (hair_sun) {
				float shine = hl_band * mix(0.5 * smoothstep(0.5, 0.9, dot(NORMAL, VIEW)), spec_gate, lit_factor);
				SPECULAR_LIGHT += light_for_picture(hair_shine(hair_c, ALBEDO, LIGHT_COLOR * mix(0.25, 1.0, lit_factor), shine)) - light_for_picture(hair_c);
			}
		}
		vec3 tinted_sheen = mix(max(ALBEDO, vec3(0.10, 0.09, 0.16)) * 1.38 + hair_tip_color.rgb * 0.22, hair_sheen_color.rgb, crisp_hair_spec ? 0.42 : 0.18);
		SPECULAR_LIGHT += tinted_sheen * LIGHT_COLOR * sheen;
	}

	// Option T1 per-scale / draconic scute specular glint (styles 4 & 5)
	if (use_mount_surface_tex && mount_surface_style >= 4 && mount_texture_relief > 0.001) {
		vec3 half_sc = normalize(LIGHT + VIEW);
		float sc_spec = smoothstep(0.62, 0.88, clamp(dot(NORMAL, half_sc), 0.0, 1.0));
		float sc_glint = clamp(msurf_l.a, 0.0, 1.0) * sc_spec * (0.28 + 0.72 * clamp(lit_factor, 0.0, 1.0)) * mount_texture_relief;
		vec3 sc_col = mix(ALBEDO * 1.45 + vec3(0.12), rim_color.rgb, 0.48);
		SPECULAR_LIGHT += sc_col * LIGHT_COLOR * (sc_glint * 0.68);
	}

	// Mount scale / feather micro-sheen specular highlight (gated by mount_pattern_tex.a)
	if (scale_sheen_intensity > 0.001) {
		float sheen_tex = use_mount_pattern ? texture(mount_pattern_tex, v_uv).a : 1.0;
		vec3 half_s = normalize(LIGHT + VIEW);
		float spec_s = smoothstep(0.68, 0.90, clamp(dot(NORMAL, half_s), 0.0, 1.0));
		float fres_s = smoothstep(0.35, 0.80, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		vec3 sheen_col = mix(ALBEDO * 1.45 + vec3(0.10), rim_color.rgb, 0.45);
		SPECULAR_LIGHT += sheen_col * LIGHT_COLOR * ((spec_s * 0.75 + fres_s * 0.35) * (0.30 + 0.70 * sheen_tex) * clamp(lit_factor, 0.0, 1.0) * scale_sheen_intensity);
	}

	// Backlit warm wing membrane / pinion translucency (gated by palette_mask_tex.a and damped on snow-white wings to prevent 255 blowout!)
	if (wing_translucency_strength > 0.001) {
		float back_dot = max(0.0, dot(-NORMAL, LIGHT));
		float trans_mask = use_palette_mask ? texture(palette_mask_tex, v_uv).a : 1.0;
		float view_wrap = 0.45 + 0.55 * smoothstep(-0.25, 0.85, dot(-LIGHT, VIEW));
		float white_wing_guard = 1.0 - smoothstep(0.62, 0.95, dot(ALBEDO, vec3(0.333))) * 0.72;
		vec3 warm_trans = ALBEDO * vec3(1.12, 0.88, 0.68) + vec3(0.10, 0.05, 0.02);
		DIFFUSE_LIGHT += warm_trans * LIGHT_COLOR * (back_dot * trans_mask * view_wrap * wing_translucency_strength * 0.46 * white_wing_guard);
	}

	// Procedural Anime Jewelry Specular Highlights (Metal Horizon Gleam, Gem Star Catchlight, Pearl Gloss, Opal Glint, Enamel Ribbon)
	if (is_jewelry_mode) {
		float jw2_l = clamp(v_uv2_trim, 0.0, 1.0);
		float jw1_l = clamp(v_uv2_x, 0.0, 1.0) * (1.0 - jw2_l);
		float jw0_l = (1.0 - clamp(v_uv2_x, 0.0, 1.0)) * (1.0 - jw2_l);
		int jmat_l = jewel_zone_mats.x;
		if (jw1_l >= jw0_l && jw1_l >= jw2_l) {
			jmat_l = jewel_zone_mats.y;
		} else if (jw2_l > jw0_l && jw2_l > jw1_l) {
			jmat_l = jewel_zone_mats.z;
		}
		vec3 h_jw = normalize(LIGHT + VIEW);
		float ndh_jw = clamp(dot(NORMAL, h_jw), 0.0, 1.0);
		if (jmat_l == 0) {
			// Shiny Metal: crisp dual-band anime metallic gleam tinted by the chosen metal color
			float mb1 = smoothstep(0.40, 0.50, NORMAL.x * 0.40 + NORMAL.y * 0.80);
			float mb2 = smoothstep(0.74, 0.83, NORMAL.x * 0.28 + NORMAL.y * 0.90);
			float spec_pin = smoothstep(0.90, 0.96, ndh_jw);
			vec3 m_spec = mix(ALBEDO * 1.45 + vec3(0.10), vec3(1.0, 0.99, 0.95), clamp(mb2 + spec_pin, 0.0, 1.0));
			SPECULAR_LIGHT += m_spec * LIGHT_COLOR * (mb1 * 0.44 + mb2 * 0.95 + spec_pin * 0.85);
		} else if (jmat_l == 1) {
			// Faceted Gem: razor-sharp white diamond catchlight + quantized facet fire + opposite-side internal glow
			vec3 q_nl = normalize(floor(NORMAL * 6.0 + vec3(0.5)) + vec3(0.001));
			float facet_flash = smoothstep(0.82, 0.92, clamp(dot(q_nl, h_jw), 0.0, 1.0));
			float pin_star = smoothstep(0.955, 0.985, ndh_jw);
			float opp_glow = smoothstep(0.05, 0.72, dot(-NORMAL, LIGHT)) * 0.48;
			DIFFUSE_LIGHT += (ALBEDO * 1.45 + vec3(0.12)) * LIGHT_COLOR * opp_glow;
			SPECULAR_LIGHT += mix(ALBEDO * 1.35 + vec3(0.35), vec3(1.0), 0.75) * LIGHT_COLOR * (facet_flash * 0.92 + pin_star * 1.65);
		} else if (jmat_l == 2) {
			// Smooth Pearl: soft satin pinpoint catchlight + velvet wrap glow
			float pearl_pin = smoothstep(0.88, 0.95, ndh_jw);
			float pearl_halo = smoothstep(0.62, 0.86, ndh_jw) * 0.30;
			SPECULAR_LIGHT += vec3(1.0, 0.98, 0.99) * LIGHT_COLOR * (pearl_pin * 0.95 + pearl_halo);
		} else if (jmat_l == 3) {
			// Rainbow Opal: iridescent spectral specular flash + glossy cabochon dome pinpoint
			float opal_pin = smoothstep(0.92, 0.975, ndh_jw);
			float op_ph = dot(NORMAL, h_jw) * 9.0 + v_local_pos.x * 45.0;
			vec3 op_fire = 0.55 + 0.45 * cos(op_ph + vec3(0.0, 2.1, 4.2));
			SPECULAR_LIGHT += (op_fire * smoothstep(0.68, 0.90, ndh_jw) * 0.72 + vec3(1.0) * opal_pin * 1.15) * LIGHT_COLOR;
		} else if (jmat_l == 4) {
			// Glossy Enamel: hard-edged cel lacquer highlight ribbon
			float enam_rib = smoothstep(0.86, 0.885, ndh_jw);
			SPECULAR_LIGHT += vec3(1.0, 0.99, 0.98) * LIGHT_COLOR * (enam_rib * 1.05);
		}
		if (couture_glint_intensity > 0.001) {
			float j_sp = sin(v_uv.x * 220.0 + VIEW.x * 28.0) * cos(v_uv.y * 220.0 + VIEW.y * 28.0);
			float j_gl = smoothstep(0.70, 0.95, j_sp) * smoothstep(0.32, 0.86, ndh_jw);
			SPECULAR_LIGHT += vec3(1.0, 0.98, 0.90) * LIGHT_COLOR * (j_gl * couture_glint_intensity * 1.55);
		}
	}
	}
}
