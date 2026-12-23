shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

// Calligraphy Iro-Trace Anime Eyelash & Eyeline Shader with L1/L2/L3 Selectable Tip Styles:
// COLOR.r = t_lash (0.0 welded at eyelid skin root -> 1.0 outer tip)
// COLOR.g = u_arc  (0.0 inner corner -> 1.0 outer canthus)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 core_color : source_color = vec4(0.11, 0.06, 0.07, 1.0);
uniform vec4 edge_tint : source_color = vec4(0.32, 0.16, 0.15, 1.0);
uniform int lash_style : hint_range(0, 2, 1) = 0; // 0=Feathered Fan, 1=Idol Spikes, 2=Cat-Wing
uniform float lash_length : hint_range(0.0, 1.0, 0.01) = 0.0;

varying float v_t_lash;
varying float v_u_arc;

void vertex() {
	// Un-gamma Blender glTF linear COLOR_0 back to perceptual [0..1]
	v_t_lash = pow(clamp(COLOR.r, 0.0, 1.0), 0.4545);
	v_u_arc = pow(clamp(COLOR.g, 0.0, 1.0), 0.4545);
	// Root vertices (t_lash == 0.0) stay 100% welded to eyelid skin (0.000 mm displacement)
	if (v_t_lash > 0.001) {
		float sx = (VERTEX.x >= 0.0) ? 1.0 : -1.0;
		float len_amp = 0.45 + 0.55 * lash_length;
		if (lash_style == 1) {
			// L2 Idol Spikes: 5 crisp Manhwa star-clump peaks along u_arc
			float spike_wave = pow(abs(sin(v_u_arc * 5.0 * PI)), 1.45);
			vec3 curl_dir = normalize(vec3(sx * (0.28 + 0.62 * v_u_arc), 0.72 + 0.16 * (1.0 - v_u_arc), -0.44));
			VERTEX += curl_dir * (0.0055 * len_amp * pow(v_t_lash, 1.15) * spike_wave);
		} else if (lash_style == 2) {
			// L3 Cat-Wing: sweeping outer-corner swallowtail wing extension + lateral outward flare
			float wing = pow(v_u_arc, 1.55);
			vec3 wing_dir = normalize(vec3(sx * 0.88, 0.42, -0.22));
			VERTEX += wing_dir * (0.0090 * len_amp * pow(v_t_lash, 1.12) * wing);
			VERTEX.x += sx * 0.0065 * pow(v_u_arc, 1.8) * v_t_lash * (0.45 + 0.75 * lash_length);
		}
	}
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (lash_style == 1) {
		// 5 pure linear pointed triangles (ΛΛΛΛΛ) scaled cleanly inside VRoid tex.a opaque band [0.0..0.72]
		float spike_max_t = 0.28;
		if (v_u_arc >= 0.14) {
			float hw = 0.060;
			float d_u = abs(v_u_arc - 0.22) / hw;
			d_u = min(d_u, abs(v_u_arc - 0.38) / hw);
			d_u = min(d_u, abs(v_u_arc - 0.54) / hw);
			d_u = min(d_u, abs(v_u_arc - 0.70) / hw);
			d_u = min(d_u, abs(v_u_arc - 0.86) / hw);
			spike_max_t = (d_u < 1.0) ? (0.72 - 0.44 * d_u) : 0.28;
		}
		if (v_t_lash > spike_max_t) {
			discard;
		}
	} else if (lash_style == 2 && v_t_lash > 0.38 && v_u_arc < 0.38) {
		// Taper inner-corner lash height slightly so the outer cat-wing silhouette reads dramatically
		float inner_cap = mix(0.40, 1.0, smoothstep(0.0, 0.38, v_u_arc));
		if (v_t_lash > inner_cap) {
			discard;
		}
	}
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.8);
	ALBEDO = mix(core_color.rgb, edge_tint.rgb, clamp(rim * 0.85, 0.0, 0.85));
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
}
