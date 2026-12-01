require engine.core
require engine.free_camera

var cameraNode : NodeId

def add_model(name : string; position : float3) {
    generate_model("%file/generators/{name}.das", @(prefab : PrefabId) {
        if (prefab != PrefabId()) {
            instantiate_prefab(prefab, NodeData(name = name, position = position))
        }
    })
}

[cheat(hint="Move the camera to (x, y, z) and look at (tx, ty, tz)")]
def cam(x, y, z, tx, ty, tz : float) {
    let position = float3(x, y, z)
    toggle_free_camera(cameraNode, position, quat4(look_at(position, float3(tx, ty, tz), float3(0, 1, 0))))
}

[export]
def on_initialize() {
    // a sky to reflect: chrome and the other metals are black without one
    create_render_settings()
    cameraNode = create_free_camera(float3(0.0, 3.0, -9.0), quat4(PI * 0.08, 0, 0))
    create_node(NodeData(name = "sun", position = float3(0, 30, 0), rotation = quat4(PI * 0.2, 0.6, 0))).add_component(new DirectionalLight())
    add_model("sportbike", float3(-1.5, 0.0, -4.0))
    add_model("chopper", float3(1.5, 0.0, -4.0))
    add_model("rock", float3(4.5, 0.6, -4.0))
    add_model("cliff_door", float3(-6.0, 0.0, -2.0))
    add_model("speedway", float3(0.0, 0.0, 6.0))
    add_model("temple", float3(-30.0, 0.0, 70.0))
    add_model("temple_grand", float3(30.0, 0.0, 50.0))
}
