class_name AuroraSetLook
extends RefCounted
## Surface of the set Aurora (platinum, "Starbloom"): its own star embroidery, the band of light in the cloth and white metal.
## Colours still come from the palette of each piece. Glow, colour shift and sparkles can start from the same masks.

## Every piece of the set has this word in its id.
const NAME: String = "starbloom"
## Masks drawn by tools/blender_mcp/bake_starbloom_masks.py, with the channels of the couture atlas.
const MASKS: String = "tex_starbloom_masks_rgba.png"
## The same for stockings and shoes: this one runs around a limb without a seam.
const LIMB_MASKS: String = "tex_starbloom_limbs_rgba.png"

## How dense the sheer cloth of a piece is, where it is not as thin as the drapes of the gown.
const SHEER_OPACITY: Dictionary[int, float] = {
	GarmentData.GarmentSlot.HAT: 0.74, GarmentData.GarmentSlot.GLOVES: 0.74, GarmentData.GarmentSlot.LEGWEAR: 0.90,
	GarmentData.GarmentSlot.OUTER_COAT: 0.66,
}


## Room between the shoulder piece of the cape and its veils, where both are lifted over her arms (shaders/cloth_arm_guard.gdshaderinc).
const OVER_THE_VEILS: float = 0.008


static func covers(gdata: GarmentData) -> bool:
	return String(gdata.id).contains(NAME)


static func masks_of(gdata: GarmentData) -> String:
	return LIMB_MASKS if gdata.slot in [GarmentData.GarmentSlot.LEGWEAR, GarmentData.GarmentSlot.SHOES] else MASKS


## For opaque cloth and its outline
static func keep_layers_apart(mat: ShaderMaterial, gdata: GarmentData) -> void:
	if gdata.slot == GarmentData.GarmentSlot.OUTER_COAT:
		mat.set_shader_parameter("arm_guard_over", OVER_THE_VEILS)
	elif gdata.slot == GarmentData.GarmentSlot.BOTTOM:
		mat.set_shader_parameter("mounted_layer_share", 1.0)


## `own_fabric` = the player did not choose another fabric in the styling panel.
static func apply(mat: ShaderMaterial, gdata: GarmentData, masks: Texture2D, flat_ilm: Texture2D, own_fabric: bool) -> void:
	mat.set_shader_parameter("aurora_band", 1.0)
	mat.set_shader_parameter("white_metal", 1.0)
	if GarmentData.is_jewelry_slot(gdata.slot) or masks == null:
		# The only sheer parts of the jewellery are the lenses, which have a look of their own, and the glow of the halo
		mat.set_shader_parameter("use_couture_atlas", false)
		mat.set_shader_parameter("lens_reflection", 0.4)
		if gdata.slot == GarmentData.GarmentSlot.CROWN:
			mat.set_shader_parameter("base_opacity", 0.55)
			mat.set_shader_parameter("fresnel_opacity_boost", 0.0)
			mat.set_shader_parameter("pearl_sheen_intensity", 0.0)
		return
	mat.set_shader_parameter("use_couture_atlas", true)
	mat.set_shader_parameter("couture_filigree_lace_tex", masks)
	mat.set_shader_parameter("couture_ilm_ao_tex", flat_ilm)
	mat.set_shader_parameter("couture_uv_scale", Vector2.ONE)
	mat.set_shader_parameter("use_couture_normal", false)
	mat.set_shader_parameter("use_couture_baked_ao", false)
	# The masks keep the hue of the light where the couture atlas keeps its ink
	mat.set_shader_parameter("couture_ink_intensity", 0.0)
	# Sheer cloth stays as thin as it was designed, whatever fabric she chooses for the rest
	mat.set_shader_parameter("filigree_intensity", 1.0)
	mat.set_shader_parameter("base_opacity", SHEER_OPACITY.get(gdata.slot, 0.36))
	mat.set_shader_parameter("fresnel_opacity_boost", 0.16)
	mat.set_shader_parameter("pearl_sheen_intensity", 0.45)
	if not own_fabric:
		return
	mat.set_shader_parameter("couture_filigree_intensity", 1.0)
	mat.set_shader_parameter("couture_damask_intensity", 0.70)
	mat.set_shader_parameter("couture_silk_sheen", 0.34)
	mat.set_shader_parameter("couture_glint_intensity", 0.0)
