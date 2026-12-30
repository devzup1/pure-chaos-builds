// Wrapped lattice, R = current Z slice, G = next. Hardware interpolates
// X and Y together, then we interpolate Z. Cubic easing keeps motion smooth.
uniform sampler2D noise_lut : filter_linear, repeat_enable;
float flow_noise(vec3 p) {
	vec3 cell = floor(p), u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	vec2 uv = (cell.xy + cell.z * vec2(37.0, 17.0) + u.xy + .5) / 256.0;
	vec2 layers = textureLod(noise_lut, uv, 0.0).rg;
	return mix(layers.x, layers.y, u.z);
}
