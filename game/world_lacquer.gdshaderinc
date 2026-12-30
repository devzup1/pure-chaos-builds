// One expanding six-sided wave across the city, pavement, props and vehicles.
// Distance is measured in metres in world space so the borders meet at seams.
uniform vec4 rewritten = vec4(0.);
uniform vec4 quiver = vec4(0.);
float hex_plane(vec2 a) {
	a=abs(a);
	return max(a.y,dot(a,vec2(.8660254,.5)));
}
void gild(vec3 p, vec3 n, inout vec3 base, inout vec3 glow, inout float rough, inout float metal, bool solid,vec3 shape) {
	if (rewritten.w > 0.) {
		// Derivatives are evaluated before any non-uniform branch. Fade
		// fine gold leaf rather than let it sparkle across a distant facade.
		vec2 plane=abs(n.y)>.65 ? shape.xz : vec2(abs(n.x)>.6?shape.z:shape.x,shape.y-4.5);
		vec2 b=plane / (solid ? vec2(2.8,6.6):vec2(1.15,2.3));
		float px=clamp(length(fwidth(b)),.005,.28);
		vec2 offset=p.xz-rewritten.xz;
		float limit=hex_plane(offset)+abs(p.y-rewritten.y)*.105;
		float edge=rewritten.w-limit;
		if (edge > -2.) {
			vec2 f=abs(fract(b)-.5);
			float fillet=length(vec2(f.x*1.22,max(0.,fract(b.y)-.57)));
			float arc=min(abs(fillet-.408),abs(fillet-.34));
			float ribs=min(arc,abs(f.x-.48));
			vec2 h=plane*.53;
			vec2 u=vec2(1.73205,1.);
			float hive=min(hex_plane(mod(h,u)-.5*u),hex_plane(mod(h+.5*u,u)-.5*u));
			float line=abs(n.y)>.65 ? abs(.5-hive)*.57 : min(ribs,abs(f.y-.45));
			if (!solid) line=abs(.5-hive)*.62;
			float ink=(1.-smoothstep(.005,.009+.62*px,line))*min(1.,.016/px);
			float cut=1.-smoothstep(.01,.045,line);
			float light=dot(base,vec3(.31,.57,.12));
			float inlay=.5+.5*cos(5.*plane.x+2.*sin(plane.y*3.1)+TIME*.64);
			vec3 onyx=mix(vec3(.019,.004,.056),vec3(.31,.009,.033),light*.69+.24*inlay);
			vec3 oro=vec3(.98,.481,.118);
			float k=smoothstep(-.18,1.25,edge);
			base=mix(base,mix(onyx*(light+.26)+base*.077,oro,ink*.84),k);
			metal=mix(metal,.45+.4*ink,k);
			rough=mix(rough,.25,k);
			glow=mix(glow,vec3(1.,.095,.072)*(dot(glow,vec3(.45))+.067*inlay*light)+oro*(ink*.43+cut*.028),k);
			glow+=vec3(2.45,.039,.15)*(3.4*exp(-12.*abs(edge))+.74*exp(-1.67*abs(edge)));
		}
	}
}
