package main
import "core:math"
import "core:fmt"
import r "src/renderer"

paint_radius: f32 = 0.1
paint_color: r.vec3 = {1, 0, 0}

paint_mesh := []r.Vert {
	// first
	{{-1, -1, 0}, {}, {}},
	{{+1, -1, 0}, {}, {}},
	{{+1, +1, 0}, {}, {}},
	// second
	{{-1, -1, 0}, {}, {}},
	{{+1, +1, 0}, {}, {}},
	{{-1, +1, 0}, {}, {}},
}

paint_vert :: proc(d: rawptr, vin: ^r.Vert) -> r.vec4 {
	vert := r.vec4{**vin.vert, 1.0}
	return vert
}
paint_frag :: proc(d: rawptr, vin: ^r.Clipped) -> r.vec4 {
	sq :: math.pow
	in_ := sq(vin.vert.x - mouse_pos.x, 2) + sq(vin.vert.y - mouse_pos.y, 2) <= sq(paint_radius, 2)
	if in_ && mouse_left_down {
		return compress_values(**paint_color, 1)
	}
	return r.vec4{0, 0, 0, 0}
}
