options gen2
module land

require math

// The island under the balloons: meters, y up, the sea level at y = 0. A range of mountains runs along the north
// and down the west, rolling hills and a plain with fields lie inside it, two islets lie off shore. The terrain generator, the ruins, the fields and the game read the ground from here.

let LAND_SIZE = 2400.0

// The big sites, found by scans of natural_height (not part of the sample): the temple on the rock platform of the
// range that the plain and the ride see best, its front and long side turned to the plain; a small ruin on another
// platform; the theatre across the island from the temple, cut into the foot of the west range, open to the plain.
let TEMPLE_POS = float2(310.0, 640.0)
let TEMPLE_YAW = 60.0
// half sizes of the levelled top; the long side of the temple runs along its local z
let TEMPLE_TOP = float2(26.0, 46.0)
let TEMPLE_CLIFF = 22.0
// the retaining walls: from y0 to y1 along the +x side, then along the -x side
let TEMPLE_WALLS = float4(-30.0, 16.0, -4.0, 26.0)

let THEATRE_POS = float2(-575.0, -390.0)
let THEATRE_YAW = 79.0
let THEATRE_ORCH = 10.0
let THEATRE_ROW_DEPTH = 0.82
let THEATRE_ROW_RISE = 0.42
let THEATRE_ZONES = int3(18, 12, 10)
let THEATRE_WALKWAY = 2.2
let THEATRE_WALKWAY_RISE = 1.2
let THEATRE_SPAN = 210.0
let THEATRE_FIRST = THEATRE_ORCH + 0.8
let THEATRE_ROWS = THEATRE_ZONES.x + THEATRE_ZONES.y + THEATRE_ZONES.z
let THEATRE_BACK = THEATRE_FIRST + float(THEATRE_ROWS) * THEATRE_ROW_DEPTH + 2.0 * THEATRE_WALKWAY
// the walkway wall of a zone is the first rise of its rows
let THEATRE_TOP = float(THEATRE_ROWS - 2) * THEATRE_ROW_RISE + 2.0 * THEATRE_WALKWAY_RISE
let THEATRE_OUT = THEATRE_BACK + 2.6
let THEATRE_RIM = THEATRE_TOP + 1.3
// the level terrace of the stage before the bowl, in the frame of the theatre
let THEATRE_TERRACE = float4(-34.0, -4.0, 34.0, 25.0)

let RUIN_COUNT = 6
let RUIN_PLATFORM = float2(-410.0, 710.0)
let RUIN_SPACING = 300.0

// the plots of the fields: a lattice turned by FIELD_YAW with FIELD meters between its jittered corners
let FIELD = 50.0
let FIELD_YAW = 23.0
let FIELD_KINDS = 5
let FIELD_OLIVES = 4

// a small ruin: its middle, the radius of the flat ground around it, true among the fields of the plain
struct RuinSite {
    pos : float2
    radius : float
    plain : bool
    level : float
}

// the small ruins, filled on first use
var private ruinSites : array<RuinSite>

def h01(n : int) : float {
    var x = uint(n) * 747796405u + 2891336453u
    x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u
    x = (x >> 22u) ^ x
    return float(x >> 8u) / 16777216.0
}

def private smooth01(t : float) : float {
    let c = clamp(t, 0.0, 1.0)
    return c * c * (3.0 - 2.0 * c)
}

def private smax(a, b, k : float) : float {
    let h = clamp(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
    return lerp(b, a, h) + k * h * (1.0 - h)
}

// gradient noise, about -1..1 with features one unit apart; the four lattice corners are hashed at once
def private noise2(p : float2) : float {
    let p0 = floor(p)
    let f = p - p0
    let c = uint2(int2(p0))
    let w = f * f * (float2(3.0) - 2.0 * f)
    var h = (uint4(c.x, c.x + 1u, c.x, c.x + 1u) * uint4(1597334677u)) ^ (uint4(c.y, c.y, c.y + 1u, c.y + 1u) * uint4(3812015801u))
    h = (h ^ (h >> 16)) * uint4(2246822519u)
    h = h ^ (h >> 13)
    let gx = float4(int4(h & uint4(255u)) - int4(128))
    let gz = float4(int4((h >> 8) & uint4(255u)) - int4(128))
    let g = gx * (float4(f.x) - float4(0.0, 1.0, 0.0, 1.0)) + gz * (float4(f.y) - float4(0.0, 0.0, 1.0, 1.0))
    return lerp(lerp(g.x, g.y, w.x), lerp(g.z, g.w, w.x), w.y) / 110.0
}

def noise(x, z : float) : float => noise2(float2(x, z))

def private fbm(x, z : float; octaves : int) : float {
    var sum = 0.0
    var amp = 0.5
    var p = float2(x, z)
    for (o in range(octaves)) {
        sum += amp * noise2(p)
        // the next octave: twice the frequency, turned so that the lattices do not line up
        p = p.x * float2(1.6, -1.2) + p.y * float2(1.2, 1.6) + float2(17.3, 5.1)
        amp *= 0.5
    }
    return sum
}

def private ridges(x, z : float; octaves : int) : float {
    var sum = 0.0
    var amp = 0.6
    var weight = 1.0
    var p = float2(x, z)
    for (o in range(octaves)) {
        let n = 1.0 - abs(noise2(p))
        let crest = n * n * weight
        sum += amp * crest
        weight = clamp(crest * 1.6, 0.0, 1.0)
        p = p.x * float2(1.6, -1.2) + p.y * float2(1.2, 1.6) + float2(3.1, -7.7)
        amp *= 0.48
    }
    return sum
}

// the cosine and the sine of a turn by yawDeg, for turned
def turn(yawDeg : float) : float2 {
    let a = yawDeg * PI / 180.0
    return float2(cos(a), sin(a))
}

def turned(d, cs : float2) : float2 => float2(d.x * cs.x - d.y * cs.y, d.x * cs.y + d.y * cs.x)

def to_local(d : float2; yawDeg : float) : float2 => turned(d, turn(yawDeg))

let private TEMPLE_TURN = turn(TEMPLE_YAW)
let private THEATRE_TURN = turn(THEATRE_YAW)

def private segment_distance(p, a, b : float2) : float {
    let t = clamp(dot(p - a, b - a) / dot(b - a, b - a), 0.0, 1.0)
    return length(p - a - (b - a) * t)
}

// meters inland of the coast line of the main island, negative at sea: a rounded box over the land, ragged by noise,
// with two bays and a long peninsula
def coast(x, z : float) : float {
    let w = float2(x + 120.0 * fbm(x * 0.0011 + 4.1, z * 0.0011, 2), z + 120.0 * fbm(x * 0.0011, z * 0.0011 + 9.4, 2))
    let q = abs(w - float2(-20.0, 170.0)) - float2(960.0, 820.0) + float2(480.0)
    var s = 480.0 - length(max(q, float2(0.0))) - min(max(q.x, q.y), 0.0) + 230.0 * fbm(w.x * 0.0015 + 7.0, w.y * 0.0015, 3)
    s = smax(s, 95.0 - segment_distance(w, float2(600.0, -280.0), float2(960.0, -480.0)), 90.0)
    let bays = fixed_array<float3>(float3(80.0, -980.0, 360.0), float3(1080.0, 420.0, 300.0))
    for (b in bays) {
        s = -smax(-s, b.z - length(w - b.xy), 120.0)
    }
    return s + 70.0 * fbm(w.x * 0.0045 + 1.0, w.y * 0.0045, 3) + 14.0 * noise(x * 0.022, z * 0.022)
}

// the sea floor sinks away from the shore, so the water darkens before the end of the land
def private sea_bed(s : float) : float => 1.5 + 0.012 * s - 100.0 * smooth01(-s / 400.0)

// the land before the building sites are cut into it
def natural_height(x, z : float) : float {
    // warped coordinates give the hills irregular shapes, not waves
    let wx = x + 110.0 * fbm(x * 0.0015 + 11.3, z * 0.0015, 2)
    let wz = z + 110.0 * fbm(x * 0.0015, z * 0.0015 - 7.9, 2)
    let rolling = clamp(0.5 + 0.9 * fbm(wx * 0.0017, wz * 0.0017, 6), 0.0, 1.0)
    var h = 6.0 + 95.0 * pow(rolling, 1.7)
    let mountains = max(smooth01((z - 430.0) / 480.0), 0.85 * smooth01((-x - 460.0) / 440.0))
    // crests on the higher hills
    h += 24.0 * (1.0 - mountains) * (ridges(wx * 0.0045 + 1.1, wz * 0.0045 + 2.2, 3) - 0.35) * smooth01((h - 10.0) / 40.0)
    if (mountains > 0.0) {
        h += mountains * (20.0 + 190.0 * ridges(wx * 0.0021 + 3.7, wz * 0.0021 - 1.3, 5))
    }
    // gullies and knolls
    h += (4.0 + 14.0 * mountains) * fbm(x * 0.012 + 5.0, z * 0.012, 3) + 1.2 * noise(x * 0.05 + 3.0, z * 0.05)
    // steep shores under the mountains, beaches elsewhere
    let s = coast(x, z)
    h = lerp(sea_bed(s), h, smooth01(s / lerp(260.0, 140.0, smooth01(mountains * 2.0))))
    let islets = fixed_array<float3>(float3(-1060.0, 1040.0, 70.0), float3(1050.0, 1020.0, 55.0))
    for (c in islets) {
        let d = length(float2(x, z) - c.xy)
        // the noise moves the shore by 47 m at most
        if (d < c.z + 447.0) {
            let si = c.z - d + 20.0 * noise(x * 0.03, z * 0.03)
            if (si > -400.0) {
                h = max(h, lerp(sea_bed(si), 0.6 * c.z + 12.0 * fbm(x * 0.02, z * 0.02, 3), smooth01(si / 30.0)))
            }
        }
    }
    return h
}

let private TEMPLE_LEVEL = natural_height(TEMPLE_POS.x, TEMPLE_POS.y)
// the theatre sits deep in the slope, so that the hill holds its rim and most of its end walls
let private THEATRE_LEVEL = natural_height(THEATRE_POS.x, THEATRE_POS.y) - 14.0

def temple_level() : float => TEMPLE_LEVEL
def theatre_level() : float => THEATRE_LEVEL

// the frame of the temple: x across the top, y along it
def private temple_local(x, z : float) : float2 => turned(float2(x, z) - TEMPLE_POS, TEMPLE_TURN)

// 1 along the stretches of the long sides of the top that retaining walls hold straight, 0 elsewhere
def temple_walled(p : float2) : float {
    let span = p.x > 0.0 ? TEMPLE_WALLS.xy : TEMPLE_WALLS.zw
    return 1.0 - smooth01((max(span.x - p.y, p.y - span.y) + 4.0) / 6.0)
}

// how far a point lies outside the levelled top, negative inside, with a ragged edge but where the walls stand
def temple_outside(x, z : float) : float {
    let p = temple_local(x, z)
    let q = abs(p) - TEMPLE_TOP + float2(9.0)
    let rect = length(max(q, float2(0.0))) + min(max(q.x, q.y), 0.0) - 9.0
    return rect + (1.0 - temple_walled(p)) * (3.0 * noise(x * 0.035, z * 0.035) + noise(x * 0.12, z * 0.12))
}

// the top levelled, the flanks under its edge cut back into a cliff that the rocks of acropolis.das dress
def private temple_ground(x, z, h : float) : float {
    // past 300 m from the middle the top is more than 140 m away
    if (length(float2(x, z) - TEMPLE_POS) > 300.0) {
        return h
    }
    let out = temple_outside(x, z)
    if (out > 140.0) {
        return h
    }
    if (out <= 0.0) {
        return temple_level()
    }
    // the cut is deep under some stretches of the edge and shallow under others, and fades down the flanks
    let depth = TEMPLE_CLIFF * (0.35 + 0.65 * smooth01(0.5 + 1.2 * noise(x * 0.02 + 4.0, z * 0.02)))
    return h - depth * (1.0 - smooth01((out - 4.0) / 90.0))
}

// the angle from the back of the bowl, 0..180 degrees, and the distance from the middle of the orchestra
def theatre_polar(x, z : float) : float2 {
    let p = turned(float2(x - THEATRE_POS.x, z - THEATRE_POS.y), THEATRE_TURN)
    return float2(abs(atan2(p.x, -p.y)) * 180.0 / PI, length(p))
}

// the bowl and the stage terrace cut into the flank; the ground under the seats lies a little below them
def private theatre_ground(x, z, h : float) : float {
    // the turn of theatre_polar changes the distance by a rounding error only
    if (length(float2(x, z) - THEATRE_POS) > THEATRE_OUT + 81.0) {
        return h
    }
    let ar = theatre_polar(x, z)
    let r = ar.y
    if (r > THEATRE_OUT + 80.0) {
        return h
    }
    let level = theatre_level()
    let half = 0.5 * THEATRE_SPAN
    let seats = THEATRE_TOP * clamp((r - THEATRE_FIRST) / (THEATRE_BACK - THEATRE_FIRST), 0.0, 1.0)
    if (ar.x < half + 1.0 && r < THEATRE_OUT) {
        return clamp(h, level - 2.5, level + seats - 0.8)
    }
    // the banks of the cut rise from the rim and from the tops of the end walls, rough as the hill
    let bank = 1.1
    let rough = 2.0 * noise(x * 0.07, z * 0.07) + 0.7 * noise(x * 0.21, z * 0.21)
    var cut = level + THEATRE_RIM - 0.4 + bank * (r - THEATRE_OUT) + rough
    if (ar.x > half) {
        let a = (ar.x - half) * PI / 180.0
        let along = r * cos(a)
        let wall = 1.6 + (THEATRE_RIM - 1.0) * clamp((along - THEATRE_FIRST) / (THEATRE_OUT - THEATRE_FIRST), 0.0, 1.0)
        cut = level + wall - 0.3 + bank * (max(r * sin(a) - 3.2, 0.0) + max(along - THEATRE_OUT, 0.0)) + rough
    }
    let p = turned(float2(x - THEATRE_POS.x, z - THEATRE_POS.y), THEATRE_TURN)
    let lo = THEATRE_TERRACE.xy
    let hi = THEATRE_TERRACE.zw
    let outside = length(max(max(lo - p, p - hi), float2(0.0)))
    let terrace = level - 0.25
    let g = min(h, min(cut, terrace + bank * outside + max(rough, 0.0)))
    // the terrace is level: it takes a little fill where the floor dips
    return lerp(g, terrace, 1.0 - smooth01(outside / 8.0))
}

// a place for a small ruin: 1 a bench of the relief (a terrace, a shoulder or a saddle), 2 flat lowland, 0 neither
def private ruin_kind(p : float2) : int {
    if (coast(p.x, p.y) < 70.0) {
        return 0
    }
    let h = natural_height(p.x, p.y)
    var rough = 0.0
    var lo = h
    var hi = h
    for (k in range(8)) {
        let d = float2(cos(float(k) * PI / 4.0), sin(float(k) * PI / 4.0))
        rough = max(rough, abs(natural_height(p.x + 12.0 * d.x, p.y + 12.0 * d.y) - h))
        if (rough > 4.5) {
            return 0
        }
        let ring = natural_height(p.x + 60.0 * d.x, p.y + 60.0 * d.y)
        lo = min(lo, ring)
        hi = max(hi, ring)
    }
    return h > 25.0 && rough < 4.5 && (hi - lo > 14.0 || h - hi > 4.0) ? 1 : h < 40.0 && rough < 2.0 && hi - lo < 9.0 ? 2 : 0
}

// the first small ruin stands on the second platform of the scan, the others where a hash puts them: three more
// on knolls and benches of the relief, two among the fields of the plain
def private find_ruin_sites() {
    if (!empty(ruinSites)) {
        return
    }
    ruinSites |> push(RuinSite(pos = RUIN_PLATFORM, radius = 22.0, level = natural_height(RUIN_PLATFORM.x, RUIN_PLATFORM.y)))
    var counts = int2(1, 0)
    for (i in range(6000)) {
        if (length(ruinSites) == RUIN_COUNT) {
            break
        }
        let p = (float2(h01(2 * i), h01(2 * i + 1)) - float2(0.5)) * 2000.0
        var free = length(p - TEMPLE_POS) > 380.0 && length(p - THEATRE_POS) > 380.0
        for (s in ruinSites) {
            free = free && length(p - s.pos) > RUIN_SPACING
        }
        let kind = free ? ruin_kind(p) : 0
        if ((kind == 1 && counts.x < 4) || (kind == 2 && counts.y < 2)) {
            ruinSites |> push(RuinSite(pos = p, radius = 18.0 + 5.0 * h01(5000 + i), plain = kind == 2, level = natural_height(p.x, p.y)))
            counts += kind == 1 ? int2(1, 0) : int2(0, 1)
        }
    }
}

def ruin_count() : int {
    find_ruin_sites()
    return length(ruinSites)
}

// the small ruin of the site i, 2 and on (see site_position)
def ruin_site(i : int) : RuinSite {
    find_ruin_sites()
    return ruinSites[i - 2]
}

def private ruin_level(s : RuinSite) : float => s.level

def land_height(x, z : float) : float {
    var h = natural_height(x, z)
    h = temple_ground(x, z, h)
    h = theatre_ground(x, z, h)
    find_ruin_sites()
    for (s in ruinSites) {
        let d = length(float2(x, z) - s.pos)
        if (d < 2.0 * s.radius + 30.0) {
            h = lerp(h, ruin_level(s), 1.0 - smooth01((d - s.radius) / (s.radius + 28.0)))
        }
    }
    return h
}

// the ground under the middle of a site: 0 the temple, 1 the theatre, 2 and on the small ruins
def site_position(i : int) : float3 {
    if (i == 0) {
        return float3(TEMPLE_POS.x, temple_level(), TEMPLE_POS.y)
    }
    if (i == 1) {
        return float3(THEATRE_POS.x, theatre_level(), THEATRE_POS.y)
    }
    let s = ruin_site(i)
    return float3(s.pos.x, ruin_level(s), s.pos.y)
}

def site_count() : int => 2 + ruin_count()

// true on a building site or within margin meters of one
def on_site(x, z, margin : float) : bool {
    if (temple_outside(x, z) < margin) {
        return true
    }
    let ar = theatre_polar(x, z)
    if (ar.y < THEATRE_OUT + 12.0 + margin || length(turned(float2(x, z) - THEATRE_POS, THEATRE_TURN) - float2(0.0, 20.0)) < 38.0 + margin) {
        return true
    }
    find_ruin_sites()
    for (s in ruinSites) {
        if (length(float2(x, z) - s.pos) < s.radius + margin) {
            return true
        }
    }
    return false
}

// a corner of the field lattice: the lines of the lattice lie at uneven steps, the corners move a little more
def field_corner(i, j : int) : float2 {
    let lines = float2(float(i) + 0.4 * h01(i + 8800), float(j) + 0.4 * h01(j + 8900))
    let jitter = float2(h01(7 * i + 131 * j + 9000), h01(13 * i + 71 * j + 9500)) - float2(0.5)
    return to_local((lines + 0.3 * jitter) * FIELD, FIELD_YAW)
}

// a hash joins some cells of the field lattice with the cell on their right into one plot
def field_wide(i, j : int) : bool => i % 2 == 0 && h01(41 * i + 1777 * j + 12500) < 0.4

// the first cell of the plot that the cell (i, j) belongs to
def field_plot_start(i, j : int) : int => i % 2 != 0 && field_wide(i - 1, j) ? i - 1 : i

// the crop of the plot of the cell (i, j) of the field lattice: 0..FIELD_KINDS - 1, FIELD_OLIVES an olive grove, -1 no
// plot. The plots take the flattest lowland only and leave a few gaps.
def private field_kind(i, j : int) : int {
    let i0 = field_plot_start(i, j)
    if (h01(31 * i0 + 977 * j + 12000) < 0.07) {
        return -1
    }
    let span = field_wide(i0, j) ? 2 : 1
    var lo = 1000.0
    var hi = -1000.0
    var c = float2(0.0)
    for (k in range(2 * span + 2)) {
        let q = field_corner(i0 + k % (span + 1), j + k / (span + 1))
        let h = land_height(q.x, q.y)
        c += q / float(2 * span + 2)
        lo = min(lo, h)
        hi = max(hi, h)
    }
    if (hi > 60.0 || hi - lo > 7.0 || coast(c.x, c.y) < 70.0 || on_site(c.x, c.y, 35.0)) {
        return -1
    }
    return int(float(FIELD_KINDS) * h01(17 * i0 + 389 * j + 13000))
}

// the corners of the cell (i, j), in turn from the corner (i, j)
def field_cell(i, j : int) : float2[4] {
    return fixed_array<float2>(field_corner(i, j), field_corner(i + 1, j), field_corner(i + 1, j + 1), field_corner(i, j + 1))
}

// the range of the field lattice that covers the island
def field_range() : int => int(0.5 * LAND_SIZE / FIELD) + 2

// the field_kind of each cell of the lattice in the field range, row by row; field_index finds a cell
def field_kinds() : array<int> {
    let n = field_range()
    var kinds : array<int>
    for (j in range(-n, n + 1)) {
        for (i in range(-n, n + 1)) {
            kinds |> push(field_kind(i, j))
        }
    }
    return <- kinds
}

def field_index(i, j : int) : int {
    let n = field_range()
    return (j + n) * (2 * n + 1) + i + n
}

// true when the lattice edge from the corner (i, j) along x (dir 0) or z (dir 1) is an edge of a plot: kind is the
// field_kind of the cell (i, j), other the one of the cell across the edge
def field_edge_borders(i, j, dir, kind, other : int) : bool {
    let inner = dir == 1 && field_plot_start(i, j) != i
    return (kind >= 0 || other >= 0) && !inner
}

// what runs along the lattice edge from the corner (i, j) to the next one along x (dir 0) or z (dir 1) where it
// borders a plot: 0 nothing, 1 a stone wall, 2 a dirt path, 3 a row of trees
def field_edge(i, j, dir : int) : int {
    let k = h01(53 * i + 1709 * j + 7 * dir + 14000)
    return k < 0.3 ? 1 : k < 0.45 ? 2 : k < 0.62 ? 3 : 0
}

// the tone of the ground on one ramp: 0 olive-green scrub in hollows and on north slopes, through dry gold and
// straw to 1, pale limestone on steep faces and crests. Crest is the curvature of the ground over 5 m,
// positive on ridges.
def ground_tone(x, z, h : float; n : float3; crest : float) : float {
    let slope = 1.0 - n.y
    var v = 0.36 + 0.5 * fbm(x * 0.003 + 3.0, z * 0.003, 4) + 0.12 * noise(x * 0.018, z * 0.018)
    v += 1.3 * slope - 0.3 * n.z + 12.0 * crest + 0.0005 * (h - 80.0)
    // pale scree under the cliffs of the temple top; past 300 m it is under zero
    if (length(float2(x, z) - TEMPLE_POS) < 300.0) {
        v = max(v, 1.0 - 0.025 * temple_outside(x, z))
    }
    return clamp(v, 0.0, 1.0)
}

// the color of a tone, sRGB
def ground_color(v : float) : float3 {
    let keys = fixed_array<float3>(float3(0.42, 0.45, 0.25), float3(0.6, 0.56, 0.31), float3(0.74, 0.62, 0.34), float3(0.8, 0.67, 0.38),
                                   float3(0.82, 0.72, 0.5), float3(0.84, 0.79, 0.68))
    let t = clamp(v, 0.0, 1.0) * 5.0
    let k = min(int(t), 4)
    return lerp(keys[k], keys[k + 1], float3(t - float(k)))
}
