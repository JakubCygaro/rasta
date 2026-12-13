package main

import "core:c"
import "core:fmt"
import "core:os"
import "vendor:sdl3"

vec2 :: struct {
	x: f32,
	y: f32,
}
vec3 :: struct {
	x: f32,
	y: f32,
	z: f32,
}
vec4 :: struct {
	x: f32,
	y: f32,
	z: f32,
	w: f32,
}
Vert :: struct {
	vert:  vec3,
	norm:  vec3,
	color: vec2,
}

mat4 :: matrix[4, 4]f32
mat3 :: matrix[3, 3]f32
mat2 :: matrix[2, 2]f32

screen_width := 800
screen_height := 800
img_buf: []vec3
depth_buf: []f32
sdl_win: ^sdl3.Window
sdl_render: ^sdl3.Renderer

current_mesh: []Vert
bind_mesh :: proc(m: []Vert) {
	current_mesh = m
}

vert_proc :: proc(vin: ^Vert, vout: ^vec4)
current_vert_proc: vert_proc
bind_vert_proc :: proc(p: vert_proc) {
	current_vert_proc = p
}

frag_proc :: proc()
current_frag_proc: frag_proc
bind_frag_proc :: proc(p: frag_proc) {
	current_frag_proc = p
}

// Vladimir Liberal: Nothing is to be done
// - figure out how to transform world space into camera space
// - camera space into screen space (onto the frustrum)
// - z divide happens when projecting onto the frustrum
// - from screen space (the frustrum/near plane) into NDC
// - figure out how to transform NDC (homogenous clip space) into raster space
// - rasterize whatever comes into the raster space
// - figure out fragment shading (depth buffer and shit)

// lets say that this function expects stuff to already be in NDC
// whatever happens before is not of its concern
// that way we can define something like bind_vert_proc and bind_frag_proc and allow them
// to work on the mesh data
draw_triangles :: proc() {
	buf := make([]vec4, len(current_mesh), context.temp_allocator)
	defer free_all(context.temp_allocator)
	for _, i in buf {
		current_vert_proc(&current_mesh[i], &buf[i])
        // current_frag_proc()
	}
}

// this normalizes NDC, x, y into [0, 1], z unchanged
normalize :: proc(v: ^vec3) {
	v.x = (v.x + f32(screen_width) / 2.0) / f32(screen_width)
	v.y = (v.y + f32(screen_height) / 2.0) / f32(screen_height)
}

to_raster :: proc(v: ^vec3) {
	v.x = v.x * f32(screen_width)
	v.y = v.y * f32(screen_height)
}

basic_vert :: proc(vin: ^Vert, vout: ^vec4) {
	vout := vec4{vin.norm.x, vin.norm.y, vin.norm.z, 1.0}
}


init :: proc() {
	img_buf = make([]vec3, screen_width * screen_height)
	depth_buf = make([]f32, screen_width * screen_height)
}

main :: proc() {
	init()
	defer delete(img_buf)
	defer delete(depth_buf)

	if !sdl3.Init({.VIDEO}) {
		fmt.printfln("Init fail: %s", sdl3.GetError())
		os.exit(1)
	}
	defer sdl3.Quit()

	if !sdl3.CreateWindowAndRenderer(
		"rasta",
		c.int(screen_width),
		c.int(screen_height),
		{.RESIZABLE},
		&sdl_win,
		&sdl_render,
	) {
		fmt.printfln("%s", sdl3.GetError())
		os.exit(1)
	}
	defer sdl3.DestroyWindow(sdl_win)
	sdl3.SetWindowPosition(sdl_win, sdl3.WINDOWPOS_CENTERED, sdl3.WINDOWPOS_CENTERED)


	triangle := []Vert {
		{vec3{-0.5, -0.5, 0.0}, {}, {}},
		{vec3{0.5, -0.5, 0.0}, {}, {}},
		{vec3{0.0, 0.5, 0.0}, {}, {}},
	}
    bind_vert_proc(basic_vert)

	loop: for {
		ev: sdl3.Event
		for sdl3.PollEvent(&ev) {
			#partial switch ev.type {
			case .QUIT:
				break loop
			}
		}
		sdl3.SetRenderDrawColorFloat(sdl_render, 0, 0, 0, 1)
		sdl3.RenderClear(sdl_render)

		bind_mesh(triangle[:])
        draw_triangles()

		sdl3.RenderPresent(sdl_render)
	}
}
