require engine.core
require common
require health
require character_look
require sounds

[require(component=(CharacterController, Collider, Health, CharacterLook))]
class CharacterMovement : Component {
    //! Movement of a character. Walking, jumping, falling

    @hint = "Top speed of the character, in meters per second"
    maxSpeed : float = 9.

    @hint = "How fast the character leaves the ground when jumping, in meters per second."
    jumpSpeed : float = 4.5

    @hint = "Seconds a jump press is kept while the character is in the air"
    jumpBufferTime : float = 0.2

    @hint = "Meters the character covers between two steps"
    stepDistance : float = 2.

    private verticalSpeed : float              //! Current fall or jump speed
    private controller : CharacterController?  //! Access to physics controller
    private collider : Collider?               //! Access to physics collider
    private health : Health?                   //! Access to character health
    private look : CharacterLook?              //! Access to character look

    private moveRequest : float3        //! Requested movement for this frame, from nothing to the top speed
    private jumpBufferedTime : float    //! Time left of the buffered jump
    private previousPosition : float3   //! Where the character stood in the previous frame
    private distanceToStep : float      //! Way left before the next step
    private wasDead : bool              //! Previous value of isDead

    def override on_initialize() {
        // cache frequently-used components of the same character
        controller = nodeId.get_component(type<CharacterController>)
        collider = nodeId.get_component(type<Collider>)
        health = nodeId.get_component(type<Health>)
        look = nodeId.get_component(type<CharacterLook>)

        previousPosition = nodeId.worldPosition
        distanceToStep = stepDistance
    }

    def input(direction : float3; jump : bool = false) {
        // record the request
        moveRequest = direction
        if (jump) {
            jumpBufferedTime = jumpBufferTime
        }
    }

    def override on_update() {
        // handle death
        if (health.isDead != wasDead) {
            wasDead = health.isDead
            collider.collisionLayer = uint8(wasDead ? CollisionLayer.DeadCharacter : CollisionLayer.Character)
        }
        if (wasDead) {
            moveRequest = float3(0)
            jumpBufferedTime = 0.
        }

        // gravity and jumping
        if (controller.state == CharacterState.OnGround) {
            verticalSpeed = 0.
            if (jumpBufferedTime > 0.) {
                verticalSpeed = jumpSpeed
                jumpBufferedTime = 0.
                play_jump_sound(nodeId, nodeId.worldPosition)
            }
        } else {
            verticalSpeed += controller.gravity.y * get_delta_time()
            jumpBufferedTime = max(jumpBufferedTime - get_delta_time(), 0.)
        }

        // hand the result over to physics
        let horizontalVelocity = look.getYawRotation() * moveRequest * maxSpeed
        controller.velocity = horizontalVelocity + UP * verticalSpeed

        updateSteps()

        // reset input
        moveRequest = float3(0)
    }

    def private updateSteps() {
        let walked = nodeId.worldPosition - previousPosition
        previousPosition = nodeId.worldPosition

        if (controller.state != CharacterState.OnGround) {
            distanceToStep = stepDistance
            return
        }

        // a step sounds every stepDistance of the horizontal way, a teleport aside
        distanceToStep -= min(length(float3(walked.x, 0., walked.z)), maxSpeed * get_delta_time())
        if (distanceToStep <= 0.) {
            distanceToStep = stepDistance
            play_step_sound(nodeId, nodeId.worldPosition)
        }
    }

    def getVelocity() : float3 {
        // the velocity asked of the controller, the fall aside, in meters per second
        let velocity = controller.velocity
        return float3(velocity.x, 0., velocity.z)
    }

    def getWidth() : float {
        let shape = get_shape(collider)
        return shape is capsule ? (shape as capsule).radius * 2. : 0.
    }
}
