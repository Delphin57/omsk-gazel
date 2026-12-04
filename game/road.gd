extends Node3D

const Blocks = preload("res://game/blocks.gd")

const LANE_COUNT := 4
const LANE_WIDTH := 3.35
const RIGHT_LANE := LANE_COUNT - 1
const PARKING_X := 7.30
const CURB_X := 8.56

const SECTION_LENGTH := 48.0
const SECTIONS_BEHIND := 4
const SECTIONS_AHEAD := 7

var _sections: Array[Node3D] = []
var _section_origin := 0.0

var _asphalt := Blocks.material(Color("394852"))
var _ground := Blocks.material(Color("778480"))
var _sidewalk := Blocks.material(Color("a6a29a"))
var _verge := Blocks.material(Color("6d8275"))
var _paint := Blocks.material(Color("e2e1cd"))
var _pole := Blocks.material(Color("354852"))
var _lamp := Blocks.material(Color("ebd29e"))
var _facades: Array[StandardMaterial3D] = [
	Blocks.material(Color("a97766")),
	Blocks.material(Color("c4a283")),
	Blocks.material(Color("739197")),
	Blocks.material(Color("96948c")),
	Blocks.material(Color("877876")),
]


static func lane_center(lane: int) -> float:
	return (float(lane) - (LANE_COUNT - 1) * 0.5) * LANE_WIDTH


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5502
	for index in range(SECTIONS_BEHIND + SECTIONS_AHEAD + 1):
		var section := Node3D.new()
		section.name = "Street%02d" % index
		add_child(section)
		_build_section(section, rng)
		_sections.append(section)
	_apply_scroll()


func follow(progress: float) -> void:
	while progress >= _section_origin + SECTION_LENGTH:
		_section_origin += SECTION_LENGTH
		var recycled: Node3D = _sections.pop_front()
		_sections.push_back(recycled)
		recycled.position.z = (SECTIONS_BEHIND - (_sections.size() - 1)) * SECTION_LENGTH - _section_origin


func _apply_scroll() -> void:
	for index in _sections.size():
		_sections[index].position.z = (SECTIONS_BEHIND - index) * SECTION_LENGTH


func _build_section(section: Node3D, rng: RandomNumberGenerator) -> void:
	Blocks.box(section, "Ground", Vector3(150, 0.22, SECTION_LENGTH), Vector3(0, -0.25, 0), _ground)
	Blocks.box(section, "Asphalt", Vector3(15.7, 0.16, SECTION_LENGTH), Vector3(0.54, -0.08, 0), _asphalt)
	for side: int in [-1, 1]:
		var curb_start := CURB_X if side == 1 else 7.31
		Blocks.box(section, "Pavement", Vector3(4.5, 0.16, SECTION_LENGTH), Vector3((curb_start + 2.07) * side, 0.02, 0), _sidewalk)
		Blocks.box(section, "Verge", Vector3(2.1, 0.17, SECTION_LENGTH), Vector3(14.55 * side, 0.01, 0), _verge)
		Blocks.box(section, "EdgeLine", Vector3(0.10, 0.012, SECTION_LENGTH), Vector3(side * LANE_WIDTH * 2.03, 0.009, 0), _paint)
		Blocks.box(section, "LampPost", Vector3(0.13, 5.2, 0.13), Vector3((curb_start + 0.42) * side, 2.70, 14.8), _pole)
		Blocks.box(section, "LampHead", Vector3(0.75, 0.13, 0.28), Vector3((curb_start + 0.13) * side, 5.29, 14.8), _lamp)
		_build_facades(section, side, rng)
	for separator in range(1, LANE_COUNT):
		var x := (separator - LANE_COUNT * 0.5) * LANE_WIDTH
		for mark in range(4):
			var z := -18.0 + mark * 12.0
			Blocks.box(section, "LaneMark", Vector3(0.13, 0.012, 4.7), Vector3(x, 0.009, z), _paint)


func _build_facades(section: Node3D, side: int, rng: RandomNumberGenerator) -> void:
	for frontage in range(3):
		var height := rng.randf_range(3.2, 13.5)
		var facade := _facades[rng.randi_range(0, _facades.size() - 1)]
		var x := side * rng.randf_range(19.0, 23.0)
		var z := -15.0 + frontage * 15.0 + rng.randf_range(-1.6, 1.6)
		var size := Vector3(rng.randf_range(7.0, 12.0), height, rng.randf_range(8.5, 12.5))
		Blocks.box(section, "Building", size, Vector3(x, height * 0.5 - 0.13, z), facade)
	var skyline_height := rng.randf_range(13.0, 25.0)
	Blocks.box(section, "Skyline", Vector3(15, skyline_height, 24), Vector3(side * 39, skyline_height * 0.5 - 0.13, 3.6), _facades[rng.randi_range(0, _facades.size() - 1)])
