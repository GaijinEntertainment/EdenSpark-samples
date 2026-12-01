options gen2

require csg
require math
require engine.gen_geometry.model_structures
require stone_parts
require scene
require land

// An open theatre cut into a hillside, after Epidaurus and Ephesus: the round orchestra floor, the seating bowl in
// three zones with walkways between them and stairways that split it into wedges, the wall on its rim, the side
// walls with blind arches, the gates of the side passages and the stage building in ruins. land.das shapes the
// hill around it. Meters, y up, the orchestra floor at y = 0, the bowl opens toward +z.

let SEAT = float3(0.5, 0.44, 0.36)
let EARTH = float3(0.52, 0.47, 0.3)
let FOOT = -3.0
let WALL_H = THEATRE_RIM - THEATRE_TOP
let STAIR_W = 1.0
let SKENE_Z = 14.0
let WEDGES = 12
let GRASS = float3(0.5, 0.5, 0.31)

// the bowl turns as revolve and rot_y do: its first end lies at this angle, the back of the bowl at 90
let BOWL_START = 90.0 - 0.5 * THEATRE_SPAN

def zone_rows(z : int) : int => z == 0 ? THEATRE_ZONES.x : z == 1 ? THEATRE_ZONES.y : THEATRE_ZONES.z

// the front edge and the seat height of each row: (r, y)
def rows() : array<float2> {
    var p : array<float2>
    var r = THEATRE_FIRST
    var y = 0.0
    for (z in range(3)) {
        for (i in range(zone_rows(z))) {
            if (z > 0 && i == 0) {
                r += THEATRE_WALKWAY
                y += THEATRE_WALKWAY_RISE
            } else {
                y += THEATRE_ROW_RISE
            }
            p |> push(float2(r, y))
            r += THEATRE_ROW_DEPTH
        }
    }
    return <- p
}

// the profile of the seats, the walkways and the top wall, as (r, y)
def bowl_profile() : array<float2> {
    var p : array<float2>
    p |> push(float2(THEATRE_FIRST, FOOT))
    var last = float2(0.0)
    for (row in rows()) {
        if (last.x > 0.0) {
            // the back of the seat below, then a walkway where the zones meet
            p |> push(last)
            if (row.x > last.x) {
                p |> push(float2(row.x, last.y))
            }
        }
        p |> push(row)
        last = float2(row.x + THEATRE_ROW_DEPTH, row.y)
    }
    p |> push(last)
    p |> push(float2(THEATRE_BACK + 1.2, THEATRE_TOP))
    p |> push(float2(THEATRE_BACK + 1.2, THEATRE_TOP + WALL_H))
    p |> push(float2(THEATRE_OUT, THEATRE_TOP + WALL_H))
    p |> push(float2(THEATRE_OUT, FOOT))
    return <- p
}

// the bowl in wedges of three weathered tones: the wedges of one tone never touch
def bowl(tone : int) : Solid {
    let profile <- bowl_profile()
    let step = THEATRE_SPAN / float(WEDGES)
    var b = empty()
    for (k in range(WEDGES)) {
        if (k % 3 == tone) {
            b |= revolve(profile, angle = step, seg = 160).rot_y(BOWL_START + step * float(k))
        }
    }
    return paint(b, SEAT * (0.82 + 0.1 * float(tone)))
}

// grass on the walkways and on the top terrace, a hair over the stone
def overgrowth() : Solid {
    var g = empty()
    let all <- rows()
    for (i in range(1, length(all))) {
        if (all[i].x - all[i - 1].x > THEATRE_ROW_DEPTH + 0.1) {
            g |= ring_band(all[i - 1].x + THEATRE_ROW_DEPTH + 0.05, all[i].x - 0.1, all[i - 1].y)
        }
    }
    g |= ring_band(THEATRE_BACK + 0.05, THEATRE_BACK + 1.15, THEATRE_TOP)
    return paint(g, GRASS)
}

def ring_band(r0, r1, y : float) : Solid {
    let band = [float2(r0, y + 0.005), float2(r1, y + 0.005), float2(r1, y + 0.05), float2(r0, y + 0.05)]
    return revolve(band, angle = THEATRE_SPAN, seg = 160).rot_y(BOWL_START)
}

// a stairway over the rows of one zone along +x: a half step on each row, a hair above the seats
def stair(z : int) : Solid {
    var first = 0
    for (k in range(z)) {
        first += zone_rows(k)
    }
    let all <- rows()
    var top : array<float2>
    var bottom : array<float2>
    let d = THEATRE_ROW_DEPTH
    for (i in range(first, first + zone_rows(z))) {
        let r = all[i].x
        let y = all[i].y
        let up = i + 1 < first + zone_rows(z) ? all[i + 1].y : y
        top |> push(float2(r + 0.005, y + 0.06))
        top |> push(float2(r + 0.5 * d, y + 0.06))
        top |> push(float2(r + 0.5 * d, y + 0.5 * THEATRE_ROW_RISE))
        top |> push(float2(r + d - 0.06, y + 0.5 * THEATRE_ROW_RISE))
        if (up > y) {
            top |> push(float2(r + d - 0.06, up + 0.06))
        }
        bottom |> push(float2(r + 0.005, y + 0.005))
        bottom |> push(float2(r + d - 0.005, y + 0.005))
        if (up > y) {
            bottom |> push(float2(r + d - 0.005, up + 0.005))
        }
    }
    for (i in range(length(bottom))) {
        top |> push(bottom[length(bottom) - 1 - i])
    }
    return extrude(top, STAIR_W).rot_x(-90.0)
}

def stairs() : Solid {
    var s = empty()
    let wedges = [12, 22, 22]
    for (z in range(3)) {
        let st = stair(z)
        for (k in range(1, wedges[z])) {
            s |= st.rot_y(BOWL_START + THEATRE_SPAN * float(k) / float(wedges[z]))
        }
    }
    return s
}

// patches where the seats are gone and the hill shows through
def decay(seed : int) : Solid {
    var d = empty()
    for (i in range(9)) {
        let a = (BOWL_START + 15.0 + (THEATRE_SPAN - 30.0) * h01(seed, i)) * PI / 180.0
        let r = THEATRE_BACK - 16.0 * h01(seed, 20 + i) * h01(seed, 20 + i)
        let y = THEATRE_TOP * (r - THEATRE_FIRST) / (THEATRE_BACK - THEATRE_FIRST) + 0.6
        d |= boulder(seed, 40 + i, float3(3.0 + 3.0 * h01(seed, 60 + i), 1.4, 2.5 + 2.0 * h01(seed, 70 + i))).rot_y(360.0 * h01(seed, 80 + i)).at(r * cos(a), y, -r * sin(a))
    }
    return paint(d, EARTH)
}

// the wall that closes an end of the bowl, built along +x; blind arches on its outer face (+z)
def end_wall(seed : int) : Solid {
    let poly = [float2(THEATRE_FIRST - 0.4, FOOT), float2(THEATRE_OUT, FOOT), float2(THEATRE_OUT, THEATRE_TOP + WALL_H + 0.3),
                float2(THEATRE_FIRST - 0.4, 1.6)]
    var w = extrude(poly, 3.0).rot_x(-90.0)
    for (i in range(4)) {
        let r = 19.0 + 8.5 * float(i)
        let top = 1.6 + (THEATRE_TOP + WALL_H - 1.3) * (r - THEATRE_FIRST) / (THEATRE_OUT - THEATRE_FIRST)
        let h = 0.55 * top
        let arch = box(3.0, h, 2.4).at(0.0, 0.5 * h - 0.3, 0.0) | cylinder(1.5, 2.4, seg = 16).rot_x(90.0).at(0.0, h - 0.3, 0.0)
        w -= paint(arch.at(r, 0.0, 1.5), LIMESTONE * 0.62)
    }
    return paint(w, shade(LIMESTONE, seed, 3))
}

def orchestra() : Solid {
    let gutter = [float2(THEATRE_ORCH + 0.01, -0.6), float2(THEATRE_FIRST - 0.01, -0.6), float2(THEATRE_FIRST - 0.01, 0.0), float2(THEATRE_FIRST - 0.2, 0.0),
                  float2(THEATRE_FIRST - 0.2, -0.25), float2(THEATRE_ORCH + 0.25, -0.25), float2(THEATRE_ORCH + 0.25, 0.0), float2(THEATRE_ORCH + 0.01, 0.0)]
    var o = paint(revolve(gutter, seg = 96), SEAT * 0.92)
    o |= paint(cylinder(THEATRE_ORCH, 0.6, seg = 96).at(0.0, -0.32, 0.0), float3(0.74, 0.64, 0.46))
    return o | paint(cylinder(0.7, 0.35, seg = 16).at(0.0, 0.1, 0.0), SEAT)
}

// the stage building: a long hall of rooms behind a row of thin columns, wings at its ends, ramps at the sides
def skene(seed : int) : Solid {
    let z0 = SKENE_Z
    let z1 = SKENE_Z + 7.5
    var s = masonry(seed, 1, float2(-13.0, z0), float2(-8.0, z0), 0.8, 4.0) | masonry(seed, 2, float2(-6.3, z0), float2(-0.9, z0), 0.8, 3.0)
    s |= masonry(seed, 3, float2(0.9, z0), float2(6.3, z0), 0.8, 2.5) | masonry(seed, 4, float2(8.0, z0), float2(13.0, z0), 0.8, 4.5)
    s |= masonry(seed, 5, float2(-13.0, z1), float2(13.0, z1), 0.8, 5.0)
    for (i in range(5)) {
        let x = -13.0 + 6.5 * float(i)
        s |= masonry(seed, 10 + i, float2(x, z0 + 0.45), float2(x, z1 - 0.45), 0.7, i == 0 || i == 4 ? 4.5 : 2.4)
    }
    for (side in [-1.0, 1.0]) {
        s |= masonry(seed, 20 + int(side), float2(side * 16.5, z0 - 2.5), float2(side * 16.5, z1), 0.8, 3.0)
        s |= masonry(seed, 30 + int(side), float2(side * 13.5, z0 - 2.5), float2(side * 16.1, z0 - 2.5), 0.8, 2.0)
        let ramp = convex([float3(side * 13.6, 0.0, 9.4), float3(side * 13.6, 0.0, 11.9), float3(side * 13.6, 3.0, 9.4), float3(side * 13.6, 3.0, 11.9),
                           float3(side * 23.0, -0.3, 9.4), float3(side * 23.0, -0.3, 11.9)])
        s |= paint(ramp, shade(LIMESTONE, seed, 40))
    }
    // the proskenion: a step, thin columns, a part of the beam they carried
    s |= paint(box(26.0, 0.3, 1.3).at(0.0, 0.0, 11.8), shade(LIMESTONE, seed, 41))
    for (i in range(14)) {
        let x = -11.9 + 1.83 * float(i)
        let k = h01(seed, 50 + i)
        let h = k < 0.55 || i < 6 ? 3.4 : 0.4 + 2.6 * k * k
        s |= paint(cylinder(0.24, h, seg = 10).at(x, 0.15 + GAP + 0.5 * h, 11.8), shade(MARBLE, seed, 51 + i))
    }
    s |= paint(box(9.0, 0.5, 0.9).at(-6.5, 3.55 + 0.25 + 2.0 * GAP, 11.8), shade(MARBLE, seed, 70))
    // the gates of the two side passages, one of them half fallen
    for (side in [-1.0, 1.0]) {
        for (k in range(3)) {
            let fallen = side > 0.0 && k == 2
            let h = fallen ? 1.6 : 4.2
            s |= paint(box(0.9, h, 0.9).at(side * 27.0, 0.5 * h - 0.2, 11.5 + 3.0 * float(k)), shade(LIMESTONE, seed, 80 + k))
        }
        let lintel = box(1.0, 0.6, side > 0.0 ? 3.9 : 6.9).at(side * 27.0, 4.0 + 0.3 + GAP, side > 0.0 ? 13.0 : 14.5)
        s |= paint(lintel, shade(LIMESTONE, seed, 90))
    }
    return s
}

[model_generator]
def theatre_ruin(seed : int = 5) : Node {
    let holes = decay(seed)
    var t = ((paint(stairs(), SEAT * 0.94) | overgrowth()) - holes) | orchestra()
    t |= end_wall(seed).at(0.0, 0.0, 1.51).rot_y(BOWL_START) | end_wall(seed + 1).mirror_z().at(0.0, 0.0, -1.51).rot_y(BOWL_START + THEATRE_SPAN)
    t |= skene(seed)
    t |= paint(rubble(seed + 1, 45, float2(34.0, 12.0), float2(17.5, 5.5), 1.0).at(0.0, 0.0, 19.0), shade(LIMESTONE, seed, 6))
    for (i in range(6)) {
        t |= paint(fallen_drum(0.24, 0.8 + 0.6 * h01(seed, 600 + i), 360.0 * h01(seed, 610 + i), 10).at(-14.0 + 28.0 * h01(seed, 620 + i), 0.0, 9.0 + 1.5 * h01(seed, 630 + i)), MARBLE)
    }
    let root = node("theatre", t).collider(mesh_shape())
    for (tone in range(3)) {
        root.child("seats{tone}", bowl(tone) - holes, pivot(float3(0.0))).collider(mesh_shape())
    }
    return root
}
