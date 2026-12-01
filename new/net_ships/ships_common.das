require engine.core
require engine.networking


let public {
    ARENA_HALF = float2(20.0, 12.0)
    SHIP_RADIUS = 0.9
    THRUST_FORCE = 14.0
    TURN_SPEED = 3.5
    SHIP_MASS = 1.0
    SHIP_LINEAR_DAMPING = 0.8
    SHIP_ANGULAR_DAMPING = 6.0
    PHYSICS_FPS = 60.0
    CONTROLS_HOLD_SEC = 0.35 // a player whose controls stop coming coasts after this
}



let public {
    ASTEROID_COUNT = 7
    SHIP_COLORS = [float4(0.95, 0.35, 0.25, 1), float4(0.3, 0.7, 1.0, 1), float4(0.4, 0.9, 0.4, 1), float4(1.0, 0.85, 0.3, 1), float4(0.85, 0.45, 1.0, 1), float4(0.4, 0.95, 0.9, 1)]
}


let public {
    BLINK_TIME = 0.15
    OWN_NOSE_COLOR = float4(1, 1, 1, 1)
    OTHER_NOSE_COLOR = float4(0.1, 0.1, 0.12, 1)
    BUMP_COLOR = float4(1, 1, 1, 1)
}

// A client adds it to every ship, a mirror included (view = ShipView). The meshes hang on a visual
// child: the ship's own node is its body, and the engine fades a correction out on the visual only.
class ShipView : Component {
    private color : float4 = float4(1)
    private hull : NodeId
    private nose : NodeId
    private blink : float = 0.0
    private shownHull : float4

    def override on_initialize {
        get_component(nodeId) <| $(var ship : Ship?) {
            color = ship.color
        }
        let own = is_node_owner(nodeId)
        let visual = create_node(NodeData(name = "visual", parent = nodeId))
        set_prediction_visual(nodeId, visual)
        hull = create_node(NodeData(name = "hull", parent = visual, scale = float3(1.2, 1.8, 0.4)))
        add_component(hull, new Mesh(meshId = CUBE_MESH_ID))
        nose = create_node(NodeData(name = "nose", parent = visual, position = float3(0, 0.9, 0), scale = float3(0.5, 0.6, 0.5)))
        add_component(nose, new Mesh(meshId = CUBE_MESH_ID, color = own ? OWN_NOSE_COLOR : OTHER_NOSE_COLOR))
        on_collision(nodeId, @(_collision : Collision) {
            get_component(nodeId) <| $(var view : ShipView?) {
                view.bumped()
            }
        })
    }

    def override on_update {
        blink = max(blink - get_delta_time(), 0.0)
        paint(hull, blink > 0.0 ? BUMP_COLOR : color, shownHull)
    }

    def bumped {
        blink = BLINK_TIME
    }

    def private paint(part : NodeId; wanted : float4; var shown : float4&) {
        return if (wanted == shown)
        shown = wanted
        get_component(part) <| $(var mesh : Mesh?) {
            mesh.color = wanted
        }
    }
}


// An asteroid's sphere hangs on a visual child, like the ship's (view = RockView).
class RockView : Component {
    def override on_initialize {
        let visual = create_node(NodeData(name = "visual", parent = nodeId))
        set_prediction_visual(nodeId, visual)
        get_component(nodeId) $(var rock : Asteroid?) {
            add_component(visual, new Mesh(meshId = SPHERE_MESH_ID, color = rock.color))
        }
    }
}


[controls]
struct ShipInput {
    thrust : float // -1 .. 1 along the nose
    turn : float // -1 .. 1, positive clockwise
}

// The server moves it by its owner's controls; the owner predicts it with the same on_step.
[predicted(controls = ShipInput, sync = (RigidBody, Collider), view = ShipView)]
class Ship : Component {
    color : float4 = float4(1)

    def on_collect(var input : ShipInput) {
        input.thrust = get_action_axis("thrust")
        input.turn = get_action_axis("turn")
    }

    def on_step(input : ShipInput; dt : float) {
        let held = get_controls_age(nodeId) > CONTROLS_HOLD_SEC ? ShipInput() : input
        get_component(nodeId) $(var body : RigidBody?) {
            drive_ship(body, nodeId, held)
        }
    }
}

// Physics alone moves it: every client simulates its mirror and the server corrects it.
[predicted(sync = (RigidBody, Collider), view = RockView)]
class Asteroid : Component {
    color : float4 = float4(1)
}

[replicated(sync = Collider)]
class Wall : Component {}

def spawn_wall(pos, size : float3) {
    let node = create_node(NodeData(name = "wall", position = pos, scale = size))
    add_component(node, new Wall())
    add_component(node, new Collider(shape = box_shape(), restitution = 0.9))
}

def spawn_walls {
    let h = ARENA_HALF
    let t = 1.0
    spawn_wall(float3(0, h.y + t * 0.5, 0), float3(h.x * 2.0 + t * 2.0, t, 4.0))
    spawn_wall(float3(0, -h.y - t * 0.5, 0), float3(h.x * 2.0 + t * 2.0, t, 4.0))
    spawn_wall(float3(h.x + t * 0.5, 0, 0), float3(t, h.y * 2.0, 4.0))
    spawn_wall(float3(-h.x - t * 0.5, 0, 0), float3(t, h.y * 2.0, 4.0))
}

def add_asteroid_body(node : NodeId) {
    let radius = node.localScale.x * 0.5
    add_component(node, new Collider(shape = sphere_shape(), restitution = 1.0, friction = 0.0))
    add_component(node, new RigidBody(mass = radius * radius * 4.0, useGravity = false, allowedDofs = AllowedDofs.AllowedDofs2D,
        linearDamping = 0.0, angularDamping = 0.0))
}

def spawn_asteroids {
    for (i in range(ASTEROID_COUNT)) {
        let radius = 0.9 + random_float() * 0.5
        let pos = float3((random_float() - 0.5) * ARENA_HALF.x * 1.6, (random_float() - 0.5) * ARENA_HALF.y * 1.6, 0.0)
        let node = create_node(NodeData(name = "asteroid_{i}", position = pos, scale = float3(radius * 2.0)))
        let color = float4(0.5 + random_float() * 0.2, 0.45, 0.4, 1.0)
        add_component(node, new Asteroid(color = color)) // drawn by the client's RockView
        add_asteroid_body(node)
        let angle = random_float() * 2.0 * PI
        get_component(node) <| $(var body : RigidBody?) {
            body.velocity = float3(cos(angle), sin(angle), 0.0) * (1.5 + random_float() * 2.0)
        }
    }
}


def add_ship_body(node : NodeId) {
    add_component(node, new Collider(shape = sphere_shape(radius = SHIP_RADIUS), restitution = 0.6, friction = 0.1))
    add_component(node, new RigidBody(mass = SHIP_MASS, useGravity = false, allowedDofs = AllowedDofs.AllowedDofs2D,
        linearDamping = SHIP_LINEAR_DAMPING, angularDamping = SHIP_ANGULAR_DAMPING))
}


def spawn_arena {
    spawn_walls()
    spawn_asteroids()
}


def spawn_ship(index : int) : NodeId {
    let angle = float(index) * 2.4
    let node = create_node(NodeData(name = "ship_{index}", position = float3(cos(angle) * 6.0, sin(angle) * 6.0, 0.0),
        rotation = quat4(0.0, 0.0, angle + PI * 0.5)))
    add_component(node, new Ship(color = SHIP_COLORS[index % length(SHIP_COLORS)]))
    add_ship_body(node)
    return node
}

def drive_ship(var body : RigidBody?; node : NodeId; input : ShipInput) {
    apply_force(body, node.localRotation * float3(0, 1, 0) * (THRUST_FORCE * clamp(input.thrust, -1.0, 1.0)))
    body.angularVelocity = float3(0, 0, -TURN_SPEED * clamp(input.turn, -1.0, 1.0))
}


[net_command(reliability=UNRELIABLE, channel=Events)]
struct ShipBumpedToClient {
    node : NodeId
}
