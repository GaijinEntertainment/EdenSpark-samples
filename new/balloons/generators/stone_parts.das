options gen2
module stone_parts

require csg
require math

// Parts the ruins share: rough blocks, fluted drums, columns of drums, scattered stones. Stones that lie on each
// other keep a joint of GAP between them: they read as separate blocks and need no boolean.

let GAP = 0.012
let MARBLE = float3(0.88, 0.82, 0.70)
let LIMESTONE = float3(0.72, 0.66, 0.55)

def h01(seed, n : int) : float {
    var x = uint(seed * 1000003 + n) * 747796405u + 2891336453u
    x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u
    x = (x >> 22u) ^ x
    return float(x >> 8u) / 16777216.0
}

def paint(a : Solid; c : float3) : Solid => a.rgb(c.x, c.y, c.z).mat(2)

// one of four shades of a stone color, so that a model keeps few materials
def shade(c : float3; seed, n : int) : float3 => c * (0.8 + 0.08 * floor(4.0 * h01(seed, n)))

// a roughly cut block around the origin: each corner chipped off by its own amount
def stone(seed, n : int; size : float3; rough : float = 0.12) : Solid {
    var pts : array<float3>
    for (i in range(8)) {
        let s = float3(float((i & 1) * 2 - 1), float(((i >> 1) & 1) * 2 - 1), float(((i >> 2) & 1) * 2 - 1))
        let corner = 0.5 * s * size
        let chip = rough * size * float3(h01(seed, n * 29 + 3 * i), h01(seed, n * 29 + 3 * i + 1), h01(seed, n * 29 + 3 * i + 2))
        pts |> push(corner - float3(s.x * chip.x, 0.0, 0.0))
        pts |> push(corner - float3(0.0, s.y * chip.y, 0.0))
        pts |> push(corner - float3(0.0, 0.0, s.z * chip.z))
    }
    return convex(pts)
}

// a weathered boulder around the origin
def boulder(seed, n : int; size : float3) : Solid {
    var pts : array<float3>
    for (i in range(16)) {
        let a = 2.0 * PI * h01(seed, n * 53 + 3 * i)
        let b = acos(2.0 * h01(seed, n * 53 + 3 * i + 1) - 1.0)
        let r = 0.7 + 0.3 * h01(seed, n * 53 + 3 * i + 2)
        pts |> push(float3(sin(b) * cos(a), cos(b), sin(b) * sin(a)) * size * r)
    }
    return convex(pts)
}

// a fluted drum standing on y = 0
def drum(r, h : float; flutes : int) : Solid {
    var poly : array<float2>
    for (i in range(flutes * 3)) {
        let a = 2.0 * PI * float(i) / float(flutes * 3)
        let rr = i % 3 == 0 ? r : r * 0.94
        poly |> push(float2(rr * cos(a), rr * sin(a)))
    }
    return extrude(poly, h).at(0.0, 0.5 * h, 0.0)
}

// a column of drums on y = 0, each a little narrower than the one below, with a worn groove at each joint;
// only the first standing drums are left, and with broken the top one is snapped off at a slant
def column(seed, n : int; r, h : float; drums, standing, flutes : int; broken : bool) : Solid {
    let joint = 0.06
    var c = empty()
    var y = 0.0
    for (k in range(min(standing, drums))) {
        let dh = h / float(drums) * (0.85 + 0.3 * h01(seed, n * 17 + k)) - joint
        let rk = r * (1.0 - 0.15 * (y + 0.5 * dh) / h) * (0.98 + 0.04 * h01(seed, n * 17 + 30 + k))
        var d = drum(rk, dh, flutes).at(0.0, y, 0.0)
        if (broken && k == standing - 1) {
            let tilt = normalize(float3(h01(seed, n * 17 + 11) - 0.5, 1.2, h01(seed, n * 17 + 12) - 0.5))
            d = d.cut(tilt, tilt.y * (y + (0.35 + 0.45 * h01(seed, n * 17 + 13)) * dh))
        } elif (k + 1 < min(standing, drums)) {
            c |= cylinder(rk * 0.9, joint - 2.0 * GAP, seg = 12).at(0.0, y + dh + 0.5 * joint, 0.0)
        }
        c |= d
        y += dh + joint
    }
    return c
}

// a drum that fell and lies on the ground at y = 0, turned by yaw degrees
def fallen_drum(r, len, yaw : float; flutes : int) : Solid {
    return drum(r, len, flutes).at(0.0, -0.5 * len, 0.0).rot_z(90.0).rot_y(yaw).at(0.0, 0.92 * r, 0.0)
}

// count rough blocks that lie half sunk on y = 0 within the half size area, none within the half size keep
def rubble(seed, count : int; area, keep : float2; size : float) : Solid {
    var r = empty()
    for (i in range(count)) {
        let x = (2.0 * h01(seed, 7 * i) - 1.0) * area.x
        let z = (2.0 * h01(seed, 7 * i + 1) - 1.0) * area.y
        if (abs(x) < keep.x && abs(z) < keep.y) {
            continue
        }
        let s = float3(0.7 + 0.8 * h01(seed, 7 * i + 2), 0.4 + 0.35 * h01(seed, 7 * i + 3), 0.5 + 0.5 * h01(seed, 7 * i + 4)) * size
        let tilt = 16.0 * h01(seed, 7 * i + 5) - 8.0
        r |= stone(seed, 100 + i, s).rot_z(tilt).rot_y(360.0 * h01(seed, 7 * i + 6)).at(x, 0.3 * s.y, z)
    }
    return r
}

// a wall of squared blocks from a to b (x, z) on y = 0, laid in courses; each stretch of it is broken at its
// own height, from a third of the given height to all of it
def masonry(seed, n : int; a, b : float2; thick, height : float; course : float = 0.5) : Solid {
    let len = length(b - a)
    let dir = (b - a) / len
    let yaw = atan2(dir.x, dir.y) * 180.0 / PI - 90.0
    let count = max(int(len / 1.4), 1)
    let piece = len / float(count)
    var w = empty()
    for (i in range(count)) {
        let wave = 0.5 + 0.5 * sin(0.7 * float(i) + 6.0 * h01(seed, n))
        let courses = int(height / course * (0.35 + 0.65 * wave) + 0.8 * h01(seed, n * 31 + i))
        for (k in range(courses)) {
            let shift = k % 2 == 0 || i + 1 == count ? 0.0 : 0.3
            let ashlar = box(piece - GAP, course - GAP, thick - 0.05 * h01(seed, n * 37 + i))
            let p = a + dir * ((float(i) + 0.5) * piece + shift)
            w |= paint(ashlar.rot_y(yaw).at(p.x, (float(k) + 0.5) * course, p.y), shade(LIMESTONE, seed, n * 41 + 7 * i + k))
        }
    }
    return w
}
