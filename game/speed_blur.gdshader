shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_nearest;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float pixel_height = 480.0;
uniform float color_steps = 11.0;
uniform float posterization : hint_range(0.0, 1.0) = 0.9;
uniform float dithering : hint_range(0.0, 1.0) = 0.3;
uniform vec4 mirror_regions[3];

float bayer_cell(vec2 pixel) {
	vec2 parity = mod(pixel, 2.0);
	return 2.0 * mod(parity.x + parity.y, 2.0) + parity.y;
}

void fragment() {
	float height = pixel_height > 0.0 ? pixel_height : 1.0 / SCREEN_PIXEL_SIZE.y;
	vec2 grid = vec2(round(height * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x), height);
	vec2 pixel = floor(SCREEN_UV * grid);
	bool mirror = false;
	for (int i = 0; i < 3; i++) {
		vec4 region = mirror_regions[i];
		mirror = mirror || (all(greaterThanEqual(SCREEN_UV, region.xy)) && all(lessThanEqual(SCREEN_UV, region.zw)));
	}
	vec2 uv = pixel_height > 0.0 && !mirror ? (pixel + 0.5) / grid : SCREEN_UV;
	vec3 color = textureLod(scene_color, uv, 0.0).rgb;

	vec2 ray = uv - vec2(0.5, 0.47);
	float periphery = smoothstep(0.16, 0.57, length(ray * vec2(1.0, 0.83)));
	if (!mirror && strength > 0.008 && periphery > 0.0) {
		vec2 stride = ray * (0.022 * strength * periphery);
		vec3 blur = 4.0 * color;
		for (int i = 1; i <= 3; i++) {
			float offset = float(i);
			blur += (4.0 - offset) * (textureLod(scene_color, uv - stride * offset, 0.0).rgb + textureLod(scene_color, uv + stride * offset, 0.0).rgb);
		}
		color = mix(color, blur / 16.0, periphery * strength * 0.88);
	}

	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	color = mix(color, vec3(luma), 0.16);
	color *= mix(vec3(1.0), vec3(0.89, 0.91, 0.90), smoothstep(0.24, 0.72, length(ray)));
	float dither = (4.0 * bayer_cell(pixel) + bayer_cell(floor(pixel * 0.5)) + 0.5) / 16.0 - 0.5;
	vec3 perceptual = pow(clamp(color, 0.0, 1.0), vec3(0.85));
	vec3 posterized = clamp(floor(perceptual * color_steps + 0.5 + dithering * dither) / color_steps, 0.0, 1.0);
	COLOR = vec4(mix(color, pow(posterized, vec3(1.0 / 0.85)), posterization), 1.0);
}
