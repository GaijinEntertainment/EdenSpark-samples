// Net Ships: a 2D arena where every player drives a ship and pushes the others around. One window
// hosts and runs dedicated.das in its process, the others join it from the lobby. The stage and the
// menu are in ui.das.

require engine.core
require engine.networking
require ships_common
require ui


let {
    STICK_DEADZONE = 0.15
}


[net_command_handler]
def on_ship_bumped(cmd : ShipBumpedToClient) {
    return if (!cmd.node.isAlive)
    get_component(cmd.node) <| $(var view : ShipView?) {
        view.bumped()
    }
}


[export]
def on_initialize {
    set_physics_fps(PHYSICS_FPS)
    init_input()
    show_mouse_cursor(true)
    set_lobby_callbacks(@@on_lobby_created, @@on_connection_established, @@on_connection_lost, @@on_lobby_left, @@on_lobby_destroyed)
    set_lobby_max_connections(8)
    build_stage()
    start_single_player()
}

[export]
def on_resolution_changed(res : int2) {
    fit_camera(res)
}


def private start_single_player {
    spawn_arena()
    set_node_owner(spawn_ship(0), LOCAL_PLAYER)
    build_menu(MenuMode.Offline, @@start_single_player)
}

def private reset_to_empty_stage {
    clear_scene()
    build_stage()
}

def private back_to_menu {
    reset_to_empty_stage()
    build_menu(MenuMode.Idle, @@start_single_player)
}


def on_lobby_created(data : LobbyData) {
    print("[net_ships] lobby created hosting={data.shouldHost}")
    reset_to_empty_stage()
    build_menu(MenuMode.Online, @@start_single_player)
}
def on_connection_established(userName : string) {
    print("[net_ships] connected as {userName}, local name {get_local_user_name()}")
    build_menu(MenuMode.Online, @@start_single_player)
}
def on_connection_lost(cause : DisconnectCause) {
    print("[net_ships] connection lost cause={cause}")
    back_to_menu()
}
def on_lobby_left(kicked : bool) {
    back_to_menu()
}
def on_lobby_destroyed() {
    back_to_menu()
}


def private init_input {
    add_and_activate_action_set("ship", {
        "thrust" => Action(axisActions = AxisAction(
            keyboardAxis = [
                KeyboardBtnAxisInput(negativeIdx = KeyCode.S, positiveIdx = KeyCode.W),
                KeyboardBtnAxisInput(negativeIdx = KeyCode.Down, positiveIdx = KeyCode.Up)
            ],
            stickAxis = [GamepadAxisInput(idx = GamepadAxis.LThumbV, deadZone = STICK_DEADZONE)]
        )),
        "turn" => Action(axisActions = AxisAction(
            keyboardAxis = [
                KeyboardBtnAxisInput(negativeIdx = KeyCode.A, positiveIdx = KeyCode.D),
                KeyboardBtnAxisInput(negativeIdx = KeyCode.Left, positiveIdx = KeyCode.Right)
            ],
            stickAxis = [GamepadAxisInput(idx = GamepadAxis.LThumbH, deadZone = STICK_DEADZONE)]
        ))
    })
}
