//------------------------------------------------------------------------------
//  subtitles -- the two-dimensional layer: titles, captions, fades and the
//  white flashes that cut between shots.
//
//  This layer is drawn after the bloom, so the type stays sharp while the
//  three-dimensional image keeps its soft highlights.
//------------------------------------------------------------------------------
package main

import "core:math"
import sg "sokol/gfx"

SUBTITLE_COUNT :: 7
SUBTITLE_START := [SUBTITLE_COUNT]f32{ 3.4, 7.8, 11.2, 14.8, 18.4, 21.7, 25.0 }
SUBTITLE_END := [SUBTITLE_COUNT]f32{ 6.6, 10.2, 13.6, 17.2, 20.8, 24.0, 27.2 }

SUB_ATLAS_W :: f32(2048.0)
SUB_ATLAS_H :: f32(2048.0)
SUB_ROW_H :: f32(200.0)
SUB_TEXT_W :: f32(1380.0)
SUB_TEXT_H :: f32(170.0)

// ----------------------------------------------------------------------------

billboard_quad :: proc(
	x1, y1, x2, y2, tu1, tv1, tu2, tv2: f32,
	color: u32,
	texture: sg.View,
) {
	b := billboards_add()
	b.x1, b.y1, b.x2, b.y2 = x1, y1, x2, y2
	b.tu1, b.tv1, b.tu2, b.tv2 = tu1, tv1, tu2, tv2
	b.color = color
	b.texture = texture
}

draw_black :: proc(alpha: f32) {
	if alpha <= 0.001 {
		return
	}
	billboard_quad(-1, -1, 1, 1, 0, 0, 1, 1, to_rgba({ 1, 1, 1, clampf(alpha) }), data_tex(.BLACK).view_tex)
}

draw_title :: proc(alpha: f32) {
	if alpha <= 0.001 {
		return
	}
	billboard_quad(-1, -1, 1, 1, 0, 0, 1, 1, to_rgba({ 1, 1, 1, clampf(alpha) }), data_tex(.TITLE).view_tex)
}

draw_end_card :: proc(alpha: f32) {
	if alpha <= 0.001 {
		return
	}
	billboard_quad(-1, -1, 1, 1, 0, 0, 1, 1, to_rgba({ 1, 1, 1, clampf(alpha) }), data_tex(.END_CARD).view_tex)
}

draw_subtitle :: proc(index: int, alpha: f32) {
	if alpha <= 0.001 {
		return
	}
	u1: f32 = 0.0
	u2: f32 = SUB_TEXT_W / SUB_ATLAS_W
	v1 := f32(index) * SUB_ROW_H / SUB_ATLAS_H
	v2 := (f32(index) * SUB_ROW_H + SUB_TEXT_H) / SUB_ATLAS_H
	// left aligned, a little above the bottom edge
	billboard_quad(-0.72, 0.62, 0.72, 0.935, u1, v1, u2, v2, to_rgba({ 1, 1, 1, clampf(alpha) }), data_tex(.SUBTITLES).view_tex)
}

subtitle_state :: proc(t: f32) -> (index: int, alpha: f32) {
	for i in 0 ..< SUBTITLE_COUNT {
		if t >= SUBTITLE_START[i] && t <= SUBTITLE_END[i] {
			in_a := smooth((t - SUBTITLE_START[i]) / 0.30)
			out_a := 1.0 - smooth((t - (SUBTITLE_END[i] - 0.30)) / 0.30)
			return i, in_a * out_a
		}
	}
	return -1, 0
}

// ----------------------------------------------------------------------------

FLASH_CUTS :: 11
flash_times := [FLASH_CUTS]f32{ 2.6, 7.2, 10.8, 14.2, 17.8, 21.2, 22.0, 22.8, 23.6, 24.4, 27.4 }
flash_amounts := [FLASH_CUTS]f32{ 0.95, 0.35, 0.30, 0.32, 0.35, 0.40, 0.50, 0.50, 0.50, 0.45, 1.0 }

flash_at :: proc(t: f32) -> f32 {
	a: f32 = 0
	for i in 0 ..< FLASH_CUTS {
		dur: f32 = 0.18
		if flash_times[i] >= 22.0 && flash_times[i] <= 23.6 {
			dur = 0.10
		}
		d := math.abs(t - flash_times[i])
		if d < dur {
			a = max(a, (1.0 - d / dur) * flash_amounts[i])
		}
	}
	return clampf(a)
}

// ----------------------------------------------------------------------------

draw_2d_layer :: proc(t: f32) {
	billboards_clear()

	if t < TITLE_END {
		draw_black(1.0)
		title_a := smooth(t / 0.55) * (1.0 - smooth((t - 2.05) / 0.45))
		draw_title(title_a)
	} else if t > 27.55 {
		black := smooth((t - 27.78) / 0.38)
		draw_black(black)
		end_a := smooth((t - 28.05) / 0.65) * (1.0 - smooth((t - 29.62) / 0.34))
		draw_end_card(end_a)
	}

	if t >= TITLE_END && t <= 27.3 {
		idx, a := subtitle_state(t)
		if idx >= 0 {
			draw_subtitle(idx, a)
		}
	}

	pipeline_apply(.BILLBOARDS)
	billboards_render()
}
