options gen2

require csg
require math
require engine.gen_geometry.model_structures
require stone_parts

// Plants of the Greek hills, a few hundred triangles each: 0 cypress, 1 olive, 2 stone pine, 3 flowering broom.
// Meters, y up, the ground at y = 0.

let BARK = float3(0.33, 0.26, 0.2)

// a lumpy blob of foliage around the origin
def blob(seed, n : int; size : float3) : Solid {
    var pts : array<float3>
    for (i in range(14)) {
        let a = 2.0 * PI * h01(seed, n * 41 + 3 * i)
        let b = acos(2.0 * h01(seed, n * 41 + 3 * i + 1) - 1.0)
        let r = 0.8 + 0.2 * h01(seed, n * 41 + 3 * i + 2)
        pts |> push(float3(sin(b) * cos(a), cos(b), sin(b) * sin(a)) * size * r)
    }
    return convex(pts)
}

// a narrow dark flame: stacked cones, each a little off the axis
def cypress(seed : int) : Solid {
    let h = 9.0 + 5.0 * h01(seed, 1)
    let r = 0.6 + 0.25 * h01(seed, 2)
    var crown = cone(r * 0.75, r, 0.3 * h, seg = 7).at(0.0, 0.8 + 0.15 * h, 0.0)
    crown |= cone(r, 0.03, 0.72 * h, seg = 7).at(0.08 * (h01(seed, 3) - 0.5), 0.3 * h + 0.36 * h, 0.08 * (h01(seed, 4) - 0.5))
    crown |= cone(0.8 * r, 0.03, 0.5 * h, seg = 6).at(0.3 * r * (h01(seed, 5) - 0.5), 0.35 * h + 0.25 * h, 0.3 * r * (h01(seed, 6) - 0.5))
    let trunk = cylinder(0.13, 1.4, seg = 5).at(0.0, 0.5, 0.0)
    return paint(trunk, BARK) | paint(crown, float3(0.07, 0.13, 0.06))
}

def olive(seed : int) : Solid {
    let lean = float3(0.5 * (h01(seed, 1) - 0.5), 0.0, 0.5 * (h01(seed, 2) - 0.5))
    var trunk = cone(0.36, 0.2, 2.0, seg = 6).at(0.0, 0.8, 0.0)
    var crown = blob(seed, 0, float3(2.0, 1.25, 2.0)).at(lean + float3(0.0, 3.4, 0.0))
    for (i in range(4)) {
        let a = 2.0 * PI * (float(i) + 0.6 * h01(seed, 10 + i)) / 4.0
        let d = 1.2 + 0.7 * h01(seed, 20 + i)
        let p = lean + float3(d * cos(a), 2.9 + 0.8 * h01(seed, 30 + i), d * sin(a))
        trunk |= tube([float3(0.0, 1.5, 0.0), p * 0.75], 0.11, seg = 4)
        crown |= blob(seed, 1 + i, float3(1.3, 0.9, 1.3) * (0.8 + 0.4 * h01(seed, 40 + i))).at(p)
    }
    return paint(trunk, float3(0.36, 0.32, 0.27)) | paint(crown, float3(0.2, 0.25, 0.14))
}

def pine(seed : int) : Solid {
    let h = 8.0 + 4.0 * h01(seed, 1)
    let top = float3(1.2 * (h01(seed, 2) - 0.5), h, 1.2 * (h01(seed, 3) - 0.5))
    var trunk = tube([float3(0.0, -0.3, 0.0), float3(0.3 * top.x, 0.55 * h, 0.3 * top.z), top - float3(0.0, 0.8, 0.0)], 0.22, seg = 5)
    var crown = blob(seed, 0, float3(3.6, 1.2, 3.6)).at(top)
    for (i in range(3)) {
        let a = 2.0 * PI * (float(i) + h01(seed, 10 + i)) / 3.0
        crown |= blob(seed, 1 + i, float3(2.2, 0.9, 2.2)).at(top + float3(2.0 * cos(a), -0.5 - 0.6 * h01(seed, 20 + i), 2.0 * sin(a)))
    }
    return paint(trunk, float3(0.38, 0.27, 0.2)) | paint(crown, float3(0.12, 0.19, 0.09))
}

def bush(seed : int; color : float3) : Solid {
    var b = blob(seed, 0, float3(1.1, 0.75, 1.1)).at(0.0, 0.45, 0.0)
    for (i in range(2)) {
        let a = 2.0 * PI * (float(i) + h01(seed, 10 + i)) / 2.0
        b |= blob(seed, 1 + i, float3(0.8, 0.6, 0.8)).at(0.8 * cos(a), 0.35, 0.8 * sin(a))
    }
    return paint(b, color)
}

[model_generator]
def tree(kind : int = 0; seed : int = 1) : Solid {
    if (kind == 1) {
        return olive(seed)
    }
    if (kind == 2) {
        return pine(seed)
    }
    if (kind == 3) {
        return bush(seed, float3(0.9, 0.74, 0.12))
    }
    return cypress(seed)
}
