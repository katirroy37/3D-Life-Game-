extends Node3D
## Use local copies so stripping FBX root motion never modifies the imported asset.
const WALK := "Boy_Rig|Boy_RigAction"
const RUN := "mixamo_com"
@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var skeleton: Skeleton3D = $Boy_Rig/Skeleton3D
var state := "idle"

func _ready() -> void:
	rotation.y = PI
	skeleton.reset_bone_poses()
	var clips := AnimationLibrary.new()
	for source in [WALK, RUN]:
		var clip: Animation = anim.get_animation(source).duplicate()
		for i in range(clip.get_track_count()-1, -1, -1):
			var path := str(clip.track_get_path(i))
			if path == "Boy_Rig" or path.ends_with(":root"):
				clip.remove_track(i)
		clip.loop_mode = Animation.LOOP_LINEAR
		clips.add_animation("walk" if source == WALK else "run", clip)
	clips.add_animation("idle", make_pose(false))
	clips.add_animation("jump", make_pose(true))
	anim.add_animation_library("foot", clips)
	anim.play("foot/idle")
	anim.advance(0.0)

func make_pose(jump: bool) -> Animation:
	var clip := Animation.new()
	clip.length = .6 if jump else 3.0
	if not jump:
		clip.loop_mode = Animation.LOOP_LINEAR
	# Local X bends the limbs of this rig. Keep the boots planted in idle.
	var angles := {"spine": 6.0, "thigh.L": -39.0, "thigh.R": -12.0,
		"shin.L": 56.0, "shin.R": 42.0, "upper_arm.L": -22.0,
		"upper_arm.R": 26.0, "forearm.L": -35.0, "forearm.R": -42.0}
	for i in range(1, skeleton.get_bone_count()):
		var bone := skeleton.get_bone_name(i)
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("Boy_Rig/Skeleton3D:" + bone))
		var rest := skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		for step in 5:
			var t := float(step)/4.0
			var angle := 0.0
			if jump:
				angle = angles.get(bone, 0.0) * (0.44 + .56*sin(PI*t))
			elif bone == "chest":
				angle = 1.4*sin(TAU*t)
			elif bone.begins_with("forearm"):
				angle = -7.0 + 1.6*sin(TAU*t)
			clip.rotation_track_insert_key(track, t*clip.length, rest*Quaternion(Vector3.RIGHT, deg_to_rad(angle)))
	var hips := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hips, NodePath("Boy_Rig/Skeleton3D:hips"))
	clip.position_track_insert_key(hips, 0, skeleton.get_bone_rest(skeleton.find_bone("hips")).origin)
	return clip

func update_motion(velocity: Vector3, grounded: bool, delta: float) -> void:
	var planar := Vector2(velocity.x, velocity.z)
	var speed := planar.length()
	if speed > .12:
		rotation.y = lerp_angle(rotation.y, atan2(planar.x,planar.y), 1.0-exp(-15.0*delta))
	var next := "idle"
	if not grounded:
		next = "jump"
	elif speed > 3.3:
		next = "run"
	elif speed > .12:
		next = "walk"
	if state != next:
		state = next
		anim.play("foot/"+state, .12)
	match state:
		"walk": anim.speed_scale = clampf(speed / 1.5, .4, 2.0)
		"run": anim.speed_scale = clampf(speed / 5.0, .7, 1.4)
		_: anim.speed_scale = 1.0
