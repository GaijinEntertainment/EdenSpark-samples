require engine.core
require animation_core public

//! Blend spaces over the animation layers, and the helpers that build them
//!
//! A blend space places animations on a plane and mixes the three around the current point: a run
//! cycle then follows the input in any direction out of eight recorded clips.

struct Triangle {
    //! Three animation points of a blend space. An open edge keeps the mix outside the triangle

    t0 : int
    t1 : int
    t2 : int
    openEdged : bool
}

struct BlendPoint {
    //! One animation of a blend space, and where on the plane it sits

    state : AnimationClip
    pos : float2
}

struct BlendSpace {
    //! Animations placed on a plane, mixed by the point the space is at

    animations : array<BlendPoint>
    triangulation : array<Triangle> //! The plane cut into triangles over the animation points
    curPos : float2
    goalPos : float2
    easing : float //! Seconds the current point takes to come half way to the goal
}

def Triangle(t0 : int; t1 : int; t2 : int; openEdged : bool) : Triangle {
    return Triangle(t0 = t0, t1 = t1, t2 = t2, openEdged = openEdged)
}

def set_goal_pos(var space : BlendSpace; pos : float2) {
    space.goalPos = pos
}

def set_progress(var space : BlendSpace; progress : float) {
    for (point in space.animations) {
        point.state.progress = point.state.looped ? fract(progress) : min(progress, 1.)
    }
}

def blend_space(var space : BlendSpace; dt : float; weightMul : float; var outLayers : AnimationLayers) : float {
    //! Mixes the animations around the current point into the layers of this frame
    //! Returns the part of the pose left for the layers below
    space.curPos = approach(space.curPos, space.goalPos, dt, space.easing)

    if (weightMul <= 0.001) {
        return 1.
    }

    let taxicabPos = circle_to_taxicab_circle(space.curPos)

    for (triIdx in range(length(space.triangulation))) {
        let tri = space.triangulation[triIdx]
        var bary = barycentric_coordinates(taxicabPos, tuple(space.animations[tri.t0].pos, space.animations[tri.t1].pos, space.animations[tri.t2].pos))
        let isInsideTriangle = (bary.x >= 0. || tri.openEdged) && bary.y >= 0. && bary.z >= 0.
        if (!isInsideTriangle) {
            continue
        }

        if (bary.y + bary.z > 1.) {
            bary = float3(clamp(bary.x, 0., 1.), clamp(bary.y / (bary.y + bary.z), 0., 1.), clamp(bary.z / (bary.y + bary.z), 0., 1.))
        }

        assume anim0 = space.animations[tri.t0]
        assume anim1 = space.animations[tri.t1]
        assume anim2 = space.animations[tri.t2]

        // a silent clip and a repeated corner take no layer of their own
        let hasAnim1 = !!anim1.state.anim && tri.t1 != tri.t0
        let hasAnim2 = !!anim2.state.anim && tri.t2 != tri.t0

        var shareSum = 0.
        if (!!anim0.state.anim) {
            shareSum += bary.x
        }
        if (hasAnim1) {
            shareSum += bary.y
        }
        if (hasAnim2) {
            shareSum += bary.z
        }

        if (shareSum <= 0.) {
            return 1.
        }

        // the last layer of a group closes it with Overlay, the ones before it are its sublayers
        var leftOfGroup = 1.
        var closingWeight = 0.
        if (!!anim0.state.anim) {
            let isLast = !hasAnim1 && !hasAnim2
            let share = weightMul * bary.x / shareSum
            closingWeight = isLast ? safediv(share, leftOfGroup) : 0.
            add_animation_layer(outLayers, AnimationLayer(
                anim = anim0.state.anim,
                progress = anim0.state.progress,
                weight = isLast ? closingWeight : share,
                mask = anim0.state.mask,
                blend = isLast ? BlendingMethod.Overlay : BlendingMethod.BlendSublayer
            ))
            leftOfGroup -= isLast ? 0. : share
        }

        if (hasAnim1) {
            let isLast = !hasAnim2
            let share = weightMul * bary.y / shareSum
            closingWeight = isLast ? safediv(share, leftOfGroup) : 0.
            add_animation_layer(outLayers, AnimationLayer(
                anim = anim1.state.anim,
                progress = anim1.state.progress,
                weight = isLast ? closingWeight : share,
                mask = anim1.state.mask,
                blend = isLast ? BlendingMethod.Overlay : BlendingMethod.BlendSublayer
            ))
            leftOfGroup -= isLast ? 0. : share
        }

        if (hasAnim2) {
            closingWeight = safediv(weightMul * bary.z / shareSum, leftOfGroup)
            add_animation_layer(outLayers, AnimationLayer(
                anim = anim2.state.anim,
                progress = anim2.state.progress,
                weight = closingWeight,
                mask = anim2.state.mask,
                blend = BlendingMethod.Overlay
            ))
        }

        return 1. - closingWeight
    }

    return 1.
}

def make_simple_blend_space(anim : AnimationClip) : BlendSpace {
    //! A space of one animation, for a state that follows no direction
    var cur : BlendSpace

    let center = length(cur.animations)
    emplace(cur.animations, BlendPoint(state = anim, pos = float2(0, 0)))
    push(cur.triangulation, Triangle(center, center, center, true))

    cur.easing = 0.1
    return <- cur
}

def make_9_point_blend_space(anims : AnimationClip[9]) : BlendSpace {
    //! A space of a center point and eight directions around it, in the order
    //! center, forward, forward-left, left, back-left, back, back-right, right, forward-right
    var cur : BlendSpace

    let center = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[0], pos = float2(0, 0)))
    let dirF = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[1], pos = float2(0, 1)))
    let dirFL = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[2], pos = float2(-0.5, 0.5)))
    let dirL = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[3], pos = float2(-1, 0)))
    let dirBL = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[4], pos = float2(-0.5, -0.5)))
    let dirB = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[5], pos = float2(0, -1)))
    let dirBR = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[6], pos = float2(0.5, -0.5)))
    let dirR = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[7], pos = float2(1, 0)))
    let dirFR = length(cur.animations); emplace(cur.animations, BlendPoint(state = anims[8], pos = float2(0.5, 0.5)))

    push(cur.triangulation, Triangle(center, dirF, dirFL, true))
    push(cur.triangulation, Triangle(center, dirFL, dirL, true))
    push(cur.triangulation, Triangle(center, dirL, dirBL, true))
    push(cur.triangulation, Triangle(center, dirBL, dirB, true))
    push(cur.triangulation, Triangle(center, dirB, dirBR, true))
    push(cur.triangulation, Triangle(center, dirBR, dirR, true))
    push(cur.triangulation, Triangle(center, dirR, dirFR, true))
    push(cur.triangulation, Triangle(center, dirFR, dirF, true))

    cur.easing = 0.1
    return <- cur
}

struct SingleBlendSpace {
    //! A blend space that fades in and out as a whole, for one state of a character

    space : BlendSpace
    transitionTime : float = 0.1
    curTransition : float

    def reset() {
        set_progress(space, 0.)
    }

    def getClipLength() : float {
        return space.animations[0].state.animLength
    }

    def apply(progress : float; pos : float2; active : bool; weight : float; var outLayers : AnimationLayers) : float {
        //! Returns the part of the pose left for the layers below
        set_progress(space, progress)
        set_goal_pos(space, pos)

        curTransition = move_to(curTransition, active ? 1. : 0., get_delta_time(), transitionTime > 0. ? 1. / transitionTime : FLT_MAX)
        if (curTransition <= 0.01) {
            reset()
        }

        if (weight * curTransition <= 0.) {
            return 1.
        }

        return blend_space(space, get_delta_time(), weight * curTransition, outLayers)
    }
}

def make_blend_space_from_clip(anim : AnimationClip; transitionTime : float) : SingleBlendSpace {
    //! A fading space of one animation
    var res = SingleBlendSpace()
    res.space <- make_simple_blend_space(anim)
    res.transitionTime = transitionTime
    return <- res
}

def make_blend_space_from_9_points(anims : AnimationClip[9]; transitionTime : float) : SingleBlendSpace {
    //! A fading space of a center point and eight directions around it
    var res = SingleBlendSpace()
    res.space <- make_9_point_blend_space(anims)
    res.transitionTime = transitionTime
    return <- res
}

def private barycentric_coordinates(p : float2; tri : tuple<float2; float2; float2>; precision : float = 1e-5) : float3 {
    //! Where the point sits inside the triangle, as the weights of its three corners
    let v0 = tri._2 - tri._0
    let v1 = tri._1 - tri._0
    let v2 = p - tri._0

    let dot00 = dot(v0, v0)
    let dot01 = dot(v0, v1)
    let dot02 = dot(v0, v2)
    let dot11 = dot(v1, v1)
    let dot12 = dot(v1, v2)

    let invDenom = safediv(1., dot00 * dot11 - dot01 * dot01)
    var u = (dot11 * dot02 - dot01 * dot12) * invDenom
    var v = (dot00 * dot12 - dot01 * dot02) * invDenom
    var w = 1. - u - v

    // a corner the division leaves just outside the triangle is pulled back onto it
    if (u < 0. && u > -precision) { u = 0.; }
    if (v < 0. && v > -precision) { v = 0.; }
    if (w < 0. && w > -precision) { w = 0.; }

    return float3(w, v, u)
}

def private circle_to_taxicab_circle(circlePos : float2) : float2 {
    //! An input direction lives on a round plane, a blend space on a square one
    //! https://en.wikipedia.org/wiki/Taxicab_geometry#Spheres
    let angle = atan2(circlePos.y, circlePos.x)

    var taxicab : float2
    taxicab.x = 1. - 2. * abs(angle / PI)
    taxicab.y = (1. - abs(abs(angle / PI) * 2. - 1.)) * sign(angle)
    return taxicab * length(circlePos)
}
