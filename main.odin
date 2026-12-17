package main

import "core:c"
import "core:fmt"
import "core:math"
import "core:math/linalg"
import "core:os"
import "core:slice"
import "core:time"
import "vendor:sdl3"

vec2 :: [2]f32
vec3 :: [3]f32
vec4 :: [4]f32
Vert :: struct {
	vert:  vec3,
	norm:  vec3,
	color: vec3,
}

mat4 :: matrix[4, 4]f32
mat3 :: matrix[3, 3]f32
mat2 :: matrix[2, 2]f32

Camera :: struct {
	pos, target, pos_z_dir, right, up: vec3,
}

screen_width := 800
screen_height := 600
img_buf: []vec3
depth_buf: []u16
sdl_win: ^sdl3.Window
sdl_surface: ^sdl3.Surface
// sdl_render: ^sdl3.Renderer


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

focal_length :: proc(fov: f32) -> f32 {
	return 1 / (math.tan(fov / 2))
}

get_translation_matrix :: proc {
	get_translation_matrix_3f,
	get_translation_matrix_v3,
}

get_translation_matrix_v3 :: proc(t: vec3) -> mat4 {
	trans := mat4{1, 0, 0, t.x, 0, 1, 0, t.y, 0, 0, 1, t.z, 0, 0, 0, 1}
	return trans
}
get_translation_matrix_3f :: proc(x, y, z: f32) -> mat4 {
	trans := mat4{1, 0, 0, x, 0, 1, 0, y, 0, 0, 1, z, 0, 0, 0, 1}
	return trans
}
get_rotation_matrix :: proc(a: vec3, angle: f32) -> mat4 {
	c := math.cos(angle)
	s := math.sin(angle)
	rot := mat4 {
		c + (1 - c) * a.x * a.x,
		(1 - c) * a.x * a.y - s * a.z,
		(1 - c) * a.x * a.z + s * a.y,
		0,
		(1 - c) * a.x * a.y + s * a.z,
		c + (1 - c) * a.y * a.y,
		(1 - c) * a.y * a.z - s * a.x,
		0,
		(1 - c) * a.x * a.z - s * a.y,
		(1 - c) * a.y * a.z + s * a.x,
		c + (1 - c) * a.z * a.z,
		0,
		0,
		0,
		0,
		1,
	}
	return rot
}

get_camera_matrix :: proc(fov: f32, pos: vec3, a: vec3, angle: f32) -> mat4 {
	f := focal_length(fov)
	c := math.cos(angle)
	s := math.sin(angle)
	extrinsic := mat4 {
		c + (1 - c) * a.x * a.x,
		(1 - c) * a.x * a.y - s * a.z,
		(1 - c) * a.x * a.z + s * a.y,
		pos.x,
		(1 - c) * a.x * a.y + s * a.z,
		c + (1 - c) * a.y * a.y,
		(1 - c) * a.y * a.z - s * a.x,
		pos.y,
		(1 - c) * a.x * a.z - s * a.y,
		(1 - c) * a.y * a.z + s * a.x,
		c + (1 - c) * a.z * a.z,
		pos.z,
		0,
		0,
		0,
		1,
	}
	intrinsic := mat4{-f, 0, 0, 0, 0, -f, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1}
	camera := intrinsic * linalg.inverse(extrinsic)
	return camera
}

DO_FACE_CULLING := true

// Vladimir Liberal: Nothing is to be done
// - figure out how to transform world space into camera space
// - camera space into screen space (onto the frustrum)
// - z divide happens when projecting onto the frustrum
// - from screen space (the frustrum/near plane) into NDC
// - figure out how to transform NDC (homogenous clip space) into raster space
// - rasterize whatever comes into the raster space
// - figure out fragment shading (depth buffer and shit)

clear_color :: proc {
	clear_color_f3,
	clear_color_v3,
}

clear_color_f3 :: proc(r, g, b: u8) {
    sdl3.FillSurfaceRect(sdl_surface, nil,
        sdl3.MapRGBA(sdl3.GetPixelFormatDetails(sdl_surface.format), nil, r, g, b, 1))
}
clear_color_v3 :: proc(c: vec3) {
    clear_color_f3(u8(c.r), u8(c.g), u8(c.b))
}

draw_triangles :: proc() {
	p := vec4{}
	color := vec3{}
	buf := make([]vec4, len(current_mesh), context.temp_allocator)
	slice.fill(depth_buf, u16(0xffff))

	defer free_all(context.temp_allocator)
	for _, i in buf {
		current_vert_proc(&current_mesh[i], &buf[i])
		buf[i].xyz = buf[i].xyz / buf[i].w
		normalize(&buf[i])
		to_raster(&buf[i])
		if (i + 1) % 3 == 0 {
			v1 := &buf[i - 2]
			v2 := &buf[i - 1]
			v3 := &buf[i]
			b_tl, b_br: [2]int
			b_tl.x = int(math.min(v1.x, v2.x, v3.x))
			b_tl.y = int(math.min(v1.y, v2.y, v3.y))
			b_br.x = int(math.max(v1.x, v2.x, v3.x))
			b_br.y = int(math.max(v1.y, v2.y, v3.y))
			for x in b_tl.x ..< math.min(b_br.x + 1, screen_width) {
				for y in b_tl.y ..< math.min(b_br.y + 1, screen_height) {
					p.x = f32(x)
					p.y = f32(y)
					if DO_FACE_CULLING && !get_winding(v1, v2, v3) {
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
					depth := l1 * v1.z + l2 * v2.z + l3 * v3.z
					depth_16 := u16(depth * f32(u16(0xffff)))
					depth_idx := y * screen_width + x - 1
					if depth_buf[depth_idx] < depth_16 {
						continue
					} else {
						depth_buf[depth_idx] = depth_16
					}
					sdl3.WriteSurfacePixelFloat(sdl_surface, c.int(p.x), c.int(p.y), **color, 1)
					// sdl3.SetRenderDrawColorFloat(sdl_render, **color, 1)
					// sdl3.RenderPoint(sdl_render, p.x, p.y)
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

// this normalizes NDC, x, y into [0, 1], z unchanged
normalize :: proc(v: ^vec4) {
	v^.x = (v.x + 1) / 2
	v^.y = (1 - v.y) / 2
	// v^.z = (1 - v.z) / 2
}

to_raster :: proc(v: ^vec4) {
	v^.x = v.x * f32(screen_width)
	v^.y = v.y * f32(screen_height)
}

model: mat4
view: mat4
proj: mat4
basic_vert :: proc(vin: ^Vert, vout: ^vec4) {
	vert := proj * view * model * [4]f32{**vin.vert, 1.0}
	vout^ = compress_values(**vert)
}

camera: Camera

get_perspective_matrix :: proc(fov, aspect, near, far: f32) -> mat4 {
	e := focal_length(fov)
	r := near / e
	l := -r
	t := aspect * near / e
	b := -t
	p := mat4 {
		2 * near / (r - l),
		0,
		(r + l) / (r - l),
		0,
		0,
		2 * near / (t - b),
		(t + b) / (t - b),
		0,
		0,
		0,
		-((far + near) / (far - near)),
		-((2 * near * far) / (far - near)),
		0,
		0,
		-1,
		0,
	}
	return p
}

get_look_at_matrix :: proc(c: ^Camera) -> mat4 {
	look_at :=
		mat4{**c.right, 0, **c.up, 0, **c.pos_z_dir, 0, 0, 0, 0, 1} *
		mat4{1, 0, 0, -c.pos.x, 0, 1, 0, -c.pos.y, 0, 0, 1, -c.pos.z, 0, 0, 0, 1}
	return look_at
}

compute_camera :: proc(cam: ^Camera) {
	cam^.pos_z_dir = linalg.normalize(cam.pos - cam.target)
	up: vec3 = {0, 1, 0}
	cam^.right = linalg.normalize(linalg.cross(up, cam.pos_z_dir))
	cam^.up = linalg.normalize(linalg.cross(cam.pos_z_dir, cam.right))
}


init_buffers :: proc() {
	img_buf = make([]vec3, screen_width * screen_height)
	depth_buf = make([]u16, screen_width * screen_height)
}

cube := [?]Vert {
	{{-0.5, -0.5, -0.5}, {}, {1, 1, 1}},
	{{0.5, -0.5, -0.5}, {}, {1, 0, 0}},
	{{0.5, 0.5, -0.5}, {}, {0, 1, 0}},
	{{0.5, 0.5, -0.5}, {}, {1, 1, 1}},
	{{-0.5, 0.5, -0.5}, {}, {0, 0.2, 1}},
	{{-0.5, -0.5, -0.5}, {}, {0.2, 0.0, 0.1}},
	{{-0.5, -0.5, 0.5}, {}, {.2, .3, .4}},
	{{0.5, -0.5, 0.5}, {}, {}},
	{{0.5, 0.5, 0.5}, {}, {}},
	{{0.5, 0.5, 0.5}, {}, {}},
	{{-0.5, 0.5, 0.5}, {}, {}},
	{{-0.5, -0.5, 0.5}, {}, {}},
	{{-0.5, 0.5, 0.5}, {}, {}},
	{{-0.5, 0.5, -0.5}, {}, {}},
	{{-0.5, -0.5, -0.5}, {}, {}},
	{{-0.5, -0.5, -0.5}, {}, {}},
	{{-0.5, -0.5, 0.5}, {}, {}},
	{{-0.5, 0.5, 0.5}, {}, {}},
	{{0.5, 0.5, 0.5}, {}, {}},
	{{0.5, 0.5, -0.5}, {}, {}},
	{{0.5, -0.5, -0.5}, {}, {}},
	{{0.5, -0.5, -0.5}, {}, {}},
	{{0.5, -0.5, 0.5}, {}, {}},
	{{0.5, 0.5, 0.5}, {}, {1, 1, 1}},
	{{-0.5, -0.5, -0.5}, {}, {1, 0, 0}},
	{{0.5, -0.5, -0.5}, {}, {}},
	{{0.5, -0.5, 0.5}, {}, {}},
	{{0.5, -0.5, 0.5}, {}, {}},
	{{-0.5, -0.5, 0.5}, {}, {}},
	{{-0.5, -0.5, -0.5}, {}, {}},
	{{-0.5, 0.5, -0.5}, {}, {1, 0, 1}},
	{{0.5, 0.5, -0.5}, {}, {0, 0, 1}},
	{{0.5, 0.5, 0.5}, {}, {}},
	{{0.5, 0.5, 0.5}, {}, {}},
	{{-0.5, 0.5, 0.5}, {}, {}},
	{{-0.5, 0.5, -0.5}, {}, {}},
}

main :: proc() {
	init_buffers()
	defer delete(img_buf)
	defer delete(depth_buf)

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
	sdl_surface = sdl3.GetWindowSurface(sdl_win)
	defer sdl3.DestroySurface(sdl_surface)
	defer sdl3.DestroyWindow(sdl_win)
	sdl3.SetWindowPosition(sdl_win, sdl3.WINDOWPOS_CENTERED, sdl3.WINDOWPOS_CENTERED)


	triangle := []Vert {
		{vec3{-0.5, 0.0, 0.0}, {}, {1.0, 0.0, 0.0}},
		{vec3{0.5, 0.0, 0.0}, {}, {0.0, 1.0, 0.0}},
		{vec3{0.0, 1.0, 0.0}, {}, {0.0, 0.0, 1.0}},
	}
	camera.pos = vec3{0, 0, 4}
	camera.target = vec3{0, 0, 0}
	bind_vert_proc(basic_vert)

	model = linalg.identity(mat4)
	proj = get_perspective_matrix(45, f32(screen_width) / f32(screen_height), 0.1, 1000.0)

	DO_FACE_CULLING = false
	bind_mesh(cube[:])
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
				delete(img_buf)
				delete(depth_buf)
				init_buffers()
                sdl_surface = sdl3.GetWindowSurface(sdl_win)
                proj = get_perspective_matrix(45, f32(screen_width) / f32(screen_height), 0.1, 1000.0)
			case .KEY_DOWN:
				if ev.key.key == sdl3.K_W {
					camera.pos += -camera.pos_z_dir * 0.02
				}
				if ev.key.key == sdl3.K_S {
					camera.pos -= -camera.pos_z_dir * 0.02
				}
			}
		}
		clear_color(255, 100, 0)
		r := get_rotation_matrix(vec3{0, 1.0, 0}, rot)
		model = r * linalg.identity(mat4)
		compute_camera(&camera)
		view = get_look_at_matrix(&camera)
		draw_triangles()


		rot += 0.02
		sdl3.UpdateWindowSurface(sdl_win)
		time.sleep(time.Millisecond * 10)
		// break loop
	}
}
