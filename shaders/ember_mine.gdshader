shader_type spatial;
// Ember Mine: a white-hot energy core caged by dark bands and spikes. Lit, with a crimson rim and a
// pulsing core so it reads as "danger" from far away. The cage slowly rotates (vertex stage).
// Vertex colour r = glow mask. INSTANCE_CUSTOM = (damage, pulse, flash, crack_pack).
render_mode cull_disabled;

uniform vec4 body_color : source_color = vec4(0.07, 0.035, 0.06, 1.0);
uniform vec4 core_hot : source_color = vec4(1.0, 0.92, 0.65, 1.0);
uniform vec4 core_mid : source_color = vec4(1.0, 0.3, 0.06, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.1, 0.12, 1.0);

varying flat vec4 v_cd;
varying float v_glow;
varying vec3 v_obj;

void vertex() {
	v_cd = INSTANCE_CUSTOM;
	v_glow = COLOR.r;
	float a = TIME * 0.9 + v_cd.w * 0.0001;
	float c = cos(a);
	float s = sin(a);
	// the core (glow 1) stays put; the cage turns
	if (COLOR.r < 0.95) {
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
	float ndv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	float pulse = 0.55 + 0.45 * sin(TIME * 5.0 + v_cd.y * 6.0) * 0.5 + 0.45 * v_cd.y;
	float rim = pow(1.0 - ndv, 2.5);
	vec3 col = body_color.rgb;
	vec3 emis = rim_color.rgb * rim * (0.12 + 0.28 * pulse);
	if (v_glow > 0.95) {
		float swirl = 0.5 + 0.5 * sin(v_obj.y * 30.0 + TIME * 6.0) * sin(v_obj.x * 24.0 - TIME * 4.0);
		vec3 core = mix(core_mid.rgb, core_hot.rgb, ndv * 0.8 + swirl * 0.2);
		emis = core * (0.95 + 0.7 * pulse);
		col = vec3(0.0);
	} else if (v_glow > 0.05) {
		emis += mix(core_mid.rgb, rim_color.rgb, 0.4) * v_glow * (1.2 + 1.5 * pulse);   // hot spike tips
	}
	// the bands catch warm light from the core
	emis += core_mid.rgb * 0.07 * (1.0 - v_glow) * (0.5 + 0.5 * pulse) * (1.0 - ndv);
	emis += vec3(v_cd.z * 0.9);
	ALBEDO = col;
	ROUGHNESS = 0.35;
	METALLIC = 0.7;
	EMISSION = v_glow < 0.05 ? emis * 0.3 : emis;
}
