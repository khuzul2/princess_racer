shader_type sky;

// 360-Degree Hand-Painted Anime Royal Castle, Windmills, Chalk River Cliffs & Ghibli Cumulus Vista Dome
// Unified with StylizedGaussianCloudField3D: shares live sky_zenith/mid/horizon & cloud_lit/cloud_shadow across Daylight, Amber Sunset, Golden, Rose, Moonlit & Twilight!

#include "res://shaders/painted_sky.gdshaderinc"

void sky() {
	// The look of a painted film: by day the visible sky shows the painting as it is. The light that the sky gives
	// to the world comes from the cubemap pass and stays as it was.
	COLOR = sky_light(normalize(EYEDIR), painted_sky && !AT_CUBEMAP_PASS && !is_twilight_sky, -1.0);
}
