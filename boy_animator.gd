extends Node3D
## Drives Boy_Rig using lightweight extracted animations (res://characters/boy_animations.res)
## plus procedural idle and sit poses so the character rig never drifts off CharacterBody3D.
const LIB_RES := preload("res://characters/boy_animations.res")

static var _cached_foot_lib: AnimationLibrary = null

@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var skeleton: Skeleton3D = $Boy_Rig/Skeleton3D
var state := "idle"
var sitting := false
var emote := ""
var run_hold := 0.0
var jump_clip := "foot/jump"

func _ready() -> void:
	rotation.y = PI
	skeleton.reset_bone_poses()
	cache_rig()
	align_clothing()
	_merge_skinned_parts()
	if _cached_foot_lib == null:
		var clips: AnimationLibrary = LIB_RES.duplicate() as AnimationLibrary
		clips.add_animation("idle", make_idle_pose())
		clips.add_animation("sit", make_sit_pose())
		clips.remove_animation("walk")
		clips.add_animation("walk", make_walk_cycle())
		clips.add_animation("swim", swim_clip())
		_cached_foot_lib = clips
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	anim.add_animation_library("foot", _cached_foot_lib)
	anim.play("foot/idle")
	anim.advance(0.0)

func make_idle_pose() -> Animation:
	var clip := Animation.new()
	clip.length = 3.0
	clip.loop_mode = Animation.LOOP_LINEAR
	for i in range(1, skeleton.get_bone_count()):
		var bone := skeleton.get_bone_name(i)
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("Boy_Rig/Skeleton3D:" + bone))
		var rest := skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		for step in 5:
			var t := float(step) / 4.0
			var angle := 0.0
			if bone == "chest":
				angle = 1.4 * sin(TAU * t)
			elif bone.begins_with("forearm"):
				angle = -7.0 + 1.6 * sin(TAU * t)
			clip.rotation_track_insert_key(track, t * clip.length, rest * Quaternion(Vector3.RIGHT, deg_to_rad(angle)))
	var hips := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hips, NodePath("Boy_Rig/Skeleton3D:hips"))
	clip.position_track_insert_key(hips, 0, skeleton.get_bone_rest(skeleton.find_bone("hips")).origin)
	return clip

func make_sit_pose() -> Animation:
	var clip := Animation.new()
	clip.length = 3.0
	clip.loop_mode = Animation.LOOP_LINEAR
	# Natural seated/squat-sit pose with boots resting flush on ground (ankle ~0.14m)
	var x_angles := {
		"hips": 8.0,
		"spine": -10.0,
		"chest": 4.0,
		"neck": 4.0,
		"thigh.L": -78.0,
		"thigh.R": -78.0,
		"shin.L": 88.0,
		"shin.R": 88.0,
		"foot.L": -10.0,
		"foot.R": -10.0,
		"upper_arm.L": -20.0,
		"upper_arm.R": -20.0,
		"forearm.L": -42.0,
		"forearm.R": -42.0,
	}
	var y_angles := {
		"thigh.L": -14.0,
		"thigh.R": 14.0,
		"upper_arm.L": 8.0,
		"upper_arm.R": -8.0,
		"forearm.L": -16.0,
		"forearm.R": 16.0,
	}
	for i in range(1, skeleton.get_bone_count()):
		var bone := skeleton.get_bone_name(i)
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("Boy_Rig/Skeleton3D:" + bone))
		var rest := skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		for step in 5:
			var t := float(step) / 4.0
			var ax: float = float(x_angles.get(bone, 0.0))
			var ay: float = float(y_angles.get(bone, 0.0))
			if bone == "chest":
				ax += 1.6 * sin(TAU * t)
			elif bone == "head":
				ax += 1.2 * sin(TAU * t)
			var q := Quaternion(Vector3.UP, deg_to_rad(ay)) * Quaternion(Vector3.RIGHT, deg_to_rad(ax))
			clip.rotation_track_insert_key(track, t * clip.length, rest * q)
	var hips_idx := skeleton.find_bone("hips")
	var hips_rest: Vector3 = skeleton.get_bone_rest(hips_idx).origin
	var hips := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hips, NodePath("Boy_Rig/Skeleton3D:hips"))
	# Lower hips ~0.40m so knees bend naturally and boots stay planted on ground
	clip.position_track_insert_key(hips, 0.0, hips_rest + Vector3(0.0, -0.0034, 0.0))
	return clip

func toggle_sit() -> void:
	emote = ""
	sitting = not sitting

func play_emote(emote_name: String) -> void:
	sitting = false
	emote = "" if emote == emote_name else emote_name

func clear_actions() -> void:
	sitting = false
	emote = ""

func update_motion(velocity: Vector3, grounded: bool, delta: float, move_axis := Vector2.ZERO, cam_yaw := 0.0) -> void:
	var planar := Vector2(velocity.x, velocity.z)
	var speed := planar.length()
	var back_intent := move_axis.y > 0.35 and absf(move_axis.x) < 0.65

	if not grounded or speed > 0.20:
		clear_actions()

	if speed > 0.12:
		var target_yaw := wrapf(cam_yaw + PI, -PI, PI) if back_intent else atan2(planar.x, planar.y)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-15.0 * delta))

	var next := "idle"
	var clip := "foot/idle"
	if not grounded:
		if state != "jump":
			jump_clip = "foot/jump_sprint" if speed > 4.4 else "foot/jump"
		next = "jump"
		clip = jump_clip
		run_hold = 0.0
	elif speed > 0.12:
		if back_intent:
			next = "back"
			clip = "foot/run_back"
			run_hold = 0.0
		elif speed > 3.3:
			next = "run"
			run_hold += delta
			clip = "foot/fast_run" if run_hold > 1.35 else "foot/run"
		else:
			next = "walk"
			clip = "foot/walk"
			run_hold = 0.0
	elif sitting:
		next = "sit"
		clip = "foot/sit"
		run_hold = 0.0
	elif not emote.is_empty() and anim.has_animation("foot/" + emote):
		next = emote
		clip = "foot/" + emote
		run_hold = 0.0
	else:
		run_hold = 0.0

	var prev := state
	state = next
	if anim.current_animation != clip:
		var blend := 0.28 if (prev == "sit" or next == "sit") else 0.14
		anim.play(clip, blend)

	match state:
		"walk": anim.speed_scale = speed / STRIDE
		"back": anim.speed_scale = clampf(speed / 3.4, 0.55, 1.35)
		"run": anim.speed_scale = clampf(speed / 5.0, 0.75, 1.35)
		"jump": anim.speed_scale = 1.25
		_: anim.speed_scale = 1.0

const STRIDE := 1.68 # metres travelled per complete left/right cycle
const TOE_OFF := .56
const WALK_SAMPLES := 100

# Vector components are ankle distance ahead of the hips, height, and boot pitch.
# Roll around the heel, keep the sole stationary, then push off around the toe.
func walk_ankle(t: float) -> Vector3:
	if t <= TOE_OFF:
		var angle := -13.0*(1.0-smoothstep(0,.11,t)) + 38.0*smoothstep(.33,TOE_OFF,t)
		var pivot := -.07176 if angle < 0 else .19
		var a := deg_to_rad(angle)
		var dz := .149*sin(a) + pivot*(cos(a)-1)
		var y := .15*cos(a) + pivot*sin(a)
		return Vector3(.402-STRIDE*t+dz,y,angle)
	# Smooth recovery, with knee flexion early and the heel reaching ahead late.
	var mid := Vector3(-.055,.246,14)
	if t < .76:
		var lift := walk_ankle(TOE_OFF)
		return lift.bezier_interpolate(lift+Vector3(-.112,.065,12),
			mid+Vector3(-.205,.039,17),mid,(t-TOE_OFF)/.20)
	var land := walk_ankle(0)
	return mid.bezier_interpolate(mid+Vector3(.246,-.047,-20.4),
		land+Vector3(.08*STRIDE,.018,0),land,(t-.76)/.24)

func walk_pose(t: float):
	var phase := TAU*t
	var twist := cos(phase)
	var sway := sin(phase)
	var hips := Vector3(.022*sway,.958-.027*cos(2*phase-.36),0)
	var pelvis := Basis(Vector3.UP,-.116*twist)*Basis(Vector3.BACK,-.038*sway)
	var chest := Basis(Vector3.UP,.135*twist)*Basis(Vector3.RIGHT,.079)
	var spine := Basis(Vector3.RIGHT,.052)
	pose_bone("hips",pelvis,Basis.IDENTITY)
	pose_bone("spine",spine,pelvis)
	pose_bone("chest",chest,spine)
	pose_bone("neck",Basis(Vector3.UP,.025*twist),chest)
	skeleton.set_bone_pose_position(bones["hips"],hips*.01)
	for side in [1.0,-1.0]:
		var suffix := ".L" if side > 0 else ".R"
		var step := fposmod(t + (.5 if side < 0 else 0.0),1.0)
		var ankle := walk_ankle(step)
		var start: Vector3 = hips + pelvis*(joints["thigh"+suffix]-Vector3.UP)
		var target := Vector3(side*.096,ankle.y,ankle.x)
		var boot := Basis(Vector3.UP,side*.047)*Basis(Vector3.RIGHT,deg_to_rad(ankle.z))
		reach(["thigh"+suffix,"shin"+suffix,"foot"+suffix],start,target,
			Vector3(side*.035,0,1),pelvis,boot)
		var swing: float = side*cos(phase-.12)
		var shoulder := Basis(Vector3.RIGHT,deg_to_rad(6+23*swing))
		var elbow := shoulder * Basis(Vector3.RIGHT,deg_to_rad(-18+6*swing))
		pose_bone("upper_arm"+suffix,shoulder,chest)
		pose_bone("forearm"+suffix,elbow,shoulder)
		pose_bone("hand"+suffix,Basis(Vector3.RIGHT,deg_to_rad(-7+19*swing)),elbow)

# Bake the solved poses once so the animation mixer can blend all joints normally.
func make_walk_cycle() -> Animation:
	var clip := Animation.new()
	clip.length = 1.0
	clip.loop_mode = Animation.LOOP_LINEAR
	var position_track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(position_track, NodePath("Boy_Rig/Skeleton3D:hips"))
	for i in range(1,skeleton.get_bone_count()):
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track,NodePath("Boy_Rig/Skeleton3D:"+skeleton.get_bone_name(i)))
	for sample in WALK_SAMPLES+1:
		var t := float(sample)/WALK_SAMPLES
		walk_pose(t)
		clip.position_track_insert_key(position_track,t,skeleton.get_bone_pose_position(bones["hips"]))
		for i in range(1,skeleton.get_bone_count()):
			clip.rotation_track_insert_key(i,t,skeleton.get_bone_pose_rotation(i))
	skeleton.reset_bone_poses()
	return clip

func special_pose(mode: String,rate: float):
	state = mode
	if anim.current_animation != "foot/"+mode: anim.play("foot/"+mode,.18)
	anim.speed_scale = rate

func swim_clip() -> Animation:
	var a := make_idle_pose()
	a.length = 3
	# Rotate in the character's rest frame, independent of the local bone rolls.
	for i in range(1,skeleton.get_bone_count()):
		var bone := skeleton.get_bone_name(i)
		var part := bone.get_slice(".",0)
		var sign_side := -1.0 if bone.ends_with(".R") else 1.0
		var base := skeleton.get_bone_global_rest(i).basis.orthonormalized()
		var rest := skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		var track := i-1
		while a.track_get_key_count(track)>0: a.track_remove_key(track,0)
		for step in 49:
			var phase := step*TAU/16
			var beat := sin(phase)*sign_side
			var angle := 0.0
			var spread := 0.0
			match part:
				"hips": angle = 56
				"neck": angle = -46
				"thigh": angle = 20+12*beat
				"shin": angle = 12+10*cos(phase)*sign_side
				"upper_arm":
					angle = -105-58*cos(phase)
					spread = sign_side*(34+30*sin(phase))
				"forearm": angle = -26-21*sin(phase)
			var rot := Basis(Vector3.RIGHT,deg_to_rad(angle))*Basis(Vector3.BACK,deg_to_rad(spread))
			a.rotation_track_insert_key(track,step/16.0,rest*(base.inverse()*rot*base).get_rotation_quaternion())
	return a

# These offsets are measured relative to the two contact patches of the Apache.
# Character rest pose faces +Z. The imported skeleton itself uses centimetre scaling.
const SEAT := Vector3(0,.907,-.289)
const RIDER_OFFSET := SEAT - Vector3.UP
const GRIP_LEFT := preload("res://player/grip_left.res")
const GRIP_RIGHT := preload("res://player/grip_right.res")
var hands := {}
var bones := {}
var axes := {}
var rests := {}
var joints := {}

func cache_rig():
	for part in skeleton.get_children():
		if part.name.begins_with("11  Hand"):
			hands[part] = part.mesh
	var to_model: Transform3D = $Boy_Rig.transform * skeleton.transform
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		var rest := to_model * skeleton.get_bone_global_rest(i)
		bones[bone] = i
		axes[bone] = rest.basis.orthonormalized()
		joints[bone] = rest.origin
		rests[bone] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()

# Some imported vertices follow unrelated bones (zipper to forearm, pocket to hand,
# boot to root). Keep the source FBX intact and correct only this rig's clothing.
func align_clothing():
	for part in skeleton.get_children():
		if not part is MeshInstance3D: continue
		var group := int(part.name.left(2))
		if group not in [5,7,9,10,12,13,14]: continue
		var bind := {}
		for i in part.skin.get_bind_count():
			bind[part.skin.get_bind_name(i)] = i
		var local: Transform3D = $Boy_Rig.transform * skeleton.transform * part.transform
		var corrected := ArrayMesh.new()
		for surface in part.mesh.get_surface_count():
			var arrays: Array = part.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ids := PackedInt32Array()
			var weights := PackedFloat32Array()
			ids.resize(verts.size()*4)
			weights.resize(verts.size()*4)
			if group == 12:
				# Preserve the imported knee, shin and cuff deformation.
				ids = arrays[Mesh.ARRAY_BONES]
				weights = arrays[Mesh.ARRAY_WEIGHTS]
			for i in verts.size():
				var point := local * verts[i]
				var side := ".L" if point.x > 0 else ".R"
				if group in [12,13] and point.y > .70:
					# Keep the waistband under the jacket. The back of the seat
					# follows the pelvis sooner than the front when the legs bend.
					var rear := 1.0-smoothstep(-.10,.08,point.z)
					var pelvis := smoothstep(.84-.11*rear,.99-.055*rear,point.y)
					var left := smoothstep(-.045,.045,point.x)
					ids[i*4] = bind["hips"]
					ids[i*4+1] = bind["thigh.L"]
					ids[i*4+2] = bind["thigh.R"]
					weights[i*4] = pelvis
					weights[i*4+1] = (1-pelvis)*left
					weights[i*4+2] = (1-pelvis)*(1-left)
					weights[i*4+3] = 0
					continue
				if group == 12: continue
				var a := "hips"
				var b := "hips"
				var mix := 0.0
				match group:
					5: a = "head"
					7:
						if point.y < 1.2:
							b = "spine"
							mix = smoothstep(1.05,1.2,point.y)
						else:
							a = "spine"
							b = "chest"
							mix = smoothstep(1.2,1.38,point.y)
					9: a = "hips"
					10:
						a = "forearm"+side
						b = "upper_arm"+side
						mix = smoothstep(1.16,1.30,point.y)
					13:
						a = "shin"+side
						b = "thigh"+side
						mix = smoothstep(.52,.65,point.y)
					14: a = "foot"+side
				ids[4*i] = bind[a]
				ids[4*i+1] = bind[b]
				weights[4*i] = 1.0-mix
				weights[4*i+1] = mix
			arrays[Mesh.ARRAY_BONES] = ids
			arrays[Mesh.ARRAY_WEIGHTS] = weights
			corrected.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			corrected.surface_set_material(surface,part.mesh.surface_get_material(surface))
		part.mesh = corrected

func _merge_skinned_parts() -> void:
	# Merge 14 static skinned clothing/body MeshInstances into parts_to_merge[0] (~4 surfaces)
	# and merge each hand's 3 same-texture surfaces into 1 surface (preserves bike grip swap!).
	# Reusing the existing bound MeshInstance3D + explicit skeleton=NodePath("..") guarantees
	# 100% live skeletal animation (walk, run, jump, sit, swim, emotes, bike/car/tractor)!
	var parts_to_merge: Array[MeshInstance3D] = []
	var hand_parts: Array[MeshInstance3D] = []
	for ch in skeleton.get_children():
		if not (ch is MeshInstance3D) or ch.mesh == null or ch.skin == null:
			continue
		if ch.name == "_ShadowProxy":
			continue
		if hands.has(ch):
			hand_parts.append(ch as MeshInstance3D)
		else:
			parts_to_merge.append(ch as MeshInstance3D)

	for hp: MeshInstance3D in hand_parts:
		if hp.mesh.get_surface_count() > 1:
			var merged_h := _merge_mesh_list([hp], hp.skin, false)
			if merged_h and merged_h.get_surface_count() > 0:
				hp.mesh = merged_h
				hands[hp] = merged_h

	if parts_to_merge.size() <= 1:
		return

	# Reuse the first part's exact 22-bone named Skin as base, adding any extra named binds if needed
	var host: MeshInstance3D = parts_to_merge[0]
	var unified_skin: Skin = host.skin.duplicate() as Skin
	var name_to_bind := {}
	for bi in unified_skin.get_bind_count():
		name_to_bind[unified_skin.get_bind_name(bi)] = bi
	for part: MeshInstance3D in parts_to_merge:
		var sk: Skin = part.skin
		for bi in sk.get_bind_count():
			var bn: String = sk.get_bind_name(bi)
			if not name_to_bind.has(bn):
				var new_idx := unified_skin.get_bind_count()
				unified_skin.add_named_bind(bn, sk.get_bind_pose(bi))
				name_to_bind[bn] = new_idx

	var merged_body := _merge_mesh_list(parts_to_merge, unified_skin, true, name_to_bind)
	if merged_body == null or merged_body.get_surface_count() == 0:
		return

	host.mesh = merged_body
	host.skin = unified_skin
	host.skeleton = NodePath("..")
	for i in range(1, parts_to_merge.size()):
		var part: MeshInstance3D = parts_to_merge[i]
		skeleton.remove_child(part)
		part.queue_free()

func _merge_mesh_list(parts: Array[MeshInstance3D], _target_skin: Skin, remap_skin: bool, name_to_bind: Dictionary = {}) -> ArrayMesh:
	var buckets := {}
	var order: Array[String] = []
	for part: MeshInstance3D in parts:
		var xform: Transform3D = part.transform if remap_skin else Transform3D.IDENTITY
		var n_basis: Basis = xform.basis.inverse().transposed()
		var p_skin: Skin = part.skin
		var local_remap: PackedInt32Array = PackedInt32Array()
		if remap_skin and p_skin:
			local_remap.resize(p_skin.get_bind_count())
			for bi in p_skin.get_bind_count():
				local_remap[bi] = int(name_to_bind.get(p_skin.get_bind_name(bi), 0))

		for s in part.mesh.get_surface_count():
			var raw_mat: Material = part.get_active_material(s)
			var key := "SOLID"
			var is_solid := true
			var mat_col := Color.WHITE
			var out_mat: Material = raw_mat
			if raw_mat is BaseMaterial3D:
				var bm := raw_mat as BaseMaterial3D
				if bm.albedo_texture != null:
					key = "TEX|" + bm.albedo_texture.resource_path
					is_solid = false
					out_mat = bm
				else:
					mat_col = bm.albedo_color
			elif raw_mat != null:
				key = "MAT|" + str(raw_mat.get_instance_id())
				is_solid = false

			if not buckets.has(key):
				var bucket_mat: Material = out_mat
				if is_solid:
					var sm := StandardMaterial3D.new()
					sm.vertex_color_use_as_albedo = true
					sm.roughness = 0.85
					sm.metallic = 0.05
					bucket_mat = sm
				buckets[key] = {
					"mat": bucket_mat,
					"verts": PackedVector3Array(),
					"norms": PackedVector3Array(),
					"uvs": PackedVector2Array(),
					"cols": PackedColorArray(),
					"bones": PackedInt32Array(),
					"weights": PackedFloat32Array(),
					"indices": PackedInt32Array(),
					"use_uv": not is_solid,
					"use_col": is_solid,
				}
				order.append(key)

			var b: Dictionary = buckets[key]
			var arr := part.mesh.surface_get_arrays(s)
			var src_v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var src_n = arr[Mesh.ARRAY_NORMAL]
			var src_uv = arr[Mesh.ARRAY_TEX_UV]
			var src_c = arr[Mesh.ARRAY_COLOR]
			var src_b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var src_w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var src_i = arr[Mesh.ARRAY_INDEX]
			var vcount := src_v.size()
			var base_v: int = (b["verts"] as PackedVector3Array).size()
			var bones_per_v: int = floori(float(src_b.size()) / float(maxi(1, vcount)))

			var dst_v: PackedVector3Array = b["verts"]
			var dst_n: PackedVector3Array = b["norms"]
			var dst_uv: PackedVector2Array = b["uvs"]
			var dst_c: PackedColorArray = b["cols"]
			var dst_b: PackedInt32Array = b["bones"]
			var dst_w: PackedFloat32Array = b["weights"]
			var dst_i: PackedInt32Array = b["indices"]

			for i in vcount:
				dst_v.append(xform * src_v[i])
				dst_n.append((n_basis * src_n[i]).normalized() if src_n != null else Vector3.UP)
				if b["use_uv"]:
					dst_uv.append(src_uv[i] if src_uv != null else Vector2.ZERO)
				if b["use_col"]:
					dst_c.append(src_c[i] * mat_col if src_c != null else mat_col)
				var w_sum := 0.0
				var tmp_b := [0, 0, 0, 0]
				var tmp_w := [0.0, 0.0, 0.0, 0.0]
				for k in 4:
					if k < bones_per_v:
						var bid := src_b[i * bones_per_v + k]
						if remap_skin and bid >= 0 and bid < local_remap.size():
							bid = local_remap[bid]
						tmp_b[k] = bid
						tmp_w[k] = src_w[i * bones_per_v + k]
						w_sum += tmp_w[k]
				if w_sum > 0.0001:
					for k in 4:
						dst_b.append(tmp_b[k])
						dst_w.append(tmp_w[k] / w_sum)
				else:
					dst_b.append(tmp_b[0]); dst_w.append(1.0)
					for k in range(1, 4):
						dst_b.append(0); dst_w.append(0.0)

			if src_i != null and src_i.size() > 0:
				for idx_v in src_i:
					dst_i.append(base_v + idx_v)
			else:
				for i in vcount:
					dst_i.append(base_v + i)

	var out := ArrayMesh.new()
	for key: String in order:
		var b: Dictionary = buckets[key]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b["verts"]
		arr[Mesh.ARRAY_NORMAL] = b["norms"]
		if b["use_uv"]:
			arr[Mesh.ARRAY_TEX_UV] = b["uvs"]
		if b["use_col"]:
			arr[Mesh.ARRAY_COLOR] = b["cols"]
		arr[Mesh.ARRAY_BONES] = b["bones"]
		arr[Mesh.ARRAY_WEIGHTS] = b["weights"]
		arr[Mesh.ARRAY_INDEX] = b["indices"]
		var si := out.get_surface_count()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, b["mat"])
	return out

func leave_bike():
	for part in hands: part.mesh = hands[part]
	state = "idle"
	anim.play("foot/idle")
	anim.advance(0.0)

# Express a model-space rotation relative to the rotation already applied by the parent.
func pose_bone(bone: String, delta: Basis, parent_delta: Basis):
	var frame: Basis = axes[bone]
	var local := frame.transposed() * parent_delta.transposed() * delta * frame
	skeleton.set_bone_pose_rotation(bones[bone],rests[bone]*local.get_rotation_quaternion())

# Two-link IK with a bend direction to keep elbows outside the tank and knees forward.
func reach(chain: Array, start: Vector3, end: Vector3, pole: Vector3, parent: Basis, tip: Basis):
	var upper: Vector3 = joints[chain[1]] - joints[chain[0]]
	var lower: Vector3 = joints[chain[2]] - joints[chain[1]]
	var line := (end-start).normalized()
	var d := clampf(start.distance_to(end),absf(upper.length()-lower.length())+.001,upper.length()+lower.length()-.001)
	var along := (upper.length_squared()-lower.length_squared()+d*d)/(2*d)
	var mid := line*along + pole.slide(line).normalized()*sqrt(maxf(0,upper.length_squared()-along*along))
	var a := Basis(Quaternion(upper.normalized(),mid.normalized()))
	var b := Basis(Quaternion(lower.normalized(),(line*d-mid).normalized()))
	pose_bone(chain[0],a,parent)
	pose_bone(chain[1],b,a)
	pose_bone(chain[2],tip,b)

func ride_pose(steering: Transform3D, tuck: float, foot_down: float):
	if state != "ride":
		anim.stop()
		for part in hands:
			part.mesh = GRIP_LEFT if "|  L" in part.name else GRIP_RIGHT
		skeleton.reset_bone_poses()
		state = "ride"
	var torso := Basis(Vector3.RIGHT,deg_to_rad(25+12*tuck))
	pose_bone("hips",torso,Basis.IDENTITY)
	pose_bone("neck",Basis(Vector3.RIGHT,.055),torso)
	for side in [1.0,-1.0]:
		var suffix := ".L" if side > 0 else ".R"
		var grip := steering * Vector3(.308*side,.2385,-.168)
		var shoulder: Vector3 = SEAT + torso * (joints["upper_arm"+suffix]-Vector3.UP)
		var hand := steering.basis * Basis(Vector3.RIGHT,-PI/2)*Basis(Vector3.UP,-side*PI/2)
		var wrist := grip - hand * Vector3(side*.005,-.102,.01)
		reach(["upper_arm"+suffix,"forearm"+suffix,"hand"+suffix],shoulder,wrist,
			Vector3(.75*side,-1,-.55),torso,hand)
		var hip: Vector3 = SEAT + (joints["thigh"+suffix]-Vector3.UP)
		var boot := Vector3(.21*side,.508,-.235)
		if side > 0: boot = boot.lerp(Vector3(.315,.152,-.3),foot_down)
		reach(["thigh"+suffix,"shin"+suffix,"foot"+suffix],hip,boot,
			Vector3(.30*side,0,1),torso,Basis(Vector3.UP,side*.085))
