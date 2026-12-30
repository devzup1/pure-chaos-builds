extends RefCounted
## Only the 2.10 title and standing idle loops use 24-column samples.
## The gameplay bank has a different bind pose and stores hips in body heights.
const RATE:=60.
const LENGTH:=720
const PARTS:=21
const STRIDE:=24*4
var q:Array[Quaternion]=[]
var hip:=Vector3.ZERO
var grip:=[Vector4.ZERO,Vector4.ZERO]
var face:=0.
var _rows:PackedFloat32Array

func _init():
	var img:Image=load("res://assets/hero_rest.res").duplicate()
	img.convert(Image.FORMAT_RGBAF)
	_rows=img.get_data().to_float32_array()
	q.resize(PARTS)
	q.fill(Quaternion.IDENTITY)

func _quat(i:int)->Quaternion:
	return Quaternion(_rows[i],_rows[i+1],_rows[i+2],_rows[i+3]).normalized()

func _vec(i:int)->Vector4:
	return Vector4(_rows[i],_rows[i+1],_rows[i+2],_rows[i+3])

func sample(seconds:float,title:bool):
	var offset:=LENGTH if title else 0
	var frame:=fposmod(seconds*RATE,LENGTH)
	var f:=mini(int(frame),LENGTH-1)
	var u:=frame-f
	var a:=(offset+f)*STRIDE
	var b:=(offset+(f+1)%LENGTH)*STRIDE
	for i in PARTS:q[i]=_quat(a+i*4).slerp(_quat(b+i*4),u)
	a+=PARTS*4
	b+=PARTS*4
	var h:=_vec(a).lerp(_vec(b),u)
	hip=Vector3(h.x,h.y,h.z)
	for side in 2:
		var col:=(side+1)*4
		grip[side]=_vec(a+col).lerp(_vec(b+col),u)
	face=1. if title else .55

