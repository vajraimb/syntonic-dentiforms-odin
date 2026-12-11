//------------------------------------------------------------------------------
//  robot -- the automaton: its parts, its hierarchy, and its performance.
//
//  Everything is a function of time.  The pose is written by hand as a small
//  set of overlapping curves (activation, head lift, arm raise, chest opening,
//  gear spin), so any frame can be rendered on its own.
//------------------------------------------------------------------------------
package main

import "core:math"

Part :: enum int {
	PELVIS,
	ABDOMEN,
	TORSO,
	NECK,
	HEAD,
	FACE,
	EYE_RING,
	EYE,
	ANTENNA,
	CHEST_GEAR,
	PLATE_L,
	PLATE_R,
	CORE,
	BACK_GEAR,
	SPINE,
	SHOULDER_L,
	SHOULDER_R,
	UPPER_ARM_L,
	UPPER_ARM_R,
	ELBOW_L,
	ELBOW_R,
	FOREARM_L,
	FOREARM_R,
	WRIST_L,
	WRIST_R,
	HAND_L,
	HAND_R,
	HIP_L,
	HIP_R,
	THIGH_L,
	THIGH_R,
	KNEE_L,
	KNEE_R,
	SHIN_L,
	SHIN_R,
	ANKLE_L,
	ANKLE_R,
	FOOT_L,
	FOOT_R,
	SHOULDER_GEAR_L,
	SHOULDER_GEAR_R,
	PELVIS_GEAR_L,
	PELVIS_GEAR_R,
	KNEE_GEAR_L,
	KNEE_GEAR_R,
	COUNT,
}

Robot_Part :: struct {
	entity:      Mesh_Entity,
	parent:      int,
	base_pos:    Vector3,
	base_rot:    Vector3,
	base_scale:  Vector3,
	pos:         Vector3,
	rot:         Vector3,
	scale:       Vector3,
	emissive:    bool,
	visible:     bool,
}

Robot :: struct {
	parts:    [int(Part.COUNT)]Robot_Part,
	world:    [int(Part.COUNT)]Matrix4x4,
	root:     Matrix4x4,
	eye_glow: f32,
	core_glow: f32,
}

ROBOT_FLOOR_Y :: f32(-10.0)

// ----------------------------------------------------------------------------
// small animation helpers

clamp01 :: proc(x: f32) -> f32 {
	return clampf(x)
}

smooth :: proc(x: f32) -> f32 {
	y := clamp01(x)
	return y * y * (3.0 - 2.0 * y)
}

ease :: proc(t, a, b: f32) -> f32 {
	if b <= a {
		return t >= b ? 1.0 : 0.0
	}
	return smooth((t - a) / (b - a))
}

pulse :: proc(t, center, width: f32) -> f32 {
	d := (t - center) / width
	return math.exp(-d * d)
}

// ----------------------------------------------------------------------------
// transforms

part_matrix :: proc(pos, rot, scale: Vector3) -> Matrix4x4 {
	mrx, mry, mrz: Matrix4x4
	matrix_rotation_x(&mrx, rot[0])
	matrix_rotation_y(&mry, rot[1])
	matrix_rotation_z(&mrz, rot[2])
	m := matrix_mul(matrix_mul(mrx, mry), mrz)
	for i in 0 ..< 3 {
		for j in 0 ..< 4 {
			m[i][j] *= scale[i]
		}
	}
	origin(&m)^ = pos
	return m
}

// ----------------------------------------------------------------------------
// construction

robot_add :: proc(
	r: ^Robot,
	part: Part,
	mesh: Data_Mesh,
	parent: int,
	pos: Vector3,
	rot: Vector3 = {},
	scale: Vector3 = { 1, 1, 1 },
	emissive := false,
) {
	p := &r.parts[int(part)]
	p.entity = mesh_entity_init(mesh)
	p.parent = parent
	p.base_pos = pos
	p.base_rot = rot
	p.base_scale = scale
	p.pos = pos
	p.rot = rot
	p.scale = scale
	p.emissive = emissive
	p.visible = true
}

robot_init :: proc(r: ^Robot) -> bool {
	r^ = {}
	for i in 0 ..< int(Part.COUNT) {
		r.parts[i].parent = -1
	}

	PI2 := f32(math.PI) * 0.5

	robot_add(r, .PELVIS, .PELVIS, -1, { 0, 2.95, 0 })
	robot_add(r, .ABDOMEN, .ABDOMEN, int(Part.PELVIS), { 0, 0.55, 0 })
	robot_add(r, .TORSO, .TORSO, int(Part.PELVIS), { 0, 1.30, 0 })
	robot_add(r, .NECK, .CYLINDER, int(Part.TORSO), { 0, 1.25, 0 }, {}, { 0.16, 0.30, 0.16 })
	robot_add(r, .HEAD, .HEAD, int(Part.NECK), { 0, 0.30, 0 })
	robot_add(r, .FACE, .FACE_PLATE, int(Part.HEAD), { 0, 0.45, 0.37 })
	robot_add(r, .EYE_RING, .EYE_RING, int(Part.HEAD), { 0, 0.50, 0.43 }, {}, { 1, 1, 1 }, true)
	robot_add(r, .EYE, .EYE, int(Part.HEAD), { 0, 0.50, 0.47 }, {}, { 1, 1, 1 }, true)
	robot_add(r, .ANTENNA, .ANTENNA, int(Part.HEAD), { 0.26, 0.82, -0.08 })

	robot_add(r, .CHEST_GEAR, .GEAR_LARGE, int(Part.TORSO), { 0, 0.80, 0.40 })
	robot_add(r, .PLATE_L, .CHEST_PLATE, int(Part.TORSO), { -0.52, 0.78, 0.40 })
	robot_add(r, .PLATE_R, .CHEST_PLATE, int(Part.TORSO), { 0.52, 0.78, 0.40 })
	robot_add(r, .CORE, .CORE, int(Part.TORSO), { 0, 0.80, 0.34 }, {}, { 0.14, 0.14, 0.14 }, true)
	robot_add(r, .BACK_GEAR, .GEAR_LARGE, int(Part.TORSO), { 0, 0.80, -0.40 })
	robot_add(r, .SPINE, .SPINE, int(Part.TORSO), { 0, 0.35, -0.30 })

	robot_add(r, .SHOULDER_L, .JOINT, int(Part.TORSO), { -1.0, 1.05, 0 }, {}, { 0.27, 0.27, 0.27 })
	robot_add(r, .SHOULDER_R, .JOINT, int(Part.TORSO), { 1.0, 1.05, 0 }, {}, { 0.27, 0.27, 0.27 })
	robot_add(r, .UPPER_ARM_L, .UPPER_ARM, int(Part.TORSO), { -1.0, 1.05, 0 })
	robot_add(r, .UPPER_ARM_R, .UPPER_ARM, int(Part.TORSO), { 1.0, 1.05, 0 })
	robot_add(r, .ELBOW_L, .JOINT, int(Part.UPPER_ARM_L), { 0, -1.1, 0 }, {}, { 0.19, 0.19, 0.19 })
	robot_add(r, .ELBOW_R, .JOINT, int(Part.UPPER_ARM_R), { 0, -1.1, 0 }, {}, { 0.19, 0.19, 0.19 })
	robot_add(r, .FOREARM_L, .FOREARM, int(Part.ELBOW_L), {})
	robot_add(r, .FOREARM_R, .FOREARM, int(Part.ELBOW_R), {})
	robot_add(r, .WRIST_L, .CYLINDER, int(Part.FOREARM_L), { 0, -1.0, 0 }, {}, { 0.11, 0.12, 0.11 })
	robot_add(r, .WRIST_R, .CYLINDER, int(Part.FOREARM_R), { 0, -1.0, 0 }, {}, { 0.11, 0.12, 0.11 })
	robot_add(r, .HAND_L, .HAND, int(Part.WRIST_L), { 0, -0.12, 0 })
	robot_add(r, .HAND_R, .HAND, int(Part.WRIST_R), { 0, -0.12, 0 })

	robot_add(r, .HIP_L, .JOINT, int(Part.PELVIS), { -0.5, 0.15, 0 }, {}, { 0.23, 0.23, 0.23 })
	robot_add(r, .HIP_R, .JOINT, int(Part.PELVIS), { 0.5, 0.15, 0 }, {}, { 0.23, 0.23, 0.23 })
	robot_add(r, .THIGH_L, .THIGH, int(Part.PELVIS), { -0.5, 0.15, 0 })
	robot_add(r, .THIGH_R, .THIGH, int(Part.PELVIS), { 0.5, 0.15, 0 })
	robot_add(r, .KNEE_L, .JOINT, int(Part.THIGH_L), { 0, -1.45, 0 }, {}, { 0.19, 0.19, 0.19 })
	robot_add(r, .KNEE_R, .JOINT, int(Part.THIGH_R), { 0, -1.45, 0 }, {}, { 0.19, 0.19, 0.19 })
	robot_add(r, .SHIN_L, .SHIN, int(Part.KNEE_L), {})
	robot_add(r, .SHIN_R, .SHIN, int(Part.KNEE_R), {})
	robot_add(r, .ANKLE_L, .JOINT, int(Part.SHIN_L), { 0, -1.40, 0 }, {}, { 0.14, 0.14, 0.14 })
	robot_add(r, .ANKLE_R, .JOINT, int(Part.SHIN_R), { 0, -1.40, 0 }, {}, { 0.14, 0.14, 0.14 })
	robot_add(r, .FOOT_L, .FOOT, int(Part.ANKLE_L), { 0, -0.01, 0 })
	robot_add(r, .FOOT_R, .FOOT, int(Part.ANKLE_R), { 0, -0.01, 0 })

	robot_add(r, .SHOULDER_GEAR_L, .GEAR_SMALL, int(Part.TORSO), { -1.0, 1.05, -0.02 }, { 0, PI2, 0 }, { 0.75, 0.75, 0.75 })
	robot_add(r, .SHOULDER_GEAR_R, .GEAR_SMALL, int(Part.TORSO), { 1.0, 1.05, -0.02 }, { 0, PI2, 0 }, { 0.75, 0.75, 0.75 })
	robot_add(r, .PELVIS_GEAR_L, .GEAR_SMALL, int(Part.PELVIS), { -0.58, 0.20, 0 }, { 0, PI2, 0 }, { 0.60, 0.60, 0.60 })
	robot_add(r, .PELVIS_GEAR_R, .GEAR_SMALL, int(Part.PELVIS), { 0.58, 0.20, 0 }, { 0, PI2, 0 }, { 0.60, 0.60, 0.60 })
	robot_add(r, .KNEE_GEAR_L, .GEAR_SMALL, int(Part.KNEE_L), { -0.21, 0, 0 }, { 0, PI2, 0 }, { 0.70, 0.70, 0.70 })
	robot_add(r, .KNEE_GEAR_R, .GEAR_SMALL, int(Part.KNEE_R), { 0.21, 0, 0 }, { 0, PI2, 0 }, { 0.70, 0.70, 0.70 })

	r.root = matrix_identity()
	origin(&r.root)^ = { 0, ROBOT_FLOOR_Y, 0 }
	return true
}

// ----------------------------------------------------------------------------
// performance

robot_evaluate :: proc(r: ^Robot, t: f32, camera_pos: Vector3) {
	// reset to the base pose
	for i in 0 ..< int(Part.COUNT) {
		p := &r.parts[i]
		p.pos = p.base_pos
		p.rot = p.base_rot
		p.scale = p.base_scale
		p.visible = true
	}
	r.eye_glow = 0
	r.core_glow = 0

	// -- the body wakes up ----------------------------------------------------
	breath := math.sin(t * 1.35)
	r.parts[int(Part.TORSO)].pos.y += 0.012 * breath
	r.parts[int(Part.TORSO)].rot.x += 0.008 * math.sin(t * 1.1)
	r.parts[int(Part.ABDOMEN)].rot.x += 0.004 * math.sin(t * 1.1 + 0.5)

	// a slow weight shift, never quite still
	shift := 0.035 * math.sin(t * 0.55)
	r.parts[int(Part.PELVIS)].pos.x += shift
	r.parts[int(Part.PELVIS)].rot.z += 0.012 * math.sin(t * 0.55 + 0.7)
	for side in 0 ..< 2 {
		thigh := side == 0 ? Part.THIGH_L : Part.THIGH_R
		knee := side == 0 ? Part.KNEE_L : Part.KNEE_R
		shin := side == 0 ? Part.SHIN_L : Part.SHIN_R
		ankle := side == 0 ? Part.ANKLE_L : Part.ANKLE_R
		r.parts[int(knee)].rot.x += 0.03 + 0.02 * math.sin(t * 0.9 + f32(side))
		r.parts[int(thigh)].rot.x -= 0.02 + 0.01 * math.sin(t * 0.9 + f32(side))
		r.parts[int(shin)].rot.x += 0.02
		r.parts[int(ankle)].rot.x -= 0.03
	}

	// -- head: lift, then follow the lens -------------------------------------
	head_yaw, head_pitch: f32 = 0, 0
	head_world := Vector3{ 0, -3.8, 0 }
	to_cam := camera_pos - head_world
	normalize(&to_cam)
	track_yaw := math.atan2(to_cam.x, to_cam.z)
	track_pitch := -math.asin(clampf(to_cam.y, -1, 1))
	// the robot looks at the lens in the close shots, less so in the wide ones
	track_weight := ease(t, 6.0, 8.0) * 0.72
	if t > 20.4 && t < 23.2 {
		track_weight *= 0.25
	}
	head_yaw = clampf(track_yaw, -0.75, 0.75) * track_weight
	head_pitch = clampf(track_pitch, -0.35, 0.35) * track_weight

	// keyframed glances on top of the tracking
	head_pitch += -0.10 * ease(t, 3.6, 5.4) * (1.0 - ease(t, 6.2, 7.4))
	head_pitch += 0.16 * ease(t, 20.6, 22.0) * (1.0 - ease(t, 23.4, 24.8))
	head_pitch += -0.08 * ease(t, 24.6, 26.0)
	head_yaw += 0.05 * math.sin(t * 0.7)
	head_pitch += 0.012 * math.sin(t * 0.9 + 1.3)
	r.parts[int(Part.HEAD)].rot.y += head_yaw
	r.parts[int(Part.HEAD)].rot.x += head_pitch
	r.parts[int(Part.HEAD)].rot.z += 0.035 * math.sin(t * 0.6 + 0.2)

	// -- arms: the right hand rises, then both open at the end ----------------
	raise := ease(t, 12.8, 15.4) * (1.0 - ease(t, 17.0, 19.4))
	spread := ease(t, 23.6, 26.2)
	right := &r.parts[int(Part.UPPER_ARM_R)]
	right.rot.x += -1.12 * raise
	right.rot.z += -0.20 * raise - 0.52 * spread
	r.parts[int(Part.ELBOW_R)].rot.x += -0.38 * raise - 0.12 * spread
	r.parts[int(Part.WRIST_R)].rot.x += 0.18 * raise
	r.parts[int(Part.HAND_R)].rot.z += 0.12 * raise

	left := &r.parts[int(Part.UPPER_ARM_L)]
	left.rot.x += -0.16 * raise
	left.rot.z += 0.12 * raise + 0.52 * spread
	r.parts[int(Part.ELBOW_L)].rot.x += -0.10 * raise - 0.12 * spread
	r.parts[int(Part.WRIST_L)].rot.x += 0.08 * raise

	// -- chest: the armour opens, the core comes up --------------------------
	open := ease(t, 20.6, 22.6)
	plate_l := &r.parts[int(Part.PLATE_L)]
	plate_r := &r.parts[int(Part.PLATE_R)]
	plate_l.pos.x -= 0.23 * open
	plate_r.pos.x += 0.23 * open
	plate_l.pos.z += 0.02 * open
	plate_r.pos.z += 0.02 * open
	plate_l.rot.y += 0.22 * open
	plate_r.rot.y += -0.22 * open
	plate_l.rot.z += 0.05 * open
	plate_r.rot.z += -0.05 * open

	r.core_glow = open * (0.85 + 0.15 * math.sin(t * 5.2))
	core := &r.parts[int(Part.CORE)]
	core.visible = r.core_glow > 0.01
	core.scale = { 0.14, 0.14, 0.14 } * (0.85 + 0.15 * open + 0.04 * math.sin(t * 5.2))

	// -- eye: ignition, then a pulse -----------------------------------------
	ignite := ease(t, 3.2, 4.6)
	flare := pulse(t, 26.6, 0.42) * 0.35
	r.eye_glow = ignite * (0.88 + 0.12 * math.sin(t * 3.4)) + flare
	r.parts[int(Part.EYE)].visible = false
	ring := &r.parts[int(Part.EYE_RING)]
	ring.visible = r.eye_glow > 0.01
	ring.scale = { 1, 1, 1 } * (0.9 + 0.1 * r.eye_glow)

	// -- gears: a constant mechanical pulse ----------------------------------
	r.parts[int(Part.CHEST_GEAR)].rot.z += t * 1.15
	r.parts[int(Part.BACK_GEAR)].rot.z += -t * 0.72
	r.parts[int(Part.SHOULDER_GEAR_L)].rot.z += t * 0.55
	r.parts[int(Part.SHOULDER_GEAR_R)].rot.z += -t * 0.55
	r.parts[int(Part.PELVIS_GEAR_L)].rot.z += -t * 0.42
	r.parts[int(Part.PELVIS_GEAR_R)].rot.z += t * 0.42
	r.parts[int(Part.KNEE_GEAR_L)].rot.z += t * 0.38
	r.parts[int(Part.KNEE_GEAR_R)].rot.z += -t * 0.38

	// -- the robot itself: a very small sway ---------------------------------
	root_yaw := 0.035 * math.sin(t * 0.33)
	mry: Matrix4x4
	matrix_rotation_y(&mry, root_yaw)
	r.root = mry
	origin(&r.root)^ = { 0, ROBOT_FLOOR_Y, 0 }

	// -- evaluate the hierarchy ----------------------------------------------
	// The hierarchy uses position and rotation only; a part's visual scale
	// (a joint sphere, a cylinder, an animated eye) must not scale the
	// positions of its children.  The render transform applies the scale.
	for i in 0 ..< int(Part.COUNT) {
		p := &r.parts[i]
		local := part_matrix(p.pos, p.rot, { 1, 1, 1 })
		local_scaled := part_matrix(p.pos, p.rot, p.scale)
		if p.parent >= 0 {
			r.world[i] = matrix_mul(local, r.world[p.parent])
			p.entity.transform = matrix_mul(local_scaled, r.world[p.parent])
		} else {
			r.world[i] = matrix_mul(local, r.root)
			p.entity.transform = matrix_mul(local_scaled, r.root)
		}
	}
}
