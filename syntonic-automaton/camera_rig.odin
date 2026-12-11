//------------------------------------------------------------------------------
//  camera_rig -- the hand-tuned camera and light moves.
//
//  The film is cut like a short: eight setups, one montage of four close-ups,
//  and a final crane.  Every setup is a pair of keys with a smoothstep between
//  them, plus a little hand-held drift so the moves do not feel mechanical.
//------------------------------------------------------------------------------
package main

import "core:math"

Cam_Key :: struct {
	pos:    Vector3,
	target: Vector3,
	fov:    f32, // degrees
	roll:   f32, // radians
}

Cam_State :: struct {
	pos:    Vector3,
	target: Vector3,
	fov:    f32,
	roll:   f32,
}

cam_lerp :: proc(a, b: Cam_Key, u: f32) -> Cam_State {
	return {
		pos = a.pos + (b.pos - a.pos) * u,
		target = a.target + (b.target - a.target) * u,
		fov = a.fov + (b.fov - a.fov) * u,
		roll = a.roll + (b.roll - a.roll) * u,
	}
}

// A left-handed look-at matrix in the demo's row-vector convention:
// rows are the camera's x, y and z axes, the last row is the eye.
make_camera_transform :: proc(pos, target: Vector3, roll: f32 = 0) -> Matrix4x4 {
	z := target - pos
	normalize(&z)
	up := Vector3{ 0, 1, 0 }
	x := cross(up, z)
	if length_sq(x) < 1e-6 {
		x = { 1, 0, 0 }
	}
	normalize(&x)
	y := cross(z, x)
	normalize(&y)

	if roll != 0 {
		c, s := math.cos(roll), math.sin(roll)
		xr := x * c + y * s
		yr := y * c - x * s
		x, y = xr, yr
	}

	m := matrix_identity()
	m[0][0], m[0][1], m[0][2] = x[0], x[1], x[2]
	m[1][0], m[1][1], m[1][2] = y[0], y[1], y[2]
	m[2][0], m[2][1], m[2][2] = z[0], z[1], z[2]
	origin(&m)^ = pos
	return m
}

// ----------------------------------------------------------------------------

FILM_LENGTH :: f32(30.0)
FILM_FPS :: f32(30.0)

// shot boundaries; the montage is four 0.8 second close-ups
SHOT_1_END :: f32(7.2)
SHOT_2_END :: f32(10.8)
SHOT_3_END :: f32(14.2)
SHOT_4_END :: f32(17.8)
SHOT_5_END :: f32(21.2)
MONTAGE_END :: f32(24.4)
SHOT_7_END :: f32(27.4)
TITLE_END :: f32(2.6)
END_START :: f32(27.8)

camera_at :: proc(t: f32) -> Cam_State {
	c: Cam_State
	handheld: f32 = 0.022
	if t < TITLE_END {
		// the opening shot is already moving under the title card
		a := Cam_Key{{ -7.0, -8.0, 7.0 }, { 0, -6.0, 0 }, 44, 0}
		b := Cam_Key{{ -4.2, -7.4, 5.2 }, { 0, -5.9, 0 }, 38, 0}
		c = cam_lerp(a, b, smooth((t - 0.0) / TITLE_END))
		handheld = 0.030
	} else if t < SHOT_1_END {
		a := Cam_Key{{ -7.0, -8.0, 7.0 }, { 0, -6.0, 0 }, 44, 0}
		b := Cam_Key{{ -4.2, -7.4, 5.2 }, { 0, -5.9, 0 }, 38, 0}
		c = cam_lerp(a, b, smooth((t - TITLE_END) / (SHOT_1_END - TITLE_END)))
		handheld = 0.030
	} else if t < SHOT_2_END {
		a := Cam_Key{{ 3.6, -6.6, 4.4 }, { 0, -5.7, 0 }, 34, 0.02}
		b := Cam_Key{{ 2.4, -6.2, 5.6 }, { 0, -5.6, 0 }, 33, -0.02}
		c = cam_lerp(a, b, smooth((t - SHOT_1_END) / (SHOT_2_END - SHOT_1_END)))
		handheld = 0.014
	} else if t < SHOT_3_END {
		a := Cam_Key{{ 0.9, -5.9, 2.4 }, { 0, -5.3, 0.2 }, 30, 0}
		b := Cam_Key{{ 0.5, -5.8, 1.8 }, { 0, -5.2, 0.1 }, 28, 0}
		c = cam_lerp(a, b, smooth((t - SHOT_2_END) / (SHOT_3_END - SHOT_2_END)))
		handheld = 0.010
	} else if t < SHOT_4_END {
		a := Cam_Key{{ -3.8, -8.4, 2.8 }, { 0, -5.8, 0 }, 42, -0.03}
		b := Cam_Key{{ -2.8, -7.9, 3.6 }, { 0, -5.7, 0 }, 38, 0.02}
		c = cam_lerp(a, b, smooth((t - SHOT_3_END) / (SHOT_4_END - SHOT_3_END)))
		handheld = 0.018
	} else if t < SHOT_5_END {
		a := Cam_Key{{ -5.0, -6.4, 0.8 }, { 0, -5.6, 0 }, 36, 0}
		b := Cam_Key{{ -4.4, -6.2, -1.4 }, { 0, -5.6, 0 }, 34, 0}
		c = cam_lerp(a, b, smooth((t - SHOT_4_END) / (SHOT_5_END - SHOT_4_END)))
		handheld = 0.016
	} else if t < MONTAGE_END {
		// four close-ups, cut hard
		if t < 22.0 {
			a := Cam_Key{{ 0.7, -4.0, 3.2 }, { 0, -3.9, 0.3 }, 30, 0}
			b := Cam_Key{{ 0.5, -3.95, 2.9 }, { 0, -3.9, 0.3 }, 29, 0}
			c = cam_lerp(a, b, smooth((t - 21.2) / 0.8))
			handheld = 0.006
		} else if t < 22.8 {
			a := Cam_Key{{ 2.2, -7.0, 2.6 }, { 1.0, -7.05, 0.0 }, 32, 0}
			b := Cam_Key{{ 2.0, -7.0, 2.4 }, { 1.0, -7.05, 0.0 }, 31, 0}
			c = cam_lerp(a, b, smooth((t - 22.0) / 0.8))
			handheld = 0.006
		} else if t < 23.6 {
			a := Cam_Key{{ 0.8, -5.1, 2.6 }, { 0, -5.0, 0.35 }, 30, 0}
			b := Cam_Key{{ 0.6, -5.05, 2.4 }, { 0, -5.0, 0.35 }, 29, 0}
			c = cam_lerp(a, b, smooth((t - 22.8) / 0.8))
			handheld = 0.006
		} else {
			a := Cam_Key{{ 2.2, -9.2, 3.4 }, { 0.4, -9.85, 0.0 }, 32, 0}
			b := Cam_Key{{ 2.0, -9.3, 3.2 }, { 0.4, -9.85, 0.0 }, 31, 0}
			c = cam_lerp(a, b, smooth((t - 23.6) / 0.8))
			handheld = 0.006
		}
	} else if t < SHOT_7_END {
		a := Cam_Key{{ 4.6, -8.6, 6.2 }, { 0, -5.6, 0 }, 40, 0.02}
		b := Cam_Key{{ 3.0, -4.2, 7.4 }, { 0, -4.8, 0 }, 36, -0.03}
		c = cam_lerp(a, b, smooth((t - MONTAGE_END) / (SHOT_7_END - MONTAGE_END)))
		handheld = 0.020
	} else {
		a := Cam_Key{{ 3.0, -4.2, 7.4 }, { 0, -4.8, 0 }, 36, -0.03}
		b := Cam_Key{{ 2.6, -4.0, 7.6 }, { 0, -4.8, 0 }, 35, -0.02}
		c = cam_lerp(a, b, smooth((t - SHOT_7_END) / (FILM_LENGTH - SHOT_7_END)))
		handheld = 0.012
	}

	// a little drift: two incommensurate sines on the eye and on the target
	c.pos += {
		math.sin(t * 13.1) * handheld,
		math.sin(t * 17.3 + 1.1) * handheld * 0.55,
		math.sin(t * 11.7 + 2.3) * handheld * 0.7,
	}
	c.target += {
		math.sin(t * 9.3 + 0.7) * handheld * 0.45,
		math.sin(t * 12.7 + 2.0) * handheld * 0.35,
		0,
	}
	c.roll += math.sin(t * 7.1) * handheld * 0.6
	return c
}

light_at :: proc(t: f32) -> Cam_State {
	keys := [11]Cam_Key{
		{{ 3.2, -4.0, 5.0 }, { 0, -5.2, 0 }, 55, 0},
		{{ 2.6, -4.5, 5.2 }, { 0, -4.8, 0 }, 50, 0},
		{{ 1.5, -4.8, 4.5 }, { 0, -5.0, 0.3 }, 45, 0},
		{{ -2.8, -4.2, 5.0 }, { 0, -5.2, 0 }, 55, 0},
		{{ -3.6, -4.0, 4.2 }, { 0, -5.0, 0 }, 58, 0},
		{{ 1.5, -3.5, 4.0 }, { 0, -3.8, 0.4 }, 45, 0},
		{{ 2.5, -6.0, 4.5 }, { 1.0, -7.0, 0.0 }, 50, 0},
		{{ 1.5, -4.5, 4.0 }, { 0, -5.0, 0.4 }, 45, 0},
		{{ 1.0, -7.8, 1.8 }, { 0.5, -9.8, 0.0 }, 50, 0},
		{{ 2.4, -3.0, 5.4 }, { 0, -5.0, 0 }, 60, 0},
		{{ 0.5, -1.8, 6.0 }, { 0, -4.8, 0 }, 65, 0},
	}
	times := [11]f32{ 2.6, 7.2, 10.8, 14.2, 17.8, 21.2, 22.0, 22.8, 23.6, 24.4, 27.4 }
	i := 0
	for i < 10 && t >= times[i + 1] {
		i += 1
	}
	u := smooth((t - times[i]) / (times[i + 1] - times[i]))
	s := cam_lerp(keys[i], keys[i + 1], u)
	// the lamp breathes with the room
	s.pos += {
		math.sin(t * 1.3) * 0.05,
		math.sin(t * 1.7 + 0.4) * 0.04,
		math.sin(t * 1.1 + 1.2) * 0.05,
	}
	return s
}
