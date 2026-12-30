// One draw per person model: bones come from a baked motion texture, so hundreds of people need no skeletons.
// INSTANCE_CUSTOM = frame A, frame B, blend, clothing seed (0-1) + 2 for each step of indoor light,
// + 8 turned to stone, + 16 for each eighth of the chaos magic about to burst out.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D moves : filter_nearest, repeat_disable;
uniform sampler2D live_bones : filter_nearest, repeat_disable;
uniform sampler2D look : source_color, filter_linear_mipmap;
uniform float cut = 0.0;
varying flat vec3 dye;
varying flat float tone;
varying flat float room;
varying flat float statue;
varying flat float surge;
varying vec3 carving;
void pose(int frame, ivec4 b, vec4 w, inout vec4 r0, inout vec4 r1, inout vec4 r2) {
	for (int i = 0; i < 4; i++) {
		if (w[i] <= 0.0) continue;
		int x = b[i] * 3;
		if (frame >= 8192) {
			r0 += texelFetch(live_bones, ivec2(x, frame - 8192), 0) * w[i];
			r1 += texelFetch(live_bones, ivec2(x + 1, frame - 8192), 0) * w[i];
			r2 += texelFetch(live_bones, ivec2(x + 2, frame - 8192), 0) * w[i];
		} else {
			r0 += texelFetch(moves, ivec2(x, frame), 0) * w[i];
			r1 += texelFetch(moves, ivec2(x + 1, frame), 0) * w[i];
			r2 += texelFetch(moves, ivec2(x + 2, frame), 0) * w[i];
		}
	}
}
void vertex() {
	ivec4 b = ivec4(CUSTOM0 * 255.0 + .5);
	vec4 r0 = vec4(0.0), r1 = vec4(0.0), r2 = vec4(0.0);
	float k = INSTANCE_CUSTOM.z;
	pose(int(INSTANCE_CUSTOM.x + .5), b, CUSTOM1 * (1.0 - k), r0, r1, r2);
	pose(int(INSTANCE_CUSTOM.y + .5), b, CUSTOM1 * k, r0, r1, r2);
	vec4 v = vec4(VERTEX, 1.0);
	VERTEX = vec3(dot(r0, v), dot(r1, v), dot(r2, v));
	NORMAL = normalize(vec3(dot(r0.xyz, NORMAL), dot(r1.xyz, NORMAL), dot(r2.xyz, NORMAL)));
	surge = floor(INSTANCE_CUSTOM.w / 16.0) / 8.0;
	float dress = INSTANCE_CUSTOM.w - surge * 128.0;
	statue = step(7.9, dress);
	carving = VERTEX;
	float dye_id=dress-8.*statue;
	float level = floor(dye_id * .5), s = dye_id - level * 2.0;
	room = level * .5 * (.42 + .14 * NORMAL.y);
	dye = .5 + .5 * cos(6.28318 * (fract(s * 7.13) + vec3(0.0, .33, .67)));
	tone = fract(s * 3.71);
}
void fragment() {
	vec4 c = texture(look, UV);
	if (cut > 0.0 && UV.y > .6667 && UV.x > .5) {
		if (c.a < cut) discard;
	} else if (tone > .22) {
		// Clothes take a personal dye; skin and hair keep their photographed colour.
		float cloth = smoothstep(.7, .95, c.a);
		float grey = dot(c.rgb, vec3(.3, .5, .2));
		c.rgb = mix(c.rgb, mix(c.rgb, grey * (.55 + dye * 1.1), .62) * (.7 + tone * .55), cloth);
	}
	ALBEDO = c.rgb;
	EMISSION = c.rgb * vec3(1.0, .93, .83) * room;
	ROUGHNESS = .78;
	SPECULAR = .3;
	if (surge > 0.0) {
		// Magic runs under the skin in branching veins, then the whole body burns from its edges in.
		vec3 q = carving * 9.0;
		float fold = sin(q.x + sin(q.y * 1.3 + TIME * 2.0) * 1.6) + sin(q.y * 1.1 - TIME * 3.1 + sin(q.z * 1.7) * 1.4) + sin(q.z * 1.2 + sin(q.x * 1.5 - TIME) * 1.5);
		float vein = pow(max(0.0, 1.0 - abs(fold) * 1.5), 3.0);
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
		float beat = .8 + .2 * sin(TIME * (9.0 + 22.0 * surge));
		EMISSION += (vec3(1.0, .02, .09) * (vein * 3.2 * smoothstep(0.0, .4, surge) + rim * 3.6 * surge) + vec3(1.0, .3, .2) * (vein * 1.6 + .35) * smoothstep(.7, 1.0, surge)) * beat;
	}
	if (statue>.5) {
		float vein=abs(sin(carving.y*18.+carving.x*12.+sin(dot(carving,vec3(2.,6.,16.)))*1.7));
		float ore=1.-smoothstep(.01,.073,vein);
		ALBEDO=mix(vec3(.70,.62,.53)*(.52+.36*vein),vec3(.88,.40,.06),ore);
		METALLIC=ore;
		EMISSION=vec3(1.,.24,.023)*ore*.39;
		ROUGHNESS=.34;
	}
}
