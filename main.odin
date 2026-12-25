package main

import "core:c"
import "core:fmt"
import "core:math"
import "core:math/linalg"
import "core:os"
import "core:slice"
import "core:time"
import r "renderer"
import "vendor:sdl3"

ShaderData :: struct {
	model: r.mat4,
	view:  r.mat4,
	proj:  r.mat4,
	idx:   int,
}
screen_width := 800
screen_height := 600
near_plane: f32 = 0.10
far_plane: f32 = 100.0
fov: f32 = 45
sdl_win: ^sdl3.Window
win_surface: ^sdl3.Surface
mouse_pos: r.vec2
mouse_left_down: bool

bufs := r.Buffers{}
sh := r.Shader{}
shd := ShaderData{}
camera := r.Camera{}
camera_speed: f32 = 0.05

init_buffers :: proc() {
	bufs.surface = sdl3.CreateSurface(c.int(screen_width), c.int(screen_height), .RGBA32)
	win_surface = sdl3.GetWindowSurface(sdl_win)
	bufs.depth = make([]u16, screen_width * screen_height)
}


basic_vert :: proc(d: rawptr, loc: []f32, out: []f32) -> r.vec4 {
	d := transmute(^ShaderData)d
	vert := d.proj * d.view * d.model * [4]f32{loc[0], loc[1], loc[2], 1.0}
	copy(out[0:3], loc[3:6])
	return vert
}
colors := [?]r.vec3{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}
c_ptr := 0
basic_frag :: proc(d: rawptr, vin: ^r.vec4, in_: []f32) -> r.vec4 {
	d := transmute(^ShaderData)d
	// c_ptr = (c_ptr + 1) % len(colors)
	// d.idx += 1
	return compress_values(in_[0], in_[1], in_[2], 1.0)
}


camera_rotate :: proc(yaw, pitch: f32) {
	@(static) first_move := true
	if first_move {
		first_move = false
		return
	}
	camera.yaw += math.to_radians(yaw)
	camera.pitch -= math.to_radians(pitch)
	if camera.pitch < math.to_radians(f32(-89)) {
		camera.pitch = math.to_radians(f32(-89))
	}
	if camera.pitch > math.to_radians(f32(89.0)) {
		camera.pitch = math.to_radians(f32(89))
	}
	camera.front.x = math.cos(camera.yaw) * math.cos(camera.pitch)
	camera.front.z = math.sin(camera.yaw) * math.cos(camera.pitch)
	camera.front.y = math.sin(camera.pitch)
	camera.pos_z_dir = -linalg.normalize(camera.front)
}

main :: proc() {
	// cube = get_cube_mesh()
	defer delete(bufs.depth)

	if !sdl3.Init({.VIDEO}) {
		fmt.printfln("Init fail: %s", sdl3.GetError())
		os.exit(1)
	}
	defer sdl3.Quit()
	if sdl_win = sdl3.CreateWindow(
		"rasta",
		c.int(screen_width),
		c.int(screen_height),
		{.RESIZABLE},
	); sdl_win == nil {
		fmt.printfln("%s", sdl3.GetError())
		os.exit(1)
	}
	init_buffers()
	defer sdl3.DestroySurface(bufs.surface)
	defer sdl3.DestroySurface(win_surface)
	defer sdl3.DestroyWindow(sdl_win)
	sdl3.SetWindowPosition(sdl_win, sdl3.WINDOWPOS_CENTERED, sdl3.WINDOWPOS_CENTERED)
	// _ = sdl3.SetWindowMouseGrab(sdl_win, true)
	// _ = sdl3.HideCursor()
	sdl3.SetWindowMouseGrab(sdl_win, true)
	_ = sdl3.SetWindowRelativeMouseMode(sdl_win, true)

	camera.pos = {0, 0, 4}
	camera.pitch = 0
	camera.front = {0, 0, -1}

	sh.vs = basic_vert
	sh.fs = basic_frag
	sh.data = &shd
	r.bind_shader(sh)
	r.bind_bufs(&bufs)
	r.set_viewport(screen_width, screen_height)
	r.set_near_far(0.1, 100.0)

	r.clear_color(0, 0, 0)
	// sh.vs = paint_vert
	// sh.fs = paint_frag
	// sh.data = &shd
	// r.bind_bufs(&bufs)
	// r.bind_shader(sh)
	// r.bind_mesh(paint_mesh[:])
	// r.DEPTH_TEST = .NO_DEPTH_TEST
	// r.DO_FACE_CULLING = .NONE

	shd.model = linalg.identity(r.mat4)
	shd.proj = r.get_perspective_matrix(
		fov,
		f32(screen_height) / f32(screen_width),
		near_plane,
		far_plane,
	)
	vac := r.Vertex_Attribute_Conf {
		vs_input_count = 3 + 3, // vert + color
		attrib_count   = 3, // only color
	}
	rot: f32 = 0.0
	loop: for {
		ev: sdl3.Event
		for sdl3.PollEvent(&ev) {
			#partial switch ev.type {
			case .QUIT:
				break loop
			case .WINDOW_RESIZED:
				screen_width = int(ev.display.data1)
				screen_height = int(ev.display.data2)
				r.set_viewport(screen_width, screen_height)
				delete(bufs.depth)
				sdl3.DestroySurface(bufs.surface)
				init_buffers()
				shd.proj = r.get_perspective_matrix(
					fov,
					f32(screen_height) / f32(screen_width),
					near_plane,
					far_plane,
				)
			case .KEY_DOWN:
				if ev.key.key == sdl3.K_W {
					camera.pos += camera.front * camera_speed
				}
				if ev.key.key == sdl3.K_S {
					camera.pos -= camera.front * camera_speed
				}
				if ev.key.key == sdl3.K_D {
					camera.pos += camera.right * camera_speed
				}
				if ev.key.key == sdl3.K_A {
					camera.pos -= camera.right * camera_speed
				}
				if ev.key.key == sdl3.K_SPACE {
					camera.pos += camera.up * camera_speed
				}
				if ev.key.key == sdl3.K_C {
					camera.pos -= camera.up * camera_speed
				}
				if ev.key.key == sdl3.K_ESCAPE {
					break loop
				}
				// debug shit
				if ev.key.key == sdl3.K_P {
					fmt.println(camera)
				}
			case .MOUSE_MOTION:
				camera_rotate(ev.motion.xrel, ev.motion.yrel)
				r.compute_camera(&camera)
			case .MOUSE_BUTTON_DOWN:
				mouse_left_down = ev.button.button == sdl3.BUTTON_LEFT
			case .MOUSE_BUTTON_UP:
				mouse_left_down = !(ev.button.button == sdl3.BUTTON_LEFT)
			}
		}
		mouse: {
			mb := sdl3.GetMouseState(&mouse_pos.x, &mouse_pos.y)
			mouse_pos.x = (mouse_pos.x / f32(screen_width) * 2) - 1
			mouse_pos.y = ((f32(screen_height) - mouse_pos.y) / f32(screen_height) * 2) - 1
		}
		r.clear_color(0, 0, 0)
		r.clear_depth()
		r.bind_mesh(cube, &vac)
		shd.view = r.get_look_at_matrix(&camera)
		rotm := r.get_rotation_matrix({0, 1.0, 0}, rot)
		shd.model = rotm * linalg.identity(r.mat4)
		r.compute_camera(&camera)
		r.DO_FACE_CULLING = .BACK
		r.draw_triangles()
		shd.model = r.get_translation_matrix(10, 0, 0) * linalg.identity(r.mat4)
		r.draw_triangles()
		// r.bind_mesh(triangle[:])
		// r.DO_FACE_CULLING = .NONE
		// shd.model =
		// 	r.get_rotation_matrix({1.0, 0, 0}, rot) *
		// 	r.get_translation_matrix(-5, 0, 0) *
		// 	linalg.identity(r.mat4)
		// r.draw_triangles()

		rot += 0.02
		// r.draw_triangles()
		sdl3.BlitSurface(bufs.surface, nil, win_surface, nil)
		sdl3.UpdateWindowSurface(sdl_win)
		// time.sleep(time.Millisecond * 5)
		sdl3.FillSurfaceRect(win_surface, nil, 0x00000000)
	}
}
cube := r.Mesh{
		-0.5, -0.5, -0.5, 1, 0, 0,
		0.5, -0.5, -0.5, 0, 1, 0,
		0.5, 0.5, -0.5, 0, 0, 1,
		0.5, 0.5, -0.5, 1, 0, 0,
		-0.5, 0.5, -0.5, 0, 1, 0,
		-0.5, -0.5, -0.5, 0, 0, 1,
		// Front ace
		-0.5, -0.5, 0.5, 1, 0, 0,
		0.5, 0.5, 0.5, 0, 1, 0,
		0.5, -0.5, 0.5, 0, 0, 1,
		0.5, 0.5, 0.5, 1, 0, 0,
		-0.5, -0.5, 0.5, 0, 1, 0,
		-0.5, 0.5, 0.5, 0, 0, 1,
		// Let ace
		-0.5, 0.5, 0.5, 1, 0, 0,
		-0.5, -0.5, -0.5, 0, 1, 0,
		-0.5, 0.5, -0.5, 0, 0, 1,
		-0.5, -0.5, -0.5, 1, 0, 0,
		-0.5, 0.5, 0.5, 0, 1, 0,
		-0.5, -0.5, 0.5, 0, 0, 1,
		// Right ace
		0.5, 0.5, 0.5, 1, 0, 0,
		0.5, 0.5, -0.5, 0, 1, 0,
		0.5, -0.5, -0.5, 0, 0, 1,
		0.5, -0.5, -0.5, 1, 0, 0,
		0.5, -0.5, 0.5, 0, 1, 0,
		0.5, 0.5, 0.5, 0, 0, 1,
		// Bottom ace
		-0.5, -0.5, -0.5, 1, 0, 0,
		0.5, -0.5, 0.5, 0, 1, 0,
		0.5, -0.5, -0.5, 0, 0, 1,
		0.5, -0.5, 0.5, 1, 0, 0,
		-0.5, -0.5, -0.5, 0, 1, 0,
		-0.5, -0.5, 0.5, 0, 0, 1,
		// Top ace
		-0.5, 0.5, -0.5, 1, 0, 0,
		0.5, 0.5, -0.5, 0, 1, 0,
		0.5, 0.5, 0.5, 0, 0, 1,
		0.5, 0.5, 0.5, 1, 0, 0,
		-0.5, 0.5, 0.5, 0, 1, 0,
		-0.5, 0.5, -0.5, 0, 0, 1,
}
// cube: [36]r.Vert
// get_cube_mesh :: proc() -> [36]r.Vert {
// 	cube := [?]r.Vert {
// 		r.vert({-0.5, -0.5, -0.5}, c = {1, 0, 0, 1}),
// 		r.vert({0.5, -0.5, -0.5}, c = {0, 1, 0, 1}),
// 		r.vert({0.5, 0.5, -0.5}, c = {0, 0, 1, 1}),
// 		r.vert({0.5, 0.5, -0.5}, c = {1, 0, 0, 1}),
// 		r.vert({-0.5, 0.5, -0.5}, c = {0, 1, 0, 1}),
// 		r.vert({-0.5, -0.5, -0.5}, c = {0, 0, 1, 1}),
// 		// Front ace
// 		r.vert({-0.5, -0.5, 0.5}, c = {1, 0, 0, 1}),
// 		r.vert({0.5, 0.5, 0.5}, c = {0, 1, 0, 1}),
// 		r.vert({0.5, -0.5, 0.5}, c = {0, 0, 1, 1}),
// 		r.vert({0.5, 0.5, 0.5}, c = {1, 0, 0, 1}),
// 		r.vert({-0.5, -0.5, 0.5}, c = {0, 1, 0, 1}),
// 		r.vert({-0.5, 0.5, 0.5}, c = {0, 0, 1, 1}),
// 		// Let ace
// 		r.vert({-0.5, 0.5, 0.5}, c = {1, 0, 0, 1}),
// 		r.vert({-0.5, -0.5, -0.5}, c = {0, 1, 0, 1}),
// 		r.vert({-0.5, 0.5, -0.5}, c = {0, 0, 1, 1}),
// 		r.vert({-0.5, -0.5, -0.5}, c = {1, 0, 0, 1}),
// 		r.vert({-0.5, 0.5, 0.5}, c = {0, 1, 0, 1}),
// 		r.vert({-0.5, -0.5, 0.5}, c = {0, 0, 1, 1}),
// 		// Right ace
// 		r.vert({0.5, 0.5, 0.5}, c = {1, 0, 0, 1}),
// 		r.vert({0.5, 0.5, -0.5}, c = {0, 1, 0, 1}),
// 		r.vert({0.5, -0.5, -0.5}, c = {0, 0, 1, 1}),
// 		r.vert({0.5, -0.5, -0.5}, c = {1, 0, 0, 1}),
// 		r.vert({0.5, -0.5, 0.5}, c = {0, 1, 0, 1}),
// 		r.vert({0.5, 0.5, 0.5}, c = {0, 0, 1, 1}),
// 		// Bottom ace
// 		r.vert({-0.5, -0.5, -0.5}, c = {1, 0, 0, 1}),
// 		r.vert({0.5, -0.5, 0.5}, c = {0, 1, 0, 1}),
// 		r.vert({0.5, -0.5, -0.5}, c = {0, 0, 1, 1}),
// 		r.vert({0.5, -0.5, 0.5}, c = {1, 0, 0, 1}),
// 		r.vert({-0.5, -0.5, -0.5}, c = {0, 1, 0, 1}),
// 		r.vert({-0.5, -0.5, 0.5}, c = {0, 0, 1, 1}),
// 		// Top ace
// 		r.vert({-0.5, 0.5, -0.5}, c = {1, 0, 0, 1}),
// 		r.vert({0.5, 0.5, -0.5}, c = {0, 1, 0, 1}),
// 		r.vert({0.5, 0.5, 0.5}, c = {0, 0, 1, 1}),
// 		r.vert({0.5, 0.5, 0.5}, c = {1, 0, 0, 1}),
// 		r.vert({-0.5, 0.5, 0.5}, c = {0, 1, 0, 1}),
// 		r.vert({-0.5, 0.5, -0.5}, c = {0, 0, 1, 1}),
// 	}
// 	return cube
// }
triangle := []r.Vert {
	{{-0.5, 0.0, 0.0}, {}, {1.0, 0.0, 0.0, 1}},
	{{0.5, 0.0, 0.0}, {}, {0.0, 1.0, 0.0, 1}},
	{{0.0, 1.0, 0.0}, {}, {0.0, 0.0, 1.0, 1}},
}
