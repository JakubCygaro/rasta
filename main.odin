package main

import "core:fmt"

vec2 :: [2]f32
vec4 :: [4]f32
vec3 :: [3]f32
mat4 :: matrix[4, 4]f32
mat2 :: matrix[2, 2]f32

// this normalizes NDC, x, y into [0, 1], z unchanged
normalize :: proc(w, h: f32, v: vec3) -> vec3 {
	n := vec3{(v[0] + w / 2.0) / w, (v[1] + h / 2.0) / h, v[2]}
	return n
}

to_raster :: proc(w, h: f32, v: vec3) -> vec3 {

}

main :: proc() {
    w, h := 800., 600.
	triangle := [3]vec3{vec3{-0.5, -0.5, 0.0}, vec3{0.5, -0.5, 0.0}, vec3{0.0, 0.5, 0.0}}
    for v in triangle {
        fmt.println(normalize(f32(w), f32(h), v))
    }
	// Vladimir Liberal: Nothing is to be done
	// - figure out how to transform world space into camera space
    // - camera space into screen space (onto the frustrum)
    // - z divide happens when projecting onto the frustrum
    // - from screen space (the frustrum/near plane) into NDC
	// - figure out how to transform NDC (homogenous clip space) into raster space
	// - rasterize whatever comes into the raster space
	// - figure out fragment shading (depth buffer and shit)
}
