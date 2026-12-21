package renderer

f32color_to_u8color :: proc(cin: vec4) -> vec4u8 {
	cout := vec4u8 {
		0 = u8(f32(0xff) * cin.r),
		1 = u8(f32(0xff) * cin.g),
		2 = u8(f32(0xff) * cin.b),
		3 = u8(f32(0xff) * cin.a),
	}
	return cout
}

f32color_to_u32rgba :: proc(cin: vec4) -> u32 {
	cout: u32 =
		(u32(f32(0xff) * cin.r) << 24) |
		(u32(f32(0xff) * cin.g) << 16) |
		(u32(f32(0xff) * cin.b) << 8) |
		u32(f32(0xff) * cin.a)
	return cout
}
f32color_to_u32abgr :: proc(cin: vec4) -> u32 {
	cout: u32 =
		(u32(f32(0xff) * cin.r) << 0) |
		(u32(f32(0xff) * cin.g) << 8) |
		(u32(f32(0xff) * cin.b) << 16) |
		(u32(f32(0xff) * cin.a) << 24)
	return cout
}
