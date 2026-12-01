options gen2
require csg
require engine.gen_geometry.mesh_structures
require math
require scene public

// The parts of the sport bike: sportbike.das requires it.
// After a 2006 CBR600RR side view, meters, Y up, front toward +X, rider's left at +Z.

let FX = 0.70
let FY = 0.30
let RX = -0.685
let RY = 0.31
let RAKE = 18.0
let PIVOT = float2(-0.18, 0.46)
let CRANK = float2(-0.03, 0.47)
let CYL_TILT = 32.0
let HEAD_TUBE = float2(-0.035, 0.575)
let LEVER = float3(0.03, 0.59, 0.25)
let LEVER_TILT = 12.0
let LEVER_LEN = 0.15

// Pivots: on_fork's +Y and head tube centre
def steer_axis() : float3 {
    let cs = cos_sin(RAKE)
    return float3(-cs.y, cs.x, 0.0)
}
def head_center() : float3 {
    let cs = cos_sin(RAKE)
    return float3(HEAD_TUBE.x * cs.x - HEAD_TUBE.y * cs.y + FX, HEAD_TUBE.x * cs.y + HEAD_TUBE.y * cs.x + FY, 0.0)
}

let RED = float3(0.62, 0.015, 0.015)
let WHITE = float3(0.80, 0.80, 0.80)
let BLACK = float3(0.02, 0.02, 0.02)
let SEAT = float3(0.03, 0.03, 0.03)
let GLASS = float3(0.30, 0.34, 0.38)
let LAMP = float3(0.90, 0.90, 0.85)
let AMBER = float3(0.90, 0.35, 0.02)
let TIRE = float3(0.02, 0.02, 0.02)
let WHEEL = float3(0.03, 0.03, 0.035)
let STEEL = float3(0.55, 0.55, 0.57)
let ALLOY = float3(0.25, 0.25, 0.27)
let FRAME = float3(0.05, 0.05, 0.055)
let SILVER = float3(0.55, 0.55, 0.57)
let GOLD = float3(0.60, 0.38, 0.08)
let CHROME = float3(0.70, 0.70, 0.72)
let BLOCK = float3(0.05, 0.05, 0.055)
let CASE = float3(0.40, 0.40, 0.42)
let RUBBER = float3(0.025, 0.025, 0.025)

def paint(a : Solid; c : float3) : Solid => a.rgb(c.x, c.y, c.z)

def along_z(a : Solid) : Solid => a.rot_x(90.0)

// A polygon in the side view (x, y), extruded across Z.
def side_profile(poly : array<float2>; width : float) : Solid => extrude(poly, width).rot_x(-90.0)

// Points with z > 0 get their mirror image, for hulls symmetric about the center plane.
def sym_points(pts : array<float3>) : array<float3> {
    var out : array<float3>
    for (p in pts) {
        out |> push(p)
        if (p.z != 0.0) {
            out |> push(float3(p.x, p.y, -p.z))
        }
    }
    return <- out
}

def hull(pts : array<float3>) : Solid => convex(sym_points(pts))

def cast_spokes() : Solid {
    let arm = box(0.17, 0.026, 0.02).at(0.135, 0.0, 0.0175)
    return (arm | arm.mirror_z()).radial(3)
}

def disc(r : float) : Solid {
    var d = cylinder(r, 0.005, seg = 64) - cylinder(r - 0.045, 0.02, seg = 64)
    d -= cylinder(0.005, 0.02, seg = 8).at(r - 0.022, 0.0, 0.0).radial(16)
    let carrier = box(r - 0.03, 0.004, 0.012).at((r - 0.03) * 0.5, 0.0, 0.0).radial(6)
    return paint(d, STEEL).mat(1) | paint(carrier, ALLOY)
}

// Axle along Y; tire outer radius R + r, section half-width hw.
def wheel(tR, tr, hw, rimw, hubw : float) : Solid {
    let tire = paint(torus(tR, tr, seg = 128, segMinor = 32).scale(1.0, hw / tr, 1.0), TIRE).mat(2)
    let rim = cylinder(0.224, rimw, seg = 96) - cylinder(0.207, rimw + 0.02, seg = 96)
    let stripe = cylinder(0.221, rimw + 0.004, seg = 96) - cylinder(0.214, rimw + 0.02, seg = 96)
    return tire | paint(rim | cast_spokes() | cylinder(0.055, hubw, seg = 24), WHEEL) | paint(stripe, RED)
}

def front_wheel() : Solid => along_z(wheel(0.256, 0.044, 0.06, 0.09, 0.11)).at(FX, FY, 0.0)

def front_disc() : Solid => along_z(disc(0.155).at(0.0, 0.066, 0.0)).at(FX, FY, 0.0)

def rear_wheel() : Solid {
    var sprocket = cylinder(0.10, 0.008, seg = 40) - cylinder(0.025, 0.04, seg = 8).at(0.065, 0.0, 0.0).radial(5)
    sprocket = paint(sprocket, ALLOY)
    let axle = paint(cylinder(0.017, 0.31, seg = 12), STEEL)
    let w = wheel(0.264, 0.046, 0.09, 0.14, 0.16) | disc(0.11).at(0.0, -0.075, 0.0) | sprocket.at(0.0, 0.085, 0.0) | axle
    return along_z(w).at(RX, RY, 0.0)
}

// Fork frame: the fork axis is +Y from the front axle, raked back by RAKE.
def on_fork(a : Solid) : Solid => a.rot_z(RAKE).at(FX, FY, 0.0)

// Upside-down fork that steers: gold outer tubes, triple clamps
def fork_top() : Solid {
    var f = paint(cylinder(0.031, 0.41, seg = 20).at(0.0, 0.46, 0.0), GOLD).at(0.0, 0.0, 0.105).sym_z()
    f |= paint(rbox(0.10, 0.04, 0.30, 0.01, seg = 8).at(-0.025, 0.52, 0.0) | rbox(0.10, 0.025, 0.28, 0.01, seg = 8).at(-0.025, 0.63, 0.0), ALLOY)
    return on_fork(f)
}

// Also slides (0.1 m travel): inner tubes, feet, calipers
def sliders() : Solid {
    var leg = paint(cylinder(0.024, 0.42, seg = 20).at(0.0, 0.21, 0.0), CHROME).mat(1)
    leg |= paint(rbox(0.07, 0.11, 0.05, 0.01, seg = 8).at(0.0, 0.01, 0.0), BLACK)
    leg |= paint(rbox(0.06, 0.11, 0.045, 0.012, seg = 8).at(-0.115, 0.075, -0.033) | box(0.10, 0.03, 0.02).at(-0.06, 0.05, -0.012), BLACK)
    return on_fork(leg.at(0.0, 0.0, 0.105).sym_z())
}

def bars() : Solid {
    let clamp = paint(cylinder(0.037, 0.03, seg = 16).at(0.0, 0.595, 0.105), ALLOY)
    let bar = paint(tube([float3(0.0, 0.595, 0.105), float3(-0.03, 0.588, 0.20), float3(-0.07, 0.578, 0.28)], 0.011, seg = 12), ALLOY)
    let grip = paint(tube([float3(-0.045, 0.584, 0.21), float3(-0.09, 0.572, 0.33)], 0.018, seg = 12), RUBBER)
    return on_fork((clamp | bar | grip).sym_z())
}

// The left (clutch) lever, mirrored for the brake lever
def lever() : Solid => on_fork(paint(box(0.012, 0.012, LEVER_LEN).rot_y(-LEVER_TILT).at(LEVER.x, LEVER.y, LEVER.z), ALLOY))

// The left lever's inner end, on its bolt, in model space
def lever_bolt() : float3 {
    let cs = cos_sin(RAKE)
    let t = cos_sin(LEVER_TILT)
    let p = float2(LEVER.x + 0.5 * LEVER_LEN * t.y, LEVER.y)
    return float3(p.x * cs.x - p.y * cs.y + FX, p.x * cs.y + p.y * cs.x + FY, LEVER.z - 0.5 * LEVER_LEN * t.x)
}

// Red fender hugging the tire from 55 to 100 degrees, with side wings down the fork sliders.
def fender() : Solid {
    var f = cylinder(0.327, 0.13, seg = 64) - cylinder(0.313, 0.11, seg = 64) - cylinder(0.28, 0.2, seg = 64)
    f = along_z(f).cut(float3(0.819, -0.574, 0.0), 0.0).cut(float3(-0.985, -0.174, 0.0), 0.0)
    let wing = on_fork(box(0.05, 0.20, 0.006).at(0.035, 0.20, 0.067).sym_z()).at(-FX, -FY, 0.0)
    return paint(f | wing, RED).at(FX, FY, 0.0)
}

// The bodywork's room for the fender and the front tire: a 0.36 circle about the axle swept up the 0.1 m fork travel.
def wheel_well() : Solid {
    let seg = 64
    var pts : array<float2>
    for (k in range(seg + 2)) {
        let top = k > seg / 2
        let cs = cos_sin(360.0 * float(top ? k - seg / 2 - 1 : k + seg / 2) / float(seg))
        pts |> push(float2(0.36 * cs.x, 0.36 * cs.y + (top ? 0.1 : 0.0)))
    }
    return on_fork(side_profile(pts, 0.224))
}

// Black hugger over the rear tire's front quarter, from 26 to 80 degrees.
def hugger() : Solid {
    var h = cylinder(0.365, 0.15, seg = 64) - cylinder(0.335, 0.13, seg = 64) - cylinder(0.30, 0.3, seg = 64)
    h = along_z(h).cut(float3(0.438, -0.899, 0.0), 0.0).cut(float3(-0.985, 0.174, 0.0), 0.0)
    return paint(h, BLACK).at(RX, RY, 0.0)
}

def frame() : Solid {
    let head = on_fork(cylinder(0.034, 0.15, seg = 20).at(HEAD_TUBE.x, HEAD_TUBE.y, 0.0))
    let spar = convex([
        float3(0.51, 0.89, 0.03), float3(0.51, 0.77, 0.03), float3(0.46, 0.90, 0.07), float3(0.46, 0.75, 0.07),
        float3(0.25, 0.80, 0.14), float3(0.25, 0.68, 0.14), float3(0.25, 0.80, 0.18), float3(0.25, 0.68, 0.18),
        float3(0.02, 0.75, 0.14), float3(0.04, 0.61, 0.14), float3(0.02, 0.75, 0.18), float3(0.04, 0.61, 0.18)])
    let beam = [float2(0.05, 0.755), float2(0.07, 0.60), float2(-0.12, 0.40), float2(-0.25, 0.37), float2(-0.26, 0.56),
                float2(-0.10, 0.71)]
    let drop = extrude(beam, 0.04).rot_x(-90.0).at(0.0, 0.0, 0.16)
    let inset = extrude([float2(0.02, 0.70), float2(0.03, 0.63), float2(-0.10, 0.48), float2(-0.20, 0.47), float2(-0.20, 0.55),
                         float2(-0.09, 0.66)], 0.04).rot_x(-90.0).at(0.0, 0.0, 0.192)
    let rail = tube([float3(-0.08, 0.74, 0.09), float3(-0.50, 0.82, 0.08), float3(-0.85, 0.92, 0.06)], 0.014, seg = 10)
    let stay = tube([float3(-0.20, 0.59, 0.12), float3(-0.55, 0.79, 0.08)], 0.012, seg = 10)
    let cover = convex([
        float3(-0.55, 0.79, 0.08), float3(-0.20, 0.775, 0.08), float3(-0.12, 0.72, 0.08), float3(-0.20, 0.48, 0.08),
        float3(-0.30, 0.50, 0.08), float3(-0.36, 0.60, 0.08), float3(-0.46, 0.66, 0.08), float3(-0.56, 0.72, 0.08),
        float3(-0.55, 0.79, 0.12), float3(-0.20, 0.775, 0.13), float3(-0.12, 0.72, 0.13), float3(-0.20, 0.48, 0.13),
        float3(-0.30, 0.50, 0.13), float3(-0.36, 0.60, 0.125), float3(-0.46, 0.66, 0.12), float3(-0.56, 0.72, 0.12)])
    let spars = (paint(spar | drop, FRAME) - paint(inset, FRAME * 0.6)) | paint(rail | stay, FRAME)
    return paint(head, FRAME) | spars.sym_z() | paint(cover.sym_z(), BLACK)
}

// Box-section swingarm, tall at the pivot as on the CBR.
def swingarm() : Solid {
    let dx = PIVOT.x - RX
    let dy = PIVOT.y - RY
    let len = sqrt(dx * dx + dy * dy)
    let arm = convex([
        float3(-0.045, -0.04, 0.10), float3(-0.045, 0.04, 0.10), float3(-0.045, -0.04, 0.14), float3(-0.045, 0.04, 0.14),
        float3(0.30, -0.10, 0.10), float3(0.30, -0.10, 0.15), float3(0.30, 0.075, 0.10), float3(0.30, 0.075, 0.15),
        float3(len - 0.035, -0.12, 0.10), float3(len - 0.035, 0.09, 0.10), float3(len - 0.035, -0.12, 0.15),
        float3(len - 0.035, 0.09, 0.15)])
    var sa = arm.sym_z() | box(0.09, 0.12, 0.30).at(len - 0.045, 0.0, 0.0)
    sa |= along_z(cylinder(0.024, 0.36, seg = 16)).at(len, 0.0, 0.0)
    sa |= box(0.05, 0.035, 0.03).at(-0.03, 0.0, 0.125).sym_z()
    return paint(sa, SILVER).rot_z(atan2(dy, dx) * 180.0 / PI).at(RX, RY, 0.0)
}

def chain() : Solid {
    let z = 0.085
    let top = tube([float3(RX, RY + 0.10, z), float3(-0.10, 0.435, z)], 0.007, seg = 6)
    let bottom = tube([float3(RX, RY - 0.10, z), float3(-0.10, 0.345, z)], 0.007, seg = 6)
    let front = along_z(cylinder(0.045, 0.012, seg = 20)).at(-0.10, 0.39, z)
    let cover = rbox(0.12, 0.12, 0.03, 0.012, seg = 8).at(-0.10, 0.40, z + 0.02)
    return paint(top | bottom | front, ALLOY).mat(1) | paint(cover, BLOCK)
}

// Cylinder frame: the bore axis is +Y from the crank, tilted forward by CYL_TILT.
def on_cyl(a : Solid) : Solid => a.rot_z(-CYL_TILT).at(CRANK.x, CRANK.y, 0.0)

def engine() : Solid {
    var cases = rbox(0.34, 0.31, 0.34, 0.035, seg = 8).at(0.03, 0.445, 0.0) | rbox(0.30, 0.16, 0.28, 0.03, seg = 8).at(0.01, 0.235, 0.0)
    cases |= along_z(ccyl(0.09, 0.05, 0.012, seg = 40)).at(CRANK.x, CRANK.y, 0.17)
    cases |= along_z(ccyl(0.04, 0.04, 0.01, seg = 24)).at(0.08, 0.38, 0.165)
    cases |= along_z(ccyl(0.11, 0.05, 0.012, seg = 40)).at(-0.05, 0.42, -0.17)
    let top = rbox(0.15, 0.20, 0.34, 0.015, seg = 8).at(0.0, 0.215, 0.0) | rbox(0.17, 0.065, 0.36, 0.015, seg = 8).at(0.0, 0.34, 0.0)
    return paint(cases, CASE) | paint(on_cyl(top), BLOCK)
}

// One of four headers from the exhaust ports on the head's front, past the radiator and under the engine.
def header(z : float) : Solid {
    return tube([float3(0.21, 0.71, z), float3(0.31, 0.64, z), float3(0.353, 0.50, z * 0.9), float3(0.343, 0.33, z * 0.7),
                 float3(0.29, 0.19, z * 0.5), float3(0.12, 0.165, z * 0.3), float3(-0.02, 0.17, z * 0.2)], 0.019, seg = 12)
}

def exhaust() : Solid {
    var headers = header(0.045) | header(-0.045) | header(0.135) | header(-0.135)
    headers |= capsule(0.045, 0.22, seg = 20).rot_z(90.0).at(-0.03, 0.185, 0.0)
    let pipe = tube([float3(-0.08, 0.19, -0.03), float3(-0.22, 0.22, -0.06), float3(-0.26, 0.40, -0.06), float3(-0.30, 0.60, -0.06),
                     float3(-0.50, 0.74, -0.05), float3(-0.62, 0.80, -0.03), float3(-0.72, 0.845, 0.0)], 0.024, seg = 12)
    var can = cylinder(0.052, 0.26, seg = 40) | cone(0.052, 0.034, 0.04, seg = 40).at(0.0, 0.15, 0.0)
    can |= cylinder(0.028, 0.03, seg = 16).at(0.0, 0.165, 0.0)
    can |= cylinder(0.055, 0.02, seg = 40).at(0.0, -0.10, 0.0)
    return paint(headers | pipe, float3(0.16, 0.14, 0.13)) | paint(can.rot_z(77.6).at(-0.844, 0.874, 0.0), CHROME).mat(1)
}

def pegs() : Solid {
    let plate = convex([
        float3(-0.17, 0.50, 0.145), float3(-0.15, 0.40, 0.145), float3(-0.20, 0.30, 0.145), float3(-0.33, 0.30, 0.145),
        float3(-0.35, 0.36, 0.145), float3(-0.26, 0.48, 0.145),
        float3(-0.17, 0.50, 0.16), float3(-0.15, 0.40, 0.16), float3(-0.20, 0.30, 0.16), float3(-0.33, 0.30, 0.16),
        float3(-0.35, 0.36, 0.16), float3(-0.26, 0.48, 0.16)])
    let peg = along_z(cylinder(0.012, 0.09, seg = 12)).at(-0.327, 0.335, 0.195)
    let pillion = tube([float3(-0.47, 0.77, 0.10), float3(-0.55, 0.71, 0.13), float3(-0.633, 0.663, 0.14)], 0.015, seg = 10)
    let ppeg = along_z(cylinder(0.011, 0.08, seg = 12)).at(-0.633, 0.663, 0.17)
    return (paint(plate | pillion, SILVER) | paint(peg | ppeg, RUBBER)).sym_z()
}

def plate_and_signals() : Solid {
    let hanger = paint(tube([float3(-0.76, 0.90, 0.0), float3(-0.792, 0.803, 0.0)], 0.02, seg = 10), BLACK)
    let plate = paint(box(0.006, 0.11, 0.17).rot_z(-55.0).at(-0.825, 0.77, 0.0), WHITE)
    let stalk = paint(tube([float3(-0.79, 0.84, 0.0), float3(-0.775, 0.815, 0.10)], 0.007, seg = 8), BLACK)
    let body = paint(ellipsoid(0.04, 0.018, 0.018, seg = 16).at(-0.775, 0.815, 0.11), BLACK)
    let lamp = paint(sphere(0.016, seg = 12).at(-0.81, 0.815, 0.11), AMBER).mat(3)
    return hanger | plate | (stalk | body | lamp).sym_z()
}

// Motorcycle physics node names, plus swingarm; the physics moves body, the others move relative to it.
// A part bolted on apart gets its own node; one that a union joins to its carrier stays in it.
def bike(bodywork : Solid) : Node {
    let axle_z = float3(0.0, 0.0, 1.0)
    let front_axle = float3(FX, FY, 0.0)
    let rear_axle = float3(RX, RY, 0.0)
    let head = head_center()
    let axis = steer_axis()
    let bolt = lever_bolt()
    let body = node("body", frame() | engine() | exhaust() | pegs() | plate_and_signals() | bodywork)
    let steering = body.child("steering", fork_top() | bars(), pivot_z(head, axis))
    steering.child("clutch_lever", lever(), pivot_y(bolt, axis))
    steering.child("brake_lever", lever().mirror_z(), pivot_y(float3(bolt.x, bolt.y, -bolt.z), axis))
    let front = steering.child("suspension_front", sliders(), pivot_z(head, axis))
    front.child("fender_front", fender(), pivot_z(front_axle, axis))
    let wheel_front = front.child("wheel_front", front_wheel(), pivot_y(front_axle, axle_z))
    wheel_front.child("disc_front_left", front_disc(), pivot_y(front_axle, axle_z))
    wheel_front.child("disc_front_right", front_disc().mirror_z(), pivot_y(front_axle, axle_z))
    let arm = body.child("swingarm", swingarm() | chain(), pivot_y(float3(PIVOT.x, PIVOT.y, 0.0), axle_z))
    arm.child("hugger", hugger(), pivot_y(rear_axle, axle_z))
    body.child("wheel_rear", rear_wheel(), pivot_y(rear_axle, axle_z))
    return body
}

// A stout arm from the fairing's upper corner, splayed out; a flat oval housing angled out and back, glass behind.
def mirrors() : Solid {
    let ear = convex([
        float3(0.71, 0.90, 0.085), float3(0.62, 0.93, 0.115), float3(0.70, 0.90, 0.10), float3(0.63, 0.93, 0.13),
        float3(0.685, 1.005, 0.125), float3(0.655, 1.01, 0.135), float3(0.685, 1.005, 0.14), float3(0.655, 1.01, 0.15)])
    let arm = tube([float3(0.672, 0.99, 0.135), float3(0.688, 1.04, 0.165), float3(0.70, 1.095, 0.19)], 0.016, seg = 12)
    let shell = ellipsoid(0.045, 0.052, 0.095, seg = 32).cut(float3(-1.0, 0.0, 0.0), 0.014)
    let glass = paint(ellipsoid(0.002, 0.046, 0.088, seg = 32).at(-0.015, 0.0, 0.0), STEEL).mat(1)
    let housing = (paint(shell, BLACK) | glass).rot_x(-6.0).rot_y(-15.0).at(0.712, 1.12, 0.245)
    return (paint(ear, RED) | paint(arm, BLACK) | housing).sym_z()
}

def front_signals() : Solid => (paint(ellipsoid(0.045, 0.017, 0.02, seg = 16), BLACK) | paint(sphere(0.015, seg = 12).at(0.04, 0.0, 0.0), AMBER).mat(3)).rot_y(31.0).at(0.665, 0.70, 0.152).sym_z()
