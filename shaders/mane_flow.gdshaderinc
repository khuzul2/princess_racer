// How the wind carries a mane that hangs in one piece, like the lion's: its loose ends lie back along neck and breast, and waves
// run through it from the roots to the tips. The movement depends on the place alone, so that locks that touch stay together.
// Shared by the toon material and its ink line. Mounts whose `mane_flow` is 0 keep the hair movement of those two.
// `MountFurPhysicsModifier3D` sets the other values every frame.
uniform float mane_flow : hint_range(0.0, 0.12, 0.001) = 0.0; // metres that the wind of a gallop carries the loosest tips
uniform vec4 mane_wind = vec4(0.0); // wind on the mane in metres per second, from the mount's own view, and how far a stride or a jump throws it up
uniform float mane_time = 0.0;
uniform vec3 mane_head = vec3(0.0, 1.25, -0.77); // the mane surrounds the line from the middle of the head to the middle of the chest
uniform vec3 mane_chest = vec3(0.0, 0.85, -0.44);

// p: place on the mane from the mount's own view, loose: 0 at the roots to 1 at the tips
vec3 mane_flow_offset(vec3 p, float loose) {
	vec3 line = mane_chest - mane_head;
	vec3 away = normalize(p - mane_head - line * clamp(dot(p - mane_head, line) / dot(line, line), 0.0, 1.0) + vec3(0.0, 0.0001, 0.0));
	float speed = length(mane_wind.xyz);
	vec3 back = mane_wind.xyz / max(speed, 0.01);
	back -= away * min(dot(back, away), 0.0); // wind from the front presses the breast fur flat and runs along it
	float run = 8.2 * (1.3 * p.z - 0.85 * p.y);
	float beat = run + 3.8 * p.x - 12.6 * mane_time, sway = 0.6 * run - 4.6 * p.x - 9.7 * mane_time;
	vec3 wave = away * (0.30 + 0.30 * sin(beat)) + back * (0.35 * sin(sway)) + cross(away, back) * (0.30 * cos(sway));
	float lift = mane_wind.w;
	vec3 thrown = lift > 0.0 ? away * (0.028 * lift * lift) + vec3(0.0, 0.026 * lift, 0.0) : vec3(0.0, 0.022 * lift, 0.0);
	return ((back + wave) * (mane_flow * min(speed / 15.0, 1.3)) + thrown * (1.6 - 0.6 * loose)) * loose; // a throw also moves the thick of the mane
}
