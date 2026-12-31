// The painted place behind a loading portrait: its fires breathe and thin haze drifts through it.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
uniform sampler2D place : source_color, filter_linear_mipmap;
uniform sampler2D noise_lut : filter_linear_mipmap, repeat_enable;
uniform vec3 haze : source_color = vec3(.5);
uniform float gain = 1.;
void fragment() {
	vec3 c = texture(place, UV).rgb;
	float bright = smoothstep(.25, .8, max(c.r, max(c.g, c.b)));
	float flicker = texture(noise_lut, vec2(TIME * .021, UV.x * .13)).r - .5;
	vec2 at = UV * vec2(.021, .012);
	float fog = texture(noise_lut, at + vec2(TIME * .00023, 0.)).r * texture(noise_lut, at * 1.9 - vec2(TIME * .00031, .3)).r;
	ALBEDO = c * gain * (1. + bright * flicker * .7) + haze * fog * .05 * smoothstep(.15, .75, UV.y);
}
