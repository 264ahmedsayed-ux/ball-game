shader_type spatial;
// Brass: a riveted, brushed metal plate with a beveled border, mirror bands and a
// glowing warning lens. Opaque. Hazard colour language is kept by the red lens and the
// pulsing red rim. Damage = hot-edged fractures from the impact point (common.gdshaderinc).
#include "res://shaders/common.gdshaderinc"

uniform vec4 metal_color : source_color = vec4(0.95, 0.62, 0.1, 1.0);
uniform vec4 bright_color : source_color = vec4(1.0, 0.86, 0.5, 1.0);
uniform vec4 lens_color : source_color = vec4(1.0, 0.16, 0.05, 1.0);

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
	float pulse = v_cd.y;
	float flash = v_cd.z;
	vec2 size = v_scale.xy;
	vec2 p = v_obj.xy * size;
	float front = step(0.499, abs(v_obj.z));
	float e = border_dist(v_obj, v_scale);

	// Brushed grain along the plate.
	float grain = vnoise(vec2(p.x * 3.0, p.y * 70.0));
	vec3 albedo = metal_color.rgb * (0.82 + 0.3 * grain);

	// Fake mirror bands (soft boxes): bright stripes sweeping over the plate as it swings.
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 refl = reflect(-v, n);
	float bands = 0.5 + 0.5 * sin((p.y * 2.2 + p.x * 0.9) * 2.0 + 1.0);
	float band = smoothstep(0.62, 0.9, bands);
	float env = smoothstep(-0.6, 0.9, refl.y);
	vec3 emis = metal_color.rgb * (0.28 + 0.2 * env) + bright_color.rgb * (band * 0.95) * (0.55 + 0.45 * grain);
	emis *= 0.75 + 0.5 * smoothstep(-size.y * 0.5, size.y * 0.5, p.y);

	// Bevel: a bright lip, then a dark groove, then the inset panel.
	float lip = 1.0 - smoothstep(0.012, 0.05, e);
	float groove = smoothstep(0.1, 0.12, e) * (1.0 - smoothstep(0.12, 0.15, e));
	albedo = mix(albedo, albedo * 0.35, groove);
	emis += bright_color.rgb * lip * 0.7;
	emis *= 1.0 - groove * 0.8;

	// Rivets at the corners and mid-edges of the panel.
	vec2 q = abs(p) - (size * 0.5 - vec2(0.22));
	vec2 rp = vec2(0.0);
	float rd = 9.0;
	if (q.x > -0.5 && q.y > -0.5) {
		rd = length(q);
	}
	float rivet = 1.0 - smoothstep(0.065, 0.085, rd);
	float rivet_hi = 1.0 - smoothstep(0.0, 0.05, length(q + vec2(0.025, -0.025)));
	albedo = mix(albedo, vec3(0.25, 0.15, 0.04), (1.0 - smoothstep(0.085, 0.115, rd)) * (1.0 - rivet));
	albedo = mix(albedo, metal_color.rgb * 1.1, rivet);
	emis += bright_color.rgb * rivet_hi * 0.9;

	// Warning lens: a diamond in the middle, glowing red and breathing with the hazard pulse.
	float dia = abs(p.x) / 0.34 + abs(p.y) / 0.34;
	float lens = 1.0 - smoothstep(0.9, 1.0, dia);
	float lens_ring = (1.0 - smoothstep(0.98, 1.08, dia)) - lens;
	albedo = mix(albedo, vec3(0.25, 0.01, 0.0), lens);
	emis += lens_color.rgb * lens * (0.5 + 0.9 * pulse);
	emis += bright_color.rgb * lens_ring * 0.6;
	// Pulsing red edge on the thin sides so the swinging weight reads as dangerous.
	emis += lens_color.rgb * (1.0 - front) * (0.25 + 0.5 * pulse);

	if (dmg > 0.01) {
		vec3 fr = fracture_packed(p, size, dmg, v_cd.w);
		albedo = mix(albedo, albedo * 0.45, fr.z * 0.8);               // scorched, dented rim
		albedo = mix(albedo, vec3(0.03, 0.015, 0.005), fr.x);          // the split
		emis = mix(emis, emis * 0.25, fr.x);
		emis += vec3(1.0, 0.45, 0.1) * (fr.y * (1.4 + dmg) + fr.z * 0.12 * dmg);
	}
	emis += vec3(flash * 0.9);

	ALBEDO = albedo;
	METALLIC = 0.9;
	ROUGHNESS = 0.32;
	SPECULAR = 0.6;
	EMISSION = emis;
}
