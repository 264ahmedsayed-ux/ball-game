shader_type spatial;
// EXPERIMENT (Step 6.3 refinement): one breaking pane = one mesh = one draw call, motion in the vertex
// shader. Landed pieces stay see-through with bright broken edges and cast soft floor glints.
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
varying flat float v_tone;
varying float v_land;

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

// Lays a landed piece almost flat; each keeps its own slight tilt, so neighbours catch light differently.
void settle(inout vec3 off, inout vec3 n, float k, float seed) {
	vec3 flat_off = vec3(off.x, off.z * 0.5, off.y);
	vec3 ax = normalize(vec3(h11(seed + 1.3) - 0.5, 0.0, h11(seed + 2.9) - 0.5) + vec3(0.001, 0.0, 0.0));
	float tilt = (h11(seed + 5.1) - 0.5) * 0.55;
	off = mix(off, rot(flat_off, ax, tilt), k);
	n = normalize(mix(n, rot(vec3(0.0, 1.0, 0.0), ax, tilt), k));
}

void vertex() {
	float release = CUSTOM0.z;
	float split = CUSTOM0.w;
	float kind = CUSTOM2.z;
	float seed = CUSTOM2.w;
	bool glint = kind > 2.5;
	float base = glint ? kind - 3.0 : kind;
	vec3 parent_c = vec3(CUSTOM0.xy, 0.0);
	vec3 child_c = vec3(CUSTOM2.xy, 0.0);
	v_rest = VERTEX;
	v_edge = UV.x;
	v_kind = kind;
	v_released = age - release;
	vec3 n = NORMAL;
	float t = max(age - release, 0.0);
	vec3 pos;
	vec3 centre;
	vec3 off;
	float landed;
	float piece_seed = seed;
	bool hidden = false;
	if (base > 0.5 && base < 1.5) {
		// secondary fragment: continues from its parent's state at the split time
		hidden = age < split;
		float ts = split - release;
		vec3 ax = axis_of(seed);
		float ang = CUSTOM1.w * ts;
		float parent_landed;
		vec3 pc = flight(parent_c, CUSTOM1.xyz, ts, parent_landed);
		vec3 start = pc + rot(child_c - parent_c, ax, ang);
		vec3 vel = CUSTOM1.xyz - vec3(0.0, gravity * ts, 0.0) + CUSTOM3.xyz;
		float tc = max(age - split, 0.0);
		centre = flight(start, vel, tc, landed);
		off = rot(VERTEX - child_c, ax, ang);
		piece_seed = seed + child_c.x * 3.7 + child_c.y * 9.1;
		vec3 ax2 = axis_of(piece_seed);
		float spin = CUSTOM1.w * 1.6 * (tc - landed);
		off = rot(off, ax2, spin);
		n = rot(rot(n, ax, ang), ax2, spin);
	} else {
		hidden = (base < 0.5 && age >= split) || (base > 1.5 && age < release);
		vec3 ax = axis_of(seed);
		centre = flight(parent_c, CUSTOM1.xyz, t, landed);
		float ang = CUSTOM1.w * (t - landed);
		off = rot(VERTEX - parent_c, ax, ang);
		n = rot(n, ax, ang);
	}
	v_tone = h11(piece_seed + 7.7);
	if (glint) {
		hidden = hidden || landed <= 0.0;
		v_land = smoothstep(0.0, 0.25, landed);
		vec2 corner = VERTEX.xy - (base > 0.5 ? child_c.xy : parent_c.xy);
		pos = vec3(centre.x, floor_local + 0.012, centre.z) + vec3(corner.x, 0.0, corner.y);
		n = vec3(0.0, 1.0, 0.0);
	} else {
		v_land = smoothstep(0.0, 0.18, landed);
		settle(off, n, v_land, piece_seed);
		pos = centre + off;
	}
	VERTEX = hidden ? vec3(0.0) : pos;
	NORMAL = n;
}

void fragment() {
	float fade = 1.0 - smoothstep(life * 0.6, life, age);
	if (v_kind > 2.5) {
		float soft = max(0.0, 1.0 - dot(UV, UV));
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		EMISSION = mix(tint, vec3(1.0, 0.72, 0.45), 0.25 + 0.3 * v_tone) * 0.85;
		ALPHA = soft * soft * (0.26 + 0.26 * v_tone) * v_land * fade;
	} else {
		vec2 p = v_rest.xy;
		vec2 q = abs(p) / pane_size;
		float e = min((0.5 - q.x) * pane_size.x, (0.5 - q.y) * pane_size.y);
		float ragged = vnoise(p * 3.2) * 0.5 + vnoise(p * 9.0) * 0.25;
		float frost = clamp(1.0 - smoothstep(0.0, 0.2 + ragged * 0.34, e) + ragged * 0.12, 0.0, 1.0);
		vec3 vor = voronoi(p * 2.3 + vec2(2.0, 5.0));
		float seam = 1.0 - smoothstep(0.0, 0.05, vor.y - vor.x);
		float rim = 1.0 - smoothstep(0.015, 0.07, e);
		float free = smoothstep(0.0, 0.1, v_released);
		float land = v_land;
		float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 3.0) * (1.0 - 0.85 * land);
		float wall = step(0.5, UV.y) * free;

		float d = length(p - impact);
		float front = age / 0.07 * length(pane_size);
		float crack = (1.0 - smoothstep(0.006, 0.022, v_edge)) * step(d, front) * step(v_kind, 0.5) * (1.0 - free);
		float edge = (1.0 - smoothstep(0.004, 0.018, v_edge)) * free;
		float burst = (1.0 - smoothstep(0.05, 0.55, d)) * (1.0 - smoothstep(0.0, 0.14, age));
		float twinkle = pow(max(0.0, sin(age * (9.0 + vor.z * 14.0) + vor.z * 40.0 + v_tone * 20.0)), 16.0) * free;
		float splinter = step(1.5, v_kind);

		// fallen glass: see-through body, bright broken edges, a tinted mirror of the sky and the rails
		vec3 wr = (INV_VIEW_MATRIX * vec4(reflect(-normalize(VIEW), normalize(NORMAL)), 0.0)).xyz;
		vec3 env = mix(vec3(0.34, 0.24, 0.55), vec3(1.0, 0.62, 0.3), smoothstep(0.25, 0.75, abs(wr.x) + (v_tone - 0.5) * 0.5));
		float glare = smoothstep(0.55, 1.0, vnoise(p * 4.0 + vec2(v_tone * 9.0, 0.0)));

		vec3 ice = mix(tint, vec3(1.0), 0.45);
		float air_alpha = 0.42 + frost * 0.4 + seam * 0.22 + rim * 0.4 + crack + edge * 0.3 + burst + fres * 0.25 + splinter * 0.3 - free * 0.18;
		float land_alpha = 0.2 + v_tone * 0.14 + frost * 0.08 + edge * 0.5 + wall * 0.18 + splinter * 0.2;
		ALBEDO = mix(mix(tint * 0.35, vec3(0.6, 0.78, 0.92), frost * (1.0 - free * 0.55)), tint * 0.12, land);
		ALPHA = clamp(mix(air_alpha, land_alpha, land), 0.0, 0.97) * fade;
		ROUGHNESS = mix(mix(0.04, 0.55, frost), 0.22, land);
		SPECULAR = mix(0.8, 0.12, land);
		vec3 air_light = ice * (0.38 + 0.2 * frost) * (1.0 - free * 0.85) + vec3(0.7, 0.95, 1.0) * (rim * 0.5 * (1.0 - free) + fres * 0.5
			+ seam * 0.18 + edge * 0.45 + wall * 0.1 + twinkle * 1.1 + splinter * 0.15);
		vec3 land_light = env * (0.05 + 0.24 * v_tone * v_tone + glare * 0.24) + tint * 0.03
			+ vec3(0.62, 0.9, 1.0) * (edge * 0.32 + wall * 0.07 + twinkle * 0.7 + splinter * 0.05);
		EMISSION = mix(air_light, land_light, land) + vec3(crack * 2.2 + burst * 2.6);
	}
}
