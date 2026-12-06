extends Resource

@export_group("Posterization")
@export var posterization := true
@export_range(2, 64, 1) var color_levels := 12
@export_range(0.0, 1.0, 0.05) var posterization_strength := 0.9
@export_range(0.0, 1.0, 0.05) var dithering := 0.3

@export_group("Pixelation")
@export var pixelation := true
@export_range(120, 1080, 1) var pixel_height := 480

@export_group("Field of view")
@export var dynamic_fov := true
@export_range(55.0, 110.0, 1.0) var base_fov := 73.0
@export_range(55.0, 125.0, 1.0) var maximum_fov := 98.0
@export_range(0.0, 1.0, 0.05) var motion_blur := 1.0

@export_group("Vignette")
@export_range(0.0, 0.25, 0.005) var vignette_strength := 0.085

@export_group("Speed lines")
@export var speed_lines := true
@export_range(0.0, 1.0, 0.05) var line_threshold := 0.41
@export_range(0.0, 2.0, 0.05) var line_intensity := 1.0
@export_range(1, 42, 1) var line_count := 42
@export_range(0.2, 3.0, 0.05) var line_speed := 1.0
@export var line_color := Color("eaf4f5")

@export_group("Camera motion")
@export_range(0.0, 3.0, 0.05) var camera_shake := 1.0
@export_range(0.2, 3.0, 0.05) var shake_frequency := 1.0
@export_range(0.0, 3.0, 0.05) var impact_shake := 1.0
@export_range(0.0, 3.0, 0.05) var camera_sway := 1.0
@export_range(0.2, 3.0, 0.05) var sway_frequency := 1.0
@export_range(0.0, 1.0, 0.05) var idle_sway := 0.4
