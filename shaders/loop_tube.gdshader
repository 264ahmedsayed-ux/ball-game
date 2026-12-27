shader_type spatial;
// Inside of the hyperloop: dark panels, steel ribs, light strips and pulses of light racing ahead.
// UV.x = around (0 = bottom), UV.y = metres from the entrance.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec4 panel_color : source_color = vec4(0.015, 0.03, 0.07, 1.0);
uniform vec4 light_color : source_color = vec4(0.25, 0.75, 1.0, 1.0);
uniform vec4 rail_color : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform float stretch = 1.0;      // z scale of the node, so the ribs keep their spacing while the tube grows

void fragment() {
	float z = UV.y * stretch;
	float a = UV.x;
	float px = fwidth(z);
	vec3 col = panel_color.rgb * (0.7 + 0.6 * smoothstep(0.0, 0.5, abs(a - 0.5) * 2.0));

	// windows: soft blue glass between the ribs, on both sides
	float side = smoothstep(0.17, 0.2, a) * (1.0 - smoothstep(0.36, 0.39, a)) + smoothstep(0.61, 0.64, a) * (1.0 - smoothstep(0.8, 0.83, a));
	float cell = abs(fract(z / 5.0) - 0.5) * 2.0;             // 1 at a rib, 0 mid-panel
	float glass = side * (1.0 - smoothstep(0.78, 0.84, cell));
	float streaks = 0.5 + 0.5 * sin(a * 90.0 + sin(z * 0.7) * 2.0);
	col += light_color.rgb * glass * (0.1 + 0.16 * streaks);

	// ribs every 5 m; far away they blend into an even tone instead of flickering
	float keep = 1.0 - smoothstep(1.0, 3.0, px);
	float rib = smoothstep(0.86, 0.9, cell);
	float seam = smoothstep(0.955, 0.975, cell);
	col = mix(col, vec3(0.05, 0.07, 0.11), rib * keep);
	col += light_color.rgb * seam * 1.3 * keep;

	// two light strips along the ceiling and two warm rails on the floor
	float top = 1.0 - smoothstep(0.006, 0.01, abs(abs(a - 0.5) - 0.07));
	float rail = 1.0 - smoothstep(0.006, 0.01, abs(min(a, 1.0 - a) - 0.07));
	float pulse = pow(0.5 + 0.5 * sin(z * 0.16 - TIME * 14.0), 6.0);
	col += light_color.rgb * top * (0.9 + 1.6 * pulse);
	col += rail_color.rgb * rail * (0.7 + 1.4 * pulse);
	ALBEDO = col;
}
