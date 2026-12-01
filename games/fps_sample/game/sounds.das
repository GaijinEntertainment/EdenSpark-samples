require engine.core

//! Distance at which a sound fades to half of its volume, in meters
let SOUND_NEAR_DISTANCE = 5.

//! How far the pitch of a sound wanders from one play to the next
let SOUND_PITCH_SPREAD = 0.05

var private listenerCharacter : NodeId //! Character the sounds are heard from

// Sounds of the game
let private shotSound = request_sound("assets/sounds/shot.wav")
let private hitSound = request_sound("assets/sounds/hit.wav")
let private stepSound = request_sound("assets/sounds/step.wav")
let private jumpSound = request_sound("assets/sounds/jump.wav")
let private deathSound = request_sound("assets/sounds/death.wav")

def set_sound_listener(character : NodeId; position : float3; direction : float3) {
    // the sounds are heard from the character, in the direction the camera looks
    listenerCharacter = character
    set_audio_listener_position(position, direction)
}

def play_shot_sound(character : NodeId; position : float3) {
    play_at(character, position, shotSound)
}

def play_hit_sound(character : NodeId; position : float3) {
    play_at(character, position, hitSound)
}

def play_step_sound(character : NodeId; position : float3) {
    play_at(character, position, stepSound)
}

def play_jump_sound(character : NodeId; position : float3) {
    play_at(character, position, jumpSound)
}

def play_death_sound(character : NodeId; position : float3) {
    play_at(character, position, deathSound)
}

def private play_at(character : NodeId; position : float3; sound : SoundId) {
    var handle : SoundHandle

    // the character the ears belong to is heard without a direction
    if (!!character && character == listenerCharacter) {
        handle = play_sound(sound)
    } else {
        handle = play_3d_sound(sound, position, inverse_distance_attenuation(SOUND_NEAR_DISTANCE))
    }

    // the pitch shifts a little on every play
    set_pitch(handle, 1. + (random_float() * 2. - 1.) * SOUND_PITCH_SPREAD)
}
