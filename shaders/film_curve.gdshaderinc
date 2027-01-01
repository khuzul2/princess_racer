// light_for_picture() runs the film curve of the Proving Grounds backwards (AgX, exposure 0.98, contrast 1.05,
// saturation 1.07), so that a colour arrives on the screen as it was chosen. Whoever changes that curve has to fit
// these numbers again.

vec3 light_for_picture(vec3 c) {
	const mat3 A = mat3(vec3(0.57727, 0.11626, 0.11253), vec3(0.33840, 0.81938, 0.17645), vec3(0.08433, 0.06436, 0.71102));
	const mat3 B = mat3(vec3(1.94778, -0.27336, -0.18299), vec3(-0.85420, 1.46232, -0.23255), vec3(-0.09358, -0.18896, 1.41553));
	vec3 t = pow(max(A * clamp(c, vec3(0.0), vec3(0.97)), vec3(0.00001)), vec3(0.4166667));
	vec3 e = ((((63.38300 * t - 168.35453) * t + 183.17611) * t - 102.77782) * t + 36.82013) * t - 9.49948;
	return max(B * exp2(clamp(e, vec3(-14.0), vec3(6.0))), vec3(0.0));
}
