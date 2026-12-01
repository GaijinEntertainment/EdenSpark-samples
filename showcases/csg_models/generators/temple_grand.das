options gen2
require csg
require engine.gen_geometry.mesh_structures
require math
require scene

// Ruined Ionic temple, painted and UV mapped

let COLS_X = 6
let COLS_Z = 11
let STEP = 3.2
let X0 = -float(COLS_X - 1) * STEP * 0.5
let Z0 = -float(COLS_Z - 1) * STEP * 0.5
let OV = 0.01
let SINK = 0.04
let G = 0.4
let SY = G + 1.2
let W = -2.0 * X0 + 2.4
let D = -2.0 * Z0 + 2.4
let R = 0.52
let R_TOP = 0.44
let BASE_H = 0.43
let SHAFT_H = 8.0
let T = BASE_H + SHAFT_H
let COL_H = T + 0.49
let E0 = SY + COL_H
let AX = -X0 + 0.5
let AZ = -Z0 + 0.5
let CX = AX + 0.6
let CZ = AZ + 0.6
let E_TOP = E0 + 2.55
let SLOPE = 15.0
let TAN = tan(SLOPE * PI / 180.0)
let RIDGE = E_TOP + 0.02 + CX * TAN

let MARBLE = float3(0.86, 0.83, 0.76)
let STONE = float3(0.66, 0.60, 0.49)
let JOINT = float3(0.42, 0.38, 0.31)
let EARTH = float3(0.30, 0.27, 0.19)
let PAVING = float3(0.58, 0.55, 0.48)
let BLUE = float3(0.05, 0.14, 0.42)
let OCHRE = float3(0.52, 0.16, 0.06)
let GOLD = float3(0.83, 0.58, 0.16)
let TILE = float3(0.52, 0.20, 0.09)
let TILE_COVER = float3(0.62, 0.27, 0.12)
let BRONZE = float3(0.30, 0.18, 0.08)
let BARK = float3(0.20, 0.12, 0.06)
let LEAVES = float3(0.05, 0.16, 0.06)

def paint(a : Solid; c : float3) : Solid => a.rgb(c.x, c.y, c.z)

def metal(a : Solid; c : float3) : Solid => a.rgb(c.x, c.y, c.z).mat(4)

def marble(a : Solid) : Solid => a.rgb_uncolored(MARBLE.x, MARBLE.y, MARBLE.z).mat_unset(2)

def h01(n : int) : float {
    var x = uint(n) * 747796405u + 2891336453u
    x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u
    x = (x >> 22u) ^ x
    return float(x >> 8u) / 16777216.0
}

def jitter(seed : int; j : float) : float3 {
    return (float3(h01(3 * seed), h01(3 * seed + 1), h01(3 * seed + 2)) - float3(0.5, 0.5, 0.5)) * 2.0 * j
}

def jag(seed : int; lo, hi : float3; j : float) : Solid {
    var pts : array<float3>
    for (i in range(27)) {
        if (i != 13) {
            let f = float3(float(i % 3), float((i / 3) % 3), float(i / 9)) * 0.5
            pts |> push(lo + (hi - lo) * f + jitter(seed * 32 + i, j))
        }
    }
    return convex(pts)
}

def rock(seed : int; size : float3) : Solid {
    var pts : array<float3>
    for (i in range(12)) {
        let a = 2.0 * PI * h01(seed * 40 + 3 * i)
        let b = acos(2.0 * h01(seed * 40 + 3 * i + 1) - 1.0)
        let r = 0.6 + 0.4 * h01(seed * 40 + 3 * i + 2)
        pts |> push(float3(sin(b) * cos(a) * size.x, cos(b) * size.y, sin(b) * sin(a) * size.z) * r)
    }
    return convex(pts)
}

def arc(var p : array<float2>; cx, cy, r, a0, a1 : float; n : int) {
    for (i in range(n + 1)) {
        let a = (a0 + (a1 - a0) * float(i) / float(n)) * PI / 180.0
        p |> push(float2(cx + r * cos(a), cy + r * sin(a)))
    }
}

def attic_base() : Solid {
    var p : array<float2>
    p |> push(float2(0.0, 0.14))
    arc(p, 0.60, 0.205, 0.065, -90.0, 90.0, 3)
    arc(p, 0.58, 0.31, 0.04, 270.0, 90.0, 3)
    arc(p, 0.56, 0.385, 0.035, -90.0, 90.0, 2)
    p |> push(float2(0.53, 0.42))
    p |> push(float2(0.53, 0.44))
    p |> push(float2(0.0, 0.44))
    let plinth = box(1.36, 0.15 + OV, 1.36).at(0.0, 0.07, 0.0).uv_box(1.0)
    return plinth | revolve(p, seg = 20).uv_cyl(1.0).uv_scale(3.8, 1.0)
}

def shaft() : Solid {
    let s = cone(R, R_TOP, SHAFT_H, seg = 40).at(0.0, BASE_H + 0.5 * SHAFT_H, 0.0)
    let tilt = atan((R - R_TOP) / SHAFT_H) * 180.0 / PI
    let fluted = s - capsule(0.055, SHAFT_H - 0.5, seg = 4).rot_z(tilt).at(0.5 * (R + R_TOP), BASE_H + 0.5 * SHAFT_H, 0.0).radial(20)
    return fluted.uv_cyl(1.0).uv_scale(PI * (R + R_TOP), 1.0)
}

def volute_roll() : Solid {
    var roll = cylinder(0.24, 0.92, seg = 16).rot_x(90.0)
    var band : array<float2>
    for (i in range(21)) {
        let a = (90.0 - 36.0 * float(i)) * PI / 180.0
        let r = 0.2 * pow(0.35, float(i) / 20.0)
        band |> push(float2(r * cos(a), r * sin(a)))
    }
    for (i in range(21)) {
        let a = (90.0 - 36.0 * float(20 - i)) * PI / 180.0
        let r = 0.2 * pow(0.35, float(20 - i) / 20.0) - 0.025
        band |> push(float2(r * cos(a), r * sin(a)))
    }
    let spiral = paint(extrude(band, 0.03).rot_x(-90.0).at(0.0, 0.0, 0.46), BLUE)
    roll |= spiral | spiral.mirror_z()
    roll |= metal(cylinder(0.05, 0.96, seg = 8).rot_x(90.0), GOLD)
    return roll.at(0.62, T + 0.2, 0.0)
}

def capital() : Solid {
    var cap = cylinder(R_TOP + 0.04, 0.22, seg = 20).at(0.0, T + 0.09, 0.0)
    cap |= torus(R_TOP + 0.06, 0.09, seg = 20, segMinor = 5).at(0.0, T + 0.1, 0.0)
    var canalis = box(1.24, 0.24, 0.88).at(0.0, T + 0.3, 0.0)
    canalis -= paint(cylinder(0.05, 1.3, seg = 6).rot_z(90.0).at(0.0, T + 0.3, 0.45).sym_z(), BLUE)
    cap |= canalis
    let roll = volute_roll()
    cap |= roll | roll.mirror_x()
    return (cap | box(1.0, 0.1, 1.0).at(0.0, T + 0.44, 0.0)).uv_box(1.0)
}

def column() : Solid => attic_base() | shaft() | capital()

def broken_column(h, tilt : float; seed : int) : Solid {
    var cutter = box(3.0, 12.0, 3.0).at(0.0, h + 6.0, 0.0).rot_z(tilt)
    cutter |= rock(seed, float3(0.45, 0.3, 0.45)).at(0.35, h + 0.05, 0.12)
    cutter |= rock(seed + 50, float3(0.3, 0.25, 0.3)).at(-0.3, h - 0.05, -0.25)
    return (attic_base() | shaft()) - cutter.uv_box(1.0)
}

def peristyle() : Solid {
    let c = column()
    let front = c.at(X0, SY, -Z0).linear(COLS_X, float3(STEP, 0.0, 0.0))
    let back = c.at(X0, SY, Z0).linear(COLS_X - 2, float3(STEP, 0.0, 0.0))
    let s = c.rot_y(90.0)
    let left = s.at(X0, SY, Z0 + STEP).linear(COLS_Z - 2, float3(0.0, 0.0, STEP))
    let right = s.at(-X0, SY, Z0 + 2.0 * STEP).linear(COLS_Z - 3, float3(0.0, 0.0, STEP))
    let inAntis = c.at(-1.47, SY, 12.0).sym_x()
    var p = front | back | left | right | inAntis | inAntis.mirror_z()
    p |= broken_column(2.6, 4.0, 11).at(-X0, SY, Z0) | broken_column(6.2, -3.0, 12).at(-X0 - STEP, SY, Z0)
    return p | broken_column(4.8, 6.0, 13).rot_y(90.0).at(-X0, SY, Z0 + STEP)
}

struct Pose {
    h : float
    hip : float
    legR : float2
    legL : float2
    armR : float3
    armL : float3
    splay : float = 3.0
}

struct Joints {
    u : float
    lift : float
    sR : float3
    sL : float3
    eR : float3
    eL : float3
    wR : float3
    wL : float3
    hR : float3
    hL : float3
    kR : float3
    kL : float3
    aR : float3
    aL : float3
}

def flipx(v : float3) : float3 => float3(-v.x, v.y, v.z)

def dirv(fwd, side : float) : float3 {
    let f = fwd * PI / 180.0
    let s = side * PI / 180.0
    return float3(sin(s), -cos(f) * cos(s), sin(f) * cos(s))
}

def rotz(v : float3; deg : float) : float3 {
    let a = deg * PI / 180.0
    return float3(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a), v.z)
}

def limb(a, b : float3; ra, rb : float; seg : int) : Solid {
    let d = b - a
    let len = length(d)
    let dir = d / len
    let c = cone(ra, rb, len, seg = seg).at(0.0, 0.5 * len, 0.0)
    let axis = cross(float3(0.0, 1.0, 0.0), dir)
    let s = length(axis)
    if (s < 1e-5) {
        return (dir.y > 0.0 ? c : c.rot_x(180.0)).at(a)
    }
    return c.rot(axis / s, atan2(s, dir.y) * 180.0 / PI).at(a)
}

def ball(c : float3; r : float; seg : int) : Solid => sphere(r, seg = seg).at(c)

def joints(p : Pose) : Joints {
    var j : Joints
    let u = p.h / 7.5
    j.u = u
    let shoulder = float3(0.0, 6.0 * u, 0.0)
    let pelvis = float3(0.0, 4.0 * u, 0.0)
    j.sR = shoulder + rotz(float3(0.95 * u, 0.0, 0.0), -0.6 * p.hip)
    j.sL = shoulder + rotz(float3(-0.95 * u, 0.0, 0.0), -0.6 * p.hip)
    j.hR = pelvis + rotz(float3(0.45 * u, 0.0, 0.0), p.hip)
    j.hL = pelvis + rotz(float3(-0.45 * u, 0.0, 0.0), p.hip)
    j.kR = j.hR + dirv(p.legR.x, p.splay) * (1.85 * u)
    j.aR = j.kR + dirv(p.legR.x - p.legR.y, p.splay) * (1.75 * u)
    j.kL = j.hL + flipx(dirv(p.legL.x, p.splay)) * (1.85 * u)
    j.aL = j.kL + flipx(dirv(p.legL.x - p.legL.y, p.splay)) * (1.75 * u)
    j.eR = j.sR + dirv(p.armR.x, p.armR.y) * (1.45 * u)
    j.wR = j.eR + dirv(p.armR.x + p.armR.z, p.armR.y) * (1.2 * u)
    j.eL = j.sL + flipx(dirv(p.armL.x, p.armL.y)) * (1.45 * u)
    j.wL = j.eL + flipx(dirv(p.armL.x + p.armL.z, p.armL.y)) * (1.2 * u)
    j.lift = min(min(j.aR.y, j.aL.y) - 0.23 * u, min(j.kR.y, j.kL.y) - 0.21 * u)
    return j
}

def arm(s, e, w : float3; u : float; seg : int) : Solid {
    let tip = w + normalize(w - e) * (0.55 * u)
    var a = ball(s, 0.27 * u, seg) | limb(s, e, 0.24 * u, 0.17 * u, seg) | ball(e, 0.185 * u, seg)
    return a | limb(e, w, 0.16 * u, 0.115 * u, seg) | ball(w, 0.125 * u, seg) | limb(w, tip, 0.11 * u, 0.06 * u, seg)
}

def leg(h, k, a : float3; u : float; seg : int) : Solid {
    let heel = a + float3(0.0, -0.1, -0.1) * u
    let toe = a + float3(0.0, -0.14, 0.8) * u
    var l = ball(h, 0.43 * u, seg) | limb(h, k, 0.42 * u, 0.25 * u, seg) | ball(k, 0.265 * u, seg)
    l |= limb(k, a, 0.235 * u, 0.14 * u, seg) | ball(a, 0.155 * u, seg) | ball(heel, 0.135 * u, seg)
    return l | limb(heel, toe, 0.13 * u, 0.08 * u, seg) | ball(toe, 0.085 * u, seg)
}

def body(p : Pose; j : Joints; seg : int) : Solid {
    let u = j.u
    var s = ellipsoid(0.85 * u, 0.72 * u, 0.5 * u, seg = seg).at(0.0, 5.35 * u, 0.04 * u)
    s |= ellipsoid(0.62 * u, 0.5 * u, 0.42 * u, seg = seg).at(0.0, 4.62 * u, 0.0)
    s |= ellipsoid(0.78 * u, 0.55 * u, 0.5 * u, seg = seg).rot_z(p.hip).at(0.0, 4.05 * u, 0.0)
    s |= limb(float3(0.0, 5.8 * u, 0.0), float3(0.0, 6.62 * u, 0.04 * u), 0.22 * u, 0.17 * u, seg)
    s |= ellipsoid(0.37 * u, 0.5 * u, 0.43 * u, seg = seg).at(0.0, 7.0 * u, 0.06 * u)
    s |= ball(float3(0.0, 7.05 * u, -0.38 * u), 0.2 * u, seg)
    s |= arm(j.sR, j.eR, j.wR, u, seg) | arm(j.sL, j.eL, j.wL, u, seg)
    let neck = float3(0.0, 6.0 * u, 0.0)
    s |= ball(neck + (j.sR - neck) * 0.7, 0.3 * u, seg) | ball(neck + (j.sL - neck) * 0.7, 0.3 * u, seg)
    s |= leg(j.hR, j.kR, j.aR, u, seg) | leg(j.hL, j.kL, j.aL, u, seg)
    return s.smooth()
}

def skirt(u, top, hemY, rTop, rHem : float; folds, seed, seg : int) : Solid {
    var s = cone(rHem, rTop, top - hemY, seg = 2 * seg).at(0.0, 0.5 * (top + hemY), 0.0).scale(1.0, 1.0, 0.8)
    for (i in range(folds)) {
        let a = PI * (-0.45 + 0.9 * (float(i) + 0.4 * h01(seed + i)) / float(folds))
        let up = float3(rTop * sin(a), top, 0.8 * rTop * cos(a))
        let dn = float3(rHem * sin(a), hemY, 0.8 * rHem * cos(a))
        s |= tube([dn + (up - dn) * 0.04, dn + (up - dn) * 0.92], (0.045 + 0.02 * h01(seed + 20 + i)) * u, seg = 6)
    }
    return s.smooth()
}

// a sash on the front of body()'s chest ellipsoid, from the upper left down to the waist at 4.96 u
def chest_sash(u : float) : Solid {
    var path : array<float3>
    for (i in range(9)) {
        let x = -0.62 + 1.22 * float(i) / 8.0
        let y = 5.72 - 0.76 * float(i) / 8.0
        let e = 1.0 - (x / 0.85) * (x / 0.85) - ((y - 5.35) / 0.72) * ((y - 5.35) / 0.72)
        path |> push(float3(x, y, 0.04 + 0.5 * sqrt(e) - 0.025) * u)
    }
    return tube(path, 0.06 * u, seg = 6).smooth()
}

def helmet(u : float; seg : int) : Solid {
    var cap = ellipsoid(0.43 * u, 0.47 * u, 0.5 * u, seg = seg).at(0.0, 7.1 * u, 0.02 * u).cut_below(6.9 * u)
    cap |= ellipsoid(0.07 * u, 0.24 * u, 0.62 * u, seg = seg).at(0.0, 7.62 * u, -0.05 * u)
    return (cap | limb(float3(0.0, 6.95 * u, -0.38 * u), float3(0.0, 6.6 * u, -0.45 * u), 0.3 * u, 0.22 * u, seg)).smooth()
}

def shield(r : float) : Solid {
    let disc = metal(cylinder(r, 0.05 * r, seg = 24) | torus(r, 0.05 * r, seg = 24, segMinor = 6), BRONZE)
    return disc | metal(ellipsoid(0.24 * r, 0.12 * r, 0.24 * r, seg = 12).at(0.0, 0.035 * r, 0.0), GOLD)
}

def spear(base, top : float3; r : float) : Solid {
    let head = metal(limb(top - float3(0.0, r, 0.0), top + float3(0.0, 12.0 * r, 0.0), 2.4 * r, 0.2 * r, 8), GOLD)
    return metal(limb(base, top, r, 0.9 * r, 8), BRONZE) | head
}

def robed(p : Pose; seed, seg : int) : Solid {
    let j = joints(p)
    let u = j.u
    let low = min(j.aR.y, j.aL.y)
    var s = body(p, j, seg) | skirt(u, 4.7 * u, low + 0.2 * u, 0.66 * u, 1.1 * u, 9, seed, seg)
    s |= skirt(u, 5.0 * u, 3.6 * u, 0.74 * u, 0.98 * u, 6, seed + 30, seg) | chest_sash(u)
    return s.at(0.0, -j.lift, 0.0)
}

def athena() : Solid {
    let p = Pose(h = 2.1, hip = 5.0, legR = float2(2.0, 0.0), legL = float2(14.0, 26.0), armR = float3(60.0, 35.0, 75.0),
                 armL = float3(8.0, 24.0, 22.0))
    let j = joints(p)
    let u = j.u
    let low = min(j.aR.y, j.aL.y)
    var s = body(p, j, 12) | skirt(u, 4.7 * u, low + 0.18 * u, 0.66 * u, 1.12 * u, 11, 440, 12)
    s |= skirt(u, 5.0 * u, 3.6 * u, 0.74 * u, 0.98 * u, 7, 470, 12) | chest_sash(u)
    s = metal(s, BRONZE) | metal(helmet(u, 12), GOLD)
    let grip = j.wR + normalize(j.wR - j.eR) * (0.25 * u)   // the middle of arm()'s hand, which runs on past the wrist
    s |= spear(float3(grip.x, j.lift - 0.02, grip.z), float3(grip.x, j.wR.y + 2.6 * u, grip.z), 0.012)
    let r = 1.65 * u
    s |= shield(r).rot_z(90.0).rot_y(-25.0).at(j.wL.x - 0.25 * u, j.lift + r - 0.03, j.wL.z + 0.35 * u)
    return s.at(0.0, -j.lift, 0.0)
}

def seated(h, turn : float; arm : float3; staff : bool; seg : int) : Solid {
    let p = Pose(h = h, hip = 0.0, legR = float2(88.0, 90.0), legL = float2(80.0, 82.0), armR = arm, armL = float3(40.0, 12.0, 55.0))
    let j = joints(p)
    let u = j.u
    let knees = 0.5 * (j.kR + j.kL)
    let feet = 0.5 * (j.aR + j.aL)
    var s = body(p, j, seg) | chest_sash(u)
    let lap = float3(0.0, knees.y + 0.12 * u, 0.5 * knees.z)
    s |= ellipsoid(0.86 * u, 0.36 * u, 1.18 * u, seg = seg).at(lap).smooth()
    let shins = cone(0.82 * u, 0.72 * u, knees.y - feet.y - 0.1 * u, seg = 2 * seg)
    s |= shins.at(knees.x, 0.5 * (knees.y + feet.y) + 0.12 * u, knees.z + 0.1 * u).smooth()
    // the folds lie on the lap ellipsoid's top, from inside the hips out toward the knees
    for (i in range(5)) {
        var path : array<float3>
        for (k in range(6)) {
            let x = (float(i) - 2.0) * (0.25 + 0.006 * float(k)) * u
            let z = (0.4 + 0.26 * float(k)) * u
            let e = 1.0 - (x / (0.86 * u)) * (x / (0.86 * u)) - ((z - lap.z) / (1.18 * u)) * ((z - lap.z) / (1.18 * u))
            path |> push(float3(x, lap.y + 0.36 * u * sqrt(e) - 0.02 * u, z))
        }
        s |= tube(path, 0.05 * u, seg = 6).smooth()
    }
    s |= box(2.3 * u, 2.4 * u, 1.9 * u).at(0.0, j.lift + 0.9 * u, -0.35 * u)
    s |= box(2.3 * u, 3.3 * u, 0.3 * u).at(0.0, j.lift + 3.2 * u, -1.25 * u)
    if (staff) {
        let grip = j.wR + normalize(j.wR - j.eR) * (0.25 * u)
        s |= metal(limb(float3(grip.x, j.lift - 0.02, grip.z), float3(grip.x, j.wR.y + 1.1 * u, grip.z), 0.06 * u, 0.05 * u, 8), GOLD)
    }
    return s.at(0.0, -j.lift, 0.0).rot_y(turn)
}

def kneeling(h, turn : float; seg : int) : Solid {
    let p = Pose(h = h, hip = 2.0, legR = float2(86.0, 92.0), legL = float2(-8.0, 100.0), armR = float3(140.0, 30.0, 35.0),
                 armL = float3(55.0, 20.0, 60.0))
    let j = joints(p)
    let u = j.u
    var s = body(p, j, seg) | metal(helmet(u, seg), GOLD)
    let tip = j.wL + normalize(j.wL - j.eL) * (0.55 * u)   // arm()'s hand ends here, inside the shield's back
    s |= shield(1.35 * u).rot_x(90.0).at(j.wL.x - 0.1 * u, j.wL.y, tip.z + 0.02 * u)
    return s.at(0.0, -j.lift, 0.0).rot_y(turn)
}

def reclining(h : float; seed, seg : int) : Solid {
    let p = Pose(h = h, hip = 0.0, legR = float2(82.0, 6.0), legL = float2(74.0, 20.0), armR = float3(55.0, 18.0, 45.0),
                 armL = float3(-40.0, 30.0, 15.0))
    let j = joints(p)
    let u = j.u
    let s = body(p, j, seg) | skirt(u, 4.6 * u, j.kR.y, 0.66 * u, 0.9 * u, 5, seed, seg)
    return s.at(0.0, -j.lift, 0.0).rot_x(-26.0).at(0.0, 0.1 * u, 0.0).rot_y(90.0)
}

def relief_body(p : Pose; j : Joints) : Solid {
    let u = j.u
    let toeR = j.aR + float3(0.0, -0.12, 0.8) * u
    let toeL = j.aL + float3(0.0, -0.12, 0.8) * u
    var s = ellipsoid(0.82 * u, 0.7 * u, 0.48 * u, seg = 8).at(0.0, 5.35 * u, 0.04 * u)
    s |= ellipsoid(0.74 * u, 0.62 * u, 0.46 * u, seg = 8).rot_z(p.hip).at(0.0, 4.25 * u, 0.0)
    s |= ellipsoid(0.63 * u, 0.55 * u, 0.42 * u, seg = 8).at(0.0, 4.75 * u, 0.02 * u)
    s |= ellipsoid(0.36 * u, 0.48 * u, 0.42 * u, seg = 8).at(0.0, 7.0 * u, 0.06 * u)
    s |= cylinder(0.21 * u, 0.9 * u, seg = 6).at(0.0, 6.3 * u, 0.0)
    s |= tube([j.sR, j.eR, j.wR, j.wR + normalize(j.wR - j.eR) * (0.5 * u)], 0.14 * u, seg = 6)
    s |= tube([j.sL, j.eL, j.wL, j.wL + normalize(j.wL - j.eL) * (0.5 * u)], 0.14 * u, seg = 6)
    s |= tube([j.hR, j.kR, j.aR, toeR], 0.2 * u, seg = 6) | tube([j.hL, j.kL, j.aL, toeL], 0.2 * u, seg = 6)
    return s.smooth()
}

def walker(seed : int) : Solid {
    let stride = 16.0 + 12.0 * h01(seed + 1)
    let swing = 12.0 + 18.0 * h01(seed + 2)
    let kind = seed % 3
    let armL = kind == 1 ? float3(22.0, 4.0, 30.0) : float3(swing, 4.0, 35.0)
    let armR = kind == 2 ? float3(80.0, 4.0, 15.0) : float3(-swing, 4.0, 15.0)
    let p = Pose(h = 0.74 + 0.06 * h01(seed), hip = 4.0 * (h01(seed + 3) - 0.5), legR = float2(stride, 8.0),
                 legL = float2(-stride, 22.0 + 10.0 * h01(seed + 4)), armR = armR, armL = armL)
    let j = joints(p)
    var s = relief_body(p, j)
    if (h01(seed + 5) > 0.5) {
        s |= ellipsoid(0.9 * j.u, 1.15 * j.u, 0.58 * j.u, seg = 10).at(0.0, 4.55 * j.u, 0.02 * j.u).smooth()
    }
    if (kind == 1) {
        s |= ellipsoid(0.3 * j.u, 0.42 * j.u, 0.3 * j.u, seg = 8).at(j.wL + float3(0.0, -0.5, 0.12) * j.u)
    }
    return s.at(0.0, -j.lift, 0.0)
}

def horse(seed : int) : Solid {
    var h = ellipsoid(0.22, 0.27, 0.64, seg = 10).at(0.0, 0.78, 0.0)
    h |= ellipsoid(0.12, 0.3, 0.15, seg = 8).rot_x(35.0).at(0.0, 1.08, 0.72)
    h |= ellipsoid(0.075, 0.1, 0.24, seg = 8).rot_x(40.0).at(0.0, 1.2, 1.0)
    h |= tube([float3(0.03, 1.36, 0.86), float3(0.04, 1.46, 0.84)], 0.022, seg = 5).sym_x()
    h |= tube([float3(0.0, 0.9, -0.62), float3(0.0, 0.72, -0.8), float3(0.0, 0.42, -0.86)], 0.045, seg = 6)
    let up = h01(seed + 11) > 0.4
    let kneeF = up ? float3(0.09, 0.5, 0.8) : float3(0.09, 0.33, 0.56)
    let hoofF = up ? float3(0.09, 0.3, 0.7) : float3(0.09, 0.03, 0.52)
    h |= tube([float3(0.09, 0.66, 0.5), kneeF, hoofF], 0.05, seg = 6)
    h |= tube([float3(-0.09, 0.66, 0.48), float3(-0.09, 0.33, 0.44), float3(-0.09, 0.03, 0.4)], 0.05, seg = 6)
    for (i in range(2)) {
        let x = i == 0 ? 0.1 : -0.1
        h |= tube([float3(x, 0.7, -0.45), float3(x, 0.36, -0.6 + 0.08 * float(i)), float3(x, 0.03, -0.5 + 0.12 * float(i))], 0.055,
                  seg = 6)
    }
    return h.smooth()
}

def rider(seed : int) : Solid {
    let p = Pose(h = 1.15, hip = 0.0, legR = float2(40.0, 70.0), legL = float2(44.0, 75.0), armR = float3(55.0, 6.0, 50.0),
                 armL = float3(58.0, 6.0, 45.0), splay = 35.0)
    let man = relief_body(p, joints(p))
    return horse(seed) | man.at(0.0, 0.43, -0.05)
}

def relief_seated(turn : float) : Solid {
    let p = Pose(h = 0.82, hip = 0.0, legR = float2(88.0, 90.0), legL = float2(80.0, 82.0), armR = float3(30.0, 10.0, 60.0),
                 armL = float3(40.0, 12.0, 55.0))
    let j = joints(p)
    let stool = box(1.7 * j.u, 2.25 * j.u, 1.7 * j.u).rot_y(45.0).at(0.0, j.lift + 0.825 * j.u, -0.2 * j.u)
    return (relief_body(p, j) | stool).at(0.0, -j.lift, 0.0).rot_y(turn)
}

def frieze() : Solid {
    var f = paint(box(2.0 * AX - 0.08, 0.9, 2.0 * AZ - 0.08).at(0.0, E0 + 1.47, 0.0), BLUE)
    var front = empty()
    for (i in range(8)) {
        let x = -7.6 + 0.9 * float(i)
        front |= walker(100 + i).rot_y(90.0).at(x, 0.0, 0.0) | walker(120 + i).rot_y(-90.0).at(-x, 0.0, 0.0)
    }
    front |= relief_seated(90.0).at(-0.42, 0.0, 0.0) | relief_seated(-90.0).at(0.42, 0.0, 0.0)
    var side = empty()
    for (i in range(10)) {
        let z = -15.6 + 3.2 * float(i)
        side |= rider(200 + 2 * i).scale(0.515).at(0.0, 0.0, z) | rider(201 + 2 * i).scale(0.515).at(0.0, 0.0, z + 1.3)
        side |= walker(240 + i).at(0.0, 0.0, z + 2.45)
    }
    let ledge = E0 + 1.02
    front = front.at(0.0, ledge, AZ + 0.12)
    side = side.at(AX + 0.12, ledge, 0.0)
    let gold = metal(front.sym_z() | side.sym_x(), GOLD)
    return f | gold
}

def entablature() : Solid {
    var e = box(2.0 * AX - 0.12, 0.3 + OV, 2.0 * AZ - 0.12).at(0.0, E0 + 0.145, 0.0)
    let coffers = box(0.7, 0.3, 0.7).at(-6.75, E0 + 0.05, -14.85).linear(16, float3(0.9, 0.0, 0.0)).linear(34, float3(0.0, 0.0, 0.9))
    e -= coffers - box(10.9, 1.0, 27.0).at(0.0, E0, 0.0)
    e |= box(2.0 * AX - 0.06, 0.32, 2.0 * AZ - 0.06).at(0.0, E0 + 0.45, 0.0)
    e |= box(2.0 * AX, 0.34, 2.0 * AZ).at(0.0, E0 + 0.77, 0.0)
    e |= paint(box(2.0 * AX + 0.3, 0.1, 2.0 * AZ + 0.3).at(0.0, E0 + 0.98, 0.0), OCHRE)
    e |= frieze()
    e |= box(2.0 * AX + 0.12, 0.2, 2.0 * AZ + 0.12).at(0.0, E0 + 2.01, 0.0)
    let dent = box(0.12, 0.175, 0.16)
    let front = dent.at(-8.4, E0 + 2.0175, AZ + 0.12).linear(71, float3(0.24, 0.0, 0.0))
    let side = dent.at(AX + 0.12, E0 + 2.0175, -16.44).linear(138, float3(0.0, 0.0, 0.24))
    e |= front.sym_z() | side.sym_x()
    e |= box(2.0 * CX, 0.45, 2.0 * CZ).at(0.0, E0 + 2.325, 0.0)
    let hollow = paint(box(2.0 * AX - 2.6, E_TOP - E0 - 0.5, 2.0 * AZ - 2.6).at(0.0, 0.5 * (E_TOP + E0) + 0.35, 0.0), JOINT)
    return (e - hollow).uv_box(1.0)
}

def chevron(lo, thick, half : float) : array<float2> {
    let end = lo - (half - CX) * TAN
    return <- [float2(-half, end), float2(0.0, lo + CX * TAN), float2(half, end), float2(half, end + thick),
               float2(0.0, lo + CX * TAN + thick), float2(-half, end + thick)]
}

def gable(h : float) : Solid => extrude(chevron(E_TOP - 0.02, 0.55, CX + 0.04), h).rot_x(-90.0)

def palmette(s : float) : Solid {
    let leaf = ellipsoid(0.06, 0.32, 0.04, seg = 8).at(0.0, 0.28, 0.0)
    var p = leaf | leaf.rot_z(20.0).sym_x() | leaf.rot_z(40.0).sym_x() | leaf.rot_z(62.0).sym_x()
    p |= torus(0.09, 0.025, seg = 12, segMinor = 6).rot_x(90.0).at(0.12, 0.06, 0.0).sym_x()
    return metal(p | cylinder(0.12, 0.1, seg = 12), GOLD).scale(s)
}

def pediment_figures() : Solid {
    var f = seated(1.85, 14.0, float3(160.0, 25.0, 10.0), true, 10).at(-1.0, 0.0, -0.24)
    f |= seated(1.75, -14.0, float3(35.0, 12.0, 95.0), false, 10).at(1.0, 0.0, -0.24)
    let stand = Pose(h = 1.62, hip = 4.0, legR = float2(2.0, 0.0), legL = float2(-12.0, 18.0), armR = float3(35.0, 15.0, 50.0),
                     armL = float3(-8.0, 12.0, 20.0))
    f |= robed(stand, 541, 10).rot_y(-25.0).at(-2.75, 0.0, 0.0) | robed(stand, 560, 10).mirror_x().rot_y(25.0).at(2.75, 0.0, 0.0)
    f |= kneeling(1.45, 60.0, 10).at(-4.45, 0.0, 0.0) | kneeling(1.45, -60.0, 10).at(4.45, 0.0, 0.0)
    let lying = reclining(1.3, 620, 10)
    f |= lying.at(6.0, 0.0, 0.0) | lying.mirror_x().at(-6.0, 0.0, 0.0)
    return f.at(0.0, E_TOP - 0.012, AZ + 0.29)
}

def pediments() : Solid {
    let tri = [float2(-CX + 0.1, E_TOP - OV), float2(CX - 0.1, E_TOP - OV), float2(0.0, RIDGE + 0.2)]
    var p = paint(extrude(tri, 0.25).rot_x(-90.0).at(0.0, 0.0, AZ - 0.165), BLUE)
    p |= gable(CZ - AZ + 0.34).at(0.0, 0.0, 0.5 * (CZ + AZ) - 0.13)
    let sima = extrude(chevron(E_TOP + 0.51, 0.3, CX + 0.08), CZ - AZ + 0.33).rot_x(-90.0)
    p |= paint(sima.at(0.0, 0.0, 0.5 * (CZ + AZ) - 0.085), OCHRE)
    p |= pediment_figures()
    p |= palmette(1.6).at(0.0, RIDGE + 0.8, CZ - 0.2)
    p |= palmette(1.0).at(CX - 0.3, E_TOP + 0.8, CZ - 0.2).sym_x()
    return (p | p.mirror_z()).uv_box(1.0)
}

def roof() : Solid {
    let ye = E_TOP + 0.02 - 0.15 * TAN
    let prof = [float2(-CX - 0.15, ye - 0.06), float2(CX + 0.15, ye - 0.06), float2(CX + 0.15, ye), float2(0.0, RIDGE),
                float2(-CX - 0.15, ye)]
    let attic = [float2(0.336 - CX, E_TOP - 0.2), float2(CX - 0.336, E_TOP - 0.2), float2(0.0, RIDGE - 0.31)]
    var r = paint(extrude(prof, 2.0 * CZ - 1.6).rot_x(-90.0), TILE) - paint(extrude(attic, 2.0 * CZ - 2.4).rot_x(-90.0), BARK)
    r = r.uv_box(1.0)
    let len = (CX + 0.15) / cos(SLOPE * PI / 180.0)
    let xm = 0.5 * (CX + 0.15)
    let tile = cylinder(0.08, len, seg = 8).uv_cyl(1.0).uv_scale(0.5, 1.0)
    let cover = paint(tile.rot_z(90.0 - SLOPE).at(xm, RIDGE - xm * TAN + 0.012, -15.9), TILE_COVER)
    let missing = jag(20, float3(3.0, RIDGE - 2.2, 9.0), float3(6.6, RIDGE + 0.3, 12.4), 0.5)
    r |= cover.linear(54, float3(0.0, 0.0, 0.6)).sym_x() - paint(missing, TILE_COVER).uv_box(1.0)
    r |= paint(cylinder(0.14, 2.0 * CZ - 1.7, seg = 12).uv_cyl(1.0).uv_scale(0.88, 1.0).rot_x(90.0).at(0.0, RIDGE, 0.0), TILE_COVER)
    let antefix = metal(cylinder(0.13, 0.04, seg = 12).rot_z(90.0).cut_below(0.0), GOLD).uv_box(1.0)
    return r | antefix.at(CX + 0.155, ye - 0.02, -15.9).linear(54, float3(0.0, 0.0, 0.6)).sym_x()
}

def cella() : Solid {
    let h = E0 + 0.5 - SY
    var c = box(10.4, h + OV, 25.2).at(0.0, SY - OV + 0.5 * (h + OV), 0.0)
    let ring = paint(box(10.46, 0.03, 25.26) - box(10.34, 0.05, 25.14), JOINT)
    c -= ring.at(0.0, SY + 0.6, 0.0).linear(14, float3(0.0, 0.6, 0.0))
    c -= box(8.8, h + 0.2, 3.3).at(0.0, SY + 0.5 * h, 11.05).sym_z()
    c -= paint(box(8.8, COL_H - 0.25, 17.2).at(0.0, SY - 0.05 + 0.5 * (COL_H - 0.25), 0.0), JOINT)
    c -= metal(box(3.0, 6.0, 0.6).at(0.0, SY + 3.15, 9.4), BRONZE)
    let panel = box(0.55, 0.9, 0.08).at(-1.05, SY + 0.85, 9.1).linear(4, float3(0.7, 0.0, 0.0))
    c -= metal(panel.linear(5, float3(0.0, 1.1, 0.0)) | box(0.04, 5.9, 0.08).at(0.0, SY + 3.15, 9.1), BRONZE)
    c |= metal(torus(0.12, 0.02, seg = 16, segMinor = 4).rot_x(90.0).at(0.35, SY + 2.5, 9.11).sym_x(), GOLD)
    c |= box(0.35, 6.53, 0.16).at(1.695, SY - OV + 3.265, 9.46).sym_x()
    c |= box(3.74, 0.45, 0.16).at(0.0, SY + 6.17 + 0.225, 9.46)
    c |= box(4.4, 0.2, 0.36).at(0.0, SY + 6.95, 9.56)
    c |= box(0.2, 0.5, 0.3).at(2.0, SY + 6.61, 9.53).sym_x()
    let anta = box(1.0, h - 0.2, 0.3).at(4.8, SY + 0.5 * h - 0.1, 12.65)
    let antaEnds = box(1.2, 0.35, 0.5).at(4.8, SY + 0.17, 12.6) | box(1.2, 0.4, 0.5).at(4.8, E0 - 0.2, 12.6)
    c |= (anta | antaEnds).sym_x().sym_z()
    let pilaster = box(0.24, COL_H, 0.6).at(5.27, SY + 0.5 * COL_H, -9.6) | box(0.32, 0.35, 0.8).at(5.35, SY + 0.17, -9.6)
    let pil = pilaster | box(0.28, 0.4, 0.8).at(5.33, E0 - 0.2, -9.6)
    return (c | pil.linear(7, float3(0.0, 0.0, 3.2)).sym_x()).uv_box(1.0)
}

def crepidoma() : Solid {
    var s = box(W + 2.4, 0.4 + SINK, D + 2.4).at(0.0, G + 0.2 - 0.5 * SINK, 0.0)
    s |= box(W + 1.2, 0.4 + OV, D + 1.2).at(0.0, G + 0.595, 0.0)
    s |= box(W, 0.4 + OV, D).at(0.0, SY - 0.205, 0.0)
    s = paint(s, STONE)
    for (k in range(3)) {
        let half = float3(W + 2.4 - 1.2 * float(k), 0.0, D + 2.4 - 1.2 * float(k)) * 0.5
        let y = G + 0.2 + 0.4 * float(k)
        let nx = int((2.0 * half.x - 0.6) / 1.2)
        let nz = int((2.0 * half.z - 0.6) / 1.2)
        let jx = paint(box(0.03, 0.36, 0.06).at(-0.6 * float(nx - 1), y, half.z).linear(nx, float3(1.2, 0.0, 0.0)), JOINT)
        let jz = paint(box(0.06, 0.36, 0.03).at(half.x, y, -0.6 * float(nz - 1)).linear(nz, float3(0.0, 0.0, 1.2)), JOINT)
        s -= jx.sym_z() | jz.sym_x()
    }
    for (i in range(10)) {
        let half = float3(W + 2.4 - 1.2 * float(i % 3), 0.0, D + 2.4 - 1.2 * float(i % 3)) * 0.5
        let top = G + 0.4 + 0.4 * float(i % 3)
        let t = h01(500 + i)
        let chip = rock(30 + i, float3(0.3, 0.2, 0.3) * (0.7 + 0.6 * h01(520 + i)))
        let side = i % 2 == 0 ? 1.0 : -1.0
        let front = float3(side * (3.2 + t * (half.x - 3.8)), top, half.z)
        s -= paint(chip.at(i < 6 ? front : float3(half.x, top, -half.z + 0.6 + t * (2.0 * half.z - 1.2))), STONE)
    }
    let zf = D * 0.5 + 6.5
    let zb = D * 0.5 - 0.3
    let ramp = convex([float3(-2.4, G - SINK, zf), float3(2.4, G - SINK, zf), float3(-2.4, SY - OV, D * 0.5),
                       float3(2.4, SY - OV, D * 0.5), float3(-2.4, SY - OV, zb), float3(2.4, SY - OV, zb),
                       float3(-2.4, G - SINK, zb), float3(2.4, G - SINK, zb)])
    return (s | paint(ramp, STONE)).uv_box(1.0)
}

def ground() : Solid {
    let earth = paint(box(36.0, 0.3, 62.0).at(0.0, 0.15, 5.0), EARTH)
    var court = paint(box(30.0, 0.14, 56.0).at(0.0, G - 0.07, 5.0), PAVING)
    let jx = box(0.05, SINK, 54.0).at(-14.0, G, 5.0).linear(15, float3(2.0, 0.0, 0.0))
    let jz = box(28.0, SINK - 0.01, 0.05).at(0.0, G + 0.003, -22.0).linear(28, float3(0.0, 0.0, 2.0))
    var clear = box(W + 3.0, 1.0, D + 3.0).at(0.0, G, 0.0) | box(5.4, 1.0, 7.1).at(0.0, G, D * 0.5 + 3.25)
    clear |= box(1.9, 1.0, 1.9).at(4.2, G, 23.0).sym_x() | box(1.5, 1.0, 1.5).at(4.4, G, 32.45).sym_x()
    clear |= box(8.0, 1.0, 4.2).at(0.0, G, 29.0) | box(3.5, 1.0, 10.0).at(12.35, G, -16.0)
    court -= paint((jx | jz) - clear, JOINT)
    return (earth | court).uv_box(1.0)
}

def altar() : Solid {
    let z = 29.0
    var a = paint(box(7.4, 0.25 + SINK, 3.6).at(0.0, G + 0.125 - 0.5 * SINK, z), STONE)
    a |= box(6.0, 1.1, 2.2).at(0.0, G + 0.79, z)
    a |= paint(box(6.06, 0.22, 2.26).at(0.0, G + 0.95, z), OCHRE)
    a |= box(6.4, 0.18, 2.6).at(0.0, G + 1.42, z)
    let bolster = cylinder(0.28, 2.5, seg = 24).rot_x(90.0) | metal(sphere(0.08, seg = 10).at(0.0, 0.0, 1.25).sym_z(), GOLD)
    return (a | bolster.at(2.9, G + 1.62, z).sym_x()).uv_box(1.0)
}

def statues() : Solid {
    var p = box(1.3, 0.25 + SINK, 1.3).at(0.0, G + 0.125 - 0.5 * SINK, 0.0)
    p |= box(1.1, 1.5, 1.1).at(0.0, G + 0.99, 0.0)
    p -= box(0.8, 1.1, 0.04).at(0.0, G + 0.99, 0.55).sym_z()
    p |= box(1.3, 0.2, 1.3).at(0.0, G + 1.83, 0.0)
    return (p | athena().at(0.0, G + 1.93 - OV, 0.0)).uv_box(1.0).at(4.2, 0.0, 23.0).sym_x()
}

def precinct() : Solid {
    var w = box(29.4, 0.9 + SINK, 55.4) - box(28.4, 1.0, 54.4)
    w = w.at(0.0, G + 0.45 - 0.5 * SINK, 5.0) | (box(29.52, 0.12, 55.52) - box(28.28, 0.2, 54.28)).at(0.0, G + 0.9, 5.0)
    w -= box(8.0, 3.0, 2.0).at(0.0, G + 1.0, 32.45)
    let post = box(0.9, 1.8 + SINK, 0.9).at(0.0, G + 0.9 - 0.5 * SINK, 0.0) | box(1.05, 0.15, 1.05).at(0.0, G + 1.85, 0.0)
    let finial = metal(sphere(0.25, seg = 10).at(0.0, G + 2.15, 0.0), GOLD)
    return (paint(w | post.at(4.4, 0.0, 32.45).sym_x(), STONE) | finial.at(4.4, 0.0, 32.45).sym_x()).uv_box(1.0)
}

def cypress() : Solid {
    let trunk = paint(cylinder(0.12, 0.8, seg = 6).at(0.0, 0.62, 0.0), BARK)
    return (trunk | paint(ellipsoid(0.75, 3.1, 0.75, seg = 10).at(0.0, 3.8, 0.0), LEAVES)).uv_box(1.0)
}

def wreck() : Solid {
    var w = jag(1, float3(5.6, E0 - 0.6, -18.6), float3(10.2, RIDGE + 1.0, -12.6), 0.6)
    w |= jag(2, float3(2.4, E0 + 0.5, -18.6), float3(6.4, RIDGE + 1.0, -15.0), 0.45)
    w |= jag(3, float3(7.4, E0 + 1.1, -13.4), float3(10.2, RIDGE + 1.0, -9.6), 0.45)
    w |= jag(5, float3(4.0, E0 + 1.6, -15.5), float3(7.5, RIDGE + 1.0, -13.0), 0.5)
    w |= jag(4, float3(1.2, E0 - 0.8, -10.4), float3(4.6, RIDGE + 1.0, -6.2), 0.5)
    w |= jag(6, float3(2.4, E0 - 0.3, -8.0), float3(5.8, RIDGE + 1.0, -4.6), 0.5)
    for (i in range(8)) {
        let t = h01(600 + i)
        let chip = rock(60 + i, float3(0.35, 0.25, 0.35) * (0.7 + 0.6 * h01(620 + i)))
        let y = i % 2 == 0 ? E0 + 2.1 : E_TOP
        w |= chip.at(i < 5 ? float3(CX, y, -7.0 + t * 23.0) : float3(-8.0 + t * 16.0, y, CZ))
    }
    return w.uv_box(1.0)
}

def roof_wreck() : Solid {
    var w = jag(11, float3(5.0, E_TOP - 0.3, -18.4), float3(10.4, RIDGE + 1.0, -12.0), 0.6)
    w |= jag(12, float3(1.8, E_TOP - 0.2, -18.4), float3(6.2, RIDGE + 1.0, -14.4), 0.5)
    w |= jag(13, float3(6.6, E_TOP - 0.2, -13.8), float3(10.4, RIDGE + 1.0, -9.0), 0.5)
    w |= jag(14, float3(0.6, E_TOP - 0.5, -11.0), float3(5.2, RIDGE + 1.0, -5.8), 0.6)
    w |= jag(15, float3(2.0, E_TOP - 0.5, -8.5), float3(6.4, RIDGE + 1.0, -3.8), 0.6)
    w |= jag(16, float3(-0.6, E_TOP, -9.5), float3(2.4, RIDGE + 1.0, -6.0), 0.4)
    return paint(w, TILE).uv_box(1.0)
}

def drum(y0, len : float) : Solid {
    return (shaft() & box(2.0, len, 2.0).at(0.0, y0 + 0.5 * len, 0.0).uv_box(1.0)).at(0.0, -y0 - 0.5 * len, 0.0)
}

def ruins() : Solid {
    var r = drum(3.0, 1.2).rot_z(90.0).rot_y(25.0).at(6.4, SY + 0.435, -14.2)
    r |= drum(1.0, 1.4).rot_z(90.0).rot_y(70.0).at(12.3, G + 0.452, -16.0)
    r |= capital().at(0.0, -T, 0.0).rot_x(180.0).rot_y(30.0).at(12.4, G + 0.45, -19.9)
    r |= box(1.8, 0.6, 0.8).rot_z(4.0).rot_y(20.0).at(12.6, G + 0.2, -11.9).uv_box(1.0)
    let floorRocks = [float3(6.0, SY, -16.6), float3(7.0, SY, -11.6), float3(3.3, SY, -16.8), float3(11.3, G, -12.9),
                      float3(13.2, G, -13.8), float3(11.0, G, -18.6), float3(13.4, G, -17.9), float3(11.4, G, -20.3),
                      float3(11.4, G, -15.4)]
    for (i in range(9)) {
        let size = float3(0.5, 0.35, 0.45) * (0.6 + 0.8 * h01(700 + i))
        r |= rock(80 + i, size).at(floorRocks[i] + float3(0.0, 0.1 * size.y, 0.0)).uv_box(1.0)
    }
    return r
}

[model_generator]
def model() : Node {
    let w = wreck()
    let upper = (cella() | entablature() | pediments()) - w
    let temple = crepidoma() | peristyle() | upper | (roof() - roof_wreck())
    let trees = cypress().at(16.5, 0.0, -18.0).linear(5, float3(0.0, 0.0, 12.0)).sym_x()
    let root = node("ground", marble(ground()))
    root.child("temple", marble(temple), pivot(float3(0.0, G, 0.0)))
    root.child("trees", marble(trees), pivot(float3(0.0, 0.3, 6.0)))
    root.child("statues", marble(statues() | altar()), pivot(float3(0.0, G, 26.0)))
    root.child("precinct", marble(precinct()), pivot(float3(0.0, G, 5.0)))
    root.child("ruins", marble(ruins()), pivot(float3(8.4, G, -16.0)))
    return root
}
