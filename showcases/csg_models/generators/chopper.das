options gen2
require csg
require engine.gen_geometry.mesh_structures
require math

let FX = 1.00
let FY = 0.33
let RX = -0.95
let RY = 0.31

let RAKE = 45.0
let HEAD = float3(0.36, 0.93, 0.0)
let CRANK = float2(-0.05, 0.27)
let VANGLE = 22.5

let CHROME_C = float3(0.70, 0.70, 0.72)
let TIRE_C = float3(0.02, 0.02, 0.02)
let BLACK_C = float3(0.015, 0.015, 0.017)

def black(a : Solid) : Solid => a.rgb(BLACK_C.x, BLACK_C.y, BLACK_C.z)

def chrome(a : Solid) : Solid => a.rgb(CHROME_C.x, CHROME_C.y, CHROME_C.z).mat(1)

def rubber(a : Solid) : Solid => a.rgb(TIRE_C.x, TIRE_C.y, TIRE_C.z).mat(2)

def along_z(a : Solid) : Solid => a.rot_x(90.0)

def spoked(rim_r, rim_w, hub_r, hub_w : float; n : int) : Solid {
    let rim = cylinder(rim_r, rim_w, seg = 64) - cylinder(rim_r - 0.012, rim_w + 0.02, seg = 64)
    let len = rim_r - 0.006 - hub_r * 0.5
    let spoke = box(len, 0.003, 0.003).at(hub_r * 0.5 + len * 0.5, 0.0, 0.0)
    let spokes = spoke.rot_y(12.0).radial(n) | spoke.rot_y(-12.0).at(0.0, 0.012, 0.0).radial(n) | spoke.rot_y(12.0).at(0.0, -0.012, 0.0).radial(n)
    return chrome(rim | spokes | cylinder(hub_r, hub_w, seg = 20))
}

def front_wheel() : Solid {
    let tire = rubber(torus(0.30, 0.03, seg = 64, segMinor = 12))
    return along_z(tire | spoked(0.272, 0.03, 0.03, 0.07, 18)).at(FX, FY, 0.0)
}

def rear_wheel() : Solid {
    let tire = rubber(torus(0.255, 0.055, seg = 64, segMinor = 16).scale(1.0, 1.9, 1.0))
    return along_z(tire | spoked(0.215, 0.12, 0.04, 0.13, 18)).at(RX, RY, 0.0)
}

def on_fork(a : Solid) : Solid => a.rot_z(RAKE).at(FX, FY, 0.0)

def fork() : Solid {
    var leg = chrome(cylinder(0.016, 0.62, seg = 16).at(0.0, 0.31, 0.0))
    leg |= chrome(cylinder(0.023, 0.50, seg = 16).at(0.0, 0.67, 0.0))
    leg |= chrome(cylinder(0.026, 0.05, seg = 16).at(0.0, 0.0, 0.0))
    var f = leg.at(0.0, 0.0, 0.06).sym_z()
    f |= chrome(box(0.05, 0.03, 0.20).at(0.0, 0.93, 0.0))
    f |= chrome(box(0.05, 0.03, 0.17).at(0.0, 0.52, 0.0))
    f |= along_z(chrome(cylinder(0.02, 0.17, seg = 12)))
    return on_fork(f)
}

def frame() : Solid {
    let head = on_fork(black(cylinder(0.032, 0.16, seg = 16).at(-0.02, 0.88, 0.0)))
    let backbone = tube([HEAD, float3(0.10, 0.80, 0.0), float3(-0.15, 0.72, 0.0), float3(-0.45, 0.58, 0.0), float3(-0.62, 0.56, 0.0)], 0.02, seg = 12)
    let down = tube([HEAD, float3(0.34, 0.60, 0.0), float3(0.27, 0.30, 0.0), float3(0.12, 0.15, 0.0)], 0.018, seg = 12)
    let cradle = tube([float3(0.12, 0.15, 0.0), float3(-0.35, 0.14, 0.05), float3(-0.95, 0.31, 0.105)], 0.016, seg = 10)
    let stay = tube([float3(-0.62, 0.56, 0.04), float3(-0.95, 0.31, 0.105)], 0.014, seg = 10)
    let axle = along_z(cylinder(0.02, 0.28, seg = 12)).at(RX, RY, 0.0)
    return black(head | backbone | down | (cradle | stay).sym_z() | axle)
}

def cylinder_bank() : Solid {
    var c = black(cylinder(0.065, 0.23, seg = 20).at(0.0, 0.215, 0.0))
    c |= chrome(cylinder(0.09, 0.006, seg = 20).at(0.0, 0.11, 0.0).linear(7, float3(0.0, 0.03, 0.0)))
    c |= black(rbox(0.16, 0.11, 0.18, 0.02, seg = 8).at(0.0, 0.385, 0.0))
    c |= chrome(cylinder(0.04, 0.03, seg = 16).at(0.0, 0.45, 0.0))
    return c
}

def engine() : Solid {
    var e = chrome(rbox(0.36, 0.30, 0.30, 0.04, seg = 8).at(CRANK.x, CRANK.y - 0.03, 0.0))
    e |= chrome(rbox(0.30, 0.26, 0.26, 0.03, seg = 8).at(CRANK.x - 0.28, CRANK.y - 0.04, 0.0))
    e |= along_z(chrome(cylinder(0.13, 0.03, seg = 32))).at(CRANK.x, CRANK.y - 0.03, 0.16)
    e |= along_z(chrome(cylinder(0.10, 0.03, seg = 32))).at(CRANK.x - 0.28, CRANK.y - 0.04, 0.14)
    let bank = cylinder_bank()
    e |= bank.rot_z(-VANGLE).at(CRANK.x, CRANK.y, 0.0) | bank.rot_z(VANGLE).at(CRANK.x, CRANK.y, 0.0)
    return e
}

def fishtail(angle : float) : Solid {
    let k = normalize(float3(-0.82, 0.57, 0.0))
    return chrome(cone(0.03, 0.05, 0.16, seg = 16).cut(k, 0.07).rot_z(90.0 - angle))
}

def exhaust() : Solid {
    let low = tube([float3(0.15, 0.58, 0.06), float3(0.20, 0.57, 0.06), float3(0.24, 0.52, 0.14), float3(0.20, 0.40, 0.19), float3(0.10, 0.25, 0.20),
                    float3(-0.20, 0.20, 0.20), float3(-0.80, 0.36, 0.20), float3(-1.22, 0.50, 0.20)], 0.028, seg = 14)
    let high = tube([float3(-0.30, 0.57, 0.06), float3(-0.32, 0.52, 0.14), float3(-0.40, 0.45, 0.23), float3(-0.80, 0.62, 0.23),
                     float3(-1.22, 0.80, 0.23)], 0.028, seg = 14)
    let tails = fishtail(20.0).at(-1.29, 0.525, 0.20) | fishtail(24.0).at(-1.29, 0.83, 0.23)
    return chrome(low | high).sym_z() | tails.sym_z()
}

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

def tank() : Solid {
    let body = tank_body()
    let c = float3(-0.05, 0.88, 0.0)
    let stripe = chrome((body.at(-c).scale(1.02).at(c)) & box(1.0, 1.0, 0.06).at(0.0, 0.9, 0.0))
    let cap = chrome(cylinder(0.03, 0.02, seg = 16).at(0.06, 1.02, 0.0))
    return body | stripe | cap
}

def tank_body() : Solid {
    return black(hull([
        float3(-0.34, 0.88, 0.015), float3(-0.34, 0.85, 0.015),
        float3(-0.20, 0.93, 0.05), float3(-0.20, 0.90, 0.09), float3(-0.20, 0.81, 0.07), float3(-0.20, 0.80, 0.0),
        float3(-0.05, 0.99, 0.06), float3(-0.05, 0.94, 0.12), float3(-0.05, 0.84, 0.12), float3(-0.05, 0.78, 0.06),
        float3(0.10, 1.02, 0.07), float3(0.10, 0.98, 0.135), float3(0.10, 0.88, 0.145), float3(0.10, 0.80, 0.11), float3(0.10, 0.77, 0.05),
        float3(0.22, 1.00, 0.06), float3(0.22, 0.96, 0.11), float3(0.22, 0.88, 0.12), float3(0.22, 0.81, 0.09), float3(0.22, 0.80, 0.04),
        float3(0.27, 0.96, 0.03), float3(0.27, 0.88, 0.04), float3(0.27, 0.84, 0.02)]).smooth())
}

def seat() : Solid {
    return black(hull([
        float3(-0.20, 0.66, 0.07), float3(-0.20, 0.60, 0.09),
        float3(-0.45, 0.67, 0.13), float3(-0.45, 0.58, 0.13),
        float3(-0.70, 0.72, 0.12), float3(-0.70, 0.60, 0.12)]).smooth())
}

def rear_fender() : Solid {
    var f = cylinder(0.33, 0.25, seg = 48) - cylinder(0.315, 0.30, seg = 48)
    f = along_z(f).cut_below(-0.05).cut(float3(0.588, -0.809, 0.0), 0.0)
    return black(f).at(RX, RY, 0.0)
}

def bars() : Solid {
    let riser = chrome(tube([float3(0.33, 0.99, 0.07), float3(0.30, 1.13, 0.08)], 0.013, seg = 10))
    let bar = chrome(tube([float3(0.30, 1.13, 0.08), float3(0.20, 1.18, 0.20), float3(0.05, 1.16, 0.33), float3(-0.08, 1.10, 0.405)], 0.011, seg = 10))
    let grip = rubber(tube([float3(-0.07, 1.105, 0.39), float3(-0.115, 1.075, 0.47)], 0.018, seg = 10))
    let lever = chrome(box(0.012, 0.012, 0.11).rot_y(-25.0).at(-0.027, 1.11, 0.387))
    return (riser | bar | grip | lever).sym_z()
}

def headlight() : Solid {
    let can = chrome(cylinder(0.075, 0.10, seg = 24).rot_z(-90.0).at(0.07, 0.80, 0.0))
    let lens = cylinder(0.062, 0.012, seg = 24).rot_z(-90.0).at(0.125, 0.80, 0.0).rgb(0.85, 0.85, 0.8).mat(3)
    let mount = chrome(box(0.03, 0.03, 0.14).at(0.02, 0.80, 0.0))
    return on_fork(can | lens | mount)
}

def sissy_bar() : Solid {
    let side = chrome(tube([float3(-0.68, 0.62, 0.11), float3(-0.74, 0.62, 0.11), float3(-0.88, 0.95, 0.11), float3(-0.94, 1.18, 0.10)], 0.012, seg = 10))
    let top = chrome(tube([float3(-0.94, 1.19, -0.11), float3(-0.94, 1.19, 0.11)], 0.012, seg = 10))
    let pad = black(rbox(0.07, 0.26, 0.21, 0.025, seg = 8).rot_z(20.0).at(-0.87, 0.86, 0.0))
    return side.sym_z() | top | pad
}

def lights() : Solid {
    let tail = ellipsoid(0.03, 0.025, 0.03, seg = 12).at(-1.30, 0.34, 0.0).rgb(0.7, 0.02, 0.02)
    return tail
}

def controls() : Solid {
    let peg = rubber(along_z(cylinder(0.013, 0.12, seg = 12)).at(-0.25, 0.33, 0.18))
    let strut = chrome(tube([float3(-0.22, 0.27, 0.10), float3(-0.25, 0.33, 0.14)], 0.01, seg = 8))
    let cleaner = chrome(along_z(cylinder(0.065, 0.05, seg = 24)).at(-0.05, 0.52, 0.17))
    let carb = chrome(along_z(cylinder(0.025, 0.30, seg = 16)).at(-0.05, 0.52, 0.0))
    return (peg | strut | cleaner).sym_z() | carb
}

[model_generator]
def model() : Solid {
    var bike = front_wheel() | rear_wheel() | fork() | frame() | engine() | exhaust()
    bike |= tank() | seat() | rear_fender()
    bike |= bars() | headlight() | sissy_bar() | lights() | controls()
    return bike
}
