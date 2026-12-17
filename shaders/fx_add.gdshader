shader_type spatial;
// Additive billboard / streak effects, all in ONE MultiMesh draw call.
// Instance data: transform origin = position, basis column 0 = streak axis (world, tail -> head);
// COLOR = tint + alpha; INSTANCE_CUSTOM = (age 0..1, kind, size, seed).
// kind: 0 soft glow, 1 spark streak, 2 comet trail, 3 shock ring.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

varying vec2 v_uv;
varying flat vec4 v_cd;
varying flat vec4 v_col;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[0].xyz;
	float kind = INSTANCE_CUSTOM.y;
	float size = INSTANCE_CUSTOM.z;
	vec3 wpos;
	if (kind > 0.5 && kind < 2.5) {
		vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - origin);
		vec3 side = cross(axis, to_cam);
		float sl = length(side);
		side = sl > 0.0001 ? side / sl : vec3(0.0, 1.0, 0.0);
		float u = VERTEX.y + 0.5;                  // 0 at the head, 1 at the tail
		wpos = origin - axis * u + side * (VERTEX.x * size);
		v_uv = vec2(VERTEX.x + 0.5, u);
	} else {
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		wpos = origin + (right * VERTEX.x + up * VERTEX.y) * size;
		v_uv = VERTEX.xy + 0.5;
	}
	v_cd = INSTANCE_CUSTOM;
	v_col = COLOR;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos, 1.0);
}

void fragment() {
	float age = v_cd.x;
	float kind = v_cd.y;
	float seed = v_cd.w;
	vec3 col = v_col.rgb;
	float a = 0.0;
	vec2 q = v_uv * 2.0 - 1.0;
	if (kind < 0.5) {
		float r = length(q);
		float core = pow(max(0.0, 1.0 - r), 3.0);
		float halo = pow(max(0.0, 1.0 - r), 1.6) * 0.4;
		a = core + halo;
		col = mix(col, vec3(1.0, 0.95, 0.8), core * 0.55);
	} else if (kind < 1.5) {
		float across = 1.0 - abs(q.x);
		float along = 1.0 - v_uv.y;
		a = pow(across, 3.0) * pow(along, 1.4);
		col = mix(col, vec3(1.0, 0.95, 0.75), along * along);
	} else if (kind < 2.5) {
		float u = v_uv.y;
		float width = max(1.0 - pow(u, 0.75), 0.02);
		float across = abs(q.x) / width;
		float n = vnoise(vec2(u * 7.0 - TIME * 16.0 + seed * 31.0, q.x * 3.0 + seed * 9.0));
		float flick = 0.6 + 0.8 * n;
		float body = 1.0 - smoothstep(0.3, 1.0, across);
		float core = 1.0 - smoothstep(0.0, 0.4, across);
		a = (body * 0.5 + core * 0.9) * pow(1.0 - u, 1.25) * flick;
		vec3 cool = mix(vec3(1.0, 0.5, 0.1), vec3(0.75, 0.1, 0.02), u);
		col = mix(vec3(1.0, 0.93, 0.7), cool, smoothstep(0.0, 0.32, u));
	} else {
		float r = length(q);
		a = smoothstep(0.55, 0.88, r) * (1.0 - smoothstep(0.88, 1.0, r));
	}
	float fade = 1.0 - age * age;
	ALBEDO = col * 2.2;
	ALPHA = clamp(a * fade * v_col.a, 0.0, 1.0);
}
