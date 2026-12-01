require engine.core
require engine.networking
require ships_common


let private RECONNECT_GRACE_MSEC = 30000

var private {
    shipsSpawned : int = 0
    shipByUser : table<uint64; NodeId>
}

[net_event_handler(client_connected)]
def private spawn_ship_for(conn : ConnectionId; userId : uint64; name : string) {
    let node = spawn_ship(shipsSpawned)
    shipsSpawned++
    if (!empty(name)) {
        node.name = "{node.name} {name}"
    }
    set_node_owner(node, conn)
    shipByUser[userId] = node
    on_collision(node, @(_collision : Collision) {
        broadcast_net_command(ShipBumpedToClient(node = node))
    })
    print("[net_ships] connection {*conn} drives {node.name}")
}

[net_event_handler(client_reconnected)]
def private resume_ship_of(conn : ConnectionId; userId : uint64; name : string) {
    let node = shipByUser?[userId] ?? NodeId()
    return if (!node.isAlive)
    print("[net_ships] connection {*conn} drives {node.name} again")
}

[net_event_handler(client_expired)]
def private remove_ship_of(userId : uint64) {
    let found = shipByUser?[userId] ?? NodeId()
    shipByUser |> erase(userId)
    return if (!found.isAlive)
    remove_node(found)
}


[export]
def on_initialize {
    set_physics_fps(PHYSICS_FPS)
    set_replication_fps(PHYSICS_FPS)
    set_reconnect_grace_msec(RECONNECT_GRACE_MSEC)
    spawn_arena()
    print("[net_ships] arena built, waiting for the session")
}
