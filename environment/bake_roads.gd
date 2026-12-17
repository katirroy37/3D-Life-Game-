extends SceneTree
# Offline pass over the original Blender street and the exported bridge circuit.
# Run with --headless --script res://environment/bake_roads.gd.
const DIR := "res://environment/assets/river/"
var points := PackedVector3Array()
var distance := PackedFloat32Array()
var laterals := PackedVector3Array()

func _init():
	var old: ArrayMesh = load(DIR+"OldMountainRoad.res")
	var lane := old.surface_get_arrays(1)
	var vertices: PackedVector3Array = lane[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = lane[Mesh.ARRAY_INDEX]
	# Each Blender quad starts with the two sides of the same cross-section.
	for j in range(0,idx.size(),6):
		var a := vertices[idx[j]]
		var b := vertices[idx[j+2]]
		assert(absf(a.distance_to(b)-5.1) < 0.01)
		points.append((a+b)*0.5)
	var join := points.size()
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR+"route.json"))
	for p in data.route:
		var sample := Vector3(p[0],p[1],p[2])
		# Keep both carriageways centred between the raised footpaths.
		for center in [Vector2(140,-182.318),Vector2(-230,-187.699)]:
			var dz := absf(sample.z-center.y)
			if absf(sample.x-center.x)<2.0 and dz<42.0:
				sample.x=lerpf(center.x,sample.x,smoothstep(31.0,42.0,dz))
		points.append(sample)
	points[0] = points[-1]
	var length := 0.0
	for i in points.size():
		var prev := points[i-1] if i>0 else points[-2]
		var next := points[i+1] if i<points.size()-1 else points[1]
		var t := (points[i]-prev).normalized()+(next-points[i]).normalized()
		laterals.append(Vector3(-t.z,0,t.x).normalized())
		if i>0: length += points[i].distance_to(prev)
		distance.append(length)
	# Fit an integer number of paint repeats to the closed loop.
	for i in distance.size(): distance[i] *= roundf(length/8.0)*8.0/length

	var village := ArrayMesh.new()
	var shoulder := strip(0,join,true)
	# Keep the parking bay and drain from the original soil surface.
	var soil := old.surface_get_arrays(0)
	var first_parking := idx.size()*3
	assert(soil[Mesh.ARRAY_INDEX].size()==first_parking+72)
	var shift: int = shoulder[Mesh.ARRAY_VERTEX].size()
	for j in range(first_parking,soil[Mesh.ARRAY_INDEX].size()):
		var k: int = soil[Mesh.ARRAY_INDEX][j]
		shoulder[Mesh.ARRAY_VERTEX].append(soil[Mesh.ARRAY_VERTEX][k])
		shoulder[Mesh.ARRAY_NORMAL].append(soil[Mesh.ARRAY_NORMAL][k])
		shoulder[Mesh.ARRAY_TEX_UV].append(Vector2.ZERO)
		shoulder[Mesh.ARRAY_INDEX].append(shift+j-first_parking)
	add_surface(village,shoulder,load("res://environment/gravel.tres"))
	add_surface(village,strip(0,join,false),load("res://environment/asphalt.tres"))
	for i in range(2,old.get_surface_count()):
		add_surface(village,old.surface_get_arrays(i),old.surface_get_material(i))
	save_mesh(village,"VillageLane")
	var loop := ArrayMesh.new()
	add_surface(loop,strip(join,points.size()-1,false),load("res://environment/asphalt.tres"))
	save_mesh(loop,"RiverLane")
	var edges := ArrayMesh.new()
	add_surface(edges,strip(join,points.size()-1,true),load("res://environment/gravel.tres"))
	save_mesh(edges,"GravelEdges",false)
	fit_terrain(join)
	print("Road length ",length," m, ",points.size()," cross-sections")
	quit()

func strip(start:int, finish:int, gravel:bool) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Shoulders meet the pavement exactly, then fall away to the ground.
	var offsets := [-3.65,-3.55,-2.55,2.55,3.55,3.65] if gravel else [-2.55,2.55]
	var drops := [0.85,0.05,0.0,0.0,0.05,0.85] if gravel else [0.0,0.0]
	var stride := offsets.size()
	for i in range(start,finish+1):
		var deck := (absf(points[i].x-140.0)<4.0 and absf(points[i].z+182.318)<32.0) or (absf(points[i].x+230.0)<4.0 and absf(points[i].z+187.699)<32.0)
		for j in stride:
			st.set_uv(Vector2(offsets[j],distance[i]))
			var lateral: float = clampf(offsets[j],-3.0,3.0) if deck else offsets[j]
			var drop: float = minf(drops[j],.12) if deck else drops[j]
			st.add_vertex(points[i]+laterals[i]*lateral-Vector3.UP*drop)
			if i==start or j==0 or (gravel and j==3):continue
			var k := (i-start-1)*stride+j-1
			for index in [k,k+stride,k+1,k+1,k+stride,k+stride+1]:st.add_index(index)
	st.generate_normals()
	return st.commit_to_arrays()

func fit_terrain(join:int):
	var base: ArrayMesh = load(DIR+"ExtendedLandscape.res")
	var a := base.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	# Only grade the old road corridor. Leave the river bed and existing ramps alone.
	var grid := {}
	for i in range(points.size()-1):
		if i>=join+15 and i<points.size()-16:continue
		var p := points[i]
		var cell := Vector2i(floori(p.x/10),floori(p.z/10))
		for x in range(cell.x-1,cell.x+2):
			for z in range(cell.y-1,cell.y+2):
				var key := Vector2i(x,z)
				if not grid.has(key):grid[key]=[]
				grid[key].append(i)
	for k in v.size():
		var p := Vector2(v[k].x,v[k].z)
		var key := Vector2i(floori(p.x/10),floori(p.y/10))
		if not grid.has(key):continue
		var nearest := 8.0
		var height := v[k].y
		for i in grid[key]:
			var start := Vector2(points[i].x,points[i].z)
			var delta := Vector2(points[i+1].x,points[i+1].z)-start
			var t := clampf((p-start).dot(delta)/delta.length_squared(),0.0,1.0)
			var d := p.distance_to(start+t*delta)
			if d<nearest:
				nearest=d
				height=lerpf(points[i].y,points[i+1].y,t)
		var clearance := lerpf(0.09,0.30,smoothstep(0.5,5.0,height))
		var target := height-clearance
		if height<0.5 or p.x>136.0 or p.x< -155.0: target=minf(target,v[k].y)
		v[k].y=lerpf(target,v[k].y,smoothstep(4.8,8.0,nearest))
	a[Mesh.ARRAY_VERTEX]=v
	var st := SurfaceTool.new()
	st.create_from_arrays(a,Mesh.PRIMITIVE_TRIANGLES)
	st.generate_normals()
	var result := st.commit()
	result.surface_set_material(0,base.surface_get_material(0))
	save_mesh(result,"GradedLandscape")

func add_surface(mesh:ArrayMesh,arrays:Array,material:Material):
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(mesh.get_surface_count()-1,material)

func save_mesh(mesh:ArrayMesh,label:String,collision:=true):
	var err := ResourceSaver.save(mesh,DIR+label+".res",ResourceSaver.FLAG_COMPRESS)
	assert(err==OK)
	if collision:
		err=ResourceSaver.save(mesh.create_trimesh_shape(),DIR+label+"Collision.res",ResourceSaver.FLAG_COMPRESS)
		assert(err==OK)


