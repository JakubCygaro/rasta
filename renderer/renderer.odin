package renderer

import "core:c"
import "core:fmt"
import "core:math"
import "core:math/linalg"
import "core:slice"
import "vendor:sdl3"

vec2 :: [2]f32
vec3 :: [3]f32
vec4 :: [4]f32
vec4u8 :: [4]u8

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

vert :: proc(v: vec3 = {}, n: vec3 = {}, c: vec4 = {}) -> Vert {
	return Vert{vert = v, norm = n, color = c}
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
vert_proc :: proc(data: rawptr, vin: ^Vert) -> vec4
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
@(private)
_near, _far: f32

bind_mesh :: proc(m: []Vert) {
	_mesh = m
}
bind_shader :: proc(s: Shader) {
	_shader = s
}
bind_bufs :: proc(b: ^Buffers) {
	_bufs = b
}
set_viewport :: proc(w, h: int) {
	_w, _h = w, h
}
set_near_far :: proc(n, f: f32) {
	_near, _far = n, f
}

DO_FACE_CULLING: FaceCull = .BACK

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
@(private)
clip_zw :: proc(z, w: f32) -> bool {
	return -w < z && z < w
}
@(private)
Clipped :: struct {
	vert, color: vec4,
}

@(private)
clip_intersect_edge :: proc(t0, t1: Clipped, v0, v1: f32) -> Clipped {
	t := v0 / (v0 - v1)

	v: Clipped
	v.vert = (1 - t) * t0.vert + t * t1.vert
	v.color = (1 - t) * t0.color + t * t1.color
	return v
}

@(private)
clip_triangle :: proc(triangle, result: []Clipped, eq: vec4) -> int {
	result_ptr := 0
	values := [3]f32 {
		0 = linalg.dot(triangle[0].vert, eq),
		1 = linalg.dot(triangle[1].vert, eq),
		2 = linalg.dot(triangle[2].vert, eq),
	}
	mask: u8 = (values[0] < 0.0 ? 1 : 0) | (values[1] < 0.0 ? 2 : 0) | (values[2] < 0.0 ? 4 : 0)
	switch mask {
	case 0b000:
		//fmt.println("case 1", triangle)
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = triangle[1]; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		return 3
	case 0b001:
		//fmt.println("case 2")
		v01 := clip_intersect_edge(triangle[0], triangle[1], values[0], values[1])
		v02 := clip_intersect_edge(triangle[0], triangle[2], values[0], values[2])
		result[result_ptr] = v01; result_ptr += 1
		result[result_ptr] = triangle[1]; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		result[result_ptr] = v01; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		result[result_ptr] = v02; result_ptr += 1
		return 6
	case 0b010:
		//fmt.println("case 3")
		v10 := clip_intersect_edge(triangle[1], triangle[0], values[1], values[0])
		v12 := clip_intersect_edge(triangle[1], triangle[2], values[1], values[2])
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = v10; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		result[result_ptr] = v10; result_ptr += 1
		result[result_ptr] = v12; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		return 6
	case 0b100:
		//fmt.println("case 4")
		v20 := clip_intersect_edge(triangle[2], triangle[0], values[2], values[0])
		v21 := clip_intersect_edge(triangle[2], triangle[1], values[2], values[1])
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = triangle[1]; result_ptr += 1
		result[result_ptr] = v21; result_ptr += 1
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = v21; result_ptr += 1
		result[result_ptr] = v20; result_ptr += 1
		return 6
	case 0b110:
		//fmt.println("case 5")
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = clip_intersect_edge(
			triangle[1],
			triangle[0],
			values[1],
			values[0],
		); result_ptr += 1
		result[result_ptr] = clip_intersect_edge(
			triangle[2],
			triangle[0],
			values[2],
			values[0],
		); result_ptr += 1
		return 3
	case 0b101:
		//fmt.println("case 6")
		result[result_ptr] = clip_intersect_edge(triangle[0], triangle[1], values[0], values[1])
		result_ptr += 1
		result[result_ptr] = triangle[1]
		result_ptr += 1
		result[result_ptr] = clip_intersect_edge(triangle[2], triangle[1], values[2], values[1])
		result_ptr += 1
		return 3
	case 0b011:
		//fmt.println("case 7")
		result[result_ptr] = clip_intersect_edge(triangle[0], triangle[2], values[0], values[2])
		result_ptr += 1
		result[result_ptr] = clip_intersect_edge(triangle[1], triangle[2], values[1], values[2])
		result_ptr += 1
		result[result_ptr] = triangle[2]
		result_ptr += 1
		return 3
	case 0b111:
		//fmt.println("case 8")
		return 0
	}
	return 0
}
@(private)
clip_triangles :: proc(verts: []Clipped, begin, end: int) -> int {
	end := end
	@(static) clip_eqs := [?]vec4 {
		//   Z + W > 0
		{0, 0, 1, 1},
		// - Z + W > 0
		{0, 0, -1, 1},
	}
	result: [12]Clipped
	for eq in clip_eqs {
		result_end := 0
		for triangle := begin; triangle < end; triangle += 3 {
			result_end += clip_triangle(verts[triangle:triangle + 3], result[result_end:], eq)
		}
		copy(verts[begin:], result[:result_end])
		end = result_end
	}
	return end
}
draw_triangles :: proc() {
	p := vec4{}
	color := vec3{}
	buf := make([]vec4, len(_mesh), context.temp_allocator)
	vs, fs, d := _shader.vs, _shader.fs, _shader.data
	defer free_all(context.temp_allocator)
	for i := 0; i < len(_mesh); i += 3 {
		clipped: [12]Clipped
		clipped[0].vert = vs(d, &_mesh[i + 0])
		clipped[1].vert = vs(d, &_mesh[i + 1])
		clipped[2].vert = vs(d, &_mesh[i + 2])
		winding := #force_inline get_winding(&clipped[0].vert, &clipped[1].vert, &clipped[2].vert)
		switch DO_FACE_CULLING {
		case .NONE:
			break
		case .BACK:
			winding or_continue
		case .FRONT:
			(!winding) or_continue
		}
		fs(d, &_mesh[i + 0], &clipped[0].color)
		fs(d, &_mesh[i + 1], &clipped[1].color)
		fs(d, &_mesh[i + 2], &clipped[2].color)

		clipped_end := #force_inline clip_triangles(clipped[:], 0, 3)
		// clipped_end := #force_inline clip_triangles(clipped[0], clipped[1], clipped[2], clipped[:])
		for ci := 0; ci < clipped_end; ci += 3 {
			// clip space
			v1 := &clipped[ci + 0].vert
			v2 := &clipped[ci + 1].vert
			v3 := &clipped[ci + 2].vert
			// perspective divide
			v1.xyz /= v1.w
			v2.xyz /= v2.w
			v3.xyz /= v3.w

			#force_inline normalize(v1)
			#force_inline normalize(v2)
			#force_inline normalize(v3)
			#force_inline to_raster(v1)
			#force_inline to_raster(v2)
			#force_inline to_raster(v3)
			// bounds: top-left & bottom-right
			b_tl, b_br: [2]int
			b_tl.x = int(math.min(v1.x, v2.x, v3.x))
			b_tl.y = int(math.min(v1.y, v2.y, v3.y))
			b_br.x = int(math.max(v1.x, v2.x, v3.x))
			b_br.y = int(math.max(v1.y, v2.y, v3.y))
			c1, c2, c3 := clipped[ci + 0].color, clipped[ci + 1].color, clipped[ci + 2].color
			max :: math.max
			min :: math.min

			for x in max(b_tl.x, 0) ..< min(b_br.x, _w) {
				for y in max(b_tl.y, 0) ..< min(b_br.y, _h) {
					p.x = f32(x)
					p.y = f32(y)
					l1, l2, l3 := #force_inline get_baricentric_for(&p, v1, v2, v3)
					if l1 < 0.0 || l2 < 0.0 || l3 < 0.0 {
						continue
					}
					depth := l1 * v1.z + l2 * v2.z + l3 * v3.z
					depth = (depth + 1) / 2.0
					depth_16 := u16(depth * f32(u16(0xffff)))
					depth_idx := y * _w + x
					depth_buf := _bufs.depth
					if depth_buf[depth_idx] < depth_16 {
						continue
					} else {
						depth_buf[depth_idx] = depth_16
					}
                    l1 /= v1.w
                    l2 /= v2.w
                    l3 /= v3.w
                    lsum := l1 + l2 + l3
                    l1 /= lsum
                    l2 /= lsum
                    l3 /= lsum
					color.x = l1 * c1.x + l2 * c2.x + l3 * c3.x
					color.y = l1 * c1.y + l2 * c2.y + l3 * c3.y
					color.z = l1 * c1.z + l2 * c2.z + l3 * c3.z
					pxl_color: u32
					when ODIN_ENDIAN == .Little {
						pxl_color = #force_inline f32color_to_u32abgr(compress_values(**color, 1))
					} else {
						pxl_color = #force_inline f32color_to_u32rgba(compress_values(**color, 1))
					}
					#force_inline set_pixel(_bufs.surface, int(p.x), int(p.y), pxl_color)
				}
			}
		}

	}
}

@(private)
get_pixel :: proc(surf: ^sdl3.Surface, x, y: int) -> u32 {
	pxls := transmute([^]u8)surf.pixels
	pxl := transmute(^u32)&pxls[y * int(surf.pitch) + x * 4]
	return pxl^
}

@(private)
get_pixel_ptr :: proc(surf: ^sdl3.Surface, x, y: int) -> ^u32 {
	pxls := transmute([^]u8)surf.pixels
	pxl := transmute(^u32)&pxls[y * int(surf.pitch) + x * 4]
	return pxl
}

@(private)
set_pixel :: proc(surf: ^sdl3.Surface, x, y: int, color: u32) {
	pxls := transmute([^]u8)surf.pixels
	pxl := transmute(^u32)&pxls[y * int(surf.pitch) + x * 4]
	pxl^ = color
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
	floor :: math.floor
	v^.x = floor(v.x * f32(_w))
	v^.y = floor(v.y * f32(_h))
	// v^.z += 1.0
}
