extends RefCounted
## +Z is the bike's nose. All dimensions in metres.
const FRONT := .679
const REAR := .678
const WHEELBASE := FRONT + REAR
const FRONT_RADIUS := .297
const REAR_RADIUS := .307
const STEER_AXIS := Vector3(0,.9047798,-.42588)
const GRAVITY := 20.0

var body: CharacterBody3D
var bike: Node3D
var fork: Node3D
var front: Node3D
var rear: Node3D
var foot_shape: Shape3D
var ride_shape := CapsuleShape3D.new()
var ray := PhysicsRayQueryParameters3D.new()
var probe := KinematicCollision3D.new()
var speed := 0.0
var heading := PI
var steering := 0.0
var lean := 0.0
var pitch := 0.0
var braking := false
var blocked := false
var grounded := true
var compression := 0.0
var foot_down := 1.0
var tuck := 0.0
var travel := 0.0
var camera_delay := 0.0
var engine := AudioStreamPlayer.new()
var tail_light: StandardMaterial3D
var gear := 0
const UP := [6.6,11.5,16.5]
const RATIOS := [460.0,336.0,268.0,231.0]

func _init(player: CharacterBody3D, apache: Node3D):
	body = player
	bike = apache
	fork = bike.get_node("Steering")
	front = fork.get_node("FrontWheel")
	rear = bike.get_node("RearWheel")
	ray.exclude = [body.get_rid()]
	ray.collision_mask = body.collision_mask
	foot_shape = body.get_node("Body").shape
	ride_shape.height = 1.72
	ride_shape.radius = .334
	engine.stream = preload("res://player/motor.res")
	engine.name = "Engine"
	bike.add_child(engine)
	var frame := bike.get_node("Frame") as MeshInstance3D
	var lamp := (frame.mesh as ArrayMesh).surface_find_by_name("Ruby lens")
	if lamp >= 0:
		tail_light = frame.mesh.surface_get_material(lamp).duplicate()
		tail_light.emission_enabled = true
		tail_light.emission = Color("ff1506")
		tail_light.emission_energy_multiplier = .02
		frame.set_surface_override_material(lamp,tail_light)

func start(yaw: float):
	engine.volume_db = -28
	engine.pitch_scale = .49
	engine.play()
	gear = 0
	heading = yaw
	grounded = true
	foot_down = 1.0
	tuck = 0
	camera_delay = 0
	body.get_node("Body").shape = ride_shape
	body.floor_snap_length = .32
	body.floor_constant_speed = true
	body.floor_block_on_wall = false
	body.wall_min_slide_angle = 0
	body.max_slides = 8
	suspension(Vector3.BACK.rotated(Vector3.UP,heading),1.0)
	bike.reset_physics_interpolation()

func stop():
	engine.stop()
	if tail_light: tail_light.emission_energy_multiplier = .02
	body.get_node("Body").shape = foot_shape
	body.floor_constant_speed = false
	body.floor_block_on_wall = true
	body.wall_min_slide_angle = deg_to_rad(15)
	body.max_slides = 6
	speed = 0
	steering = 0
	lean = 0
	compression = 0
	pitch = 0
	blocked = false
	braking = false
	bike.rotation.z = 0
	fork.basis = Basis.IDENTITY
	front.position = Vector3(0,FRONT_RADIUS-.798,FRONT-.443)
	rear.position = Vector3(0,REAR_RADIUS,-REAR)

func update(axis: Vector2,fast: bool,held: bool,dt: float):
	var previous := body.position
	var old_speed := speed
	var throttle := clampf(-axis.y*1.12,-1,1)
	var brake := braking or held
	var stopping := brake or speed*throttle < -.01
	var vmax := (20.5 if fast else 13.5) if throttle > 0 else 3.1
	var drive_force := (7.7-.19*absf(speed)) if throttle > 0 else 4.6
	var drag := 1.4+.008*speed*speed
	var acceleration := 15.5 if stopping else (drag if absf(throttle)<.05 else drive_force)
	if grounded:
		speed = move_toward(speed,0 if stopping else throttle*vmax,dt*acceleration)
		if is_zero_approx(speed): braking = false

	# Bicycle model. At speed, limit lateral acceleration and lean into the turn.
	var v := absf(speed)
	var yaw_limit := minf(1.36,11.6/maxf(v,1))
	var limit := minf(.54,atan(WHEELBASE*yaw_limit/maxf(v,.1)))
	var steer_input := clampf(axis.x*1.18,-1,1)
	var response := 22.0 if is_zero_approx(steer_input) or steering*steer_input>0 else 12.0
	steering = lerpf(steering,-steer_input*limit,1-exp(-response*dt))
	var rate := speed*tan(steering)/WHEELBASE
	if grounded:
		# At walking pace the rider can paddle the bike around a tight corner.
		if v < 1.8:
			rate = lerpf(-steer_input*1.12*(-1 if speed < -.05 else 1),rate,v/1.8)
		heading += rate*dt
	var forward := Vector3.BACK.rotated(Vector3.UP,heading)
	var velocity := forward*speed
	blocked = false
	if v > .001:
		velocity = avoid_wall(velocity,dt)
	var motion := velocity*dt
	if grounded and motion.length_squared() > .000001:
		climb_lip(motion)
	body.velocity = velocity
	body.velocity.y = minf(0,body.get_real_velocity().y) - GRAVITY*dt if not grounded else -GRAVITY*dt
	body.move_and_slide()
	grounded = body.is_on_floor()
	var actual := body.position-previous
	var meters := actual.dot(forward)
	if body.is_on_wall() and absf(meters) < absf(speed*dt)*.25:
		speed = meters/dt
		blocked = absf(speed)<.4
	var rolled := signf(meters)*sqrt(meters*meters+minf(actual.y*actual.y,.25*meters*meters))
	if absf(meters)<.0001: rolled = 0
	travel += rolled
	rear.rotate_x(rolled/REAR_RADIUS)
	front.rotate_x(rolled/(FRONT_RADIUS*cos(steering)))
	var target_lean := clampf(-atan(rate*speed/9.81)*.53,-.40,.40)
	var recovery := 10.0 if absf(target_lean)<absf(lean) else 6.8
	lean = lerpf(lean,target_lean,1-exp(-recovery*dt))
	foot_down = move_toward(foot_down,1.0-smoothstep(.12,1.8,absf(speed)),dt*4)
	tuck = lerpf(tuck,smoothstep(1,19,absf(speed)),1-exp(-4*dt))
	compression = lerpf(compression,clampf((absf(speed)-absf(old_speed))/dt*.002,-.038,.014),1-exp(-10*dt))
	suspension(forward,dt)
	engine_feedback(dt,throttle,stopping)

func engine_feedback(dt: float,throttle: float,stopping: bool):
	var v := maxf(0,speed)
	if gear < UP.size() and v > UP[gear]: gear += 1
	if gear > 0 and v < UP[gear-1] - 1.9: gear -= 1
	var load := throttle if throttle > 0 and not stopping and not blocked else 0.0
	var rpm := maxf(1450.0+load*620,v*float(RATIOS[gear])+780+load*450)
	engine.pitch_scale = lerpf(engine.pitch_scale,rpm/3000.0,1-exp(-7*dt))
	engine.volume_db = lerpf(engine.volume_db,-26+load*9+v*.16,1-exp(-8*dt))
	if tail_light: tail_light.emission_energy_multiplier = 3.0 if stopping else .22

# Sweep above kerb height so a wall stops the tyre, not the rider's centre.
# For grazing hits, carry momentum along the wall instead of damping it every tick.
func avoid_wall(velocity: Vector3, dt: float) -> Vector3:
	var dir := velocity.normalized()
	var sweep := dir*(.68+velocity.length()*dt)
	sweep.y = -tan(pitch)*signf(speed)*sweep.length()
	var start := body.global_transform.translated(Vector3.UP*.22)
	if not body.test_move(start,sweep,probe): return velocity
	var n := probe.get_normal()
	if absf(n.y)>.6: return velocity
	n.y = 0
	n = n.normalized()
	var impact := -dir.dot(n)
	if impact < .001: return velocity
	if impact > .81:
		var distance := maxf(probe.get_travel().dot(dir)-.68,0)
		speed = 0
		blocked = true
		return dir*minf(distance/dt,velocity.length())
	var tangent := dir.slide(n).normalized()
	var desired := tangent*signf(speed)
	heading = rotate_toward(heading,atan2(desired.x,desired.z),dt*3.8)
	return (tangent+n*.045)*absf(speed)*sqrt(1-impact*impact)

# Step up only if both the overhead clearance and the landing are free.
func climb_lip(motion: Vector3):
	var from := body.global_transform
	if not body.test_move(from,motion,probe) or probe.get_normal().y > .68: return
	var lift := Vector3.UP*.21
	if body.test_move(from,lift) or body.test_move(from.translated(lift),motion): return
	if not body.test_move(from.translated(lift+motion),-lift,probe): return
	var rise := lift.y+probe.get_travel().y
	if probe.get_normal().y>.68 and rise>.002 and rise<=.21:
		body.position.y += rise+.002

func road_height(point: Vector3) -> float:
	ray.from = point + Vector3.UP*.56
	ray.to = point - Vector3.UP*.68
	var hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < .64: return point.y
	return hit.position.y

func suspension(forward: Vector3,dt: float):
	var pos := body.global_position
	var fy := road_height(pos+forward*FRONT)
	var ry := road_height(pos-forward*REAR)
	var slope := clampf(atan2(ry-fy,WHEELBASE),-.6,.6)
	var center := pos.y
	if grounded:
		center += clampf((fy+ry)*.5-pos.y,-.12,.17)
	else:
		slope = pitch*.96
	pitch = lerpf(pitch,slope-compression,1-exp(-18*dt))
	bike.global_position = Vector3(pos.x,center+.004+compression*.32,pos.z)
	bike.rotation = Vector3(pitch,heading,lean)
	fork.basis = Basis(STEER_AXIS,steering)
	# Fork rake also changes front axle height at full lock.
	var front_rest := Vector3(0,FRONT_RADIUS-.798,FRONT-.443)
	var front_y := (bike.global_transform*(fork.transform*front_rest)).y
	var rear_y := (bike.global_transform*Vector3(0,REAR_RADIUS,-REAR)).y
	var f := clampf(fy+FRONT_RADIUS*cos(lean)-front_y,-.07,.07) if grounded else 0.0
	var r := clampf(ry+REAR_RADIUS*cos(lean)-rear_y,-.07,.07) if grounded else 0.0
	front.position = front_rest + STEER_AXIS*f
	rear.position.y = REAR_RADIUS+r
