options gen2

require csg
require math
require engine.gen_geometry.model_structures
require stone_parts

// A limestone outcrop of the hills: a few faceted blocks with flat tops leaning together, about 12 m long.
// Meters, y up, y = 0 the ground; a third of it lies under the ground.

let CREAM = float3(0.78, 0.72, 0.6)

def crag(seed, n : int; size : float3) : Solid {
    var pts : array<float3>
    for (i in range(16)) {
        let k = float3(h01(seed, n * 37 + 3 * i), h01(seed, n * 37 + 3 * i + 1), h01(seed, n * 37 + 3 * i + 2))
        let c = float3(float(i & 1), float((i >> 1) & 1), float((i >> 2) & 1)) - float3(0.5)
        // the corners of the top stay level, the others break by their own amounts
        let up = c.y > 0.0 && i < 8
        pts |> push((i < 8 ? c : (k - float3(0.5)) * float3(1.25, 0.9, 1.25)) * size + (k - float3(0.5)) * float3(0.5, up ? 0.08 : 0.6, 0.5) * size)
    }
    return convex(pts)
}

[model_generator]
def outcrop(seed : int = 1) : Solid {
    var o = empty()
    let count = 3 + seed % 3
    for (i in range(count)) {
        let size = float3(2.5 + 2.5 * h01(seed, i), 3.0 + 4.0 * h01(seed, 10 + i), 2.2 + 2.0 * h01(seed, 20 + i))
        let x = (float(i) - 0.5 * float(count - 1)) * 3.2 + 1.2 * (h01(seed, 30 + i) - 0.5)
        let b = crag(seed, i, size).rot_z(14.0 * (h01(seed, 40 + i) - 0.5)).rot_y(40.0 * (h01(seed, 50 + i) - 0.5))
        o |= paint(b.at(x, 0.5 * size.y - 0.35 * size.y, 1.5 * (h01(seed, 60 + i) - 0.5)), shade(CREAM, seed, 70 + i))
    }
    return o.flat()
}
