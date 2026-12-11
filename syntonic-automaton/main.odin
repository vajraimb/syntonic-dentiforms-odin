//------------------------------------------------------------------------------
//  main -- entry point.
//
//  ./syntonic-automaton                 plays the film in a window
//  ./syntonic-automaton --offscreen --capture=all
//                                       renders all 900 frames to frames/
//  ./syntonic-automaton --capture=0,90  renders selected frames (windowed)
//------------------------------------------------------------------------------
package main

import "base:runtime"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import sg "sokol/gfx"
import sapp "sokol/app"
import sglue "sokol/glue"
import slog "sokol/log"
import stm "sokol/time"
import sdtx "sokol/debugtext"

init :: proc "c" () {
	context = runtime.default_context()
	sg.setup({
		environment = sglue.environment(),
		logger = { func = slog.func },
	})
	sdtx.setup({
		fonts = { 0 = sdtx.font_cpc() },
		logger = { func = slog.func },
	})
	stm.setup()
	render_cam_init()

	if !demo_init() {
		fmt.eprintln("Could not load data. Run tools/gen_assets.py first.")
		sapp.quit()
	}
}

frame :: proc "c" () {
	context = runtime.default_context()
	if !demo_update() {
		sapp.request_quit()
	}
}

cleanup :: proc "c" () {
	context = runtime.default_context()
	demo_shutdown()
	sg.shutdown()
}

on_event :: proc "c" (evt: ^sapp.Event) {
	context = runtime.default_context()
	demo_event(evt)
}

change_curdir :: proc(app_path: string) {
	dir := filepath.dir(app_path)
	if dir != "" && dir != "." {
		if os.chdir(dir) != nil {
			fmt.println("could not change to the program's directory:", dir)
		}
	}
}

parse_command_line :: proc(args: []string) {
	CAPTURE_PREFIX :: "--capture="
	for arg in args {
		if arg == "--offscreen" {
			g_offscreen = true
		}
		if arg == "--nobloom" {
			g_no_bloom = true
		}
		if arg == "--noroom" {
			g_no_room = true
		}
		if arg == "--noshadow" {
			g_no_shadow = true
		}
		if arg == "--whitecookie" {
			g_white_cookie = true
		}
		if arg == "--whiterobot" {
			g_white_robot = true
		}
		if arg == "--litrobot" {
			g_lit_robot = true
		}
		if arg == "--headlight" {
			g_headlight = true
		}
		if arg == "--norobot" {
			g_no_robot = true
		}
		if arg == "--showshadow" {
			g_show_shadow = true
		}
		if arg == "--mirrorroom" {
			g_mirror_room = true
		}
		if arg == "--eyeonly" {
			g_eye_only = true
		}
		if arg == "--noeyering" {
			g_no_eye_ring = true
		}
		if arg == "--capture=all" {
			g_play_mode = .CAPTURE
			for i in 0 ..< int(FILM_LENGTH * FILM_FPS) {
				append(&g_capture_frames, i)
			}
			continue
		}
		if !strings.has_prefix(arg, CAPTURE_PREFIX) {
			continue
		}
		g_play_mode = .CAPTURE
		for f in strings.split(arg[len(CAPTURE_PREFIX):], ",") {
			n, ok := strconv.parse_int(strings.trim_space(f))
			if ok && n >= 0 {
				append(&g_capture_frames, n)
			}
		}
	}

	if g_offscreen {
		g_play_mode = .CAPTURE
		if len(g_capture_frames) == 0 {
			for i in 0 ..< int(FILM_LENGTH * FILM_FPS) {
				append(&g_capture_frames, i)
			}
		}
		g_screenshot.enabled = SCREENSHOTS
	}
	if g_play_mode == .CAPTURE {
		sort_capture_frames()
		if !SCREENSHOTS {
			fmt.println("Screenshots need Metal on Apple Silicon; the frames will not be saved.")
		}
	}
}

main :: proc() {
	context = runtime.default_context()

	args := os.args
	if len(args) >= 1 {
		change_curdir(args[0])
	}

	g_play_mode = .WINDOW
	parse_command_line(args)
	if !g_offscreen {
		g_screenshot.enabled = SCREENSHOTS
	}

	if g_offscreen {
		if !SCREENSHOTS {
			fmt.println("The offscreen mode needs Metal on Apple Silicon.")
			return
		}
		if !run_offscreen() {
			os.exit(1)
		}
		return
	}

	app_desc: sapp.Desc
	app_desc.init_cb = init
	app_desc.frame_cb = frame
	app_desc.cleanup_cb = cleanup
	app_desc.event_cb = on_event
	app_desc.width = 1280
	app_desc.height = 720
	app_desc.high_dpi = false
	app_desc.sample_count = 1
	app_desc.window_title = "Syntonic Automaton"
	app_desc.icon.sokol_default = true
	app_desc.logger = { func = slog.func }
	app_desc.fullscreen = false
	app_desc.swap_interval = 1

	sapp.run(app_desc)
}

sort_capture_frames :: proc() {
	for i in 1 ..< len(g_capture_frames) {
		f := g_capture_frames[i]
		j := i - 1
		for j >= 0 && g_capture_frames[j] > f {
			g_capture_frames[j + 1] = g_capture_frames[j]
			j -= 1
		}
		g_capture_frames[j + 1] = f
	}
}
