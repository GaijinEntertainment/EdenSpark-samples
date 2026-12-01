// Net Ships presentation on the client: the stage (camera, light, background, the arena frame and
// the hint) and the menu. The game flow that decides which menu shows is in main.das.

module ui

require engine.core
require engine.networking
require engine.ui.fast_ui
require ships_common


let private {
    CAMERA_MARGIN = 2.0
    FRAME_COLOR = float4(0.6, 0.65, 0.8, 1)
    BG_SIZE = 50.0
}

var private {
    camera : NodeId
    menu : NodeId
}


enum public MenuMode {
    Idle
    Offline
    Online
}


def public build_stage {
    camera = create_node(NodeData(name = "camera", position = float3(0, 0, -30)))
    add_component(camera, new Camera(orthographic = true, backgroundColor = float3(0.04, 0.05, 0.08)))
    fit_camera(get_resolution())
    let sun = create_node(NodeData(name = "sun", rotation = quat4(0.5, -0.4, 0.0)))
    add_component(sun, new DirectionalLight())
    create_render_settings()
    spawn_frame()
    let bg = create_node(NodeData(name = "background", rotation = quat4(-PI * 0.5, 0.0, 0.0), scale = float3(BG_SIZE, 1, BG_SIZE)))
    add_component(bg, new Mesh(meshId = PLANE_MESH_ID, materialId = request_material("bg.material")))
    create_debug_text("W/S thrust, A/D turn, or the left stick. Push the others around.", float2(20, -20), BOTTOM_LEFT_ANCHOR)
}

def public fit_camera(res : int2) {
    let arena = ARENA_HALF * 2.0 + float2(CAMERA_MARGIN)
    let wide = float(res.x) / float(res.y) >= arena.x / arena.y
    get_component(camera) <| $(var cam : Camera?) {
        cam.fovAxis = wide ? FovAxis.Vertical : FovAxis.Horizontal
        cam.orthographicSize = wide ? arena.y : arena.x
    }
}


// The Single player button calls start_single_player, which the game flow owns.
def public build_menu(mode : MenuMode; start_single_player : function<() : void>) {
    if (menu.isAlive) {
        remove_node(menu)
    }
    var buttons : array<NodeId>
    if (mode == MenuMode.Online) {
        buttons |> push(button("Leave", @() { leave_lobby_room(); }))
    } else {
        if (mode == MenuMode.Idle) {
            buttons |> push(button("Single player", @() { invoke(start_single_player); }))
        }
        buttons |> push(button("Multiplayer", @() { open_lobby_menu(); }))
    }
    menu = canvas(float2(1920, 1080))
    children(menu, [add_anchor(set_frame_pos(set_spacing(vbox(buttons), 8), float2(16, 16)), TOP_LEFT_ANCHOR)])
}


def private spawn_bar(pos, size : float3) {
    let node = create_node(NodeData(name = "frame", position = pos, scale = size))
    add_component(node, new Mesh(meshId = CUBE_MESH_ID, color = FRAME_COLOR))
}

def private spawn_frame {
    let h = ARENA_HALF
    let t = 0.15
    spawn_bar(float3(0, h.y + t * 0.5, 0), float3(h.x * 2.0 + t * 2.0, t, t))
    spawn_bar(float3(0, -h.y - t * 0.5, 0), float3(h.x * 2.0 + t * 2.0, t, t))
    spawn_bar(float3(h.x + t * 0.5, 0, 0), float3(t, h.y * 2.0, t))
    spawn_bar(float3(-h.x - t * 0.5, 0, 0), float3(t, h.y * 2.0, t))
}
