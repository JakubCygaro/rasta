package renderer

import "core:c"
import "core:fmt"
import "core:math"
import "core:slice"
import "vendor:sdl3"

vec2 :: [2]f32
vec3 :: [3]f32
vec4 :: [4]f32

mat4 :: matrix[4, 4]f32
mat3 :: matrix[3, 3]f32
mat2 :: matrix[2, 2]f32
Camera :: struct {
	pos, pos_z_dir, right, up, front: vec3,
	pitch, yaw:                       f32,
}

Vert :: struct {
	vert:  vec3,
	norm:  vec3,
	color: vec4,
}

FaceCull :: enum {
	FRONT,
	BACK,
	NONE,
}

Shader :: struct {
	vs:   vert_proc,
	fs:   frag_proc,
	data: rawptr,
}
vert_proc :: proc(data: rawptr, vin: ^Vert, vout: ^vec4)
frag_proc :: proc(data: rawptr, vin: ^Vert, cout: ^vec4)

Buffers :: struct {
	surface: ^sdl3.Surface,
	depth:   []u16,
}

@(private)
_w, _h: int
@(private)
_bufs: ^Buffers
@(private)
_shader: Shader
@(private)
_mesh: []Vert

bind_mesh :: proc(m: []Vert) {
	_mesh = m
}
bind_shader :: proc(s: Shader) {
	_shader = s
}
bind_bufs :: proc(b: ^Buffers) {
	_bufs = b
}
set_dims :: proc(w, h: int) {
	_w, _h = w, h
}

DO_FACE_CULLING: FaceCull = .FRONT

clear_color :: proc {
	clear_color_f3,
	clear_color_v3,
}

clear_color_f3 :: proc(r, g, b: u8) {
	sdl3.FillSurfaceRect(
		_bufs.surface,
		nil,
		sdl3.MapRGBA(sdl3.GetPixelFormatDetails(_bufs.surface.format), nil, r, g, b, 1),
	)
}
clear_color_v3 :: proc(c: vec3) {
	clear_color_f3(u8(c.r), u8(c.g), u8(c.b))
}
clear_depth :: proc {
    clear_depth_max,
    clear_depth_u16,
}
clear_depth_max :: proc() {
	slice.fill(_bufs.depth, u16(0xffff))
}
clear_depth_u16 :: proc(d: u16) {
	slice.fill(_bufs.depth, d)
}


// Vladimir Liberal: Nothing is to be done
// - figure out how to transform world space into camera space
// - camera space into screen space (onto the frustrum)
// - z divide happens when projecting onto the frustrum
// - from screen space (the frustrum/near plane) into NDC
// - figure out how to transform NDC (homogenous clip space) into raster space
// - rasterize whatever comes into the raster space
// - figure out fragment shading (depth buffer and shit)
draw_triangles :: proc() {
	p := vec4{}
	color := vec3{}
	buf := make([]vec4, len(_mesh), context.temp_allocator)
	vs, fs, d := _shader.vs, _shader.fs, _shader.data
	defer free_all(context.temp_allocator)
	for _, i in buf {
		vs(d, &_mesh[i], &buf[i])
		buf[i].xyz = buf[i].xyz / buf[i].w
		// fmt.println(buf[i])
		normalize(&buf[i])
		to_raster(&buf[i])
		if (i + 1) % 3 == 0 {
			v1 := &buf[i - 2]
			v2 := &buf[i - 1]
			v3 := &buf[i]
			c1, c2, c3: vec4
			fs(d, &_mesh[i - 2], &c1)
			fs(d, &_mesh[i - 1], &c1)
			fs(d, &_mesh[i - 0], &c1)
			b_tl, b_br: [2]int
			b_tl.x = int(math.min(v1.x, v2.x, v3.x))
			b_tl.y = int(math.min(v1.y, v2.y, v3.y))
			b_br.x = int(math.max(v1.x, v2.x, v3.x))
			b_br.y = int(math.max(v1.y, v2.y, v3.y))
			max :: math.max
			min :: math.min
			for x in max(b_tl.x, 0) ..< min(b_br.x + 1, _w) {
				for y in max(b_tl.y, 0) ..< min(b_br.y + 1, _h) {
					p.x = f32(x)
					p.y = f32(y)
					if DO_FACE_CULLING != .NONE &&
					   (!get_winding(v1, v2, v3) && DO_FACE_CULLING == .FRONT) {
						continue
					}
					l1, l2, l3 := get_baricentric_for(&p, v1, v2, v3)
					if (!(0 <= l1 && l1 <= 1.0 && 0 <= l2 && l2 <= 1.0 && 0 <= l3 && l3 <= 1.0)) {
						continue
					}
					depth := l1 * v1.z + l2 * v2.z + l3 * v3.z
					if (depth > 1.0 || depth < 0.0) {
						continue
					}
					color.x = l1 * c1.x + l2 * c2.x + l3 * c3.x
					color.y = l1 * c1.y + l2 * c2.y + l3 * c3.y
					color.z = l1 * c1.z + l2 * c2.z + l3 * c3.z

					depth_16 := u16(depth * f32(u16(0xffff)))
					depth_idx := y * _w + x
					depth_buf := _bufs.depth
					if depth_buf[depth_idx] < depth_16 {
						continue
					} else {
						depth_buf[depth_idx] = depth_16
					}
					sdl3.WriteSurfacePixelFloat(_bufs.surface, c.int(p.x), c.int(p.y), **color, 1)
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
}

to_raster :: proc(v: ^vec4) {
	v^.x = v.x * f32(_w)
	v^.y = v.y * f32(_h)
}
