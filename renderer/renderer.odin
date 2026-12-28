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

MAX_TEXTURE_COUNT :: 8

Texture_Layout :: enum {
    GRAY = 1,
    GRAY_ALPHA = 2,
    RGB = 3,
    RGBA = 4,
}
Texture_Wrap :: enum {
    REPEAT,
    MIRRORED_REPEAT,
    CLAMP_TO_EDGE,
    CLAMP_TO_BORDER,
}

Texture2D :: struct {
    w, h: int,
    layout: Texture_Layout,
    s_wrap, t_wrap: Texture_Wrap,
    border: vec4,
    data: []u8,
}
Texture3D :: struct {
    front, back, left, right, top, bottom: Texture2D,
    r_wrap: Texture_Wrap,
}

Texture :: union {
    Texture2D,
    Texture3D,
}

TEXTURES: [MAX_TEXTURE_COUNT]^Texture

unbind_all_tex :: proc() {
    for _, i in TEXTURES {
        TEXTURES[i] = nil
    }
}

Camera :: struct {
	pos, pos_z_dir, right, up, front: vec3,
	pitch, yaw:                       f32,
}
Pixel_Format :: sdl3.PixelFormat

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


Vert :: struct {
	vert:  vec3,
	norm:  vec3,
	color: vec4,
}

vert :: proc(v: vec3 = {}, n: vec3 = {}, c: vec4 = {}) -> Vert {
	return Vert{vert = v, norm = n, color = c}
}

Face_Cull :: enum {
	FRONT,
	BACK,
	NONE,
}
Depth_Test :: enum {
	DO_DEPTH_TEST,
	NO_DEPTH_TEST,
}

Alpha_Blending :: enum {
    DISABLED,
    ENABLED,
}

Blend_Factor :: enum {
    ZERO,
    ONE,
    SRC_COLOR,
    ONE_MINUS_SRC_COLOR,
    DST_COLOR,
    ONE_MINUS_DST_COLOR,
    SRC_ALPHA,
    ONE_MINUS_SRC_ALPHA,
    DST_ALPHA,
    ONE_MINUS_DST_ALPHA,
    CONSTANT_COLOR,
    ONE_MINUS_CONSTANT_COLOR,
    CONSTANT_ALPHA,
    ONE_MINUS_CONSTANT_ALPHA,
}
Blend_Op :: enum {
    PLUS,
    MINUS,
    REVERSE_MINUS,
    MAX,
    MIN,
}

Shader :: struct {
	vs:   vert_proc,
	fs:   frag_proc,
	data: rawptr,
}

Layout :: struct #raw_union {
	f:  []f32,
	v2: []vec2,
	v3: []vec3,
	v4: []vec4,
}

vert_proc :: proc(data: rawptr, loc: Layout, out: Layout) -> vec4
frag_proc :: proc(data: rawptr, vin: ^vec4, in_: Layout) -> vec4

Buffers :: struct {
	surface: ^sdl3.Surface,
	depth:   []u16,
}

Element_Buffer :: []int
Mesh :: []f32
MAX_ATTRIB_COUNT :: 16
Vertex_Attributes :: [MAX_ATTRIB_COUNT]f32
Vertex_Attribute_Conf :: struct {
    // individual f32 digits per vertex
	vs_input_count: int,
    // how many f32 are passed to the fragment shader from the vertex shader
    // with interpolation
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
_ebuf: ^Element_Buffer
@(private)
_near, _far: f32
@(private)
_blend_src, _blend_dst: Blend_Factor
@(private)
_blend_op: Blend_Op = .PLUS

bind_mesh :: proc(m: Mesh, vac: ^Vertex_Attribute_Conf) {
	_mesh, _vac = m, vac
}
bind_shader :: proc(s: Shader) {
	_shader = s
}
bind_bufs :: proc(b: ^Buffers) {
	_bufs = b
}
set_viewport :: proc(w, h: int, n, f: f32) {
	_w, _h = w, h
	_near, _far = n, f
}
set_blend_func :: proc(src, dst: Blend_Factor) {
    _blend_src, _blend_dst = src, dst
}
set_blend_op :: proc(op: Blend_Op) {
    _blend_op = op
}

DO_FACE_CULLING: Face_Cull = .BACK
DEPTH_TEST: Depth_Test = .DO_DEPTH_TEST
BLEND: Alpha_Blending  = .DISABLED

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
@(private)
_elem_buf_ptr: int = 0

@(private)
next_mesh_idx :: proc(current: int) -> (next: int, ok: bool) {
	if _ebuf == nil {
		next = current + 3 * _vac.vs_input_count
		ok = next < len(_mesh)
	} else {
		_elem_buf_ptr += 1
		next = _ebuf[_elem_buf_ptr] * 3 * _vac.vs_input_count
		ok = _elem_buf_ptr < len(_ebuf)
	}
	return next, ok
}
draw_triangles :: proc() {
	_elem_buf_ptr = 0
	p := vec4{}
	color := vec4{}
	buf := make([]vec4, len(_mesh), context.temp_allocator)
	vs, fs, d := _shader.vs, _shader.fs, _shader.data
	defer free_all(context.temp_allocator)
	ok: bool = true
	i := 0
	mesh: for {
		(ok) or_break
		clipped: [12]Clipped
		i0 := i
		i1 := i + _vac.vs_input_count
		i2 := i + 2 * _vac.vs_input_count
		i, ok = #force_inline next_mesh_idx(i)
		clipped[0].vert = vs(
			d,
			Layout{f = _mesh[i0:i0 + _vac.vs_input_count]},
			Layout{f = clipped[0].attribs[:]},
		)
		clipped[1].vert = vs(
			d,
			Layout{f = _mesh[i1:i1 + _vac.vs_input_count]},
			Layout{f = clipped[1].attribs[:]},
		)
		clipped[2].vert = vs(
			d,
			Layout{f = _mesh[i2:i2 + _vac.vs_input_count]},
			Layout{f = clipped[2].attribs[:]},
		)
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
					color := fs(d, &cli.vert, Layout{f = cli.attribs[:]})

                    if BLEND == .ENABLED {
                        color = #force_inline blend(
                            color,
                            get_pixel_vec4(_bufs.surface, x, y))
                    }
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
blend :: proc(src, dst: vec4) -> vec4 {
    color: vec4
    f_src: f32
    #partial switch _blend_src {
    case .ZERO:
        f_src = 0
    case .ONE:
        f_src = 1
    case .SRC_ALPHA:
        f_src = src.a
    case .ONE_MINUS_SRC_ALPHA:
        f_src = 1 - src.a
    case .DST_ALPHA:
        f_src = dst.a
    case .ONE_MINUS_DST_ALPHA:
        f_src = 1 - dst.a
    case .CONSTANT_ALPHA:
    case .ONE_MINUS_CONSTANT_ALPHA:
    }
    f_dst: f32
    #partial switch _blend_dst {
    case .ZERO:
        f_dst = 0
    case .ONE:
        f_dst = 1
    case .SRC_ALPHA:
        f_dst = src.a
    case .ONE_MINUS_SRC_ALPHA:
        f_dst = 1 - src.a
    case .DST_ALPHA:
        f_dst = dst.a
    case .ONE_MINUS_DST_ALPHA:
        f_dst = 1 - dst.a
    case .CONSTANT_ALPHA:
    case .ONE_MINUS_CONSTANT_ALPHA:
    }
    #partial switch _blend_op {
    case .PLUS:
        color = src * f_src + dst * f_dst
    case .MINUS:
        color = src * f_src - dst * f_dst
    case .REVERSE_MINUS:
        color = dst * f_dst - src * f_src
    }

    return color
}
@(private)
interpolate_attribs :: proc(c1, c2, c3: ^Clipped, l1, l2, l3: f32) -> Clipped {
	cout: Clipped
	cout.vert.x = l1 * c1.vert.x + l2 * c2.vert.x + l3 * c3.vert.x
	for vai in 0 ..< _vac.attrib_count {
		cout.attribs[vai] = l1 * c1.attribs[vai] + l2 * c2.attribs[vai] + l3 * c3.attribs[vai]
	}
	return cout
}

get_pixel_u32 :: proc(surf: ^sdl3.Surface, x, y: int) -> u32 {
	return (#force_inline get_pixel_ptr_u32(surf, x, y))^
}
get_pixel_u8 :: proc(surf: ^sdl3.Surface, x, y: int) -> u8 {
    pxl := #force_inline get_pixel_ptr_u8(surf, x, y)
    return pxl[0]
}
@(private)
get_pixel_vec4 :: proc(surf: ^sdl3.Surface, x, y: int) -> vec4 {
	pxl := #force_inline get_pixel_ptr_u8(surf, x, y)
    when ODIN_ENDIAN == .Little {
        return vec4{
            f32(pxl[3]) / 255.0,
            f32(pxl[2]) / 255.0,
            f32(pxl[1]) / 255.0,
            f32(pxl[0]) / 255.0,
        }
    } else {
        return vec4{
            f32(pxl[0]) / 255.0,
            f32(pxl[1]) / 255.0,
            f32(pxl[2]) / 255.0,
            f32(pxl[3]) / 255.0,
        }
    }
}

@(private)
get_pixel_ptr_u32 :: proc(surf: ^sdl3.Surface, x, y: int) -> ^u32 {
	pxl := #force_inline get_pixel_ptr_u8(surf, x, y)
	return transmute(^u32)pxl
}
@(private)
get_pixel_ptr_u8 :: proc(surf: ^sdl3.Surface, x, y: int) -> [^]u8 {
	pxls := transmute([^]u8)surf.pixels
	pxl := pxls[y * int(surf.pitch) + x * 4:]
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
