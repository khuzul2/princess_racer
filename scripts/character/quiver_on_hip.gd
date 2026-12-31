extends RefCounted

# Where the quiver hangs: from her belt on the right, a little behind her, with the lower end lying on the skirt.
# It takes the place of the baked socket "quiver_hip_r", which only names the bone now.
# All lengths are in the frame of the hips (right +X, up +Y, back +Z) and were measured on the finished pose with every
# skirt, coat and body shape, on foot and in the saddle.

## Counted from straight behind her over her right side: clear of the arm that draws the bow, of capes and of the thigh.
const AROUND_DEG: float = 60.0
## Height of the middle of the tube: the opening then sits at the waist, clear of the elbow that draws the bow.
const HEIGHT_M: float = -0.10
## How far the arrows lean to the back.
const LEAN_BACK_DEG: float = 15.0


static func place(mounted: bool, skirt_radii: Vector4, body: PrincessProfile) -> Transform3D:
	# Trousers and very short skirts let it hang closer to the leg, a ball gown pushes it away
	var wide: float = smoothstep(0.20, 0.27, skirt_radii.z)
	var out_m: float = lerpf(0.233, 0.288, wide) + 0.8 * maxf(0.0, skirt_radii.z - 0.40)
	var slope_deg: float = lerpf(15.0, 25.0, wide)
	if mounted:
		# In the saddle the lower end lies on the thigh
		out_m += 0.03
		slope_deg = 30.0
	if body != null:
		out_m += (
			0.075 * body.fat_mass
			+ 0.018 * body.muscle_mass
			+ 0.015 * maxf(0.0, body.stocky_slender)
			+ 0.012 * body.get_morph("Body_Hip_Width")
			+ 0.019 * body.get_morph("Body_Glute_Volume")
			+ 0.027 * body.get_morph("Body_Thigh_Fullness")
		)
	var outwards: Vector3 = Vector3.BACK.rotated(Vector3.UP, deg_to_rad(AROUND_DEG))
	var along: Vector3 = Vector3.UP.cross(outwards).normalized()
	# The strap is on the -X side of the model and faces her belt, the gem on the +X side faces away from her
	var lying: Basis = Basis(along, deg_to_rad(-slope_deg)) * Basis(outwards, Vector3.UP, -along)
	lying = Basis(lying.x, deg_to_rad(LEAN_BACK_DEG)) * lying
	return Transform3D(lying.orthonormalized(), outwards * out_m + Vector3.UP * HEIGHT_M)
