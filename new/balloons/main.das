require engine.core
require engine.arcball_camera
require generators.land

// A balloon festival over a Greek island. Every model comes from a generator under generators/: the project
// stores no meshes. The camera rides one balloon: hold the right mouse button to look around, the wheel zooms.

let BALLOONS = 56
// the ridden balloon flies a loop past the sights; its companions fly the loop beside it, the others fly circles
let RIDE_SPEED = 11.0 // meters per second
let RIDE_CLEARANCE = 40.0
let RIDE_LEAD = 110.0 // the ride starts this many meters before the theatre
let LOOP_SAMPLES = 512
// the companions: meters to the side of the loop, meters ahead, meters higher
let COMPANIONS = fixed_array<float3>(float3(55.0, 30.0, 8.0), float3(-55.0, -60.0, -6.0), float3(100.0, -20.0, 15.0), float3(-100.0, 70.0, 12.0),
                                     float3(145.0, 90.0, -4.0), float3(-145.0, -110.0, 20.0))
let DRIFT = 3.4 // meters per second along the circles
let CLEARANCE = 45.0
// balloons whose paths come within MEET meters fly at least SPACING meters apart in height
let MEET = 26.0
let SPACING = 34.0
let VIEW = float3(0.6, 0.0, 0.0) // the camera at the start: pitch (down), yaw, roll
let VIEW_DISTANCE = 44.0
let VIEW_SIDE = 12.0 // the ridden balloon stands this far left of the middle of the view

// shape, pattern, gores and three colors of each kind of balloon
let KINDS = [(0, 1, 18, 0xd42a20, 0xf2c12e, 0x1e4f9c), (1, 2, 16, 0x2a8c4a, 0xf5f1e6, 0xd8402a), (0, 3, 16, 0x1d3f8f, 0xf2b630, 0xf5f1e6),
             (2, 0, 12, 0xe8612c, 0xf6e7c8, 0x2b2b2b), (0, 4, 16, 0x6c2a85, 0xf0d43a, 0x6c2a85), (1, 5, 16, 0x2b9ad6, 0xf7f7f2, 0xe03030),
             (0, 0, 24, 0xf7f7f2, 0xcc1f2b, 0x1d3f8f), (2, 2, 18, 0xf2c12e, 0xe8612c, 0xb3202a), (1, 1, 15, 0x1f7a5c, 0xf2e3b3, 0x8a3a1c),
             (0, 5, 16, 0x15202c, 0xf2b630, 0xd52a1e)]

let CYPRESS = 0
let OLIVE = 1
let PINE = 2
let BROOM = 3
let BOULDER_CLUSTERS = 40
let OUTCROPS = 200
let TERRAIN_STRIPS = 2

// a balloon on a lane of the loop (lane 0 the ridden one) or, with lane -1, on a circle
struct Flight {
    node : NodeId
    lane : int
    // on the loop: meters ahead; on a circle: radians
    phase : float
    center : float2
    radius : float
    // radians per second on a circle
    speed : float
    height : float
}

var flights : array<Flight>
// the loop at equal steps (x, height, z), the direction to its left at each step, the height of each lane there
var loop : array<float3>
var loopSides : array<float2>
var lanes : array<array<float>>
// meters to the side of the loop of each lane
var laneSides : array<float>
var loopStep = 0.0
var cameraNode : NodeId
var flightTime = 0.0
var trees : array<array<PrefabId>>
var boulders : array<PrefabId>

def flight_position(f : Flight; t : float) : float3 {
    let bob = 3.0 * sin(0.05 * t + 7.0 * f.phase)
    if (f.lane < 0) {
        let a = f.phase + f.speed * t
        return float3(f.center.x + f.radius * cos(a), f.height + bob, f.center.y + f.radius * sin(a))
    }
    let s = (f.phase + RIDE_SPEED * t) / loopStep
    let i = (int(floor(s)) % LOOP_SAMPLES + LOOP_SAMPLES) % LOOP_SAMPLES
    let j = (i + 1) % LOOP_SAMPLES
    let u = s - floor(s)
    let side = normalize(lerp(loopSides[i], loopSides[j], float2(u)))
    let p = lerp(loop[i].xz, loop[j].xz, float2(u)) + side * laneSides[f.lane]
    return float3(p.x, lerp(lanes[f.lane][i], lanes[f.lane][j], u) + (f.lane == 0 ? 0.0 : bob), p.y)
}

// the point on a ray from the middle of the island that lies the given meters inland of the coast
def coast_point(middle, dir : float2; inland : float) : float2 {
    var lo = 0.0
    var hi = 1400.0
    for (k in range(20)) {
        let mid = 0.5 * (lo + hi)
        let p = middle + dir * mid
        if (coast(p.x, p.y) > inland) {
            lo = mid
        } else {
            hi = mid
        }
    }
    return middle + dir * lo
}

// the stops of the loop: above the theatre, along the diagonal of the island to the temple and past it at the
// height of its columns, then round along the coast back to the theatre
def loop_stops() : array<float3> {
    let theatre = site_position(1)
    let temple = site_position(0)
    let middle = 0.5 * (theatre.xz + temple.xz)
    var stops : array<float3>
    stops |> push(theatre + float3(0.0, 75.0, 0.0))
    for (t in [0.3, 0.55, 0.78]) {
        let p = lerp(theatre.xz, temple.xz, float2(t))
        stops |> push(float3(p.x, land_height(p.x, p.y) + 60.0, p.y))
    }
    let along = normalize(temple.xz - theatre.xz)
    let by = temple.xz + float2(along.y, -along.x) * 110.0
    stops |> push(float3(by.x, temple.y + 14.0, by.y))
    let start = atan2(temple.z - middle.y, temple.x - middle.x)
    for (k in range(1, 7)) {
        let a = start - PI * float(k) / 7.0
        let p = coast_point(middle, float2(cos(a), sin(a)), 160.0)
        stops |> push(float3(p.x, land_height(p.x, p.y) + 55.0, p.y))
    }
    return <- stops
}

def catmull_rom(p0, p1, p2, p3 : float3; t : float) : float3 {
    return 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)
}

// the heights of a lane of the loop: its own height or higher, clear of the ground around it, changing gently
def lane_heights(side, lift : float) : array<float> {
    var need : array<float>
    for (q, d in loop, loopSides) {
        var top = 0.0
        for (k in range(5)) {
            let p = q.xz + d * side + 25.0 * float2(k == 1 ? 1.0 : k == 2 ? -1.0 : 0.0, k == 3 ? 1.0 : k == 4 ? -1.0 : 0.0)
            top = max(top, land_height(p.x, p.y))
        }
        need |> push(max(q.y + lift, top + RIDE_CLEARANCE))
    }
    // the highest need a little ahead and behind, then a running mean: climbs start early and end smoothly
    var peak : array<float>
    for (i in range(LOOP_SAMPLES)) {
        var top = 0.0
        for (k in range(-10, 11)) {
            top = max(top, need[(i + k + LOOP_SAMPLES) % LOOP_SAMPLES])
        }
        peak |> push(top)
    }
    var h : array<float>
    for (i in range(LOOP_SAMPLES)) {
        var sum = 0.0
        for (k in range(-10, 11)) {
            sum += peak[(i + k + LOOP_SAMPLES) % LOOP_SAMPLES] / 21.0
        }
        h |> push(max(sum, need[i]))
    }
    return <- h
}

// a closed spline through the stops, sampled at equal steps
def make_loop() {
    var stops <- loop_stops()
    var dense : array<float3>
    let n = length(stops)
    for (k in range(n)) {
        for (m in range(64)) {
            dense |> push(catmull_rom(stops[(k + n - 1) % n], stops[k], stops[(k + 1) % n], stops[(k + 2) % n], float(m) / 64.0))
        }
    }
    var total = 0.0
    for (i in range(length(dense))) {
        total += distance(dense[(i + 1) % length(dense)].xz, dense[i].xz)
    }
    loopStep = total / float(LOOP_SAMPLES)
    var k = 0
    var walked = 0.0
    for (i in range(LOOP_SAMPLES)) {
        let want = float(i) * loopStep
        while (walked + distance(dense[(k + 1) % length(dense)].xz, dense[k].xz) < want) {
            walked += distance(dense[(k + 1) % length(dense)].xz, dense[k].xz)
            k++
        }
        let a = dense[k]
        let b = dense[(k + 1) % length(dense)]
        loop |> push(lerp(a, b, float3((want - walked) / max(distance(b.xz, a.xz), 0.001))))
    }
    for (i in range(LOOP_SAMPLES)) {
        let d = normalize(loop[(i + 1) % LOOP_SAMPLES].xz - loop[(i + LOOP_SAMPLES - 1) % LOOP_SAMPLES].xz)
        loopSides |> push(float2(-d.y, d.x))
    }
    laneSides |> push(0.0)
    lanes |> emplace(lane_heights(0.0, 0.0))
    for (c in COMPANIONS) {
        laneSides |> push(c.x)
        lanes |> emplace(lane_heights(c.x, c.z))
    }
}

// the highest ground under a circle
def circle_top(center : float2; radius : float) : float {
    var top = 0.0
    for (i in range(64)) {
        let a = 2.0 * PI * float(i) / 64.0
        top = max(top, land_height(center.x + radius * cos(a), center.y + radius * sin(a)))
    }
    return top
}

// true when two circles come closer than MEET meters anywhere
def circles_meet(a, b : Flight) : bool {
    let d = length(a.center - b.center)
    return d < a.radius + b.radius + MEET && d > abs(a.radius - b.radius) - MEET
}

// the highest lane of the loop where it comes close to the circle of f, or 0
def loop_top_near(f : Flight) : float {
    var top = 0.0
    for (i in range(LOOP_SAMPLES)) {
        for (k in range(length(lanes))) {
            let p = loop[i].xz + loopSides[i] * laneSides[k]
            if (abs(length(p - f.center) - f.radius) < MEET + 10.0) {
                top = max(top, lanes[k][i])
            }
        }
    }
    return top
}

def make_balloons() {
    let basket = generate_model("%file/generators/basket.das")
    var kinds : array<PrefabId>
    for (k in KINDS) {
        kinds |> push(generate_model("%file/generators/balloon.das", (shape = k._0, pattern = k._1, gores = k._2, a = k._3, b = k._4, c = k._5, seed = length(kinds))))
    }
    make_loop()
    for (i in range(BALLOONS)) {
        var f = Flight(lane = i <= length(COMPANIONS) ? i : -1, phase = -RIDE_LEAD)
        if (i > 0 && i <= length(COMPANIONS)) {
            f.phase += COMPANIONS[i - 1].y
        } elif (i > 0) {
            // the others over the whole island and a little over the sea, some close to the ground, some high,
            // above the loop where they cross it
            f.center = (float2(h01(600 + i), h01(700 + i)) - float2(0.5)) * 2100.0
            f.radius = 60.0 + 220.0 * h01(800 + i)
            f.phase = 2.0 * PI * h01(900 + i)
            f.speed = DRIFT * (0.85 + 0.3 * h01(1000 + i)) / f.radius
            f.height = max(circle_top(f.center, f.radius) + CLEARANCE + 170.0 * h01(1200 + i), loop_top_near(f) + SPACING)
            var moved = true
            while (moved) {
                moved = false
                for (o in flights) {
                    if (o.lane < 0 && circles_meet(f, o) && abs(f.height - o.height) < SPACING) {
                        f.height = o.height + SPACING + 1.0
                        moved = true
                    }
                }
            }
        }
        f.node = instantiate_prefab(kinds[i % length(kinds)], NodeData(name = "balloon", position = flight_position(f, 0.0),
            rotation = quat4(0.0, 2.0 * PI * h01(1100 + i), 0.0)))
        instantiate_prefab(basket, NodeData(parent = f.node))
        flights |> push(f)
    }
}

def plant(kind : int; p : float3; n : int; size : float = 1.0) {
    let s = size * (0.8 + 0.45 * h01(n))
    let names = fixed_array<string>("cypress", "olive", "pine", "broom")
    instantiate_prefab(trees[kind][n % length(trees[kind])], NodeData(name = names[kind], position = p - float3(0.0, 0.25, 0.0), rotation = quat4(0.0, 2.0 * PI * h01(n + 1), 0.0), scale = float3(s)))
}

struct Ground {
    p : float3
    slope : float
    crest : float
}

// the ground at (x, z) off the building sites and above the beach, with its slope and curvature
def ground_at(x, z, margin : float; var g : Ground&) : bool {
    if (abs(x) > 0.46 * LAND_SIZE || abs(z) > 0.46 * LAND_SIZE || on_site(x, z, margin)) {
        return false
    }
    let e = 5.0
    let h = land_height(x, z)
    let l = land_height(x - e, z)
    let r = land_height(x + e, z)
    let d = land_height(x, z - e)
    let u = land_height(x, z + e)
    let n = normalize(float3(l - r, 2.0 * e, d - u))
    g.p = float3(x, h, z)
    g.slope = 1.0 - n.y
    g.crest = (h - 0.25 * (l + r + d + u)) / (e * e)
    return h > 4.0
}

// true on a plot of the fields, or near one
def in_fields(p : float2; kinds : array<int>) : bool {
    let n = field_range()
    let c = to_local(p, -FIELD_YAW) / FIELD
    let i = int(floor(c.x))
    let j = int(floor(c.y))
    return abs(i) <= n && abs(j) <= n && kinds[field_index(i, j)] != -1
}

def plant_fields(kinds : array<int>) {
    var g : Ground
    let n = field_range()
    for (j in range(-n + 1, n)) {
        for (i in range(-n + 1, n)) {
            let kind = kinds[field_index(i, j)]
            if (kind == FIELD_OLIVES) {
                // an olive grove: trees in rows across the plot, a few missing
                let c = field_cell(i, j)
                let rows = int2(int(length(c[1] - c[0]) / 9.0), int(length(c[3] - c[0]) / 9.0))
                for (b in range(rows.y)) {
                    for (a in range(rows.x)) {
                        let id = 20000 + 997 * i + 31 * j + 17 * b + a
                        let u = (float(a) + 0.5) / float(rows.x) + 0.03 * (h01(id) - 0.5)
                        let v = (float(b) + 0.5) / float(rows.y) + 0.03 * (h01(id + 1) - 0.5)
                        let q = lerp(lerp(c[0], c[1], float2(u)), lerp(c[3], c[2], float2(u)), float2(v))
                        if (h01(id + 2) > 0.1 && ground_at(q.x, q.y, 2.0, g)) {
                            plant(OLIVE, g.p, id)
                        }
                    }
                }
            }
            // a row of cypresses or olives along an edge that borders a plot
            for (dir in range(2)) {
                let other = kinds[dir == 0 ? field_index(i, j - 1) : field_index(i - 1, j)]
                if (field_edge_borders(i, j, dir, kind, other) && field_edge(i, j, dir) == 3) {
                    let a = field_corner(i, j)
                    let b = field_corner(i + 1 - dir, j + dir)
                    let count = int(length(b - a) / 6.0)
                    let olives = h01(21000 + 7 * i + 3 * j + dir) < 0.3
                    for (k in range(1, count)) {
                        let q = lerp(a, b, float2(float(k) / float(count)))
                        if (ground_at(q.x, q.y, 2.0, g)) {
                            plant(olives ? OLIVE : CYPRESS, g.p, 22000 + 131 * i + 37 * j + 7 * k + dir)
                        }
                    }
                }
            }
        }
    }
}

def make_trees() {
    for (kind in range(4)) {
        var k : array<PrefabId>
        for (seed in range(kind == BROOM ? 2 : 4)) {
            k |> push(generate_model("%file/generators/tree.das", (kind = kind, seed = seed + 1)))
        }
        trees |> emplace(k)
    }
    let kinds <- field_kinds()
    plant_fields(kinds)
    var g : Ground
    // loose groups of olives on the gentle slopes off the fields
    for (i in range(260)) {
        let c = (float2(h01(2000 + 2 * i), h01(2001 + 2 * i)) - float2(0.5)) * LAND_SIZE * 0.9
        if (!ground_at(c.x, c.y, 8.0, g) || g.slope > 0.3 || g.p.y > 220.0 || in_fields(c, kinds)) {
            continue
        }
        for (k in range(3 + i % 6)) {
            let q = c + 22.0 * float2(h01(2600 + 7 * i + k) - 0.5, h01(2700 + 7 * i + k) - 0.5)
            if (ground_at(q.x, q.y, 4.0, g) && g.slope < 0.3 && !in_fields(q, kinds)) {
                plant(OLIVE, g.p, 3000 + 11 * i + k)
            }
        }
    }
    // cypresses in short rows beside the ruins; trees all round the ones on the plain
    for (s in range(1, site_count())) {
        let c = site_position(s)
        let a = 2.0 * PI * h01(3100 + s)
        let dir = float3(cos(a), 0.0, sin(a))
        let side = float3(-dir.z, 0.0, dir.x)
        let reach = s == 1 ? THEATRE_OUT + 14.0 : ruin_site(s).radius + 6.0
        for (i in range(s == 1 ? 8 : 6)) {
            let q = c + dir * reach + side * (float(i) - 2.5) * 4.5
            if (ground_at(q.x, q.z, 1.0, g)) {
                plant(CYPRESS, g.p, 3200 + 7 * s + i)
            }
        }
        if (s > 1 && ruin_site(s).plain) {
            for (i in range(16)) {
                let b = 2.0 * PI * (float(i) + 0.5 * h01(3300 + 17 * s + i)) / 16.0
                let q = c.xz + (ruin_site(s).radius + 4.0 + 8.0 * h01(3400 + 17 * s + i)) * float2(cos(b), sin(b))
                if (ground_at(q.x, q.y, 0.5, g)) {
                    plant(i % 3 == 0 ? CYPRESS : OLIVE, g.p, 3500 + 17 * s + i)
                }
            }
        }
    }
    // a few cypresses and pines at the foot of the crag
    for (i in range(50)) {
        let a = 2.0 * PI * h01(3700 + i)
        let q = TEMPLE_POS + to_local(float2(cos(a), sin(a)) * (TEMPLE_TOP + float2(45.0 + 30.0 * h01(3800 + i))), -TEMPLE_YAW)
        if (ground_at(q.x, q.y, 25.0, g) && g.slope < 0.4) {
            plant(i % 3 == 0 ? PINE : CYPRESS, g.p, 3900 + i)
        }
    }
    // big umbrella pines alone or in pairs, on the plain and on the ridges
    for (i in range(400)) {
        let x = (h01(4000 + 2 * i) - 0.5) * LAND_SIZE
        let z = (h01(4001 + 2 * i) - 0.5) * LAND_SIZE
        if (ground_at(x, z, 6.0, g) && g.slope < 0.2 && g.p.y < 200.0 && !in_fields(float2(x, z), kinds)) {
            for (k in range(1 + i % 2)) {
                let q = float2(x, z) + float2(9.0 * float(k), 4.0 * float(k))
                if (ground_at(q.x, q.y, 6.0, g)) {
                    plant(PINE, g.p, 6000 + 5 * i + k, 1.35)
                }
            }
        }
    }
    // yellow broom on the hill slopes
    for (i in range(500)) {
        let q = (float2(h01(7000 + 2 * i), h01(7001 + 2 * i)) - float2(0.5)) * LAND_SIZE * 0.9
        if (ground_at(q.x, q.y, 3.0, g) && g.slope > 0.08 && g.slope < 0.35 && g.p.y > 20.0) {
            for (k in range(4)) {
                let p = q + 6.0 * float2(h01(7500 + 5 * i + k) - 0.5, h01(7600 + 5 * i + k) - 0.5)
                if (ground_at(p.x, p.y, 3.0, g)) {
                    plant(BROOM, g.p, 7700 + 5 * i + k)
                }
            }
        }
    }
}

// pale limestone boulders in clusters on steep ground and crests, and around the ruins
def make_boulders() {
    for (seed in range(5)) {
        boulders |> push(generate_model("%file/generators/boulder.das", (seed = seed + 1)))
    }
    var centers : array<float2>
    var g : Ground
    for (i in range(4000)) {
        if (length(centers) >= BOULDER_CLUSTERS) {
            break
        }
        let x = (h01(10000 + 2 * i) - 0.5) * LAND_SIZE
        let z = (h01(10001 + 2 * i) - 0.5) * LAND_SIZE
        if (ground_at(x, z, 4.0, g) && (g.slope > 0.25 || g.crest > 0.008)) {
            centers |> push(float2(x, z))
        }
    }
    for (s in range(2, site_count())) {
        centers |> push(site_position(s).xz + 1.4 * ruin_site(s).radius * float2(cos(float(s)), sin(float(s))))
    }
    for (c, k in centers, range(length(centers))) {
        for (i in range(3 + k % 5)) {
            let n = 11000 + 13 * k + i
            let q = c + 14.0 * float2(h01(n) - 0.5, h01(n + 7) - 0.5)
            if (ground_at(q.x, q.y, 2.0, g)) {
                let s = 1.0 + 2.2 * h01(n + 3) * h01(n + 5)
                instantiate_prefab(boulders[n % length(boulders)], NodeData(name = "boulder", position = g.p - float3(0.0, 0.45 * s, 0.0),
                    rotation = quat4(0.3 * (h01(n + 9) - 0.5), 2.0 * PI * h01(n + 11), 0.0), scale = float3(s)))
            }
        }
    }
}

// limestone outcrops on the steep ground and the crests of the range and the hills, away from the sites so that
// they do not dwarf them, their long side along the slope
def make_outcrops() {
    var kinds : array<PrefabId>
    for (seed in range(4)) {
        kinds |> push(generate_model("%file/generators/outcrop.das", (seed = seed + 1)))
    }
    var g : Ground
    var placed = 0
    for (i in range(8000)) {
        if (placed >= OUTCROPS) {
            break
        }
        let x = (h01(15000 + 2 * i) - 0.5) * LAND_SIZE
        let z = (h01(15001 + 2 * i) - 0.5) * LAND_SIZE
        if (ground_at(x, z, 70.0, g) && g.p.y > 40.0 && (g.slope > 0.22 || g.crest > 0.006)) {
            let along = normalize(float2(land_height(x, z - 4.0) - land_height(x, z + 4.0), land_height(x + 4.0, z) - land_height(x - 4.0, z)))
            instantiate_prefab(kinds[i % length(kinds)], NodeData(name = "outcrop", position = g.p - float3(0.0, 0.3, 0.0),
                rotation = quat4(0.0, atan2(-along.y, along.x), 0.0), scale = float3(1.2 + 1.0 * h01(16000 + i))))
            placed++
        }
    }
}

def make_ruins() {
    instantiate_prefab(generate_model("%file/generators/temple_ruin.das"), NodeData(name = "temple_ruin", position = site_position(0),
        rotation = quat4(0.0, TEMPLE_YAW * PI / 180.0, 0.0)))
    instantiate_prefab(generate_model("%file/generators/theatre_ruin.das"), NodeData(name = "theatre_ruin", position = site_position(1),
        rotation = quat4(0.0, THEATRE_YAW * PI / 180.0, 0.0)))
    for (i in range(2, site_count())) {
        let prefab = generate_model("%file/generators/ruin.das", (seed = i, w = 12.0 + 12.0 * h01(6000 + i), d = 8.0 + 6.0 * h01(6100 + i), columns = 3 + i % 5,
            steps = 2 + i % 3))
        // the ruins of the plain stand square to the fields
        let yaw = ruin_site(i).plain ? FIELD_YAW : 360.0 * h01(6200 + i)
        instantiate_prefab(prefab, NodeData(name = "ruin", position = site_position(i), rotation = quat4(0.0, yaw * PI / 180.0, 0.0)))
    }
}

def ride_camera() : ArcballCamera? {
    return cameraNode.get_component(type<ArcballCamera>)
}

[cheat(hint="Leave the balloon: put the camera at (x, y, z) looking at (tx, ty, tz); ride pitch yaw distance brings it back")]
def cam(x, y, z, tx, ty, tz : float) {
    if (ride_camera() != null) {
        remove_component(cameraNode, type<ArcballCamera>)
    }
    cameraNode.worldPosition = float3(x, y, z)
    look_at(cameraNode, float3(tx, ty, tz))
}

[cheat(hint="Leave the balloon to look at site i (0 the temple, 1 the theatre, then the small ruins) from the side at the given distance")]
def look_at_site(i : int; side, distance, height : float) {
    let target = site_position(clamp(i, 0, site_count() - 1)) + float3(0.0, 4.0, 0.0)
    let a = side * PI / 180.0
    cam(target.x + distance * sin(a), target.y + height, target.z + distance * cos(a), target.x, target.y, target.z)
}

[cheat(hint="Leave the balloon to look at balloon i from the given side (degrees) and distance")]
def look_at_balloon(i : int; side, distance, height : float) {
    let target = flights[clamp(i, 0, length(flights) - 1)].node.worldPosition + float3(0.0, 11.0, 0.0)
    let a = side * PI / 180.0
    cam(target.x + distance * sin(a), target.y + height, target.z + distance * cos(a), target.x, target.y, target.z)
}

[cheat(hint="Back on the balloon, looking with the given pitch and yaw (radians) from the distance")]
def ride(pitch, yaw, distance : float) {
    if (ride_camera() != null) {
        remove_component(cameraNode, type<ArcballCamera>)
    }
    cameraNode.add_component(new ArcballCamera(distance = distance, minFocusDistance = 12.0, euler = float3(pitch, yaw, 0.0)))
}

[cheat(hint="Jump to the given second of the flight")]
def flight_time(t : float) {
    flightTime = t
}

[cheat(hint="Show (1) or hide (0) all balloons")]
def balloons(show : int) {
    for (f in flights) {
        f.node.isActive = show != 0
    }
}

[export]
def on_initialize() {
    let settings = create_render_settings()
    settings.add_component(new HDWater(level = 0.0, color = float3(0.02, 0.1, 0.13), wavesStrength = 0.6))
    create_node(NodeData(name = "sun", rotation = quat4(0.8, -0.4, 0.0))).add_component(new DirectionalLight(color = float3(1.0, 0.9, 0.78)))
    let terrain = create_node(NodeData(name = "terrain"))
    for (tile in range(TERRAIN_STRIPS)) {
        instantiate_prefab(generate_model("%file/generators/terrain.das", (tile = tile, tiles = TERRAIN_STRIPS)), NodeData(parent = terrain))
    }
    // the ruins have the longest csg: they must be among the first models asked for
    make_ruins()
    instantiate_prefab(generate_model("%file/generators/fields.das"), NodeData(name = "fields"))
    instantiate_prefab(generate_model("%file/generators/acropolis.das"), NodeData(name = "acropolis", position = site_position(0),
        rotation = quat4(0.0, TEMPLE_YAW * PI / 180.0, 0.0)))
    make_trees()
    make_boulders()
    make_outcrops()
    make_balloons()
    cameraNode = create_node(NodeData(name = "camera"))
    cameraNode.add_component(new Camera(znear = 0.5, zfar = 20000.0))
    // the first view looks down at the theatre ahead, the island behind it
    let look = site_position(1) - flight_position(flights[0], 0.0)
    ride(VIEW.x, VIEW.y + atan2(look.x, look.z), VIEW_DISTANCE)
}

[export]
def on_update() {
    flightTime += get_delta_time()
    for (f in flights) {
        f.node.worldPosition = flight_position(f, flightTime)
    }
    var arcball = ride_camera()
    if (arcball != null) {
        let side = quat4(arcball.euler) * float3(VIEW_SIDE, 0.0, 0.0)
        arcball.focusPosition = flight_position(flights[0], flightTime) + float3(0.0, 10.0, 0.0) + side
    }
}
