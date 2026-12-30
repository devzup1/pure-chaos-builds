shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
uniform float age_s=0.;
uniform bool wings=false;
varying vec3 paint;
void vertex() {
	float age=age_s-INSTANCE_CUSTOM.x;
	float phase=INSTANCE_CUSTOM.y;
	float rate=INSTANCE_CUSTOM.z;
	float life=INSTANCE_CUSTOM.w;
	float size=smoothstep(0.,.18,age)*(1.-smoothstep(life-.86,life,age));
	paint=COLOR.rgb;
	if (wings) {
		float beat=age*(19.+5.*rate)+phase;
		float flap=sin(beat)*.83+.35;
		VERTEX.y+=abs(VERTEX.x)*sin(flap);
		VERTEX.x*=cos(flap);
		VERTEX*=size;
		float a=phase+age*(.5+rate*.72);
		VERTEX.xz+=vec2(cos(a),sin(a))*(1.+age*1.4);
		VERTEX.y+=age*(1.95+rate)+.3*sin(a*3.)+.06*sin(beat);
		paint*=mix(vec3(1.64,.53,1.24),vec3(2.5,1.55,.62),rate);
	} else {
		VERTEX.x+=.11*sin(age*1.87+phase)*VERTEX.y;
		VERTEX*=size;
		paint*=mix(vec3(1.,.61,.9),vec3(1.5,.91,.46),rate);
	}
}
void fragment() {
	ALBEDO=paint;
}
