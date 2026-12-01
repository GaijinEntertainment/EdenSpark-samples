options gen2
require csg
require engine.gen_geometry.mesh_structures
require sdf

[model_generator]
def model() : Solid {
    var rock = sdf_ellipsoid(0.9, 0.65, 0.8)
    rock = rock.smooth_union(sdf_sphere(0.55).at(0.7, -0.15, 0.3), 0.3)
    rock = rock.smooth_union(sdf_rbox(1.0, 0.6, 0.8, 0.1).rot_y(25.0).at(-0.55, -0.2, -0.2), 0.25)
    rock = rock.smooth_union(sdf_box(0.7, 0.5, 0.6).rot(float3(1.0, 0.0, 1.0), 35.0).at(0.2, 0.35, -0.4), 0.2)
    rock -= sdf_sphere(2.0).shell(0.03).at(-1.7, 0.4, 0.0) & sdf_sphere(0.7).at(0.3, 0.8, 0.0)
    rock = rock.noise(11, 0.04, 2.5).rgb(0.45, 0.42, 0.38).cell(0.02)
    return solid(rock.name("rock"))
}
