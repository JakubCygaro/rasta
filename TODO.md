- alpha blending
- lighting
- parametric vertex attributes?
Vertex_Buffer :: struct {
    attribs: [8]int, // <- limit this to 4
    attribs_len: int,
}
vao := Vertex_Buffer {
    // vert, norm, col, tex
    attribs = { 3, 3, 3, 2 },
    attribs_len = 4,
}

[...]
interpolate_attribute(attrib: []f32) {
    for
    }

