package renderer
import "core:math"
import "core:math/linalg"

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
get_look_at_matrix :: proc(c: ^Camera) -> mat4 {
	look_at :=
		mat4{**c.right, 0, **c.up, 0, **c.pos_z_dir, 0, 0, 0, 0, 1} *
		mat4{1, 0, 0, -c.pos.x, 0, 1, 0, -c.pos.y, 0, 0, 1, -c.pos.z, 0, 0, 0, 1}
	return look_at
}

compute_camera :: proc(cam: ^Camera) {
	cam^.pos_z_dir = linalg.normalize(-cam.front)
	up: vec3 = {0, 1, 0}
	cam^.right = linalg.normalize(linalg.cross(up, cam.pos_z_dir))
	cam^.up = linalg.normalize(linalg.cross(cam.pos_z_dir, cam.right))
}
get_perspective_matrix :: proc(fov, aspect, near, far: f32) -> mat4 {
	e := focal_length(fov)
	r := near / e
	l := -r
	t := aspect * near / e
	b := -t
	p := mat4 {
		2 * near / (r - l), 0, (r + l) / (r - l), 0,
		0, 2 * near / (t - b), (t + b) / (t - b), 0,
		0, 0, -((far + near) / (far - near)), -((2 * near * far) / (far - near)),
		0, 0, -1, 0,
	}
	return p
}

get_scale_matrix :: proc(s: vec3) -> mat4 {
	return mat4 {
        s.x, 0, 0, 0,
        0, s.y, 0, 0,
        0, 0, s.z, 0,
        0, 0, 0,   1,
    }
}

