options gen2

require csg
require scene
require material
require math
require engine.gen_geometry.model_structures
require balloon_parts

// A hot air balloon: meters, y up, the floor of the basket at y = 0. The envelope is a thin shell of revolution
// with an open mouth. Each color of its pattern is a node of its own: pieces of one color never touch, so the
// envelope needs no boolean between colors.

let CROWN_R = 0.9
let SKIN = 0.08
let SKIRT = 0.07
let SEG = 24
let PROFILE = 12.0 // skin points over the whole height

// patterns
let GORES = 0
let GORES3 = 1
let BANDS = 2
let ZIGZAG = 3
let CHECKER = 4
let BELT = 5

// shape 0 classic, 1 round, 2 tall: the widest radius, its height over the mouth, the crown over it
def shape_size(shape : int) : float3 {
    return shape == 1 ? float3(8.7, 7.6, 8.0) : shape == 2 ? float3(7.4, 10.8, 8.6) : float3(8.3, 9.2, 7.9)
}

def rgb_of(c : uint) : float3 => float3(float((c >> 16u) & 255u), float((c >> 8u) & 255u), float(c & 255u)) / 255.0

struct Envelope {
    size : float3
    split : float
}

def envelope_of(shape : int) : Envelope {
    let s = shape_size(shape)
    let low = length(float2(s.x - MOUTH_R, s.y))
    let high = 0.5 * PI * sqrt(0.5 * (s.x * s.x + s.z * s.z))
    return Envelope(size = s, split = low / (low + high))
}

// the outer skin at t = 0 (the mouth) .. 1 (the crown ring), as (radius, y)
def skin(e : Envelope; t : float) : float2 {
    let equator = MOUTH_Y + e.size.y
    if (t < e.split) {
        // a bezier from the mouth up and out to the widest ring, vertical there
        let u = t / e.split
        let p0 = float2(MOUTH_R, MOUTH_Y)
        let p1 = float2(MOUTH_R + 0.4 * (e.size.x - MOUTH_R), MOUTH_Y + 0.3 * e.size.y)
        let p2 = float2(e.size.x, equator - 0.45 * e.size.y)
        let p3 = float2(e.size.x, equator)
        let v = 1.0 - u
        return v * v * v * p0 + 3.0 * v * v * u * p1 + 3.0 * v * u * u * p2 + u * u * u * p3
    }
    let top = acos(CROWN_R / e.size.x)
    let a = top * (t - e.split) / (1.0 - e.split)
    return float2(e.size.x * cos(a), equator + e.size.z * sin(a))
}

def outward(e : Envelope; t : float) : float2 {
    let d = skin(e, min(t + 0.002, 1.0)) - skin(e, max(t - 0.002, 0.0))
    return normalize(float2(d.y, -d.x))
}

// the cloth between t0 and t1 as a closed loop for revolve: out along the skin, back along its inner side,
// which only shows through the mouth and gets a third of the points
def cloth(e : Envelope; t0, t1 : float) : array<float2> {
    let n = max(int(ceil((t1 - t0) * PROFILE)), 2)
    let back = max(n / 3, 1)
    var p : array<float2>
    for (i in range(n + 1)) {
        p |> push(skin(e, t0 + (t1 - t0) * float(i) / float(n)))
    }
    for (i in range(back + 1)) {
        let t = t1 - (t1 - t0) * float(i) / float(back)
        p |> push(skin(e, t) - outward(e, t) * SKIN)
    }
    return <- p
}

def ring(e : Envelope; t0, t1 : float) : Solid => revolve(cloth(e, t0, t1), seg = SEG)

// a piece of a pattern laid on the outside of the shell: between the angles a0 and a1 (turning as rot_y and revolve
// do), at each angle its own range of the profile; a loft through sections a few degrees apart
def overlay(e : Envelope; a0, a1 : float; lo0, hi0, lo1, hi1 : float) : Solid {
    var sections : array<array<float3>>
    let count = 3
    for (m in range(count)) {
        let f = float(m) / float(count - 1)
        let a = lerp(a0, a1, f) * PI / 180.0
        let dir = float3(cos(a), 0.0, -sin(a))
        let lo = lerp(lo0, lo1, f)
        let hi = lerp(hi0, hi1, f)
        var s : array<float3>
        for (k in range(4)) {
            // out along the skin clear of the facets of the shell, and back a little further out
            let t = lerp(lo, hi, float(k % 2 == 0 ? k / 2 : 1 - k / 2))
            let q = skin(e, t) + outward(e, t) * (k < 2 ? 0.13 : 0.17)
            s |> push(dir * q.x + float3(0.0, q.y, 0.0))
        }
        sections |> emplace(s)
    }
    return loft(sections)
}

// the load tapes on the seams: through every other point of the skin that cloth() takes, just outside them
def tapes(e : Envelope; gores : int) : Solid {
    let n = int(ceil((1.0 - SKIRT) * PROFILE * 0.5))
    var path : array<float3>
    for (i in range(n + 1)) {
        let t = SKIRT + (1.0 - SKIRT) * float(i) / float(n)
        let p = skin(e, t) + outward(e, t) * 0.03
        path |> push(float3(p.x, p.y, 0.0))
    }
    return tube(path, 0.04, seg = 3).radial(gores)
}

def crew(seed : int) : Solid {
    let clothes = [float3(0.15, 0.2, 0.35), float3(0.6, 0.15, 0.1), float3(0.85, 0.85, 0.8), float3(0.2, 0.35, 0.2)]
    var c = empty()
    for (i in range(2 + seed % 2)) {
        let p = float3(i == 1 ? -0.32 : 0.3, 0.0, i == 2 ? -0.3 : 0.22 - 0.4 * float(i % 2))
        let body = capsule(0.19, 1.42, seg = 6).at(0.0, 0.86, 0.0)
        c |= paint(body, clothes[(seed + i) % length(clothes)]).at(p) | paint(sphere(0.12, seg = 6).at(p + float3(0.0, 1.68, 0.0)), float3(0.78, 0.58, 0.45))
    }
    return c.mat(2)
}

[model_generator]
def balloon(shape : int = 0; pattern : int = GORES; gores : int = 16; a : uint = 0xd52a1e; b : uint = 0xf4c430; c : uint = 0x1f4fa0;
            seed : int = 0) : Node {
    material(10, "cloth").look("matte")
    let e = envelope_of(shape)
    let ca = rgb_of(a)
    let cb = rgb_of(b)
    let cc = rgb_of(c)
    let root = node("balloon", crew(seed))
    var parts : array<Solid>
    parts |> resize(3)
    for (p in parts) {
        p = empty()
    }
    let step = 360.0 / float(gores)
    if (pattern == GORES || pattern == GORES3) {
        let gore = revolve(cloth(e, SKIRT, 1.0), angle = step, seg = SEG)
        let colors = pattern == GORES ? 2 : 3
        for (i in range(gores)) {
            parts[i % colors] |= gore.rot_y(step * float(i))
        }
    } elif (pattern == BANDS) {
        let cuts = [SKIRT, 0.24, 0.4, 0.53, 0.65, 0.77, 0.88, 1.0]
        for (i in range(length(cuts) - 1)) {
            parts[i % 3] |= ring(e, cuts[i], cuts[i + 1])
        }
    } elif (pattern == BELT) {
        let cuts = [SKIRT, 0.47, 0.5, 0.6, 0.63, 1.0]
        let order = [0, 2, 1, 2, 0]
        for (i in range(length(cuts) - 1)) {
            parts[order[i]] |= ring(e, cuts[i], cuts[i + 1])
        }
    } elif (pattern == ZIGZAG || pattern == CHECKER) {
        // the whole shell in the first color, the cells of a checker or two zigzag bands laid on it
        parts[0] = ring(e, SKIRT, 1.0)
        for (i in range(gores)) {
            let a0 = step * float(i) - 0.3
            let a1 = step * float(i + 1) + 0.3
            if (pattern == ZIGZAG) {
                for (k in range(2)) {
                    let lo = 0.36 + 0.24 * float(k)
                    let up = (i % 2 == 0) == (k == 0)
                    parts[1] |= overlay(e, a0, a1, up ? lo : lo + 0.07, (up ? lo : lo + 0.07) + 0.08, up ? lo + 0.07 : lo, (up ? lo + 0.07 : lo) + 0.08)
                }
            } else {
                for (k in range(7)) {
                    if ((i + k) % 2 == 1) {
                        let lo = 0.2 + 0.11 * float(k)
                        parts[1] |= overlay(e, step * float(i), step * float(i + 1), lo, lo + 0.11, lo, lo + 0.11)
                    }
                }
            }
        }
    }
    let colors = [ca, cb, cc]
    for (i in range(3)) {
        root.child("cloth{i}", paint(parts[i], colors[i]).mat(10), pivot(float3(0.0, MOUTH_Y, 0.0)))
    }
    let crown = cylinder(CROWN_R + 0.3, 0.12, seg = 24).at(0.0, skin(e, 1.0).y + 0.02, 0.0)
    root.child("trim", paint(ring(e, 0.0, SKIRT), float3(0.18, 0.16, 0.15)).mat(2) | paint(crown, cc).mat(10), pivot(float3(0.0, MOUTH_Y, 0.0)))
    root.child("tapes", paint(tapes(e, gores), lerp(ca, float3(0.15), float3(0.45))).mat(10), pivot(float3(0.0, MOUTH_Y, 0.0)))
    return root
}
