// A moving water front local to the city strike, sitting just above the bay.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, shadows_disabled;
uniform float age = 0.;
uniform float reach = 546.;
uniform float quay = 312.;
varying vec2 bay;
varying float crest;
varying float from_crest;

float salt(vec2 v) {
	vec3 q=fract(v.xyx*vec3(.107,.099,.134));
	q+=dot(q,q.zyx+31.3);
	return fract((q.x+q.y)*q.z);
}
float chop(vec2 p) {
	vec2 uv=fract(p);
	uv=uv*uv*(3.-2.*uv);
	vec2 i=floor(p);
	return mix(mix(salt(i),salt(i+vec2(1.,0.)),uv.x),
		mix(salt(i+vec2(0.,1.)),salt(i+vec2(1.)),uv.x),uv.y);
}
float breaker() {
	float travel=1.-pow(1.-min(age/1.15,1.),2.6);
	return mix(100.,reach,travel)+35.*(1.-exp(-max(0.,age-1.15)));
}
float wave(float d, float width) {
	float u=d/width;
	return exp(-u*u);
}
void vertex(){
	bay=VERTEX.xz;
	float swell=chop(bay*.032-vec2(age*.8,0.));
	float d=length(bay)-breaker()-15.*swell;
	from_crest=d;
	float front=wave(d,24.);
	float spray=chop(bay*.13+age);
	crest=front*(.32+.58*swell+spray*spray*.86)*(1.-smoothstep(1.3,4.8,age));
	VERTEX.y+=crest*31.+wave(d-22.-age*21.,11.)*4.*(1.-smoothstep(2.,4.6,age));
}
void fragment(){
	float coast=max(abs(bay.x),abs(bay.y))-quay;
	float dist=length(bay);
	if (coast<0. || dist>706.) discard;
	vec2 n=bay/max(1.,dist);
	// Use the displaced mesh's wave front for both the froth and its texture.
	vec2 p=n*(480.+from_crest);
	float sea=chop(p*.052)+.6*chop(p*.14+age)+.32*chop(p*.36-age);
	float d=from_crest;
	float drag=1.-smoothstep(1.5,5.65,age);
	float front=wave(d,31.)*drag;
	float outer=wave(d-22.-age*21.,11.)+.46*wave(d-19.-age*12.,6.);
	float trails=wave(d-30.,65.)*(.5+.5*cos(d*.27-age*6.));
	float foam=(front+.65*crest+.73*outer+.32*trails*drag)*smoothstep(.35,1.31,sea);
	float glint=wave(d-13.,69.)*drag;
	float fade=(1.-smoothstep(3.,5.65,age))*(1.-smoothstep(666.,706.,dist))*smoothstep(.0,7.,coast);
	vec3 surf=mix(vec3(.015,.36,.29),vec3(.81,1.,.98),smoothstep(.05,.86,foam));
	ALBEDO=surf+vec3(.06,.65,.26)*glint+vec3(.5,.65,.59)*crest;
	ALPHA=clamp(foam*1.8+glint*.55,0.,.98)*fade;
}
