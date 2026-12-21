extends SceneTree
## Reproducible offline terrain pass. No generation on Android or in the browser.
const OUT := "res://environment/terrain/"
const SRC := "res://environment/assets/river/"
const WIDTH := 641
const DEPTH := 561
const STEP := 2.5
const SCENE := "res://environment/VillageEnvironment.tscn"
var ground := PackedFloat32Array()
var original := PackedFloat32Array()
var road := PackedFloat32Array()
var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var mask := Image.create_empty(1536,1920,false,Image.FORMAT_RG8)
var land := Node3D.new()

func _initialize():
	build.call_deferred()

func save(res:Resource,path:String):
	var err := ResourceSaver.save(res,OUT+path,ResourceSaver.FLAG_COMPRESS)
	if err!=OK:
		push_error("Failed to write "+path)
		quit(1)

func sample(grid:PackedFloat32Array,x:float,z:float) -> float:
	var u := clampf((x+800.)/STEP,0,WIDTH-1)
	var v := clampf((570.-z)/STEP,0,DEPTH-1)
	var i := mini(floori(u),WIDTH-2)
	var j := mini(floori(v),DEPTH-2)
	u -= i
	v -= j
	var k := i+j*WIDTH
	if u+v<=1.:return grid[k]*(1.-u-v)+grid[k+1]*u+grid[k+WIDTH]*v
	return grid[k+WIDTH+1]*(u+v-1)+grid[k+1]*(1-v)+grid[k+WIDTH]*(1-u)

func index_of(p:Vector3)->int:
	return roundi((p.x+800.)/STEP)+WIDTH*roundi((570.-p.z)/STEP)

func river(x:float)->float:
	return -186.+7.*sin(x*.014)+3.*sin(x*.031)

func mark_road(path:String,surface:int):
	var mesh:ArrayMesh = load(SRC+path+".res")
	var a:=mesh.surface_get_arrays(surface)
	var verts:PackedVector3Array=a[0]
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	for j in range(0,ids.size(),6):
		var p:Vector3 = (verts[ids[j]]+verts[ids[j+2]])*.5
		var q:Vector3 = (verts[ids[j+1]]+verts[ids[j+5]])*.5
		var start:=Vector2(p.x,p.z)
		var delta:=Vector2(q.x-p.x,q.z-p.z)
		var len2:=maxf(.0001,delta.length_squared())
		var col:=roundi((p.x+800)/STEP)
		var row:=roundi((570-p.z)/STEP)
		for r in range(row-9,row+10):
			for c in range(col-9,col+10):
				var rel:=Vector2(c*STEP-800,570-r*STEP)-start
				var dist:=(rel-delta*clampf(rel.dot(delta)/len2,0,1)).length()
				var k:=r*WIDTH+c
				road[k]=minf(road[k],dist)

func n(x:float,z:float,size:float)->float:
	return noise.get_noise_2d(x/size,z/size)

func relief(p:Vector3,dist:float)->float:
	var x:=p.x
	var z:=p.z
	var bank:=absf(z-river(x))
	var free:=smoothstep(6.,16.,dist)
	# Grade a narrow shelf between the cliff and the flood line for the ghat.
	if x>102. and x<136. and z>=-152.5 and z<=-145.:
		var mix_width:=smoothstep(102.,110.,x)*(1.-smoothstep(130.,136.,x))
		var t:=smoothstep(106.,136.,x)
		var track_height:=.9+1.19*t+(z+150.)*.075
		var rolloff:=smoothstep(-152.49,-150.,z)*(1.-smoothstep(-147.5,-144.8,z))
		return (track_height-p.y)*mix_width*rolloff*smoothstep(3.95,6.,dist)
	if bank<32.:
		# Break up the old ruler-straight shoreline without moving the channel.
		var beach:=smoothstep(22.,26.,bank)*(1.-smoothstep(27.,32.,bank))
		var ford:=smoothstep(4.,15.,absf(x-105.))
		return beach*free*ford*(n(x,180.,22.)*.64+n(x,z,6.)*.26)
	# Flat pads under the three village homes, pond, farm, yard and both road ramps.
	var rural:=smoothstep(1.,1.37,maxf(absf(x)/78.,absf(z+17.)/55.))
	var house:=smoothstep(16.,32.,Vector2(x-26.4,z+340.8).length())
	var field:=smoothstep(0.,13.,maxf(absf(x+43.)-31,absf(z+274.)-20))
	var border:=smoothstep(12.,65.,minf(800.-absf(x),700.-absf(z+130.)))
	var safe:=rural*house*field*free*border*smoothstep(32.,48.,bank)
	if safe<.0001:return 0.
	var big:=n(x,z,83.)
	var mid:=n(x-183,z,21.)
	var hollow:=n(x,z,7.)
	var small:=.32*mid+.19*hollow+.075*n(x,z,3.9)
	var hillside:=smoothstep(3.,28.,p.y)
	var ridge:=hillside*(6.2*mid+1.7*hollow+4.1*big)
	var remote:=smoothstep(1.,2.35,maxf(absf(x)/247.,absf(z+138.)/240.))
	var rolling:=remote*(3.6+big*5.2+mid*1.1)
	var spurs:=remote*clampf((absf(x)+absf(z+130.)-390.)/460.,0,1)
	rolling+=spurs*maxf(0.,n(x+102,z,145.)+.36)*24.
	return safe*(small+ridge+rolling)

func trail(points:Array):
	var prev:Vector2=points[0]
	var travel:=0.
	for i in range(points.size()-1):
		var a:Vector2=points[maxi(0,i-1)]
		var b:Vector2=points[i]
		var c:Vector2=points[i+1]
		var d:Vector2=points[mini(i+2,points.size()-1)]
		var steps:=ceili(b.distance_to(c)*1.8)
		for j in range(1,steps+1):
			var end:=b.cubic_interpolate(c,a,d,float(j)/steps)
			var segment:=end-prev
			var len2:=maxf(.0001,segment.length_squared())
			var uv:=Vector2i((prev+Vector2(192,384))*4)
			for r in range(uv.y-15,uv.y+16):
				for col in range(uv.x-15,uv.x+16):
					if col<0 or r<0 or col>=mask.get_width() or r>=mask.get_height():continue
					var offset:=(Vector2(col,r)+Vector2(.5,.5))*.25-Vector2(192,384)-prev
					var t:=clampf(offset.dot(segment)/len2,0,1)
					var e:=(offset-segment*t).length()
					if e*.25<mask.get_pixel(col,r).r:
						var tread:=.5+.5*cos((travel+t*sqrt(len2)+e*.48)*TAU/.67)
						mask.set_pixel(col,r,Color(e*.25,tread,0))
			travel+=segment.length()
			prev=end

func trails():
	mask.fill(Color(1,0,0))
	# Cart tracks connect the village lanes with grazing land, ghat and fields.
	trail([Vector2(-.6,14.55),Vector2(.45,19),Vector2(5,27),Vector2(21,33),Vector2(42,34),Vector2(58,46),Vector2(74,67),Vector2(111,90)])
	trail([Vector2(5,27),Vector2(-6,35),Vector2(-36,39),Vector2(-54,32),Vector2(-69,19)])
	trail([Vector2(11,9.1),Vector2(11.5,3),Vector2(10,-9),Vector2(20,-19),Vector2(30,-23),Vector2(34,-19)])
	trail([Vector2(-36,10),Vector2(-33,2),Vector2(-31,-22),Vector2(-26,-33),Vector2(-7,-40),Vector2(19,-37),Vector2(32,-32)])
	trail([Vector2(137,-148),Vector2(126,-149.4),Vector2(114,-149.5),Vector2(106,-151),Vector2(102,-155)])
	trail([Vector2(20,-334),Vector2(12,-316),Vector2(-4,-302),Vector2(-21,-298),Vector2(-42,-301),Vector2(-69,-298),Vector2(-81,-289),Vector2(-78,-249),Vector2(-68,-227),Vector2(-77,-216)])
	trail([Vector2(-9,-302),Vector2(-10,-276),Vector2(5,-252),Vector2(38,-247),Vector2(70,-241),Vector2(106,-243),Vector2(136,-250)])
	trail([Vector2(-78,-250),Vector2(-37,-251),Vector2(-15,-246),Vector2(5,-252)])

func wrapped(x:int,z:int,size:float)->float:
	var u:=smoothstep(0.,512.,x)
	var v:=smoothstep(0.,512.,z)
	return lerpf(lerpf(n(x,z,size),n(x-512,z,size),u),lerpf(n(x,z-512,size),n(x-512,z-512,size),u),v)

func soil_material()->ShaderMaterial:
	var im:=Image.create_empty(512,512,false,Image.FORMAT_RGBA8)
	for z in 512:
		for x in 512:
			var broad:=wrapped(x,z,95.)*.45+wrapped(x,z,39.)*.19
			var patch:=wrapped(x,z,30.)*.41+wrapped(x,z,10.)*.23
			var grass:=wrapped(x,z,4.3)*.31+rng.randf_range(-.13,.13)
			im.set_pixel(x,z,Color(.5+broad,.5+patch,.5+grass,rng.randf()).clamp())
	# Tiny oriented blade clusters break up the ground even without geometry.
	for i in 16800:
		var x:=rng.randi_range(0,511)
		var y:=rng.randi_range(0,511)
		var length:=rng.randi_range(2,6)
		var a:=rng.randf_range(-1,1)+n(x,y,47.)*2.
		var light:=rng.randf_range(.13,.91)
		for k in length:
			var u:=(x+roundi(sin(a)*k))&511
			var v:=(y+roundi(cos(a)*k))&511
			var pixel:=im.get_pixel(u,v)
			pixel.b=light
			im.set_pixel(u,v,pixel)
	im.generate_mipmaps()
	var material:=ShaderMaterial.new()
	material.shader=load(OUT+"soil.gdshader")
	material.set_shader_parameter("detail",ImageTexture.create_from_image(im))
	material.set_shader_parameter("paths",ImageTexture.create_from_image(mask))
	return material

func bake_ground():
	var src:ArrayMesh=load(SRC+"GradedLandscape.res")
	var a:=src.surface_get_arrays(0)
	var v:PackedVector3Array=a[0]
	assert(v.size()==WIDTH*DEPTH)
	original.resize(WIDTH*DEPTH)
	ground.resize(WIDTH*DEPTH)
	road.resize(WIDTH*DEPTH)
	road.fill(16)
	mark_road("VillageLane",1)
	mark_road("RiverLane",0)
	var uv:=PackedVector2Array()
	uv.resize(v.size())
	for i in v.size():
		var p:=v[i]
		var key:=index_of(p)
		original[key]=p.y
		p.y+=relief(p,road[key])
		ground[key]=p.y
		v[i]=p
		uv[i]=Vector2(road[key],0.)
	a[Mesh.ARRAY_VERTEX]=v
	a[Mesh.ARRAY_TEX_UV]=uv
	var st:=SurfaceTool.new()
	st.create_from_arrays(a,Mesh.PRIMITIVE_TRIANGLES)
	st.generate_normals()
	var result:=st.commit()
	result.surface_set_material(0,soil_material())
	save(result,"GradedLandscape.res")
	save(result.create_trimesh_shape(),"GradedLandscapeCollision.res")
	print("Terrain ",result.get_aabb())

func offset(x:float,z:float)->float:
	return sample(ground,x,z)-sample(original,x,z)

func track(x:float,z:float)->float:
	var u:=floori((x+192.)*4.)
	var v:=floori((z+384.)*4.)
	if u<0 or v<0 or u>=1536 or v>=1920:return 5.
	return mask.get_pixel(u,v).r*4.
	
func displace_grass():
	for path in ["FarBankMeadowGrass","MeadowGrass_16"]:
		var folder:=SRC if path=="FarBankMeadowGrass" else "res://environment/assets/runtime/"
		var src:ArrayMesh=load(folder+path+".res")
		var result:=ArrayMesh.new()
		for k in src.get_surface_count():
			var a:=src.surface_get_arrays(k)
			var v:PackedVector3Array=a[0]
			for i in v.size():
				v[i].y+=offset(v[i].x,v[i].z)
			var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
			var clean:=PackedInt32Array()
			for i in range(0,ids.size(),3):
				var p:=v[ids[i]]
				if track(p.x,p.z)<1.27:continue
				clean.append(ids[i])
				clean.append(ids[i+1])
				clean.append(ids[i+2])
			a[Mesh.ARRAY_INDEX]=clean
			a[0]=v
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
			result.surface_set_material(k,src.surface_get_material(k))
		save(result,path+".res")

# Distant scenery is outside the playable boundary. Three concentric ranges
# share their foot, with staggered peaks, independently lit triangular planes.
func ridge_point(layer:int,i:int,j:int)->Vector3:
	var a:=TAU*float(i%384)/384.
	var radial:=Vector2(cos(a),sin(a))
	var envelope:=radial/maxf(absf(radial.x),absf(radial.y))
	var base:=envelope*Vector2(800,700)
	var s:=float(j)/10.
	var lift:=smoothstep(0.,.63,s)*(1.-smoothstep(.69,1.,s))
	var radius:=float([0,223,562][layer])+s*float([258,400,525][layer])
	var p:=base+radial*(radius+7.*lift*sin(a*15.+j*7.))
	var height:=float([74,150,238][layer])
	var spine:=base+radial*float([165.,472.,895.][layer])
	var u:=spine.x
	var v:=spine.y
	var peak:=clampf(.71+.34*n(u,v,648.)+.21*n(u,v,246.)+.072*n(u,v,97.)+.03*n(u,v,54.),.18,1.22)
	peak*=.85+.16*cos(a*4.+float(layer)*.94)
	peak+=.044*n(p.x,p.y,87.)
	var y:=-7.+lift*height*peak
	if j==0 and layer==0:y=sample(ground,p.x,p.y-130.)-.01
	if layer==0:
		var mouth:=absf(p.y-130.-river(p.x))
		y=lerpf(-4.,y,smoothstep(24.,61.,mouth))
	return Vector3(p.x,y,p.y-130.)

func emit(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,col:Color,norm:Vector3):
	st.set_color(col)
	st.set_normal(norm)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func range_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,layer:int):
	var normal:=(b-a).cross(c-a).normalized()
	if normal.y<0:normal=-normal
	var h:=(a.y+b.y+c.y)/3.
	var color:Color=[Color(.189,.282,.222),Color(.265,.353,.385),Color(.412,.50,.573)][layer]
	var stone:=smoothstep(.12,.59,1.-normal.y)
	color=color.lerp(Color(.48,.445,.397),stone*.58)
	var sun:=clampf(.74+.39*normal.dot(Vector3(.41,.6,-.68)),.52,1.16)
	color=color*sun
	color=color.lerp(Color(.54,.666,.719),.1+layer*.09)
	color=color.lerp(Color(.715,.726,.704),smoothstep(188.,344.,h)*.63)
	color.a=1.
	emit(st,a,b,c,color,normal)

func scenery(mesh:ArrayMesh,title:String,shader:String)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.name=title
	var mat:=ShaderMaterial.new()
	mat.shader=load(OUT+shader+".gdshader")
	mesh.surface_set_material(0,mat)
	land.add_child(node)
	node.owner=land
	return node

func mountains():
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 3:
		for i in 384:
			for j in 10:
				var a:=ridge_point(layer,i,j)
				var b:=ridge_point(layer,i+1,j)
				var c:=ridge_point(layer,i+1,j+1)
				var d:=ridge_point(layer,i,j+1)
				range_face(st,a,b,d,layer)
				range_face(st,b,c,d,layer)
	var peaks:=scenery(st.commit(),"DistantRanges","ridge")
	peaks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	peaks.layers=2

var crags:=SurfaceTool.new()
var shingle:=SurfaceTool.new()
var rocks:=0
var stones:=0
var big_blocks:Array[Vector3]=[]
func rock_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,center:Vector3,color:Color):
	var normal:=(c-a).cross(b-a).normalized()
	if normal.dot((a+b+c)/3.-center)<0:
		normal=-normal
		var tmp:=a
		a=b
		b=tmp
	var tint:=color*(rng.randf_range(.95,1.04)+.14*normal.y)
	tint.a=1.
	emit(st,a,b,c,tint,normal)

func outcrop(x:float,z:float,r:float,height:float,bank:bool):
	var y:=sample(ground,x,z)
	if sample(road,x,z)<4.65+r*1.65 or track(x,z)<1.55+r:return
	if bank and (y<-.37 or y>1.37 or absf(x-105)<6):return
	var p:=Vector3(x,y,z)
	var large:=height>.38
	if large:
		rocks+=1
		big_blocks.append(Vector3(x,r,z))
	else:stones+=1
	var st:=crags if large else shingle
	var sides:=rng.randi_range(6,9) if large else 5
	var angle:=rng.randf()*TAU
	var long_axis:=Vector3(cos(angle),0,sin(angle))*r
	var short_axis:=Vector3(-sin(angle),0,cos(angle))*r*rng.randf_range(.52,.89)
	var side_shift:=long_axis*rng.randf_range(-.31,.31)
	var c:=Color(.196,.185,.168).lerp(Color(.422,.35,.269),rng.randf())
	if bank:c=Color(.161,.147,.129).lerp(Color(.53,.48,.403),rng.randf())
	if bank and y<.2:c*=.74
	var rings:Array[PackedVector3Array]=[]
	for j in (3 if large else 2):
		var ring:=PackedVector3Array()
		for k in sides:
			var a:=TAU*float(k)/sides+rng.randf_range(-.13,.13)
			var vector:=(long_axis*cos(a)+short_axis*sin(a))*rng.randf_range(.86,1.11)
			var h:=float([-.84,.52,.89][j]) if large else (-.52 if j==0 else .65)
			var ratio:=float([1.,.94,.63][j]) if large else (1. if j==0 else .72)
			var v:=p+ratio*vector+side_shift*maxf(h,0.)+Vector3.UP*height*(h+rng.randf_range(-.14,.12))
			if j==0:v.y=minf(v.y,sample(ground,v.x,v.z)-.05)
			ring.append(v)
		rings.append(ring)
	var center:=p+Vector3.UP*height*.1
	for k in sides:
		var m:=(k+1)%sides
		for j in rings.size()-1:
			var a:=rings[j][k]
			var b:=rings[j][m]
			var d:=rings[j+1][k]
			var e:=rings[j+1][m]
			rock_face(st,a,b,d,center,c)
			rock_face(st,d,b,e,center,c)
		rock_face(st,rings[-1][k],rings[-1][m],p+side_shift+Vector3.UP*height,center,c)

func boulders():
	crags.begin(Mesh.PRIMITIVE_TRIANGLES)
	shingle.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 285:
		var x:=rng.randf_range(-172,203)
		var z:=rng.randf_range(-149,-43)
		var y:=sample(ground,x,z)
		if y<7 or (absf(x)<77 and z> -71):continue
		var r:=rng.randf_range(.95,3.6)
		if y>24 and i%4==0:r*=1.65
		for j in rng.randi_range(2,5):
			var size:=r/(1.+j*.6)
			outcrop(x+rng.randf_range(-r,r),z+rng.randf_range(-r,r),size,size*rng.randf_range(.76,1.58),false)
	# Isolated weathered stacks and talus on the shoulders of the pass.
	for spot in [Vector3(102,5,-112),Vector3(124,4,-115),Vector3(88,4,-99),Vector3(-49,5,-126),Vector3(18,3,-111),Vector3(-105,5,-52),Vector3(75,3,-89)]:
		for i in 9:
			var width:float=spot.y*rng.randf_range(.64,1.12)
			outcrop(spot.x+i*1.6,spot.z+sin(i*1.5)*2,width,width*rng.randf_range(.77,1.67),false)
	for i in 525:
		var x:=rng.randf_range(-791,791)
		var side:=1 if i%2==0 else -1
		var z:=river(x)+side*rng.randf_range(26.,30.)
		for k in rng.randi_range(5,12):
			var size:=rng.randf_range(.065,.30)
			if k==0 and i%4==0:size=rng.randf_range(.41,1.05)
			outcrop(x+rng.randf_range(-2.,2.),z+rng.randf_range(-1.45,1.45),size,size*rng.randf_range(.38,.86),true)
	for j in 270:
		var p:=Vector2(rng.randf_range(-730.,730.),rng.randf_range(-768.,490.))
		if absf(p.x)<263 and absf(p.y+152)<229:continue
		if absf(p.y-river(p.x))<42 or sample(ground,p.x,p.y)<2:continue
		var size:=rng.randf_range(.73,2.25)
		for k in 3:
			outcrop(p.x+rng.randf_range(-2.,2.),p.y+rng.randf_range(-2.,2.),size,size*.77,false)
			size*=.69
	var rock:=scenery(crags.commit(),"ExposedSandstone","boulder")
	var body:=StaticBody3D.new()
	body.name="OutcropCollision"
	rock.add_child(body)
	body.owner=land
	var shape:=CollisionShape3D.new()
	shape.shape=rock.mesh.create_trimesh_shape()
	body.add_child(shape)
	shape.owner=land
	var small:=scenery(shingle.commit(),"RiverShingle","boulder")
	small.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("Rock groups ",rocks," bank stones and scree ",stones)

func limb(st:SurfaceTool,a:Vector3,b:Vector3,r:float,t:float):
	var dir:=(b-a).normalized()
	var base:=dir.cross(Vector3.RIGHT).normalized()
	var color:=Color(.243,.167,.111)
	for i in 6:
		var u:=base.rotated(dir,TAU*i/6.)
		var v:=base.rotated(dir,TAU*(i+1)/6.)
		var center:=(a+b)*.5
		rock_face(st,a+u*r,a+v*r,b+u*t,center,color)
		rock_face(st,b+u*t,b+v*t,a+v*r,center,color)

# Small groves act as landmarks between the village and the open foothills.
# One shared tree mesh per batch and a single collider for the trunks.
func groves():
	var clusters:Dictionary={}
	var roots:=SurfaceTool.new()
	roots.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=0
	for i in 104:
		var mid:=Vector2(rng.randf_range(-764.,764.),rng.randf_range(-145.,524.))
		var taken:Array[Vector2]=[]
		for j in rng.randi_range(4,13):
			var point:=mid+Vector2(rng.randfn(0,16),rng.randfn(0,12))
			var x:=point.x
			var z:=point.y
			if absf(x)>760 or z>530 or z<river(x)+45:continue
			if absf(x)<232 and z<102:continue
			if sample(road,x,z)<12 or track(x,z)<3.9:continue
			var reject:=false
			for q in taken:
				if q.distance_squared_to(point)<31:
					reject=true
					break
			if reject:continue
			var pos:=Vector3(x,sample(ground,x,z)-.12,z)
			var size:=rng.randf_range(.74,1.49)
			var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(size,size*rng.randf_range(.85,1.22),size))
			var group:=Vector2i(floori(x/240.),floori(z/240.))
			if not clusters.has(group):clusters[group]=[]
			clusters[group].append(Transform3D(basis,pos))
			taken.append(point)
			count+=1
			limb(roots,pos-Vector3.UP*.45,pos+Vector3.UP*3.75*size,.43*size,.24*size)
			big_blocks.append(Vector3(x,.55*size,z))
	var grove_mesh:=load("res://environment/vegetation/meshes/mango_a_lod1.res")
	for key in clusters:
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=grove_mesh
		mm.instance_count=clusters[key].size()
		# The headless renderer only persists explicit buffers in a packed scene.
		var transforms:=PackedFloat32Array()
		for tr:Transform3D in clusters[key]:
			for axis in 3:
				transforms.append(tr.basis.x[axis])
				transforms.append(tr.basis.y[axis])
				transforms.append(tr.basis.z[axis])
				transforms.append(tr.origin[axis])
		mm.buffer=transforms
		var trees:=MultiMeshInstance3D.new()
		trees.multimesh=mm
		trees.name="Grove_%d_%d" % [key.x,key.y]
		land.add_child(trees)
		trees.owner=land
	var body:=StaticBody3D.new()
	body.name="GroveTrunks"
	land.add_child(body)
	body.owner=land
	var shape:=CollisionShape3D.new()
	shape.shape=roots.commit().create_trimesh_shape()
	body.add_child(shape)
	shape.owner=land
	print("Outer grove trees ",count)

func build():
	noise.seed=71239
	noise.frequency=1.0
	noise.fractal_type=FastNoiseLite.FRACTAL_NONE
	rng.seed=49037
	land.name="TerrainDetails"
	trails()
	bake_ground()
	displace_grass()
	mountains()
	boulders()
	groves()
	var pack:=PackedScene.new()
	var result:=pack.pack(land)
	assert(result==OK)
	save(pack,"landforms.scn")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../.map-check"))
	var heights:=FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../.map-check/height7.bin"),FileAccess.WRITE)
	heights.store_buffer(ground.to_byte_array())
	heights.store_buffer(original.to_byte_array())
	heights.close()
	var info:=FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../.map-check/placement7.bin"),FileAccess.WRITE)
	info.store_buffer(mask.get_data())
	info.store_buffer(road.to_byte_array())
	info.store_buffer(PackedVector3Array(big_blocks).to_byte_array())
	info.close()
	land.free()
	quit()

