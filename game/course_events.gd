extends RefCounted

enum Kind { LIGHT, TURN_LEFT, TURN_RIGHT, DRIFT, NONE, BLOCKER, REMATCH, ORB, SPLIT, FINALE }
const ANCHOR_FRACTION := 0.58
const BLOCKER_ANCHOR_FRACTION := 0.30
const REMATCH_ANCHOR_FRACTION := 0.28


class Encounter:
	var kind: Kind
	var leg: int
	var distance: float
	var drift_rolled := false

	func _init(type: Kind, leg_index: int, anchor: float) -> void:
		kind = type
		leg = leg_index
		distance = anchor

	func is_signal() -> bool:
		return kind in [Kind.LIGHT, Kind.REMATCH, Kind.FINALE]


var encounters: Array[Encounter] = []
var _rng := RandomNumberGenerator.new()


func build(stop_distances: PackedFloat32Array, seed_value: int, sequence: Array[Kind] = [], finish_distance: float = 0.0) -> void:
	_rng.seed = seed_value
	encounters.clear()
	var from := 0.0
	for index in stop_distances.size():
		var to := stop_distances[index]
		var kind := sequence[index] if index < sequence.size() else Kind.NONE
		var fraction := ANCHOR_FRACTION
		match kind:
			Kind.BLOCKER:
				fraction = BLOCKER_ANCHOR_FRACTION
			Kind.REMATCH:
				fraction = REMATCH_ANCHOR_FRACTION
		encounters.append(Encounter.new(kind, index, lerpf(from, to, fraction)))
		from = to
	if finish_distance > from and sequence.size() > stop_distances.size() and sequence[stop_distances.size()] == Kind.FINALE:
		encounters.append(Encounter.new(Kind.FINALE, stop_distances.size(), from + 118.0))


func for_leg(index: int) -> Encounter:
	if index < 0 or index >= encounters.size():
		return null
	return encounters[index]


func try_schedule_drift(index: int, chance: float) -> bool:
	var encounter := for_leg(index)
	if encounter == null or encounter.drift_rolled or encounter.kind not in [Kind.LIGHT, Kind.TURN_LEFT, Kind.TURN_RIGHT]:
		return false
	encounter.drift_rolled = true
	if chance <= 0.0 or (chance < 1.0 and _rng.randf() >= chance):
		return false
	encounter.kind = Kind.DRIFT
	return true
