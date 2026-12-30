package main

import "core:math"
import "core:math/linalg"
import "core:fmt"
import r "src/renderer"


light_source_shader := r.Shader {
	vs = light_source_vert,
	fs = light_source_frag,
}

Light_Source_Idx :: enum {
	VERT_IN = 0,
    TEX2_IN = 3,
    TEX2_OUT = 0,
}

Light_Source_Data :: struct {
	model, view, proj: r.mat4,
	color:             r.vec3,
}

light_source_vert :: proc(d: rawptr, l: r.Layout, out: r.Layout) -> r.vec4 {
	d := transmute(^Light_Source_Data)d
    tex := l.v2[Light_Source_Idx.TEX2_IN]
    out.v2[Light_Source_Idx.TEX2_OUT] = tex
	return d.proj * d.view * d.model * r.vec4{**l.v3[Light_Source_Idx.VERT_IN], 1.0}
}
light_source_frag :: proc(d: rawptr, vin: ^r.vec4, in_: r.Layout) -> r.vec4 {
	d := transmute(^Light_Source_Data)d
    tex := in_.v2[Light_Source_Idx.TEX2_OUT]
    color := r.texture2d(tex, 0)
	// return r.vec4{**d.color, 1.0}
	return r.vec4{**color.rgb, 1.0}
}

Light_Source :: struct {
	pos, color: r.vec3,
}

Light_Object_Data :: struct {
	model, view, proj, invt: r.mat4,
	lights:                  ^[]Light_Source,
    color: r.vec3,
    ambient: r.vec3,
    ambient_strength: f32,
    directional: r.vec3,
    dir_strength: f32,
    diffuse_strength: f32,
    specular_strength: f32,
    atten_c, atten_l, atten_q: f32,
    view_pos : r.vec3,
}

light_object_shader := r.Shader {
	vs = light_object_vert,
	fs = light_object_frag,
}
Light_Object_Idx :: enum {
	VERT_IN   = 0,
	COLOR_OUT = 0,
	NORMAL_IN = 1,
}

light_object_vert :: proc(d: rawptr, l: r.Layout, out: r.Layout) -> r.vec4 {
	d := transmute(^Light_Object_Data)d
	norm := d.invt * r.vec4{**l.v3[Light_Object_Idx.NORMAL_IN], 1.0}
    norm = linalg.normalize(norm)
    world := d.model * r.vec4{**l.v3[Light_Object_Idx.VERT_IN], 1.0}
	//TODO: calculate the color
    color: r.vec3
    ambient := d.ambient * d.ambient_strength;
    diffuse, specular: r.vec3
	for i := 0; i < len(d.lights); i += 1 {
        light := &d.lights[i]
        distance := linalg.distance(light.pos, world.xyz)
        att := 1.0 /
            (d.atten_c + d.atten_l * distance + d.atten_q * distance * distance)

        dir_to_light := linalg.normalize(light.pos - world.xyz)
        norm_light_dot := linalg.dot(norm.xyz, dir_to_light)
        diff := math.max(norm_light_dot, 0) *
            d.diffuse_strength
        diffuse += diff * light.color * att

        world_to_camera := linalg.normalize(d.view_pos - world.xyz)
        reflection := linalg.normalize(2 * norm_light_dot * (norm.xyz - dir_to_light))
        reflection = linalg.reflect(-dir_to_light, norm.xyz)
        spec := math.pow(
            math.max(
                linalg.dot(world_to_camera, reflection),
                0.0),
            32.0)
        specular += d.specular_strength * spec * light.color * att
	}
    color = (ambient + diffuse + specular) * d.color
    out.v3[Light_Object_Idx.COLOR_OUT] = color
	return d.proj * d.view * world
}
light_object_frag :: proc(d: rawptr, vin: ^r.vec4, in_: r.Layout) -> r.vec4 {
	d := transmute(^Light_Object_Data)d
	return r.vec4{**in_.v3[Light_Object_Idx.COLOR_OUT], 1.0}
}
