require engine.core

//! Layered skeletal animation, the base meant to move into the engine
//!
//! A pose of a frame is a stack of layers - animations sampled at their own progress, each with a
//! weight and a bone mask - handed to the engine in one call. A clip with a fade of its own is one layer.

struct AnimationClip {
    //! One animation ready to be sampled: the clip, where it is, and what of the body it drives

    anim : AnimationId
    animLength : float        //! How long the clip is, in seconds
    progress : float          //! Where the clip is, from 0 to 1
    looped : bool
    mask : AnimationMaskId
}

struct AnimationLayer {
    //! One animation in the pose of this frame

    anim : AnimationId
    progress : float
    weight : float
    mask : AnimationMaskId
    blend : BlendingMethod
}

struct AnimationLayers {
    //! The pose of this frame, as the parallel arrays the engine takes in one call

    anims : array<AnimationId>
    progress : array<float>
    weights : array<float>
    masks : array<AnimationMaskId>
    blends : array<BlendingMethod>
}

def AnimationClip(modelName : string; animName : string; overrideLength : float = 0.; looped : bool = true;
                  mask : AnimationMaskId = AnimationMaskId()) : AnimationClip {
    //! An empty model name makes a silent clip, which holds a place in a blend space without an animation
    var res : AnimationClip
    if (!empty(modelName) && !empty(animName)) {
        res.anim = request_animation(modelName, animName)
    }

    if (overrideLength > 0.) {
        res.animLength = overrideLength
    } else {
        get_animation_duration(res.anim) $(duration) {
            res.animLength = duration
        }
    }

    res.mask = mask
    res.looped = looped
    return res
}

def add_animation_layer(var layers : AnimationLayers; layer : AnimationLayer) {
    push(layers.anims, layer.anim)
    push(layers.progress, layer.progress)
    push(layers.weights, layer.weight)
    push(layers.masks, layer.mask)
    push(layers.blends, layer.blend)
}

def apply_animations(nodeId : NodeId; layers : AnimationLayers) {
    //! Hands the pose of this frame to the animator of the node
    var weightSum = 0.
    for (weight in layers.weights) {
        weightSum += weight
    }

    if (weightSum == 0.) {
        return
    }

    sample_animation_and_overlay(nodeId, layers.anims, layers.progress, layers.weights, layers.masks, layers.blends)
}
