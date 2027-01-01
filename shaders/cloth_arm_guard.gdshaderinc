// An open cape has to lie over her upper arms. Its shoulder part follows her chest, and the top row of its cloth is pinned
// there. When an elbow swings back, neither of them gives way, and the sleeve comes out through the cape. So every vertex
// that would be inside of a sleeve is lifted on top of it. Set by scripts/character/cloth_arm_guard.gd.

group_uniforms ArmGuard;
// Both upper arms in the space of VERTEX: xyz = shoulder joint or elbow, w = radius of the sleeve there. Radius 0 = off.
uniform vec4 arm_guard_shoulder_l = vec4(0.0);
uniform vec4 arm_guard_elbow_l = vec4(0.0);
uniform vec4 arm_guard_shoulder_r = vec4(0.0);
uniform vec4 arm_guard_elbow_r = vec4(0.0);
// Where her back and the top of her head point to
uniform vec3 arm_guard_back = vec3(0.0, 0.0, 1.0);
uniform vec3 arm_guard_up = vec3(0.0, 1.0, 0.0);
// More room in metres for a shoulder piece that lies over the cloth of its own cape, or both would end up at the same height
uniform float arm_guard_over = 0.0;
group_uniforms;

void _lay_over_arm(inout vec3 pos, inout vec3 nrm, float cloth_weight, vec4 shoulder, vec4 elbow) {
	vec3 arm = elbow.xyz - shoulder.xyz;
	float arm_len = max(length(arm), 0.001);
	arm /= arm_len;
	vec3 rel = pos - shoulder.xyz;
	float along = dot(rel, arm) / arm_len;
	float t = clamp(along, 0.0, 1.0);
	vec3 d = rel - arm * (t * arm_len);
	float dist = length(d);
	float r = mix(shoulder.w, elbow.w, t);
	if (along <= 0.0 || dist > r * 3.0) {
		return;
	}
	// The part behind her shoulder goes over the arm to the back and the part in front of it to the front, the cloth always
	// to the back. Nothing goes sideways, or the cape would part above the arm.
	float side = mix(clamp(dot(rel, arm_guard_back) * 20.0, -1.0, 1.0), 1.0, cloth_weight);
	vec3 lift = arm_guard_back * side + arm_guard_up * 0.5;
	lift -= arm * dot(lift, arm);
	float lift_len = length(lift);
	lift = normalize(mix(d / max(dist, 0.0001), lift / max(lift_len, 0.0001), smoothstep(0.05, 0.35, lift_len)));

	float height = dot(d, lift);
	float facing = dot(nrm, lift);
	r += (0.0025 + 0.5 * arm_guard_over) * (1.0 + clamp(facing * 3.0, -1.0, 1.0)); // the outer side stays on top of the lining
	// The cape falls away to both sides of the arm like a tent that is 1.75 times as wide as the sleeve
	float tent_w2 = 3.0625 * r * r;
	vec3 beside = d - lift * height;
	float x = dot(beside, beside) / tent_w2;
	float need = r * (1.0 - x) - height;
	if (x >= 1.0 || need <= 0.0) {
		return;
	}
	need *= 1.0 - smoothstep(0.4, 1.0, x);
	need *= smoothstep(-2.6 * r, -1.6 * r, height); // an arm far behind the cape has come out at its edge
	need *= smoothstep(0.0, 0.25, along);
	pos += lift * need;
	vec3 tent_n = normalize(lift + beside * (2.0 * r / tent_w2)) * sign(facing);
	nrm = normalize(mix(nrm, tent_n, 0.7 * smoothstep(0.0, 0.03, need) * smoothstep(0.0, 0.4, abs(facing))));
}

// Only call this while arm_guard_elbow_l.w > 0.0
void lay_over_arms(inout vec3 pos, inout vec3 nrm, float cloth_weight) {
	_lay_over_arm(pos, nrm, cloth_weight, arm_guard_shoulder_l, arm_guard_elbow_l);
	_lay_over_arm(pos, nrm, cloth_weight, arm_guard_shoulder_r, arm_guard_elbow_r);
}
