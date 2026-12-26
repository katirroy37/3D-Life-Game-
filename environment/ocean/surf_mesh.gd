extends RefCounted
## Worker-local, conforming refinement. Only split an edge if BOTH ends are near shore.
## Adjacent triangles and adjacent tiles agree, including their shared midpoints.
const Cfg = preload("res://environment/world_10km_config.gd")

var vertices: PackedVector3Array
var normals: PackedVector3Array
var uvs: PackedVector2Array
var _origin: Vector3
var _midpoints := {}

func _init(origin: Vector3, v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array) -> void:
	_origin = origin
	vertices = v
	normals = n
	uvs = uv

func _mid(a: int, b: int) -> int:
	var key := Vector2i(mini(a,b), maxi(a,b))
	if _midpoints.has(key):
		return _midpoints[key]
	var p := (vertices[a] + vertices[b]) * 0.5
	var idx := vertices.size()
	vertices.append(p)
	normals.append(Vector3.UP)
	uvs.append(Vector2(-Cfg.ocean_signed_distance(p.x+_origin.x,p.z+_origin.z),0.0))
	_midpoints[key] = idx
	return idx

func refine(indices: PackedInt32Array, band: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(0,indices.size(),3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var x := uvs[a].x < band
		var y := uvs[b].x < band
		var z := uvs[c].x < band
		if x and y and z:
			var ab := _mid(a,b)
			var bc := _mid(b,c)
			var ca := _mid(c,a)
			out.append_array([a,ab,ca, ab,b,bc, ca,bc,c, ab,bc,ca])
		elif x and y:
			var m := _mid(a,b)
			out.append_array([a,m,c, m,b,c])
		elif y and z:
			var m := _mid(b,c)
			out.append_array([b,m,a, m,c,a])
		elif z and x:
			var m := _mid(c,a)
			out.append_array([c,m,b, m,a,b])
		else:
			out.append(a)
			out.append(b)
			out.append(c)
	return out
