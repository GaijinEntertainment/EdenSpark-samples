options gen2

require csg
require math
require engine.gen_geometry.model_structures
require stone_parts
require scene

// The Doric temple of the csg_models showcase as it stands today, after the Parthenon: the peristyle on its three
// steps with the beams still on most columns, the middle of both long sides fallen, the gables broken, no roof,
// the inner walls down to their lowest courses. Meters, y up, the ground at y = 0, the long sides along z.

let COLS_X = 8
let COLS_Z = 17
let STEP = 4.3
let COL_H = 10.4
let COL_R = 0.95
let DRUMS = 7
let FLUTES = 20
let BASE_H = 1.65
let X0 = -float(COLS_X - 1) * STEP * 0.5
let Z0 = -float(COLS_Z - 1) * STEP * 0.5
let W = -2.0 * X0 + 3.0
let D = -2.0 * Z0 + 3.0
let CAP_H = 0.85
let ARCH_Y = BASE_H + COL_H + CAP_H + GAP
let BEAM_H = 1.35
let BEAM_T = 1.75
let CORNICE_H = 0.55
let GABLE_Y = ARCH_Y + 2.0 * (BEAM_H + GAP) + CORNICE_H + GAP

struct Column {
    p : float3
    id : int
    drums : int
}

// the drums still standing at each column: the long sides lost their middle, a few others broke
def peristyle_columns(seed : int) : array<Column> {
    var cols : array<Column>
    for (i in range(COLS_X)) {
        cols |> push(Column(p = float3(X0 + float(i) * STEP, 0.0, Z0), id = i))
        cols |> push(Column(p = float3(X0 + float(i) * STEP, 0.0, -Z0), id = 100 + i))
    }
    for (j in range(1, COLS_Z - 1)) {
        cols |> push(Column(p = float3(X0, 0.0, Z0 + float(j) * STEP), id = 200 + j))
        cols |> push(Column(p = float3(-X0, 0.0, Z0 + float(j) * STEP), id = 300 + j))
    }
    for (c in cols) {
        let k = h01(seed, c.id)
        let mid = 1.0 - abs(c.p.z) / -Z0
        let gap = c.p.x > -X0 - 0.1 ? 0.42 : c.p.x < X0 + 0.1 ? 0.68 : 2.0
        if (mid > gap + 0.08 * h01(seed, c.id + 900)) {
            c.drums = int(k * k * 5.5)
        } elif (k < 0.06) {
            c.drums = 3 + int(3.0 * h01(seed, c.id + 50))
        } else {
            c.drums = DRUMS
        }
    }
    return <- cols
}

def capital() : Solid {
    let echinus = cone(COL_R * 0.84, COL_R * 1.3, 0.5, seg = 24).at(0.0, 0.25, 0.0)
    return echinus | box(2.5, 0.36, 2.5).at(0.0, 0.5 + 0.18 - 0.02, 0.0)
}

def peristyle(seed : int; cols : array<Column>) : Solid {
    var s = empty()
    let cap = capital()
    for (c in cols) {
        if (c.drums > 0) {
            s |= paint(column(seed, c.id, COL_R, COL_H, DRUMS, c.drums, FLUTES, c.drums < DRUMS).at(c.p.x, BASE_H + GAP, c.p.z), shade(MARBLE, seed, c.id + 7))
        }
        if (c.drums == DRUMS) {
            s |= paint(cap.at(c.p.x, BASE_H + COL_H + 2.0 * GAP, c.p.z), shade(MARBLE, seed, c.id + 8))
        }
    }
    return s
}

// the beams over two whole columns a and b; ext stretches the blocks past a and b (the corners) or shortens them
def bay(seed, id : int; a, b : float3; extA, extB : float; triglyphAtB : bool) : Solid {
    let dir = normalize(b - a)
    let outward = abs(dir.x) > 0.5 ? float3(0.0, 0.0, sign(a.z)) : float3(sign(a.x), 0.0, 0.0)
    let len = length(b - a) + extA + extB - GAP
    let mid = 0.5 * (a + b) + dir * (0.5 * (extB - extA))
    let along = abs(dir.x) > 0.5
    var e = paint(box(along ? len : BEAM_T, BEAM_H, along ? BEAM_T : len).at(mid + float3(0.0, ARCH_Y + 0.5 * BEAM_H, 0.0)), shade(MARBLE, seed, id))
    let fy = ARCH_Y + 1.5 * BEAM_H + GAP
    let ft = BEAM_T - 0.14
    e |= paint(box(along ? len : ft, BEAM_H, along ? ft : len).at(mid - outward * 0.07 + float3(0.0, fy, 0.0)), shade(MARBLE, seed, id + 1))
    // the triglyphs stand out of the frieze, flush with the beam under them
    let face = mid + outward * (0.5 * BEAM_T - 0.07 + 0.5 * GAP)
    var marks : array<float>
    marks |> push(extA > 0.0 ? -0.5 * len + 0.43 : dot(a - mid, dir))
    marks |> push(dot(0.5 * (a + b) - mid, dir))
    if (triglyphAtB) {
        marks |> push(extB > 0.0 ? 0.5 * len - 0.43 : dot(b - mid, dir))
    }
    for (m in marks) {
        let tri = box(along ? 0.85 : 0.12, BEAM_H, along ? 0.12 : 0.85) - box(along ? 0.07 : 0.2, BEAM_H - 0.2, along ? 0.2 : 0.07).at(outward * 0.08)
        e |= paint(tri.at(face + dir * m + float3(0.0, fy, 0.0)), shade(MARBLE, seed, id + 2))
    }
    if (h01(seed, id + 3) > 0.25) {
        let cy = fy + 0.5 * BEAM_H + GAP + 0.5 * CORNICE_H
        let ct = BEAM_T + 0.9
        e |= paint(box(along ? len + 0.6 : ct, CORNICE_H, along ? ct : len + 0.6).at(mid + outward * 0.35 + float3(0.0, cy, 0.0)), shade(MARBLE, seed, id + 4))
    }
    return e
}

def entablature(seed : int; cols : array<Column>) : Solid {
    var whole : table<int; bool>
    for (c in cols) {
        whole |> insert(c.id, c.drums == DRUMS)
    }
    let half = 0.5 * BEAM_T + GAP
    var e = empty()
    for (row in range(2)) {
        let base = row * 100
        for (i in range(COLS_X - 1)) {
            if (whole?[base + i] ?? false && whole?[base + i + 1] ?? false) {
                let last = i + 2 == COLS_X || !(whole?[base + i + 2] ?? false)
                let a = float3(X0 + float(i) * STEP, 0.0, row == 0 ? Z0 : -Z0)
                e |= bay(seed, 1000 + 10 * (base + i), a, a + float3(STEP, 0.0, 0.0), i == 0 ? half : 0.0, i + 2 == COLS_X ? half : 0.0, last)
            }
        }
    }
    for (side in range(2)) {
        let base = 200 + side * 100
        let x = side == 0 ? X0 : -X0
        for (j in range(COLS_Z - 1)) {
            // the corner columns belong to the front and back rows
            let ida = j == 0 ? (side == 0 ? 0 : COLS_X - 1) : base + j
            let idb = j + 2 == COLS_Z ? (side == 0 ? 100 : 100 + COLS_X - 1) : base + j + 1
            if (whole?[ida] ?? false && whole?[idb] ?? false) {
                let next = j + 2 >= COLS_Z - 1 || !(whole?[base + j + 2] ?? false)
                let a = float3(x, 0.0, Z0 + float(j) * STEP)
                e |= bay(seed, 3000 + 10 * (base + j), a, a + float3(0.0, 0.0, STEP), j == 0 ? -half - 0.3 : 0.0, j + 2 == COLS_Z ? -half - 0.3 : 0.0, next && j + 2 != COLS_Z)
            }
        }
    }
    return e
}

def gable(z : float) : Solid {
    let tri = [float2(-0.5 * W + 0.9, 0.0), float2(0.5 * W - 0.9, 0.0), float2(0.0, 3.3)]
    return extrude(tri, 0.9).rot_x(-90.0).at(0.0, GABLE_Y, z)
}

def raking(z, sx, len : float) : Solid {
    let slope = atan2(3.3, 0.5 * W - 0.9) * 180.0 / PI
    let b = box(len, 0.6, 1.6).at(0.5 * len, 0.3, 0.0).rot_z(slope)
    return (sx > 0.0 ? b.mirror_x() : b).at(sx * (0.5 * W - 0.3), GABLE_Y + 0.05, z)
}

// what is left of the two gables: the front keeps its lowest corners, the back loses the top of its middle
def gables() : Solid {
    let front = gable(Z0)
    var g = front.keep_x(-0.5 * W, -0.5 * W + 7.0) | front.keep_x(0.5 * W - 4.5, 0.5 * W)
    g |= raking(Z0, -1.0, 5.5)
    let hole = convex([float3(-6.5, GABLE_Y + 3.6, -Z0 - 1.0), float3(-3.0, GABLE_Y + 1.1, -Z0 - 1.0), float3(2.2, GABLE_Y + 0.7, -Z0 - 1.0),
                       float3(5.5, GABLE_Y + 2.4, -Z0 - 1.0), float3(-6.5, GABLE_Y + 3.6, -Z0 + 1.0), float3(-3.0, GABLE_Y + 1.1, -Z0 + 1.0),
                       float3(2.2, GABLE_Y + 0.7, -Z0 + 1.0), float3(5.5, GABLE_Y + 2.4, -Z0 + 1.0), float3(0.0, GABLE_Y + 6.0, -Z0)])
    g |= gable(-Z0) - paint(hole, MARBLE * 0.8)
    g |= raking(-Z0, -1.0, 11.5) | raking(-Z0, 1.0, 3.0)
    return paint(g, MARBLE * 0.93)
}

def steps(seed : int) : Solid {
    var s = box(W, 0.55 + GAP, D).at(0.0, BASE_H - 0.275, 0.0)
    s |= box(W + 1.4, 0.55, D + 1.4).at(0.0, BASE_H - 0.825, 0.0)
    s |= box(W + 2.8, 3.55, D + 2.8).at(0.0, -1.225, 0.0)
    for (i in range(14)) {
        let side = h01(seed, 900 + i) < 0.5 ? -1.0 : 1.0
        let k = h01(seed, 910 + i)
        let p = i % 2 == 0 ? float3(side * (0.5 * W + 0.7 * float(i % 3)), BASE_H - 0.55 * float(i % 3), (k - 0.5) * D) : float3((k - 0.5) * W, BASE_H - 0.55 * float(i % 3), side * (0.5 * D + 0.7 * float(i % 3)))
        s -= paint(stone(seed, 920 + i, float3(1.6, 0.9, 1.6) * (0.6 + 0.6 * h01(seed, 930 + i))).at(p), LIMESTONE)
    }
    return paint(s, MARBLE * 0.9)
}

// the walls of the inner room, block by block, each stretch of wall broken at its own height
def cella(seed : int) : Solid {
    let w = W - 2.0 * STEP - 1.4
    let d = D - 2.0 * STEP - 5.0
    let course = 0.55
    var c = empty()
    for (side in range(5)) {
        let len = side < 2 ? d : w
        let n = int(len / 1.45)
        for (i in range(n)) {
            let along = -0.5 * len + (float(i) + 0.5) * len / float(n)
            let across = side == 4 ? -0.5 * d + 9.0 : (side % 2 == 0 ? -0.5 : 0.5) * (side < 2 ? w : d)
            // the west end stands higher, the rest is down to its footing
            let west = side == 4 || (side == 3) || (side < 2 && along < -0.5 * d + 10.0)
            let wave = 0.5 + 0.5 * sin(0.6 * float(i) + 2.0 * h01(seed, 40 * side))
            let doorway = side == 4 && abs(along) < 2.2
            let courses = doorway ? 1 : int((west ? 6.0 : 1.6) * wave + 1.5 * h01(seed, 600 + 40 * side + i))
            for (k in range(courses)) {
                let shift = k % 2 == 0 ? 0.0 : 0.35
                let ashlar = box(len / float(n) - GAP, course - GAP, 1.0 - 0.06 * h01(seed, 700 + i))
                let p = side < 2 ? float3(across, 0.0, along + shift) : float3(along + shift, 0.0, across)
                let b = side < 2 ? ashlar.rot_y(90.0) : ashlar
                c |= paint(b.at(p + float3(0.0, BASE_H + GAP + (float(k) + 0.5) * course, 0.0)), shade(MARBLE, seed, 800 + 3 * i + k + side))
            }
        }
    }
    // the inner porch at the west end, still carrying a part of its beam
    for (i in range(6)) {
        let x = -10.0 + 4.0 * float(i)
        let z = -0.5 * d - 2.6
        let left = i < 4 ? DRUMS : 2 + i % 3
        c |= paint(column(seed, 2000 + i, 0.82, COL_H, DRUMS, left, FLUTES, left < DRUMS).at(x, BASE_H + GAP, z), shade(MARBLE, seed, 2010 + i))
        if (left == DRUMS) {
            c |= paint(capital().scale(0.86, 1.0, 0.86).at(x, BASE_H + COL_H + 2.0 * GAP, z), MARBLE)
        }
    }
    c |= paint(box(12.0 - GAP, BEAM_H, 1.5).at(-4.0, ARCH_Y + 0.5 * BEAM_H, -0.5 * d - 2.6), shade(MARBLE, seed, 2020))
    // the other porch: only its stumps
    for (i in range(6)) {
        let left = 1 + int(2.0 * h01(seed, 2030 + i))
        c |= paint(column(seed, 2040 + i, 0.82, COL_H, DRUMS, left, FLUTES, true).at(-10.0 + 4.0 * float(i), BASE_H + GAP, 0.5 * d + 2.6), shade(MARBLE, seed, 2050 + i))
    }
    return c
}

def fallen(seed : int) : Solid {
    var f = empty()
    for (i in range(26)) {
        let k = h01(seed, 1500 + i)
        // most lie beside the gaps in the long sides, a few on the floor between the columns
        let inside = i % 4 == 0
        let x = inside ? (h01(seed, 1520 + i) - 0.5) * 18.0 : (k < 0.5 ? -1.0 : 1.0) * (0.5 * W + 2.5 + 4.0 * h01(seed, 1520 + i))
        let z = (h01(seed, 1540 + i) - 0.5) * (inside ? 50.0 : 60.0)
        let y = inside ? BASE_H + GAP : 0.0
        let piece = i % 5 == 4 ? capital().rot_x(170.0 + 20.0 * k).at(0.0, 0.8, 0.0) : fallen_drum(COL_R * 0.92, 1.1 + 0.6 * k, 360.0 * h01(seed, 1560 + i), FLUTES).at(0.0, -0.06, 0.0)
        f |= paint(piece.rot_y(360.0 * k).at(x, y, z), shade(MARBLE, seed, 1580 + i))
    }
    return f
}

[model_generator]
def temple_ruin(seed : int = 3) : Node {
    let cols <- peristyle_columns(seed)
    var t = steps(seed) | peristyle(seed, cols) | entablature(seed, cols) | gables() | cella(seed) | fallen(seed)
    t |= paint(rubble(seed + 1, 50, float2(0.5 * W + 6.0, 0.5 * D + 4.0), float2(0.5 * W + 2.2, 0.5 * D + 2.2), 1.3), shade(LIMESTONE, seed, 5))
    return node("temple", t).collider(mesh_shape())
}
