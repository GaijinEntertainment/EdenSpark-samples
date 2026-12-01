require engine.core
require engine.free_camera

var renderSettings : NodeId
var sun : NodeId
var movingPointLight : NodeId
var orbitingCube : NodeId
var bouncingSphere : NodeId
var spinningCube : NodeId

let sunDirection = float3(PI / 14., PI * 0.75, 0.)
let STATUS_TEXT = "Lights Sample\nLeft: spot light, shadows from all objects\nCenter: point lights, moving with shadows, static with static-only shadows, no shadows\nRight: static spot light, shadows only from static objects\nPress Space (or A on gamepad) to toggle the low evening sun"

def add_mesh(mesh : MeshId; position : float3; scale : float3; color : float4; is_static : bool;
             visibility : MeshVisibility = MeshVisibility.FullVisibility) : NodeId {
    let node = create_node(NodeData(position = position, scale = scale))
    add_component(node, new Mesh(meshId = mesh, color = color, isStatic = is_static, visibility = visibility))
    return node
}

def add_spot_light(name : string; position : float3; angles_deg : float3; color : float3; intensity : float;
                   cast_shadows : bool; only_static_shadows : bool; is_static : bool) {
    let node = create_node(NodeData(name = name, position = position, rotation = quat4(deg_to_rad(angles_deg))))
    add_component(node, new SpotLight(
        color = color,
        intensity = intensity,
        radius = 40.,
        angle = PI / 4.,
        attenuation = 0.7,
        castShadows = cast_shadows,
        castShadowsOnlyForStatic = only_static_shadows,
        isStatic = is_static
    ))
}

def add_point_light(name : string; position : float3; color : float3; intensity : float; radius : float;
                    cast_shadows : bool; only_static_shadows : bool; is_static : bool) : NodeId {
    let node = create_node(NodeData(name = name, position = position))
    add_component(node, new PointLight(
        color = color,
        intensity = intensity,
        radius = radius,
        castShadows = cast_shadows,
        castShadowsOnlyForStatic = only_static_shadows,
        isStatic = is_static
    ))
    return node
}

def create_floor() {
    let backdrop = create_extruder_mesh(ExtruderInit(
        polygonPoints <- [
            float2(0., 1.),
            float2(0., 0.2),
            float2(0.01, 0.1),
            float2(0.04, 0.04),
            float2(0.1, 0.01),
            float2(0.2, 0.),
            float2(1., 0.),
            float2(1., -0.1),
            float2(-0.1, -0.1),
            float2(-0.1, 1.)
        ],
        points <- [
            float3(-1., 0., 0.),
            float3(1., 0., 0.)
        ],
        smoothNormals = true
    ))
    add_mesh(backdrop, float3(0., 0., -55.), float3(80.), float4(1), true)
}

def zone_orbit_position(side : float; t : float) : float3 {
    return float3(11. * side + 2.5 * sin(t), 1.5, -3. + 2.5 * cos(t))
}

def create_shadow_zone(side : float; cube : MeshId; sphere : MeshId; sphere_color : float4; moving_cube_color : float4) : NodeId {
    add_mesh(sphere, float3(14. * side, 2., -8.), float3(2.), sphere_color, true)
    add_mesh(cube, float3(18. * side, 3., -12.), float3(2., 6., 2.), float4(0.8, 0.8, 0.8, 1.), true)
    return add_mesh(cube, zone_orbit_position(side, 0.), float3(1.5), moving_cube_color, false)
}

def create_center_zone(cube : MeshId; sphere : MeshId) {
    let vase = create_solid_of_revolution_mesh(RevolutionInit(
        points <- [
            float2(0.5, 0.),
            float2(1., 0.1),
            float2(1.1, 0.5),
            float2(1, 1),
            float2(0.4, 1.5),
            float2(0.4, 2.5),
            float2(0.5, 2.6),
            float2(0.5, 2.63),
            float2(0.49, 2.66)
        ]
    ))

    add_mesh(cube, float3(0., 5., -6.), float3(2., 10., 2.), float4(1), true)
    add_mesh(vase, float3(0., 10., -6.), float3(1.), color32_to_float4(0xff3B80E7), true)
    bouncingSphere = add_mesh(sphere, float3(-4., 1.5, -2.), float3(1.5), color32_to_float4(0xff59E7A8), false)
    add_mesh(cube, float3(4., 1.5, -2.), float3(1.5, 3., 1.5), color32_to_float4(0xffB459E7), true,
        MeshVisibility.VisibleInAnyCamera | MeshVisibility.CastShadowsFromSun)
    add_mesh(sphere, float3(0., 1., 2.), float3(1.), color32_to_float4(0xffE79A59), true,
        MeshVisibility.VisibleInAnyCamera)
}

def create_objects() {
    let cube = create_cube_mesh(CubeInit(width = 1., height = 1., depth = 1.))
    let sphere = create_sphere_mesh(SphereInit(radius = 1.))
    orbitingCube = create_shadow_zone(1., cube, sphere, color32_to_float4(0xffE75959), color32_to_float4(0xffE7C659))
    create_center_zone(cube, sphere)
    spinningCube = create_shadow_zone(-1., cube, sphere, color32_to_float4(0xff6459E7), color32_to_float4(0xff59D2E7))
}

def create_lights() {
    sun = create_node(NodeData(name = "sun", rotation = quat4(sunDirection)))
    add_component(sun, new DirectionalLight(color = float3(1., 0.5, 0.3), intensity = 0.3))

    add_spot_light("all shadows spot", float3(8., 14., 4.), float3(55., 145., 0.), float3(1., 0.9, 0.8), 600.,
        cast_shadows = true, only_static_shadows = false, is_static = false)
    add_spot_light("static shadows spot", float3(-8., 14., 4.), float3(55., 215., 0.), float3(0.8, 0.9, 1.), 600.,
        cast_shadows = true, only_static_shadows = true, is_static = true)
    add_spot_light("no shadows spot", float3(0., 18., -20.), float3(70., 0., 0.), float3(1., 0.6, 0.3), 300.,
        cast_shadows = false, only_static_shadows = false, is_static = false)

    movingPointLight = add_point_light("moving point light", float3(0., 6., 0.), float3(1.), 120., 15.,
        cast_shadows = true, only_static_shadows = false, is_static = false)
    add_point_light("static point light", float3(6., 4., 4.), float3(1., 0.4, 0.4), 60., 12.,
        cast_shadows = true, only_static_shadows = true, is_static = true)
    add_point_light("no shadows point light", float3(-6., 4., 4.), float3(0.4, 1., 0.4), 60., 12.,
        cast_shadows = false, only_static_shadows = false, is_static = false)
}

def create_settings() {
    renderSettings = create_render_settings()

    get_component(renderSettings) $(var shadow : ShadowSettings?) {
        shadow.numCascades = 2
        shadow.cascadeWidth = 2048
        shadow.powWeight = 0.5
        shadow.maxDist = 150.
    }

    get_component(renderSettings) $(var tonemap : Tonemap?) {
        tonemap.active = true
    }

    get_component(renderSettings) $(var ssao : SSAOSettings?) {
        ssao.worldRadius = 4.0
    }

    get_component(renderSettings) $(var ambient : AmbientSettings?) {
        ambient.ambientColor = float3(0.35, 0.4, 0.6)
        ambient.ambientStrength = 0.1
        ambient.ambientSource = AmbientSource.ConstColor
    }
}

def init_input() {
    add_and_activate_action_set("basic", {
        "toggleSun" => Action(
            buttonActions = ButtonAction(
                keyboardButtons = [KeyboardButtonInput(idx=KeyCode.Space)],
                gamepadButtons = [GamepadButtonInput(idx=GamepadButton.A)]
            )
        )
    })
}

def toggle_sun() {
    sun.isActive = !sun.isActive
    renderSettings.get_component($(var sky : Sky?) {
        sky.active = sun.isActive
    })
}

[export]
def on_initialize() {
    create_floor()
    create_objects()
    create_lights()
    create_settings()
    create_free_camera(float3(0, 15, 22), quat4(float3(PI / 6., PI, 0.)))
    create_debug_text(STATUS_TEXT, float2(20, -20), BOTTOM_LEFT_ANCHOR)
    init_input()
}

[export]
def on_update() {
    let t = get_time()
    movingPointLight.localPosition = float3(5. * sin(t * 2.), 2. * sin(t * 0.2) + 6., 5. * cos(t * 2.) - 2.)
    get_component(movingPointLight) $(var light : PointLight?) {
        light.color = float3(sin(t), sin(t + TWO_PI * 1. / 3.), sin(t + TWO_PI * 2. / 3.)) * 0.5 + float3(0.5)
    }
    orbitingCube.localPosition = zone_orbit_position(1., t)
    bouncingSphere.localPosition = float3(-4., 1.5 + 1.5 * abs(sin(t * 2.)), -2.)
    spinningCube.localPosition = zone_orbit_position(-1., t)
    spinningCube.localRotation = quat4(float3(0., t, 0.))

    if (is_action_just_pressed("toggleSun")) {
        toggle_sun()
    }
}
