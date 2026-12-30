package main

import r "src/renderer"

Basic_Shader_Data :: struct {
	model: r.mat4,
	view:  r.mat4,
	proj:  r.mat4,
	idx:   int,
}

basic_shader := r.Shader {
	vs = basic_vert,
	fs = basic_frag,
}

Basic_Vert_Idx :: enum {
	COLOR_IN  = 1,
	COLOR_OUT = 0,
}
colors := [?]r.vec3{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}
c_ptr := 0

basic_vert :: proc(d: rawptr, l: r.Layout, out: r.Layout) -> r.vec4 {
	d := transmute(^Basic_Shader_Data)d
	vert := d.proj * d.view * d.model * [4]f32{**l.v3[0], 1.0}
	out.v3[Basic_Vert_Idx.COLOR_OUT] = l.v3[Basic_Vert_Idx.COLOR_IN]
	return vert
}
basic_frag :: proc(d: rawptr, vin: ^r.vec4, in_: r.Layout) -> r.vec4 {
	d := transmute(^Basic_Shader_Data)d
	return compress_values(**in_.v3[Basic_Vert_Idx.COLOR_OUT], 1.0)
}
