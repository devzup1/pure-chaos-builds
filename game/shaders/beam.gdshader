// The bulb of a street lamp and the cone of lit air under it. COLOR.r = 1 on the bulb, COLOR.a = strength down the cone.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float dusk = 0.0;
void vertex() { if (dusk < .02) VERTEX = vec3(0.0, -90.0, 0.0); }
void fragment() {
	float edge = abs(dot(normalize(NORMAL), VIEW));
	float air = COLOR.a * COLOR.a * edge * edge * edge * .13 * smoothstep(2.0, 9.0, length(VERTEX));
	ALBEDO = vec3(1.0, .74, .42);
	ALPHA = clamp(mix(air, 1.0, COLOR.r) * dusk, 0.0, 1.0);
	ALBEDO *= mix(1.0, 11.0, COLOR.r);
}
