shader_type spatial;
// One shader for all solid gameplay objects (obstacles, rings, warning strips).
// Per-instance data (MultiMesh): COLOR = tint, INSTANCE_CUSTOM = (damage 0..1, pulse 0..1, flash 0..1).

uniform vec4 base_color : source_color = vec4(1.0);
uniform float base_alpha = 1.0;
uniform vec4 emit_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emit_base = 0.0;       // constant emission
uniform float emit_pulse = 0.0;      // extra emission driven by the per-instance pulse
uniform float use_tint = 0.0;        // 1 = multiply albedo by the instance colour
uniform float tint_emission = 0.0;   // emission taken from the instance colour
uniform float rim = 0.0;
uniform vec4 crack_color : source_color = vec4(1.0, 0.5, 0.1, 1.0);
uniform float crack_scale = 14.0;
uniform float roughness_v = 0.4;
uniform float metallic_v = 0.0;
uniform float near_fade_start = 0.0;  // metres from the camera: fully faded at/below this depth ...
uniform float near_fade_end = 0.0;    // ... fully visible at/above this depth (0 = no fade)
uniform float stripes = 0.0;          // 1 = diagonal hazard hatching (about half of the area)

varying vec3 v_obj;
varying float v_dmg;
varying float v_pulse;
varying float v_flash;
varying vec3 v_scale;

void vertex() {
	v_obj = VERTEX;
	v_dmg = INSTANCE_CUSTOM.x;
	v_pulse = INSTANCE_CUSTOM.y;
	v_flash = INSTANCE_CUSTOM.z;
	v_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	vec3 tint = mix(vec3(1.0), COLOR.rgb, use_tint);
	vec3 albedo = base_color.rgb * tint;

	// Damage cracks: veins widen as damage grows (0 = intact, ~0.66 = about to break).
	float vein = 0.0;
	if (v_dmg > 0.01) {
		vec3 q = v_obj * crack_scale;
		float w = abs(sin(q.x * 2.0 + sin(q.y * 3.0 + q.z * 1.7) * 1.6) + sin(q.y * 2.4 + sin(q.x * 2.2 + q.z) * 1.4));
		float thr = 0.02 + v_dmg * 0.15;
		vein = 1.0 - smoothstep(thr * 0.55, thr, w);
	}

	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = mix(albedo, crack_color.rgb * 0.15, vein);
	ALPHA = mix(base_alpha, 1.0, vein);
	float vis = 1.0;
	if (near_fade_end > 0.0) {
		vis = smoothstep(near_fade_start, near_fade_end, -VERTEX.z);   // VERTEX is view space here
	}
	if (stripes > 0.5) {
		float band = fract((v_obj.x * v_scale.x - v_obj.z * v_scale.z) * 0.9);
		vis *= 0.35 + 0.65 * smoothstep(0.42, 0.5, band) * (1.0 - smoothstep(0.92, 1.0, band));
	}
	ALPHA *= vis;
	ROUGHNESS = roughness_v;
	METALLIC = metallic_v;
	EMISSION = vis * emit_color.rgb * (emit_base + emit_pulse * v_pulse)
		+ tint * tint_emission * use_tint
		+ crack_color.rgb * vein * 2.5
		+ albedo * fres * rim
		+ vec3(v_flash * 0.9);
}
