extends SceneTree

const MASK_DIR: String = "res://assets/characters/princess_base/masks"
const EXPECTED_RES: int = 2048
const EXPECTED_IRIS_RES: int = 1024
const MAX_ASYMMETRY_ERROR: float = 0.015

const MASK_SDF: String = "tex_face_sdf.png"
const MASK_MAKEUP: String = "tex_face_makeup_rgba.png"
const MASK_ZONES: String = "tex_body_zones_mask.png"
const MASK_SKIN: String = "tex_body_skin_mask.png"
const MASK_IRIS: String = "tex_iris_mask_rgba.png"
const MASK_BROWS: String = "tex_brow_styles_rgba.png"
const MASK_LIP_DETAIL: String = "tex_lip_detail_rgba.png"
const ATLAS_FACE_FEATURES: String = "tex_face_features_atlas.png"
const MASK_HAIR_FLOW: String = "tex_hair_strand_flow_rgba.png"
const TEX_CLEAN_SKIN: String = "tex_body_clean_skin.png"
const ATLAS_UNDER_TOPS: String = "tex_under_tops_atlas.png"
const ATLAS_UNDER_BOTTOMS: String = "tex_under_bottoms_atlas.png"

const VALID_ZONE_BYTES: PackedInt32Array = [0, 32, 64, 96, 128, 160, 192, 224]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var is_self_test: bool = false
	var write_imports: bool = false
	var mask_dir: String = MASK_DIR

	for arg: String in args:
		if arg == "--self-test":
			is_self_test = true
		elif arg == "--write-imports":
			write_imports = true
		elif arg.begins_with("--mask-dir="):
			mask_dir = arg.substr(11)

	var ok: bool = false
	if is_self_test:
		ok = _run_self_test()
	else:
		ok = _run_mask_audit(mask_dir, write_imports)

	quit(0 if ok else 1)


func _run_self_test() -> bool:
	print("[headless_uv_mask_audit] Running synthetic 2048x2048 UV mask self-test...")
	var sdf_img: Image = _make_synthetic_sdf(EXPECTED_RES)
	var makeup_img: Image = _make_synthetic_makeup(EXPECTED_RES)
	var zones_img: Image = _make_synthetic_zones(EXPECTED_RES)
	var skin_img: Image = _make_synthetic_skin_mask(EXPECTED_RES)
	var iris_img: Image = _make_synthetic_iris_mask(EXPECTED_IRIS_RES)
	var brows_img: Image = _make_synthetic_brows_mask(EXPECTED_RES)

	var errors: Array[String] = []
	errors.append_array(_audit_sdf_image(sdf_img, EXPECTED_RES))
	errors.append_array(_audit_makeup_image(makeup_img, EXPECTED_RES))
	errors.append_array(_audit_zones_image(zones_img, EXPECTED_RES))
	errors.append_array(_audit_skin_mask_image(skin_img, EXPECTED_RES))
	errors.append_array(_audit_iris_mask_image(iris_img, EXPECTED_IRIS_RES))
	errors.append_array(_audit_brows_mask_image(brows_img, EXPECTED_RES))

	if errors.is_empty():
		print("[headless_uv_mask_audit] SELF-TEST PASS (6 canonical masks: SDF, RGBA makeup, 7-zone IDs, skin mask, RGBA iris, RGBA 4-style brows).")
		return true
	for err: String in errors:
		printerr("[headless_uv_mask_audit] FAIL: %s" % err)
	return false


func _run_mask_audit(mask_dir: String, write_imports: bool) -> bool:
	print("[headless_uv_mask_audit] Auditing canonical UV masks in: %s" % mask_dir)
	var errors: Array[String] = []

	var sdf_res: String = mask_dir.path_join(MASK_SDF)
	var makeup_res: String = mask_dir.path_join(MASK_MAKEUP)
	var zones_res: String = mask_dir.path_join(MASK_ZONES)
	var skin_res: String = mask_dir.path_join(MASK_SKIN)
	var iris_res: String = mask_dir.path_join(MASK_IRIS)
	var brows_res: String = mask_dir.path_join(MASK_BROWS)
	var lip_res: String = mask_dir.path_join(MASK_LIP_DETAIL)
	var face_feat_res: String = mask_dir.path_join(ATLAS_FACE_FEATURES)
	var hair_flow_res: String = mask_dir.path_join(MASK_HAIR_FLOW)
	var clean_skin_res: String = mask_dir.path_join(TEX_CLEAN_SKIN)
	var under_tops_res: String = mask_dir.path_join(ATLAS_UNDER_TOPS)
	var under_bottoms_res: String = mask_dir.path_join(ATLAS_UNDER_BOTTOMS)

	var sdf_img: Image = _load_png(sdf_res, errors)
	var makeup_img: Image = _load_png(makeup_res, errors)
	var zones_img: Image = _load_png(zones_res, errors)
	var skin_img: Image = _load_png(skin_res, errors)
	var iris_img: Image = _load_png(iris_res, errors)
	var brows_img: Image = _load_png(brows_res, errors)
	var lip_img: Image = _load_png(lip_res, errors)
	var face_feat_img: Image = _load_png(face_feat_res, errors)
	var hair_flow_img: Image = _load_png(hair_flow_res, errors)
	var clean_skin_img: Image = _load_png(clean_skin_res, errors)
	var under_tops_img: Image = _load_png(under_tops_res, errors)
	var under_bottoms_img: Image = _load_png(under_bottoms_res, errors)

	if sdf_img != null:
		errors.append_array(_audit_sdf_image(sdf_img, EXPECTED_RES))
		errors.append_array(_check_or_write_linear_import(sdf_res, write_imports, false))
	if makeup_img != null:
		errors.append_array(_audit_makeup_image(makeup_img, EXPECTED_RES))
		errors.append_array(_check_or_write_linear_import(makeup_res, write_imports, false))
	if zones_img != null:
		errors.append_array(_audit_zones_image(zones_img, EXPECTED_RES))
		errors.append_array(_check_or_write_linear_import(zones_res, write_imports, true))
	if skin_img != null:
		errors.append_array(_audit_skin_mask_image(skin_img, EXPECTED_RES))
		errors.append_array(_check_or_write_linear_import(skin_res, write_imports, false))
	if iris_img != null:
		errors.append_array(_audit_iris_mask_image(iris_img, EXPECTED_IRIS_RES))
		errors.append_array(_check_or_write_linear_import(iris_res, write_imports, false))
	if brows_img != null:
		errors.append_array(_audit_brows_mask_image(brows_img, EXPECTED_RES))
		errors.append_array(_check_or_write_linear_import(brows_res, write_imports, false))
	if lip_img != null:
		errors.append_array(_audit_lip_detail_image(lip_img))
		errors.append_array(_check_or_write_linear_import(lip_res, write_imports, false))
	if face_feat_img != null:
		errors.append_array(_audit_face_features_atlas(face_feat_img))
		errors.append_array(_check_or_write_linear_import(face_feat_res, write_imports, false))
	if hair_flow_img != null:
		errors.append_array(_audit_hair_flow_image(hair_flow_img))
		errors.append_array(_check_or_write_linear_import(hair_flow_res, write_imports, false))
	if clean_skin_img != null:
		if clean_skin_img.get_width() != EXPECTED_RES or clean_skin_img.get_height() != EXPECTED_RES:
			errors.append("%s resolution is %dx%d (expected %dx%d)." % [TEX_CLEAN_SKIN, clean_skin_img.get_width(), clean_skin_img.get_height(), EXPECTED_RES, EXPECTED_RES])
	if under_tops_img != null:
		errors.append_array(_audit_undergarment_atlas(under_tops_img, ATLAS_UNDER_TOPS))
		errors.append_array(_check_or_write_linear_import(under_tops_res, write_imports, false))
	if under_bottoms_img != null:
		errors.append_array(_audit_undergarment_atlas(under_bottoms_img, ATLAS_UNDER_BOTTOMS))
		errors.append_array(_check_or_write_linear_import(under_bottoms_res, write_imports, false))

	if errors.is_empty():
		print("[headless_uv_mask_audit] AUDIT PASS: all 12 canonical masks/atlases verified.")
		return true
	for err: String in errors:
		printerr("[headless_uv_mask_audit] FAIL: %s" % err)
	return false


func _load_png(res_path: String, errors: Array[String]) -> Image:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(global_path):
		errors.append("Missing required mask file: %s" % res_path)
		return null
	var img: Image = Image.load_from_file(global_path)
	if img == null or img.is_empty():
		errors.append("Failed to decode PNG image: %s" % res_path)
		return null
	return img


func _audit_sdf_image(img: Image, expected_res: int) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != expected_res or img.get_height() != expected_res:
		errors.append("tex_face_sdf.png resolution is %dx%d (expected %dx%d)." % [
			img.get_width(), img.get_height(), expected_res, expected_res
		])
		return errors

	var w: int = img.get_width()
	var h: int = img.get_height()
	var half_w: int = w / 2
	var step: int = 4 # Deterministic 512x512 subgrid for fast exact audit

	var direct_diff_sum: float = 0.0
	var comp_diff_sum: float = 0.0
	var sample_count: int = 0

	var thresholds: PackedFloat32Array = PackedFloat32Array([0.1, 0.25, 0.4, 0.5, 0.6, 0.75, 0.9])
	var lit_counts: PackedInt32Array = PackedInt32Array()
	lit_counts.resize(thresholds.size())

	for y: int in range(0, h, step):
		for x: int in range(0, half_w, step):
			var left_v: float = img.get_pixel(x, y).r
			var right_v: float = img.get_pixel(w - 1 - x, y).r
			direct_diff_sum += absf(left_v - right_v)
			comp_diff_sum += absf((left_v + right_v) - 1.0)
			sample_count += 1

			for ti: int in range(thresholds.size()):
				var th: float = thresholds[ti]
				if left_v >= th:
					lit_counts[ti] += 1
				if right_v >= th:
					lit_counts[ti] += 1

	var direct_err: float = direct_diff_sum / float(maxi(1, sample_count))
	var comp_err: float = comp_diff_sum / float(maxi(1, sample_count))
	var best_err: float = minf(direct_err, comp_err)

	if best_err > MAX_ASYMMETRY_ERROR:
		errors.append("tex_face_sdf.png bilateral asymmetry error %.4f exceeds limit %.4f (direct=%.4f, comp=%.4f)." % [
			best_err, MAX_ASYMMETRY_ERROR, direct_err, comp_err
		])

	# Monotonic sweep check: lit pixel count must decrease monotonically as threshold increases 0.1 -> 0.9
	var non_monotonic: int = 0
	for ti: int in range(1, lit_counts.size()):
		if lit_counts[ti] > lit_counts[ti - 1]:
			non_monotonic += 1
	if non_monotonic > 0:
		errors.append("tex_face_sdf.png failed monotonic threshold sweep (%d inversions)." % non_monotonic)
	if lit_counts[0] == lit_counts[lit_counts.size() - 1]:
		errors.append("tex_face_sdf.png appears flat/constant (no shadow gradient across thresholds).")

	print("[headless_uv_mask_audit] SDF metrics: best_asym_err=%.5f (limit %.3f), lit@0.1=%d, lit@0.5=%d, lit@0.9=%d" % [
		best_err, MAX_ASYMMETRY_ERROR, lit_counts[0], lit_counts[3], lit_counts[6]
	])
	return errors


func _audit_makeup_image(img: Image, expected_res: int) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != expected_res or img.get_height() != expected_res:
		errors.append("tex_face_makeup_rgba.png resolution is %dx%d (expected %dx%d)." % [
			img.get_width(), img.get_height(), expected_res, expected_res
		])
		return errors

	if img.get_format() != Image.FORMAT_RGBA8 and img.get_format() != Image.FORMAT_RGBAH and img.get_format() != Image.FORMAT_RGBAF:
		errors.append("tex_face_makeup_rgba.png does not have an alpha channel (format=%d)." % img.get_format())

	var r_hits: int = 0
	var g_hits: int = 0
	var b_hits: int = 0
	var freckle_hits: int = 0
	var mole_hits: int = 0

	var step: int = 4
	for y: int in range(0, img.get_height(), step):
		for x: int in range(0, img.get_width(), step):
			var c: Color = img.get_pixel(x, y)
			if c.r > 0.05:
				r_hits += 1
			if c.g > 0.05:
				g_hits += 1
			if c.b > 0.05:
				b_hits += 1
			if c.a >= 0.15 and c.a <= 0.85:
				freckle_hits += 1
			elif c.a >= 0.92:
				mole_hits += 1

	if r_hits == 0:
		errors.append("tex_face_makeup_rgba.png R (blush) channel has 0 active pixels.")
	if g_hits == 0:
		errors.append("tex_face_makeup_rgba.png G (eyeshadow) channel has 0 active pixels.")
	if b_hits == 0:
		errors.append("tex_face_makeup_rgba.png B (lip) channel has 0 active pixels.")
	if freckle_hits == 0:
		errors.append("tex_face_makeup_rgba.png A channel has 0 freckle pixels in [0.15..0.85].")
	if mole_hits == 0:
		errors.append("tex_face_makeup_rgba.png A channel has 0 beauty-mark pixels >= 0.92.")

	print("[headless_uv_mask_audit] Makeup metrics: R=%d, G=%d, B=%d, freckles=%d, moles=%d" % [
		r_hits, g_hits, b_hits, freckle_hits, mole_hits
	])
	return errors


func _audit_zones_image(img: Image, expected_res: int) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != expected_res or img.get_height() != expected_res:
		errors.append("tex_body_zones_mask.png resolution is %dx%d (expected %dx%d)." % [
			img.get_width(), img.get_height(), expected_res, expected_res
		])
		return errors

	# Convert to RGB8/RGBA8 for exact byte-level inspection of every single pixel
	var check_img: Image = img
	if check_img.get_format() != Image.FORMAT_RGBA8 and check_img.get_format() != Image.FORMAT_RGB8 and check_img.get_format() != Image.FORMAT_L8:
		check_img = img.duplicate() as Image
		check_img.convert(Image.FORMAT_RGBA8)

	var raw_bytes: PackedByteArray = check_img.get_data()
	var stride: int = 1
	if check_img.get_format() == Image.FORMAT_RGB8:
		stride = 3
	elif check_img.get_format() == Image.FORMAT_RGBA8:
		stride = 4

	var invalid_pixels: int = 0
	var zone_counts: PackedInt32Array = PackedInt32Array()
	zone_counts.resize(8)

	var total_bytes: int = raw_bytes.size()
	var idx: int = 0
	while idx < total_bytes:
		var r_byte: int = raw_bytes[idx]
		if (r_byte & 31) != 0 or r_byte > 224:
			invalid_pixels += 1
		else:
			var zone_id: int = r_byte >> 5
			zone_counts[zone_id] += 1
		idx += stride

	if invalid_pixels > 0:
		errors.append("tex_body_zones_mask.png contains %d non-quantized intermediate pixels (must be strict ID*32 for ID in 0..7)." % invalid_pixels)

	var missing_zones: Array[String] = []
	for z: int in range(1, 8):
		if zone_counts[z] == 0:
			missing_zones.append(str(z))
	if not missing_zones.is_empty():
		errors.append("tex_body_zones_mask.png is missing body zones: %s." % ", ".join(missing_zones))

	print("[headless_uv_mask_audit] Zones metrics: invalid_pixels=%d, counts=%s" % [invalid_pixels, str(zone_counts)])
	return errors


func _check_or_write_linear_import(res_path: String, write_imports: bool, is_nearest: bool) -> Array[String]:
	var errors: Array[String] = []
	var import_global: String = ProjectSettings.globalize_path(res_path + ".import")
	if not FileAccess.file_exists(import_global):
		if write_imports:
			_write_linear_import_file(res_path, import_global, is_nearest)
		return errors

	var file: FileAccess = FileAccess.open(import_global, FileAccess.READ)
	if file == null:
		return errors
	var content: String = file.get_as_text()
	file.close()

	var needs_lossless: bool = not content.contains("compress/mode=0")
	var has_hdr_comp: bool = not content.contains("compress/hdr_compression=0")
	var has_3d_recomp: bool = not content.contains("detect_3d/compress_to=0")
	var has_alpha_fix: bool = not content.contains("process/fix_alpha_border=false")
	if needs_lossless or has_hdr_comp or has_3d_recomp or has_alpha_fix:
		if write_imports:
			_write_linear_import_file(res_path, import_global, is_nearest)
		else:
			errors.append("%s.import is not configured as lossless linear (expected compress/mode=0, hdr_compression=0, detect_3d/compress_to=0, fix_alpha_border=false)." % res_path)
	return errors


func _audit_skin_mask_image(img: Image, expected_res: int) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != expected_res or img.get_height() != expected_res:
		errors.append("tex_body_skin_mask.png resolution is %dx%d (expected %dx%d)." % [
			img.get_width(), img.get_height(), expected_res, expected_res
		])
		return errors

	var skin_px: int = 0
	var garment_px: int = 0
	var feather_px: int = 0
	var step: int = 4
	for y: int in range(0, img.get_height(), step):
		for x: int in range(0, img.get_width(), step):
			var v: float = img.get_pixel(x, y).r
			if v >= 0.99:
				skin_px += 1
			elif v <= 0.01:
				garment_px += 1
			else:
				feather_px += 1

	if skin_px == 0:
		errors.append("tex_body_skin_mask.png has 0 full-skin pixels (>= 0.99).")
	if garment_px == 0:
		errors.append("tex_body_skin_mask.png has 0 modesty-garment pixels (<= 0.01).")

	print("[headless_uv_mask_audit] SkinMask metrics: skin_px=%d, garment_px=%d, feather_px=%d" % [
		skin_px, garment_px, feather_px
	])
	return errors


func _make_synthetic_skin_mask(res: int) -> Image:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(res * res)
	for y: int in range(res):
		var row_off: int = y * res
		var val: int = 255 if y < (res * 3) / 4 else 0
		for x: int in range(res):
			bytes[row_off + x] = val
	return Image.create_from_data(res, res, false, Image.FORMAT_L8, bytes)


func _audit_iris_mask_image(img: Image, expected_res: int) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != expected_res or img.get_height() != expected_res:
		errors.append("tex_iris_mask_rgba.png resolution is %dx%d (expected %dx%d)." % [
			img.get_width(), img.get_height(), expected_res, expected_res
		])
		return errors

	if img.get_format() != Image.FORMAT_RGBA8 and img.get_format() != Image.FORMAT_RGBAH and img.get_format() != Image.FORMAT_RGBAF:
		errors.append("tex_iris_mask_rgba.png does not have an alpha channel (format=%d)." % img.get_format())

	var r_hits: int = 0
	var g_hits: int = 0
	var b_hits: int = 0
	var a_hits: int = 0
	var step: int = 4
	for y: int in range(0, img.get_height(), step):
		for x: int in range(0, img.get_width(), step):
			var c: Color = img.get_pixel(x, y)
			if c.r > 0.1:
				r_hits += 1
			if c.g > 0.1:
				g_hits += 1
			if c.b > 0.1:
				b_hits += 1
			if c.a > 0.1:
				a_hits += 1

	if r_hits == 0 or g_hits == 0 or b_hits == 0 or a_hits == 0:
		errors.append("tex_iris_mask_rgba.png has empty channel(s): R=%d G=%d B=%d A=%d." % [r_hits, g_hits, b_hits, a_hits])

	print("[headless_uv_mask_audit] IrisMask metrics: R=%d, G=%d, B=%d, A=%d" % [r_hits, g_hits, b_hits, a_hits])
	return errors


func _make_synthetic_iris_mask(res: int) -> Image:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(res * res * 4)
	for y: int in range(res):
		for x: int in range(res):
			var idx: int = (y * res + x) * 4
			bytes[idx] = 180
			bytes[idx + 1] = 200
			bytes[idx + 2] = 160
			bytes[idx + 3] = 220
	return Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, bytes)


func _audit_brows_mask_image(img: Image, expected_res: int) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != expected_res or img.get_height() != expected_res:
		errors.append("tex_brow_styles_rgba.png resolution is %dx%d (expected %dx%d)." % [
			img.get_width(), img.get_height(), expected_res, expected_res
		])
		return errors

	if img.get_format() != Image.FORMAT_RGBA8 and img.get_format() != Image.FORMAT_RGBAH and img.get_format() != Image.FORMAT_RGBAF:
		errors.append("tex_brow_styles_rgba.png does not have an alpha channel (format=%d)." % img.get_format())

	var r_hits: int = 0
	var g_hits: int = 0
	var b_hits: int = 0
	var a_hits: int = 0
	var step: int = 4
	for y: int in range(0, img.get_height(), step):
		for x: int in range(0, img.get_width(), step):
			var c: Color = img.get_pixel(x, y)
			if c.r > 0.15:
				r_hits += 1
			if c.g > 0.15:
				g_hits += 1
			if c.b > 0.15:
				b_hits += 1
			if c.a > 0.15:
				a_hits += 1

	if r_hits == 0 or g_hits == 0 or b_hits == 0 or a_hits == 0:
		errors.append("tex_brow_styles_rgba.png has empty brow style channel(s): R=%d G=%d B=%d A=%d." % [r_hits, g_hits, b_hits, a_hits])

	print("[headless_uv_mask_audit] BrowStyles metrics: Classic(R)=%d, ThickCute(G)=%d, HighArch(B)=%d, Straight(A)=%d" % [
		r_hits, g_hits, b_hits, a_hits
	])
	return errors


func _make_synthetic_brows_mask(res: int) -> Image:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(res * res * 4)
	for y: int in range(200, 260):
		for x: int in range(300, 700):
			var idx: int = (y * res + x) * 4
			bytes[idx] = 220
			bytes[idx + 1] = 230
			bytes[idx + 2] = 210
			bytes[idx + 3] = 240
	return Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, bytes)


func _write_linear_import_file(res_path: String, import_global: String, is_nearest: bool) -> void:
	var content: String = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="%s"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=1.0
compress/hdr_compression=0
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
""" % res_path
	if is_nearest:
		content += "# Nearest-neighbor quantized body zone mask\n"
	var file: FileAccess = FileAccess.open(import_global, FileAccess.WRITE)
	if file != null:
		file.store_string(content)
		file.close()


func _make_synthetic_sdf(res: int) -> Image:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(res * res)
	for y: int in range(res):
		var row_off: int = y * res
		for x: int in range(res):
			# Exact complementary bilateral ramp: left=0..0.5, right=0.5..1.0 so L + R == 1.0
			var v: float = (float(x) + 0.5) / float(res)
			bytes[row_off + x] = clampi(int(roundf(v * 255.0)), 0, 255)
	return Image.create_from_data(res, res, false, Image.FORMAT_L8, bytes)


func _make_synthetic_makeup(res: int) -> Image:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(res * res * 4)
	for y: int in range(res):
		var v: float = float(y) / float(res)
		for x: int in range(res):
			var u: float = float(x) / float(res)
			var idx: int = (y * res + x) * 4
			var r_b: int = 200 if (v > 0.45 and v < 0.65 and absf(u - 0.5) > 0.12 and absf(u - 0.5) < 0.35) else 0
			var g_b: int = 180 if (v > 0.30 and v < 0.40 and absf(u - 0.5) > 0.10 and absf(u - 0.5) < 0.30) else 0
			var b_b: int = 220 if (v > 0.70 and v < 0.80 and absf(u - 0.5) < 0.12) else 0
			var a_b: int = 0
			if v > 0.48 and v < 0.58 and absf(u - 0.5) < 0.25 and ((x + y) % 16 == 0):
				a_b = 140 # Freckle in [0.15..0.85]
			if x >= 600 and x <= 616 and y >= 900 and y <= 916:
				a_b = 248 # Beauty mark >= 0.92
			bytes[idx] = r_b
			bytes[idx + 1] = g_b
			bytes[idx + 2] = b_b
			bytes[idx + 3] = a_b
	return Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, bytes)


func _make_synthetic_zones(res: int) -> Image:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(res * res)
	var band_h: int = res / 8
	for y: int in range(res):
		var zone_id: int = clampi(y / band_h, 0, 7)
		var q_byte: int = zone_id * 32
		var row_off: int = y * res
		for x: int in range(res):
			bytes[row_off + x] = q_byte
	return Image.create_from_data(res, res, false, Image.FORMAT_L8, bytes)


func _audit_lip_detail_image(img: Image) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != 4096 or img.get_height() != 2048:
		errors.append("%s resolution is %dx%d (expected 4096x2048)." % [MASK_LIP_DETAIL, img.get_width(), img.get_height()])
		return errors
	for tile_i: int in range(8):
		var ox: int = (tile_i % 4) * 1024
		var oy: int = (tile_i / 4) * 1024
		var r_hits: int = 0
		var g_hits: int = 0
		var a_hits: int = 0
		for y: int in range(oy, oy + 1024, 8):
			for x: int in range(ox, ox + 1024, 8):
				var c: Color = img.get_pixel(x, y)
				if c.r > 0.15:
					r_hits += 1
				if c.g > 0.50:
					g_hits += 1
				if c.a > 0.50:
					a_hits += 1
		if r_hits < 4:
			errors.append("%s tile %d R (mouth slit) is empty." % [MASK_LIP_DETAIL, tile_i])
		if g_hits < 12:
			errors.append("%s tile %d G (SDF lip cushion) is empty." % [MASK_LIP_DETAIL, tile_i])
		if tile_i == 6 and a_hits < 2:
			errors.append("%s tile 6 A (Yaeba fang fill) is empty." % MASK_LIP_DETAIL)
	return errors


func _audit_face_features_atlas(img: Image) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != 4096 or img.get_height() != 4096:
		errors.append("%s resolution is %dx%d (expected 4096x4096)." % [ATLAS_FACE_FEATURES, img.get_width(), img.get_height()])
		return errors
	for tile_i: int in range(8):
		var ox: int = (tile_i % 4) * 1024
		var oy: int = (tile_i / 4) * 2048
		var r_hits: int = 0
		var b_hits: int = 0
		var a_hits: int = 0
		for y: int in range(oy, oy + 2048, 16):
			for x: int in range(ox, ox + 1024, 16):
				var c: Color = img.get_pixel(x, y)
				if c.r > 0.10:
					r_hits += 1
				if c.b > 0.10:
					b_hits += 1
				if c.a > 0.15:
					a_hits += 1
		if tile_i < 6 and r_hits < 1:
			errors.append("%s tile %d R (nose cel wedge) is empty." % [ATLAS_FACE_FEATURES, tile_i])
		if b_hits < 2:
			errors.append("%s tile %d B (futa-e / eye lash accent) is empty." % [ATLAS_FACE_FEATURES, tile_i])
		if tile_i < 4 and a_hits < 8:
			errors.append("%s tile %d A (blush style) is empty." % [ATLAS_FACE_FEATURES, tile_i])
	return errors


func _audit_hair_flow_image(img: Image) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != 1024 or img.get_height() != 1024:
		errors.append("%s resolution is %dx%d (expected 1024x1024)." % [MASK_HAIR_FLOW, img.get_width(), img.get_height()])
		return errors
	var a_hits: int = 0
	var g_min: float = 1.0
	var g_max: float = 0.0
	for y: int in range(0, 1024, 8):
		for x: int in range(0, 1024, 8):
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.15:
				a_hits += 1
			g_min = minf(g_min, c.g)
			g_max = maxf(g_max, c.g)
	if a_hits < 20:
		errors.append("%s A channel (strand ink lines) appears empty." % MASK_HAIR_FLOW)
	if g_max - g_min < 0.25:
		errors.append("%s G channel (stepped chevron phase) has insufficient variation." % MASK_HAIR_FLOW)
	return errors


func _audit_undergarment_atlas(img: Image, label: String) -> Array[String]:
	var errors: Array[String] = []
	if img.get_width() != 4096 or img.get_height() != 2048:
		errors.append("%s resolution is %dx%d (expected 4096x2048)." % [label, img.get_width(), img.get_height()])
		return errors
	for tile_i: int in range(8):
		var ox: int = (tile_i % 4) * 1024
		var oy: int = (tile_i / 4) * 1024
		var alpha_hits: int = 0
		for y: int in range(oy, oy + 1024, 16):
			for x: int in range(ox, ox + 1024, 16):
				if img.get_pixel(x, y).a > 0.15:
					alpha_hits += 1
		if alpha_hits < 12:
			errors.append("%s tile %d appears empty (alpha_hits=%d)." % [label, tile_i, alpha_hits])
	return errors
