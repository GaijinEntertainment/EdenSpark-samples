options gen2

require csg
require math
require engine.gen_geometry.model_structures
require stone_parts

// The footing of a lost temple, after the temple of Apollo at Delphi: a platform of rough blocks in low steps,
// the grid of its foundation walls, a row of column stumps of stacked drums on its edge, blocks and drums lying
// around. Meters, y up, the ground at y = 0.

let COURSE = 0.45
let INSET = 0.9

// one course of the platform: a ring of rough blocks around a fill a little lower than them
def course(seed, n : int; w, d, y0, h : float) : Solid {
    var c = paint(box(w - 2.0 * 1.1, h - 0.04, d - 2.0 * 1.1).at(0.0, y0 + 0.5 * h - 0.04, 0.0), shade(LIMESTONE, seed, n) * 0.92)
    for (side in range(4)) {
        let len = side < 2 ? w : d - 2.2
        let count = max(int(len / 1.5), 1)
        let piece = len / float(count)
        for (i in range(count)) {
            let along = -0.5 * len + (float(i) + 0.5) * piece
            let across = (side % 2 == 0 ? -0.5 : 0.5) * ((side < 2 ? d : w) - 1.05)
            let size = float3(piece - 0.03, h - 0.02 * h01(seed, n * 97 + 9 * side + i), 1.0)
            let rough = stone(seed, n * 97 + 9 * side + i, size, 0.1)
            let p = side < 2 ? float3(along, 0.0, across) : float3(across, 0.0, along)
            c |= paint((side < 2 ? rough : rough.rot_y(90.0)).at(p + float3(0.0, y0 + 0.5 * size.y, 0.0)), shade(LIMESTONE, seed, n * 97 + 9 * side + i))
        }
    }
    return c
}

[model_generator]
def ruin(seed : int = 1; w : float = 16.0; d : float = 10.0; columns : int = 6; steps : int = 3) : Solid {
    // the lowest course reaches down into the slope the site is cut into
    var s = paint(box(w + 2.0 * float(steps - 1) * INSET + 0.3, 1.5, d + 2.0 * float(steps - 1) * INSET + 0.3).at(0.0, -0.75 - GAP, 0.0), LIMESTONE * 0.8)
    for (k in range(steps)) {
        let grow = 2.0 * float(steps - 1 - k) * INSET
        s |= course(seed, k, w + grow, d + grow, float(k) * COURSE, COURSE - GAP)
    }
    let top = float(steps) * COURSE
    // the grid of foundation walls: the outer wall of the hall, two rows inside it, cross walls between rooms
    let cw = w - 4.0
    let cd = d - 3.4
    let t = 0.6
    var walls = empty()
    walls |= masonry(seed, 10, float2(-0.5 * cw, -0.5 * cd), float2(0.5 * cw, -0.5 * cd), t, 1.4, COURSE)
    walls |= masonry(seed, 11, float2(-0.5 * cw, 0.5 * cd), float2(0.5 * cw, 0.5 * cd), t, 1.2, COURSE)
    walls |= masonry(seed, 12, float2(-0.5 * cw, -0.5 * cd + t), float2(-0.5 * cw, 0.5 * cd - t), t, 1.6, COURSE)
    walls |= masonry(seed, 13, float2(0.5 * cw, -0.5 * cd + t), float2(0.5 * cw, 0.5 * cd - t), t, 1.0, COURSE)
    for (k in range(2)) {
        let z = (float(k) - 0.5) * cd * 0.4
        walls |= masonry(seed, 14 + k, float2(-0.5 * cw + t, z), float2(0.5 * cw - t, z), 0.5, 0.9, COURSE)
    }
    let rooms = 2 + int(w / 9.0)
    for (k in range(1, rooms)) {
        let x = -0.5 * cw + cw * float(k) / float(rooms)
        walls |= masonry(seed, 20 + k, float2(x, -0.5 * cd + t), float2(x, -0.2 * cd - 0.3), 0.5, 1.1, COURSE)
        walls |= masonry(seed, 30 + k, float2(x, 0.2 * cd + 0.3), float2(x, 0.5 * cd - t), 0.5, 1.1, COURSE)
    }
    s |= walls.at(0.0, top + GAP, 0.0)
    // the row of columns on the front edge, each down to its own number of drums
    for (i in range(columns)) {
        let x = -0.5 * (w - 2.0) + (w - 2.0) * float(i) / float(max(columns - 1, 1))
        let standing = 1 + int(5.0 * h01(seed, 800 + i))
        let col = column(seed, 810 + i, 0.6, 6.0, 6, standing, 16, h01(seed, 820 + i) < 0.6)
        s |= paint(col.at(x, top + GAP, 0.5 * d - 0.75), shade(LIMESTONE, seed, 830 + i) * 1.05)
    }
    for (i in range(4)) {
        let a = 360.0 * h01(seed, 840 + i)
        let p = float2(h01(seed, 850 + i) - 0.5, h01(seed, 860 + i) < 0.5 ? -1.0 : 1.0) * float2(w + 6.0, 0.5 * d + 2.8)
        s |= paint(fallen_drum(0.58, 0.8 + 0.4 * h01(seed, 870 + i), a, 16).at(p.x, -0.08, p.y), shade(LIMESTONE, seed, 880 + i))
    }
    let area = float2(0.5 * w + 7.0, 0.5 * d + 6.0)
    let keep = float2(0.5 * w + float(steps) * INSET + 0.6, 0.5 * d + float(steps) * INSET + 0.6)
    return s | paint(rubble(seed + 3, 60, area, keep, 1.0), shade(LIMESTONE, seed, 890))
}
