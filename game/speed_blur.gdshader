shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 ray = SCREEN_UV - vec2(0.5, 0.47);
	float periphery = smoothstep(0.13, 0.53, length(ray * vec2(1.0, 0.82)));
	vec3 sharp = textureLod(scene_color, SCREEN_UV, 0.0).rgb;
	vec3 streak = vec3(0.0);
	float total_weight = 0.0;
	for (int sample_index = 0; sample_index < 11; sample_index++) {
		float sample_offset = float(sample_index) * 0.2 - 1.0;
		float weight = 1.0 - 0.55 * abs(sample_offset);
		vec2 uv = SCREEN_UV - ray * sample_offset * (0.25 * strength * periphery);
		streak += textureLod(scene_color, uv, 0.0).rgb * weight;
		total_weight += weight;
	}
	COLOR = vec4(mix(sharp, streak / total_weight, periphery * smoothstep(0.0, 0.55, strength)), 1.0);
}
