//------------------------------------------------------------------------------
//  demo -- the film: a robot in a black mirror room, thirty seconds long.
//
//  The frame is built the same way as the original demo: shadow map, mirrored
//  walls, the lit scene, a white flash, a quarter-resolution bloom, and a
//  crisp two-dimensional layer on top.
//------------------------------------------------------------------------------
package main

import "core:fmt"
import "core:math"
import "core:os"
import sg "sokol/gfx"
import sapp "sokol/app"
import stm "sokol/time"

Play_Mode :: enum int {
	CAPTURE,
	WINDOW,
	DEBUG,
}

g_play_mode: Play_Mode

g_captured_frames: int
g_capture_frames: [dynamic]int
g_capture_next: int
g_start_time: u64
g_debug_time: f32
g_no_bloom: bool
g_no_room: bool
g_floor_only: bool = true
g_no_shadow: bool
g_white_cookie: bool
g_white_robot: bool
g_lit_robot: bool
g_headlight: bool
g_no_robot: bool
g_show_shadow: bool
g_mirror_room: bool
g_eye_only: bool
g_no_eye_ring: bool

g_robot: Robot
g_camera: Camera_Entity
g_light_camera: Camera_Entity
g_wall_camera: Camera_Entity
g_camera_view_proj_matrix: Matrix4x4
g_light_view_proj_matrix: Matrix4x4

g_room: Mesh_Entity
g_wall_entities: [int(Cube_Face.COUNT)]Mesh_Entity
g_wall_ptrs: [int(Cube_Face.COUNT)]^Mesh_Entity

demo_time :: proc() -> f32 {
	switch g_play_mode {
	case .CAPTURE:
		return f32(g_captured_frames) / FILM_FPS
	case .WINDOW:
		return f32(stm.sec(stm.now() - g_start_time))
	case .DEBUG:
		return g_debug_time
	}
	return 0
}

// ----------------------------------------------------------------------------

demo_init :: proc() -> bool {
	s_smp_linear_repeat = sg.make_sampler({
		min_filter = .LINEAR,
		mag_filter = .LINEAR,
		wrap_u = .REPEAT,
		wrap_v = .REPEAT,
	})
	s_smp_linear_clamp = sg.make_sampler({
		min_filter = .LINEAR,
		mag_filter = .LINEAR,
		wrap_u = .CLAMP_TO_EDGE,
		wrap_v = .CLAMP_TO_EDGE,
	})
	s_smp_shadow = sg.make_sampler({
		min_filter = .LINEAR,
		mag_filter = .LINEAR,
		wrap_u = .CLAMP_TO_EDGE,
		wrap_v = .CLAMP_TO_EDGE,
		compare = .LESS,
	})

	dynamic_vb_init()
	line_renderer_init()
	ensure_render_targets()

	if !load_data_files() {
		return false
	}
	pipelines_init()

	if !robot_init(&g_robot) {
		return false
	}

	g_room = mesh_entity_init(.CUBE)
	faces := [int(Cube_Face.COUNT)]Data_Mesh{ .CUBE_PX, .CUBE_NX, .CUBE_PY, .CUBE_NY, .CUBE_PZ, .CUBE_NZ }
	for i in 0 ..< int(Cube_Face.COUNT) {
		g_wall_entities[i] = mesh_entity_init(faces[i])
		g_wall_ptrs[i] = &g_wall_entities[i]
	}

	_ = os.make_directory("frames")
	g_start_time = stm.now()
	return true
}

// ----------------------------------------------------------------------------
// drawing helpers

render_room :: proc(mode: Render_Mode, binds: ^sg.Bindings, planes: ^[6]Plane) {
	mesh_entity_render(&g_room, mode, binds, planes)
	for i in 0 ..< int(Cube_Face.COUNT) {
		mesh_entity_render(g_wall_ptrs[i], mode, binds, planes)
	}
}

apply_mode :: proc(mode: Render_Mode) {
	switch mode {
	case .LIT_SHADOWED:      pipeline_apply(.RENDER_LIT_SHADOWED)
	case .LIT_SHADOWED_FLIP: pipeline_apply(.RENDER_LIT_SHADOWED_FLIP)
	case .SHADOW_CASTER:     pipeline_apply(.SHADOW_CASTER)
	case .REFLECTIVE:        pipeline_apply(.RENDER_REFLECTIVE)
	case .LIT:               pipeline_apply(.RENDER_LIT)
	}
	sg.apply_uniforms(0, { ptr = &g_global_u, size = size_of(Global_Uniforms) })
}

render_robot :: proc(mode: Render_Mode, binds: ^sg.Bindings, planes: ^[6]Plane) {
	for i in 0 ..< int(Part.COUNT) {
		p := &g_robot.parts[i]
		if !p.visible || p.emissive {
			continue
		}
		mesh_entity_render(&p.entity, mode, binds, planes)
	}
}

render_emissive_all :: proc(flip: bool, binds: ^sg.Bindings, planes: ^[6]Plane) {
	pipeline_apply(flip ? .RENDER_WHITE_DEPTH_FLIP : .RENDER_WHITE_DEPTH)
	sg.apply_uniforms(0, { ptr = &g_global_u, size = size_of(Global_Uniforms) })
	for i in 0 ..< int(Part.COUNT) {
		p := &g_robot.parts[i]
		if !p.visible {
			continue
		}
		if mesh_entity_frustum_cull(&p.entity, planes) {
			continue
		}
		sg.apply_uniforms(1, { ptr = &p.entity.transform, size = size_of(Matrix4x4) })
		binds.vertex_buffers[0] = p.entity.mesh.vb
		binds.index_buffer = p.entity.mesh.ib
		sg.apply_bindings(binds^)
		sg.draw(0, p.entity.mesh.index_count, 1)
	}
}

render_emissive :: proc(flip: bool, binds: ^sg.Bindings, planes: ^[6]Plane) {
	pipeline_apply(flip ? .RENDER_WHITE_DEPTH_FLIP : .RENDER_WHITE_DEPTH)
	sg.apply_uniforms(0, { ptr = &g_global_u, size = size_of(Global_Uniforms) })
	for i in 0 ..< int(Part.COUNT) {
		p := &g_robot.parts[i]
		if !p.visible || !p.emissive {
			continue
		}
		if mesh_entity_frustum_cull(&p.entity, planes) {
			continue
		}
		sg.apply_uniforms(1, { ptr = &p.entity.transform, size = size_of(Matrix4x4) })
		binds.vertex_buffers[0] = p.entity.mesh.vb
		binds.index_buffer = p.entity.mesh.ib
		sg.apply_bindings(binds^)
		sg.draw(0, p.entity.mesh.index_count, 1)
	}
}

// ----------------------------------------------------------------------------

render_shadow_map :: proc() {
	light := light_at(demo_time())
	camera_set_projection_params(&g_light_camera, light.fov * f32(math.PI) / 180.0, 1.0, 0.2, 35.0)
	camera_set_onto_render_context(&g_light_camera)
	g_light_view_proj_matrix = g_render_cam.view_proj_matrix

	pass: sg.Pass
	pass.label = "shadow caster"
	pass.attachments.depth_stencil = rt_shadow_z.view_z
	pass.action.colors[0].store_action = .DONTCARE
	pass.action.colors[0].load_action = .DONTCARE
	pass.action.depth.load_action = .CLEAR
	pass.action.depth.store_action = .STORE
	pass.action.depth.clear_value = 1.0
	sg.begin_pass(pass)

	planes: [6]Plane
	extract_frustum_planes(g_light_view_proj_matrix, &planes)
	binds: sg.Bindings
	apply_mode(.SHADOW_CASTER)
	if !g_no_shadow {
		render_robot(.SHADOW_CASTER, &binds, &planes)
	}

	sg.end_pass()
}

render_wall_reflections :: proc() {
	plane_pos := [int(Cube_Face.COUNT)]Vector3{
		{ 10, 0, 0 },
		{ -10, 0, 0 },
		{ 0, 10, 0 },
		{ 0, -10, 0 },
		{ 0, 0, 10 },
		{ 0, 0, -10 },
	}
	plane_nrm := [int(Cube_Face.COUNT)]Vector3{
		{ -1, 0, 0 },
		{ 1, 0, 0 },
		{ 0, -1, 0 },
		{ 0, 1, 0 },
		{ 0, 0, -1 },
		{ 0, 0, 1 },
	}
	resolve_views := [int(Cube_Face.COUNT)]sg.View{
		rt_refl_px.view_resolve,
		rt_refl_nx.view_resolve,
		rt_refl_py.view_resolve,
		rt_refl_ny.view_resolve,
		rt_refl_pz.view_resolve,
		rt_refl_nz.view_resolve,
	}

	frustum: [6]Plane
	extract_frustum_planes(g_camera_view_proj_matrix, &frustum)

	for w in 0 ..< int(Cube_Face.COUNT) {
		if mesh_entity_frustum_cull(g_wall_ptrs[w], &frustum) {
			continue
		}
		refl_plane := plane(plane_pos[w] + plane_nrm[w] * 0.05, plane_nrm[w])
		reflect: Matrix4x4
		reflect_matrix(&reflect, refl_plane)

		g_wall_camera.transform = matrix_mul(g_camera.transform, reflect)
		camera_set_proj_from(&g_wall_camera, &g_camera)
		camera_set_onto_render_context(&g_wall_camera)
		g_compute_texture_projection(g_render_cam.camera_matrix, g_light_view_proj_matrix, &g_global_u.mat_shadow_proj)

		pass: sg.Pass
		pass.label = "reflection"
		pass.attachments.depth_stencil = rt_refl_z.view_z
		pass.attachments.colors[0] = rt_refl_rt.view_rt
		pass.attachments.resolves[0] = resolve_views[w]
		pass.action.colors[0].store_action = .STORE
		pass.action.colors[0].load_action = .CLEAR
		pass.action.colors[0].clear_value = { 0, 0, 0, 1 }
		pass.action.depth.load_action = .CLEAR
		pass.action.depth.clear_value = 1.0
		sg.begin_pass(pass)

		binds: sg.Bindings
		binds.views[0] = rt_shadow_z.view_tex
		binds.views[1] = g_white_cookie ? data_tex(.WHITE).view_tex : data_tex(.SPOT_LIGHT).view_tex
		binds.samplers[0] = s_smp_shadow
		binds.samplers[1] = s_smp_linear_clamp
		planes: [6]Plane
		extract_frustum_planes(g_render_cam.view_proj_matrix, &planes)
		apply_mode(.LIT_SHADOWED_FLIP)
		if !g_mirror_room && !g_floor_only {
			render_room(.LIT_SHADOWED_FLIP, &binds, &planes)
		}
		render_robot(.LIT_SHADOWED_FLIP, &binds, &planes)
		render_emissive(true, &binds, &planes)

		sg.end_pass()
	}
}

// ----------------------------------------------------------------------------

demo_update :: proc() -> bool {
	screenshot_poll()
	ensure_render_targets()
	dynamic_vb_new_frame()

	t := demo_time()
	if t >= FILM_LENGTH {
		return false
	}

	// camera and lamp
	cam := camera_at(t)
	g_camera.transform = make_camera_transform(cam.pos, cam.target, cam.roll)
	camera_set_projection_params(
		&g_camera,
		cam.fov * f32(math.PI) / 180.0,
		screen_widthf() / screen_heightf(),
		0.1,
		50.0,
	)

	light := light_at(t)
	g_light_camera.transform = make_camera_transform(light.pos, light.target, 0)
	camera_set_projection_params(&g_light_camera, light.fov * f32(math.PI) / 180.0, 1.0, 0.2, 35.0)

	robot_evaluate(&g_robot, t, cam.pos)
	if g_eye_only {
		for i in 0 ..< int(Part.COUNT) {
			g_robot.parts[i].visible = i == int(Part.EYE)
		}
	}
	if g_no_eye_ring {
		g_robot.parts[int(Part.EYE_RING)].visible = false
	}


	light_origin := origin(&g_light_camera.transform)^
	g_global_u.light_pos = { light_origin[0], light_origin[1], light_origin[2], 1.0 }
	light_axis_z := Vector3{ g_light_camera.transform[2][0], g_light_camera.transform[2][1], g_light_camera.transform[2][2] }
	g_global_u.light_dir = { light_axis_z[0], light_axis_z[1], light_axis_z[2], 1.0 }

	render_shadow_map()

	// the main camera, for the reflections and the scene
	camera_set_onto_render_context(&g_camera)
	g_camera_view_proj_matrix = g_render_cam.view_proj_matrix
	g_compute_texture_projection(g_render_cam.camera_matrix, g_render_cam.view_proj_matrix, &g_global_u.mat_view_tex_proj)
	g_compute_texture_projection(g_render_cam.camera_matrix, g_light_view_proj_matrix, &g_global_u.mat_shadow_proj)

	if !g_no_room {
		render_wall_reflections()
	}

	// restore the main camera: the reflections left the mirrored one behind
	camera_set_onto_render_context(&g_camera)
	g_compute_texture_projection(g_render_cam.camera_matrix, g_render_cam.view_proj_matrix, &g_global_u.mat_view_tex_proj)
	g_compute_texture_projection(g_render_cam.camera_matrix, g_light_view_proj_matrix, &g_global_u.mat_shadow_proj)

	// main 3D pass
	{
		pass: sg.Pass
		pass.label = "main"
		pass.attachments.colors[0] = rt_main_aa.view_rt
		pass.attachments.depth_stencil = rt_main_z.view_z
		pass.attachments.resolves[0] = rt_main_resolved.view_resolve
		pass.action.colors[0].load_action = .CLEAR
		pass.action.colors[0].clear_value = { 0, 0, 0, 0 }
		pass.action.depth.load_action = .CLEAR
		pass.action.depth.clear_value = 1.0
		sg.begin_pass(pass)
	}

	binds: sg.Bindings
	binds.views[0] = rt_shadow_z.view_tex
	binds.views[1] = g_white_cookie ? data_tex(.WHITE).view_tex : data_tex(.SPOT_LIGHT).view_tex
	binds.samplers[0] = s_smp_shadow
	binds.samplers[1] = s_smp_linear_clamp

	planes: [6]Plane
	extract_frustum_planes(g_camera_view_proj_matrix, &planes)
	if !g_no_room && !g_mirror_room && !g_floor_only {
		apply_mode(.LIT_SHADOWED)
		render_room(.LIT_SHADOWED, &binds, &planes)
	}
	if !g_no_robot {
		if g_white_robot {
			render_emissive_all(false, &binds, &planes)
		} else if g_lit_robot {
			apply_mode(.LIT)
			render_robot(.LIT, &binds, &planes)
		} else {
			montage := t >= 21.2 && t < 24.4
			mode: Render_Mode = montage ? .LIT : .LIT_SHADOWED
			apply_mode(mode)
			render_robot(mode, &binds, &planes)
			render_emissive(false, &binds, &planes)
		}
	}
	if !g_no_room {
		apply_mode(.REFLECTIVE)
		if g_floor_only {
			mesh_entity_render(g_wall_ptrs[int(Cube_Face.PY)], .REFLECTIVE, &binds, &planes)
		} else {
			render_room(.REFLECTIVE, &binds, &planes)
		}
	}

	sg.end_pass()

	if g_show_shadow {
		render_fullscreen_pass(.BLIT, "shadow debug", {}, []sg.View{ rt_shadow_z.view_tex }, {})
		sg.commit()
		if g_play_mode == .CAPTURE {
			if g_capture_next < len(g_capture_frames) && g_capture_frames[g_capture_next] == g_captured_frames {
				screenshot_request(fmt.tprintf("frames/capture%05d.tga", g_captured_frames))
				g_capture_next += 1
			}
			g_captured_frames += 1
			if g_capture_next >= len(g_capture_frames) && !screenshot_busy() {
				return false
			}
		}
		return true
	}

	// white flash, before the bloom so it blooms like light
	{
		pass: sg.Pass
		pass.label = "flash"
		pass.attachments.colors[0] = rt_main_resolved.view_rt
		pass.action.colors[0].load_action = .LOAD
		pass.action.depth.load_action = .DONTCARE
		sg.begin_pass(pass)
		flash := flash_at(t)
		if flash > 0.001 {
			pipeline_apply(.OVERLAY1)
			color := Vector4{ 0, 0, 0, flash }
			sg.apply_uniforms(0, { ptr = &color, size = size_of(Vector4) })
			sg.draw(0, 3, 1)
		}
		sg.end_pass()
	}

	if !g_no_bloom {
		render_bloom_compose()
	}

	// titles, captions, fades
	{
		pass: sg.Pass
		pass.label = "2d layer"
		pass.attachments.colors[0] = rt_main_resolved.view_rt
		pass.action.colors[0].load_action = .LOAD
		pass.action.depth.load_action = .DONTCARE
		sg.begin_pass(pass)
		draw_2d_layer(t)
		sg.end_pass()
	}

	present()
	sg.commit()

	// capture mode: save the frames that were asked for
	if g_play_mode == .CAPTURE {
		if g_capture_next < len(g_capture_frames) && g_capture_frames[g_capture_next] == g_captured_frames {
			screenshot_request(fmt.tprintf("frames/capture%05d.tga", g_captured_frames))
			g_capture_next += 1
		}
		g_captured_frames += 1
		if g_capture_next >= len(g_capture_frames) && !screenshot_busy() {
			return false
		}
	}

	return true
}

demo_shutdown :: proc() {
	destroy_render_targets()
	dynamic_vb_shutdown()
	line_renderer_destroy()
}

demo_event :: proc(evt: ^sapp.Event) {
	if evt.type == .KEY_DOWN && evt.key_code == .ESCAPE {
		sapp.quit()
	}
}
