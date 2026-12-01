options gen2

require math
require engine.gen_geometry.model_structures
require land

// The ground of the whole island as one height field on a jittered grid. Each triangle takes one of TONES close
// colors from the ground tone at its corners with a blotchy dither, so the land shows soft mottled gradients;
// triangles across the edge of the beach are split along it. The deep sea floor takes big cells, the building
// sites fine ones.

let CELL = 5.0
let CELLS = 480
let TONES = 24
let SAND = TONES
let BEACH = 2.2
let DEEP = -20.0
let BLOCK = 4

struct GroundVertex {
    p : float3
    n : float3
    tone : float
    // above zero on the beach
    sand : float
}

// each grid vertex keeps the mesh index it got in up to two materials; a third material copies it
struct Ground {
    // the grid index of verts[0]: a strip of the land holds the rows from its first one
    base : int
    verts : array<GroundVertex>
    slots : array<int4>
    meshes : array<MeshGeometry>
}

// the vertex at p: its tone takes the slope and the curvature over 5 m from the heights l, r, d, u around it
def ground_vertex(p, n : float3; l, r, d, u : float) : GroundVertex {
    let tn = normalize(float3(l - r, 2.0 * CELL, d - u))
    let crest = (p.y - 0.25 * (l + r + d + u)) / (CELL * CELL)
    return GroundVertex(p = p, n = n, tone = ground_tone(p.x, p.z, p.y, tn, crest), sand = BEACH + 0.6 * noise(p.x * 0.05, p.z * 0.05) - p.y)
}

def add_vertex(var g : Ground; material : int; p, n : float3) : uint {
    g.meshes[material].vertices |> push(p)
    g.meshes[material].normals |> push(n)
    g.meshes[material].uv |> push(p.xz / 20.0)
    return uint(length(g.meshes[material].vertices) - 1)
}

def shared_vertex(var g : Ground; material, v : int) : uint {
    let s = g.slots[v]
    if (s.x == material) {
        return uint(s.y)
    }
    if (s.z == material) {
        return uint(s.w)
    }
    let index = int(add_vertex(g, material, g.verts[v].p, g.verts[v].n))
    if (s.x < 0) {
        g.slots[v] = int4(material, index, s.z, s.w)
    } elif (s.z < 0) {
        g.slots[v] = int4(s.x, s.y, material, index)
    }
    return uint(index)
}

// the point where the edge of the beach crosses the edge a-b, the same for both triangles of the edge
def beach_point(g : Ground; a, b : int) : GroundVertex {
    let lo = g.verts[min(a, b)]
    let hi = g.verts[max(a, b)]
    let t = lo.sand / (lo.sand - hi.sand)
    return GroundVertex(p = lerp(lo.p, hi.p, float3(t)), n = normalize(lerp(lo.n, hi.n, float3(t))), tone = lerp(lo.tone, hi.tone, t))
}

// the tone material of the coarse triangle a b c: a dither in blotches some meters across and a little per triangle
// mottles the steps between the tones
def coarse_tone(g : Ground; a, b, c : int) : int {
    let m = (g.verts[a].p + g.verts[b].p + g.verts[c].p) / 3.0
    let dither = 0.7 * noise(m.x * 0.07, m.z * 0.07) + 0.4 * noise(m.x * 0.21 + 7.0, m.z * 0.21) + 0.3 * h01(int(floor(m.x * 3.0)) * 7919 + int(floor(m.z * 3.0)) * 104729)
    return clamp(int((g.verts[a].tone + g.verts[b].tone + g.verts[c].tone) / 3.0 * float(TONES) + dither), 0, TONES - 1)
}

def emit_triangle(var g : Ground; a, b, c, tone : int) {
    let beach = int3(g.verts[a].sand > 0.0 ? 1 : 0, g.verts[b].sand > 0.0 ? 1 : 0, g.verts[c].sand > 0.0 ? 1 : 0)
    let sum = beach.x + beach.y + beach.z
    if (sum == 0 || sum == 3) {
        let material = sum == 3 ? SAND : tone
        g.meshes[material].triangles |> push(uint3(shared_vertex(g, material, a), shared_vertex(g, material, b), shared_vertex(g, material, c)))
        return
    }
    // split along the edge of the beach: the corner on its own side and the other two, in the same winding
    let lone = beach.x * 2 - 1 == (sum == 1 ? 1 : -1) ? 0 : beach.y * 2 - 1 == (sum == 1 ? 1 : -1) ? 1 : 2
    let k = lone == 0 ? int3(a, b, c) : lone == 1 ? int3(b, c, a) : int3(c, a, b)
    let loneMaterial = (sum == 1) ? SAND : tone
    let restMaterial = (sum == 1) ? tone : SAND
    let pab = beach_point(g, k.x, k.y)
    let pac = beach_point(g, k.x, k.z)
    g.meshes[loneMaterial].triangles |> push(uint3(shared_vertex(g, loneMaterial, k.x), add_vertex(g, loneMaterial, pab.p, pab.n), add_vertex(g, loneMaterial, pac.p, pac.n)))
    let q0 = add_vertex(g, restMaterial, pab.p, pab.n)
    let q1 = add_vertex(g, restMaterial, pac.p, pac.n)
    let vb2 = shared_vertex(g, restMaterial, k.y)
    let vc2 = shared_vertex(g, restMaterial, k.z)
    g.meshes[restMaterial].triangles |> push(uint3(q0, vb2, vc2))
    g.meshes[restMaterial].triangles |> push(uint3(q0, vc2, q1))
}

// a cell q00 q10 q01 q11 cut along one of its two diagonals, chosen by a hash so that no regular pattern shows
def flipped(q : int) : bool => h01(q + 77000) < 0.5

def emit_cell(var g : Ground; q00, q10, q01, q11 : int) {
    if (flipped(g.base + q00)) {
        emit_triangle(g, q00, q01, q10, coarse_tone(g, q00, q01, q10))
        emit_triangle(g, q10, q01, q11, coarse_tone(g, q10, q01, q11))
    } else {
        emit_triangle(g, q00, q01, q11, coarse_tone(g, q00, q01, q11))
        emit_triangle(g, q00, q11, q10, coarse_tone(g, q00, q11, q10))
    }
}

// a window of finer cells: the first coarse cell, the coarse cells past the last, fine cells per coarse cell
struct Patch {
    c0 : int2
    c1 : int2
    fine : int
}

def patch_around(center, half : float2; fine : int) : Patch {
    let lo = (center - half + float2(0.5 * LAND_SIZE)) / CELL
    let hi = (center + half + float2(0.5 * LAND_SIZE)) / CELL
    return Patch(c0 = int2(int(floor(lo.x)), int(floor(lo.y))), c1 = int2(int(ceil(hi.x)), int(ceil(hi.y))), fine = fine)
}

def in_patch(pa : Patch; i, j : int) : bool => i >= pa.c0.x && i < pa.c1.x && j >= pa.c0.y && j < pa.c1.y

def grid_point(i, j : int) : float2 => float2(float(i), float(j)) * CELL - float2(0.5 * LAND_SIZE)

// the vertices of a patch go after the coarse ones; each coarse cell of the window is divided in fine cells between
// its own corners, so the window keeps the shapes of the coarse grid. Returns the index of the first.
def add_patch_vertices(var g : Ground; pa : Patch; side : int) : int {
    let f = pa.fine
    let nx = (pa.c1.x - pa.c0.x) * f + 1
    let nz = (pa.c1.y - pa.c0.y) * f + 1
    var points : array<float3>
    points |> reserve(nx * nz)
    for (j in range(nz)) {
        for (i in range(nx)) {
            let c = (pa.c0.y + j / f) * side + pa.c0.x + i / f - g.base
            let u = float(i % f) / float(f)
            let v = float(j % f) / float(f)
            let a = g.verts[c].p
            let b = g.verts[min(c + 1, length(g.verts) - 1)].p
            let d = g.verts[min(c + side, length(g.verts) - 1)].p
            let e = g.verts[min(c + side + 1, length(g.verts) - 1)].p
            let q = lerp(lerp(a.xz, b.xz, float2(u)), lerp(d.xz, e.xz, float2(u)), float2(v))
            points |> push(float3(q.x, land_height(q.x, q.y), q.y))
        }
    }
    let first = length(g.verts)
    for (j in range(nz)) {
        for (i in range(nx)) {
            if (i == 0 || j == 0 || i == nx - 1 || j == nz - 1) {
                // on the edge of the window: the point of the coarse edge, so that no crack opens
                let a = g.verts[(pa.c0.y + j / f) * side + pa.c0.x + i / f - g.base]
                let b = g.verts[(pa.c0.y + j / f + (j % f > 0 ? 1 : 0)) * side + pa.c0.x + i / f + (i % f > 0 ? 1 : 0) - g.base]
                let t = float(i % f + j % f) / float(f)
                g.verts |> push(GroundVertex(p = lerp(a.p, b.p, float3(t)), n = normalize(lerp(a.n, b.n, float3(t))), tone = lerp(a.tone, b.tone, t), sand = lerp(a.sand, b.sand, t)))
            } else {
                // the normal and the tone read the heights one coarse cell away, as on the coarse grid
                let k = j * nx + i
                let l = points[j * nx + max(i - f, 0)]
                let r = points[j * nx + min(i + f, nx - 1)]
                let d = points[max(j - f, 0) * nx + i]
                let u = points[min(j + f, nz - 1) * nx + i]
                g.verts |> push(ground_vertex(points[k], normalize(cross(u - d, r - l)), l.y, r.y, d.y, u.y))
            }
        }
    }
    return first
}

// the fine cells follow the diagonals of their coarse cells and take the tones of the coarse triangles they lie in,
// so that the window shows the same facets and mottling as the land around it
def emit_patch(var g : Ground; pa : Patch; first, side : int) {
    let f = pa.fine
    let ff = float(f)
    let nx = (pa.c1.x - pa.c0.x) * f + 1
    for (cj in range(pa.c0.y, pa.c1.y)) {
        for (ci in range(pa.c0.x, pa.c1.x)) {
            let c = cj * side + ci - g.base
            let flip = flipped(cj * side + ci)
            let lower = flip ? coarse_tone(g, c, c + side, c + 1) : coarse_tone(g, c, c + side + 1, c + 1)
            let upper = flip ? coarse_tone(g, c + 1, c + side, c + side + 1) : coarse_tone(g, c, c + side, c + side + 1)
            for (b in range(f)) {
                for (a in range(f)) {
                    // the corner of the fine cell in the coarse cell, in fine steps
                    let u = float(a)
                    let v = float(b)
                    let q = first + ((cj - pa.c0.y) * f + b) * nx + (ci - pa.c0.x) * f + a
                    if (flip) {
                        emit_triangle(g, q, q + nx, q + 1, u + v + 0.67 < ff ? lower : upper)
                        emit_triangle(g, q + 1, q + nx, q + nx + 1, u + v + 1.33 < ff ? lower : upper)
                    } else {
                        emit_triangle(g, q, q + nx, q + nx + 1, v > u ? upper : u > v ? lower : upper)
                        emit_triangle(g, q, q + nx + 1, q + 1, v > u ? upper : u > v ? lower : lower)
                    }
                }
            }
        }
    }
}

// the rows of cells of strip tile of tiles: whole blocks, and no window of fine cells cut in two
def strip_rows(tile, tiles : int; patches : array<Patch>) : int2 {
    var cuts <- [0]
    for (t in range(1, tiles)) {
        var cut = t * (CELLS / BLOCK) / tiles * BLOCK
        for (pa in patches) {
            if (cut > pa.c0.y && cut < pa.c1.y) {
                cut = (pa.c1.y + BLOCK - 1) / BLOCK * BLOCK
            }
        }
        cuts |> push(max(cut, cuts[t - 1]))
    }
    cuts |> push(CELLS)
    return int2(cuts[tile], cuts[tile + 1])
}

// strip number tile of the land cut in tiles strips from south to north: a model each, so that they build at once
[model_generator]
def terrain(tile : int = 0; tiles : int = 1) : ModelGeometry {
    let side = CELLS + 1
    // fine cells around the temple top and 40 m past its edges: the half size of the box that holds that turned rectangle
    let reach = TEMPLE_TOP + float2(40.0)
    let temple = max(abs(to_local(reach, -TEMPLE_YAW)), abs(to_local(float2(reach.x, -reach.y), -TEMPLE_YAW)))
    let all = [patch_around(THEATRE_POS, float2(THEATRE_OUT + 26.0), 4), patch_around(TEMPLE_POS, temple, 3)]
    let rows = strip_rows(tile, tiles, all)
    var patches <- [for (pa in all); pa; where pa.c0.y >= rows.x && pa.c1.y <= rows.y]
    // the grid points move by a hash, but not on the border of the grid; the normals read the heights of a row
    // past each side of the strip
    let h0 = max(rows.x - 1, 0)
    let h1 = min(rows.y + 1, CELLS)
    let o = h0 * side
    var heights : array<float>
    var points : array<float2>
    heights |> resize((h1 - h0 + 1) * side)
    points |> resize((h1 - h0 + 1) * side)
    for (j in range(h0, h1 + 1)) {
        for (i in range(side)) {
            let still = i == 0 || j == 0 || i == CELLS || j == CELLS
            let k = j * side + i
            let jitter = still ? float2(0.0) : 0.6 * CELL * (float2(h01(2 * k + 50000), h01(2 * k + 50001)) - float2(0.5))
            points[k - o] = grid_point(i, j) + jitter
            heights[k - o] = land_height(points[k - o].x, points[k - o].y)
        }
    }
    var g = Ground(base = rows.x * side)
    g.verts |> reserve((rows.y - rows.x + 1) * side + 60000)
    for (j in range(rows.x, rows.y + 1)) {
        for (i in range(side)) {
            let k = j * side + i - o
            let l = heights[j * side + max(i - 1, 0) - o]
            let r = heights[j * side + min(i + 1, CELLS) - o]
            let d = heights[max(j - 1, 0) * side + i - o]
            let u = heights[min(j + 1, CELLS) * side + i - o]
            g.verts |> push(ground_vertex(float3(points[k].x, heights[k], points[k].y), normalize(float3(l - r, 2.0 * CELL, d - u)), l, r, d, u))
        }
    }
    delete heights
    delete points
    var firsts : array<int>
    for (pa in patches) {
        firsts |> push(add_patch_vertices(g, pa, side))
    }
    g.meshes |> resize(TONES + 1)
    g.slots |> resize(length(g.verts))
    for (s in g.slots) {
        s = int4(-1)
    }
    // blocks of BLOCK x BLOCK cells: one quad where the floor lies deep under the sea, else the cells
    let blocks = CELLS / BLOCK
    for (b in range(blocks * (rows.y - rows.x) / BLOCK)) {
        let bi = b % blocks * BLOCK
        let bj = rows.x + b / blocks * BLOCK
        var deep = true
        for (j in range(bj, bj + BLOCK + 1)) {
            for (i in range(bi, bi + BLOCK + 1)) {
                deep = deep && g.verts[j * side + i - g.base].p.y < DEEP
            }
        }
        if (deep) {
            let q = bj * side + bi - g.base
            emit_cell(g, q, q + BLOCK, q + BLOCK * side, q + BLOCK * side + BLOCK)
            continue
        }
        for (j in range(bj, bj + BLOCK)) {
            for (i in range(bi, bi + BLOCK)) {
                var coarse = true
                for (pa in patches) {
                    coarse = coarse && !in_patch(pa, i, j)
                }
                if (coarse) {
                    let q = j * side + i - g.base
                    emit_cell(g, q, q + 1, q + side, q + side + 1)
                }
            }
        }
    }
    for (pa, first in patches, firsts) {
        emit_patch(g, pa, first, side)
    }
    var model : ModelGeometry
    var root = ModelNode(name = "terrain")
    for (k in range(TONES + 1)) {
        let c = k == SAND ? float3(0.82, 0.76, 0.62) : ground_color((float(k) + 0.5) / float(TONES))
        model.materials |> push(ModelMaterial(name = "ground{k}", color = float4(c, 1.0), roughness = 0.95))
        if (!empty(g.meshes[k].triangles)) {
            root.parts |> push(ModelPart(mesh = length(model.meshes), material = k))
            model.meshes |> emplace(g.meshes[k])
        }
    }
    root.shapes |> push(mesh_shape())
    model.nodes |> emplace(root)
    return <- model
}
