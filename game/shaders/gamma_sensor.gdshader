// What radiation does to a camera: white speckles and short tracks on the sensor, and one frame that sees through things.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float dose = 0.;
uniform float xray = 0.;
float hash(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.).rgb;
	float unit = max(1., 1. / SCREEN_PIXEL_SIZE.y / 1080.);
	vec2 px = FRAGCOORD.xy / unit;
	float shot = floor(mod(TIME, 60.) * 24.);
	if (xray > 0.) {
		vec2 e = SCREEN_PIXEL_SIZE * unit * 2.;
		float l = dot(c, vec3(.3, .5, .2));
		float rx = dot(textureLod(screen, SCREEN_UV + vec2(e.x, 0.), 0.).rgb, vec3(.3, .5, .2)) - l, ry = dot(textureLod(screen, SCREEN_UV + vec2(0., e.y), 0.).rgb, vec3(.3, .5, .2)) - l;
		float film = pow(clamp(1. - l * 1.15, 0., 1.), 1.7) * .75 + min(1., length(vec2(rx, ry)) * 5.);
		c = mix(c, mix(vec3(.0, .035, .012), vec3(.66, 1., .6), film), smoothstep(0., .5, xray));
	}
	float dots = step(1. - .0011 * dose, hash(vec3(floor(px / 2.), shot))) * hash(vec3(floor(px / 2.), shot + 7.));
	float s = floor(hash(vec3(floor(px / 60.), shot)) * 2.);
	vec2 lane = floor(mix(px / vec2(22., 1.5), px / vec2(1.5, 15.), s));
	float tracks = step(1. - .00028 * dose, hash(vec3(lane + 90., shot + 3.))) * .7;
	c += vec3(.75, 1., .7) * (dots * 1.1 + tracks);
	COLOR = vec4(c, 1.);
}
