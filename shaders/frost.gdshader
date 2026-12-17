shader_type spatial;
// Frost: a pane of ice. Clear in the middle, frosted white toward the borders, with
// crystalline facet lines (Voronoi), twinkling glints and a cold rim. Per-instance colour = tint.
// Transparent, but cheap: one Voronoi lookup, no screen-texture reads (no refraction copy on mobile).
#include "res://shaders/common.gdshaderinc"

uniform float clear_alpha = 0.42;
uniform float frost_alpha = 0.82;

varying vec3 v_obj;
varying vec3 v_scale;
varying flat vec4 v_cd;

void vertex() {
	v_obj = VERTEX;
	v_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_cd = INSTANCE_CUSTOM;
}

void fragment() {
	float flash = v_cd.z;
	vec2 size = v_scale.xy;
	vec2 p = v_obj.xy * size;
	float e = border_dist(v_obj, v_scale);
	vec3 tint = COLOR.rgb;

	// Frost creeps in from the borders along a ragged front.
	float ragged = vnoise(p * 3.2) * 0.5 + vnoise(p * 9.0) * 0.25;
	float frost = 1.0 - smoothstep(0.0, 0.2 + ragged * 0.34, e);
	frost = clamp(frost + ragged * 0.12, 0.0, 1.0);

	// Ice crystal facets and sparkling glints.
	vec3 vor = voronoi(p * 2.3 + vec2(2.0, 5.0));
	float seam = 1.0 - smoothstep(0.0, 0.05, vor.y - vor.x);
	float tw = pow(max(0.0, sin(TIME * (1.5 + vor.z * 3.0) + vor.z * 40.0)), 18.0);
	float glint = (1.0 - smoothstep(0.0, 0.1, vor.x)) * tw;

	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	float rim = 1.0 - smoothstep(0.015, 0.07, e);

	vec3 ice = mix(tint, vec3(1.0), 0.45);
	ALBEDO = mix(tint * 0.35, vec3(0.6, 0.78, 0.92), frost);
	ALPHA = clamp(clear_alpha + frost * (frost_alpha - clear_alpha) + seam * 0.22 + rim * 0.4 + glint * 0.6, 0.0, 0.96);
	ROUGHNESS = mix(0.04, 0.55, frost);
	SPECULAR = 0.8;
	EMISSION = ice * (0.38 + 0.2 * frost) + vec3(0.7, 0.95, 1.0) * (glint * 2.2 + rim * 0.5 + fres * 0.4 + seam * 0.18) + vec3(flash * 0.8);
}
