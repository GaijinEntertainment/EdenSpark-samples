require engine.core
require health
require character_look
require character_movement
require sounds
require animation_utils
require weapon_controller

let bodyPrefab = request_prefab("prefabs/character_visual.prefab")

//! Name of the model node inside the body prefab, of the bone a weapon is held by, and of the weapon
let MODEL_NODE = "test_character"
let WEAPON_BONE = "Weapon.R"
let WEAPON_NODE = "weaponStub"

class CharacterTeamColor : Component {
    //! Tag component, for coloring a node and everything under it in team colors
}

[require(component=(CharacterLook, CharacterMovement))]
class CharacterVisual : Component {
    //! The body other players see.
    //! For the local player set hiddenFromOwnCamera, so the body stays out of the first person view
    //! but still casts its shadow

    @hint = "Color of the body parts marked with CharacterTeamColor"
    teamColor : float4 = float4(1)

    @hint = "Hide the model from this character's own camera, keeping only its shadow. Use it for the local player."
    hiddenFromOwnCamera : bool

    private look : CharacterLook?         //! Access to character look
    private body : NodeId                 //! Spawned visual model
    private model : NodeId                //! Animated part of the model
    private health : Health?              //! Access to character health
    private wasDead : bool                //! Previous value of isDead
    private wasThirdPerson : bool         //! Previous value of the view mode

    def override on_initialize() {
        // cache frequently-used components of the same character
        look = nodeId.get_component(type<CharacterLook>)
        health = nodeId.get_component(type<Health>)

        body = instantiate_prefab(bodyPrefab, NodeData(parent = nodeId))

        // orientation and visibility on the first frame
        body.worldRotation = look.getYawRotation()
        wasThirdPerson = look.isThirdPerson()
        applyVisibility()
    }

    def private mountWeapon() {
        // the weapon moves to the hand of the model, where its own rotation aims the barrel
        let grip = find_child_recursive(model, WEAPON_BONE)
        let weapon = find_child(body, WEAPON_NODE)
        if (!grip || !weapon) {
            return
        }

        set_parent(weapon, grip, AddChildStrategy.KeepLocalTransform)
        weapon.localPosition = float3(0)
    }

    def private applyVisibility() {
        // an own body is invisible to its owner, but its shadow is not
        let visibility = hiddenFromOwnCamera && !wasThirdPerson ? MeshVisibility.CastAnyShadows : MeshVisibility.FullVisibility
        setVisibility(body, visibility)
    }

    def private setVisibility(node : NodeId; visibility : MeshVisibility) {
        // a part of the model may be a prefab of its own, so the whole body is walked
        get_component(node) $(var mesh : Mesh?) {
            mesh.visibility = visibility
        }

        for (child in get_children(node)) {
            setVisibility(child, visibility)
        }
    }

    def private applyTeamColor(node : NodeId) {
        if (has_component(node, type<CharacterTeamColor>)) {
            setTeamColor(node)
            return
        }

        for (child in get_children(node)) {
            applyTeamColor(child)
        }
    }

    def private setTeamColor(node : NodeId) {
        get_component(node) $(var mesh : Mesh?) {
            mesh.color = teamColor
        }

        for (child in get_children(node)) {
            setTeamColor(child)
        }
    }

    def override on_update() {
        // the model is a prefab of its own, so it joins the body a frame later
        if (!model) {
            model = find_child(body, MODEL_NODE)
            if (!!model) {
                applyVisibility()
                applyTeamColor(body)
                mountWeapon()
            }
        }

        if (look.isThirdPerson() != wasThirdPerson) {
            wasThirdPerson = look.isThirdPerson()
            applyVisibility()
        }

        // the fall itself is the Death clip of CharacterAnimation
        if (health.isDead != wasDead) {
            wasDead = health.isDead
            if (wasDead) {
                play_death_sound(nodeId, nodeId.worldPosition)
                body.worldRotation = getDeathRotation()
            }
        }

        if (!wasDead) {
            // the body follows the look direction, but stays upright
            body.worldRotation = look.getYawRotation()
        }
    }

    def private getDeathRotation() : quat4 {
        // the body turns to face the shooter, so the fall of the Death clip goes along the shot
        let shot = health.getHitDirection()
        let horizontal = float3(shot.x, 0., shot.z)
        if (length_sq(horizontal) < 0.0001) {
            return look.getYawRotation()
        }

        return quat4(0., atan2(-horizontal.x, -horizontal.z), 0.)
    }
}

class CharacterHitReaction : Component {
    //! Turns the node it sits on away from a shot that lands
    //! Put it on a character model

    @hint = "How far the model turns away from a shot, in radians"
    kickAngle : float = 35. * TO_RAD

    @hint = "Seconds the model takes to come back"
    kickTime : float = 0.2

    private health : Health?   //! Access to character health
    private previousHp : float //! Hit points in the previous frame
    private kickAxis : float3  //! Axis the model turns around
    private kickLeft : float   //! Time left of the kick

    def override on_initialize() {
        // cache frequently-used components of the same character
        var parent = nodeId.parent
        while (!!parent && health == null) {
            health = parent.get_component(type<Health>)
            parent = parent.parent
        }

        previousHp = health == null ? 0. : health.hp
    }

    def override on_update() {
        // a dead body is not kicked
        if (health == null || health.isDead) {
            return
        }

        // start the kick on a shot that took hit points
        if (health.hp < previousHp) {
            kickAxis = cross(UP, health.getHitDirection())
            kickLeft = kickTime
        }
        previousHp = health.hp

        if (kickLeft <= 0. || length_sq(kickAxis) < 0.0001) {
            return
        }

        // the kick fades away to the end of its time
        kickLeft = max(kickLeft - get_delta_time(), 0.)
        let angle = kickAngle * kickLeft / kickTime
        nodeId.worldRotation = quat4(kickAxis, angle) * nodeId.worldRotation
    }
}

class CharacterAnimation : Component {
    //! Blends the move animations of a model after the character it belongs to, and the upper body
    //! aiming where the character looks over them
    //! Put it on a character model

    @hint = "Model the animations are taken from"
    modelName : string = "assets/test_character.glb"

    @hint = "Meters the character covers in one full run cycle, two steps of the clips"
    runCycleDistance : float = 1.25 * 3

    @hint = "Seconds a state takes to blend in or out"
    transitionTime : float = 0.15

    @hint = "Look pitch the Aim_Up and Aim_Down clips are made for, in radians"
    aimPitch : float = 30. * TO_RAD

    private movement : CharacterMovement?   //! Access to character movement
    private look : CharacterLook?           //! Access to character look
    private weapon : WeaponController?      //! Access to the weapon in hands
    private health : Health?                //! Access to character health
    private death : AnimationClip           //! The fall, played once
    private deathProgress : float           //! Where the fall is, from 0 to 1
    private idle = SingleBlendSpace()       //! The pose of a standing character
    private run = SingleBlendSpace()        //! The run cycles of eight directions
    private idleProgress : float            //! Where the idle cycle is, from 0 to 1
    private runProgress : float             //! Where the run cycle is, from 0 to 1
    private upperBodyMask : AnimationMaskId //! The spine and everything above it
    private aimClips : string               //! The aim clips loaded now, see WeaponData.aimClips
    private aimUp : AnimationClip           //! The upper body holding the gun at aimPitch up
    private aimCenter : AnimationClip       //! The upper body holding the gun straight ahead
    private aimDown : AnimationClip         //! The upper body holding the gun at aimPitch down

    def override on_initialize() {
        // cache frequently-used components of the same character
        var parent = nodeId.parent
        while (!!parent && (movement == null || look == null || weapon == null || health == null)) {
            if (movement == null) {
                movement = parent.get_component(type<CharacterMovement>)
            }
            if (look == null) {
                look = parent.get_component(type<CharacterLook>)
            }
            if (weapon == null) {
                weapon = parent.get_component(type<WeaponController>)
            }
            if (health == null) {
                health = parent.get_component(type<Health>)
            }
            parent = parent.parent
        }

        add_component(nodeId, new Animator())

        upperBodyMask = create_animation_mask(modelName, "UpperBody", 0., 1., ["Spine"])
        death = AnimationClip(modelName, "Death", looped = false)

        idle <- make_blend_space_from_clip(AnimationClip(modelName, "Idle"), transitionTime)

        // the run cycles of eight directions, around a silent center
        run <- make_blend_space_from_9_points(fixed_array<AnimationClip>(
            AnimationClip("", ""),
            AnimationClip(modelName, "Run_F"),
            AnimationClip(modelName, "Run_FL"),
            AnimationClip(modelName, "Run_L"),
            AnimationClip(modelName, "Run_BL"),
            AnimationClip(modelName, "Run_B"),
            AnimationClip(modelName, "Run_BR"),
            AnimationClip(modelName, "Run_R"),
            AnimationClip(modelName, "Run_FR")
        ), transitionTime)
    }

    def override on_update() {
        if (movement == null) {
            return
        }

        // a dead body plays only the fall, and holds its last frame
        if (health != null && health.isDead) {
            deathProgress = min(deathProgress + safediv(get_delta_time(), death.animLength), 1.)
            var layers : AnimationLayers
            add_animation_layer(layers, AnimationLayer(
                anim = death.anim, progress = deathProgress, weight = 1., mask = death.mask,
                blend = BlendingMethod.Overlay
            ))
            apply_animations(nodeId, layers)
            return
        }
        deathProgress = 0.

        let velocity = movement.getVelocity()
        let speed = length(velocity)
        let isRunning = speed > 0.01

        // the run cycle advances with the speed
        runProgress = fract(runProgress + safediv(speed * get_delta_time(), runCycleDistance))
        idleProgress = fract(idleProgress + safediv(get_delta_time(), idle.getClipLength()))

        // the point of the run space is the velocity in the body frame
        let local = inverse(nodeId.worldRotation) * velocity
        let direction = safediv(float2(local.x, local.z), movement.maxSpeed)

        // the upper body aims on top of everything, so it goes first
        var layers : AnimationLayers
        addAim(layers)
        // the idle takes what the run left, so the two cross-fade by their own weights
        let runLeft = run.apply(runProgress, direction, isRunning, 1., layers)
        idle.apply(idleProgress, float2(), !isRunning, safediv(1., runLeft), layers)

        apply_animations(nodeId, layers)
    }

    def private addAim(var layers : AnimationLayers) {
        if (look == null) {
            return
        }

        // the clips follow the weapon in hands
        let clips = weapon == null ? PISTOL.aimClips : weapon.weapon.aimClips
        if (clips != aimClips) {
            aimClips = clips
            aimUp = AnimationClip(modelName, "{clips}_Up", mask = upperBodyMask)
            aimCenter = AnimationClip(modelName, "{clips}_Center", mask = upperBodyMask)
            aimDown = AnimationClip(modelName, "{clips}_Down", mask = upperBodyMask)
        }

        // the center clip mixed with the clip tilted toward the look pitch
        let tilt = clamp(safediv(look.lookPitch, aimPitch), -1., 1.)
        add_animation_layer(layers, AnimationLayer(
            anim = aimCenter.anim, progress = 0., weight = 1. - abs(tilt), mask = aimCenter.mask,
            blend = BlendingMethod.BlendSublayer
        ))
        add_animation_layer(layers, AnimationLayer(
            anim = tilt >= 0. ? aimUp.anim : aimDown.anim, progress = 0., weight = 1., mask = aimCenter.mask,
            blend = BlendingMethod.Overlay
        ))
    }
}
