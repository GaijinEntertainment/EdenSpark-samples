options gen2

require csg
require math
require engine.gen_geometry.model_structures
require stone_parts
require land

// The cliffs under the levelled top of the temple spur, after the acropolis of Athens: broken vertical slabs of
// pale ochre limestone all round the edge, in two tiers with a ledge between them where the drop is high, the
// straight retaining walls of land.das on stretches of the long sides, scree below. Meters, y up, the top at
// y = 0, in the frame of the temple: the model stands at site_position(0) turned by TEMPLE_YAW.

let ROCK = float3(0.84, 0.77, 0.63)
let STEP = 3.6
// how deep the retaining walls reach under the top
let WALL_DEPTH = 7.0

def world(p : float2) : float2 => TEMPLE_POS + to_local(p, -TEMPLE_YAW)

// the ground under a point of the model, and how far the point lies outside the top
def ground(p : float2) : float {
    let w = world(p)
    return land_height(w.x, w.y) - temple_level()
}

def outside(p : float2) : float {
    let w = world(p)
    return temple_outside(w.x, w.y)
}

def edge_point(dir : float2) : float2 {
    var lo = 5.0
    var hi = 120.0
    for (i in range(18)) {
        let mid = 0.5 * (lo + hi)
        if (outside(dir * mid) < 0.0) {
            lo = mid
        } else {
            hi = mid
        }
    }
    return dir * lo
}

// a broken slab of rock: a box in the frame of the edge (out, along, up) with its corners moved by a hash, and
// points of its outer face pushed out by their own amounts, so that the face breaks in vertical facets; then a hull
def slab(seed, n : int; at, out : float2; lo, hi : float3) : Solid {
    let side = float2(-out.y, out.x)
    var pts : array<float3>
    for (i in range(16)) {
        let k = float3(h01(seed, n * 53 + 3 * i), h01(seed, n * 53 + 3 * i + 1), h01(seed, n * 53 + 3 * i + 2))
        var c = float3(float(i & 1), float((i >> 1) & 1), float((i >> 2) & 1))
        if (i >= 8) {
            c = float3(1.0 + 0.25 * k.x, (i & 1) == 0 ? 0.3 : 0.7, 0.15 + 0.7 * float((i - 8) >> 1) / 3.0)
        }
        let q = lo + (hi - lo) * c + (k - float3(0.5)) * float3(0.6, 0.5, 1.4)
        let p = at + out * q.x + side * q.y
        pts |> push(float3(p.x, q.z, p.y))
    }
    return paint(convex(pts), shade(ROCK, seed, n) * (0.92 + 0.12 * h01(seed, n + 7)))
}

// the cliff under the edge at p, facing out, from top down to the ground below: tiers of narrow slabs, each lower
// tier standing out a little further so that ledges form between them; boulders below
def cliff(seed : int; p, out : float2; n : int; top : float) : Solid {
    let drop = max(-ground(p + out * 5.0), 3.0)
    let w = 0.5 * STEP + 0.4 + 0.8 * h01(seed, n)
    let tiers = clamp(int((drop + top) / 8.0), 1, 3)
    // some slabs stop short of the edge, so that the rim is broken
    var y = top + (h01(seed, n + 2) < 0.3 ? -1.0 - 3.0 * h01(seed, n + 3) : 0.3 + 0.9 * h01(seed, n + 3))
    var front = 1.5 + 2.0 * h01(seed, n + 1)
    var c = empty()
    for (t in range(tiers)) {
        let bottom = t + 1 == tiers ? -drop - 2.5 : y - (drop + y) / float(tiers - t) * (0.8 + 0.4 * h01(seed, n * 5 + t))
        c |= slab(seed, 3 * n + t, p, out, float3(-1.5 - float(t), -w, bottom - 0.6), float3(front, w, y))
        y = bottom + 0.4
        front += 0.6 + 1.8 * h01(seed, n * 7 + t)
    }
    for (i in range(2)) {
        let q = p + out * (front + 2.0 + 8.0 * h01(seed, n * 7 + i + 10)) + float2(-out.y, out.x) * (h01(seed, n * 7 + i + 13) - 0.5) * 2.0 * STEP
        let s = float3(0.6 + 1.6 * h01(seed, n * 7 + i + 15) * h01(seed, n * 7 + i + 16))
        c |= paint(boulder(seed, 100 + 2 * n + i, s).at(q.x, ground(q) + 0.2 * s.y, q.y), shade(ROCK, seed, 300 + n + i))
    }
    return c
}

// a straight retaining wall of big squared blocks along a long side, from z0 to z1 at x, from a course over the top
// down to WALL_DEPTH meters under it, where it stands on the rock
def retaining_wall(seed : int; x, z0, z1 : float) : Solid {
    let out = sign(x)
    let count = max(int((z1 - z0) / 2.6 + 0.5), 1)
    let size = float3(1.6, 1.1, (z1 - z0) / float(count))
    var w = empty()
    for (i in range(count)) {
        let z = z0 + (float(i) + 0.5) * size.z
        let courses = min(int((1.0 - max(ground(float2(x + out * 2.5, z)) - 1.5, -WALL_DEPTH)) / size.y) + 1, 3 + int(WALL_DEPTH * (0.6 + 0.4 * h01(seed, i)) / size.y))
        for (k in range(courses)) {
            // every other course is shifted by half a block: its first block reaches back to z0, its last is a half block
            let shift = k % 2 == 0 ? 0.0 : 0.5 * size.z
            let lo = i == 0 ? z0 : z - 0.5 * size.z + shift
            let hi = min(z + 0.5 * size.z + shift, z1)
            let piece = box(size.x - 0.04 * h01(seed, 31 * i + k), size.y - GAP, hi - lo - GAP)
            let y = 1.0 - (float(k) + 0.5) * size.y
            w |= paint(piece.at(x + out * (0.5 * size.x - 0.4), y, 0.5 * (lo + hi)), shade(LIMESTONE, seed, 7 * i + k))
        }
    }
    return w
}

[model_generator]
def acropolis(seed : int = 9) : Solid {
    var r = empty()
    // the slabs go round the edge every STEP meters; under the walls they start below the wall
    var last = edge_point(float2(1.0, 0.0))
    var walked = 0.0
    var n = 0
    for (i in range(1, 1441)) {
        let a = float(i) * PI / 720.0
        let p = edge_point(float2(cos(a), sin(a)))
        walked += length(p - last)
        last = p
        if (walked < STEP) {
            continue
        }
        walked = 0.0
        n++
        let e = 0.5
        let out = normalize(float2(outside(p + float2(e, 0.0)) - outside(p - float2(e, 0.0)), outside(p + float2(0.0, e)) - outside(p - float2(0.0, e))))
        r |= cliff(seed, p + out * (temple_walled(p) > 0.3 ? 1.2 : 0.0), out, n, temple_walled(p) > 0.3 ? -WALL_DEPTH + 1.0 : 0.0)
    }
    r |= retaining_wall(seed, TEMPLE_TOP.x, TEMPLE_WALLS.x, TEMPLE_WALLS.y) | retaining_wall(seed + 1, -TEMPLE_TOP.x, TEMPLE_WALLS.z, TEMPLE_WALLS.w)
    return r.flat()
}
