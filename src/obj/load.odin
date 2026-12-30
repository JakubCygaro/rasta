package obj

import img "vendor:stb/image"
import "core:c"
import "core:c/libc"
import "core:strconv"
import "core:strings"
import r "../renderer"
import "core:bufio"
import "core:io"
import "core:os"

Bad_Data_Error :: struct {
    ln: int,
    line: string,
}

Unsupported_Error :: struct {
    ln: int,
    line: string,
}

Load_Error_Kind :: enum {
    Could_Not_Open_Texture_File,
    STB_Image_Could_Not_Load_Texture,
}

Error :: union {
    os.Error,
    io.Error,
    Bad_Data_Error,
    Unsupported_Error,
    Load_Error_Kind,
}

Object :: struct {
    mesh: r.Mesh
}

free_object :: proc (o: Object) {
    delete(o.mesh)
}

load_obj_from_file :: proc(path: string) -> (obj: Object, err: Error) {
    f := os.open(path) or_return
    defer os.close(f)
    rd: bufio.Reader
    bufio.reader_init(&rd, os.to_stream(f))
    defer bufio.reader_destroy(&rd)
    vtx, nrm: [dynamic]r.vec3
    tex: [dynamic]r.vec2
    mesh: [dynamic]f32
    defer delete(vtx); defer delete(nrm); defer delete(tex); defer delete(mesh)
    l := 1
    for {
        line, err := bufio.reader_read_string(&rd, '\n')
        if err == .EOF {
            break
        } else if err != nil {
            return obj, err
        }
        line = line[:len(line)-1]
        defer delete(line)
        // line = strings.trim_right(line, "\r")
        (len(line) != 0) or_continue
        words := strings.split(line, " ")
        defer delete(words)
        if len(words) == 0 {
            continue
        }
        ty := words[0]
        data := words[1:]
        switch ty {
        case:
            return obj, Bad_Data_Error { l, strings.clone(line) }
        case "#":
            break
        case "s":
            break
        // vertex, 3-4 floats separated by whitespace
        case "v":
            if len(data) < 3 || len(data) > 4 {
                return obj, Bad_Data_Error { l, strings.clone(line) }
            }
            d := 0
            vert: r.vec3
            for v in data {
                if vf32, ok := strconv.parse_f32(v); !ok {
                    return obj, Bad_Data_Error { l, v }
                } else {
                    vert[d] = vf32
                    d += 1
                }
            }
            append(&vtx, vert)
        case "vt":
            if len(data) < 2 || len(data) > 3 {
                return obj, Bad_Data_Error { l, strings.clone(line) }
            }
            d := 0
            text: r.vec2
            for v in data {
                if vtf32, ok := strconv.parse_f32(v); !ok {
                    return obj, Bad_Data_Error { l, v }
                } else {
                    text[d] = vtf32
                    d += 1
                }
            }
            append(&tex, text)
        case "vn":
            if len(data) < 3 || len(data) > 4 {
                return obj, Bad_Data_Error { l, strings.clone(line) }
            }
            d := 0
            norm: r.vec3
            for v in data {
                if nf32, ok := strconv.parse_f32(v); !ok {
                    return obj, Bad_Data_Error { l, v }
                } else {
                    norm[d] = nf32
                    d += 1
                }
            }
            append(&nrm, norm)
        case "vp":
            return obj, Unsupported_Error { l, strings.clone(line) }
        // vert/tex/norm
        case "f":
            // indices into corresponding arrays,
            // 0 means empty value that should default to 0.0
            vert, text, norm: [3]int
            vrt := [][]int {
                vert[:], text[:], norm[:]
            }
            if len(data) != 3 {
                return obj, Unsupported_Error { l, strings.clone(line) }
            }
            vrt_idx := 0
            for vertex in data {
                components := strings.split(vertex, "/")
                defer delete(components)
                for cmp_idx := 0; cmp_idx < len(components); cmp_idx += 1 {
                    comp := components[cmp_idx]
                    if comp == "" {
                        continue
                    }
                    if as_idx, ok := strconv.parse_int(comp); !ok {
                        return obj, Bad_Data_Error { l, comp }
                    } else {
                        vrt[cmp_idx][vrt_idx] = as_idx
                    }
                }
                vrt_idx += 1
            }
            vrt = [][]int {
                vert[:], norm[:], text[:]
            }
            normalize_idx :: proc (i, len: int) -> (int, bool) {
                i := i
                switch  {
                    case i == 0: i = i;
                    case i > 0: i = i;
                    case i < 0: i = len + i
                }
                return i, i <= len && i >= 0;
            }
            for i := 0; i < 3; i += 1 {
                if v, ok := normalize_idx(vrt[0][i], len(vtx)); !ok {
                    return obj, Bad_Data_Error { l, strings.clone(line) }
                } else if v == 0 {
                    append(&mesh, 0, 0, 0)
                } else {
                    append_elems(&mesh, **vtx[(v-1)].xyz)
                }
                if vn, ok := normalize_idx(vrt[1][i], len(nrm)); !ok {
                    return obj, Bad_Data_Error { l, strings.clone(line) }
                } else if vn == 0 {
                    append(&mesh, 0, 0, 0)
                } else {
                    append_elems(&mesh, **nrm[(vn-1)].xyz)
                }
                if vt, ok := normalize_idx(vrt[2][i], len(tex)); !ok {
                    return obj, Bad_Data_Error { l, strings.clone(line) }
                } else if vt == 0 {
                    append(&mesh, 0, 0)
                } else {
                    append_elems(&mesh, **tex[(vt-1)].xy)
                }
            }
        }
        l += 1
    }
    obj.mesh = make(r.Mesh, len(mesh))
    copy(obj.mesh, mesh[:])
    return obj, nil
}

free_texture :: proc(t: r.Texture) {
    switch ty in t {
    case r.Texture2D:
        free_texture2d(t.(r.Texture2D))
    case r.Texture3D:
        t3d := t.(r.Texture3D)
        free_texture2d(t3d.back)
        free_texture2d(t3d.front)
        free_texture2d(t3d.bottom)
        free_texture2d(t3d.top)
        free_texture2d(t3d.left)
        free_texture2d(t3d.right)
    }
}

free_texture2d :: proc(t: r.Texture2D) {
    img.image_free(t.stb_data_ptr)
}

load_texture_2d_from_file :: proc(path: string) -> (tex: r.Texture2D, err: Error) {
    p := strings.clone_to_cstring(path)
    defer delete(p)
    f := libc.fopen(p, "r")
    if f == nil {
        return tex, .Could_Not_Open_Texture_File
    }
    defer libc.free(f)
    x, y, ch: c.int
    d := img.load_from_file(f, &x, &y, &ch, 4)
    if d == nil {
        return tex, .STB_Image_Could_Not_Load_Texture
    }
    tex_: r.Texture2D
    tex_.w = int(x)
    tex_.h = int(y)
    tex_.layout = r.Texture_Layout(ch)
    tex_.data = d[0:y * x * ch]
    tex_.s_wrap = .REPEAT
    tex_.t_wrap = .REPEAT
    tex = tex_
    tex.stb_data_ptr = d
    return tex, err
}
