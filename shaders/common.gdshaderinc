// Shared helpers for the material shaders.
//
// Per-instance data contract (MultiMesh, shared by every obstacle material):
//   COLOR           = tint (frost panes)
//   INSTANCE_CUSTOM = (damage 0..1, pulse 0..1, flash 0..1, crack_pack)
// crack_pack encodes up to two impact points in slab-local space, 6 bits per coordinate
// (value 63 = none):  ((ax * 64 + ay) * 64 + bx) * 64 + by   (< 2^24, exact in float32).

float h11(float n) {
	return fract(sin(n * 12.9898 + 4.1414) * 43758.5453);
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Unpacks an impact origin (slab-local -0.5..0.5) from a 6+6 bit pair. Returns false if unused.
bool crack_origin(float cx, float cy, out vec2 o) {
	o = vec2(cx, cy) / 62.0 - 0.5;
	return cx < 62.5 && cy < 62.5;
}

float seg_dist(vec2 p, vec2 a, vec2 dir, float len) {
	float t = clamp(dot(p - a, dir), 0.0, len);
	return length(p - a - dir * t);
}

// Natural progressive fracture from one impact point.
//  p      : position on the slab face, in metres
//  o      : impact point, metres
//  grow   : 0..1 how far the fracture has propagated (longer, wider, more branches)
//  seed   : per-impact random seed
// Returns x = crack coverage (0..1, thin dark fissure), y = glow core (0..1, hot line inside it),
//         z = spall / scar halo around the cracks.
vec3 fracture(vec2 p, vec2 o, float grow, float seed) {
	vec2 q = p - o;
	float r = length(q);
	float th = atan(q.y, q.x);
	float cov = 0.0;
	float core = 0.0;
	float halo = 0.0;
	float reach = 0.25 + 1.75 * grow;
	for (int i = 0; i < 8; i++) {
		float fi = float(i);
		float h1 = h11(fi * 7.31 + seed);
		float h2 = h11(fi * 3.17 + seed * 1.7 + 11.0);
		float h3 = h11(fi * 5.53 + seed * 2.3 + 5.0);
		// Irregular spoke angles: some neighbours bunch up, some leave gaps.
		float a = (fi + (h1 - 0.5) * 1.1) / 8.0 * 6.28318;
		float len = reach * (0.35 + 0.85 * h2);
		if (h3 < 0.2 + 0.25 * (1.0 - grow)) {
			len *= 0.45;   // some spokes die early
		}
		// The path wanders more the further it travels.
		float wig = 0.16 * sin(r * 4.3 + h1 * 25.0) + 0.1 * sin(r * 11.0 + h2 * 33.0);
		float dth = th - (a + wig);
		dth = atan(sin(dth), cos(dth));
		float dperp = r * sin(min(abs(dth), 1.55));
		float front = step(abs(dth), 1.55);
		float w = (0.02 + 0.03 * grow) * (1.0 - smoothstep(0.0, len, r)) + 0.006;
		float tip = 1.0 - smoothstep(len * 0.8, len, r);
		float on = (1.0 - smoothstep(w * 0.45, w, dperp)) * tip * front;
		float oncore = (1.0 - smoothstep(w * 0.1, w * 0.4, dperp)) * tip * front;
		float onhalo = (1.0 - smoothstep(w * 1.5, w * 5.0, dperp)) * tip * front;
		cov = max(cov, on);
		core = max(core, oncore);
		halo = max(halo, onhalo * 0.6);
		// A branch splits off the spoke part-way along and heads off at an angle.
		if (grow > 0.3 && i < 6) {
			float rb = len * (0.3 + 0.35 * h3);
			vec2 dir = vec2(cos(a), sin(a));
			vec2 b0 = dir * rb;
			float sgn = h2 < 0.5 ? 1.0 : -1.0;
			float ba = a + sgn * (0.45 + 0.5 * h1);
			vec2 bd = vec2(cos(ba), sin(ba));
			float bl = len * (0.25 + 0.45 * grow) * (0.5 + h1);
			float bdist = seg_dist(q, b0, bd, bl);
			float bt = clamp(dot(q - b0, bd) / max(bl, 0.001), 0.0, 1.0);
			float bw = (0.012 + 0.014 * grow) * (1.0 - bt) + 0.005;
			cov = max(cov, 1.0 - smoothstep(bw * 0.45, bw, bdist));
			core = max(core, (1.0 - smoothstep(bw * 0.1, bw * 0.4, bdist)) * (1.0 - bt));
			halo = max(halo, (1.0 - smoothstep(bw * 1.5, bw * 4.0, bdist)) * 0.5 * (1.0 - bt));
		}
	}
	// Partial arc cracks (the spider-web rings) only once the slab is badly hurt.
	if (grow > 0.5) {
		float ring_r = 0.35 + 0.3 * h11(seed + 3.0);
		for (int k = 0; k < 2; k++) {
			float rr = ring_r * (1.0 + float(k) * 0.9);
			float seg = floor((th + 3.14159) / 6.28318 * 7.0);
			float keep = step(0.45, h11(seg * 1.9 + float(k) * 4.3 + seed));
			float wob = 0.03 * sin(th * 5.0 + seed + float(k));
			float d = abs(r - rr - wob);
			float aw = 0.012 + 0.012 * grow;
			float on = (1.0 - smoothstep(aw * 0.4, aw, d)) * keep * smoothstep(0.5, 0.9, grow);
			cov = max(cov, on);
			core = max(core, (1.0 - smoothstep(aw * 0.1, aw * 0.4, d)) * keep * smoothstep(0.5, 0.9, grow));
		}
	}
	// Impact crater at the origin.
	float crater = 1.0 - smoothstep(0.03, 0.07 + 0.05 * grow, r);
	cov = max(cov, crater);
	halo = max(halo, 1.0 - smoothstep(0.05, 0.18 + 0.08 * grow, r));
	return vec3(cov, max(core, crater * 0.5), halo);
}

// Two-impact fracture driven by the packed per-instance data. dmg = 0..1 (1 hit away from breaking).
vec3 fracture_packed(vec2 p, vec2 size, float dmg, float pack) {
	float v = floor(pack + 0.5);
	float ax = floor(v / 262144.0);
	v -= ax * 262144.0;
	float ay = floor(v / 4096.0);
	v -= ay * 4096.0;
	float bx = floor(v / 64.0);
	float by = v - bx * 64.0;
	vec3 res = vec3(0.0);
	vec2 oa;
	vec2 ob;
	if (crack_origin(ax, ay, oa)) {
		res = fracture(p, oa * size, clamp(dmg, 0.0, 1.0), 1.7 + ax * 0.173 + ay * 0.291);
	}
	if (crack_origin(bx, by, ob)) {
		vec3 r2 = fracture(p, ob * size, clamp(dmg - 0.3, 0.0, 1.0), 6.1 + bx * 0.211 + by * 0.137);
		res = max(res, r2);
	}
	return res;
}

// Voronoi cells: x = distance to the nearest feature point, y = to the second nearest, z = cell id (0..1).
vec3 voronoi(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = vec2(h21(n + g), h21(n + g + vec2(17.0, 3.0)));
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = h21(n + g + 7.0);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(sqrt(d1), sqrt(d2), id);
}

// Distance in metres from the border of a slab face (front/back faces only; sides count as border).
float border_dist(vec3 v_obj, vec3 v_scale) {
	float front = step(0.499, abs(v_obj.z));
	float e = min((0.5 - abs(v_obj.x)) * v_scale.x, (0.5 - abs(v_obj.y)) * v_scale.y);
	return mix(0.0, e, front);
}
