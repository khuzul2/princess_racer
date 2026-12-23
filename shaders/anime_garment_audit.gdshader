shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_opaque;

// 8-Mode Garment & Lingerie Texture / UV / Topology Quality Auditor Shader (Sprint 2.3)
// 0 = Texel Density (px/cm) + Numbered UV Checkerboard + UV2 Zone Tints
// 1 = UV2 3-Channel Palette Zone Map (Primary = Rose, Secondary = Cyan, Trim = Gold)
// 2 = Couture Filigree (R) & Chantilly Lace Scissor (B) Channel Isolation
// 3 = Rose-Damask Jacquard (G) & Crevice AO (ILM.G) Channel Isolation
// 4 = Tangent Normal Relief & Calligraphic Seam Ink (A)
// 5 = 7-Zone Body Occlusion X-Ray (semi-translucent hologram / color-coded body zones)
// 6 = COLOR_0 Welded Tangent Outline Normals & Thickness (COLOR.a)
// 7 = CUSTOM0 Planar-DAT Continuum Pin-to-Hem Weights & Shell Offset

uniform int audit_mode : hint_range(0, 7, 1) = 0;
uniform bool is_body_xray_target = false;
uniform bool invert_uv2_y = true;
uniform vec2 tex_resolution = vec2(2048.0, 2048.0);
uniform vec2 couture_uv_scale = vec2(1.0, 1.0);
uniform int hidden_body_zones : hint_range(0, 127, 1) = 0;

uniform sampler2D couture_filigree_lace_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D couture_ilm_ao_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D couture_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D body_zones_tex : filter_nearest, repeat_disable, hint_default_black;
uniform sampler2D custom_preview_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool has_custom_preview_tex = false;

varying vec4 v_color0;
varying vec4 v_custom0;
varying vec3 v_world_pos;

void vertex() {
	v_color0 = COLOR;
	v_custom0 = CUSTOM0;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 zone_palette(int zid) {
	if (zid == 1) return vec3(0.95, 0.34, 0.44); // Zone 1 Upper Torso
	if (zid == 2) return vec3(0.96, 0.66, 0.24); // Zone 2 Waist
	if (zid == 3) return vec3(0.94, 0.88, 0.28); // Zone 3 Pelvis/Hips
	if (zid == 4) return vec3(0.32, 0.86, 0.54); // Zone 4 Upper Arms
	if (zid == 5) return vec3(0.26, 0.78, 0.96); // Zone 5 Forearms
	if (zid == 6) return vec3(0.56, 0.44, 0.98); // Zone 6 Thighs
	if (zid == 7) return vec3(0.92, 0.40, 0.86); // Zone 7 Shins/Feet
	return vec3(0.75, 0.74, 0.78);
}

void fragment() {
	float uv2_sec = clamp(UV2.x, 0.0, 1.0);
	float uv2_trim = invert_uv2_y ? (1.0 - clamp(UV2.y, 0.0, 1.0)) : clamp(UV2.y, 0.0, 1.0);
	float uv2_prim = clamp(1.0 - max(uv2_sec, uv2_trim), 0.0, 1.0);
	vec2 cuv = UV * couture_uv_scale;
	vec3 out_col = vec3(0.5);

	if (is_body_xray_target) {
		int zid = int(round(texture(body_zones_tex, UV).r * 255.0 / 32.0));
		bool is_culled = (zid >= 1 && zid <= 7 && ((hidden_body_zones >> (zid - 1)) & 1) == 1);
		vec3 zc = zone_palette(zid);
		float stripe = step(0.5, fract((UV.x + UV.y) * 48.0));
		out_col = is_culled ? mix(zc * 0.28, vec3(0.98, 0.22, 0.34), stripe * 0.55) : (zc * 0.88);
	} else if (audit_mode == 0) {
		vec2 guv = UV * 24.0;
		vec2 cell = floor(guv);
		float chk = mod(cell.x + cell.y, 2.0);
		vec2 f = fract(guv);
		float grid_line = 1.0 - smoothstep(0.0, 0.055, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));

		// True world-space texel density (px / cm) via screen-space derivatives!
		vec3 dpdx = dFdx(v_world_pos) * 100.0; // cm
		vec3 dpdy = dFdy(v_world_pos) * 100.0;
		vec2 dudx = dFdx(UV * tex_resolution);
		vec2 dudy = dFdy(UV * tex_resolution);
		float world_cm = max(0.0001, sqrt(0.5 * (dot(dpdx, dpdx) + dot(dpdy, dpdy))));
		float tex_px = sqrt(0.5 * (dot(dudx, dudx) + dot(dudy, dudy)));
		float px_per_cm = tex_px / world_cm;

		// Green = crisp 10..24 px/cm, Amber = borderline 5..10 px/cm, Red = stretched/blurry < 5 px/cm
		vec3 dens_col = mix(vec3(0.92, 0.24, 0.28), vec3(0.95, 0.76, 0.22), smoothstep(3.5, 8.5, px_per_cm));
		dens_col = mix(dens_col, vec3(0.18, 0.78, 0.54), smoothstep(8.5, 13.5, px_per_cm));
		out_col = mix(dens_col * 0.64, dens_col * 0.94, chk);
		out_col = mix(out_col, vec3(0.26, 0.76, 0.98), uv2_sec * 0.35);
		out_col = mix(out_col, vec3(0.99, 0.84, 0.32), uv2_trim * 0.65);
		if (has_custom_preview_tex) {
			vec4 cp = texture(custom_preview_tex, UV);
			out_col = mix(out_col, cp.rgb, cp.a * 0.45);
		}
		out_col = mix(out_col, vec3(0.98, 0.96, 0.92), grid_line * 0.38);
	} else if (audit_mode == 1) {
		out_col = vec3(0.84, 0.22, 0.38) * uv2_prim
			+ vec3(0.22, 0.76, 0.98) * uv2_sec
			+ vec3(0.99, 0.84, 0.30) * uv2_trim;
	} else if (audit_mode == 2) {
		vec4 cfl = texture(couture_filigree_lace_tex, cuv);
		out_col = vec3(0.08, 0.06, 0.11) + vec3(0.98, 0.82, 0.34) * cfl.r + vec3(0.42, 0.86, 1.0) * cfl.b;
	} else if (audit_mode == 3) {
		vec4 cfl = texture(couture_filigree_lace_tex, cuv);
		vec4 cilm = texture(couture_ilm_ao_tex, cuv);
		out_col = vec3(cilm.g) * mix(vec3(0.45, 0.38, 0.52), vec3(0.96, 0.88, 0.76), cfl.g);
	} else if (audit_mode == 4) {
		vec3 nm = texture(couture_normal_tex, cuv).rgb;
		float ink = texture(couture_filigree_lace_tex, cuv).a;
		out_col = mix(nm, vec3(0.98, 0.26, 0.44), ink * 0.85);
	} else if (audit_mode == 5) {
		// Wireframe-style holographic overlay so culled vs visible body zones underneath show clearly!
		vec2 f5 = fract(UV * 32.0);
		float w5 = 1.0 - smoothstep(0.0, 0.09, min(f5.x, f5.y));
		if (w5 < 0.25 && fract((FRAGCOORD.x + FRAGCOORD.y) * 0.5) < 0.5) {
			discard;
		}
		out_col = mix(vec3(0.24, 0.84, 0.98), vec3(0.99, 0.86, 0.42), w5);
	} else if (audit_mode == 6) {
		out_col = mix(vec3(0.15), v_color0.rgb, clamp(v_color0.a, 0.15, 1.0));
	} else {
		float lat_w = clamp(abs(v_custom0.z), 0.0, 1.0);
		float v_pin = 1.0 - clamp(UV.y, 0.0, 1.0);
		out_col = mix(vec3(0.16, 0.22, 0.42), mix(vec3(0.18, 0.86, 0.56), vec3(0.99, 0.56, 0.20), v_pin), lat_w);
	}

	if (!FRONT_FACING) {
		out_col *= 0.72;
	}
	ALBEDO = out_col;
}
