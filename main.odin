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
	color: vec3,
}

mat4 :: matrix[4, 4]f32
mat3 :: matrix[3, 3]f32
mat2 :: matrix[2, 2]f32

screen_width := 800
screen_height := 600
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
	p := vec4{}
	color := vec3{}
	buf := make([]vec4, len(current_mesh), context.temp_allocator)
	defer free_all(context.temp_allocator)
	for _, i in buf {
		current_vert_proc(&current_mesh[i], &buf[i])
		normalize(&buf[i])
		to_raster(&buf[i])
		if (i + 1) % 3 == 0 {
			//TODO: perspective divide somewhere here?
			v1 := &buf[i - 2]
			v2 := &buf[i - 1]
			v3 := &buf[i]
			for x in 0 ..< screen_width {
				for y in 0 ..< screen_height {
					p.x = f32(x)
					p.y = f32(y)
                    if !get_winding(v1, v2, v3) {
                        continue
                    }
					l1, l2, l3 := get_baricentric_for(&p, v1, v2, v3)
					if (!(0 <= l1 && l1 <= 1.0 && 0 <= l2 && l2 <= 1.0 && 0 <= l3 && l3 <= 1.0)) {
						continue
					}
					c1 := &current_mesh[i - 2].color
					c2 := &current_mesh[i - 1].color
					c3 := &current_mesh[i].color
					color.x = l1 * c1.x + l2 * c2.x + l3 * c3.x
					color.y = l1 * c1.y + l2 * c2.y + l3 * c3.y
					color.z = l1 * c1.z + l2 * c2.z + l3 * c3.z
                    //TODO: current_frag_proc()
					sdl3.SetRenderDrawColorFloat(sdl_render, color.x, color.y, color.z, 1)
					sdl3.RenderPoint(sdl_render, p.x, p.y)
				}
			}
		}
	}
}

get_winding :: proc(v0, v1, v2: ^vec4) -> (pos_z: bool) {
    a := vec3{v2.x - v0.x, v2.y - v0.y, v2.z - v0.z}
	b := vec3{v1.x - v0.x, v1.y - v0.y, v1.z - v0.z}
    cross := a.x * b.y - a.y * b.x
    return cross > 0
}

get_baricentric_for :: proc(p, v1, v2, v3: ^vec4) -> (l1, l2, l3: f32) {
	det_A := 1.0 / ((v1.x - v3.x) * (v2.y - v3.y) - (v1.y - v3.y) * (v2.x - v3.x))
	inv_A := det_A * mat2{v2.y - v3.y, v3.x - v2.x, v3.y - v1.y, v1.x - v3.x}
	B := [2]f32{p.x - v3.x, p.y - v3.y}
	L := inv_A * B
	l1 = L.x
	l2 = L.y
	l3 = 1 - l1 - l2
	return l1, l2, l3
}

draw_triangle :: proc(v1, v2, v3: ^vec4) {
}

// this normalizes NDC, x, y into [0, 1], z unchanged
normalize :: proc(v: ^vec4) {
	v^.x = (v.x + 1) / 2
	v^.y = (1 - v.y) / 2
}

to_raster :: proc(v: ^vec4) {
	v^.x = v.x * f32(screen_width)
	v^.y = v.y * f32(screen_height)
}

basic_vert :: proc(vin: ^Vert, vout: ^vec4) {
	vout^ = vec4{vin.vert.x, vin.vert.y, vin.vert.z, 1.0}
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
		{vec3{-0.5, -0.5, 0.0}, {}, {1.0, 0.0, 0.0}},
		{vec3{0.5, -0.5, 0.0}, {}, {0.0, 1.0, 0.0}},
		{vec3{0.0, 0.5, 0.0}, {}, {0.0, 0.0, 1.0}},
	}
	bind_vert_proc(basic_vert)

	loop: for {
		ev: sdl3.Event
		for sdl3.PollEvent(&ev) {
			#partial switch ev.type {
			case .QUIT:
				break loop
            case .WINDOW_RESIZED:
                screen_width = int(ev.display.data1)
                screen_height = int(ev.display.data2)
			}
		}
		sdl3.SetRenderDrawColorFloat(sdl_render, 0, 0, 0, 1)
		sdl3.RenderClear(sdl_render)

		bind_mesh(triangle[:])
		draw_triangles()

		sdl3.RenderPresent(sdl_render)
	}
}
