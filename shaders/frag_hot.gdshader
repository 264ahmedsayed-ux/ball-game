shader_type spatial;
// Fragment material for hot, glassy pieces (obsidian chunks, resin lumps).
// INSTANCE COLOR.a = heat (1 fresh from the blast .. 0 cooled).
//  * fake environment reflection: the reflected direction picks a sky/horizon/cloud colour of the
//    CURRENT chamber (EnvironmentArt pushes env_* uniforms), plus a lantern glint - cheap, no cubemap
//  * obsidian (facets): cold violet rim + sparkling facet edges, heat only in thin cracks
//  * resin (inner_glow): translucent honey with a warm inner light that fades as it sets
#include "res://shaders/common.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.1, 0.07, 0.18, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform float hot_energy = 2.2;
uniform float core_glow = 0.12;
uniform float rough = 0.4;
uniform float metal = 0.2;
uniform vec4 env_top : source_color = vec4(0.2, 0.12, 0.3, 1.0);
uniform vec4 env_horizon : source_color = vec4(0.5, 0.25, 0.3, 1.0);
uniform vec4 env_ground : source_color = vec4(0.15, 0.08, 0.14, 1.0);
uniform vec4 env_accent : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform float refl = 0.7;
uniform float inner_glow = 0.0;
uniform vec4 inner_color : source_color = vec4(1.0, 0.7, 0.2, 1.0);
uniform float facets = 0.0;
uniform vec4 rim_tint : source_color = vec4(0.5, 0.4, 1.0, 1.0);
uniform float brushed = 0.0;   // brass: anisotropic brushed-metal bands that sweep the reflection
uniform float sparkle = 0.0;   // ice: twinkling facet glints

varying vec3 v_obj;

void vertex() {
	v_obj = VERTEX * 9.0;
}

void fragment() {
	float heat = COLOR.a;
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 3.0);
	vec3 R = (INV_VIEW_MATRIX * vec4(reflect(-v, n), 0.0)).xyz;
	vec3 env = mix(env_ground.rgb, env_horizon.rgb, smoothstep(-0.45, 0.1, R.y));
	env = mix(env, env_top.rgb, smoothstep(0.1, 0.9, R.y));
	float glint = pow(max(dot(R, normalize(vec3(-0.45, 0.8, 0.4))), 0.0), 18.0);
	float rf = refl * (0.12 + 0.88 * fres);
	// thin glowing cracks: where the pattern is near zero
	float vein = abs(sin(v_obj.x * 3.1 + sin(v_obj.y * 2.3) * 1.6) * sin(v_obj.z * 2.7 + v_obj.y * 1.9));
	float cracks = 1.0 - smoothstep(0.0, facets > 0.5 ? 0.12 : 0.4, vein);
	float band = 0.5 + 0.5 * sin(v_obj.y * 70.0 + v_obj.x * 4.0 + R.x * 6.0);
	rf *= 1.0 + brushed * (band * 1.2 - 0.3);
	ALBEDO = base_color.rgb * (1.0 - 0.18 * brushed * band);
	ALPHA = base_color.a + fres * 0.35 * float(facets > 0.5);
	ROUGHNESS = rough + brushed * 0.22 * band;
	METALLIC = metal;
	SPECULAR = 0.8;
	vec3 e = hot_color.rgb * hot_energy * heat * (core_glow * (0.25 + cracks) + 1.1 * fres);
	e += env * rf;
	e += env_accent.rgb * glint * (0.5 + 1.2 * refl);
	if (facets > 0.5) {
		e += rim_tint.rgb * fres * 0.9;
		e += vec3(1.0) * pow(1.0 - ndv, 8.0) * 0.5;   // bright facet edges
	}
	if (sparkle > 0.0) {
		float tw = pow(max(sin(TIME * 8.0 + dot(floor(v_obj * 1.5), vec3(12.9, 78.2, 37.7))), 0.0), 24.0);
		e += vec3(0.85, 0.97, 1.0) * tw * sparkle * (0.4 + fres * 2.0);
	}
	if (inner_glow > 0.0) {
		e += inner_color.rgb * inner_glow * (0.18 + 0.5 * heat) * (0.4 + 0.6 * ndv);   // light trapped inside
	}
	EMISSION = e;
}
