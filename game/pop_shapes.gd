# Static archetypes. The vertex shader articulates an entire crowd in a few draws.
extends RefCounted

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var controls := PackedVector2Array()
var indices := PackedInt32Array()
var tint := Color.WHITE
var tag := Vector2.ZERO

const SHADER = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float clock;
uniform bool pedestrians = false;
uniform bool motor = false;
varying float glow;
varying float metal;
varying float scorch;
varying float broken_glass;
varying vec3 local_p;
varying float glass;
varying float skin_part;

mat2 spin(float a) {
	float c=cos(a), s=sin(a);
	return mat2(vec2(c,s),vec2(-s,c));
}
void vertex() {
	local_p=VERTEX;
	glass=0.;
	skin_part=0.;
	float joint=abs(UV.x);
	float side=sign(UV.x);
	float phase=INSTANCE_CUSTOM.x;
	float step_amount=INSTANCE_CUSTOM.y;
	float mode=INSTANCE_CUSTOM.z;
	glow=max(0.,UV.y);
	metal=motor?0.23:0.0;
	scorch=0.;
	broken_glass=0.;
	if(pedestrians){
		skin_part=joint;
		float rush=clamp((step_amount-0.47)*1.9,0.,1.);
		float run=step_amount*(0.72+rush*0.28);
		float afraid=step(.5,mode)*(1.-step(1.5,mode));
		float aim=step(1.5,mode)*(1.-step(2.5,mode));
		float thrown=step(2.5,mode);
		float swing=sin(phase)*side;
		float bend=0.;
		if(joint==2.) {
			bend=-max(0.,-cos(phase)*side)*run*1.43 - run*.08-thrown*.63;
			VERTEX.yz=spin(bend)*(VERTEX.yz-vec2(.48,0.))+vec2(.48,0.);
		}
		if(joint==4.) {
			bend=.1 + .9*run + .38*afraid + .7*aim + thrown*.27;
			VERTEX.yz=spin(bend)*(VERTEX.yz-vec2(1.16,0.))+vec2(1.16,0.);
		}
		float body=.012*sin(phase*0.5)-.18*rush-.08*afraid;
		float a=body;
		vec2 pivot=vec2(.9,0.);
		if(joint==1. || joint==2.) {
			a=(swing*.82+.17)*run + thrown*(.36+side*.43);
		}
		if(joint==3. || joint==4.) {
			a=-swing*run*.95-.04+afraid*.3+thrown*(1.8+side*.61);
			a=mix(a,1.20,aim);
			pivot=vec2(1.45,0.);
			VERTEX.z+=body*.52;
			VERTEX.x+=side*(1.44-VERTEX.y)*(.09+thrown*.91+afraid*.30);
		}
		VERTEX.yz=spin(a)*(VERTEX.yz-pivot)+pivot;
		NORMAL.yz=spin(a+bend)*NORMAL.yz;
		VERTEX.y+=run*(.028+.064*abs(cos(phase))) + .009*sin(phase*.61);
		float rot=sin(phase)*run*.22;
		if(joint==5.)rot=.15*sin(phase*.54)* (1.-aim) + afraid*.65*sin(phase*.26);
		if(joint>=3. || (joint==0. && VERTEX.y>1.)) {
			VERTEX.xz=spin(rot)*VERTEX.xz;
			NORMAL.xz=spin(rot)*NORMAL.xz;
		}
	}
	if(motor){
		if(UV.y<0.)glow=(mode>.5 && mode<1.5?step(.0,sin(clock*17.+joint))*5.+.18:.0);
		if(UV.y==1.)glow=1.3 + 3.1*INSTANCE_CUSTOM.w;
		if(joint==6.) {
			vec2 p=vec2(.345,side*1.47);
			VERTEX.yz=spin(-phase)*(VERTEX.yz-p)+p;
			NORMAL.yz=spin(-phase)*NORMAL.yz;
		}
		if(joint==7.){metal=.52;glass=1.;}
		else if(joint==9.)metal=.75;
		else if(joint==0.)metal=.36;
		float damage=INSTANCE_CUSTOM.y;
		if (damage>0.) {
			// Impact energy folds the bonnet and bumper, then buckles the
			// cabin. The scorched hull remains usable with telekinesis.
			vec3 p=VERTEX;
			float frontal=smoothstep(.75,2.23,-p.z);
			float rear=smoothstep(.85,2.12,p.z);
			float crush=smoothstep(.14,1.,damage);
			float roof=smoothstep(.77,1.51,p.y);
			float crease=sin(11.9*p.x+7.*p.z)*.053+sin(p.y*17.+p.z*8.)*.043;
			VERTEX.z+=damage*(frontal*(.74-p.x*.1)-rear*.37);
			VERTEX.x+=damage*(frontal*.14+crease*.63);
			VERTEX.y+=damage*(frontal*(.24+crease*2.4)+rear*(crease*1.8+.11));
			VERTEX.y+=crush*(roof*(-.42+.12*p.x+crease*1.82)-.105);
			VERTEX.y=max(.01,VERTEX.y);
			scorch=clamp((damage*(frontal*.72+.2)+crush*.65-crease*1.6),0.,1.);
			if(joint==7.)broken_glass=step(.27,damage);
			glow*=damage>.81 ? 0. : 1.-step(.61,damage)*step(0.,sin(clock*13.1));
		}
	}
}
void fragment() {
	vec3 c=pow(COLOR.rgb,vec3(2.2));
	float fresnel=1.-clamp(dot(NORMAL,VIEW),.0,1.);
	float rim=fresnel*fresnel;
	vec3 reflection=vec3(0.);
	if(pedestrians){
		// Shading stays registered to the articulated mesh as the subject walks.
		float ao=.68+.32*smoothstep(.0,.75,local_p.y);
		float folds=sin(73.*local_p.y+local_p.x*9.+local_p.z*27.);
		if(skin_part<4.5){
			float bunch=exp(-16.*abs(local_p.y-.46))+exp(-19.*abs(local_p.y-1.14));
			ao*=1.+folds*(.033+bunch*.135);
			ao*=1.-.28*smoothstep(.14,.20,abs(local_p.x))*(1.-smoothstep(.16,.31,abs(local_p.x)));
		}else{
			ao*=mix(.76,1.,smoothstep(1.53,1.66,local_p.y));
			ao*=1.-.18*exp(-55.*abs(local_p.y-1.679));
			ao*=1.-.11*smoothstep(.01,.12,local_p.z);
		}
		c*=ao;
		reflection=vec3(.072,.073,.088)*rim;
	}
	if(motor && metal>.26) {
		// A sky gradient, dark tower silhouettes and bright vertical glints.
		vec3 r=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
		float skyline=sin(r.x*14.+r.z*11.+local_p.z*.41)*.085+
			sin(r.x*9.+r.z*23.)*.047+.20;
		float sky=smoothstep(skyline-.035,skyline+.041,r.y);
		float streak=pow(abs(sin(r.z*24.+r.x*9.+local_p.x*.28)),20.);
		vec3 horizon=mix(vec3(.024,.034,.056)+vec3(.033,.044,.058)*streak,vec3(.245,.293,.346),sky);
		float stripe=exp(-18.*abs(r.y-.085));
		horizon+=vec3(.095,.082,.068)*stripe;
		reflection=horizon*(.13+.57*rim+glass*.46+max(0.,metal-.5));
		if(glass>.5){
			c*=.38+smoothstep(.88,1.46,local_p.y)*.65;
			float seal=1.-smoothstep(.89,.935,local_p.y);
			reflection*=1.-seal;
			if (broken_glass>.5) {
				c=mix(c,vec3(.005,.007,.01),.73);
				reflection*=.13;
			}
		}
		else {
			c*=.50+.58*smoothstep(.23,.80,local_p.y);
			c+=c*.24*exp(-28.*abs(local_p.y-.79));
		}
	}
	c=mix(c,vec3(.012,.012,.017),scorch*.97);
	ALBEDO=c;
	ROUGHNESS=clamp(0.72-metal*.83+scorch*.24-glass*.14,.11,.93);
	METALLIC=metal;
	EMISSION=c*glow+reflection*(1.-scorch);
}
"""

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,na:=Vector3.ZERO,nb:=Vector3.ZERO):
	var normal:Vector3=(b-a).cross(c-a).normalized()
	var i:=vertices.size()
	var tri:=a==d
	for v in ([a,b,c] if tri else [a,b,c,d]):
		vertices.append(v)
		colors.append(tint)
		controls.append(tag)
	if tri:
		normals.append_array(PackedVector3Array([normal,normal,normal]))
		indices.append_array(PackedInt32Array([i,i+2,i+1]))
	else:
		var n0:=normal if na==Vector3.ZERO else (normal+na*2.3).normalized()
		var n1:=normal if nb==Vector3.ZERO else (normal+nb*2.3).normalized()
		normals.append_array(PackedVector3Array([n0,n0,n1,n1]))
		indices.append_array(PackedInt32Array([i,i+2,i+1,i,i+3,i+2]))

# Contours are [height, half width, half depth, optional center Z, optional center X].
# Negative segment count generates a bevelled rectangular extrusion.
func loft(color:Color, rows:Array,joint:float=0,seg:int=8,at:=Vector3.ZERO,axes:=Basis.IDENTITY,lit:float=0.0):
	tint=color
	tag=Vector2(joint,lit)
	var ring:Array[Vector2]=[]
	if seg==-12:
		ring=[Vector2(1,.69),Vector2(.972,.87),Vector2(.86,.971),Vector2(.68,1),Vector2(-.68,1),Vector2(-.86,.971),Vector2(-.972,.87),Vector2(-1,.69),Vector2(-1,-.69),Vector2(-.972,-.87),Vector2(-.86,-.971),Vector2(-.68,-1),Vector2(.68,-1),Vector2(.86,-.971),Vector2(.972,-.87),Vector2(1,-.69)]
	elif seg==-8:
		ring=[Vector2(1,.76),Vector2(.80,1),Vector2(-.80,1),Vector2(-1,.76),Vector2(-1,-.76),Vector2(-.80,-1),Vector2(.80,-1),Vector2(1,-.76)]
	elif seg==4:
		ring=[Vector2(1,1),Vector2(-1,1),Vector2(-1,-1),Vector2(1,-1)]
	else:
		for i in range(seg):
			ring.append(Vector2.from_angle(TAU*i/seg))
	var n:=ring.size()
	var prev:Array[Vector3]
	for k in rows.size():
		var row:Array=rows[k]
		var base:=Vector3(row[4] if row.size()>4 else 0.,row[0],row[3] if row.size()>3 else 0.)
		var pts:Array[Vector3]
		for q in ring:
			pts.append(at+axes*(base+Vector3(q.x*row[1],0,q.y*row[2])))
		for i in n:
			var j:=(i+1)%n
			if k>0:
				if seg>4 or seg==-12:
					var n0:=(pts[i]-prev[i]).cross(pts[j]-pts[(i+n-1)%n]).normalized()
					var n1:=(pts[j]-prev[j]).cross(pts[(i+2)%n]-pts[i]).normalized()
					_quad(prev[i],pts[i],pts[j],prev[j],n0,n1)
				else:_quad(prev[i],pts[i],pts[j],prev[j])
			if (k==0 or k==rows.size()-1) and i>0 and j>0:
				var ctr:=pts[0]
				if k==0:
					_quad(ctr,pts[i],pts[j],ctr)
				else:
					_quad(ctr,pts[j],pts[i],ctr)
		prev=pts

func box(col:Color,at:Vector3,s:Vector3,joint:float=0.,lit:float=0.,rx:float=0.):
	loft(col,[[-s.y*.5,s.x*.5,s.z*.5],[s.y*.5,s.x*.5,s.z*.5]],joint,4,at,Basis(Vector3.RIGHT,rx),lit)

func line(col:Color,a:Vector3,b:Vector3,width:float,depth:float,joint:float=0.,lit:float=0.):
	var edge:=b-a
	loft(col,[[0.,width*.5,depth*.5],[edge.length(),width*.5,depth*.5]],joint,4,a,Basis(Quaternion(Vector3.UP,edge.normalized())),lit)

func mesh()->ArrayMesh:
	var a:Array=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=vertices
	a[Mesh.ARRAY_NORMAL]=normals
	a[Mesh.ARRAY_COLOR]=colors
	a[Mesh.ARRAY_TEX_UV]=controls
	a[Mesh.ARRAY_INDEX]=indices
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return m

const BOOT=Color("232329")
const BLACK=Color("121923")
const STRIPE=Color("bec9d3")
const PAPER=Color("eae3d9")
const CHROME=Color("808891")

func citizen(style:int)->ArrayMesh:
	var guard:=style==10
	var skin:=Color(["ac7250","c78667","78432e","e8ad88","e4b499","b7744f","623b2b","774532","ba8557","c98866","a36c54"][style])
	var hair:=Color(["281c16","ac6b43","211820","281c19","cca16f","35251c","150f0a","211c22","96918e","301e21","291e14"][style])
	var coat:=Color(["d38933","7f2535","1d7479","2d475c","c8b7a5","65724e","302f4a","b15434","918d82","40324d","152538"][style])
	var pants:=Color(["3e4654","242230","344457","37343c","6b737f","342f33","423a33","2a3549","302b26","26344b","213245"][style])
	var trim:=Color("ff5941") if guard else coat.lightened(.22)
	var jacket:=style%3==1
	var slim:=style%2==1
	var w:=.91 if slim else 1.0
	var pack:=style in [0,3,4,9]
	var hoodie:=style in [0,3,6,9]
	var cuff:=coat.darkened(.33)
	var sole:=Color("c6bbae") if slim or hoodie else Color("373643")
	for d in [-1,1]:
		var x:float=.091*d
		var side:=Vector3(x,0,0)
		loft(pants,[[.45,.069,.081,-.006],[.53,.075,.088,-.009],[.705,.091,.108,-.004],[.855,.098,.119],[.93,.089,.109]],d,7,side)
		loft(pants,[[.113,.059,.061],[.195,.052,.059,.011],[.343,.073,.081,.017],[.447,.066,.076],[.50,.071,.081,-.006]],d*2,7,side)
		loft(pants.lightened(.085),[[.119,.062,.066],[.154,.061,.064]],d*2,6,side)
		loft(BOOT,[[.024,.071,.144,-.049],[.069,.071,.138,-.055],[.099,.062,.109,-.029],[.155,.062,.071,.011]],d*2,-8,side)
		loft(sole,[[.007,.072,.148,-.047],[.037,.073,.147,-.047]],d*2,-8,side)
		line(sole,Vector3(x-.043,.088,-.127),Vector3(x+.043,.088,-.127),.015,.014,d*2)
		if guard or style==5:
			box(pants.lightened(.10),Vector3(x+.084*d,.68,0),Vector3(.039,.118,.126),d)
			box(BLACK,Vector3(x+.102*d,.72,0),Vector3(.021,.019,.14),d)
		var off:=Vector3(.211*d*w,0,0)
		loft(coat,[[1.132,.053,.058,.016,.023*d],[1.22,.066,.073,.013,.017*d],[1.36,.079,.086,0,.008*d],[1.432,.077,.081],[1.479,.057,.059,0,-.014*d],[1.493,.022,.031,0,-.028*d]],d*3,8,off)
		var full:=jacket or guard or hoodie
		loft(cuff,[[1.137,.061,.068,.013,.023*d],[1.169,.067,.073,.013,.021*d]],d*3,7,off)
		loft(coat if full else skin,[[.915,.036,.042,-.014,.017*d],[.991,.044,.055,-.006,.021*d],[1.082,.058,.065,.003,.024*d],[1.163,.059,.064,.013,.022*d]],d*4,7,off)
		if full:
			loft(cuff,[[.925,.041,.049,-.012,.018*d],[.977,.049,.057,-.008,.021*d]],d*4,7,off)
		var glove:=BLACK if guard else skin
		loft(glove,[[.798,.018,.03,-.051,.011*d],[.834,.033,.051,-.036,.018*d],[.899,.034,.052,-.022,.021*d],[.945,.033,.037,-.017,.017*d]],d*4,7,off)
		line(glove,off+Vector3(.012*d,.902,-.05),off+Vector3(-.004*d,.849,-.089),.023,.029,d*4)
		if guard or jacket:
			loft(trim,[[1.32,.084,.088,0,.008*d],[1.352,.083,.091,0,.009*d]],d*3,7,off)
		if pack:
			line(pants,Vector3(.139*d,1.48,.034),Vector3(.124*d,1.34,-.131),.048,.042)
			line(pants,Vector3(.124*d,1.34,-.131),Vector3(.133*d,1.067,-.094),.034,.03)
			box(STRIPE,Vector3(.128*d,1.266,-.132),Vector3(.041,.025,.024))
		if hoodie or jacket:
			line(cuff,Vector3(.05*d,.994,-.138),Vector3(.143*d,1.106,-.08),.028,.018)
	loft(pants,[[.77,.172,.109],[.96,.183,.133]],0,8)
	loft(coat,[[.751 if jacket else .886,.207*w,.149],[.939,.193*w,.142],[1.085,.161*w,.115],[1.229,.188*w,.129],[1.357,.211*w,.145,-.007],[1.438,.214*w,.118],[1.486,.161*w,.104],[1.51,.086,.081]],0,10)
	loft(coat.darkened(.26),[[.893,.208*w,.152],[.935,.2*w,.151]],0,10)
	loft(skin,[[1.45,.074,.077],[1.6,.076,.08]],0,7)
	if hoodie:
		loft(cuff,[[1.423,.138,.146,.065],[1.522,.153,.128,.077],[1.555,.109,.091,.078]],0,9)
		for d in [-1,1]:
			line(PAPER,Vector3(.041*d,1.486,-.09),Vector3(.062*d,1.271+.031*d,-.154),.009,.011)
			box(BLACK,Vector3(.062*d,1.271+.031*d,-.154),Vector3(.016,.027,.016))
	elif not guard:
		loft(trim,[[1.446,.103,.098],[1.494,.115,.117],[1.512,.097,.096]],0,9)
	if jacket:
		loft(PAPER,[[1.074,.023,.016,-.109],[1.359,.083,.024,-.144],[1.469,.082,.022,-.106]],0,4)
		for d in [-1,1]:
			line(trim,Vector3(.103*d,1.442,-.119),Vector3(.044*d,1.179,-.137),.037,.025)
		for i in 3:
			box(Color("e8c995"),Vector3(.018,.977+i*.062,-.144),Vector3(.015,.016,.011))
	elif guard:
		box(BLACK,Vector3(0,1.26,-.126),Vector3(.32,.36,.098))
		box(trim,Vector3(0,1.359,-.18),Vector3(.21,.028,.018),0,.8)
		box(BLACK,Vector3(0,1.24,.127),Vector3(.31,.36,.089))
		box(trim,Vector3(0,1.36,.179),Vector3(.206,.03,.01),0,1.)
		for i in range(-1,2):
			box(pants,Vector3(i*.096,1.18,-.194),Vector3(.079,.138,.059))
			box(STRIPE,Vector3(i*.096,1.209,-.226),Vector3(.021,.028,.012))
	elif style%3==0:
		line(cuff,Vector3(0,.914,-.149),Vector3(0,1.367,-.155),.011,.012)
		box(STRIPE,Vector3(0,1.361,-.159),Vector3(.019,.038,.014))
	else:
		box(cuff,Vector3(.083,1.302,-.13),Vector3(.089,.084,.015))
		box(trim,Vector3(.082,1.343,-.137),Vector3(.093,.012,.014))
	if pack:
		loft(pants,[[1.017,.129,.065],[1.355,.159,.081],[1.434,.121,.062]],0,-8,Vector3(0,0,.181))
		box(trim,Vector3(0,1.15,.259),Vector3(.167,.081,.021))
	# Tapered jaw, nose, brow, ears, layered hair & occasional winter hats.
	loft(skin,[[1.533,.043,.053,-.067],[1.553,.071,.076,-.051],[1.591,.089,.101,-.029],[1.634,.106,.119,-.014],[1.666,.103,.112,-.015],[1.692,.106,.119,-.011],[1.751,.103,.107],[1.795,.068,.072]],5,12)
	loft(skin.lightened(.06),[[1.611,.018,.016,-.129],[1.621,.017,.018,-.142],[1.676,.009,.014,-.119]],5,6)
	box(skin.darkened(.32),Vector3(0,1.581,-.133),Vector3(.048,.008,.008),5)
	box(skin.lerp(Color("c6786b"),.4),Vector3(0,1.574,-.131),Vector3(.038,.007,.009),5)
	for d in [-1,1]:
		box(PAPER,Vector3(.041*d,1.654,-.119),Vector3(.032,.012,.014),5)
		box(BLACK,Vector3(.038*d,1.654,-.128),Vector3(.013,.016,.006),5)
		line(hair,Vector3(.018*d,1.673,-.131),Vector3(.064*d,1.681,-.109),.01,.012,5)
		loft(skin,[[1.599,.009,.011],[1.638,.017,.022],[1.66,.013,.018]],5,6,Vector3(.101*d,0,-.001))
		if style in [0,5,8]:
			loft(Color("19283a"),[[1.629,.032,.009,-.132],[1.651,.042,.011,-.132],[1.673,.039,.01,-.132]],5,6,Vector3(.047*d,0,0))
			line(CHROME,Vector3(.083*d,1.662,-.132),Vector3(.109*d,1.649,-.01),.009,.009,5)
		if slim:
			line(hair,Vector3(.087*d,1.724,-.071),Vector3(.107*d,1.568,-.051),.027,.039,5)
	loft(hair,[[1.594,.087,.059,.066],[1.68,.112,.095,.032],[1.721,.119,.127,-.003],[1.774,.106,.107],[1.818,.049,.051]],5,10)
	if style in [0,5,8]:
		box(CHROME,Vector3(0,1.66,-.134),Vector3(.045,.009,.009),5)
	if guard:
		loft(BLACK,[[1.657,.146,.15],[1.77,.139,.151],[1.831,.079,.092]],5,9)
		box(trim,Vector3(0,1.689,-.136),Vector3(.184,.054,.038),5,.8)
	elif style%4==0:
		loft(trim,[[1.707,.132,.149],[1.787,.124,.139],[1.851,.065,.073]],5,9)
		box(trim,Vector3(0,1.721,-.152),Vector3(.19,.021,.13),5)
	elif style in [3,7]:
		loft(hair,[[1.531,.043,.047,.181],[1.698,.055,.067,.146],[1.783,.049,.058,.089]],5,8)
		loft(trim,[[1.707,.055,.073,.133],[1.731,.051,.068,.115]],5,8)
	elif slim:
		loft(hair,[[1.407,.104,.052,.141],[1.523,.123,.079,.094],[1.667,.117,.091,.062],[1.759,.109,.094,.04]],5,9)
	else:
		loft(hair.lightened(.056),[[1.715,.078,.066,-.076,.01],[1.772,.099,.09,-.053,.012],[1.807,.054,.063,-.01]],5,8)
	return mesh()

func car(style:int)->ArrayMesh:
	var taxi:=style==1
	var cop:=style==6
	var suv:=style in [3,5,6]
	var coupe:=style in [2,4]
	var paint:=Color(["385878","e5a52a","962935","b9c7cd","327266","3e4446","21344a"][style])
	var glass:=Color("233c4f")
	var hi:=paint.lightened(.116)
	var dark:=paint.darkened(.49)
	var h:=1.77 if suv else (1.317 if coupe else 1.471)
	var back:=1.94 if suv else (1.07 if coupe else 1.32)
	loft(BLACK,[[.165,.805,2.027],[.235,.914,2.164],[.449,.956,2.188]],0,-12)
	loft(paint,[[.288,.921,2.159],[.41,.961,2.222],[.652,.984,2.261],[.785,.977,2.216,.008],[.84,.968,2.152,.042],[.906,.915,2.043,.094]],0,-12)
	loft(glass,[[.864,.941,1.52,.13],[h-.106,.752,back*.696,.296],[h-.067,.713,back*.657,.308]],7,-12)
	loft(hi,[[h-.102,.769,back*.706,.307],[h-.044,.743,back*.688,.312],[h-.008,.652,back*.616,.321],[h,.542,back*.512,.329]],0,-12)
	# Sloping hood with an inset raised panel and contrasting trunk lid.
	loft(paint,[[.855,.826,.456,-1.636],[.916,.793,.373,-1.562],[.949,.629,.283,-1.547]],0,-12)
	loft(hi,[[.868,.829,.299,1.863],[.927,.776,.244,1.845]],0,-12)
	if coupe:
		loft(dark,[[.944,.786,.097,2.047],[.993,.862,.094,2.103]],0,-8)
		for d in [-1,1]:box(BLACK,Vector3(.54*d,.925,2.04),Vector3(.061,.106,.112))
	# Belt trim, pillars and mirrors.
	for d in [-1,1]:
		line(hi,Vector3(d*.493,.936,-1.928),Vector3(d*.671,.967,-1.366),.022,.027)
		box(hi,Vector3(.964*d,.818,0),Vector3(.031,.031,3.261))
		box(CHROME,Vector3(.92*d,.907,.123),Vector3(.036,.029,2.251),9)
		box(BLACK,Vector3(.961*d,.367,0),Vector3(.056,.122,2.143))
		box(hi,Vector3(.993*d,.414,0),Vector3(.013,.021,2.189))
		box(dark,Vector3(.979*d,.596,.018),Vector3(.016,.015,1.983))
		for z in [-.932,.181,.923]:
			if coupe and z==.181:continue
			line(dark,Vector3(.981*d,.414,z),Vector3(.989*d,.799,z-.016),.013,.012)
		# Tapered wing mirrors and daylight indicators.
		loft(BLACK,[[.912,.091,.061],[1.012,.143,.079]],0,-8,Vector3(.991*d,0,-.866))
		loft(hi,[[.974,.109,.109],[1.053,.142,.101],[1.092,.101,.07]],0,-8,Vector3(1.045*d,0,-.859))
		box(Color("9bc1d8"),Vector3(1.042*d,1.032,-.761),Vector3(.219,.069,.024),7)
		box(Color("ffd6a9"),Vector3(1.057*d,1.01,-.963),Vector3(.149,.018,.014),0,1.7)
		for z in [-.094,.938]:
			if coupe and z>.5:continue
			box(dark,Vector3(.984*d,.743,z-.118),Vector3(.019,.059,.195))
			box(STRIPE,Vector3(1.*d,.761,z-.118),Vector3(.027,.032,.166),9)
		for p in [0,1,2]:
			var base_z:float=[.191,1.308,-1.092][p]
			var top_z:float=[.194,.301+back*.542,.298-back*.539][p]
			loft(BLACK if p==0 else paint,[[.89,.035,.068,base_z,.912*d],[h-.087,.038,.066,top_z,.728*d]],0,4)
		if suv:
			box(BLACK,Vector3(.593*d,h+.021,.284),Vector3(.075,.061,2.271))
			box(CHROME,Vector3(.593*d,h+.059,.284),Vector3(.081,.031,2.24),9)
		if cop:
			box(PAPER,Vector3(.972*d,.636,-.063),Vector3(.024,.356,1.817))
			for stripe in range(4):
				box(paint,Vector3(.987*d,.62,-.258+stripe*.135),Vector3(.02,.147,.059))
		elif taxi:
			for stripe in range(12):
				box(BLACK,Vector3(.982*d,.681+stripe%2*.085,-.82+stripe*.142),Vector3(.02,.085,.145))
		loft(BLACK,[[.581,.181,.111],[.74,.211,.116],[.782,.129,.085]],0,-8,Vector3(.642*d,0,-2.152))
		box(Color("cbe8fc"),Vector3(.62*d,.734,-2.268),Vector3(.324,.041,.029),0,3.1)
		for pin in [-1,1]:
			loft(Color("f2fbff"),[[.0,.039,.039],[.022,.043,.043]],0,7,Vector3((.628+.071*pin)*d,.662,-2.255),Basis(Vector3.RIGHT,-PI*.5),4.2)
		box(Color("ffb238"),Vector3(.822*d,.697,-2.23),Vector3(.05,.104,.045),0,2.4)
		box(BLACK,Vector3(.611*d,.409,-2.207),Vector3(.351,.119,.086))
		box(Color("c7e6f7"),Vector3(.623*d,.402,-2.255),Vector3(.168,.037,.016),0,1.7)
		box(Color("6a151f"),Vector3(.576*d,.699,2.237),Vector3(.451,.169,.061))
		box(Color("ff373f"),Vector3(.576*d,.749,2.271),Vector3(.392,.047,.038),0,1.)
		box(Color("ff373f"),Vector3(.699*d,.661,2.269),Vector3(.141,.042,.036),0,1.)
		box(Color("e6fafc"),Vector3(.491*d,.681,2.27),Vector3(.136,.044,.015),0,.46)
		box(CHROME,Vector3(.639*d,.218,2.142),Vector3(.217,.117,.112),9)
		box(BLACK,Vector3(.639*d,.218,2.204),Vector3(.167,.083,.013))
		for end in [-1,1]:
			var here:=Vector3(d*.931,.345,end*1.47)
			var rot:=Basis(Vector3.FORWARD,d*PI/2.)
			# Wheel-well shadow and a narrow painted fender following the arch.
			loft(BLACK,[[.021,.34,.34],[.075,.348,.348]],0,12,here+Vector3.UP*.04,rot)
			for j in range(7):
				var t:=j*PI/7.
				var t2:=(j+1)*PI/7.
				line(dark if suv else hi,here+Vector3(.081*d,sin(t)*.403,cos(t)*.403),here+Vector3(.081*d,sin(t2)*.403,cos(t2)*.403),.042,.047)
			loft(Color("15141a"),[[-.138,.309,.309],[.065,.345,.345],[.121,.332,.332],[.131,.27,.27]],0,14,here,rot)
			loft(CHROME,[[.125,.248,.248],[.142,.226,.226]],9,12,here,rot)
			loft(BLACK,[[.135,.197,.197],[.145,.197,.197]],0,12,here,rot)
			var spokes:=4 if suv else 3
			for spoke in range(spokes):
				box(STRIPE,here+Vector3(.151*d,0,0),Vector3(.019,.412,.034),6*end,0,spoke*PI/spokes)
			loft(CHROME,[[.145,.069,.069],[.173,.051,.051]],9,8,here,rot)
	loft(BLACK,[[.494,.366,.052],[.705,.436,.057],[.772,.362,.044]],0,-8,Vector3(0,0,-2.226))
	for y in [.54,.616,.692]:
		box(CHROME,Vector3(0,y,-2.283),Vector3(.761,.015,.02),9)
	box(CHROME,Vector3(0,.657,-2.297),Vector3(.126,.11,.028),9)
	box(BLACK,Vector3(0,.651,-2.318),Vector3(.082,.057,.017))
	box(BLACK,Vector3(0,.377,-2.231),Vector3(.797,.102,.035))
	box(CHROME,Vector3(0,.315,-2.224),Vector3(1.523,.022,.036),9)
	box(dark,Vector3(0,.543,2.25),Vector3(.523,.195,.026))
	box(PAPER,Vector3(0,.55,2.267),Vector3(.463,.157,.024))
	for i in 6:box(BLACK,Vector3(-.148+i*.061,.541,2.282),Vector3(.023,.068,.011))
	box(CHROME,Vector3(0,.381,2.216),Vector3(1.564,.043,.049),9)
	if taxi:
		box(Color("ffd172"),Vector3(0,h+.093,.1),Vector3(.713,.202,.269),0,.9)
		for x in range(4):
			box(BLACK,Vector3(-.155+x*.108,h+.096,-.043),Vector3(.07,.109,.024))
	elif cop:
		box(BLACK,Vector3(0,h+.06,0),Vector3(1.24,.112,.312))
		box(Color("ff313b"),Vector3(.309,h+.16,0),Vector3(.57,.121,.301),8,-1.)
		box(Color("3b76ff"),Vector3(-.309,h+.16,0),Vector3(.57,.126,.301),11,-1.)
	return mesh()

func furniture(style:int)->ArrayMesh:
	var steel:=Color("33444b")
	var wood:=Color("a56a45")
	match style:
		0: # Slatted street bench
			for x in [-.83,.83]:
				box(steel,Vector3(x,.247,0),Vector3(.101,.494,.452))
				box(steel,Vector3(x,.704,.245),Vector3(.084,.679,.102))
				box(steel,Vector3(x,.592,0),Vector3(.087,.216,.082))
				box(steel,Vector3(x,.676,0),Vector3(.091,.067,.564))
			for i in range(4):
				box(wood,Vector3(0,.475,-.218+i*.138),Vector3(1.906,.063,.115))
			for i in range(3):
				box(wood,Vector3(0,.665+i*.141,.19),Vector3(1.905,.114,.068))
		1: # Blue mail box
			for i in [-1,1]:
				box(steel,Vector3(.233*i,.194,0),Vector3(.097,.38,.393))
			var blue:=Color("28678e")
			loft(blue,[[.276,.347,.274],[1.08,.347,.274],[1.23,.346,.223],[1.311,.342,.124]],0,4)
			box(BLACK,Vector3(0,1.029,-.272),Vector3(.514,.129,.043))
			box(STRIPE,Vector3(0,.925,-.289),Vector3(.483,.027,.061))
			box(PAPER,Vector3(0,.66,-.278),Vector3(.244,.17,.012))
			for i in range(3):
				box(blue,Vector3(0,.627+.031*i,-.29),Vector3(.135,.012,.01))
		2: # Fire hydrant
			var red:=Color("b73b2d")
			loft(red,[[.007,.212,.212],[.105,.197,.197],[.148,.15,.15],[.698,.15,.15],[.756,.194,.194],[.794,.185,.185],[.892,.081,.081]],0,9)
			loft(CHROME,[[.867,.058,.058],[.964,.058,.058]],0,6)
			loft(red,[[-.241,.098,.098],[.241,.098,.098]],0,8,Vector3(0,.574,0),Basis(Vector3.FORWARD,PI/2.))
			loft(CHROME,[[.107,.127,.127],[.201,.114,.114]],0,8,Vector3(0,.475,0),Basis(Vector3.RIGHT,-PI/2.))
		3: # Waste bin
			loft(steel,[[.017,.306,.306],[.878,.324,.324]],0,10)
			for i in 10:
				var a:=i*TAU/10.
				box(BLACK,Vector3(cos(a)*.31,.47,sin(a)*.31),Vector3(.035,.68,.042))
			loft(CHROME,[[.85,.34,.34],[.949,.357,.357]],0,10)
			loft(BLACK,[[.95,.25,.25],[.955,.25,.25]],0,10)
		4: # Backlit bus route map
			box(steel,Vector3(0,.06,0),Vector3(1.09,.12,.523))
			box(steel,Vector3(0,1.24,0),Vector3(.957,2.445,.246))
			box(Color("bfdadb"),Vector3(0,1.323,0),Vector3(.818,2.086,.256),0,.42)
			box(Color("116683"),Vector3(0,2.167,0),Vector3(.82,.366,.27))
			for i in 3:
				box(PAPER,Vector3(-.224+i*.153,2.166,0),Vector3(.111,.154,.299),0,.5)
				box([Color("a44247"),Color("41949a"),Color("ad7a4f")][i],Vector3(-.262+i*.254,1.201,0),Vector3(.044,1.29,.263))
				for j in 5:
					box(steel,Vector3(-.241+i*.254,.655+j*.273,0),Vector3(.086,.042,.269))
	return mesh()

