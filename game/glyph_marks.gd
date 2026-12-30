extends RefCounted

# Each contour uses the same 28-unit grid. Compile the paths once at startup.
const STROKES={
	"cast":[[-12,10,-5,3],[-6,12,-2,8],[-12,4,-10,2]],
	"shield":[[0,-12,10,-8,9,1,6,7,0,12,-6,7,-9,1,-10,-8,0,-12],[-6,-6,0,-8,6,-6]],
	"lift":[[-12,0,-10,6,-4,10,4,10,10,6,12,0],[-10,6,-6,3,0,5,6,3,10,6],[0,-12,6,-6,0,0,-6,-6,0,-12]],
	"push":[[-6,-6,-12,0,-6,6],[6,-6,12,0,6,6],[-8,0,-12,0],[8,0,12,0]],
	"heavy":[[-12,10,-7,5,-12,1,-4,-2,-5,-7,0,-5,3,-12,7,-6,12,-6,9,-1,12,4,5,4,3,11,-2,6,-6,11]],
	"blink":[[-10,-7,-3,0,-10,7],[-2,-9,7,0,-2,9],[7,-6,12,0,7,6]],
	"flight":[[-2,10,-6,3,-12,-9,-2,-5,0,2,2,-5,12,-9,6,3,2,10],[-9,-2,-4,0],[9,-2,4,0],[-6,4,-3,5],[6,4,3,5]],
	"walk":[[-9,11,-3,6,0,-5,-6,-2,-8,2],[0,-5,4,0,9,1],[-1,1,4,5,6,11]],
	"wheel":[[0,-12,10,-6,10,6,0,12,-10,6,-10,-6,0,-12],[0,-12,10,6,-10,6,0,-12],[-10,-6,10,-6,0,12,-10,-6]],
	"punch":[[-8,12,-9,5,-12,1,-11,-5,-8,-5,-8,-9,-4,-9,-4,-11,0,-11,0,-10,4,-10,4,-8,9,-8,10,3,6,8,6,12],[-10,-4,1,-3,2,0,-3,2],[-4,-9,-4,-5],[0,-10,0,-5],[4,-8,4,-4]],
	"detonate":[[0,-13,2.6,-6,9,-9,6.4,-2.6,13,0,6.4,2.6,9,9,2.6,6,0,13,-2.6,6,-9,9,-6.4,2.6,-13,0,-6.4,-2.6,-9,-9,-2.6,-6,0,-13]],
	"exit":[[-2,-11,9,-11,9,11,-2,11],[-11,0,4,0],[-5,-6,-11,0,-5,6]],
	"move":[[-4,-7,0,-11,4,-7],[7,-4,11,0,7,4],[-4,7,0,11,4,7],[-7,-4,-11,0,-7,4]],
	"mind":[[-13,0,-8,-4,-4,-6,0,-6.5,4,-6,8,-4,13,0,8,4,4,6,0,6.5,-4,6,-8,4,-13,0],[0,-9,0,-12],[-7,-8,-9,-11],[7,-8,9,-11],[0,9,0,12]],
	"matter":[[0,-12,10,-6,10,6,0,12,-10,6,-10,-6,0,-12],[10,-6,0,0,-10,-6],[0,0,0,12],[-5,-3,5,-9],[-5,-3,-5,9],[5,-3,5,9]],
	"gravity":[[-13,6,11,-5],[-7,-7,-3,-9,2,-9,7,-7,10,-2],[7,7,3,9,-2,9,-7,7,-10,2]],
	"tempest":[[-12,1,-11,-4,-6,-6,-3,-10,1,-10],[10,-4,12,-1,12,3,9,6,5,6],[-11,5,-8,5]],
	"reality":[[0,-13,11,0,0,13,-11,0,0,-13],[-4,-8,-12,-8,-12,-4],[4,8,12,8,12,4]],
	"awakening":[[-12,-9,-10,2,-4,5,0,11,4,5,10,2,12,-9,7,-2,3,0,0,4,-3,0,-7,-2,-12,-9],[-5,-5,-6,-10],[5,-5,6,-10]]
}
const SOLIDS={
	"cast":[[11,-11,6,1,-5,5,-1,-6]],"shield":[[0,-4,3,0,0,6,-3,0]],
	"gravity":[[-4,-1,-2,-4,2,-4,4,-1,4,1,2,4,-2,4,-4,1]],
	"tempest":[[4,-12,9,-12,3,-2,8,-2,-5,13,-1,2,-6,2]],
	"reality":[[-1,-8,4,-2,0,1,3,5,-1,8,-5,2,0,-2,-3,-5]]
}
const SCHOOLS=["mind","matter","gravity","tempest","reality","awakening"]
var lines={}
var solids={}
var u

func setup(canvas):
	u=canvas
	bake(STROKES,lines)
	bake(SOLIDS,solids)

func bake(data,out):
	for name_ in data:
		var paths=[]
		for raw in data[name_]:
			var pts=PackedVector2Array()
			for j in range(0,raw.size(),2):pts.append(Vector2(raw[j],raw[j+1]))
			paths.append(pts)
		out[name_]=paths

func draw(name_:String,c:Vector2,r:float,color:Color):
	var scale=r/13.
	var ink=1.62 if r<22. else 1.05
	u.draw_set_transform(u.offset+c*u.ratio,0.,Vector2.ONE*(scale*u.ratio))
	for path in lines[name_]:u.draw_polyline(path,color,ink,true)
	if solids.has(name_):
		for path in solids[name_]:u.draw_colored_polygon(path,color)
	match name_:
		"mind":
			u.draw_arc(Vector2.ZERO,4.,0.,TAU,28,color,ink,true)
			u.draw_circle(Vector2.ZERO,1.6,color,true,-1.,true)
		"gravity":u.draw_circle(Vector2(9,-4),2.2,color,true,-1.,true)
		"walk":u.draw_circle(Vector2(1.2,-9.4),2.85,color,true,-1.,true)
		"detonate":u.star(Vector2.ZERO,4.4,color)
		"heavy":u.star(Vector2(.8,-.7),4.7,color)
		"awakening":u.star(Vector2(0,-6),5.,color)
		"push":
			u.draw_arc(Vector2.ZERO,4.,0.,TAU,24,color,ink,true)
			for side in [-1,1]:u.kite(Vector2(0,10*side),2.,color,true)
		"move":u.kite(Vector2.ZERO,3.,color,true)
		"cast":u.star(Vector2(-8,-7),3.,color)
	u.draw_set_transform(u.offset,0.,Vector2.ONE*u.ratio)
