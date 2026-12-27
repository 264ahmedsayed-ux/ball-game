shader_type spatial;
// Shadow-only stand-in for see-through obstacles (Godot skips transparent materials in the shadow
// pass). Drops every other shadow-map texel, so glass casts a lighter shadow than solid obstacles.
render_mode unshaded, cull_disabled;

void fragment() {
	if (mod(floor(FRAGCOORD.x) + floor(FRAGCOORD.y), 2.0) < 1.0) {
		discard;
	}
	ALBEDO = vec3(0.0);
}
