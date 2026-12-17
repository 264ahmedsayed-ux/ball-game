shader_type spatial;
// Star-Lantern architecture: islands, spires, arches, hoops, pylons, hanging lanterns.
// Unshaded + hand-lit for cheap, stylised depth: warm key light from above-left, cool ambient from
// below, a bright rim that separates every silhouette from the glowing sky, and emissive lanterns
// (vertex colour red = glass). The engine fog supplies the atmospheric perspective.
// Instance data (INSTANCE_CUSTOM): x = seed, y = tone, z = sway / bob amplitude, w = glow multiplier.
render_mode unshaded, cull_disabled;

uniform vec4 body_color : source_color = vec4(0.1, 0.07, 0.17, 1.0);
uniform vec4 lit_color : source_color = vec4(0.45, 0.28, 0.5, 1.0);
uniform vec4 accent : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform vec3 light_dir = vec3(-0.45, 0.8, 0.4);
uniform float hang_top = 0.0;     // > 0: hanging objects anchored at this local y (rope), swaying below it
uniform float rim_power = 2.2;

varying flat vec4 v_cd;

void vertex() {
	v_cd = INSTANCE_CUSTOM;
	float seed = INSTANCE_CUSTOM.x;
	float amp = INSTANCE_CUSTOM.z;
	if (hang_top > 0.0) {
		float k = 1.0 - clamp(VERTEX.y / hang_top, 0.0, 1.0);
		VERTEX.x += sin(TIME * 0.7 + seed * 6.28) * amp * k;
		VERTEX.z += cos(TIME * 0.55 + seed * 4.1) * amp * 0.6 * k;
	} else {
		VERTEX.y += sin(TIME * 0.45 + seed * 6.28) * amp;
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	if (dot(n, v) < 0.0) {
		n = -n;   // double-sided: always shade the side that faces us
	}
	vec3 L = normalize((VIEW_MATRIX * vec4(light_dir, 0.0)).xyz);
	float ndl = max(dot(n, L), 0.0);
	float tone = v_cd.y;
	float glass = COLOR.r;
	float top = COLOR.g;
	float rim = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), rim_power);
	vec3 col = body_color.rgb * tone * (0.5 + 0.5 * ndl);
	col += lit_color.rgb * ndl * (0.35 + 0.65 * top) * tone;
	col += accent.rgb * rim * 0.38;
	float pulse = 0.85 + 0.15 * sin(TIME * 1.3 + v_cd.x * 20.0);
	vec3 lantern = accent.rgb * (1.0 + 0.8 * v_cd.w) * pulse;
	ALBEDO = mix(col, lantern, glass);
}
