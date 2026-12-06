extends Control

const ResultsLine = preload("res://game/results_line.gd")
const RankReveal = preload("res://game/rank_reveal.gd")
const TextButton = preload("res://game/text_button.gd")
const RESULTS_CUE := preload("res://audio/new/final_final.ogg")
const MENU_SCENE := "res://game/menu.tscn"
const STAGE_SIZE := Vector2(1280, 720)
const START_TIMES := [0.535, 1.51, 2.49, 4.26]
const END_TIMES := [1.51, 2.49, 3.47, 6.740]
const RANK_TIME := 8.17
const RETURN_TIME := 9.40
const COUNTER_TITLES := ["СБИТО МАШИН", "ДОСТАВЛЕНО ЛЮДЕЙ", "ГУДКИ", "ИТОГОВЫЕ ОЧКИ"]
const COUNTER_Y := [198.0, 280.0, 362.0, 463.0]
const RED := Color("ff3030")
const GREEN := Color("33ff33")
const CYAN := Color("00f5ff")
const RULE := Color("373737")
const COUNTER_COLORS := [RED, GREEN, Color.WHITE, Color.YELLOW]

class Counter:
	var row: Control
	var value: ResultsLine

var _stage := Control.new()
var _cue := AudioStreamPlayer.new()
var _rank := RankReveal.new()
var _menu_button := TextButton.new()
var _heading: ResultsLine
var _place: ResultsLine
var _time: ResultsLine
var _rival: ResultsLine
var _counters: Array[Counter] = []
var _lines: Array[ResultsLine] = []
var _targets := PackedInt32Array()
var _position := 0.0
var _use_audio_clock := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_backdrop()
	_stage.name = "ResultsLayout"
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = STAGE_SIZE
	add_child(_stage)
	resized.connect(_fit_stage)
	_fit_stage()

	_heading = _line(_stage, "ИТОГИ ЗАЕЗДА", Rect2(72, 39, 632, 30), 22)
	_place = _line(_stage, "", Rect2(72, 73, 616, 80), 73)
	_time = _line(_stage, "", Rect2(729, 93, 479, 38), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_divider(166.0)
	for index in COUNTER_TITLES.size():
		_build_counter(index)

	_divider(592.0)
	_rival = _line(_stage, "", Rect2(72, 609, 750, 30), 20)
	_line(_stage, "R  НОВЫЙ ЗАЕЗД", Rect2(72, 646, 640, 27), 18, CYAN)
	_rank.name = "Rank"
	_rank.z_index = 2
	_stage.add_child(_rank)
	_build_return_button()
	_cue.name = "ResultsCue"
	_cue.stream = RESULTS_CUE
	add_child(_cue)
	hide()


func begin(first: bool, race_time: String, totals: PackedInt32Array, rank: String) -> void:
	_targets = totals
	_place.tint = Color.YELLOW if first else RED
	_place.set_text("1 МЕСТО" if first else "2 МЕСТО")
	_time.set_text("ВАШЕ ВРЕМЯ " + race_time)
	_rank.set_rank(rank)
	_position = 0.0
	_use_audio_clock = AudioServer.get_driver_name() != "Dummy" and DisplayServer.get_name() != "headless"
	show()
	_present_at(0.0)
	if _use_audio_clock:
		_cue.play()


func update_rival(rival_score: int, race_time: String) -> void:
	_rival.set_text("СОПЕРНИК  %d ОЧК.  /  %s" % [rival_score, race_time])


func _process(delta: float) -> void:
	if not visible:
		return
	if _use_audio_clock and _cue.playing:
		var heard := _cue.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		_position = maxf(_position, heard)
	else:
		_position += delta
	_present_at(_position)


func _present_at(time: float) -> void:
	var header_alpha := smoothstep(0.0, 0.26, time)
	_heading.modulate.a = header_alpha
	_place.modulate.a = header_alpha
	_time.modulate.a = header_alpha
	for index in _counters.size():
		var counter := _counters[index]
		if time < START_TIMES[index]:
			counter.row.hide()
			continue
		var reveal := smoothstep(START_TIMES[index], START_TIMES[index] + 0.18, time)
		var fraction := smoothstep(START_TIMES[index], END_TIMES[index], time)
		counter.row.show()
		counter.row.modulate.a = reveal
		counter.row.position.y = COUNTER_Y[index] + (1.0 - reveal) * 9.0
		counter.value.set_text(str(signi(_targets[index]) * floori(absf(_targets[index]) * fraction)))
	_rank.animate(time - RANK_TIME)
	var button_alpha := smoothstep(RETURN_TIME, RETURN_TIME + 0.48, time)
	var button_disabled := button_alpha < 0.96
	_menu_button.visible = button_alpha > 0.0
	_menu_button.modulate.a = button_alpha
	_menu_button.position.y = 610.0 + (1.0 - button_alpha) * 13.0
	if _menu_button.disabled != button_disabled:
		_menu_button.disabled = button_disabled
		_menu_button.refresh_hover()
	for line in _lines:
		if line.is_visible_in_tree():
			line.animate(time)


func _fit_stage() -> void:
	var fit := minf(size.x / STAGE_SIZE.x, size.y / STAGE_SIZE.y)
	_stage.scale = Vector2.ONE * fit
	_stage.position = (size - STAGE_SIZE * fit) * 0.5


func _build_backdrop() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.color = Color.BLACK
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_counter(index: int) -> void:
	var total := index == COUNTER_TITLES.size() - 1
	var counter := Counter.new()
	counter.row = Control.new()
	counter.row.position = Vector2(72, COUNTER_Y[index])
	counter.row.size = Vector2(591, 98 if total else 70)
	counter.row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(counter.row)
	var height := counter.row.size.y
	_line(counter.row, COUNTER_TITLES[index], Rect2(0, 0, 355, height), 32 if total else 28)
	counter.value = _line(counter.row, "0", Rect2(355, 0, 236, height), 76 if total else 53,
		COUNTER_COLORS[index], HORIZONTAL_ALIGNMENT_RIGHT)
	counter.row.hide()
	_counters.append(counter)


func _build_return_button() -> void:
	_menu_button.name = "ReturnToMenu"
	_menu_button.text = "ВЕРНУТЬСЯ В МЕНЮ"
	_menu_button.position = Vector2(890, 610)
	_menu_button.size = Vector2(318, 61)
	_menu_button.add_theme_font_override("font", ResultsLine.FONT)
	_menu_button.add_theme_font_size_override("font_size", 23)
	_menu_button.pressed.connect(_return_to_menu)
	_stage.add_child(_menu_button)
	_menu_button.hide()


func _return_to_menu() -> void:
	GameSettings.save()
	get_tree().change_scene_to_file(MENU_SCENE)


func _line(parent: Control, value: String, bounds: Rect2, font_size: int,
		color: Color = Color.WHITE, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> ResultsLine:
	var line := ResultsLine.new()
	line.position = bounds.position
	line.size = bounds.size
	line.configure(value, font_size, color, alignment, bounds.position.x * 0.017 + bounds.position.y * 0.041 + _lines.size())
	parent.add_child(line)
	_lines.append(line)
	return line


func _divider(y: float) -> void:
	var rule := ColorRect.new()
	rule.position = Vector2(72.0, y)
	rule.size = Vector2(1136.0, 1.0)
	rule.color = RULE
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(rule)
