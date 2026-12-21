shader_type spatial;
// EXPERIMENT (Step 6.3): one breaking frost pane = one mesh = one draw call. All motion is analytic
// in the vertex shader (no physics bodies, no per-piece CPU). Surface look follows shaders/frost.gdshader
// so the intact first frame matches the game's pane.
render_mode cull_disabled;
#include "res://shaders/common.gdshaderinc"

uniform float age = 0.0;
uniform float life = 1.9;
uniform float floor_local = -3.0;
uniform float gravity = 8.8;
uniform float restitution = 0.28;
uniform vec2 impact = vec2(0.0);
uniform vec2 pane_size = vec2(1.9);
uniform vec3 tint : source_color = vec3(0.45, 0.85, 1.0);

varying vec3 v_rest;
varying float v_edge;
varying flat float v_kind;
varying flat float v_released;

vec3 rot(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

vec3 axis_of(float seed) {
	return normalize(vec3(h11(seed + 0.11) * 2.0 - 1.0, h11(seed + 0.37) * 2.0 - 1.0, h11(seed + 0.71) * 1.2 - 0.6) + vec3(0.001));
}

// Pivot position t seconds after release: ballistic, one damped bounce, then a short slide.
vec3 flight(vec3 p, vec3 v, float t, out float landed) {
	float fy = floor_local + 0.03;
	float tf = (v.y + sqrt(v.y * v.y + 2.0 * gravity * max(p.y - fy, 0.0))) / gravity;
	landed = max(t - tf, 0.0);
	if (t <= tf) {
		return p + v * t - vec3(0.0, 0.5 * gravity * t * t, 0.0);
	}
	float t2 = t - tf;
	float vy2 = abs(v.y - gravity * tf) * restitution;
	vec3 q = p + v * tf;
	q.xz += v.xz * 0.35 * (1.0 - exp(-4.0 * t2)) / 4.0;
	q.y = fy + max(0.0, vy2 * t2 - 0.5 * gravity * t2 * t2);
	return q;
}

void vertex() {
	float release = CUSTOM0.z;
	float split = CUSTOM0.w;
	float kind = CUSTOM2.z;
	float seed = CUSTOM2.w;
	vec3 parent_c = vec3(CUSTOM0.xy, 0.0);
	vec3 child_c = vec3(CUSTOM2.xy, 0.0);
	v_rest = VERTEX;
	v_edge = UV.x;
	v_kind = kind;
	v_released = age - release;
	vec3 n = NORMAL;
	float t = max(age - release, 0.0);
	vec3 pos = VERTEX;
	float landed;
	bool hidden = false;
	if (kind > 0.5 && kind < 1.5) {
		// secondary fragment: continues from its parent's state at the split time
		hidden = age < split;
		float ts = split - release;
		vec3 ax = axis_of(seed);
		float ang = CUSTOM1.w * ts;
		vec3 pc = flight(parent_c, CUSTOM1.xyz, ts, landed);
		vec3 start = pc + rot(child_c - parent_c, ax, ang);
		vec3 vel = CUSTOM1.xyz - vec3(0.0, gravity * ts, 0.0) + CUSTOM3.xyz;
		float tc = max(age - split, 0.0);
		float child_landed;
		vec3 centre = flight(start, vel, tc, child_landed);
		vec3 off = rot(VERTEX - child_c, ax, ang);
		vec3 ax2 = axis_of(seed + child_c.x * 3.7 + child_c.y * 9.1);
		float spin = CUSTOM1.w * 1.6 * (tc - child_landed);
		off = rot(off, ax2, spin);
		n = rot(rot(n, ax, ang), ax2, spin);
		float flat_k = smoothstep(0.0, 0.18, child_landed);
		off = mix(off, vec3(off.x, off.z * 0.3, off.y), flat_k);
		n = normalize(mix(n, vec3(0.0, 1.0, 0.0), flat_k));
		pos = centre + off;
	} else {
		hidden = (kind < 0.5 && age >= split) || (kind > 1.5 && age < release);
		vec3 ax = axis_of(seed);
		vec3 centre = flight(parent_c, CUSTOM1.xyz, t, landed);
		float ang = CUSTOM1.w * (t - landed);
		vec3 off = rot(VERTEX - parent_c, ax, ang);
		n = rot(n, ax, ang);
		float flat_k = smoothstep(0.0, 0.18, landed);
		off = mix(off, vec3(off.x, off.z * 0.3, off.y), flat_k);
		n = normalize(mix(n, vec3(0.0, 1.0, 0.0), flat_k));
		pos = centre + off;
	}
	VERTEX = hidden ? vec3(0.0) : pos;
	NORMAL = n;
}

void fragment() {
	vec2 p = v_rest.xy;
	vec2 q = abs(p) / pane_size;
	float e = min((0.5 - q.x) * pane_size.x, (0.5 - q.y) * pane_size.y);
	float ragged = vnoise(p * 3.2) * 0.5 + vnoise(p * 9.0) * 0.25;
	float frost = clamp(1.0 - smoothstep(0.0, 0.2 + ragged * 0.34, e) + ragged * 0.12, 0.0, 1.0);
	vec3 vor = voronoi(p * 2.3 + vec2(2.0, 5.0));
	float seam = 1.0 - smoothstep(0.0, 0.05, vor.y - vor.x);
	float rim = 1.0 - smoothstep(0.015, 0.07, e);
	float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 3.0);
	float free = smoothstep(0.0, 0.1, v_released);

	// Cracks run outward from the impact while the pane is still whole; then the fresh edges glint.
	float d = length(p - impact);
	float front = age / 0.07 * length(pane_size);
	float crack = (1.0 - smoothstep(0.006, 0.022, v_edge)) * step(d, front) * step(v_kind, 0.5) * (1.0 - free);
	float edge_glint = (1.0 - smoothstep(0.004, 0.016, v_edge)) * free;
	float burst = (1.0 - smoothstep(0.05, 0.55, d)) * (1.0 - smoothstep(0.0, 0.14, age));
	float twinkle = pow(max(0.0, sin(age * (9.0 + vor.z * 14.0) + vor.z * 40.0)), 12.0) * free;
	float splinter = step(1.5, v_kind);

	vec3 ice = mix(tint, vec3(1.0), 0.45);
	ALBEDO = mix(tint * 0.35, vec3(0.6, 0.78, 0.92), frost);
	float alpha = 0.42 + frost * 0.4 + seam * 0.22 + rim * 0.4 + crack + edge_glint * 0.45 + burst + fres * 0.25 + splinter * 0.3;
	float fade = 1.0 - smoothstep(life * 0.6, life, age);
	ALPHA = clamp(alpha, 0.0, 0.97) * fade;
	ROUGHNESS = mix(0.04, 0.55, frost);
	SPECULAR = 0.8;
	EMISSION = ice * (0.38 + 0.2 * frost) * (1.0 - free * 0.5) + vec3(0.7, 0.95, 1.0) * (rim * 0.5 * (1.0 - free) + fres * 0.5 + seam * 0.18
		+ edge_glint * 0.9 + twinkle * 1.1 + splinter * 0.5) + vec3(crack * 2.2 + burst * 2.6);
}
