shader_type spatial;
// Physics obstacles and the hyperloop hardware: machined metal or crystal with glowing parts.
// Vertex colour: r = glow mask, g = accent metal, b = turns around Y by itself.
// INSTANCE_CUSTOM = (damage 0..1, pulse 0..1, flash 0..1, crack_pack).
render_mode cull_disabled;

uniform vec4 base_color : source_color = vec4(0.1, 0.1, 0.12, 1.0);
uniform vec4 accent_color : source_color = vec4(0.5, 0.5, 0.55, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.5, 0.1, 1.0);
uniform vec4 sky_color : source_color = vec4(0.55, 0.45, 0.95, 1.0);   // fake reflection from above
uniform vec4 rim_color : source_color = vec4(0.5, 0.6, 1.0, 1.0);
uniform float glow_energy = 1.6;
uniform float sheen = 0.5;       // strength of the fake reflection
uniform float rim = 0.5;
uniform float spin_speed = 1.6;

varying flat vec4 v_cd;
varying vec4 v_mask;
varying vec3 v_obj;

void vertex() {
	v_cd = INSTANCE_CUSTOM;
	v_mask = COLOR;
	if (COLOR.b > 0.5) {
		float a = TIME * spin_speed;
		float c = cos(a);
		float s = sin(a);
		VERTEX.xz = vec2(c * VERTEX.x - s * VERTEX.z, s * VERTEX.x + c * VERTEX.z);
		NORMAL.xz = vec2(c * NORMAL.x - s * NORMAL.z, s * NORMAL.x + c * NORMAL.z);
	}
	v_obj = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 v = normalize(VIEW);
	if (dot(n, v) < 0.0) {
		n = -n;   // meshes do not guarantee their winding
	}
	NORMAL = n;
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float glow = v_mask.r;
	vec3 metal = mix(base_color.rgb, accent_color.rgb, v_mask.g);

	vec3 refl = reflect(-v, n);
	float env = smoothstep(-0.3, 0.9, refl.y);
	float band = smoothstep(0.75, 0.95, 0.5 + 0.5 * sin(refl.y * 9.0 + refl.x * 5.0));
	vec3 emis = metal * 0.12 + mix(metal, sky_color.rgb, 0.5) * (env * 0.55 + band * 0.45) * sheen;
	emis += rim_color.rgb * pow(1.0 - ndv, 3.0) * rim;

	// damage: hot veins that widen with every hit
	float vein = 0.0;
	if (v_cd.x > 0.01) {
		vec3 q = v_obj * 13.0;
		float w = abs(sin(q.x * 2.0 + sin(q.y * 3.0 + q.z * 1.7) * 1.6) + sin(q.y * 2.4 + sin(q.x * 2.2 + q.z) * 1.4));
		float thr = 0.04 + v_cd.x * 0.16;
		vein = (1.0 - smoothstep(thr * 0.5, thr, w)) * (1.0 - glow);
	}
	emis = mix(emis, glow_color.rgb * 2.2, vein);
	emis = mix(emis, mix(glow_color.rgb, vec3(1.0), ndv * 0.35) * glow_energy * (0.75 + 0.5 * v_cd.y), glow);

	ALBEDO = metal * (1.0 - glow);
	METALLIC = 0.6;
	ROUGHNESS = 0.3;
	EMISSION = emis + vec3(v_cd.z * 0.9);
}
