// One billboard batch for rising air and disturbed sediment.
shader_type spatial;
// The transparent bay writes depth. Test against opaque geometry ourselves
// so water transmits the effect but the hull, beach and pier still occlude it.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float surface;
uniform float daylight = 1.0;
varying flat vec3 mote;
varying flat float opacity;

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(135.3,281.1))) * 43758.54);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	mote = INSTANCE_CUSTOM.xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0]*size,
		INV_VIEW_MATRIX[1]*size*mix(1.0,.62,mote.z),INV_VIEW_MATRIX[2]*size,MODEL_MATRIX[3]);
	float depth = surface-MODEL_MATRIX[3].y;
	float dist = -MODELVIEW_MATRIX[3].z;
	opacity = smoothstep(.15,1.1,dist)*(1.0-smoothstep(45.,85.,dist));
	opacity *= smoothstep(.01,.13,depth);
	if (CAMERA_POSITION_WORLD.y>surface) opacity *= 1.0-smoothstep(2.0,9.0,depth);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float t = mote.x;
	float alpha;
	if(mote.z>.5) {
		vec2 q = p*2.0+vec2(mote.y*6.,t*.68);
		float grain = noise(q)*.55+noise(q*2.7)*.3+noise(q*6.)*.15;
		float cloud = 1.0-smoothstep(.06,.95,dot(p,p)+(.5-grain)*.85);
		cloud *= 1.0-smoothstep(.52,.98,dot(p,p));
		ALBEDO = mix(vec3(.34,.31,.19),vec3(.78,.76,.54),grain)*daylight;
		alpha = cloud*.46*smoothstep(.0,.095,t)*(1.0-smoothstep(.14,1.,t));
	} else {
		float r = length(p);
		float aa = clamp(fwidth(r),.04,.34);
		float edge = 1.0-smoothstep(.9-aa,.9+aa,r);
		float rim = smoothstep(.48,.88,r);
		float glint = 1.0-smoothstep(.06,.23+aa,length(p+vec2(.31,.43)));
		float light = clamp(.43-.72*p.y+.25*p.x,0.,1.);
		ALBEDO = (mix(vec3(.018,.175,.20),vec3(.97,1.32,1.46),light)+glint*1.7)*daylight;
		alpha = edge*min(1.,.14+.68*rim+glint)*(1.-smoothstep(.73,1.,t));
	}
	float z = textureLod(opaque_depth,SCREEN_UV,0.0).r;
	vec4 hit = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,z,1.);
	float gap = -hit.z/hit.w+VERTEX.z;
	ALPHA = alpha*opacity*smoothstep(0.,mix(.02,.24,mote.z),gap);
}
