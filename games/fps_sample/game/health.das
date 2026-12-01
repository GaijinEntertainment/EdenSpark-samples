require engine.core

class Health : Component {
    //! Hit points

    @hint = "Maximum hit points"
    maxHp : float = 100.

    @hint = "Current hit points"
    hp : float

    @hint = "Is the player dead"
    isDead : bool

    private hitDirection : float3 //! Direction of the shot that did the last damage, away from the shooter

    def override on_initialize() {
        hp = maxHp
    }

    def getHitDirection() : float3 {
        return hitDirection
    }

    def takeDamage(amount : float; direction : float3) {
        if (isDead) {
            return
        }

        hp = max(hp - amount, 0.)
        isDead = hp <= 0.
        hitDirection = direction
    }

    def revive() {
        hp = maxHp
        isDead = false
    }
}
