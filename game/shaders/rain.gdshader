// Falling streaks and the splashes they make, kept in boxes around the camera and out from under roofs.
// CUSTOM0: four random numbers per drop. UV: corner of its quad.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;
global uniform sampler2D roofs : filter_nearest, repeat_disable;
global uniform vec4 roofs_area;
uniform float amount = 0.0;
uniform vec3 tone = vec3(.7);
varying float shown;
varying flat float splash;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float roof(vec2 p) { return textureLod(roofs, (p - roofs_area.xy) * roofs_area.zw, 0.0).r; }
void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec4 s = CUSTOM0;
	shown = s.w * .999 < amount ? 1.0 : 0.0;
	splash = fract(s.w * 57.0) < .22 ? 1.0 : 0.0;
	vec3 p;
	if (splash > .5) {
		float beat = TIME * 2.6 + s.y * 9.0, age = fract(beat), turn = floor(beat);
		// a fixed place in the world, repeated every 34 m. The repeat happens beyond the fade below.
		vec2 spot = vec2(hash(vec2(s.x * 91.0, turn)), hash(vec2(s.z * 77.0, turn))) * 34.0;
		vec2 at = eye.xz + mod(spot - eye.xz, 34.0) - 17.0;
		vec2 b = abs(mod(at + 30.0, 60.0) - 30.0);
		float ground = roof(at) < -1.0 ? -2.35 : (max(b.x, b.y) > 7.0 && min(b.x, b.y) > 7.0 ? .0 : -.15);
		p = vec3(at.x, max(roof(at), ground), at.y);
		float far = distance(p, eye);
		float size = (.05 + .13 * age) * (.6 + .7 * s.x);
		vec3 side = normalize(cross(p - eye, vec3(0.0, 1.0, 0.0)));
		p += side * (UV.x - .5) * size * 1.7 + vec3(0.0, UV.y * size * .8, 0.0);
		shown *= (1.0 - age) * (1.0 - smoothstep(9.0, 17.0, far)) * .9;
	} else {
		bool wide = fract(s.w * 113.0) < .45;
		vec3 box = wide ? vec3(70.0, 46.0, 70.0) : vec3(24.0, 20.0, 24.0);
		vec3 fall = vec3(2.3, -17.0 - 6.0 * s.x, 1.2);
		p = eye + mod(s.xyz * box + fall * TIME - eye, box) - box * .5;
		float far = distance(p, eye);
		if (p.y < roof(p.xz) || p.y < -2.4) shown = 0.0;
		vec3 way = normalize(fall), side = normalize(cross(way, p - eye));
		p += side * (UV.x - .5) * (.006 + far * .00125) + way * (UV.y - .5) * (.5 + .5 * s.y);
		shown *= smoothstep(.7, 2.2, far) * (1.0 - smoothstep(box.x * .36, box.x * .5, far)) * .5;
	}
	if (shown <= 0.0) p = eye;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = splash > .5 ? smoothstep(1.0, .3, length(vec2(q.x, q.y))) * smoothstep(-.9, -.2, q.y) : (1.0 - q.x * q.x) * smoothstep(1.0, .4, abs(q.y));
	ALBEDO = tone;
	ALPHA = a * shown;
}
