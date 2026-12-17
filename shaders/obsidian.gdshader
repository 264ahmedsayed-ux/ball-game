shader_type spatial;
// Obsidian: volcanic glass. Opaque, glossy, faceted, with a luminous bevel and faint magma
// veins under the glass so it always reads against the dark tunnel. Damage draws natural
// fractures that radiate from the real impact points (see common.gdshaderinc).
#include "res://shaders/common.gdshaderinc"

uniform vec4 glass_color : source_color = vec4(0.05, 0.035, 0.11, 1.0);
uniform vec4 sheen_color : source_color = vec4(0.45, 0.28, 0.95, 1.0);
uniform vec4 edge_color : source_color = vec4(0.62, 0.45, 1.0, 1.0);
uniform vec4 magma_color : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform float magma_base = 0.5;

varying vec3 v_obj;
varying vec3 v_scale;
varying flat vec4 v_cd;

void vertex() {
	v_obj = VERTEX;
	v_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_cd = INSTANCE_CUSTOM;
}

void fragment() {
	float dmg = v_cd.x;
	float flash = v_cd.z;
	vec2 size = v_scale.xy;
	vec2 p = v_obj.xy * size;                       // metres on the face
	float front = step(0.499, abs(v_obj.z));         // front/back faces vs the thin sides

	// Distance to the slab's border in metres -> glowing bevel and an inner light band.
	float e = min((0.5 - abs(v_obj.x)) * size.x, (0.5 - abs(v_obj.y)) * size.y);
	e = mix(0.0, e, front);
	float bevel = 1.0 - smoothstep(0.015, 0.06, e);
	float inner = exp(-e * 7.0);

	// Large cut facets, each with its own sheen so the slab looks like cut glass, not a flat panel.
	vec2 fp = vec2(p.x * 0.9 + p.y * 0.35, p.y * 0.9 - p.x * 0.3) * 0.75;
	vec2 fid = floor(fp);
	float fh = h21(fid);
	float facet = 0.55 + 0.45 * fh;
	vec2 ff = fract(fp);
	float fedge = 1.0 - smoothstep(0.0, 0.02, min(min(ff.x, 1.0 - ff.x), min(ff.y, 1.0 - ff.y)));

	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.5);

	// Fake mirror gradient: a violet sky above, near-black below, plus a sliding specular glint per facet.
	vec3 refl = reflect(-v, n);
	float env = smoothstep(-0.4, 0.8, refl.y);
	float glint = pow(max(0.0, sin(p.x * 1.7 + p.y * 2.3 + TIME * 0.5 + fh * 6.0)), 40.0) * (0.4 + fh);

	// Faint magma veins sealed under the glass.
	float vein = 0.0;
	{
		vec2 mp = p * 1.6 + vec2(fh * 3.0, 0.0);
		float w = abs(sin(mp.x * 2.0 + sin(mp.y * 2.6) * 1.8) + sin(mp.y * 1.7 + sin(mp.x * 1.9) * 1.4));
		vein = (1.0 - smoothstep(0.008, 0.032, w)) * (0.6 + 0.4 * sin(TIME * 1.3 + p.x));
	}

	vec3 albedo = glass_color.rgb * facet;
	vec3 emis = sheen_color.rgb * (env * 0.16 + fres * 0.5) * (0.4 + 0.6 * facet);
	emis += sheen_color.rgb * glint * 0.7;
	emis += edge_color.rgb * (bevel * 0.85 + inner * 0.12 + fedge * 0.12 * facet);
	emis += magma_color.rgb * vein * magma_base * front;

	float cov = 0.0;
	if (dmg > 0.01) {
		vec3 fr = fracture_packed(p, size, dmg, v_cd.w);
		cov = fr.x;
		albedo = mix(albedo, albedo * 0.35, fr.z * 0.7);              // spalled / scarred rim around fractures
		albedo = mix(albedo, vec3(0.01, 0.005, 0.015), cov);          // the fissure itself: dark
		emis = mix(emis, emis * 0.3, cov);
		float heat = fr.y * (0.75 + 0.25 * sin(TIME * 6.0 + p.x * 3.0));
		emis += magma_color.rgb * (heat * (1.5 + 1.2 * dmg) + fr.z * 0.16 * dmg);
	}
	emis += vec3(flash * 0.9);

	ALBEDO = albedo;
	ROUGHNESS = 0.25;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	EMISSION = emis;
}
