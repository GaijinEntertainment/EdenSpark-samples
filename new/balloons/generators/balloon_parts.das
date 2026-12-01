options gen2
module balloon_parts

require csg

// What the envelope and the basket share: the mouth of the envelope, where the cables of the basket end.

let MOUTH_Y = 4.6
let MOUTH_R = 1.8

def paint(a : Solid; c : float3) : Solid => a.rgb(c.x, c.y, c.z)
