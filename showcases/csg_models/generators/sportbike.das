options gen2
require csg
require engine.gen_geometry.mesh_structures
require math
require sportbike_parts

// Sport bike after a 2006 CBR600RR side view, meters, Y up, front toward +X, rider's left at +Z: the bodywork as
// hulls and lofts of sampled sections; the other parts are sportbike_parts.das's.

// Rounded section at x on the +z side: bottom yb, half-width w at height yw, top yt.
// An exponent p below 1 squares the section, above 1 sharpens it to a ridge.
def section(var pts : array<float3>; x, yb, yw, yt, w, p : float; n : int) {
    let loop <- ring(Station(x = x, yb = yb, yw = yw, yt = yt, w = w, pb = p, pt = p), n)
    for (i in range(n)) {
        pts |> push(loop[i])
    }
}

// A cross-section at x: bottom yb, half-width w at height yw, top yt, exponents pb and pt for the lower and
// upper halves; a dent pulls the flank in by the fraction dw around height dy, spread ds, for concave sides.
struct Station {
    x : float
    yb : float
    yw : float
    yt : float
    w : float
    pb : float = 0.6
    pt : float = 0.6
    dy : float = 0.0
    dw : float = 0.0
    ds : float = 0.05
}

// The full loop of a station: n points from the bottom over +z to the top, then back over -z.
def ring(s : Station; n : int) : array<float3> {
    var half : array<float3>
    for (i in range(n)) {
        let t = PI * (float(i) / float(n - 1) - 0.5)
        let sn = sin(t)
        let cs = cos(t)
        let y = sn < 0.0 ? s.yw + (s.yw - s.yb) * sn : s.yw + (s.yt - s.yw) * sn
        var z = cs < 0.001 ? 0.0 : s.w * pow(cs, sn < 0.0 ? s.pb : s.pt)
        if (s.dw > 0.0) {
            let u = (y - s.dy) / s.ds
            z *= 1.0 - s.dw * exp(-u * u)
        }
        half |> push(float3(s.x, y, z))
    }
    var out : array<float3>
    for (p in half) {
        out |> push(p)
    }
    for (i in range(n - 2)) {
        let p = half[n - 2 - i]
        out |> push(float3(p.x, p.y, -p.z))
    }
    return <- out
}

def cr(p0, p1, p2, p3, t : float) : float {
    let t2 = t * t
    return 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t2 * t)
}

// Stations interpolated along a Catmull-Rom spline, k sections per span; x is linear so sections never overtake.
def stations(st : array<Station>; k, n : int) : array<array<float3>> {
    var out : array<array<float3>>
    let m = length(st)
    for (i in range(m - 1)) {
        let a = st[max(i - 1, 0)]
        let b = st[i]
        let c = st[i + 1]
        let d = st[min(i + 2, m - 1)]
        for (j in range(k)) {
            let t = float(j) / float(k)
            let s = Station(x = b.x + (c.x - b.x) * t, yb = cr(a.yb, b.yb, c.yb, d.yb, t), yw = cr(a.yw, b.yw, c.yw, d.yw, t),
                            yt = cr(a.yt, b.yt, c.yt, d.yt, t), w = cr(a.w, b.w, c.w, d.w, t), pb = cr(a.pb, b.pb, c.pb, d.pb, t),
                            pt = cr(a.pt, b.pt, c.pt, d.pt, t), dy = cr(a.dy, b.dy, c.dy, d.dy, t), dw = max(cr(a.dw, b.dw, c.dw, d.dw, t), 0.0),
                            ds = cr(a.ds, b.ds, c.ds, d.ds, t))
            out |> emplace(ring(s, n))
        }
    }
    out |> emplace(ring(st[m - 1], n))
    return <- out
}

// Paint: a slightly larger copy of the body, scaled by s about c, kept inside the mask.
def decal(body, mask : Solid; c : float3; s : float; col : float3) : Solid {
    return paint((body.at(-c).scale(s).at(c)) & mask, col)
}

// Flat-topped tank with knee cutouts low at the rear, narrowing into the seat; filler cap on top.
def tank() : Solid {
    let shell = loft(stations([
        Station(x = -0.225, yb = 0.72, yw = 0.79, yt = 0.815, w = 0.125, pb = 1.1, pt = 0.35),
        Station(x = -0.19, yb = 0.71, yw = 0.83, yt = 0.868, w = 0.145, pb = 1.1, pt = 0.35, dy = 0.77, dw = 0.10, ds = 0.06),
        Station(x = -0.14, yb = 0.70, yw = 0.86, yt = 0.913, w = 0.17, pb = 1.1, pt = 0.35, dy = 0.77, dw = 0.15, ds = 0.065),
        Station(x = -0.09, yb = 0.70, yw = 0.88, yt = 0.946, w = 0.185, pb = 1.1, pt = 0.35, dy = 0.77, dw = 0.14, ds = 0.065),
        Station(x = -0.03, yb = 0.70, yw = 0.89, yt = 0.974, w = 0.195, pb = 1.1, pt = 0.35, dy = 0.77, dw = 0.07, ds = 0.065),
        Station(x = 0.03, yb = 0.70, yw = 0.89, yt = 0.979, w = 0.20, pb = 1.1, pt = 0.35, dy = 0.77, dw = 0.0, ds = 0.065),
        Station(x = 0.12, yb = 0.70, yw = 0.885, yt = 0.968, w = 0.20, pb = 1.1, pt = 0.35),
        Station(x = 0.22, yb = 0.70, yw = 0.87, yt = 0.947, w = 0.19, pb = 1.1, pt = 0.4),
        Station(x = 0.30, yb = 0.71, yw = 0.855, yt = 0.926, w = 0.17, pb = 1.1, pt = 0.45),
        Station(x = 0.345, yb = 0.73, yw = 0.845, yt = 0.912, w = 0.145, pb = 1.1, pt = 0.5)], 3, 17)).smooth()
    let cap = paint(ccyl(0.042, 0.02, 0.004, seg = 32), ALLOY) | paint(cylinder(0.03, 0.024, seg = 24), BLACK)
    return paint(shell, RED) | cap.at(0.075, 0.966, 0.0)
}

// The rider's pad dips between the tank and the pillion step, let into the tail's pocket.
def seat() : Solid {
    let rider = loft(stations([
        Station(x = -0.20, yb = 0.75, yw = 0.80, yt = 0.819, w = 0.118, pb = 0.4, pt = 0.25),
        Station(x = -0.30, yb = 0.755, yw = 0.80, yt = 0.823, w = 0.122, pb = 0.4, pt = 0.25),
        Station(x = -0.40, yb = 0.765, yw = 0.81, yt = 0.833, w = 0.12, pb = 0.4, pt = 0.25),
        Station(x = -0.47, yb = 0.78, yw = 0.82, yt = 0.846, w = 0.112, pb = 0.4, pt = 0.25),
        Station(x = -0.515, yb = 0.79, yw = 0.83, yt = 0.86, w = 0.10, pb = 0.4, pt = 0.25)], 3, 11))
    let pillion = hull([float3(-0.565, 0.975, 0.07), float3(-0.535, 0.87, 0.08), float3(-0.545, 0.985, 0.07), float3(-0.515, 0.88, 0.08)])
    return paint((rider | pillion).smooth(), SEAT).mat(2)
}

def tail() : Solid {
    let shell = loft(stations([
        Station(x = -0.947, yb = 0.985, yw = 1.0, yt = 1.022, w = 0.035, pb = 0.5, pt = 0.5),
        Station(x = -0.85, yb = 0.905, yw = 0.95, yt = 1.01, w = 0.058, pb = 0.5, pt = 0.5),
        Station(x = -0.70, yb = 0.82, yw = 0.90, yt = 0.993, w = 0.09, pb = 0.5, pt = 0.5, dy = 0.88, dw = 0.08, ds = 0.03),
        Station(x = -0.58, yb = 0.795, yw = 0.86, yt = 0.99, w = 0.12, pb = 0.5, pt = 0.5, dy = 0.86, dw = 0.08, ds = 0.04),
        Station(x = -0.45, yb = 0.78, yw = 0.81, yt = 0.90, w = 0.14, pb = 0.5, pt = 0.5),
        Station(x = -0.27, yb = 0.77, yw = 0.79, yt = 0.86, w = 0.145, pb = 0.5, pt = 0.5)], 3, 11)).smooth()
    let above_seat = side_profile([float2(-0.555, 0.99), float2(-0.51, 0.835), float2(-0.40, 0.80), float2(-0.20, 0.785), float2(-0.20, 1.3),
                                   float2(-0.555, 1.3)], 0.6)
    let pocket = side_profile([float2(-0.53, 0.815), float2(-0.40, 0.78), float2(-0.20, 0.765), float2(-0.20, 1.3), float2(-0.53, 1.3)], 0.236)
    let body = shell - (above_seat | pocket)
    var cav : array<float3>
    section(cav, -1.0, 0.90, 0.95, 0.985, 0.03, 0.5, 7)
    section(cav, -0.85, 0.85, 0.90, 0.94, 0.06, 0.5, 7)
    section(cav, -0.70, 0.76, 0.82, 0.86, 0.09, 0.5, 7)
    section(cav, -0.60, 0.72, 0.77, 0.82, 0.095, 0.5, 7)
    let undertray = paint(convex(sym_points(cav)), BLACK)
    let vent = side_profile([float2(-0.71, 0.865), float2(-0.62, 0.86), float2(-0.60, 0.905), float2(-0.66, 0.912)], 1.0)
    let skirt = side_profile([float2(-1.0, 0.985), float2(-0.85, 0.922), float2(-0.70, 0.842), float2(-0.58, 0.815), float2(-0.50, 0.80),
                              float2(-0.50, 0.60), float2(-1.0, 0.60)], 1.0)
    let light = paint(box(0.03, 0.03, 0.08).at(-0.955, 1.0, 0.0), float3(0.35, 0.0, 0.0)).mat(3)
    let c = float3(-0.70, 0.90, 0.0)
    let painted = paint(body, RED) | decal(body, vent, c, 1.01, BLACK) | decal(body, skirt, c, 1.02, BLACK)
    return (painted - undertray) | light
}

// Nose, flanks and belly pan in one loft; the side profile cuts the outline, a dent sweeps the flank in under the tank.
def fairing_envelope() : Solid {
    return loft(stations([
        Station(x = 0.822, yb = 0.738, yw = 0.745, yt = 0.752, w = 0.015, pb = 0.6, pt = 1.2),
        Station(x = 0.80, yb = 0.67, yw = 0.745, yt = 0.80, w = 0.05, pb = 0.6, pt = 1.2),
        Station(x = 0.76, yb = 0.642, yw = 0.74, yt = 0.868, w = 0.085, pb = 0.5, pt = 1.1),
        Station(x = 0.72, yb = 0.615, yw = 0.735, yt = 0.915, w = 0.115, pb = 0.45, pt = 0.9),
        Station(x = 0.68, yb = 0.59, yw = 0.72, yt = 0.985, w = 0.145, pb = 0.45, pt = 0.7),
        Station(x = 0.62, yb = 0.48, yw = 0.70, yt = 1.0, w = 0.175, pb = 0.45, pt = 0.45),
        Station(x = 0.52, yb = 0.30, yw = 0.66, yt = 1.0, w = 0.215, pb = 0.5, pt = 0.5, dy = 0.86, dw = 0.06, ds = 0.06),
        Station(x = 0.42, yb = 0.137, yw = 0.60, yt = 0.98, w = 0.235, pb = 0.55, pt = 0.55, dy = 0.78, dw = 0.12, ds = 0.07),
        Station(x = 0.25, yb = 0.137, yw = 0.52, yt = 0.92, w = 0.245, pb = 0.6, pt = 0.6, dy = 0.72, dw = 0.12, ds = 0.09),
        Station(x = 0.05, yb = 0.137, yw = 0.48, yt = 0.84, w = 0.24, pb = 0.6, pt = 0.6, dy = 0.68, dw = 0.12, ds = 0.09),
        Station(x = -0.15, yb = 0.137, yw = 0.40, yt = 0.78, w = 0.215, pb = 0.6, pt = 0.6, dy = 0.62, dw = 0.10, ds = 0.08),
        Station(x = -0.30, yb = 0.14, yw = 0.24, yt = 0.40, w = 0.12, pb = 0.6, pt = 0.6),
        Station(x = -0.43, yb = 0.14, yw = 0.22, yt = 0.31, w = 0.05, pb = 0.6, pt = 0.6)], 3, 13)).smooth()
}

// The screen peaks over the clamps and drops back to the red rims at the cockpit's sides.
def screen() : Solid {
    let bubble = loft(stations([
        Station(x = 0.66, yb = 0.972, yw = 0.972, yt = 1.003, w = 0.07, pb = 1.0, pt = 1.0),
        Station(x = 0.62, yb = 0.985, yw = 0.985, yt = 1.035, w = 0.11, pb = 1.0, pt = 1.0),
        Station(x = 0.57, yb = 0.985, yw = 0.985, yt = 1.078, w = 0.14, pb = 1.0, pt = 1.0),
        Station(x = 0.52, yb = 0.99, yw = 0.99, yt = 1.12, w = 0.155, pb = 1.0, pt = 1.0),
        Station(x = 0.485, yb = 0.99, yw = 0.99, yt = 1.148, w = 0.16, pb = 1.0, pt = 1.0),
        Station(x = 0.44, yb = 0.99, yw = 0.99, yt = 1.117, w = 0.162, pb = 1.0, pt = 1.0),
        Station(x = 0.40, yb = 0.99, yw = 0.99, yt = 1.067, w = 0.162, pb = 1.0, pt = 1.0),
        Station(x = 0.35, yb = 0.985, yw = 0.985, yt = 1.025, w = 0.158, pb = 1.0, pt = 1.0)], 2, 11)).smooth()
    let rim = convex([
        float3(0.67, 0.965, 0.07), float3(0.67, 0.985, 0.085), float3(0.57, 0.97, 0.13), float3(0.57, 0.99, 0.15),
        float3(0.47, 0.975, 0.15), float3(0.47, 0.995, 0.168), float3(0.35, 0.97, 0.148), float3(0.35, 0.995, 0.166)])
    return paint(bubble - bubble.at(0.0, -0.012, 0.0), GLASS).mat(3) | paint(rim.sym_z(), RED)
}

def fairing() : Solid {
    let outline = side_profile([
        float2(0.0, 0.745), float2(0.20, 0.755), float2(0.345, 0.80), float2(0.36, 1.30), float2(1.0, 1.30), float2(1.0, 0.70),
        float2(0.81, 0.655), float2(0.74, 0.618), float2(0.62, 0.59), float2(0.56, 0.50), float2(0.50, 0.42), float2(0.405, 0.33),
        float2(0.38, 0.20), float2(0.372, 0.10), float2(0.372, 0.05), float2(-0.30, 0.05), float2(-0.42, 0.14), float2(-0.425, 0.21),
        float2(-0.40, 0.27), float2(-0.34, 0.30),
        float2(-0.13, 0.30), float2(0.18, 0.30), float2(0.18, 0.37), float2(0.17, 0.44), float2(0.08, 0.51), float2(0.03, 0.58),
        float2(0.025, 0.66)], 0.8)
    let envelope = fairing_envelope()
    let body = paint(envelope & outline, RED)
    let well = paint(wheel_well(), BLACK)
    let cockpit = paint(side_profile([float2(0.30, 0.805), float2(0.53, 0.81), float2(0.60, 0.88), float2(0.655, 0.985), float2(0.69, 1.30),
                                      float2(0.30, 1.30)], 0.26), BLACK)
    let intake = paint(box(0.08, 0.028, 0.07).at(0.815, 0.712, 0.0), BLACK)
    let surround = side_profile([float2(0.86, 0.69), float2(0.86, 0.80), float2(0.76, 0.86), float2(0.65, 0.905), float2(0.665, 0.855),
                                 float2(0.75, 0.765)], 0.30).at(0.0, 0.0, 0.162).sym_z()
    let lens = side_profile([float2(0.86, 0.699), float2(0.86, 0.791), float2(0.762, 0.849), float2(0.672, 0.886), float2(0.682, 0.858),
                             float2(0.758, 0.775)], 0.30).at(0.0, 0.0, 0.166).sym_z()
    let floor = envelope.scale(1.0, 1.0, 0.93).at(-0.012, 0.0, 0.0)
    let lamp = envelope.scale(1.0, 1.0, 0.97).at(-0.005, 0.0, 0.0)
    let pocket = paint(surround, BLACK) - paint(floor, BLACK)
    let cutters = well | cockpit | intake | pocket
    let c = float3(0.25, 0.55, 0.0)
    let panel = side_profile([float2(0.0, 0.76), float2(0.30, 0.80), float2(0.56, 0.79), float2(0.67, 0.74), float2(0.67, 0.64), float2(0.60, 0.575),
                              float2(0.18, 0.44), float2(0.08, 0.51), float2(0.0, 0.60)], 1.0)
    let sweep = side_profile([float2(0.02, 0.585), float2(0.70, 0.66), float2(0.70, 0.70), float2(0.02, 0.625)], 1.0)
    let lower = side_profile([float2(0.24, 0.43), float2(0.60, 0.545), float2(0.60, 0.565), float2(0.24, 0.455)], 1.0)
    let belly = side_profile([float2(-0.45, 0.30), float2(0.18, 0.29), float2(0.42, 0.19), float2(0.42, 0.0), float2(-0.45, 0.0)], 1.0)
    var painted = body | decal(body, panel, c, 1.01, BLACK) | decal(body, sweep | lower, c, 1.02, RED)
    painted |= decal(body, belly, float3(0.0, 0.30, 0.0), 1.01, BLACK)
    let lights = paint((lamp & lens) - intake, LAMP)
    return (painted - cutters) | lights | screen() | front_signals() | mirrors()
}

[model_generator]
def model() : Node => bike(fairing() | tank() | seat() | tail())
