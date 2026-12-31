class_name MeleeBlow
extends RefCounted

## A melee blow in the moment in which it lands, as PrincessCombatController reports it to ChargedMoves3D.

## Empty if it hit nothing
var targets: Array[Node3D] = []
## Push for each target
var pushes: Array[Vector3] = []
var contact_ws: Vector3 = Vector3.ZERO
var charge_tier: int = 0
var clip_name: StringName = &""
var is_secondary: bool = false
var is_heavy: bool = false
var damage: float = 0.0
var speed_mps: float = 0.0
