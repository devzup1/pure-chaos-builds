extends Node3D
## Sample actual Starlake roof edges and window bays in the current
## camera's local coordinates. Damage and the simulation stay untouched.
var fires:Array[Vector4]=[]
var rng:=RandomNumberGenerator.new()
var _cand:Array[Vector4]=[]

func source(p:Vector3,width:float):
	p=global_basis.transposed()*p
	var dist:=-p.z
	if dist<19. or dist>507. or absf(p.x)>dist*.83 or p.y/dist> .26 or p.y/dist< -.61:return
	var sx:=.5+p.x/(dist*1.4)
	var sy:=.32-p.y/(dist*.8)
	var dim:=1.
	if sx<.305 and sy<.53:dim=.35
	var w:=minf(width*dim,dist*.093)
	if w/dist<.0056:return
	_cand.append(Vector4(p.x,p.y,p.z,w))

func build(city):
	rng.seed=547691
	var camera:=global_position
	for building in city.buildings:
		var center:Vector2=building.rect.get_center()
		var rel:=global_basis.transposed()*Vector3(center.x-camera.x,0.,center.y-camera.z)
		if rel.z> -12. or rel.z< -522. or absf(rel.x)> -rel.z*.86+28.:continue
		var flaring:=rng.randf()>.067
		for s in building.shells:
			if s.style==3:continue
			var box:AABB=s.box
			var local:=box.get_center()-camera
			var half:=box.size*.5
			var top:Vector3=local+Vector3.UP*half.y
			var count:=clampi(roundi(half.x*.29),2,5) if flaring else 1
			var shift:=rng.randf_range(-.54,.54)
			for k in count:
				var t:=clampf(shift+.35*(k-count*.5),-.86,.86)
				var edge:=sqrt(maxf(.0,1.-t*t)) if s.round_tower else 1.
				var p:=top+Vector3(half.x*t,.36,half.z*edge*rng.randf_range(.44,.91))
				source(p,rng.randf_range(.34,.78)*half.x+1.6)
			if not flaring:continue
			# Runs of burning rooms on each side facing the viewer. The
			# visible face depends on this particular block and viewpoint.
			if half.y>6. and not s.round_tower:
				for side in [true,false]:
					var normal:=Vector3(-signf(local.x),0.,0.) if side else Vector3(0.,0.,-signf(local.z))
					var across:=Vector3.BACK if side else Vector3.RIGHT
					var radius:=half.z if side else half.x
					var offset:=half.x if side else half.z
					if absf(normal.dot(local))<offset+.4:continue
					var floor_y:=3.3*rng.randi_range(0,s.storeys()-1)-half.y+.85
					var center_line:=local+normal*(offset+.52)+Vector3.UP*floor_y+across*rng.randf_range(-.24,.24)*radius
					for t in [-.58,-.24,.12,.54]:
						source(center_line+across*t*radius,rng.randf_range(4.2,9.3))
			for j in clampi(roundi(half.y*.3),2,11):
				var floor_index:=rng.randi_range(0,maxi(0,s.storeys()-1))
				var y:=1.07+3.3*floor_index-half.y
				var w:=rng.randf_range(3.,8.3)
				var side:=rng.randf()<.47 and absf(local.x)>half.x
				var n:=Vector3(-signf(local.x),0.,0.) if side else Vector3(0,0,-signf(local.z))
				var along:=Vector3.BACK if side else Vector3.RIGHT
				var run:=half.z if side else half.x
				var offset:=rng.randf_range(-.7,.7)*run
				for k in (2 if rng.randf()>.46 else 1):
					var x:=clampf(offset+k*3.,-run*.91,run*.91)
					var edge:=sqrt(maxf(0.,1.-x*x/(run*run))) if s.round_tower else 1.
					var point:=local+along*x+Vector3.UP*y+n*((half.x if side else half.z)*edge+.38)
					point.z+=.22
					source(point,minf(w*rng.randf_range(.81,1.18),run*.77))
	# Bands of fire along the avenues below the towers.
	for z in range(-300,301,60):
		for x in range(-300,301,60):
			for i in 3:
				var road:=Vector3(x+rng.randf_range(-4.8,4.8),.13,z+rng.randf_range(-29.,29.))
				source(road-camera,rng.randf_range(3.6,9.4))
	# A broken fire line through the trees in Meridian Square below.
	for p in [Vector3(15.,.14,19.),Vector3(24.,.12,18.),Vector3(45.,.1,27.),Vector3(21.,.08,41.),Vector3(28.,.09,47.)]:
		source(p-camera,11.4)
	_cand.sort_custom(func(a:Vector4,b:Vector4):return a.w/(-a.z)>b.w/(-b.z))
	# Limit overdraw and avoid filling a single roof with duplicate quads.
	var cells:={}
	for v in _cand:
		var cell:=Vector2i(floori(v.x/-v.z*23.),floori(v.y/-v.z*28.))
		var count:int=cells.get(cell,0)
		if count>=2:continue
		cells[cell]=count+1
		fires.append(v)
		if fires.size()==326:break
	_cand.clear()

