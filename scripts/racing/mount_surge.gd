class_name MountSurge
extends RefCounted
## What a ground mount plays during a burst of speed (Shift in a race). The rearing and the pounce are made for a mount that stands, on the
## run it would slide over the ground with them: there the hoofed mounts gallop on, and the lion leaps out of his gallop with a roar and
## gallops on from his forepaws. A mount that stands all the same plays its clip to the end; in the race Shift sets it off at once.

enum {NONE, ON_THE_SPOT, LEAP}

const RUN_MPS: float = 3.0 # from this speed on the mount counts as running
## Seconds of the lion's pounce: his hind legs push off, and his forepaws are back on the ground; then the second of his gallop that goes on from there.
const LEAP_FROM: float = 0.72
const LEAP_TO: float = 1.27
const GALLOP_FROM: float = 0.145
const LEAP_RATE: float = 1.2
const LEAP_BLEND: float = 0.12
const FADE: float = 0.25 # the rearing clip gives way this long before its end

var now: int = NONE
var _burst: bool = false


func reset() -> void:
	now = NONE
	_burst = false


## One step of the race. `leaps` is true for the lion, `in_air` while the race itself has the mount off the ground,
## `left` and `at` tell how many seconds of the signature clip are left and how many are over.
func step(burst: bool, speed_mps: float, leaps: bool, in_air: bool, at: float, left: float) -> void:
	var begins: bool = burst and not _burst
	_burst = burst
	if in_air:
		now = NONE
	elif begins or (now == ON_THE_SPOT and burst and speed_mps >= RUN_MPS):
		now = ON_THE_SPOT if speed_mps < RUN_MPS else (LEAP if leaps else NONE)
	elif now == ON_THE_SPOT and (speed_mps >= RUN_MPS or left <= FADE):
		now = NONE
	elif now == LEAP and (at >= LEAP_TO or at < LEAP_FROM - 0.05): # landed, or the clip ran on without the race, in a pause or a hitch
		now = NONE
