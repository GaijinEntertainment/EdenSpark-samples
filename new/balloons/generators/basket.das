options gen2

require csg
require math
require engine.gen_geometry.model_structures
require balloon_parts

// The basket of a hot air balloon with its burner and the frame and cables up to the mouth of the envelope: meters,
// y up, the floor at y = 0. All balloons share it, so it is a model of its own.

[model_generator]
def basket() : Solid {
    let wicker = float3(0.55, 0.40, 0.22)
    var b = paint(box(1.5, 1.15, 1.25, 0.05).at(0.0, 0.575, 0.0), wicker) - paint(box(1.34, 1.2, 1.09).at(0.0, 0.73, 0.0), wicker * 0.7)
    b = b.mat(2)
    let rim = (box(1.62, 0.14, 1.37, 0.03) - box(1.3, 0.3, 1.05)).at(0.0, 1.16, 0.0)
    b |= paint(rim, float3(0.24, 0.14, 0.08)).mat(2)
    var steel = empty()
    for (sx in [-1.0, 1.0]) {
        for (sz in [-1.0, 1.0]) {
            steel |= cylinder(0.035, 3.05, seg = 6).at(sx * 0.62, 1.725, sz * 0.5)
            // two cables from each corner of the frame up to the mouth
            for (side in [-1.0, 1.0]) {
                let a = atan2(sz, sx) + side * 0.36
                let top = float3(MOUTH_R * cos(a), MOUTH_Y + 0.02, MOUTH_R * sin(a))
                steel |= tube([float3(sx * 0.62, 3.2, sz * 0.62), top], 0.025, seg = 3)
            }
        }
    }
    steel |= box(1.34, 0.07, 0.07).at(0.0, 3.2, 0.62).sym_z() | box(0.07, 0.07, 1.34).at(0.62, 3.2, 0.0).sym_x()
    steel |= box(1.3, 0.05, 0.05).at(0.0, 3.2, 0.0) | cylinder(0.2, 0.5, seg = 12).at(0.24, 3.42, 0.0).sym_x()
    steel |= torus(MOUTH_R, 0.04, seg = 24, segMinor = 3).at(0.0, MOUTH_Y, 0.0)
    return b | paint(steel, float3(0.62, 0.62, 0.64)).mat(4)
}
