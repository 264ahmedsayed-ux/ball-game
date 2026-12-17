shader_type spatial;
// A far-below sea of luminous cloud: gives the lane height and depth. One big quad, two noise
// octaves, alpha blended, fades to nothing with distance. Follows the camera (see EnvironmentArt).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

uniform vec4 cloud_color : source_color = vec4(0.2, 0.1, 0.35, 1.0);
uniform vec4 glow_color : source_color = vec4(0.8, 0.5, 0.35, 1.0);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz * 0.045 + vec2(TIME * 0.01, 0.0);
	float n = vnoise(p) * 0.65 + vnoise(p * 2.3 + 7.0) * 0.35;
	float d = length(v_world.xz - CAMERA_POSITION_WORLD.xz);
	float fade = 1.0 - smoothstep(40.0, 150.0, d);
	float lit = smoothstep(0.35, 0.8, n);
	ALBEDO = mix(cloud_color.rgb, glow_color.rgb, lit * 0.6);
	ALPHA = clamp(smoothstep(0.25, 0.75, n) * 0.75, 0.0, 1.0) * fade;
}
