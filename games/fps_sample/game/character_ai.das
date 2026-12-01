require engine.core
require engine.ai.behtree
require common
require health
require spawn
require character_look
require character_movement
require weapon_controller

//! Routes for every bot
var private corridors : table<NodeId, NavCorridor>

class TakeCover : BehNode {
    //! Run to the nearest shooting position next to a cover from the target

    private ai : BotSimpleAi?
    private look : CharacterLook?
    private movement : CharacterMovement?
    private searched : bool //! The shooting position was searched in this run

    def override firstTick(nodeId : NodeId) {
        searched = false
    }

    def override tick(nodeId : NodeId) : BehResult {
        if (ai == null) {
            ai = get_component(nodeId, type<BotSimpleAi>)
            look = get_component(nodeId, type<CharacterLook>)
            movement = get_component(nodeId, type<CharacterMovement>)
        }

        // nobody to hide from
        if (!ai.hasLiveTarget()) {
            return BehResult.Fail
        }

        // pick a shooting position
        if (!searched) {
            searched = true
            if (!ai.nearestShootingPosition(ai.target, ai.coverPosition) || !ai.routeToCoverPosition()) {
                return BehResult.Success
            }
        }

        // run there facing the target, so it stays in view
        look.setDirection(ai.target.worldPosition - nodeId.worldPosition)
        var moveDir = float3(0)
        if (!ai.stepToShootingPosition(moveDir)) {
            return BehResult.Success
        }
        movement.input(inverse(look.getYawRotation()) * moveDir)
        return BehResult.Running
    }
}

class StandAndShoot : BehNode {
    //! Stand and shoot the target

    private ai : BotSimpleAi?
    private look : CharacterLook?
    private weapon : WeaponController?

    def override tick(nodeId : NodeId) : BehResult {
        if (ai == null) {
            ai = get_component(nodeId, type<BotSimpleAi>)
            look = get_component(nodeId, type<CharacterLook>)
            weapon = get_component(nodeId, type<WeaponController>)
        }

        // drop a dead target
        if (!ai.hasLiveTarget()) {
            ai.target = NodeId()
            return BehResult.Fail
        }

        // target visibility
        let visible = ai.canSee(ai.target)

        look.setDirection(ai.target.worldPosition - nodeId.worldPosition)

        // shooting at a visible target
        if (visible) {
            ai.lostTimeout = 0.
            if (ai.shootTimeout <= 0.) {
                weapon.pullTrigger()
                ai.shootTimeout = ai.shootInterval
            } else {
                ai.shootTimeout -= get_delta_time()
            }
            return BehResult.Running
        }

        // forgetting a target out of sight
        ai.lostTimeout += get_delta_time()
        if (ai.lostTimeout >= ai.forgetAfterLostTime) {
            ai.target = NodeId()
            ai.shootTimeout = -1.
            return BehResult.Fail
        }

        return BehResult.Running
    }
}

class Wander : BehNode {
    //! Walk between random points, in search for a target

    private ai : BotSimpleAi?
    private look : CharacterLook?
    private movement : CharacterMovement?

    def override tick(nodeId : NodeId) : BehResult {
        if (ai == null) {
            ai = get_component(nodeId, type<BotSimpleAi>)
            look = get_component(nodeId, type<CharacterLook>)
            movement = get_component(nodeId, type<CharacterMovement>)
        }

        ai.scanTimer -= get_delta_time()
        if (ai.scanTimer <= 0.) {
            ai.scanTimer = ai.scanInterval
            ai.target = ai.findTarget()
        }

        let moveDir = ai.followRoute()
        look.setDirection(moveDir)

        // the bot walks where it looks
        movement.input(FORWARD * length(moveDir) * ai.moveFactor)

        return BehResult.Success
    }
}

class BotSimpleAi : Component {
    //! Search and shoot other players

    @hint = "Part of the top speed while looking for somebody"
    moveFactor : float = 0.33

    @hint = "Radius of the circle a new wander point is searched in, in meters."
    wanderRadius : float = 20.

    @hint = "Seconds without moving before another destination is picked"
    stuckTime : float = 1.

    @hint = "How far the character has to move to count as moving, in meters"
    stuckDistance : float = 1.

    @hint = "How close to a wander point counts as arrived, in meters."
    reachDistance : float = 1.

    @hint = "Interval between two searches for a new target"
    scanInterval : float = 0.3

    @hint = "How far a target can be spotted, in meters."
    detectionRange : float = 60.

    @hint = "Half of the field of view, in radians."
    detectionHalfAngle : float = 60. * TO_RAD

    @hint = "Seconds a target that left the view is kept before the search starts again."
    forgetAfterLostTime : float = 1.

    @hint = "Shooting cooldown"
    shootInterval : float = 1.

    @hint = "How far a shooting position next to a cover is searched, in meters"
    coverSearchRadius : float = 6.

    @hint = "How close to a shooting position counts as arrived, in meters"
    coverReachDistance : float = 0.2

    @hint = "Largest angle between a cover direction and the direction to the target, in radians"
    coverFacingAngle : float = 45. * TO_RAD

    //! State shared by the tree nodes
    target : NodeId            //! Who is being shot at, or nothing while searching
    stuckPosition : float3     //! Where the character stood when it last made progress
    stuckTimeout : float       //! Time spent without moving away from that position
    scanTimer : float          //! Timeout before changing target
    lostTimeout : float        //! Timeout before losing target
    shootTimeout : float       //! Cooldown before shooting
    coverPosition : float3     //! Shooting position taken against the target

    private look : CharacterLook?         //! Access to character look
    private info : PlayerInfo?            //! Access to player info
    private health : Health?              //! Access to character health
    private movement : CharacterMovement? //! Access to character movement
    private tree : BehNode?               //! The behaviour itself

    def override on_initialize() {
        // route of this bot
        corridors[nodeId].reset()

        // behaviour tree, shooting from a cover before wandering
        tree = new SelectorBehNode(name = "root", children = array<BehNode?>(
            new SequenceBehNode(name = "attack", children = array<BehNode?>(
                new TakeCover(name = "take cover"),
                new StandAndShoot(name = "stand and shoot")
            )),
            new Wander(name = "wander")
        ))
        tree.init()
    }

    def override on_update() {
        // cache frequently-used components of the same character
        if (look == null) {
            look = nodeId.get_component(type<CharacterLook>)
            info = nodeId.get_component(type<PlayerInfo>)
            health = nodeId.get_component(type<Health>)
            movement = nodeId.get_component(type<CharacterMovement>)
        }

        // a dead body does nothing until the respawn
        if (health.isDead) {
            return
        }

        tree.update(nodeId)
    }

    def isDead(other : NodeId) : bool {
        let otherHealth = get_component(other, type<Health>)
        return otherHealth == null || otherHealth.isDead
    }

    def hasLiveTarget() : bool {
        return !(!target || !target.isAlive || isDead(target))
    }

    def override on_destroy() {
        erase(corridors, nodeId)
    }

    def canSee(target : NodeId) : bool {
        let eye = look.getEyePosition()
        let targetEye = get_component(target, type<CharacterLook>).getEyePosition()
        let toTarget = targetEye - eye
        let distance = length(toTarget)

        // skip by distance
        if (distance > detectionRange) {
            return false
        }

        // skip by direction
        let direction = toTarget / distance
        if (dot(look.getRotation() * FORWARD, direction) < cos(detectionHalfAngle)) {
            return false
        }

        // skip by visibility
        return !isBlocked(eye, targetEye)
    }

    def private isBlocked(from : float3; to : float3) : bool {
        let offset = to - from
        let distance = length(offset)
        var blocked = false
        trace(RayCast(ray = Ray(origin = from, direction = offset / distance), maxDistance = distance, collisionMask = 1u << uint(CollisionLayer.World))) $(hit) {
            blocked = true
        }
        return blocked
    }

    def findTarget() : NodeId {
        var found = NodeId()
        var foundDistance = detectionRange

        for (other in find_components(type<PlayerInfo>)) {
            if (other.nodeId == nodeId || other.team == info.team || isDead(other.nodeId)) {
                continue
            }

            let distance = length(other.nodeId.worldPosition - nodeId.worldPosition)
            if (distance < foundDistance && canSee(other.nodeId)) {
                found = other.nodeId
                foundDistance = distance
            }
        }

        return found
    }

    def nearestShootingPosition(dangerNode : NodeId; var position : float3&) : bool {
        var found = false
        let dangerEyePosition = get_component(dangerNode, type<CharacterLook>).getEyePosition()
        get(corridors, nodeId, $(var corridor : NavCorridor) {
            // shooting positions of the covers facing the danger node
            var positions : array<float3>
            corridor.covers(dangerNode.worldPosition, coverSearchRadius) $(covers : array<NavCover>#) {
                for (cover in covers) {
                    let toDangerPosition = dangerNode.worldPosition - (cover.groundPositionLeft + cover.groundPositionRight) * 0.5
                    if (dot(cover.dir, normalize(float3(toDangerPosition.x, 0., toDangerPosition.z))) < cos(coverFacingAngle)) {
                        continue
                    }
                    if (cover.hasShootingPositionLeft) {
                        positions |> push(cover.shootingPositionLeft)
                    }
                    if (cover.hasShootingPositionRight) {
                        positions |> push(cover.shootingPositionRight)
                    }
                }
            }

            // the nearest one the danger node is visible from
            for (pos in positions) {
                if ((!found || length(horizontalOffset(pos)) < length(horizontalOffset(position))) && !isBlocked(pos + UP * EYE_HEIGHT, dangerEyePosition)) {
                    position = pos
                    found = true
                }
            }
        })
        return found
    }

    def routeToCoverPosition() : bool {
        // nothing to run to when already there
        var routed = length(horizontalOffset(coverPosition)) > coverReachDistance
        if (routed) {
            get(corridors, nodeId, $(var corridor : NavCorridor) {
                routed = corridor.findPath(nodeId.worldPosition, coverPosition) != PathResult.NoPath
            })
        }
        stuckPosition = nodeId.worldPosition
        stuckTimeout = 0.
        return routed
    }

    def stepToShootingPosition(var moveDir : float3&) : bool {
        trackProgress()
        var moving = false
        get(corridors, nodeId, $(var corridor : NavCorridor) {
            // stop on arrival or on a blocked way
            if (stuckTimeout >= stuckTime || !corridor.isValid() || !corridor.movePosition(nodeId.worldPosition) ||
                corridor.distanceToGoal(coverReachDistance * 2.) <= coverReachDistance) {
                return
            }

            let corners <- corridor.corners(2)
            let steerTo = length(corners) > 0 ? corners[0] : corridor.target
            moveDir = normalize(horizontalOffset(steerTo))
            moving = true
        })
        return moving
    }

    def private trackProgress() {
        // progress since the last cached position
        if (length(horizontalOffset(stuckPosition)) > stuckDistance) {
            stuckPosition = nodeId.worldPosition
            stuckTimeout = 0.
        } else {
            stuckTimeout += get_delta_time()
        }
    }

    def followRoute() : float3 {
        trackProgress()

        var moveDir = float3(0)
        get(corridors, nodeId, $(var corridor : NavCorridor) {
            let pos = nodeId.worldPosition

            // the corridor follows the character
            var routeReady = (corridor.isValid() && corridor.movePosition(pos) &&
                length(horizontalOffset(corridor.position)) < movement.getWidth())

            // rebuilding the route after a push
            if (!routeReady && corridor.isValid()) {
                routeReady = corridor.findPath(pos, corridor.target) != PathResult.NoPath
            }

            // another destination on arrival or on a blocked way
            if (stuckTimeout >= stuckTime || (routeReady && corridor.distanceToGoal(reachDistance * 2.) <= reachDistance)) {
                routeReady = pickDestination(corridor)
            }

            // nowhere to walk
            if (!routeReady) {
                return
            }

            // move by route
            let corners <- corridor.corners(2)
            let steerTo = length(corners) > 0 ? corners[0] : corridor.target
            let toCorner = horizontalOffset(steerTo)
            moveDir = normalize(toCorner)
        })
        return moveDir
    }

    def private pickDestination(var corridor : NavCorridor) : bool {
        stuckPosition = nodeId.worldPosition
        stuckTimeout = 0.

        // the farthest of a few random points
        var destination = nodeId.worldPosition
        var bestDistance = 0.
        navmesh_random_points_around_circle(NavCircleQuery(center = nodeId.worldPosition, radius = wanderRadius, count = 4)) $(points) {
            for (point in points) {
                let candidateDistance = length(horizontalOffset(point))
                if (candidateDistance > bestDistance) {
                    bestDistance = candidateDistance
                    destination = point
                }
            }
        }

        // nothing walkable around
        if (bestDistance < reachDistance) {
            corridor.reset()
            return false
        }

        return corridor.findPath(nodeId.worldPosition, destination) != PathResult.NoPath
    }

    def private horizontalOffset(to : float3) : float3 {
        return float3(to.x - nodeId.worldPosition.x, 0., to.z - nodeId.worldPosition.z)
    }
}
