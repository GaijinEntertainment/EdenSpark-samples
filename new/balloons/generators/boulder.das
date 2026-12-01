options gen2

require csg
require math
require engine.gen_geometry.model_structures
require stone_parts

// A pale limestone boulder, about two meters across, flat shaded; y = 0 is its middle, to sink it half.
[model_generator]
def boulder_model(seed : int = 1) : Solid {
    var b = boulder(seed, 0, float3(1.1, 0.75, 0.95))
    // a slab split off one side
    b -= stone(seed, 1, float3(2.0, 2.0, 2.0)).rot_z(25.0 + 30.0 * h01(seed, 2)).at(1.4, 0.6 + 0.4 * h01(seed, 3), 0.0)
    return paint(b, shade(float3(0.84, 0.8, 0.71), seed, 4)).flat()
}
