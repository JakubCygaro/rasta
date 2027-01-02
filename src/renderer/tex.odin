package renderer

import "core:math"
@(private)
texture2d_wrap :: proc(wrap: Texture_Wrap, v: ^int, dim: int) -> bool {
    switch wrap {
    case .REPEAT:
        v^ = math.clamp(v^ % dim, 0, dim)
    case .MIRRORED_REPEAT:
        i := int(v^ / dim)
        v^ %= dim
        if i & 1 == 1 {
            v^ = (dim - v^)
        }
    case .CLAMP_TO_EDGE:
        if v^ < 0 {
            v^ = 0
        } else if v^ > dim {
            v^ = dim - 1
        }
    case .CLAMP_TO_BORDER:
        if v^ < 0 || v^ > dim {
            return false
        }
    }
    return true
}
texture2d :: proc(c: vec2, i: int) -> vec4 {
    assert(i >= 0 && i < MAX_TEXTURE_COUNT)
    t := state().textures[i]
    stride: int
    if t2d, ok := t.(Texture2D); !ok {
        panic("texture2d() called for non texture2D texture")
    } else {
        stride = int(t2d.layout)
        x, y := int(c.x * f32(t2d.w)), int(c.y * f32(t2d.h))
        if !(#force_inline texture2d_wrap(t2d.s_wrap, &x, t2d.w)) {
            return t2d.border
        }
        if !(#force_inline texture2d_wrap(t2d.t_wrap, &y, t2d.h)) {
            return t2d.border
        }
        idx := math.min(y * t2d.w * stride + x * stride, len(t2d.data) - stride)
        texel: vec4
        for i := 0; i < stride; i += 1 {
            texel[i] = f32(t2d.data[idx+i]) / 255.0
        }
        return texel
    }
    return {}
}
