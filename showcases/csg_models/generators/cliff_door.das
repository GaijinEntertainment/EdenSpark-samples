options gen2
require csg
require engine.gen_geometry.mesh_structures
require sdf

[model_generator]
def model() : Solid {
    var cliff = sdf_box(6.0, 4.0, 1.6).at(0.0, 2.0, 0.0)
    cliff = cliff.smooth_union(sdf_ellipsoid(1.8, 1.4, 1.2).at(-2.0, 3.6, 0.2), 0.5)
    cliff = cliff.smooth_union(sdf_ellipsoid(1.5, 1.2, 1.0).at(2.2, 3.4, -0.1), 0.5)
    cliff = cliff.smooth_union(sdf_sphere(0.9).at(0.3, 4.3, 0.1), 0.4)
    cliff = cliff.noise(5, 0.08, 1.2).noise(9, 0.02, 5.0).rgb(0.5, 0.47, 0.42).cell(0.04)
    // from under the ground, so the noise leaves no chip of the cliff's base in the doorway
    let doorway = box(1.2, 2.6, 3.0).at(0.0, 0.9, 0.0) | cylinder(0.6, 3.0).rot_x(90.0).at(0.0, 2.2, 0.0)
    return solid(cliff.name("cliff")) - doorway
}
