shader_type spatial;
// Soft alpha-blended puffs (cold mist, dust, resin steam): one MultiMesh draw call.
// COLOR = tint + alpha; INSTANCE_CUSTOM = (age 0..1, unused, size, seed).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

varying vec2 v_uv;
varying flat vec4 v_cd;
varying flat vec4 v_col;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 wpos = origin + (right * VERTEX.x + up * VERTEX.y) * INSTANCE_CUSTOM.z;
	v_uv = VERTEX.xy + 0.5;
	v_cd = INSTANCE_CUSTOM;
	v_col = COLOR;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos, 1.0);
}

void fragment() {
	vec2 q = v_uv * 2.0 - 1.0;
	float r = length(q);
	float n = vnoise(q * 2.4 + vec2(v_cd.w * 17.0, v_cd.x * 1.5));
	float shape = smoothstep(1.0, 0.25, r + (n - 0.5) * 0.5);
	float fade = (1.0 - v_cd.x) * smoothstep(0.0, 0.12, v_cd.x);
	ALBEDO = v_col.rgb;
	ALPHA = clamp(shape * fade * v_col.a, 0.0, 1.0);
}
