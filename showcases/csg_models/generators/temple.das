options gen2
require csg
require engine.gen_geometry.mesh_structures

// Doric peripteral temple, Parthenon proportions, meters, Y up.

let COLS_X = 8          // columns on the front
let COLS_Z = 17         // columns on the side
let STEP = 4.3          // column spacing
let COL_H = 10.4
let COL_R = 0.95
let CAP_H = 0.75        // echinus + abacus
let X0 = -float(COLS_X - 1) * STEP * 0.5
let Z0 = -float(COLS_Z - 1) * STEP * 0.5
let W = -2.0 * X0 + 3.0 // stylobate size
let D = -2.0 * Z0 + 3.0
let ENT_Y = COL_H + CAP_H                       // top of the capitals
let OV = 0.01                                   // parts overlap, never touch
let MARBLE = float3(0.85, 0.82, 0.74)

def marble(a : Solid) : Solid => a.rgb(MARBLE.x, MARBLE.y, MARBLE.z)

def column() : Solid {
    var shaft = cylinder(COL_R, COL_H, seg = 40)
    shaft -= cylinder(0.11, COL_H + 0.1, seg = 8).at(COL_R, 0.0, 0.0).radial(20)   // flutes
    var capital = cone(COL_R * 0.95, COL_R * 1.3, 0.45).at(0.0, COL_H * 0.5 + 0.225 - OV, 0.0)   // echinus
    capital |= box(2.5, 0.3, 2.5).at(0.0, COL_H * 0.5 + 0.6 - 2.0 * OV, 0.0)                    // abacus
    return (shaft | capital).at(0.0, COL_H * 0.5 - OV, 0.0)                                      // base 1 cm into the floor
}

def stylobate() : Solid {
    var s = box(W, 0.5, D).at(0.0, -0.25, 0.0)
    s |= box(W + 1.4, 0.5, D + 1.4).at(0.0, -0.75, 0.0)
    s |= box(W + 2.8, 0.5, D + 2.8).at(0.0, -1.25, 0.0)
    return s.rgb(0.75, 0.72, 0.66)
}

def peristyle() : Solid {
    let front = column().at(X0, 0.0, Z0).linear(COLS_X, float3(STEP, 0.0, 0.0))
    let side = column().at(X0, 0.0, Z0 + STEP).linear(COLS_Z - 2, float3(0.0, 0.0, STEP))
    return front | front.at(0.0, 0.0, -2.0 * Z0) | side | side.at(-2.0 * X0, 0.0, 0.0)
}

def triglyph() : Solid {
    var t = box(0.85, 1.3, 0.25)
    t -= box(0.08, 1.1, 0.3).at(-0.22, 0.0, 0.0) | box(0.08, 1.1, 0.3).at(0.22, 0.0, 0.0)
    return t
}

def entablature() : Solid {
    var e = box(W, 1.0 + 2.0 * OV, D).at(0.0, ENT_Y + 0.5 - 3.0 * OV, 0.0) // architrave, into the abaci
    let fy = ENT_Y + 1.65 - 3.0 * OV
    e |= box(W, 1.3, D).at(0.0, fy, 0.0)                                 // frieze
    let n = COLS_X * 2 - 1
    let row = triglyph().at(X0, fy, Z0 - 1.5 - 0.12).linear(n, float3(STEP * 0.5, 0.0, 0.0))
    e |= row | row.mirror_z()
    let m = COLS_Z * 2 - 1
    let col = triglyph().rot_y(90.0).at(X0 - 1.5 - 0.12, fy, Z0).linear(m, float3(0.0, 0.0, STEP * 0.5))
    e |= col | col.mirror_x()
    e |= box(W + 1.0, 0.5, D + 1.0).at(0.0, ENT_Y + 2.55 - 4.0 * OV, 0.0)  // cornice
    return e
}

def pediment() : Solid {
    let tri = [float2(-W * 0.5, 0.0), float2(W * 0.5, 0.0), float2(0.0, 3.4)]
    let gable = extrude(tri, 0.8).rot_x(-90.0)                           // upright, thick along Z
    let front = gable.at(0.0, ENT_Y + 2.8 - 5.0 * OV, -D * 0.5 - 0.1)
    return front | front.mirror_z()
}

def roof() : Solid {
    let tri = [float2(-W * 0.5 - 0.6, 0.0), float2(W * 0.5 + 0.6, 0.0), float2(0.0, 3.6)]
    let r = extrude(tri, D + 0.4).rot_x(-90.0).at(0.0, ENT_Y + 2.8 - 5.0 * OV, 0.0)
    return r.rgb(0.70, 0.35, 0.22)
}

def cella() : Solid {
    let w = W - 2.0 * STEP - 2.0
    let d = D - 2.0 * STEP - 2.0
    let h = ENT_Y                                                        // from 1 cm below the floor into the architrave
    var c = box(w, h, d)
    c -= box(w - 1.2, h - 0.6 + OV, d - 1.2).at(0.0, -0.3 - 0.5 * OV, 0.0)  // walls 0.6 thick, open floor cut 1 cm deep
    c -= box(2.6, 5.5 + OV, 2.0).at(0.0, -h * 0.5 + 2.75 - 0.5 * OV, -d * 0.5)  // door on the front
    return c.at(0.0, h * 0.5 - OV, 0.0)
}

[model_generator]
def model() : Solid {
    let stone = stylobate() | marble(peristyle() | entablature() | pediment() | cella())
    return stone | roof()
}
