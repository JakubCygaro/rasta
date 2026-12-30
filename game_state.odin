package main

import "src/renderer"

Game_State :: struct {
    delta_time: f32,
    camera_speed: f32,
    camera: renderer.Camera,
    near_plane, far_plane: f32,
}

GAME_STATE: Game_State
