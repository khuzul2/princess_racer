shader_type canvas_item;

// 2D Distance-Field Auto-Border Seam / Gold Piping / Scalloped Lace Baker (Sprint 2.4)
// Input raw_mask_tex:
//   R = Alpha-Scissors keep mask (1.0 = solid fabric, 0.0 = cut out)
//   B = Painted Trim/Gold dye-channel mask (0..1)
// Output RGBA:
//   R = Keep mask (1.0 = keep, 0.0 = discard)
//   G = Auto-Border Piping / Lace Ring strictly on the kept fabric edge adjacent to cutouts (0..1)
//   B = Trim/Gold dye-channel mask (0..1)
//   A = 1.0

uniform sampler2D raw_mask_tex : filter_linear, repeat_disable;
uniform float border_width_px : hint_range(0.0, 20.0, 0.5) = 5.5;
uniform int border_mode : hint_range(0, 3, 1) = 1; // 0=Off, 1=Smooth Piping, 2=Scalloped Lace, 3=Dashed Stitch
uniform vec2 tex_size = vec2(1024.0, 1024.0);

void fragment() {
	vec4 center = texture(raw_mask_tex, UV);
	float keep = step(0.5, center.r);
	float trim_ch = clamp(center.b, 0.0, 1.0);
	float border_ring = 0.0;

	if (keep > 0.5 && border_width_px > 0.25 && border_mode > 0) {
		vec2 px = vec2(1.0) / max(tex_size, vec2(64.0));
		float min_hit_dist = border_width_px + 2.0;

		// 16-direction radial multi-ring distance probe for smooth anti-aliased edge piping
		for (int ring_i = 1; ring_i <= 4; ring_i++) {
			float r_px = border_width_px * (float(ring_i) / 4.0);
			for (int dir_i = 0; dir_i < 16; dir_i++) {
				float ang = float(dir_i) * 0.39269908; // TAU / 16
				vec2 offs = vec2(cos(ang), sin(ang)) * px * r_px;
				vec2 suv = clamp(UV + offs, vec2(0.001), vec2(0.999));
				float s_keep = texture(raw_mask_tex, suv).r;
				if (s_keep < 0.45) {
					min_hit_dist = min(min_hit_dist, r_px);
				}
			}
		}

		if (min_hit_dist <= border_width_px) {
			float eff_w = border_width_px;
			if (border_mode == 2) {
				// Scalloped lace eyelet wave along border
				float wave = 0.65 + 0.35 * abs(sin((UV.x + UV.y) * 3.14159265 * 42.0));
				eff_w *= wave;
			}
			border_ring = 1.0 - smoothstep(eff_w * 0.55, eff_w, min_hit_dist);
			if (border_mode == 3) {
				// Tailored couture dashed stitch line slightly inset from edge
				float stitch_band = smoothstep(eff_w * 0.22, eff_w * 0.45, min_hit_dist) * (1.0 - smoothstep(eff_w * 0.72, eff_w * 0.95, min_hit_dist));
				float dash = step(0.42, fract((UV.x * 120.0) + (UV.y * 120.0)));
				border_ring = stitch_band * dash;
			}
		}
	}

	COLOR = vec4(keep, clamp(border_ring, 0.0, 1.0), trim_ch, 1.0);
}
