options gen2

require math
require engine.gen_geometry.model_structures
require land

// The fields of the plain over the terrain: plots of a few crops draped a little above the ground, the ploughed
// ones in furrows, low walls of pale stone and dirt paths along some of their edges.

let LIFT = 0.35
let INSET = 1.8
let SHADES = 3
let PLOUGHED = 1
let WALL = FIELD_KINDS * SHADES
let PATH = WALL + 1
let WALL_HALF = 0.35
let PATH_HALF = 1.2

// stubble, ploughed earth, green crops, ripe wheat, dry grass under the olives
def crop_color(kind, shade : int) : float3 {
    let crops = fixed_array<float3>(float3(0.8, 0.66, 0.38), float3(0.62, 0.5, 0.37), float3(0.47, 0.52, 0.27), float3(0.86, 0.72, 0.4),
                                    float3(0.66, 0.6, 0.39))
    return crops[kind] * (0.92 + 0.06 * float(shade))
}

struct Fields {
    meshes : array<MeshGeometry>
}

def add_quad(var f : Fields; material : int; a, b, c, d : float3) {
    let n = normalize(cross(b - d, c - a))
    let first = uint(length(f.meshes[material].vertices))
    for (p in [a, b, c, d]) {
        f.meshes[material].vertices |> push(p)
        f.meshes[material].normals |> push(n)
        f.meshes[material].uv |> push(p.xz / 10.0)
    }
    f.meshes[material].triangles |> push(uint3(first, first + 1u, first + 2u))
    f.meshes[material].triangles |> push(uint3(first, first + 2u, first + 3u))
}

def ground(p : float2) : float3 => float3(p.x, land_height(p.x, p.y) + LIFT, p.y)

// the point (s, t) of the cell c, 0..1 across it, moved in by ins meters from its sides along its row and its column
def private cell_uv(c : float2[4]; ins : float4; s, t : float) : float2 {
    var u = s
    var v = t
    for (_ in range(3)) {
        let row = length(lerp(c[1], c[2], float2(v)) - lerp(c[0], c[3], float2(v)))
        u = lerp(ins.x / row, 1.0 - ins.z / row, s)
        let col = length(lerp(c[3], c[2], float2(u)) - lerp(c[0], c[1], float2(u)))
        v = lerp(ins.y / col, 1.0 - ins.w / col, t)
    }
    return float2(u, v)
}

// a cell of a plot between four corners of the lattice in cells of about 5 m that follow the ground, a little inside
// the edges of the plot; the cells of a wide plot meet without a gap
def plot_cell(var f : Fields; i, j, kind : int) {
    let c = field_cell(i, j)
    let i0 = field_plot_start(i, j)
    let ins = float4(i0 == i ? INSET : 0.0, INSET, field_plot_start(i + 1, j) == i0 ? 0.0 : INSET, INSET)
    let n = int(FIELD / 5.0)
    let shade = int(float(SHADES) * h01(97 * i0 + 1301 * j + 15000))
    var rows : array<array<float3>>
    for (b in range(n + 1)) {
        var row : array<float3>
        for (a in range(n + 1)) {
            let uv = cell_uv(c, ins, float(a) / float(n), float(b) / float(n))
            row |> push(ground(lerp(lerp(c[0], c[1], float2(uv.x)), lerp(c[3], c[2], float2(uv.x)), float2(uv.y))))
        }
        rows |> emplace(row)
    }
    for (b in range(n)) {
        // a ploughed plot shows its furrows: the rows of cells take two shades in turn
        let s = kind == PLOUGHED ? (b % 2) * 2 : shade
        for (a in range(n)) {
            add_quad(f, kind * SHADES + s, rows[b][a], rows[b + 1][a], rows[b + 1][a + 1], rows[b][a + 1])
        }
    }
}

// the half width of the wall or the path on the lattice edge from the corner (i, j) along x (dir 0) or z (dir 1),
// 0 for neither
def private edge_half(kinds : array<int>; i, j, dir : int) : float {
    let feature = field_edge(i, j, dir)
    let other = kinds[dir == 0 ? field_index(i, j - 1) : field_index(i - 1, j)]
    if (!field_edge_borders(i, j, dir, kinds[field_index(i, j)], other) || (feature != 1 && feature != 2)) {
        return 0.0
    }
    return feature == 1 ? WALL_HALF : PATH_HALF
}

// how far the two long sides of an edge along dir (see edge) reach past the corner (i, j): each to the far side of
// the edge that crosses that side of the corner, or of the one edge that crosses the corner, a wall no further than
// its own half width so that it does not close a path; its own half width where nothing crosses
def private reach(kinds : array<int>; i, j, dir : int; half : float) : float2 {
    let up = edge_half(kinds, i, j, 1 - dir)
    let down = edge_half(kinds, i - dir, j - 1 + dir, 1 - dir)
    if (up == 0.0 && down == 0.0) {
        return float2(half)
    }
    let r = float2(min(half, down > 0.0 ? down : up), min(half, up > 0.0 ? up : down))
    // the + side of an edge along x lies toward +j, of an edge along z toward -i
    return dir == 0 ? r : r.yx
}

// a low wall of pale stone or a dirt path along the edge a-b, its - side and its + side past the corners by ends
// (both at a, then both at b, see reach) so that the walls and the paths of a corner meet, in pieces that follow the
// ground at the same height
def edge(var f : Fields; a0, b0 : float2; wall : bool; ends : float4; seed : int) {
    let dir = normalize(b0 - a0)
    let half = wall ? WALL_HALF : PATH_HALF
    let side = float2(-dir.y, dir.x) * half
    let la = a0 - dir * ends.x - side
    let lb = b0 + dir * ends.z - side
    let ra = a0 - dir * ends.y + side
    let rb = b0 + dir * ends.w + side
    let n = max(int((length(b0 - a0) + 0.5 * (ends.x + ends.y + ends.z + ends.w)) / 2.5), 1)
    let sink = float3(0.0, LIFT + 0.3, 0.0)
    let top = float3(0.0, LIFT + 0.3 + 0.7 + 0.15 * h01(seed), 0.0)
    for (k in range(n)) {
        let t0 = float2(float(k) / float(n))
        let t1 = float2(float(k + 1) / float(n))
        if (!wall) {
            let up = float3(0.0, 0.02, 0.0)
            add_quad(f, PATH, ground(lerp(la, lb, t0)) + up, ground(lerp(ra, rb, t0)) + up, ground(lerp(ra, rb, t1)) + up, ground(lerp(la, lb, t1)) + up)
            continue
        }
        let l0 = ground(lerp(la, lb, t0)) - sink
        let r0 = ground(lerp(ra, rb, t0)) - sink
        let l1 = ground(lerp(la, lb, t1)) - sink
        let r1 = ground(lerp(ra, rb, t1)) - sink
        add_quad(f, WALL, l0, l0 + top, l1 + top, l1)
        add_quad(f, WALL, r1, r1 + top, r0 + top, r0)
        add_quad(f, WALL, l0 + top, r0 + top, r1 + top, l1 + top)
        if (k == 0) {
            add_quad(f, WALL, r0, r0 + top, l0 + top, l0)
        }
        if (k + 1 == n) {
            add_quad(f, WALL, l1, l1 + top, r1 + top, r1)
        }
    }
}

[model_generator]
def fields() : ModelGeometry {
    var f : Fields
    f.meshes |> resize(PATH + 1)
    let n = field_range()
    let kinds <- field_kinds()
    for (j in range(-n + 1, n)) {
        for (i in range(-n + 1, n)) {
            let kind = kinds[field_index(i, j)]
            if (kind >= 0) {
                plot_cell(f, i, j, kind)
            }
            // the edges from the corner (i, j): along x between this cell and the one below, along z this one and the one on its left
            for (dir in range(2)) {
                let half = edge_half(kinds, i, j, dir)
                if (half > 0.0) {
                    let ea = reach(kinds, i, j, dir, half)
                    let eb = reach(kinds, i + 1 - dir, j + dir, dir, half)
                    edge(f, field_corner(i, j), field_corner(i + 1 - dir, j + dir), half == WALL_HALF, float4(ea.x, ea.y, eb.x, eb.y), 16000 + 31 * i + 977 * j + dir)
                }
            }
        }
    }
    var model : ModelGeometry
    var root = ModelNode(name = "fields")
    for (k in range(PATH + 1)) {
        let c = k == WALL ? float3(0.8, 0.76, 0.67) : k == PATH ? float3(0.78, 0.7, 0.54) : crop_color(k / SHADES, k % SHADES)
        model.materials |> push(ModelMaterial(name = "field{k}", color = float4(c, 1.0), roughness = 0.95))
        if (!empty(f.meshes[k].triangles)) {
            root.parts |> push(ModelPart(mesh = length(model.meshes), material = k))
            model.meshes |> emplace(f.meshes[k])
        }
    }
    model.nodes |> emplace(root)
    return <- model
}
