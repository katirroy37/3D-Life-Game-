extends SceneTree
# One continuous route joins the original east road, bridge and far-bank meadow loop.
const BASE="res://environment/source/VillageBeforeRiver.tscn"
const DIR="res://environment/assets/river/"
# Expanded map: 1600 x 1400 m (2x the original 800 x 700 m), same 2.5 m terrain grid.
const MAP_X0:float=-800.0
const MAP_X1:float=800.0
const MAP_Z0:float=-830.0
const MAP_Z1:float=570.0
const CELL:float=2.5
# Permanent riverside house on the far-bank loop road (see build_riverside_house).
const HOUSE_POS:=Vector3(26.4,.85,-340.8)
const HOUSE_YAW:float=-.1745
# 10 grass GLB assets (Blender source: C:/3d game/source_assets/grass_assets.blend).
const GRASS_DIR:="res://environment/assets/grass/"
# short key used by the scatter code -> GLB file name (one mesh per file)
const GRASS_FILES:={"lawn":"lawn_grass","meadow":"meadow_grass","dry":"dry_golden_grass","wildflower":"wildflower_grass","clover":"clover_patch","tall":"tall_wild_grass","reeds":"river_reeds","pampas":"pampas_grass","paddy":"paddy_grass","fern":"fern_grass"}
const GRASS_CELL:=220.0
const GRASS_FADE:={"lawn":430.0,"clover":430.0,"wildflower":620.0,"meadow":700.0,"dry":700.0,"paddy":700.0,"tall":800.0,"reeds":850.0,"pampas":850.0,"fern":680.0}
# Planted paddy field inside the far-bank loop road (kept clear of oaks / random scatter).
const PADDY_X0:float=-72.0
const PADDY_X1:float=-14.0
const PADDY_Z0:float=-292.0
const PADDY_Z1:float=-256.0
var road_grid: Dictionary={}
var grass_batches: Dictionary={}
var scene: Node3D
var extension: Node3D
var heights: Dictionary={}
var road_points: Array[Vector3]=[]
var rng:=RandomNumberGenerator.new()
var ground: Material
var sand: Material
var asphalt: Material
var concrete: Material
var rail_mat: Material
var stripe: Material

func _initialize(): build.call_deferred()
func add(n: Node, p: Node=null):
	if p==null:p=extension
	p.add_child(n);n.owner=scene
func mat(hex: String, rough:=.88) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.albedo_color=Color(hex);m.roughness=rough;return m
func terrain_height(x:float,z:float) -> float:
	# Imported coordinates start at x=-175 and z=120, with 1.75 metre spacing.
	var ix:=clampi(int(floor((x+175)/1.75)),0,199)
	var iz:=clampi(int(floor((120-z)/1.75)),0,199)
	var fx:=clampf((x+175)/1.75-ix,0,1);var fz:=clampf((120-z)/1.75-iz,0,1)
	return lerpf(lerpf(heights.get(Vector2i(ix,iz),0.0),heights.get(Vector2i(ix+1,iz),0.0),fx),lerpf(heights.get(Vector2i(ix,iz+1),0.0),heights.get(Vector2i(ix+1,iz+1),0.0),fx),fz)
func river_z(x:float)->float: return -186.0+7.0*sin(x*.014)+3.0*sin(x*.031)
func h(x:float,z:float)->float:
	var old:=terrain_height(x,z)
	var rolling:=.7+sin(x*.025)*.35
	old=lerpf(old,rolling,smoothstep(175.0,215.0,absf(x)))
	# The expanded map reaches far south of the imported ridge: continue as the same rolling plain.
	old=lerpf(old,rolling,smoothstep(120.0,165.0,z))
	var meadow:=.70+.20*sin(x*.045)*cos(z*.053)
	var delta:=z-river_z(x)
	var bank:=absf(delta)
	if bank<21:return -3.6+1.0*pow(bank/21,3)
	if bank<29:return lerpf(-2.6,meadow,smoothstep(21,29,bank))
	if delta<0:return meadow
	return lerpf(meadow,old,smoothstep(29,51,delta))
func mesh_node(name_value:String,vs:PackedVector3Array,ids:PackedInt32Array,m:Material,collision:=false)->MeshInstance3D:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in vs:st.add_vertex(v)
	for i in ids:st.add_index(i)
	st.generate_normals();var mesh:=st.commit();mesh.surface_set_material(0,m)
	var node:=MeshInstance3D.new();node.name=name_value;node.mesh=mesh;add(node)
	ResourceSaver.save(mesh,DIR+name_value+".res",ResourceSaver.FLAG_COMPRESS);mesh.take_over_path(DIR+name_value+".res")
	if collision:
		var body:=StaticBody3D.new();body.name=name_value+"Collider";add(body,node)
		var shape:=CollisionShape3D.new();shape.shape=mesh.create_trimesh_shape();add(shape,body)
		ResourceSaver.save(shape.shape,DIR+name_value+"Collision.res",ResourceSaver.FLAG_COMPRESS);shape.shape.take_over_path(DIR+name_value+"Collision.res")
	return node
func box(n:String,p:Vector3,size:Vector3,m:Material,collision:=false):
	var ob:=MeshInstance3D.new();ob.name=n;var mesh:=BoxMesh.new();mesh.size=size;mesh.material=m;ob.mesh=mesh;add(ob);ob.position=p
	if collision:
		var body:=StaticBody3D.new();add(body,ob);var sh:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size;sh.shape=shape;add(sh,body)
	return ob
func beam(n:String,a:Vector3,b:Vector3,width:float,m:Material):
	var ob=box(n,(a+b)*.5,Vector3(width,width,a.distance_to(b)),m)
	ob.look_at(b,Vector3.UP);return ob
func road_height(p:Vector3)->float:
	# Deck is 3.2 m over water; bank approaches rise gently over 20 m.
	var west_dz:=absf(p.z-river_z(-230))
	if absf(p.x+230)<12 and west_dz<55:return lerpf(3.2,h(p.x,p.z)+.12,smoothstep(31,55,west_dz))
	var dz:=absf(p.z-river_z(140))
	if absf(p.x-140)<12 and dz<61:return lerpf(3.2,h(p.x,p.z)+.12,smoothstep(31,61,dz))
	return h(p.x,p.z)+.12
func path(controls:Array[Vector3])->Array[Vector3]:
	var out:Array[Vector3]=[]
	for i in range(controls.size()-1):
		var a:Vector3=controls[maxi(0,i-1)];var b:Vector3=controls[i];var c:Vector3=controls[i+1];var d:Vector3=controls[mini(i+2,controls.size()-1)]
		var steps:=maxi(6,ceili(b.distance_to(c)/1.2))
		for j in steps:
			var t:=float(j)/steps;var v:=.5*(2*b+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t)
			v.y=road_height(v);out.append(v)
	var last:Vector3=controls[-1];last.y=road_height(last);out.append(last);return out
# --- route design -------------------------------------------------------------
# The old village road ends on the ridge at EAST_START heading about -25 degrees. A smooth chain of
# arcs brings the new road down the east shoulder, around a wide U-turn on the low ground and back
# onto the east bridge axis, so no curve is tighter than ~15 m and the two legs never overlap.
const EAST_START:=Vector2(136.985,-97.03)
const EAST_HEADING:float=-23.95
const EAST_ENTRY_R:float=45.0
const EAST_ENTRY_TURN:float=20.0
const EAST_RUN:float=46.0
const EAST_JOIN_R:float=16.0
const EAST_GRADE:float=0.14
const EAST_START_GRADE:float=0.18
const EAST_GRADE_EASE:float=28.0
# The old mountain road (pond -> crest -> ridge end) is re-profiled over its last 16 m so its
# ~40% descent eases into the new road instead of diving off a steep ramp at the junction.
const RIDGE_JOIN_Y:float=27.4
const RAMP_A:=Vector2(121.85,-90.835)
const RAMP_B:=Vector2(136.985,-97.03)
const RAMP_YA:float=31.48
const RAMP_SLOPE_A:float=-0.056
# Original centreline height of the old ramp at the same stations (u metres from RAMP_A). Only the
# vertical shift (new - old) is applied to the old mesh so the shoulder apron stays just below the
# asphalt instead of z-fighting with it.
const RAMP_OLD_U:=[0.0,3.09,5.07,6.96,8.74,10.42,11.98,13.40,14.68,15.82,16.35]
const RAMP_OLD_Y:=[31.48,31.04,30.63,30.14,29.61,29.05,28.50,27.97,27.47,27.02,26.80]
var ramp_dir:=Vector2.ZERO
var ramp_len:=0.0
var feeder_points:Array[Vector3]=[]
func append_arc(pts:Array[Vector3],p:Vector2,phi:float,r:float,turn:float,step:=1.2)->Vector2:
	var sgn:=1.0 if turn>0.0 else -1.0
	var c:=p+Vector2(-sin(phi),cos(phi))*sgn*r
	var rel:=p-c
	var ang:=absf(turn)
	var n:=maxi(2,ceili(r*ang/step))
	for i in range(1,n+1):
		var q:=c+rel.rotated(sgn*ang*float(i)/n)
		pts.append(Vector3(q.x,0.0,q.y))
	return c+rel.rotated(sgn*ang)
func append_line(pts:Array[Vector3],p:Vector2,phi:float,length:float,step:=1.2)->Vector2:
	var n:=maxi(1,ceili(length/step))
	var d:=Vector2(cos(phi),sin(phi))
	for i in range(1,n+1):
		var q:=p+d*(length*float(i)/n)
		pts.append(Vector3(q.x,0.0,q.y))
	return p+d*length
func east_approach()->Array[Vector3]:
	var pts:Array[Vector3]=[]
	var p:=EAST_START
	var phi:=deg_to_rad(EAST_HEADING)
	p=append_arc(pts,p,phi,EAST_ENTRY_R,deg_to_rad(EAST_ENTRY_TURN));phi+=deg_to_rad(EAST_ENTRY_TURN)
	p=append_line(pts,p,phi,EAST_RUN)
	var jz:=river_z(140)+30.0
	var uturn:=(p.y-jz-EAST_JOIN_R)/(1.0+cos(phi))
	var turn:=-PI-phi
	p=append_arc(pts,p,phi,uturn,turn);phi+=turn
	var straight:=p.x-(140.0+EAST_JOIN_R)
	if straight>0.0:p=append_line(pts,p,phi,straight)
	p=append_arc(pts,p,phi,EAST_JOIN_R,PI*.5)
	return pts
func build_route()->Array[Vector3]:
	var rz:=river_z(140)
	var east:=east_approach()
	var je:=east.size()
	var pts:Array[Vector3]=[Vector3(EAST_START.x,0.0,EAST_START.y)]
	pts.append_array(east)
	# Level bridge crossing on the x=140 axis, then the far-bank loop and the west approach.
	var jz:=rz+30.0
	append_line(pts,Vector2(pts[je].x,pts[je].z),-PI*.5,jz-(rz-30.0))
	var tail:=path([Vector3(140,0,rz-30),Vector3(140,0,rz-49),Vector3(130,0,-280),Vector3(65,0,-320),Vector3(-65,0,-335),Vector3(-180,0,-300),Vector3(-207,0,-276),Vector3(-230,0,river_z(-230)-62.3),Vector3(-230,0,river_z(-230)-36.3),Vector3(-230,0,river_z(-230)-10.3),Vector3(-230,0,river_z(-230)+17.7),Vector3(-230,0,river_z(-230)+45.7),Vector3(-236,0,-116),Vector3(-243,0,-84),Vector3(-245,0,-40),Vector3(-235,0,-10),Vector3(-200,0,23),Vector3(-155,0,23)])
	for i in range(1,tail.size()):pts.append(tail[i])
	# Descent: grade starts at EAST_START_GRADE (matching the re-profiled old ramp) and eases to the
	# constant EAST_GRADE within EAST_GRADE_EASE metres, flattening onto the bridge deck at the end.
	var s:=0.0;var cur:=RIDGE_JOIN_Y
	for i in range(je+1):
		if i>0:
			var dl:=Vector2(pts[i].x-pts[i-1].x,pts[i].z-pts[i-1].z).length()
			var g:=EAST_GRADE+(EAST_START_GRADE-EAST_GRADE)*(1.0-smoothstep(0.0,EAST_GRADE_EASE,s+dl*.5))
			cur-=g*dl;s+=dl
		pts[i].y=maxf(cur,3.2)
	for i in range(je+1,pts.size()):pts[i].y=road_height(pts[i])
	return pts
func ramp_y(u:float)->float:
	# Hermite profile along the old ramp: value + slope match the untouched crest at RAMP_A and
	# arrive level with the new road's start grade at RAMP_B.
	var t:=clampf(u/maxf(.001,ramp_len),0.0,1.0)
	var ma:=RAMP_SLOPE_A*ramp_len;var mb:=-EAST_START_GRADE*ramp_len
	var drop:=RAMP_YA-RIDGE_JOIN_Y
	return RAMP_YA+(t*t*t-2.0*t*t+t)*ma+(-2.0*t*t*t+3.0*t*t)*(-drop)+(t*t*t-t*t)*mb
func ramp_shift(u:float)->float:
	var uu:=clampf(u,0.0,RAMP_OLD_U[10])
	if uu>=RAMP_OLD_U[10]:return ramp_y(uu)-RAMP_OLD_Y[10]
	for i in range(10):
		if uu<=RAMP_OLD_U[i+1]:
			var u0:float=RAMP_OLD_U[i];var u1:float=RAMP_OLD_U[i+1]
			var y0:float=RAMP_OLD_Y[i];var y1:float=RAMP_OLD_Y[i+1]
			return ramp_y(uu)-lerpf(y0,y1,(uu-u0)/(u1-u0))
	return ramp_y(uu)-RAMP_OLD_Y[10]
func ramp_weight(p:Vector2)->float:
	# Ramp parameter (metres from RAMP_A) inside the re-profiled corridor, -1 outside it.
	var rel:=p-RAMP_A;var u:=rel.dot(ramp_dir);var lat:=absf(rel.dot(Vector2(-ramp_dir.y,ramp_dir.x)))
	if u<-.05 or u>ramp_len+.3 or lat>4.3:return -1.0
	return u
func reprofile_ridge_ramp():
	ramp_len=RAMP_A.distance_to(RAMP_B);ramp_dir=(RAMP_B-RAMP_A)/ramp_len
	var rp:MeshInstance3D=scene.get_node("EnvironmentMeshes/RoadAndParking")
	var new_mesh:=ArrayMesh.new()
	for s in rp.mesh.get_surface_count():
		var arr=rp.mesh.surface_get_arrays(s)
		if s==0 or s==1:
			var vs:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			for i in vs.size():
				var u:=ramp_weight(Vector2(vs[i].x,vs[i].z))
				if u>=0.0:vs[i].y+=ramp_shift(u)
			arr[Mesh.ARRAY_VERTEX]=vs
		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		new_mesh.surface_set_material(s,rp.mesh.surface_get_material(s))
	ResourceSaver.save(new_mesh,DIR+"OldMountainRoad.res",ResourceSaver.FLAG_COMPRESS);new_mesh.take_over_path(DIR+"OldMountainRoad.res")
	rp.mesh=new_mesh
	# Rebuild the road collider from the reshaped ramp.
	var col:StaticBody3D=rp.get_node_or_null("RoadAndParkingCollision")
	if col:
		for ch in col.get_children():
			if ch is CollisionShape3D and ch.shape is ConcavePolygonShape3D:
				var old_shape:ConcavePolygonShape3D=ch.shape
				var faces:=old_shape.get_faces()
				for i in faces.size():
					var u:=ramp_weight(Vector2(faces[i].x,faces[i].z))
					if u>=0.0:faces[i].y+=ramp_shift(u)
				var shape:=ConcavePolygonShape3D.new();shape.backface_collision=old_shape.backface_collision;shape.set_faces(faces)
				ResourceSaver.save(shape,DIR+"OldMountainRoadCollision.res",ResourceSaver.FLAG_COMPRESS);shape.take_over_path(DIR+"OldMountainRoadCollision.res")
				ch.shape=shape
	# Feeder samples let fit_road shape the terrain under the old ramp too, otherwise the old slab
	# floats above the terrain cut made for the new road.
	feeder_points.clear()
	for i in range(17):
		var u:=ramp_len*float(i)/16.0
		feeder_points.append(Vector3(RAMP_A.x+ramp_dir.x*u,ramp_y(u),RAMP_A.y+ramp_dir.y*u))
	# One consistent asphalt + sandy shoulder look for the old street, the old mountain road and the new road.
	rp.set_surface_override_material(0,sand);rp.set_surface_override_material(1,asphalt)
func fit_road(x:float,z:float,y:float)->float:
	if absf(z-river_z(x))<29:return y
	var nearest:=100.0;var road_y:=y
	var p:=Vector2(x,z)
	for i in range(road_points.size()-1):
		var a:=Vector2(road_points[i].x,road_points[i].z);var b:=Vector2(road_points[i+1].x,road_points[i+1].z)
		var t:=clampf((p-a).dot(b-a)/maxf(.001,(b-a).length_squared()),0,1)
		var d:=p.distance_to(a.lerp(b,t))
		if d<nearest:nearest=d;road_y=lerpf(road_points[i].y,road_points[i+1].y,t)-.18
	for i in range(feeder_points.size()-1):
		var a:=Vector2(feeder_points[i].x,feeder_points[i].z);var b:=Vector2(feeder_points[i+1].x,feeder_points[i+1].z)
		var t:=clampf((p-a).dot(b-a)/maxf(.001,(b-a).length_squared()),0,1)
		var d:=p.distance_to(a.lerp(b,t))
		if d<nearest:nearest=d;road_y=lerpf(feeder_points[i].y,feeder_points[i+1].y,t)-.18
	# Wider, slope-shaped embankments and cut banks: a tall fill gets a broad skirt (~1:2.2)
	# instead of a vertical plateau edge; small height changes keep the original tight blend.
	var outer:=4.5+clampf(absf(road_y-y)*2.2,5.5,42.0)
	return lerpf(road_y,y,smoothstep(4.5,outer,nearest))
func in_road_zone(x:float,z:float)->bool:
	return x>-262.0 and x<265.0 and z>-352.0 and z<42.0
func ground_y(x:float,z:float)->float:
	var y:=h(x,z)
	if in_road_zone(x,z):y=fit_road(x,z,y)
	return y
# --- grass placement helpers -------------------------------------------------
var mesh_grid: Dictionary={}
# Exact height of the rendered/collision terrain surface (2.5 m grid, same triangulation as the
# ExtendedLandscape mesh: each quad is split along the C-B diagonal). h()/ground_y() are analytic
# and can be up to ~1.7 m off on steep riverbanks, so props must sit on this sampled surface instead.
func terrain_mesh_y(x:float,z:float)->float:
	var cols:=int(round((MAP_X1-MAP_X0)/CELL));var rows:=int(round((MAP_Z1-MAP_Z0)/CELL))
	var gx:=clampf((x-MAP_X0)/CELL,0.0,float(cols));var gz:=clampf((MAP_Z1-z)/CELL,0.0,float(rows))
	var i:=mini(int(floor(gx)),cols-1);var j:=mini(int(floor(gz)),rows-1)
	var u:=gx-i;var v:=gz-j
	if not mesh_grid.has(i):mesh_grid[i]={}
	var col: Dictionary=mesh_grid[i]
	if not col.has(j):
		var x0:=MAP_X0+i*CELL;var x1:=x0+CELL;var z0:=MAP_Z1-j*CELL;var z1:=z0-CELL
		col[j]=[ground_y(x0,z0),ground_y(x0,z1),ground_y(x1,z0),ground_y(x1,z1)]
	var c: Array=col[j]
	if u+v<=1.0:return c[0]+(c[2]-c[0])*u+(c[1]-c[0])*v
	return c[3]+(c[1]-c[3])*(1.0-u)+(c[2]-c[3])*(1.0-v)
func build_road_grid():
	for i in range(road_points.size()-1):
		var a:=Vector2(road_points[i].x,road_points[i].z);var b:=Vector2(road_points[i+1].x,road_points[i+1].z)
		var n:=maxi(1,int(ceil(a.distance_to(b)/2.0)))
		for j in n+1:
			var p:=a.lerp(b,float(j)/n);var key:=Vector2i(int(floor(p.x/16.0)),int(floor(p.y/16.0)))
			if road_grid.has(key):road_grid[key].append(p)
			else:road_grid[key]=[p]
func road_dist(x:float,z:float,maxr:float)->float:
	var best:=maxr;var pc:=Vector2(x,z);var cx:=int(floor(x/16.0));var cz:=int(floor(z/16.0))
	for dx in range(-1,2):
		for dz in range(-1,2):
			var arr=road_grid.get(Vector2i(cx+dx,cz+dz))
			if arr!=null:
				for p in arr:
					var d:float=pc.distance_to(p);if d<best:best=d
	return best
func house_local(x:float,z:float)->Vector2:
	var dx:=x-HOUSE_POS.x;var dz:=z-HOUSE_POS.z;var c:=cos(HOUSE_YAW);var s:=sin(HOUSE_YAW)
	return Vector2(c*dx-s*dz,s*dx+c*dz)
func house_world(lx:float,lz:float)->Vector2:
	var c:=cos(HOUSE_YAW);var s:=sin(HOUSE_YAW)
	return Vector2(HOUSE_POS.x+c*lx+s*lz,HOUSE_POS.z-s*lx+c*lz)
func in_house_rect(x:float,z:float,margin:float)->bool:
	var l:=house_local(x,z)
	return absf(l.x)<8.5+margin and l.y>-7.6-margin and l.y<9.2+margin
func in_field(x:float,z:float,margin:float)->bool:
	return x>PADDY_X0-margin and x<PADDY_X1+margin and z>PADDY_Z0-margin and z<PADDY_Z1+margin
func yard_ok(lx:float,lz:float)->bool:
	if absf(lx)>6.15 or lz<-5.15 or lz>6.15:return false
	if absf(lx)<4.2 and absf(lz)<3.2:return false
	if absf(lx)<1.2 and lz>2.9:return false
	for bx in [-2.25,2.25]:
		if Vector2(lx-bx,lz-3.0).length()<0.6:return false
	return true
func free_spot(x:float,z:float,road_clear:float,house_margin:float,field_margin:=1.6)->bool:
	if absf(z-river_z(x))<33.0:return false
	if road_dist(x,z,road_clear+2.0)<road_clear:return false
	if in_house_rect(x,z,house_margin):return false
	if field_margin>0.0 and in_field(x,z,field_margin):return false
	return true
func ribbon(name_value:String,points:Array[Vector3],half:float,m:Material,offset:float,collision:bool):
	var vs:=PackedVector3Array();var ids:=PackedInt32Array()
	for i in points.size():
		var tangent:Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var side:=Vector3(-tangent.z,0,tangent.x).normalized()*half
		vs.append(points[i]-side+Vector3.UP*offset);vs.append(points[i]+side+Vector3.UP*offset)
		if i>0:
			var k: int=(i-1)*2;ids.append_array(PackedInt32Array([k,k+2,k+1,k+1,k+2,k+3]))
	return mesh_node(name_value,vs,ids,m,collision)
func build():
	rng.seed=1756
	scene=load(BASE).instantiate();scene.set_script(null);root.add_child(scene)
	extension=Node3D.new();extension.name="RiverAndBridge";scene.add_child(extension);extension.owner=scene
	ground=ShaderMaterial.new();ground.shader=load("res://environment/surface.gdshader");ground.set_shader_parameter("base_color",Color("596d3c"));ground.set_shader_parameter("texture_scale",.3);ground.set_shader_parameter("variation",.26)
	sand=mat("9d9474");asphalt=mat("454943",.86);concrete=mat("aaa99b");rail_mat=mat("536461",.48);stripe=mat("ddd5aa")
	sand.cull_mode=BaseMaterial3D.CULL_DISABLED;asphalt.cull_mode=BaseMaterial3D.CULL_DISABLED
	var old:MeshInstance3D=scene.get_node("EnvironmentMeshes/Terrain")
	var vertices:PackedVector3Array=old.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in vertices:heights[Vector2i(roundi((v.x+175)/1.75),roundi((120-v.z)/1.75))]=v.y
	reprofile_ridge_ramp()
	var rz:=river_z(140)
	road_points=build_route()
	var vs:=PackedVector3Array();var ids:=PackedInt32Array()
	var nx:=int(round((MAP_X1-MAP_X0)/CELL))+1;var nz:=int(round((MAP_Z1-MAP_Z0)/CELL))+1
	for j in nz:
		var z:=MAP_Z1-j*CELL
		for i in nx:
			var x:float=MAP_X0+i*CELL;vs.append(Vector3(x,ground_y(x,z),z))
	for j in range(nz-1):
		for i in range(nx-1):
			var k:=j*nx+i;ids.append_array(PackedInt32Array([k,k+nx,k+1,k+1,k+nx,k+nx+1]))
	var terrain=mesh_node("ExtendedLandscape",vs,ids,ground,true);terrain.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	old.get_parent().remove_child(old);old.free()
	# River channel follows the far foot of the existing mountain ridge.
	var water_mat:=ShaderMaterial.new();water_mat.shader=load("res://environment/river_water.gdshader")
	vs=PackedVector3Array();ids=PackedInt32Array()
	for i in 801:
		var x:float=MAP_X0+i*2
		vs.append(Vector3(x,0,river_z(x)-24.5));vs.append(Vector3(x,0,river_z(x)+24.5))
		if i>0:
			var k: int=(i-1)*2;ids.append_array(PackedInt32Array([k,k+2,k+1,k+1,k+2,k+3]))
	mesh_node("WideFlowingRiver",vs,ids,water_mat)
	# Beach strips have varying edges; the carved terrain forms the underwater bed.
	for side in [-1,1]:
		var bank_points:Array[Vector3]=[]
		for i in 801:
			var x:float=MAP_X0+i*2;var z:float=river_z(x)+side*27.4;bank_points.append(Vector3(x,h(x,z)+.035,z))
		ribbon("Riverbank"+str(side),bank_points,1.3,sand,.0,false)
	# Match the east end of the original road exactly, and continue around the ridge.
	ribbon("RoadShoulders",road_points,3.6,sand,-.045,false)
	ribbon("ConnectedRiverRoad",road_points,2.55,asphalt,0,true)
	var curve:=Curve3D.new()
	for p in road_points:curve.add_point(p)
	var guide:=Path3D.new();guide.name="RoadRoute";guide.curve=curve;add(guide)
	# A 62 metre reinforced-concrete bridge with piers, footways and guardrails.
	for bx in [140.0,-230.0]:
		rz=river_z(bx)
		box("BridgeDeck",Vector3(bx,2.94,rz),Vector3(7.1,.46,62),concrete,true)
		for x in [bx-3.1,bx+3.1]:
			box("RaisedFootway",Vector3(x,3.25,rz),Vector3(.8,.16,62),concrete,true)
			box("SafetyBarrier",Vector3(x+(-.35 if x<bx else .35),3.9,rz),Vector3(.12,1.2,62),rail_mat,true)
			for k in 21:
				var z:=rz-30+k*3;box("RailingPost",Vector3(x,3.91,z),Vector3(.13,1.25,.13),rail_mat)
			for y in [3.68,4.12,4.49]:beam("BridgeRail",Vector3(x,y,rz-31),Vector3(x,y,rz+31),.075,rail_mat)
		for z in [rz-22,rz-7.5,rz+7.5,rz+22]:
			for x in [bx-2.0,bx+2.0]:box("RiverPier",Vector3(x,-.6,z),Vector3(1.25,7.0,1.7),concrete)
			box("PierCap",Vector3(bx,2.44,z),Vector3(7.3,.55,2.0),concrete)
		for z in [rz-31,rz+31]:box("Abutment",Vector3(bx,1.08,z),Vector3(8.0,3.8,2.0),concrete)
	for i in range(2,road_points.size()-2,7):
		var p:Vector3=road_points[i];var q:Vector3=road_points[mini(i+2,road_points.size()-1)]
		beam("CentreDash",p+Vector3.UP*.018,q+Vector3.UP*.018,.085,stripe)
	# Only place vegetation on dry land, outside the road corridor.
	vs=PackedVector3Array();ids=PackedInt32Array()
	# The original home meadow keeps its density; the 2x far bank gets lighter cover over the bigger area.
	var grass_patches:Array=[[32000,-260.0,260.0,-415.0,-215.0],[55000,MAP_X0+8.0,MAP_X1-8.0,MAP_Z0+8.0,-215.0]]
	for patch in grass_patches:
		for i in int(patch[0]):
			var x:=rng.randf_range(patch[1],patch[2]);var z:=rng.randf_range(patch[3],patch[4])
			if absf(z-river_z(x))<30:continue
			if Vector2(x-HOUSE_POS.x,z-HOUSE_POS.z).length()<10.0:continue
			if in_field(x,z,1.0):continue  # keep the planted paddy field clean of placeholder blades
			var on_road:=false
			for k in range(0,road_points.size(),3):
				if Vector2(x-road_points[k].x,z-road_points[k].z).length()<4:on_road=true;break
			if on_road:continue
			var y:=terrain_mesh_y(x,z);var height:=rng.randf_range(.18,.55)
			for a in [0.0,1.7,3.3]:
				var k:=vs.size();var side:=Vector3(cos(a),0,sin(a))*.045
				vs.append(Vector3(x,y,z)-side);vs.append(Vector3(x,y,z)+side);vs.append(Vector3(x+.09,y+height,z))
				ids.append_array(PackedInt32Array([k,k+2,k+1]))
	var grass_mat=mat("627d3f");grass_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	var grass=mesh_node("FarBankMeadowGrass",vs,ids,grass_mat);grass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var oak:MeshInstance3D=scene.get_node("OakGrove/Oak_000_LOD1")
	# [attempts, x0, x1, z0, z1, node name]: original band, full expanded far bank, new southern plain.
	var oak_zones:Array=[[70,-240.0,245.0,-390.0,-225.0,"FarBankOak"],[300,MAP_X0+12.0,MAP_X1-12.0,MAP_Z0+12.0,-222.0,"FarBankOak"],[130,MAP_X0+12.0,MAP_X1-12.0,140.0,MAP_Z1-12.0,"SouthPlainOak"]]
	for zone in oak_zones:
		for i in int(zone[0]):
			var x:=rng.randf_range(zone[1],zone[2]);var z:=rng.randf_range(zone[3],zone[4])
			if absf(z-river_z(x))<30:continue
			if Vector2(x-HOUSE_POS.x,z-HOUSE_POS.z).length()<16.0:continue
			if in_field(x,z,2.0):continue
			var clear:=true
			for k in range(0,road_points.size(),4):
				if Vector2(x-road_points[k].x,z-road_points[k].z).length()<11:clear=false;break
			if not clear:continue
			var tree:=MeshInstance3D.new();tree.name=zone[5];tree.mesh=oak.mesh;add(tree);tree.position=Vector3(x,terrain_mesh_y(x,z),z);tree.scale=Vector3.ONE*rng.randf_range(.7,1.1);tree.rotation.y=rng.randf()*TAU;tree.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var river_camera:=Camera3D.new();river_camera.name="RiverOverview";add(river_camera,scene);river_camera.position=Vector3(470,380,-640);river_camera.look_at(Vector3(-30,0,-165));river_camera.far=1900;river_camera.fov=67
	var map_camera:=Camera3D.new();map_camera.name="WholeMap";add(map_camera,scene);map_camera.position=Vector3(500,900,560);map_camera.look_at(Vector3(0,0,-130));map_camera.far=2600;map_camera.fov=65
	scene.get_node("Player/Eyes").far=1600
	build_riverside_house()
	await build_grass_layer()
	scene.set_meta("river_bridge_spawn",Vector3(140,3.5,river_z(140)+23))
	scene.set_script(load("res://environment/explore.gd"))
	var packed:=PackedScene.new();assert(packed.pack(scene)==OK);assert(ResourceSaver.save(packed,"res://environment/VillageEnvironment.tscn")==OK)
	var metadata={"bridge_center":[140,3.2,river_z(140)],"route":[]}
	for p in road_points:metadata.route.append([p.x,p.y,p.z])
	var file:=FileAccess.open("res://environment/assets/river/route.json",FileAccess.WRITE);file.store_string(JSON.stringify(metadata));file.close()
	print("RIVER_EXTENSION_SAVED road_points=",road_points.size()," river_width=49 bridge_length=62 map=",int(MAP_X1-MAP_X0),"x",int(MAP_Z1-MAP_Z0),"grass_chunks=",grass_batches.size())
	scene.queue_free();await process_frame;quit()

func house_mesh(parent:Node3D,n:String,mesh:PrimitiveMesh,p:Vector3,m:Material,rot:=Vector3.ZERO)->MeshInstance3D:
	var ob:=MeshInstance3D.new();ob.name=n;mesh.material=m;ob.mesh=mesh;add(ob,parent);ob.position=p;ob.rotation=rot
	return ob
func hbox(parent:Node3D,n:String,size:Vector3,p:Vector3,m:Material,rot:=Vector3.ZERO)->MeshInstance3D:
	var b:=BoxMesh.new();b.size=size
	return house_mesh(parent,n,b,p,m,rot)
func build_riverside_house():
	# Permanent red-roofed house beside the far-bank loop road, facing the road.
	var root:=Node3D.new();root.name="RiversideHouse";add(root,scene)
	root.position=HOUSE_POS;root.rotation.y=HOUSE_YAW
	var grass=mat("6fa84f",1.0);var path_mat=mat("d8c398",1.0);var stone=mat("8d8d8d",.95)
	var wall=mat("f2e3c6",.9);var roof=mat("b5482f");var trim=mat("ffffff",.7)
	var wood=mat("7a4a21",.6);var gold=mat("e8b923",.25);gold.metallic=.9
	var glass=mat("7fc7e8",.1);glass.metallic=.35;glass.emission_enabled=true;glass.emission=Color("4fa8d8");glass.emission_energy_multiplier=.35
	var brick=mat("8c4a3a");var cap=mat("555555");var sill=mat("e8e2d6");var bush=mat("3f8f3a",1.0);var slab=mat("9a9a9a",.95)
	# Yard + garden path sunk into the meadow.
	hbox(root,"Yard",Vector3(13,0.5,12),Vector3(0,-0.2,0.5),grass)
	hbox(root,"Path",Vector3(1.5,0.08,3.6),Vector3(0,0.06,4.6),path_mat)
	hbox(root,"PathEnd",Vector3(2.0,0.08,1.0),Vector3(0,0.06,6.9),path_mat)
	# Structure.
	hbox(root,"Foundation",Vector3(7.6,0.5,5.6),Vector3(0,0.25,0),stone)
	hbox(root,"Body",Vector3(7.0,3.4,5.0),Vector3(0,2.2,0),wall)
	var prism:=PrismMesh.new();prism.size=Vector3(8.2,2.6,6.0)
	house_mesh(root,"Roof",prism,Vector3(0,5.2,0),roof)
	hbox(root,"Chimney",Vector3(0.9,2.8,0.9),Vector3(2.3,5.8,-1.3),brick)
	hbox(root,"ChimneyCap",Vector3(1.1,0.15,1.1),Vector3(2.3,7.25,-1.3),cap)
	# Door + porch.
	hbox(root,"DoorFrame",Vector3(1.4,2.4,0.12),Vector3(0,1.7,2.52),trim)
	hbox(root,"Door",Vector3(1.1,2.15,0.16),Vector3(0,1.62,2.56),wood)
	var knob:=SphereMesh.new();knob.radius=0.07;knob.height=0.14
	house_mesh(root,"Knob",knob,Vector3(0.38,1.6,2.67),gold)
	hbox(root,"Step",Vector3(2.0,0.25,0.9),Vector3(0,0.125,3.15),slab)
	hbox(root,"Canopy",Vector3(2.4,0.15,1.3),Vector3(0,3.0,3.05),roof,Vector3(-0.26,0,0))
	hbox(root,"PostL",Vector3(0.14,2.85,0.14),Vector3(-1.0,1.425,3.5),trim)
	hbox(root,"PostR",Vector3(0.14,2.85,0.14),Vector3(1.0,1.425,3.5),trim)
	# Windows on the front, both sides and the back.
	for tag_x in [["L",-2.25],["R",2.25]]:
		var tag=tag_x[0];var x:float=tag_x[1]
		hbox(root,"FrontWin"+tag+"_Frame",Vector3(1.5,1.6,0.1),Vector3(x,2.3,2.52),trim)
		hbox(root,"FrontWin"+tag+"_Glass",Vector3(1.26,1.36,0.14),Vector3(x,2.3,2.54),glass)
		hbox(root,"FrontWin"+tag+"_MulV",Vector3(0.07,1.36,0.16),Vector3(x,2.3,2.56),trim)
		hbox(root,"FrontWin"+tag+"_MulH",Vector3(1.26,0.07,0.16),Vector3(x,2.3,2.56),trim)
		hbox(root,"FrontWin"+tag+"_Sill",Vector3(1.7,0.12,0.28),Vector3(x,1.48,2.62),sill)
		var sphere:=SphereMesh.new();sphere.radius=0.38;sphere.height=0.7
		house_mesh(root,"Bush"+tag,sphere,Vector3(x,0.35,3.0),bush)
	for tag_side in [["L",-1],["R",1]]:
		var tag=tag_side[0];var sx:float=tag_side[1]
		hbox(root,"SideWin"+tag+"_Frame",Vector3(0.1,1.6,1.5),Vector3(sx*3.51,2.3,0.9),trim)
		hbox(root,"SideWin"+tag+"_Glass",Vector3(0.14,1.36,1.26),Vector3(sx*3.54,2.3,0.9),glass)
		hbox(root,"SideWin"+tag+"_MulV",Vector3(0.16,1.36,0.07),Vector3(sx*3.56,2.3,0.9),trim)
		hbox(root,"SideWin"+tag+"_MulH",Vector3(0.16,0.07,1.26),Vector3(sx*3.56,2.3,0.9),trim)
		hbox(root,"SideWin"+tag+"_Sill",Vector3(0.28,0.12,1.7),Vector3(sx*3.62,1.48,0.9),sill)
	hbox(root,"BackWin_Frame",Vector3(1.5,1.6,0.1),Vector3(0,2.3,-2.52),trim)
	hbox(root,"BackWin_Glass",Vector3(1.26,1.36,0.14),Vector3(0,2.3,-2.54),glass)
	hbox(root,"BackWin_MulV",Vector3(0.07,1.36,0.16),Vector3(0,2.3,-2.56),trim)
	hbox(root,"BackWin_MulH",Vector3(1.26,0.07,0.16),Vector3(0,2.3,-2.56),trim)
	# Collision so the player cannot walk through the walls.
	var body:=StaticBody3D.new();body.name="HouseCollision";add(body,root)
	for item in [["FoundationShape",Vector3(0,0.25,0),Vector3(7.6,0.5,5.6)],["BodyShape",Vector3(0,2.2,0),Vector3(7.0,3.4,5.0)]]:
		var cs:=CollisionShape3D.new();cs.name=item[0];var shape:=BoxShape3D.new();shape.size=item[2];cs.shape=shape;add(cs,body);cs.position=item[1]

# --- 10-type grass layer, scattered in MultiMesh chunks (one GLB per grass type) ------------
func queue_grass(kind:String,x:float,z:float,y:float,yaw:float,sc:float,hvar:=1.0):
	var key:=kind+"@"+str(int(floor(x/GRASS_CELL)))+","+str(int(floor(z/GRASS_CELL)))
	if not grass_batches.has(key):grass_batches[key]=[]
	var b:=Basis(Vector3.UP,yaw)*Basis.from_scale(Vector3(sc,sc*hvar,sc))
	grass_batches[key].append(Transform3D(b,Vector3(x,y,z)))
func scatter_grass(kind:String,count:int,x0:float,x1:float,z0:float,z1:float,road_clear:float,house_margin:float,sc_min:float,sc_max:float,clump_min:=1,clump_max:=1,spread:=0.0):
	var placed:=0;var guard:=0
	while placed<count and guard<count*60:
		guard+=1
		var cx:=rng.randf_range(x0,x1);var cz:=rng.randf_range(z0,z1)
		if not free_spot(cx,cz,road_clear,house_margin):continue
		var n:=rng.randi_range(clump_min,clump_max)
		for j in n:
			if placed>=count:break
			var x:=cx;var z:=cz
			if j>0:
				var a:=rng.randf()*TAU;var r:=rng.randf_range(0.25,spread);x+=cos(a)*r;z+=sin(a)*r
				if not free_spot(x,z,road_clear,house_margin):continue
			var s:=rng.randf_range(sc_min,sc_max)
			queue_grass(kind,x,z,terrain_mesh_y(x,z)-.03,rng.randf()*TAU,s,rng.randf_range(.85,1.2))
			placed+=1
func grass_mesh(kind:String)->Mesh:
	var ps:=load(GRASS_DIR+str(GRASS_FILES.get(kind,kind))+".glb") as PackedScene
	if ps==null:
		push_error("Missing grass asset: "+kind);return null
	var inst:=ps.instantiate();var out:Mesh=null;var stack:Array=[inst]
	while not stack.is_empty() and out==null:
		var n:Node=stack.pop_back()
		if n is MeshInstance3D:out=(n as MeshInstance3D).mesh
		for c in n.get_children():stack.append(c)
	inst.free()
	return out
func commit_grass():
	var root_node:=Node3D.new();root_node.name="GrassLayer";add(root_node,scene)
	var counts:={};var tris_total:=0
	var keys:=grass_batches.keys();keys.sort()
	for batch_key in keys:
		var kind:String=batch_key.get_slice("@",0)
		var xf:Array=grass_batches[batch_key]
		var mesh:=grass_mesh(kind)
		if mesh==null:continue
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=xf.size()
		# Buffer is filled directly: headless Godot (--script) uses a dummy renderer where
		# set_instance_transform() is a no-op, so the transforms would never reach the .tscn.
		# Layout (3D): per instance 12 floats = [bx.x,by.x,bz.x,ox, bx.y,by.y,bz.y,oy, bx.z,by.z,bz.z,oz].
		var buf:=PackedFloat32Array();buf.resize(xf.size()*12)
		var box:=AABB()
		for i in xf.size():
			var t:Transform3D=xf[i];var bs:=t.basis;var o:=t.origin;var k:=i*12
			buf[k]=bs.x.x;buf[k+1]=bs.y.x;buf[k+2]=bs.z.x;buf[k+3]=o.x
			buf[k+4]=bs.x.y;buf[k+5]=bs.y.y;buf[k+6]=bs.z.y;buf[k+7]=o.y
			buf[k+8]=bs.x.z;buf[k+9]=bs.y.z;buf[k+10]=bs.z.z;buf[k+11]=o.z
			var s:float=bs.get_scale().x
			var bb:=AABB(o-Vector3(2.0,0.6,2.0)*s,Vector3(4.0,3.2,4.0)*s)
			box=box.merge(bb) if i>0 else bb
		mm.buffer=buf
		mm.custom_aabb=box
		var node:=MultiMeshInstance3D.new();node.name="Grass_"+kind+"_"+batch_key.get_slice("@",1).replace(",","_")
		node.multimesh=mm;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end=float(GRASS_FADE.get(kind,700.0));node.visibility_range_end_margin=80.0
		node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add(node,root_node)
		counts[kind]=int(counts.get(kind,0))+xf.size()
		var tri:=0
		for si in mesh.get_surface_count():
			var idx=mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX]
			if idx!=null:tri+=int(idx.size())/3
		tris_total+=tri*xf.size()
	print("GRASS_LAYER kinds=",counts," chunks=",root_node.get_child_count()," approx_tris=",tris_total)
# --- cottage-garden ring around the RiversideHouse slab (house-local coords) ----------------
func house_ring_ok(lx:float,lz:float)->bool:
	if absf(lx)<6.85 and lz>-5.85 and lz<6.85:return false   # yard slab (13 x 12 at local z +0.5)
	if absf(lx)<3.95 and absf(lz)<3.05:return false          # house body
	if absf(lx)<1.5 and lz>5.0 and lz<7.9:return false       # garden path / PathEnd
	for bus_x in [-2.25,2.25]:
		if Vector2(lx-bus_x,lz-3.0).length()<0.8:return false
	return true
func free_spot_ring(x:float,z:float)->bool:
	if absf(z-river_z(x))<33.0:return false
	if road_dist(x,z,7.2)<5.15:return false
	if in_field(x,z,1.6):return false
	return true
func ring_grass(kind:String,count:int,lx0:float,lx1:float,lz0:float,lz1:float,sc_min:float,sc_max:float,clump_min:=1,clump_max:=2,spread:=0.6):
	var placed:=0;var guard:=0
	while placed<count and guard<count*100:
		guard+=1
		var clx:=rng.randf_range(lx0,lx1);var clz:=rng.randf_range(lz0,lz1)
		if not house_ring_ok(clx,clz):continue
		var cw:=house_world(clx,clz)
		if not free_spot_ring(cw.x,cw.y):continue
		var cn:=rng.randi_range(clump_min,clump_max)
		for cj in cn:
			if placed>=count:break
			var lx:=clx;var lz:=clz
			if cj>0:
				var ca:=rng.randf()*TAU;var cr:=rng.randf_range(0.25,spread);lx+=cos(ca)*cr;lz+=sin(ca)*cr
				if not house_ring_ok(lx,lz):continue
			var w:=house_world(lx,lz)
			if cj>0 and not free_spot_ring(w.x,w.y):continue
			queue_grass(kind,w.x,w.y,terrain_mesh_y(w.x,w.y)-.03,rng.randf()*TAU,rng.randf_range(sc_min,sc_max),rng.randf_range(.85,1.2))
			placed+=1
# --- original village home / street area: raycast-placed so roads, plots, pond and walls are skipped ----
var phys_space: PhysicsDirectSpaceState3D
var phys_rid: RID
func open_ground_y(x:float,z:float)->float:
	# Terrain height at (x,z); NAN when a road / plot / building / pond collider is on top or the spot
	# is too close to the generated river road.
	var q:=PhysicsRayQueryParameters3D.create(Vector3(x,80.0,z),Vector3(x,-20.0,z))
	q.exclude=[phys_rid]
	var hit:=phys_space.intersect_ray(q)
	if hit.is_empty():return NAN
	var col=hit.collider
	if col==null or not (col is Node) or (col as Node).name!="ExtendedLandscapeCollider":return NAN
	if road_dist(x,z,6.5)<5.05:return NAN
	return (hit.position as Vector3).y
# --- original village built-surface mask (village street, shoulders, stone plinths, walls, fences) ---------
# The generated ExtendedLandscape terrain lies almost coplanar with (and in places just above) the old
# village road, so physics raycasts cannot tell the street from open ground. Rasterise the RoadAndParking /
# RoadDetails meshes to a 2D mask instead: grass is only placed outside it (and beside it for the verges).
const VR_X0:=-160.0; const VR_Z0:=-112.0
const VR_NX:=326; const VR_NZ:=161      # 1 m coarse grid, x -160..165, z -112..48
const VRF_NX:=651; const VRF_NZ:=321    # 0.5 m fine grid
var vroad:=PackedByteArray()
var vroad_fine:=PackedByteArray()
func raster_tri(mask:PackedByteArray,nx:int,nz:int,x0:float,z0:float,step:float,va:Vector2,vb:Vector2,vc:Vector2):
	var minx:=minf(va.x,minf(vb.x,vc.x));var maxx:=maxf(va.x,maxf(vb.x,vc.x))
	var minz:=minf(va.y,minf(vb.y,vc.y));var maxz:=maxf(va.y,maxf(vb.y,vc.y))
	var den:=(vb.y-vc.y)*(va.x-vc.x)+(vc.x-vb.x)*(va.y-vc.y)
	if absf(den)<1e-7:return
	var ix0:=maxi(0,int(floor((minx-x0)/step))-1);var ix1:=mini(nx-1,int(ceil((maxx-x0)/step))+1)
	var iz0:=maxi(0,int(floor((minz-z0)/step))-1);var iz1:=mini(nz-1,int(ceil((maxz-z0)/step))+1)
	for iz in range(iz0,iz1+1):
		var bz:=z0+iz*step
		for ix in range(ix0,ix1+1):
			var bx:=x0+ix*step
			if mask[iz*nx+ix]!=0:continue
			# sample the cell centre and 4 inner corners so thin strips do not fall through
			for so in [Vector2.ZERO,Vector2(-0.32*step,-0.32*step),Vector2(0.32*step,-0.32*step),Vector2(-0.32*step,0.32*step),Vector2(0.32*step,0.32*step)]:
				var x:float=bx+so.x;var z:float=bz+so.y
				var w0:=((vb.y-vc.y)*(x-vc.x)+(vc.x-vb.x)*(z-vc.y))/den
				var w1:=((vc.y-va.y)*(x-vc.x)+(va.x-vc.x)*(z-vc.y))/den
				if w0>=-1e-4 and w1>=-1e-4 and w0+w1<=1.0001:
					mask[iz*nx+ix]=1
					break
func build_village_built_mask():
	vroad.resize(VR_NX*VR_NZ);vroad.fill(0)
	vroad_fine.resize(VRF_NX*VRF_NZ);vroad_fine.fill(0)
	var targets:Array=[["EnvironmentMeshes/RoadAndParking",[0,1,2,3,4]],["EnvironmentMeshes/RoadDetails",[0,1,2]]]
	for tg in targets:
		var mi:=scene.get_node_or_null(str(tg[0])) as MeshInstance3D
		if mi==null:continue
		for s in tg[1]:
			var arr:=mi.mesh.surface_get_arrays(int(s))
			var vs: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var ids=arr[Mesh.ARRAY_INDEX]
			var tc:=int(ids.size())/3 if ids!=null else int(vs.size())/3
			for t in tc:
				var ia:=int(ids[t*3]) if ids!=null else t*3
				var ib:=int(ids[t*3+1]) if ids!=null else t*3+1
				var ic:=int(ids[t*3+2]) if ids!=null else t*3+2
				var A:=Vector2(vs[ia].x,vs[ia].z);var B:=Vector2(vs[ib].x,vs[ib].z);var C:=Vector2(vs[ic].x,vs[ic].z)
				raster_tri(vroad,VR_NX,VR_NZ,VR_X0,VR_Z0,1.0,A,B,C)
				raster_tri(vroad_fine,VRF_NX,VRF_NZ,VR_X0,VR_Z0,0.5,A,B,C)
	# dilate the coarse mask by one cell (1 m safety margin around every built surface)
	var dil:=PackedByteArray();dil.resize(VR_NX*VR_NZ);dil.fill(0)
	for iz in VR_NZ:
		for ix in VR_NX:
			if vroad[iz*VR_NX+ix]==0:continue
			for dz in range(-1,2):
				var jz:=iz+dz
				if jz<0 or jz>=VR_NZ:continue
				for dx in range(-1,2):
					var jx:=ix+dx
					if jx<0 or jx>=VR_NX:continue
					dil[jz*VR_NX+jx]=1
	vroad=dil
func on_village_built(x:float,z:float)->bool:
	if vroad_fine.is_empty():return false
	var fx:=int(floor((x-VR_X0)/0.5));var fz:=int(floor((z-VR_Z0)/0.5))
	if fx<0 or fx>=VRF_NX or fz<0 or fz>=VRF_NZ:return false
	return vroad_fine[fz*VRF_NX+fx]!=0
func scatter_village(kind:String,want:int,x0:float,x1:float,z0:float,z1:float,sc_min:float,sc_max:float,clump_min:int,clump_max:int,spread:float):
	var placed:=0;var guard:=0
	while placed<want and guard<want*160:
		guard+=1
		var cx:=rng.randf_range(x0,x1);var cz:=rng.randf_range(z0,z1)
		if on_village_built(cx,cz):continue
		var cy:=open_ground_y(cx,cz)
		if is_nan(cy):continue
		var cn:=rng.randi_range(clump_min,clump_max)
		for cj in cn:
			if placed>=want:break
			var x:=cx;var z:=cz;var y:=cy
			if cj>0:
				var a:=rng.randf()*TAU;var r:=rng.randf_range(0.25,spread);x+=cos(a)*r;z+=sin(a)*r
				if on_village_built(x,z):continue
				y=open_ground_y(x,z)
				if is_nan(y):continue
			queue_grass(kind,x,z,y-.03,rng.randf()*TAU,rng.randf_range(sc_min,sc_max),rng.randf_range(.85,1.2))
			placed+=1
func build_village_roadside():
	# Dress BOTH sides of the village street with a nearly continuous fringe of small grass/flowers
	# right beside the shoulder plus a looser outer drift (mask guarantees nothing lands on the road).
	var near:=PackedFloat32Array();near.resize(VR_NX*VR_NZ);near.fill(99.0)
	for iz in VR_NZ:
		for ix in VR_NX:
			if vroad[iz*VR_NX+ix]==0:continue
			for dz in range(-7,8):
				var jz:=iz+dz
				if jz<0 or jz>=VR_NZ:continue
				for dx in range(-7,8):
					var jx:=ix+dx
					if jx<0 or jx>=VR_NX:continue
					var d:=sqrt(float(dx*dx+dz*dz))
					if d>7.5:continue
					var j:=jz*VR_NX+jx
					if d<near[j]:near[j]=d
	var fringe_kinds:Array=[["lawn",24],["clover",20],["wildflower",24],["meadow",24],["fern",4],["tall",4]]
	var drift_kinds:Array=[["meadow",28],["wildflower",22],["lawn",12],["clover",12],["tall",14],["fern",7],["dry",4],["pampas",1]]
	var f_count:=0;var d_count:=0
	for iz in VR_NZ:
		for ix in VR_NX:
			var idx:=iz*VR_NX+ix
			if vroad[idx]!=0:continue
			var dist:=near[idx]
			if dist>7.0:continue
			var cx:=VR_X0+ix;var cz:=VR_Z0+iz
			if dist<=1.5:
				# fringe: right beside the sandy shoulder, small plants
				if rng.randf()>0.62:continue
				var fn:=1 if rng.randf()<0.78 else 2
				for fj in fn:
					var jx0:=cx+rng.randf_range(-0.36,0.36)+(rng.randf_range(-0.55,0.55) if fj>0 else 0.0)
					var jz0:=cz+rng.randf_range(-0.36,0.36)+(rng.randf_range(-0.55,0.55) if fj>0 else 0.0)
					if on_village_built(jx0,jz0):continue
					var fy:=open_ground_y(jx0,jz0)
					if is_nan(fy):continue
					var roll:=rng.randi_range(0,99);var pick:="meadow"
					for item in fringe_kinds:
						if roll<int(item[1]):pick=str(item[0]);break
						roll-=int(item[1])
					queue_grass(pick,jx0,jz0,fy-.03,rng.randf()*TAU,rng.randf_range(.55,.92),rng.randf_range(.85,1.2))
					f_count+=1
			else:
				# outer drift: looser clumps with a few taller accents
				if rng.randf()>0.11:continue
				var dn:=rng.randi_range(1,3)
				for dj in dn:
					var jx1:=cx+rng.randf_range(-0.42,0.42);var jz1:=cz+rng.randf_range(-0.42,0.42)
					if dj>0:
						var da:=rng.randf()*TAU;var dr:=rng.randf_range(0.35,0.85);jx1+=cos(da)*dr;jz1+=sin(da)*dr
					if on_village_built(jx1,jz1):continue
					var dy:=open_ground_y(jx1,jz1)
					if is_nan(dy):continue
					var roll2:=rng.randi_range(0,99);var pick2:="meadow"
					for item2 in drift_kinds:
						if roll2<int(item2[1]):pick2=str(item2[0]);break
						roll2-=int(item2[1])
					var sc:=rng.randf_range(.68,1.08)
					if pick2=="pampas":sc=rng.randf_range(.75,.95)
					queue_grass(pick2,jx1,jz1,dy-.03,rng.randf()*TAU,sc,rng.randf_range(.85,1.2))
					d_count+=1
	print("VILLAGE_ROADSIDE fringe=",f_count," drift=",d_count)
func build_village_layer():
	# Small grass + flowers around the original home, neighbour plots, pond banks and both sides of
	# the village street (only open terrain accepted, so the asphalt and buildings stay clean).
	phys_space=scene.get_world_3d().direct_space_state
	phys_rid=scene.get_node("Player").get_rid()
	build_village_built_mask()
	build_village_roadside()
	# home area: dense cottage-style scatter around the courtyard and the street in front of it
	scatter_village("wildflower",150,-44,58,-24,40,.62,1.0,1,3,.7)
	scatter_village("clover",120,-44,58,-24,40,.85,1.4,1,3,.55)
	scatter_village("lawn",110,-44,58,-24,40,.55,.9,2,4,.75)
	scatter_village("meadow",120,-44,58,-24,40,.55,.9,2,4,.85)
	scatter_village("tall",34,-44,58,-24,40,.7,1.0,1,3,.6)
	scatter_village("fern",28,-44,58,-24,40,.8,1.2,1,2,.6)
	scatter_village("dry",18,-44,58,-24,40,.6,.9,1,3,.6)
	scatter_village("pampas",10,-44,58,-24,40,.8,1.05,1,1,0.0)
	# wider village (neighbour plots, pond banks, hillside): lighter filler
	scatter_village("wildflower",80,-80,150,-112,42,.62,1.0,1,3,.7)
	scatter_village("clover",70,-80,150,-112,42,.85,1.4,1,3,.55)
	scatter_village("lawn",60,-80,150,-112,42,.55,.9,2,4,.75)
	scatter_village("meadow",70,-80,150,-112,42,.55,.9,2,4,.85)
	scatter_village("tall",30,-80,150,-112,42,.7,1.0,1,3,.6)
	scatter_village("fern",20,-80,150,-112,42,.8,1.2,1,2,.6)
	scatter_village("dry",18,-80,150,-112,42,.6,.9,1,3,.6)
	scatter_village("pampas",12,-80,150,-112,42,.8,1.05,1,1,0.0)
func build_grass_layer():
	build_road_grid()
	# Physics is needed for the raycast placement around the original village home area.
	for _pf in 5:await physics_frame
	build_village_layer()
	# --- 1. RiversideHouse yard (house-local coords, on top of the Yard box): lawn, clover, wildflower.
	var yard_y:=HOUSE_POS.y+0.04
	var guard:=0;var n:=0
	while n<250 and guard<6000:
		guard+=1
		var lx:=rng.randf_range(-6.15,6.15);var lz:=rng.randf_range(-5.15,6.15)
		if not yard_ok(lx,lz):continue
		var w:=house_world(lx,lz)
		queue_grass("lawn",w.x,w.y,yard_y,rng.randf()*TAU,rng.randf_range(.8,1.3),rng.randf_range(.8,1.25));n+=1
	guard=0;n=0
	while n<66 and guard<3000:
		guard+=1
		var lx:=rng.randf_range(-6.15,6.15);var lz:=rng.randf_range(-5.15,6.15)
		if not yard_ok(lx,lz):continue
		var w:=house_world(lx,lz)
		queue_grass("clover",w.x,w.y,yard_y,rng.randf()*TAU,rng.randf_range(.9,1.45),rng.randf_range(.9,1.2));n+=1
	guard=0;n=0
	while n<26 and guard<3000:
		guard+=1
		var lx:=rng.randf_range(-6.15,6.15);var lz:=rng.randf_range(-5.15,6.15)
		if not yard_ok(lx,lz):continue
		if not (lz>3.5 or lz<-3.3 or absf(lx)>4.2):continue
		var w:=house_world(lx,lz)
		queue_grass("wildflower",w.x,w.y,yard_y,rng.randf()*TAU,rng.randf_range(.72,1.0),rng.randf_range(.85,1.15));n+=1
	# --- 2. Cottage-garden ring around the yard slab (on terrain): small grass + flowers + a few accents.
	ring_grass("lawn",180,-19.0,19.0,-16.0,20.0,.55,.95,2,4,.8)
	ring_grass("meadow",130,-19.0,19.0,-16.0,20.0,.55,.95,2,4,.8)
	ring_grass("clover",110,-19.0,19.0,-16.0,20.0,.9,1.5,2,4,.7)
	ring_grass("wildflower",140,-19.0,19.0,-16.0,20.0,.7,1.1,2,4,.9)
	ring_grass("tall",28,-19.0,19.0,-16.0,20.0,.75,1.05,1,2,.6)
	ring_grass("fern",30,-19.0,19.0,-16.0,20.0,.9,1.35,1,2,.6)
	ring_grass("dry",20,-19.0,19.0,-16.0,20.0,.6,.95,1,2,.6)
	ring_grass("pampas",8,-19.0,19.0,-16.0,20.0,.8,1.05,1,1,0.0)
	for l in [[-8.6,5.6],[8.7,5.0],[-8.2,-6.6],[8.8,-6.3],[9.2,-1.2]]:
		var w:=house_world(l[0],l[1])
		if free_spot_ring(w.x,w.y):
			queue_grass("pampas",w.x,w.y,terrain_mesh_y(w.x,w.y)-.03,rng.randf()*TAU,rng.randf_range(.9,1.15),rng.randf_range(.9,1.15))
	# --- 3. Paddy field: planted rows inside the far-bank loop road.
	for iz in 30:
		for ix in 48:
			var x:=PADDY_X0+(ix+0.5)*(PADDY_X1-PADDY_X0)/48.0+rng.randf_range(-.2,.2)
			var z:=PADDY_Z0+(iz+0.5)*(PADDY_Z1-PADDY_Z0)/30.0+rng.randf_range(-.2,.2)
			queue_grass("paddy",x,z,terrain_mesh_y(x,z)-.03,rng.randf()*TAU,rng.randf_range(.9,1.15),rng.randf_range(.9,1.15))
	# --- 4. River reeds: tufts on both banks just above the beach line, all along the river.
	var rx:=-784.0
	while rx<784.0:
		for side: float in [-1.0,1.0]:
			if rng.randf()>0.6:continue
			if absf(rx-140.0)<8.0 or absf(rx+230.0)<8.0:continue
			for j in rng.randi_range(1,2):
				var x:=rx+rng.randf_range(-1.5,1.5)
				if absf(x-140.0)<6.0 or absf(x+230.0)<6.0:continue
				var z:float=river_z(x)+side*rng.randf_range(28.1,31.2)
				if road_dist(x,z,7.0)<5.0:continue
				queue_grass("reeds",x,z,terrain_mesh_y(x,z)-.04,rng.randf()*TAU,rng.randf_range(.8,1.2),rng.randf_range(.85,1.2))
		rx+=5.0
	# --- 5. Pampas accents along the far-bank loop road (alternating sides).
	var acc:=0.0;var side_sign:=1.0
	for k in range(2,road_points.size()-2):
		var rp:=road_points[k]
		acc+=Vector2(rp.x-road_points[k-1].x,rp.z-road_points[k-1].z).length()
		if acc<24.0:continue
		if rp.z>river_z(rp.x)-35.0:continue
		var tg:=Vector2(road_points[k+2].x-road_points[k-2].x,road_points[k+2].z-road_points[k-2].z).normalized()
		var nrm:=Vector2(-tg.y,tg.x)*side_sign
		var off:=rng.randf_range(5.8,7.6)
		var x:=rp.x+nrm.x*off;var z:=rp.z+nrm.y*off
		if free_spot(x,z,5.3,0.0,2.0):
			queue_grass("pampas",x,z,terrain_mesh_y(x,z)-.03,rng.randf()*TAU,rng.randf_range(.85,1.15),rng.randf_range(.85,1.2))
			if rng.randf()<0.5:
				var x2:=x+tg.x*1.3+rng.randf_range(-.3,.3);var z2:=z+tg.y*1.3+rng.randf_range(-.3,.3)
				if free_spot(x2,z2,5.3,0.0,2.0):queue_grass("pampas",x2,z2,terrain_mesh_y(x2,z2)-.03,rng.randf()*TAU,rng.randf_range(.8,1.0),rng.randf_range(.85,1.2))
			acc=0.0;side_sign=-side_sign
	# --- 5b. Roadside flowers & grass on BOTH sides of the whole connected route:
	# a nearly continuous fringe of small grass/flowers right beside the shoulder plus a looser outer drift.
	var fringe_kinds:Array=[["meadow",34],["lawn",16],["wildflower",18],["clover",16],["tall",8],["fern",5],["dry",3]]
	var drift_kinds:Array=[["meadow",30],["wildflower",20],["tall",16],["clover",12],["fern",8],["dry",8],["lawn",4],["pampas",2]]
	var v2_acc:=0.0
	for vk in range(1,road_points.size()-1):
		var vrp:=road_points[vk]
		v2_acc+=Vector2(vrp.x-road_points[vk-1].x,vrp.z-road_points[vk-1].z).length()
		if v2_acc<1.15:continue
		v2_acc=0.0
		if absf(vrp.z-river_z(vrp.x))<36.0:continue
		if absf(vrp.x-140.0)<11.0 or absf(vrp.x+230.0)<11.0:continue
		var vtg:=Vector2(road_points[vk+1].x-road_points[vk-1].x,road_points[vk+1].z-road_points[vk-1].z).normalized()
		var vnrm:=Vector2(-vtg.y,vtg.x)
		for vside: float in [1.0,-1.0]:
			# fringe: small grass + flowers right next to the shoulder, nearly continuous on both sides
			if rng.randf()<0.82:
				var vf_n:=1 if rng.randf()<0.85 else 2
				for vf in vf_n:
					var voff:=rng.randf_range(5.12,5.95)+vf*rng.randf_range(0.35,0.9)
					var valong:=rng.randf_range(-0.55,0.55)
					var vx:=vrp.x+vnrm.x*vside*voff+vtg.x*valong;var vz:=vrp.z+vnrm.y*vside*voff+vtg.y*valong
					if not free_spot(vx,vz,5.05,1.5):continue
					if absf(vz-river_z(vx))<35.0:continue
					var vroll:=rng.randi_range(0,99);var vpick:="meadow"
					for vitem in fringe_kinds:
						if vroll<int(vitem[1]):vpick=str(vitem[0]);break
						vroll-=int(vitem[1])
					# fringe plants are deliberately small ("chote ghash aur phool")
					queue_grass(vpick,vx,vz,terrain_mesh_y(vx,vz)-.03,rng.randf()*TAU,rng.randf_range(.6,.98),rng.randf_range(.85,1.2))
			# outer drift: looser mix of heights, some flowers and the odd pampas plume
			if rng.randf()<0.42:
				var vd_n:=1 if rng.randf()<0.7 else 2
				for vd in vd_n:
					var voff2:=rng.randf_range(6.4,9.8)+vd*rng.randf_range(0.6,1.8)
					var valong2:=rng.randf_range(-0.9,0.9)
					var vx2:=vrp.x+vnrm.x*vside*voff2+vtg.x*valong2;var vz2:=vrp.z+vnrm.y*vside*voff2+vtg.y*valong2
					if not free_spot(vx2,vz2,5.05,1.5):continue
					if absf(vz2-river_z(vx2))<35.0:continue
					var vroll2:=rng.randi_range(0,99);var vpick2:="meadow"
					for vitem2 in drift_kinds:
						if vroll2<int(vitem2[1]):vpick2=str(vitem2[0]);break
						vroll2-=int(vitem2[1])
					var vsc:=rng.randf_range(.72,1.12)
					if vpick2=="pampas":vsc=rng.randf_range(.7,.95)
					queue_grass(vpick2,vx2,vz2,terrain_mesh_y(vx2,vz2)-.03,rng.randf()*TAU,vsc,rng.randf_range(.85,1.2))
	# --- 6. Meadow carpet + wild clumps: far bank and the new southern plain.
	# Clumped drifts (2-5 tufts per clump); counts trimmed a little to keep room for the roadside/house layers.
	scatter_grass("meadow",1400,-784,784,-816,-212,5.5,0.0,.8,1.3,2,5,1.3)
	scatter_grass("meadow",640,-784,784,178,560,5.5,0.0,.8,1.3,2,5,1.5)
	scatter_grass("dry",340,-784,784,-816,-212,5.5,0.0,.8,1.35,2,5,1.1)
	scatter_grass("dry",560,-784,784,178,560,5.5,0.0,.8,1.35,2,5,1.3)
	scatter_grass("wildflower",190,-784,784,-816,-212,5.5,0.0,.8,1.15,2,4,.7)
	scatter_grass("wildflower",80,-784,784,178,560,5.5,0.0,.8,1.15,2,4,.7)
	scatter_grass("clover",80,-784,784,-816,-212,5.5,0.0,.9,1.5,1,3,.45)
	scatter_grass("clover",40,-784,784,178,560,5.5,0.0,.9,1.5,1,3,.5)
	scatter_grass("tall",640,-784,784,-816,-212,6.5,0.0,.8,1.15,2,5,.8)
	scatter_grass("tall",330,-784,784,178,560,6.5,0.0,.8,1.15,2,5,.9)
	scatter_grass("fern",170,-784,784,-816,-212,5.5,0.0,.9,1.5,2,4,.6)
	scatter_grass("fern",40,-784,784,178,560,5.5,0.0,.9,1.4,1,3,.6)
	scatter_grass("pampas",32,-784,784,-816,-212,6.0,0.0,.85,1.15)
	scatter_grass("pampas",24,-784,784,178,560,6.0,0.0,.85,1.15)
	commit_grass()
