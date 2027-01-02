package main

import "core:c/libc"
import "src/obj"
// import "obj"
import img "vendor:stb/image"
import "core:c"
import "core:fmt"
import "core:math"
import "core:math/linalg"
import "core:os"
import r "src/renderer"
import "vendor:sdl3"

running := true
screen_width := 1000
screen_height := 800
fov: f32 = 45
sdl_win: ^sdl3.Window
win_surface: ^sdl3.Surface
mouse_pos: r.vec2
mouse_left_down: bool

bufs := r.Buffers{}
shd := Basic_Shader_Data{}

init_buffers :: proc() {
	bufs.surface = sdl3.CreateSurface(c.int(screen_width), c.int(screen_height), .RGBA32)
	win_surface = sdl3.GetWindowSurface(sdl_win)
	bufs.depth = make([]u16, screen_width * screen_height)
}

camera_rotate :: proc(yaw, pitch: f32, camera: ^r.Camera) {
	@(static) first_move := true
	if first_move {
		first_move = false
		return
	}
	camera.yaw += math.to_radians(yaw)
	camera.pitch -= math.to_radians(pitch)
	if camera.pitch < math.to_radians(f32(-89)) {
		camera.pitch = math.to_radians(f32(-89))
	}
	if camera.pitch > math.to_radians(f32(89.0)) {
		camera.pitch = math.to_radians(f32(89))
	}
	camera.front.x = math.cos(camera.yaw) * math.cos(camera.pitch)
	camera.front.z = math.sin(camera.yaw) * math.cos(camera.pitch)
	camera.front.y = math.sin(camera.pitch)
	camera.pos_z_dir = -linalg.normalize(camera.front)
}

process_events :: proc() {
    ev: sdl3.Event
    for sdl3.PollEvent(&ev) {
        #partial switch ev.type {
        case .QUIT:
            running = false
        case .WINDOW_RESIZED:
            screen_width = int(ev.display.data1)
            screen_height = int(ev.display.data2)
            r.set_viewport(screen_width,
                screen_height,
                GAME_STATE.near_plane,
                GAME_STATE.far_plane)
            delete(bufs.depth)
            sdl3.DestroySurface(bufs.surface)
            init_buffers()
            shd.proj = r.get_perspective_matrix(
                fov,
                f32(screen_height) / f32(screen_width),
                GAME_STATE.near_plane,
                GAME_STATE.far_plane,
            )
        case .KEY_DOWN:
            if ev.key.key == sdl3.K_W {
                GAME_STATE.camera.pos += GAME_STATE.camera.front *
                    GAME_STATE.camera_speed
            }
            if ev.key.key == sdl3.K_S {
                GAME_STATE.camera.pos -= GAME_STATE.camera.front *
                    GAME_STATE.camera_speed
            }
            if ev.key.key == sdl3.K_D {
                GAME_STATE.camera.pos += GAME_STATE.camera.right *
                    GAME_STATE.camera_speed
            }
            if ev.key.key == sdl3.K_A {
                GAME_STATE.camera.pos -= GAME_STATE.camera.right *
                    GAME_STATE.camera_speed
            }
            if ev.key.key == sdl3.K_SPACE {
                GAME_STATE.camera.pos += GAME_STATE.camera.up *
                    GAME_STATE.camera_speed
            }
            if ev.key.key == sdl3.K_C {
                GAME_STATE.camera.pos -= GAME_STATE.camera.up *
                    GAME_STATE.camera_speed
            }
            if ev.key.key == sdl3.K_ESCAPE {
                running = false
            }
            // debug shit
            if ev.key.key == sdl3.K_P {
                fmt.println(GAME_STATE.camera)
            }
        case .MOUSE_MOTION:
            camera_rotate(ev.motion.xrel, ev.motion.yrel, &GAME_STATE.camera)
            r.compute_camera(&GAME_STATE.camera)
        case .MOUSE_BUTTON_DOWN:
            mouse_left_down = ev.button.button == sdl3.BUTTON_LEFT
        case .MOUSE_BUTTON_UP:
            mouse_left_down = !(ev.button.button == sdl3.BUTTON_LEFT)
        }
    }
}

update :: proc() {
    process_events()
    mouse: {
        mb := sdl3.GetMouseState(&mouse_pos.x, &mouse_pos.y)
        mouse_pos.x = (mouse_pos.x / f32(screen_width) * 2) - 1
        mouse_pos.y = ((f32(screen_height) - mouse_pos.y) /
            f32(screen_height) * 2) - 1
    }
    r.compute_camera(&GAME_STATE.camera)
    rot += 0.01
}
light_sources := []Light_Source{{pos = {0, 0, 0}, color = {1, 1, 1}}}
light_source_data := Light_Source_Data{}
light_objects := []Light_Source{
    {pos = {3, 0, 3}, color = { 0.1, 0.75, 0.1 }},
    {pos = {0, 4, -2}, color = { 0.2, 0.3, 0.9 }},
    {pos = {-1, -2, -3}, color = { 0.4, 0.1, 0.6 }},
}
light_object_data := Light_Object_Data{
    lights = &light_sources,
    ambient = {1, 1, 1},
    ambient_strength = 0.10,
    directional = { 0, -1, 0 },
    dir_strength = 0.50,
    diffuse_strength = 0.79,
    specular_strength = 0.90,
    atten_c = 1.0,
    atten_l = 0.07,
    atten_q = 0.017,
}
texture: r.Texture
pumpkin: obj.Object
pumpkin_texture: r.Texture
shroom: obj.Object
rot: f32 = 0.0
draw :: proc() {
    r.set_face_cull(.BACK)
    rotm := r.get_rotation_matrix({1.0, 0.0, 0.0}, rot)
    // shd.model = rotm * linalg.identity(r.mat4)

    r.clear_color(0, 0, 0)
    r.clear_depth()
    r.bind_mesh(cube_v3n3t2, &cube_v3n3t2_vac)
    r.bind_shader(light_source_shader)
    light_source_data.view = r.get_look_at_matrix(&GAME_STATE.camera)
    light_source_data.proj = r.get_perspective_matrix(
        fov,
        f32(screen_height) / f32(screen_width),
        GAME_STATE.near_plane,
        GAME_STATE.far_plane,
    )
    r.textures()[0] = &texture
    for ls, i in light_sources {
        m :=
            r.get_translation_matrix(ls.pos) *
            (i == 0 ? rotm : linalg.identity(r.mat4)) *
            r.get_scale_matrix({.5, .5, .5}) *
            linalg.identity(r.mat4)
        light_source_data.model = m;
        light_source_data.color = ls.color
        r.draw_triangles()
    }
    r.push_state()
        r.set_face_cull(.FRONT)
        // r.set_poly_mode(.LINE)
        // r.set_wireframe_margin(4.0)
        r.bind_mesh(pumpkin.mesh, &cube_v3n3t2_vac)
        // light_object_data.color = { 1, 0, 0 }
        r.textures()[0] = &pumpkin_texture
        light_source_data.model = r.get_translation_matrix({ 0, -3, 0 }) *
            // r.get_rotation_matrix({ 1, 0, 0 }, 90) *
            // r.get_scale_matrix({ 0.7, 0.7, 0.7 }) *
            linalg.identity(r.mat4)
        // light_source_data.invt =
        //     linalg.transpose(linalg.inverse(light_source_data.model))
        r.draw_triangles()
    r.pop_state()
    r.bind_shader(light_object_shader)
    light_object_data.view = light_source_data.view
    light_object_data.proj = light_source_data.proj
    light_object_data.view_pos = GAME_STATE.camera.pos
    for lo in light_objects {
        light_object_data.model = r.get_translation_matrix(lo.pos) *
            linalg.identity(r.mat4)
        light_object_data.invt =
            linalg.transpose(linalg.inverse(light_object_data.model))
        light_object_data.color = lo.color
        r.draw_triangles()
    }

    // r.draw_triangles()
    sdl3.BlitSurface(bufs.surface, nil, win_surface, nil)
    sdl3.UpdateWindowSurface(sdl_win)
    // time.sleep(time.Millisecond * 5)
    sdl3.FillSurfaceRect(win_surface, nil, 0x00000000)
}

main :: proc() {
	defer delete(bufs.depth)

	if !sdl3.Init({.VIDEO}) {
		fmt.printfln("Init fail: %s", sdl3.GetError())
		os.exit(1)
	}
	defer sdl3.Quit()
	if sdl_win = sdl3.CreateWindow(
		"rasta",
		c.int(screen_width),
		c.int(screen_height),
		{.RESIZABLE},
	); sdl_win == nil {
		fmt.printfln("%s", sdl3.GetError())
		os.exit(1)
	}
	init_buffers()
	defer sdl3.DestroySurface(bufs.surface)
	defer sdl3.DestroySurface(win_surface)
	defer sdl3.DestroyWindow(sdl_win)
	sdl3.SetWindowPosition(sdl_win, sdl3.WINDOWPOS_CENTERED, sdl3.WINDOWPOS_CENTERED)
	sdl3.SetWindowMouseGrab(sdl_win, true)
	_ = sdl3.SetWindowRelativeMouseMode(sdl_win, true)

    f := libc.fopen("assets/jakup.png", "r")
    defer libc.free(f)
    x, y, ch: c.int
    d := img.load_from_file(f, &x, &y, &ch, 4)
    defer img.image_free(d)
    tex: r.Texture2D
    tex.w = int(x)
    tex.h = int(y)
    tex.layout = r.Texture_Layout(ch)
    tex.data = d[0:y * x * ch]
    tex.s_wrap = .REPEAT
    tex.t_wrap = .REPEAT
    texture = tex

    err: obj.Error
    if pumpkin, err = obj.load_obj_from_file("assets/Pumkin3.obj"); err != nil {
        fmt.println(err)
        err = nil
    }
    if pumpkin_texture, err = obj.load_texture_2d_from_file("assets/Pumpkin_Color.png");
        err != nil {
        fmt.println(err)
        err = nil
    }
    if shroom, err = obj.load_obj_from_file("assets/Gzib.obj"); err != nil {
        fmt.println(err)
        err = nil
    }
    // fmt.println(pumpkin.mesh)
    defer obj.free_object(pumpkin)
    defer obj.free_texture(pumpkin_texture)

	GAME_STATE.camera.pos = {0, 0, 4}
	GAME_STATE.camera.pitch = 0
	GAME_STATE.camera.front = {0, 0, -1}
    GAME_STATE.camera_speed = 0.10
    GAME_STATE.near_plane = 0.1
    GAME_STATE.far_plane = 100.0

	r.bind_bufs(&bufs)
	r.set_viewport(screen_width,
        screen_height,
        GAME_STATE.near_plane,
        GAME_STATE.far_plane)
	vac := r.Vertex_Attribute_Conf {
		vs_input_count = 3 + 3, // vert + color
		attrib_count   = 3, // only color
	}
    light_source_shader.data = &light_source_data
    light_object_shader.data = &light_object_data
    // r.BLEND = .ENABLED
    // r.set_blend_func(.SRC_ALPHA, .ONE_MINUS_SRC_ALPHA)
    now, last: u64 = 0, 0
    now = u64(sdl3.GetPerformanceCounter())
	loop: for ;running;{
        last = now
        now = u64(sdl3.GetPerformanceCounter())
        GAME_STATE.delta_time =
            f32(f32(now - last) * 1000 / f32(sdl3.GetPerformanceFrequency()))
        update()
        draw()
	}
}
