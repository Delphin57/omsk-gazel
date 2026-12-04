extends RefCounted

enum Kind { LIGHT, TURN_LEFT, TURN_RIGHT, DRIFT }

const DEFAULT_SEQUENCE: Array[Kind] = [
	Kind.LIGHT, Kind.TURN_RIGHT, Kind.LIGHT, Kind.TURN_LEFT, Kind.LIGHT,
]
const ANCHOR_FRACTION := 0.58


class Encounter:
	var kind: Kind
	var leg: int
	var distance: float
	var drift_rolled := false

	func _init(type: Kind, leg_index: int, anchor: float) -> void:
		kind = type
		leg = leg_index
		distance = anchor


var encounters: Array[Encounter] = []
var _rng := RandomNumberGenerator.new()


func build(stop_distances: PackedFloat32Array, seed_value: int) -> void:
	_rng.seed = seed_value
	encounters.clear()
	var from := 0.0
	for index in stop_distances.size():
		var to := stop_distances[index]
		var kind := DEFAULT_SEQUENCE[index % DEFAULT_SEQUENCE.size()]
		encounters.append(Encounter.new(kind, index, lerpf(from, to, ANCHOR_FRACTION)))
		from = to


func for_leg(index: int) -> Encounter:
	if index < 0 or index >= encounters.size():
		return null
	return encounters[index]


func try_schedule_drift(index: int, chance: float) -> bool:
	var encounter := for_leg(index)
	if encounter == null or encounter.drift_rolled or encounter.kind == Kind.DRIFT:
		return false
	encounter.drift_rolled = true
	if chance <= 0.0 or (chance < 1.0 and _rng.randf() >= chance):
		return false
	encounter.kind = Kind.DRIFT
	return true
