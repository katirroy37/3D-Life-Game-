extends SceneTree
var game
var failed:=0
func _initialize():run.call_deferred()
func check(ok:bool,label:String):
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1
func run():
	game=load("res://environment/VillageEnvironment.tscn").instantiate();root.add_child(game)
	for i in 15:await physics_frame
	game.set_physics_process(false)
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://environment/assets/river/route.json"))
	var space=game.get_world_3d().direct_space_state
	var misses:=0;var discontinuities:=0;var steepest:=0.0
	for i in data.route.size():
		var a=data.route[i];var p=Vector3(a[0],a[1],a[2])
		var q=PhysicsRayQueryParameters3D.create(p+Vector3.UP*40,p-Vector3.UP*12);q.exclude=[game.player.get_rid()]
		var hit=space.intersect_ray(q)
		if hit.is_empty():misses+=1
		elif absf(hit.position.y-p.y)>.4:discontinuities+=1
		if i>0:
			var prev=data.route[i-1];var length=Vector2(p.x-prev[0],p.z-prev[2]).length()
			if length>.001:steepest=maxf(steepest,absf(p.y-prev[1])/length)
	check(misses==0,"All road samples have physical ground")
	check(discontinuities==0,"No terrain blocks the connected road (%d conflicts)" % discontinuities)
	check(steepest<.75,"Road gradient remains walkable: %.3f" % steepest)
	var center:float=data.bridge_center[2]
	# Follow the marked road from the north approach ramp across the deck and down the south ramp.
	var fwd:=0
	for i in data.route.size():
		if data.route[i][2]<=center+48:fwd=i;break
	var f0=data.route[fwd]
	game.player.position=Vector3(f0[0],f0[1]+.2,f0[2])
	var fframes:=0
	var crossed:=false
	while fwd<data.route.size()-1 and fframes<1400:
		var a=data.route[fwd]
		var toward:=Vector3(a[0]-game.player.position.x,0,a[2]-game.player.position.z)
		if toward.length()<.55:
			if a[2]<center-48:crossed=true;break
			fwd+=1;continue
		game.player.velocity=toward.normalized()*12.0+Vector3.DOWN*3.0;game.player.move_and_slide();fframes+=1;await physics_frame
	print("BRIDGE_WALK_END ",game.player.position," frames=",fframes)
	check(crossed or game.player.position.z<center-48,"Crossed full bridge and both approach ramps")
	check(game.player.position.y>.2,"Player stays above the river")
	# Follow the actual road back over the bridge and uphill to the original road.
	var return_index:=0
	for i in data.route.size():
		if data.route[i][2]<center-48:return_index=i;break
	var back=data.route[return_index]
	game.player.position=Vector3(back[0],back[1]+.2,back[2])
	var frames:=0
	while return_index>=0 and frames<4000:
		var a=data.route[return_index]
		var toward:=Vector3(a[0]-game.player.position.x,0,a[2]-game.player.position.z)
		if toward.length()<.55:return_index-=1;continue
		game.player.velocity=toward.normalized()*12+Vector3.DOWN*3
		game.player.move_and_slide();frames+=1;await physics_frame
	check(return_index<0,"Return route crosses bridge and climbs back to original home road")
	game.player.position=Vector3(140,3.3,center)
	for i in 90:
		game.player.velocity=Vector3(8,-2,0);game.player.move_and_slide();await physics_frame
	check(game.player.position.x<143.5,"Bridge safety barrier blocks falling off side")
	var west_z:float=-186+7*sin(-230*.014)+3*sin(-230*.031)
	game.player.position=Vector3(-230,1.2,west_z-55)
	for i in 600:
		game.player.velocity=Vector3(0,-2,12);game.player.move_and_slide();await physics_frame
	print("WEST_END ",game.player.position," target ",west_z+48)
	check(game.player.position.z>west_z+48 and game.player.position.y>.2,"Second bridge crosses back to home bank")
	var last=data.route[-1]
	check(Vector2(last[0]+155,last[2]-23).length()<.01,"Single circuit joins the original west road endpoint")
	game.reset_player();game.set_physics_process(true)
	for i in 30:await physics_frame
	check(game.player.is_on_floor(),"Home spawn remains walkable")
	print("RIVER_CHECK_COMPLETE failures=",failed)
	game.queue_free();await process_frame;quit(failed)
