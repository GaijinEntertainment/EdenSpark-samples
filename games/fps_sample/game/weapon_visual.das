require engine.core
require weapon_controller
require character_look

//! Material of the shot trace
let traceMaterial = create_material(MaterialImport(
    shaderName = "standard_unlit_shader",
    transparencyMode = TransparencyMode.AlphaBlend,
    faceCullMode = FaceCullMode.None
))

class WeaponVisual : Component {
    //! The visual part of the weapon the player holds, in the first person view

    private controller : WeaponController? //! Access to weapon
    private look : CharacterLook?          //! Access to character look
    private activeViewmodel : NodeId       //! Currently visible node of the weapon

    def override on_initialize() {
        // cache frequently-used components of the same character
        var parent = nodeId.parent
        while (!!parent && controller == null) {
            controller = parent.get_component(type<WeaponController>)
            if (look == null) {
                look = parent.get_component(type<CharacterLook>)
            }
            parent = parent.parent
        }
    }

    def override on_update() {
        if (controller == null) {
            return
        }

        // the weapon is only in hands while the view is in the eyes
        if (look != null && look.isThirdPerson()) {
            hideActiveViewmodel()
            return
        }

        // show current weapon
        updateActiveViewmodel()
    }

    def private hideActiveViewmodel() {
        if (!!activeViewmodel) {
            activeViewmodel.isActive = false
            activeViewmodel = NodeId()
        }
    }

    def private updateActiveViewmodel() {
        // show current weapon model
        let node = find_child(nodeId, controller.weapon.viewmodelNode)
        if (node == activeViewmodel) {
            return
        }

        hideActiveViewmodel()
        activeViewmodel = node
        activeViewmodel.isActive = true
    }
}

class WeaponRecoil : Component {
    //! Kicks the node it sits on when the weapon fires
    //! Leaves the trace and the mark of the shot in the world
    //! Put it on a weapon model, in the first person prefab or on the character model

    private controller : WeaponController? //! Access to weapon
    private restRotation : float3          //! Rotation of the model between the shots

    def override on_initialize() {
        // cache frequently-used components of the same character
        var parent = nodeId.parent
        while (!!parent && controller == null) {
            controller = parent.get_component(type<WeaponController>)
            parent = parent.parent
        }

        restRotation = quat_to_euler(nodeId.localRotation)
    }

    def override on_update() {
        if (controller == null || !controller.isShotFired()) {
            return
        }

        // a weapon nobody sees needs no recoil and leaves nothing behind
        if (nodeId?.Mesh.visibility == MeshVisibility.CastAnyShadows) {
            return
        }

        // simple animation of recoil
        let kickedRotation = restRotation - float3(controller.weapon.recoilStrength, 0., 0.)
        var recoilTween = rotation_tween(nodeId, kickedRotation, controller.weapon.recoilDuration)
        set_loops(recoilTween, 1, LoopType.Yoyo)

        // trace of the shot, left in the world on a node of its own
        let trace = create_node(NodeData(name = "shotTrace", position = nodeId.worldPosition))
        add_component(trace, new WeaponTracer(hitPoint = controller.getShotHitPoint()))

        // mark of the shot, left where it hit the level
        if (controller.isShotHitLevel()) {
            let mark = create_node(NodeData(name = "shotMark", position = controller.getShotHitPoint()))
            add_component(mark, new ShotMark())
        }
    }
}

class WeaponTracer : Component {
    //! Trace of a shot, flying from the weapon to the point the shot landed
    //! Spawned on a node of its own, at the weapon

    @hint = "Point the shot landed at"
    hitPoint : float3

    @hint = "Length of the trace, in meters"
    length : float = 5.

    @hint = "Width of the trace, in meters"
    width : float = 0.05

    @hint = "Seconds the trace takes to reach the point the shot landed"
    lifetime : float = 0.05

    @hint = "Color of the trace"
    color : float4 = float4(1., 1., 1., 0.35)

    private start : float3     //! Where the trace sets off
    private direction : float3 //! Direction of the flight
    private way : float        //! Length of the way to the point the shot landed
    private timeout : float    //! Time left of the flight

    def override on_initialize() {
        timeout = lifetime
        start = nodeId.worldPosition

        let along = hitPoint - start
        way = length(along)
        if (way < 0.0001) {
            return
        }
        direction = along / way

        // the quad lies along the shot, turned flat to the camera
        var toViewer = UP
        find_component() $(camera : Camera?) {
            toViewer = camera.nodeId.worldPosition - start
        }
        let facing = toViewer - direction * dot(toViewer, direction)
        let normal = length_sq(facing) > 0.0001 ? normalize(facing) : UP

        nodeId.worldRotation = make_quat_from_basis_zy(direction, normal)
        nodeId.localScale = float3(width, 1., 0.)
        add_component(nodeId, new Mesh(meshId = PLANE_MESH_ID, materialId = traceMaterial, color = color))
    }

    def override on_update() {
        // the trace takes its node away once it is out
        timeout = max(timeout - get_delta_time(), 0.)
        if (timeout <= 0.) {
            remove_node(nodeId)
            return
        }

        // the trace moves on along its way
        let head = way * (1. - timeout / lifetime)
        let span = min(length, head)
        nodeId.worldPosition = start + direction * (head - span * 0.5)
        nodeId.localScale = float3(width, 1., span)
    }
}

class ShotMark : Component {
    //! Mark a shot leaves where it hit the level
    //! Spawned on a node of its own, at the point the shot landed

    @hint = "Size of the mark, in meters"
    size : float = 0.06

    @hint = "Seconds the mark stays on the wall"
    lifetime : float = 5.

    @hint = "Color of the mark"
    color : float4 = float4(0.02, 0.02, 0.02, 1.)

    private timeout : float //! Time left of the mark

    def override on_initialize() {
        timeout = lifetime
        nodeId.localScale = float3(size)
        add_component(nodeId, new Mesh(meshId = CUBE_MESH_ID, color = color))
    }

    def override on_update() {
        // the mark takes its node away once it is out
        timeout = max(timeout - get_delta_time(), 0.)
        if (timeout <= 0.) {
            remove_node(nodeId)
        }
    }
}
