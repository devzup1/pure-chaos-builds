// Trees and pot plants: cut-out leaves, soft through-light, a little wind.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform sampler2DArray leaf : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray spray : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // painted by nova/tools/sprays.gd
uniform float dusk = 0.0;
varying flat vec4 part;
varying vec3 tint; // smooth: carries the baked ambient shading
varying float room;
varying flat float fade; // trees that crowd the lens are cleared away
void vertex() {
	part = CUSTOM0; tint = COLOR.rgb;
	float h = clamp((VERTEX.y - MODEL_MATRIX[3].y - 1.5) * .12, 0.0, 1.0);
	VERTEX.xz += h * .11 * vec2(sin(TIME * 1.3 + VERTEX.x * .7 + VERTEX.y * .5), cos(TIME * 1.1 + VERTEX.z * .8));
	room = floor(COLOR.a * .25) * .2;
	fade = max(0.0, mod(COLOR.a, 4.0) - 1.0) / 2.9;
}
void fragment() {
	if (fade > .01 && !IN_SHADOW_PASS && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(.06711056, .00583715)))) < fade * 1.02) discard;
	bool green = part.z > 1.5;
	vec4 c;
	if (green) {
		// the cards were cut for an older, coarser picture: find the same place in the new one
		vec2 at = UV * 512.0;
		if (part.x > 2.5) at = (at - vec2(276.0, 0.0)) / vec2(220.0, 262.0);
		else {
			at = (at - vec2(172.0, 2.0)) / vec2(332.0, 322.0) * .88 + .06;
			at = (at + vec2(mod(part.y, 2.0), floor(part.y * .5))) * .5;
		}
		c = texture(spray, vec3(at, part.x - 2.0));
		// a card seen from its edge is a stripe, not leaves
		vec3 flat_ = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		c.a *= smoothstep(.06, .3, abs(dot(flat_, VIEW)));
		if (!FRONT_FACING) NORMAL = -NORMAL;
		ALBEDO = c.rgb * tint;
		BACKLIGHT = ALBEDO * .45;
	} else {
		c = texture(leaf, vec3(UV, part.x));
		ALBEDO = c.rgb;
	}
	EMISSION = ALBEDO * (room + vec3(.16, .2, .3) * dusk); // sky glow, or crowns turn into black holes at night
	ROUGHNESS = .85;
	SPECULAR = .2;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = .42;
}
