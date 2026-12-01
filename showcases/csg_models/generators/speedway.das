options gen2
require csg
require engine.gen_geometry.mesh_structures
require surf
require math

// A NASCAR-style tri-oval in miniature, meters, Y up, the front stretch toward +Z. The racing surface, the apron and
// the lines are surf rings: four bands lofted around the oval through banked cross-sections and stitched into closed
// shells, the start/finish line painted on; the SAFER barrier, the striped outer wall and the catch fence are swept
// along the banked outer edge. The grandstand, the pit road, the garages and the scoring pylon are csg. UVs are world
// scale, a real metre per uv unit at 1:30: u along the course and v across on the track, the walls and the grass bank.

let L = 6.0          // between the turn centers, along x
let R = 2.4          // the centerline's turn radius
let BOW = 0.45       // the front stretch's tri-oval bulge
let W = 0.7          // racing surface width
let APRON = 0.18
let Y0 = 0.02        // height of the racing surface's inner edge
let YA = 0.012       // height of the apron's inner edge
let TURN_BANK = 24.0
let FRONT_BANK = 9.0
let BACK_BANK = 5.0
let NS = 30          // stations per straight
let NT = 36          // stations per turn
let UV_M = 30.0      // uv units per model metre: 1:30, a half-mile short track

// lateral offsets from the centerline, outward
let S_AI = -0.5 * W - APRON
let S_YI = -0.5 * W - 0.022 // the yellow line, on the apron clear of its fold into the racing surface
let S_YO = -0.5 * W - 0.009
let S_TI = -0.5 * W
let S_L1 = -0.5 * W + 0.13
let S_L2 = -0.5 * W + 0.142
let S_TO = 0.5 * W

// one colour per texture kind, so each kind is a material of its own
let ASPHALT = float3(0.06, 0.06, 0.065)
let APRON_GREY = float3(0.32, 0.32, 0.33)
let CONCRETE = float3(0.55, 0.55, 0.53)
let PAINT_WHITE = float3(0.85, 0.85, 0.85)
let YELLOW = float3(0.85, 0.62, 0.02)
let WALL_WHITE = float3(0.88, 0.88, 0.86)
let RED = float3(0.65, 0.02, 0.03)
let BLUE = float3(0.02, 0.10, 0.50)
let SEAT_RED = float3(0.6, 0.04, 0.05)
let SEAT_BLUE = float3(0.04, 0.12, 0.46)
let GRASS = float3(0.06, 0.30, 0.05)
let STEEL = float3(0.45, 0.46, 0.48)
let GLASS = float3(0.45, 0.55, 0.62)
let DARK = float3(0.08, 0.08, 0.09)
let WATER = float3(0.03, 0.12, 0.22)
let BUILDING_WHITE = float3(0.8, 0.8, 0.78)

struct Station {
    c : float2      // centerline (x, z)
    n : float2      // outward, unit
    bank : float    // degrees
}

def tint(a : Solid; c : float3) : Solid => a.rgb(c.x, c.y, c.z)
def tint(a : Sheet; c : float3) : Sheet => a.rgb(c.x, c.y, c.z)

def smooth01(t : float) : float {
    let s = clamp(t, 0.0, 1.0)
    return s * s * (3.0 - 2.0 * s)
}

// a turn's bank climbs from the straight before it over its first 35 % and falls to the straight after over its last
def turn_bank(f, before, after : float) : float {
    if (f < 0.5) {
        return before + (TURN_BANK - before) * smooth01(f / 0.35)
    }
    return after + (TURN_BANK - after) * smooth01((1.0 - f) / 0.35)
}

def stations() : array<Station> {
    var out : array<Station>
    for (i in range(NS)) {
        let x = -0.5 * L + L * float(i) / float(NS)
        let a = PI * x / L
        let dz = -BOW * PI / L * sin(2.0 * a)
        out |> push(Station(c = float2(x, R + BOW * cos(a) * cos(a)), n = normalize(float2(-dz, 1.0)), bank = FRONT_BANK))
    }
    for (i in range(NT)) {
        let f = float(i) / float(NT)
        let n = float2(cos(0.5 * PI - PI * f), sin(0.5 * PI - PI * f))
        out |> push(Station(c = float2(0.5 * L, 0.0) + n * R, n = n, bank = turn_bank(f, FRONT_BANK, BACK_BANK)))
    }
    for (i in range(NS)) {
        out |> push(Station(c = float2(0.5 * L - L * float(i) / float(NS), -R), n = float2(0.0, -1.0), bank = BACK_BANK))
    }
    for (i in range(NT)) {
        let f = float(i) / float(NT)
        let n = float2(cos(-0.5 * PI - PI * f), sin(-0.5 * PI - PI * f))
        out |> push(Station(c = float2(-0.5 * L, 0.0) + n * R, n = n, bank = turn_bank(f, BACK_BANK, FRONT_BANK)))
    }
    return <- out
}

def at_station(s : Station; off, h : float) : float3 => float3(s.c.x + s.n.x * off, h, s.c.y + s.n.y * off)

// the racing surface: level across at its inner edge, banked outward
def surface_h(s : Station; off : float) : float => Y0 + (off - S_TI) * tan(s.bank * PI / 180.0)

// the apron: a slope from its inner edge to 2 mm under the racing surface's inner edge, so the two meet in a crossing
def apron_h(off : float) : float => YA + (Y0 - 0.002 - YA) * (off - S_AI) / (S_TI - S_AI)

// a corner of a cross-section: a lateral offset and a height over the ground, the racing surface or the apron
struct Corner {
    off : float
    on : int // 0 the ground, 1 the racing surface, 2 the apron
    y : float
}

def corner_at(s : Station; c : Corner) : float3 {
    return at_station(s, c.off, c.y + (c.on == 1 ? surface_h(s, c.off) : c.on == 2 ? apron_h(c.off) : 0.0))
}

def loop_length(pts : array<float3>) : float {
    var n = 0.0
    for (i in range(length(pts))) {
        n += length(pts[(i + 1) % length(pts)] - pts[i])
    }
    return n
}

// a closed ring around the oval through four corners per section, a lofted sheet per side
def ring_shell(st : array<Station>; cs : array<Corner>; top, sides : float3) : Shell {
    var faces : array<Sheet>
    for (k in range(4)) {
        var secs : array<Curve>
        for (s in st) {
            secs |> push(polyline([corner_at(s, cs[k]), corner_at(s, cs[(k + 1) % 4])]))
        }
        faces |> push(tint(loft(secs, closed = true), k == 1 ? top : sides))
    }
    return stitch(faces)
}

// u along a loop of length n and v across a width w, in uv units, from a sheet's u across and v along on [0, 1]; the
// loop takes a whole number of units, so a tiling texture meets itself where it closes
def uv_along(a : Solid; n, w : float) : Solid => a.uv_rotate(-90.0).uv_scale(floor(n * UV_M + 0.5), -w * UV_M)

// uv by the ring's top side, corners 1 to 2: a lofted sheet's u runs across a section by arc length and its v around
// by the chords averaged over its corners, so the loop is that of the side's middle
def ring_uv(a : Solid; st : array<Station>; cs : array<Corner>) : Solid {
    var mid : array<float3>
    var across = 0.0
    for (s in st) {
        mid |> push(0.5 * (corner_at(s, cs[1]) + corner_at(s, cs[2])))
        across += length(corner_at(s, cs[2]) - corner_at(s, cs[1]))
    }
    return a.uv_along(loop_length(mid), across / float(length(st)))
}

// a painted line: a band 3 mm thick lofted through the surface it lies on, which cuts it halfway
def stripe(st : array<Station>; o0, o1 : float; on : int; c : float3) : Solid {
    let cs = [Corner(off = o0, on = on, y = -0.0015), Corner(off = o0, on = on, y = 0.0015), Corner(off = o1, on = on, y = 0.0015),
              Corner(off = o1, on = on, y = -0.0015)]
    return ring_uv(solid(ring_shell(st, cs, c, c)), st, cs)
}

// the racing surface and the apron are rings of their own, so each takes uv across at its own width; the apron reaches
// 3 mm into the racing surface's ring and 2 mm below the ground, so no face of the two lies on another
def track(st : array<Station>) : Solid {
    let road = [Corner(off = S_TI, on = 0, y = 0.0), Corner(off = S_TI, on = 1, y = 0.0), Corner(off = S_TO, on = 1, y = 0.0),
                Corner(off = S_TO, on = 0, y = 0.0)]
    // the start/finish line across the front stretch's peak, then two rows of checkers over the racing surface
    let zf = R + BOW
    var ring = ring_shell(st, road, ASPHALT, CONCRETE).paint([float2(-0.012, zf - 0.7), float2(0.012, zf - 0.7), float2(0.012, zf + 0.7),
                                                              float2(-0.012, zf + 0.7)], PAINT_WHITE, plane = xz)
    let sq = W / 28.0
    for (row in range(2)) {
        for (k in range(14)) {
            let x = 0.016 + sq * float(row)
            let z = zf + S_TI + sq * float(2 * k + row % 2)
            ring = ring.paint([float2(x, z), float2(x + sq, z), float2(x + sq, z + sq), float2(x, z + sq)], PAINT_WHITE, plane = xz)
        }
    }
    let apron = [Corner(off = S_AI, on = 0, y = -0.002), Corner(off = S_AI, on = 2, y = 0.0), Corner(off = S_TI + 0.003, on = 2, y = 0.0),
                 Corner(off = S_TI + 0.003, on = 0, y = -0.002)]
    var surface = ring_uv(solid(ring), st, road) | ring_uv(solid(ring_shell(st, apron, APRON_GREY, CONCRETE)), st, apron)
    surface |= stripe(st, S_L1, S_L2, 1, PAINT_WHITE) | stripe(st, S_YI, S_YO, 2, YELLOW)
    return surface.mat(2)
}

// a rectangle in the sweep's profile plane: x outward from the edge, y up
def profile(x0, x1, y0, y1, sgn : float) : Curve {
    return polyline([float2(sgn * x0, y0), float2(sgn * x1, y0), float2(sgn * x1, y1), float2(sgn * x0, y1)], xy, closed = true)
}

// the rectangle swept along the loop path of length lp, uv along it and around the rectangle
def swept(path : Curve; lp, x0, x1, y0, y1, sgn : float) : Solid {
    return solid(sweep(profile(x0, x1, y0, y1, sgn), path)).uv_along(lp, 2.0 * (x1 - x0 + y1 - y0))
}

// the barrier, the wall with its stripes and the fence, swept along the racing surface's outer edge
def outside_wall(st : array<Station>) : Solid {
    var edge : array<float3>
    for (s in st) {
        edge |> push(at_station(s, S_TO, surface_h(s, S_TO)))
    }
    let path = curve(edge, closed = true)
    let lp = loop_length(edge)
    // the sweep's profile x is up cross the start tangent: outward or inward by the travel direction
    let t0 = normalize(edge[1] - edge[0])
    let sgn = dot(cross(float3(0.0, 1.0, 0.0), t0), float3(st[0].n.x, 0.0, st[0].n.y)) > 0.0 ? 1.0 : -1.0
    // the parts overlap by 3 mm, a few times the chord sag at this size, so no two surfaces nearly touch
    let wall = tint(swept(path, lp, -0.006, 0.035, -0.5, 0.1, sgn).cut_below(0.0005), WALL_WHITE)
    let safer = tint(swept(path, lp, -0.026, -0.003, -0.014, 0.05, sgn), WALL_WHITE)
    let red = tint(swept(path, lp, -0.009, -0.003, 0.055, 0.066, sgn), RED)
    let blue = tint(swept(path, lp, -0.009, -0.003, 0.076, 0.087, sgn), BLUE)
    let fence = tint(swept(path, lp, 0.0135, 0.0165, 0.096, 0.23, sgn), GLASS).mat(3)
    let tri = [float3(0.025, 0.07, 0.0), float3(0.65, -0.555, 0.0), float3(0.025, -0.555, 0.0)]
    let slope = polyline([float2(sgn * tri[0].x, tri[0].y), float2(sgn * tri[1].x, tri[1].y), float2(sgn * tri[2].x, tri[2].y)], xy,
                         closed = true)
    let bank = tint(solid(sweep(slope, path)).uv_along(lp, loop_length(tri)).cut_below(0.004), GRASS).mat(2)
    var posts = empty()
    for (i in range(length(st))) {
        if (i % 4 == 0) {
            let p = at_station(st[i], S_TO + 0.015, surface_h(st[i], S_TO) + 0.1)
            posts |= cylinder(0.0045, 0.15, seg = 10).at(p.x, p.y + 0.07, p.z)
        }
    }
    return wall | safer | red | blue | fence | bank | tint(posts, STEEL).mat(4).uv_box(1.0 / UV_M)
}

// a flat strip along stations [first, last) between two offsets, from y0 to y1
def strip(st : array<Station>; first, last : int; off0, off1, y0, y1 : float) : Solid {
    var poly : array<float2>
    for (i in range(first, last)) {
        let p = at_station(st[i], off0, 0.0)
        poly |> push(float2(p.x, p.z))
    }
    for (j in range(first, last)) {
        let p = at_station(st[last - 1 - (j - first)], off1, 0.0)
        poly |> push(float2(p.x, p.z))
    }
    return extrude(poly, y1 - y0).at(0.0, 0.5 * (y0 + y1), 0.0)
}

def infield(st : array<Station>) : Solid {
    var poly : array<float2>
    for (s in st) {
        let p = at_station(s, S_AI + 0.005, 0.0)
        poly |> push(float2(p.x, p.z))
    }
    let grass = tint(extrude(poly, 0.005).at(0.0, 0.0035, 0.0), GRASS).mat(2)
    let pit_road = tint(strip(st, 2, NS - 1, S_AI - 0.03, S_AI - 0.30, 0.002, 0.009), APRON_GREY).mat(2)
    let pit_wall = tint(strip(st, 3, NS - 2, S_AI - 0.012, S_AI - 0.035, 0.003, 0.04), WALL_WHITE)
    let lake = tint(cylinder(1.0, 0.004, seg = 64).scale(0.9, 1.0, 0.45).at(-1.6, 0.0065, -0.3), WATER)
    return (grass | pit_road | pit_wall | lake).uv_box(1.0 / UV_M)
}

let TIERS = 14
let TIER_D = 0.055
let TIER_H = 0.03
let STAND_FRONT = S_TO + 0.22
let STAND_BACK = STAND_FRONT + TIER_D * float(TIERS)
let ROOF_Y = 0.62

// one closed stair profile lofted along the front stretch and capped: the tiers and the back wall in one surface
def stand_body(st : array<Station>; first, last : int) : Solid {
    var secs : array<Curve>
    for (i in range(first, last)) {
        var p : array<float3>
        p |> push(at_station(st[i], STAND_FRONT, 0.0))
        for (k in range(TIERS)) {
            let top = 0.035 + TIER_H * float(k)
            p |> push(at_station(st[i], STAND_FRONT + TIER_D * float(k), top))
            p |> push(at_station(st[i], STAND_FRONT + TIER_D * float(k + 1), top))
        }
        p |> push(at_station(st[i], STAND_BACK, ROOF_Y))
        p |> push(at_station(st[i], STAND_BACK + 0.08, ROOF_Y))
        p |> push(at_station(st[i], STAND_BACK + 0.08, 0.0))
        secs |> push(polyline(p, closed = true))
    }
    return tint(solid(cap(loft(secs))), CONCRETE).mat(2)
}

// seat rows in alternating colors on the tiers, a press box at the top, a roof over it all
def grandstand(st : array<Station>) : Solid {
    var stand = stand_body(st, 3, NS - 2)
    for (k in range(TIERS)) {
        let off = STAND_FRONT + TIER_D * float(k)
        let top = 0.035 + TIER_H * float(k)
        stand |= tint(strip(st, 4, NS - 3, off + 0.005, off + 0.042, top - 0.002, top + 0.007), k % 3 == 2 ? SEAT_RED : SEAT_BLUE)
    }
    stand |= tint(strip(st, 4, NS - 3, STAND_BACK - 0.12, STAND_BACK + 0.02, 0.5, 0.6), DARK)
    stand |= tint(strip(st, 4, NS - 3, STAND_BACK - 0.125, STAND_BACK - 0.118, 0.51, 0.59), GLASS).mat(3)
    stand |= tint(strip(st, 2, NS - 1, STAND_BACK - 0.32, STAND_BACK + 0.1, 0.615, 0.632), STEEL).mat(4)
    return stand.uv_box(1.0 / UV_M)
}

def garages() : Solid {
    let building = tint(box(1.4, 0.09, 0.26), BUILDING_WHITE) | tint(box(1.46, 0.014, 0.32).at(0.0, 0.05, 0.0), DARK)
    let doors = tint(box(0.09, 0.065, 0.01).linear(9, float3(0.15, 0.0, 0.0)).at(-0.6, -0.01, 0.13), DARK)
    let one = (building | doors).at(0.0, 0.045 + 0.004, 0.0)
    return one.at(-1.2, 0.0, R + 0.0) | one.at(1.2, 0.0, R + 0.0)
}

// the teams' haulers parked in two rows behind the garages, trailers in team colors
def haulers() : Solid {
    let colors = [float3(0.7, 0.05, 0.05), float3(0.05, 0.15, 0.6), float3(0.9, 0.7, 0.05), BUILDING_WHITE, float3(0.9, 0.35, 0.02),
                  float3(0.05, 0.4, 0.1), DARK]
    var out = empty()
    for (row in range(2)) {
        for (k in range(13)) {
            let trailer = tint(box(0.17, 0.05, 0.045).at(0.0, 0.029, 0.0), colors[(k * 3 + row * 2) % 7])
            let cab = tint(box(0.05, 0.04, 0.042).at(0.105, 0.025, 0.0), BUILDING_WHITE)
            out |= (trailer | cab).at(-1.9 + 0.31 * float(k), 0.0, 0.95 - 0.2 * float(row))
        }
    }
    return out
}

// the fans' motorhomes parked in rows in the infield
def motorhomes() : Solid {
    let colors = [BUILDING_WHITE, float3(0.78, 0.72, 0.6), float3(0.6, 0.62, 0.66)]
    var out = empty()
    for (row in range(6)) {
        for (k in range(14)) {
            let x = 0.75 + 0.16 * float(k) + 0.05 * float(row % 2)
            out |= tint(box(0.1, 0.04, 0.04).at(x, 0.024, -1.25 + 0.15 * float(row)), colors[(k + row * 2) % 3])
        }
    }
    return out
}

def pylon() : Solid {
    var p = tint(box(0.1, 0.7, 0.1).at(0.0, 0.35 + 0.004, 0.0), DARK)
    p |= tint(box(0.104, 0.035, 0.104).linear(8, float3(0.0, 0.07, 0.0)).at(0.0, 0.13, 0.0), BUILDING_WHITE)
    p |= tint(box(0.13, 0.03, 0.13).at(0.0, 0.715, 0.0), float3(0.7, 0.05, 0.05))
    return p
}

[model_generator]
def model() : Solid {
    set_quality(4.0)
    let st <- stations()
    var world = track(st) | outside_wall(st) | infield(st) | grandstand(st)
    world |= (garages().at(0.0, 0.0, -0.95) | haulers() | motorhomes() | pylon().at(0.0, 0.0, R + BOW - 1.05)).uv_box(1.0 / UV_M)
    return world
}
