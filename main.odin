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

// this normalizes NDC, x, y into [0, 1], z unchanged
normalize :: proc(v: vec3) -> vec3 {
	n := vec3 {
		(v.x + f32(screen_width) / 2.0) / f32(screen_width),
		(v.y + f32(screen_height) / 2.0) / f32(screen_height),
		v.z,
	}
	return n
}

to_raster :: proc(v: vec3) -> vec3 {
	r := vec3{v.x * f32(screen_width), v.y * f32(screen_height), v.z}
	return r
}


init :: proc() {
	img_buf = make([]vec3, screen_width * screen_height)
	depth_buf = make([]f32, screen_width * screen_height)
}

main :: proc() {
	init()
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
		sdl3.RenderPresent(sdl_render)
	}
	triangle := [3]vec3{vec3{-0.5, -0.5, 0.0}, vec3{0.5, -0.5, 0.0}, vec3{0.0, 0.5, 0.0}}
	// Vladimir Liberal: Nothing is to be done
	// - figure out how to transform world space into camera space
	// - camera space into screen space (onto the frustrum)
	// - z divide happens when projecting onto the frustrum
	// - from screen space (the frustrum/near plane) into NDC
	// - figure out how to transform NDC (homogenous clip space) into raster space
	// - rasterize whatever comes into the raster space
	// - figure out fragment shading (depth buffer and shit)
}
