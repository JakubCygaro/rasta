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
DepthTest :: enum {
	DO_DEPTH_TEST,
	NO_DEPTH_TEST,
}

Shader :: struct {
	vs:   vert_proc,
	fs:   frag_proc,
	data: rawptr,
}
vert_proc :: proc(data: rawptr, loc: []f32, out: []f32) -> vec4
frag_proc :: proc(data: rawptr, vin: ^vec4, in_: []f32) -> vec4

Buffers :: struct {
	surface: ^sdl3.Surface,
	depth:   []u16,
}

Mesh :: []f32
MAX_ATTRIB_COUNT :: 16
Vertex_Attributes :: [MAX_ATTRIB_COUNT]f32
Vertex_Attribute_Conf :: struct {
	vs_input_count: int,
	attrib_count:   int,
}

@(private)
_w, _h: int
@(private)
_bufs: ^Buffers
@(private)
_shader: Shader
@(private)
_mesh: Mesh
@(private)
_vac: ^Vertex_Attribute_Conf
@(private)
_near, _far: f32

bind_mesh :: proc(m: Mesh, vac: ^Vertex_Attribute_Conf) {
	_mesh, _vac = m, vac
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
DEPTH_TEST: DepthTest = .DO_DEPTH_TEST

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
Clipped :: struct {
	vert:    vec4,
	attribs: Vertex_Attributes,
}

@(private)
clip_intersect_edge :: proc(t0, t1: ^Clipped, v0, v1: f32) -> Clipped {
	t := v0 / (v0 - v1)

	v: Clipped
	v.vert = (1 - t) * t0.vert + t * t1.vert
	for vai in 0 ..< _vac.vs_input_count {
		v.attribs[vai] = (1 - t) * t0.attribs[vai] + t * t0.attribs[vai]
	}
	// v.color = (1 - t) * t0.color + t * t1.color
	// v.norm = (1 - t) * t0.norm + t * t1.norm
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
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = triangle[1]; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		return 3
	case 0b001:
		v01 := clip_intersect_edge(&triangle[0], &triangle[1], values[0], values[1])
		v02 := clip_intersect_edge(&triangle[0], &triangle[2], values[0], values[2])
		result[result_ptr] = v01; result_ptr += 1
		result[result_ptr] = triangle[1]; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		result[result_ptr] = v01; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		result[result_ptr] = v02; result_ptr += 1
		return 6
	case 0b010:
		v10 := clip_intersect_edge(&triangle[1], &triangle[0], values[1], values[0])
		v12 := clip_intersect_edge(&triangle[1], &triangle[2], values[1], values[2])
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = v10; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		result[result_ptr] = v10; result_ptr += 1
		result[result_ptr] = v12; result_ptr += 1
		result[result_ptr] = triangle[2]; result_ptr += 1
		return 6
	case 0b100:
		v20 := clip_intersect_edge(&triangle[2], &triangle[0], values[2], values[0])
		v21 := clip_intersect_edge(&triangle[2], &triangle[1], values[2], values[1])
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = triangle[1]; result_ptr += 1
		result[result_ptr] = v21; result_ptr += 1
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = v21; result_ptr += 1
		result[result_ptr] = v20; result_ptr += 1
		return 6
	case 0b110:
		result[result_ptr] = triangle[0]; result_ptr += 1
		result[result_ptr] = clip_intersect_edge(
			&triangle[1],
			&triangle[0],
			values[1],
			values[0],
		); result_ptr += 1
		result[result_ptr] = clip_intersect_edge(
			&triangle[2],
			&triangle[0],
			values[2],
			values[0],
		); result_ptr += 1
		return 3
	case 0b101:
		result[result_ptr] = clip_intersect_edge(&triangle[0], &triangle[1], values[0], values[1])
		result_ptr += 1
		result[result_ptr] = triangle[1]
		result_ptr += 1
		result[result_ptr] = clip_intersect_edge(&triangle[2], &triangle[1], values[2], values[1])
		result_ptr += 1
		return 3
	case 0b011:
		result[result_ptr] = clip_intersect_edge(&triangle[0], &triangle[2], values[0], values[2])
		result_ptr += 1
		result[result_ptr] = clip_intersect_edge(&triangle[1], &triangle[2], values[1], values[2])
		result_ptr += 1
		result[result_ptr] = triangle[2]
		result_ptr += 1
		return 3
	case 0b111:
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
// @(private)
// vert_to_clipped :: proc(v: Vert) -> Clipped {
// 	return Clipped{vert = compress_values(**v.vert, 1.0), norm = v.norm, color = v.color}
// }
draw_triangles :: proc() {
	p := vec4{}
	color := vec4{}
	buf := make([]vec4, len(_mesh), context.temp_allocator)
	vs, fs, d := _shader.vs, _shader.fs, _shader.data
	defer free_all(context.temp_allocator)
	mesh: for i := 0; i < len(_mesh); i += 3 * _vac.vs_input_count {
		clipped: [12]Clipped
		// clipped[0] = #force_inline vert_to_clipped(_mesh[i + 0])
		// clipped[1] = #force_inline vert_to_clipped(_mesh[i + 1])
		// clipped[2] = #force_inline vert_to_clipped(_mesh[i + 2])
		i0 := i
		i1 := i + _vac.vs_input_count
		i2 := i + 2 * _vac.vs_input_count
		clipped[0].vert = vs(d, _mesh[i0:i0 + _vac.vs_input_count], clipped[0].attribs[:])
		clipped[1].vert = vs(d, _mesh[i1:i1 + _vac.vs_input_count], clipped[1].attribs[:])
		clipped[2].vert = vs(d, _mesh[i2:i2 + _vac.vs_input_count], clipped[2].attribs[:])
		clipped_end := #force_inline clip_triangles(clipped[:], 0, 3)
		clip: for ci := 0; ci < clipped_end; ci += 3 {
			// clip space
			cl1 := &clipped[ci + 0]
			cl2 := &clipped[ci + 1]
			cl3 := &clipped[ci + 2]
			v1 := &cl1.vert
			v2 := &cl2.vert
			v3 := &cl3.vert
			// perspective divide
			v1.xyz /= v1.w
			v2.xyz /= v2.w
			v3.xyz /= v3.w
			winding := #force_inline get_winding(v1^, v2^, v3^)
			#partial switch DO_FACE_CULLING {
			case .BACK:
				winding or_continue mesh
			case .FRONT:
				(!winding) or_continue mesh
			}
			r1 := #force_inline normalize(v1^)
			r2 := #force_inline normalize(v2^)
			r3 := #force_inline normalize(v3^)
			r1 = #force_inline to_raster(r1)
			r2 = #force_inline to_raster(r2)
			r3 = #force_inline to_raster(r3)
			// bounds: top-left & bottom-right
			max :: math.max
			min :: math.min
			b_tl, b_br: [2]int
			b_tl.x = int(min(r1.x, r2.x, r3.x))
			b_tl.y = int(min(r1.y, r2.y, r3.y))
			b_br.x = int(max(r1.x, r2.x, r3.x))
			b_br.y = int(max(r1.y, r2.y, r3.y))

			for x in max(b_tl.x, 0) ..< min(b_br.x, _w) {
				for y in max(b_tl.y, 0) ..< min(b_br.y, _h) {
					p.x = f32(x)
					p.y = f32(y)
					l1, l2, l3 := #force_inline get_baricentric_for(&p, &r1, &r2, &r3)
					if l1 < 0.0 || l2 < 0.0 || l3 < 0.0 {
						continue
					}
					if DEPTH_TEST == .DO_DEPTH_TEST {
						depth := l1 * r1.z + l2 * r2.z + l3 * r3.z
						depth = (depth + 1) / 2.0
						depth_16 := u16(depth * f32(u16(0xffff) - 1))
						depth_idx := y * _w + x
						depth_buf := _bufs.depth
						if depth_buf[depth_idx] < depth_16 {
							continue
						} else {
							depth_buf[depth_idx] = depth_16
						}
					}
					l1 /= r1.w; l2 /= r2.w; l3 /= r3.w
					lsum := l1 + l2 + l3
					l1 /= lsum; l2 /= lsum; l3 /= lsum
					cli := #force_inline interpolate_attribs(cl1, cl2, cl3, l1, l2, l3)
					color := fs(d, &cli.vert, cli.attribs[:])
					// color.a = 1.0
					pxl_color: u32
					when ODIN_ENDIAN == .Little {
						pxl_color = #force_inline f32color_to_u32abgr(color)
					} else {
						pxl_color = #force_inline f32color_to_u32rgba(color)
					}
					#force_inline set_pixel_u32(_bufs.surface, int(p.x), int(p.y), pxl_color)
				}
			}
		}

	}
}

@(private)
interpolate_attribs :: proc(c1, c2, c3: ^Clipped, l1, l2, l3: f32) -> Clipped {
	cout: Clipped
	cout.vert.x = l1 * c1.vert.x + l2 * c2.vert.x + l3 * c3.vert.x
	for vai in 0 ..< _vac.attrib_count {
		cout.attribs[vai] = l1 * c1.attribs[vai] + l2 * c2.attribs[vai] + l3 * c3.attribs[vai]
	}
	return cout
	// vert: vec4
	// vert.x = l1 * c1.vert.x + l2 * c2.vert.x + l3 * c3.vert.x
	// vert.y = l1 * c1.vert.y + l2 * c2.vert.y + l3 * c3.vert.y
	// vert.z = l1 * c1.vert.z + l2 * c2.vert.z + l3 * c3.vert.z
	// vert.w = l1 * c1.vert.w + l2 * c2.vert.w + l3 * c3.vert.w
	//
	// color: vec4
	// color.x = l1 * c1.color.x + l2 * c2.color.x + l3 * c3.color.x
	// color.y = l1 * c1.color.y + l2 * c2.color.y + l3 * c3.color.y
	// color.z = l1 * c1.color.z + l2 * c2.color.z + l3 * c3.color.z
	// color.a = l1 * c1.color.a + l2 * c2.color.a + l3 * c3.color.a
	//
	// norm: vec3
	// norm.x = l1 * c1.norm.x + l2 * c2.norm.x + l3 * c3.norm.x
	// norm.y = l1 * c1.norm.y + l2 * c2.norm.y + l3 * c3.norm.y
	// norm.z = l1 * c1.norm.z + l2 * c2.norm.z + l3 * c3.norm.z

	// return Clipped{vert = vert, color = color, norm = norm}
}

get_pixel_u32 :: proc(surf: ^sdl3.Surface, x, y: int) -> u32 {
	return (#force_inline get_pixel_ptr_u32(surf, x, y))^
}
get_pixel_u8 :: proc(surf: ^sdl3.Surface, x, y: int) -> u8 {
	return (#force_inline get_pixel_ptr_u8(surf, x, y))^
}

Pixel_Format :: sdl3.PixelFormat

// Pixel_Format_Size :: #sparse [Pixel_Format]int {
//     .RGBA32 = 4,
//     .ARGB32 = 4,
//     .RGB24 = 3,
//     .BGR24 = 3
//     .UNKNOWN
//     .INDEX1LSB
//     .INDEX1MSB
//     .INDEX2LSB
//     .INDEX2MSB
//     .INDEX4LSB
//     .INDEX4MSB
//     .INDEX8
//     .RGB332
//     .XRGB4444
//     .XBGR4444
//     .XRGB1555
//     .XBGR1555
//     .ARGB4444
//     .RGBA4444
//     .ABGR4444
//     .BGRA4444
//     .ARGB1555
//     .RGBA5551
//     .ABGR1555
//     .BGRA5551
//     .RGB565
//     .BGR565
//     .XRGB8888
//     .RGBX8888
//     .XBGR8888
//     .BGRX8888
//     .ARGB8888
//     .RGBA8888
//     .XRGB2101010
//     .XBGR2101010
//     .ARGB2101010
//     .ABGR2101010
//     .RGB48
//     .BGR48
//     .RGBA64
//     .ARGB64
//     .BGRA64
//     .ABGR64
//     .RGB48_FLOAT
//     .BGR48_FLOAT
//     .RGBA64_FLOAT
//     .ARGB64_FLOAT
//     .BGRA64_FLOAT
//     .ABGR64_FLOAT
//     .RGB96_FLOAT
//     .BGR96_FLOAT
//     .RGBA128_FLOAT
//     .ARGB128_FLOAT
//     .BGRA128_FLOAT
//     .ABGR128_FLOAT
//     .YV12
//     .IYUV
//     .YUY2
//     .UYVY
//     .YVYU
//     .NV12
//     .NV21
//     .P010
//     .EXTERNAL_OES
//     .MJPG
//     .BGRA32
//     .ABGR32
//     .RGBX32
//     .XRGB32
//     .BGRX32
//     .XBGR32
// }


when ODIN_ENDIAN == .Little {
	Color_Component :: enum {
		A = 0,
		B,
		G,
		R,
	}
} else {
	Color_Component :: enum {
		R = 0,
		G,
		B,
		A,
	}
}

@(private)
get_pixel_ptr_u32 :: proc(surf: ^sdl3.Surface, x, y: int) -> ^u32 {
	pxl := #force_inline get_pixel_ptr_u8(surf, x, y)
	return transmute(^u32)pxl
}
@(private)
get_pixel_ptr_u8 :: proc(surf: ^sdl3.Surface, x, y: int) -> ^u8 {
	pxls := transmute([^]u8)surf.pixels
	pxl := &pxls[y * int(surf.pitch) + x * 4]
	return pxl
}

@(private)
set_pixel_u32 :: proc(surf: ^sdl3.Surface, x, y: int, color: u32) {
	(#force_inline get_pixel_ptr_u32(surf, x, y))^ = color
}

get_winding :: proc(v0, v1, v2: vec4) -> (pos_z: bool) {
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
normalize :: proc(v: vec4) -> vec4 {
	return vec4{0 = (v.x + 1) / 2, 1 = (1 - v.y) / 2, 2 = v.z, 3 = v.w}
}

to_raster :: proc(v: vec4) -> vec4 {
	floor :: math.floor
	return vec4{0 = floor(v.x * f32(_w)), 1 = floor(v.y * f32(_h)), 2 = v.z, 3 = v.w}
}
