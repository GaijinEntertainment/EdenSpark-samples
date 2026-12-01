"""Builds the blocky test character with three-part limbs in T-pose and saves it to
test_character.blend next to this script.

blender -b --python make_test_character.py
Open the .blend and press Export All in the collection properties to get test_character.glb.
"""

import math
import os

import bmesh
import bpy
from bpy_extras import anim_utils
from mathutils import Matrix, Vector

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "test_character.blend")
EXPORT_PATH = "//test_character.glb"
NAME = "TestCharacter"
PX = 1.0 / 16.0  # model pixel, meters

TEX_SIZE = 128  # 17 islands at 1 texel per model pixel do not fit 64x64
TEX_FILL = (0.5, 0.5, 0.5, 1.0)
FACE_DENSITY = 2  # texels per model pixel on the face; 1 everywhere else
UV_PADDING = 2


# The character's proportions and the boxes and bones laid out from them. Sizes and the layout are in model
# pixels; the getters that return vectors return them in meters.
class Body:
    # Proportions in model pixels, T-pose: (width, depth, height) of the head and torso parts, bottom to top above
    # the legs. The character stands on z = 0, faces -Y, its left is +X.
    HIPS_SIZE = (8, 4, 2)
    SPINE_SIZE = (6, 4, 3)
    CHEST_SIZE = (8, 5, 4)
    NECK_SIZE = (3, 3, 2)
    HEAD_SIZE = (6, 6, 6)
    # Arms stick out from the top of the chest: square section, upper arm, forearm and hand lengths.
    ARM_THICKNESS = 3
    ARM_LENGTHS = (5, 5, 2)
    # Legs hang from the bottom of the hips, touching each other: square section, thigh and shin lengths; the
    # foot (length from the heel, flush with the back of the shin, and height) is under the shin.
    LEG_THICKNESS = 4
    LEG_LENGTHS = (7, 6)
    FOOT_SIZE = (6, 2)
    # How far the knee and elbow pole targets stand in front of the knee and behind the elbow.
    POLE_DISTANCE_PX = 8

    def __init__(self):
        self.parts, self.bones, self.controls = self.compute_layout()
        self.bone_heads = {name: Vector(head) * PX for name, head, tail, parent in self.bones + self.controls}

    def compute_layout(self):
        """Returns the boxes (low and high corner), the deforming bones and the control bones (head = pivot, tail,
        parent), in model pixels.

        Elbow (back), knee (front) and ankle (back) pivots sit on the outer side of the bend, so the outer surface
        stays closed. The shoulder turns around the center of the arm root, so a lowered arm lands beside the chest.
        The shin and forearm tails sit on the ankle and wrist pivots, where their IK chains aim. Controls: IK_Foot and
        IK_Hand are the IK targets (the foot and hand copy their rotation), Pole_Knee and Pole_Elbow the pole targets.
        Weapon.R is where a weapon is held: the center of the fist, pointing the way the hand does, which is where
        the aim poses turn the barrel.
        """
        parts, bones = {}, [("Root", (0, 0, 0), (0, 4, 0), None)]
        leg_top = self.FOOT_SIZE[1] + sum(self.LEG_LENGTHS)
        bottom, parent = leg_top, "Root"
        for name, (width, depth, height) in (("Hips", self.HIPS_SIZE), ("Spine", self.SPINE_SIZE),
                                             ("Chest", self.CHEST_SIZE), ("Neck", self.NECK_SIZE),
                                             ("Head", self.HEAD_SIZE)):
            parts[name] = ((-width / 2, -depth / 2, bottom), (width / 2, depth / 2, bottom + height))
            bones.append((name, (0, 0, bottom), (0, 0, bottom + height), parent))
            bottom, parent = bottom + height, name

        left_parts, left_bones = {}, []
        arm_half = self.ARM_THICKNESS / 2
        chest_top = leg_top + self.HIPS_SIZE[2] + self.SPINE_SIZE[2] + self.CHEST_SIZE[2]
        arm_z = chest_top - arm_half
        shoulder_x = self.CHEST_SIZE[0] / 2
        elbow_x = shoulder_x + self.ARM_LENGTHS[0]
        wrist_x = shoulder_x + sum(self.ARM_LENGTHS[:2])
        hand_end_x = shoulder_x + sum(self.ARM_LENGTHS)
        for name, near, far in (("UpperArm.L", shoulder_x, elbow_x), ("LowerArm.L", elbow_x, wrist_x),
                                ("Hand.L", wrist_x, hand_end_x)):
            left_parts[name] = ((near, -arm_half, chest_top - self.ARM_THICKNESS), (far, arm_half, chest_top))
        left_bones += [
            ("UpperArm.L", (shoulder_x + arm_half, 0, arm_z), (elbow_x, 0, arm_z), "Chest"),
            ("LowerArm.L", (elbow_x, arm_half, arm_z), (wrist_x, 0, arm_z), "UpperArm.L"),
            ("Hand.L", (wrist_x, 0, arm_z), (hand_end_x, 0, arm_z), "LowerArm.L"),
        ]

        leg_half = self.LEG_THICKNESS / 2
        knee_z, ankle_z = leg_top - self.LEG_LENGTHS[0], self.FOOT_SIZE[1]
        left_parts["UpperLeg.L"] = ((0, -leg_half, knee_z), (2 * leg_half, leg_half, leg_top))
        left_parts["LowerLeg.L"] = ((0, -leg_half, ankle_z), (2 * leg_half, leg_half, knee_z))
        left_parts["Foot.L"] = ((0, leg_half - self.FOOT_SIZE[0], 0), (2 * leg_half, leg_half, ankle_z))
        left_bones += [
            ("UpperLeg.L", (leg_half, 0, leg_top), (leg_half, 0, knee_z), "Hips"),
            ("LowerLeg.L", (leg_half, -leg_half, knee_z), (leg_half, leg_half, ankle_z), "UpperLeg.L"),
            ("Foot.L", (leg_half, leg_half, ankle_z), (leg_half, leg_half - self.FOOT_SIZE[0], ankle_z), "LowerLeg.L"),
        ]

        pole_out = self.POLE_DISTANCE_PX
        left_controls = [
            ("IK_Foot.L", (leg_half, leg_half, ankle_z), (leg_half, leg_half - self.FOOT_SIZE[0], ankle_z), "Root"),
            ("Pole_Knee.L", (leg_half, -leg_half - pole_out, knee_z), (leg_half, -leg_half - pole_out - 1, knee_z), "Hips"),
            ("IK_Hand.L", (wrist_x, 0, arm_z), (hand_end_x, 0, arm_z), "Chest"),
            ("Pole_Elbow.L", (elbow_x, arm_half + pole_out, arm_z), (elbow_x, arm_half + pole_out + 1, arm_z), "Chest"),
        ]

        mirror_name = lambda n: n.replace(".L", ".R")
        mirror_point = lambda point: (-point[0], point[1], point[2])
        mirror = lambda items: items + [(mirror_name(name), mirror_point(head), mirror_point(tail), mirror_name(parent))
                                        for name, head, tail, parent in items]
        for name, (low, high) in left_parts.items():
            parts[name] = (low, high)
            parts[mirror_name(name)] = ((-high[0], low[1], low[2]), (-low[0], high[1], high[2]))
        hand_center = (wrist_x + self.ARM_LENGTHS[2] / 2, 0, arm_z)
        weapon = [("Weapon.R", mirror_point(hand_center), mirror_point((hand_center[0] + 1, 0, arm_z)), "Hand.R")]
        return parts, bones + mirror(left_bones) + weapon, mirror(left_controls)

    def get_part_size(self, part):
        """Returns the size of one box, in model pixels.

        part: box name, such as "Chest" or "Hand.L"
        """
        low, high = self.parts[part]
        return [high[i] - low[i] for i in range(3)]

    def get_part_box(self, part):
        """Returns the low and high corner of one box, in model pixels.

        part: box name, such as "Chest" or "Hand.L"
        """
        return self.parts[part]

    def get_bone_head(self, name):
        """Returns where a bone starts, in meters.

        name: bone or control name, such as "UpperArm.L"
        """
        return self.bone_heads[name]


BODY = Body()

# In-place run cycles, one action per direction, all in the same gait phase so they can be blended.
# action -> run direction (x, y) in the ground plane; the character faces -Y, its left is +X
RUN_DIRECTIONS = {
    "Run_F": (0, -1),
    "Run_FL": (1, -1),
    "Run_L": (1, 0),
    "Run_BL": (1, 1),
    "Run_B": (0, 1),
    "Run_BR": (-1, 1),
    "Run_R": (-1, 0),
    "Run_FR": (-1, -1),
}
RUN_CYCLE_FRAMES = 16
# Arm swing phase at frames 1, 5, 9, 13, 17: the right arm is fully forward at 1, the left one at -1.
RUN_PHASE = (0, 1, 0, -1, 0)
RUN_ARM_SWING_DEG = 45.0
RUN_ELBOW_DEG = 80.0  # plus RUN_ELBOW_SWING_DEG when the arm is fully forward, minus when fully back
RUN_ELBOW_SWING_DEG = 20.0
# The hips turn toward the run direction by this share of its angle off the forward/back axis, at most
# RUN_HIPS_MAX_TURN_DEG; past that the legs swing forward and sideways relative to the hips. The spine turns
# back RUN_SPINE_UNTURN of the hips turn, the chest the rest. A turn swings a held weapon off the aim,
# because the aim clips own the upper body.
RUN_HIPS_TURN = 0.0
RUN_HIPS_MAX_TURN_DEG = 60.0
RUN_SPINE_UNTURN = 0.5
# Cycle frames of landing and liftoff: in between the foot stays level with the ground, in the air it is at a
# right angle to the shin; it turns to that angle over RUN_FOOT_LIFT_BLEND_FRAMES after liftoff and levels out
# again over RUN_FOOT_LAND_BLEND_FRAMES before landing.
RUN_FOOT_CONTACT = {"L": (5, 9), "R": (13, 1)}
RUN_FOOT_LIFT_BLEND_FRAMES = 2
RUN_FOOT_LAND_BLEND_FRAMES = 4
# Lowest height of a foot in the air, so the flight between two steps shows.
RUN_FOOT_AIR_CLEARANCE_PX = 0.5
# The legs follow the foot: on the ground its center slides from RUN_STRIDE_FRONT_PX ahead of the hip joint (along
# the run direction) to RUN_STRIDE_BACK_PX behind it; in the air it comes back forward along an arc
# RUN_STEP_HEIGHT_PX high, highest at RUN_STEP_PEAK of the flight.
RUN_STRIDE_FRONT_PX = 5.5
RUN_STRIDE_BACK_PX = 4.5
RUN_STEP_HEIGHT_PX = 5.0
RUN_STEP_PEAK = 0.45
# Outward shift of a foot at mid-flight per unit of sideways run direction relative to the hips, so the leg in
# the air passes the other one; it is zero at liftoff and landing.
RUN_AIR_FOOT_SPREAD_PX = 4.5
# Hips height: RUN_HIPS_DROP_PX below standing on average, bobbing by RUN_BOB_PX; lowest RUN_BOB_LOW_FRAMES
# frames after a landing and highest four frames later.
RUN_HIPS_DROP_PX = 3.0
RUN_BOB_PX = 0.75
RUN_BOB_LOW_FRAMES = 2

# Idle: the foot IK targets stay where IDLE_FEET puts them for the whole clip, and only the hips move: they sit
# IDLE_HIPS_DROP_PX below standing (knees a little bent) and sink IDLE_BOB_PX deeper and back once per
# IDLE_FRAMES; the IK keeps the feet in place.
# Per foot: (center distance from the middle outward, forward, toe turn outward in degrees); the knee pole turns
# with the toe, so the whole leg does.
IDLE_FRAMES = 48
IDLE_HIPS_DROP_PX = 1.0
IDLE_BOB_PX = 0.3
IDLE_FEET = {"R": (4.5, 1.5, 0.0), "L": (4.5, -1.5, 30.0)}
IDLE_ELBOW_DEG = 10.0

# Aim poses, held still over AIM_FRAMES: legs and torso in the rest pose, a weapon in both hands. Each weapon gets
# one action per AIM_PITCHES entry, "<prefix>_<name>", aimed that many degrees up (negative is down). Offsets
# below are along the aim (left, back or forward, down), so they tilt with it.
AIM_PITCHES = {"Up": 30.0, "Center": 0.0, "Down": -30.0}
AIM_FRAMES = 16
# Pistol ("Aim"): the straight right arm brings the gun (the right wrist) to the middle in front of the chest at
# shoulder height. The left wrist sits AIM_SUPPORT_HAND_PX (left, back, down) off the right one, its elbow
# pulled toward AIM_SUPPORT_ELBOW_PX (left, forward, down) from the left shoulder.
AIM_SUPPORT_HAND_PX = (1.0, 3.0, 1.5)
AIM_SUPPORT_ELBOW_PX = (10.0, 0.0, 3.0)
# Rifle ("AimRifle"), RIFLE_LENGTH_PX long (the rifle node of prefabs/weapon_fpv.prefab is 0.5 m): its axis runs
# along the aim RIFLE_AXIS_PX (right of the middle, below the shoulders) at chest level, its stock
# RIFLE_STOCK_PX in front of the body center, which keeps it out of the chest. The right wrist holds the grip
# RIFLE_GRIP_PX from the stock; the left wrist supports it as far along as the straight left arm reaches, at
# most RIFLE_SUPPORT_BACK_PX short of the far end; both wrists hang RIFLE_HAND_DROP_PX below the axis. The
# shoulders turn RIFLE_TORSO_TURN_DEG toward the gun, which brings the left one forward along it, as a shooter
# stands; the legs stay in the rest pose. The elbows are pulled toward RIFLE_ELBOW_PX (right, back, down) from
# the right shoulder and RIFLE_SUPPORT_ELBOW_PX (left, forward, down) from the left one.
RIFLE_LENGTH_PX = 8.0
RIFLE_AXIS_PX = (1.5, 1.0)
RIFLE_STOCK_PX = 2.5
RIFLE_TORSO_TURN_DEG = 30.0
RIFLE_SUPPORT_BACK_PX = 0.5
RIFLE_GRIP_PX = 2.0
RIFLE_HAND_DROP_PX = 1.0
RIFLE_ELBOW_PX = (6.0, 6.0, 4.0)
RIFLE_SUPPORT_ELBOW_PX = (4.0, 0.0, 6.0)

# Death, played once: over DEATH_STRAIGHTEN_FRAMES from the idle pose the limbs straighten and swing forward
# together, the arms level, the legs DEATH_LEG_FORWARD_DEG, as a body kicked backward trails them; over
# DEATH_FALL_FRAMES the body falls back around the heels, gaining speed, onto its back with the chest on the
# floor; over DEATH_SETTLE_FRAMES the straight limbs drop to the floor, spread DEATH_ARM_SPREAD_DEG and
# DEATH_LEG_SPREAD_DEG out from pointing at the feet.
DEATH_STRAIGHTEN_FRAMES = 4
DEATH_FALL_FRAMES = 8
DEATH_SETTLE_FRAMES = 4
DEATH_LEG_FORWARD_DEG = 45.0
DEATH_ARM_SPREAD_DEG = 45.0
DEATH_LEG_SPREAD_DEG = 20.0


# ---- Math ---------------------------------------------------------------------------------------------------

def rotate_around_point(point, rotation):
    """Returns a transform that turns around a point instead of the origin.

    point: the pivot, in meters
    rotation: what to turn by, in the same space
    """
    return Matrix.Translation(point) @ rotation.to_4x4() @ Matrix.Translation(-point)


def rotate_around_x(degrees):
    """Returns a rotation around the left-right axis, which pitches forward and back.

    degrees: positive pitches the front down
    """
    return Matrix.Rotation(math.radians(degrees), 3, 'X')


def rotate_around_z(degrees):
    """Returns a rotation around the vertical axis.

    degrees: positive turns to the character's left
    """
    return Matrix.Rotation(math.radians(degrees), 3, 'Z')


def smoothstep(progress):
    """Returns the eased value of a 0..1 ramp that leaves and arrives at rest.

    progress: position along the ramp, clamped to 0..1
    """
    progress = max(0.0, min(1.0, progress))
    return progress * progress * (3 - 2 * progress)


def lerp_matrix(start, end, progress):
    """Returns a transform between two others, position and rotation alike.

    start: the transform at progress 0
    end: the transform at progress 1
    progress: 0..1
    """
    rotation = start.to_quaternion().slerp(end.to_quaternion(), progress).to_matrix().to_4x4()
    return Matrix.Translation(start.to_translation().lerp(end.to_translation(), progress)) @ rotation


# ---- UV unwrap ----------------------------------------------------------------------------------------------

def uv_get_net_front_center(width, height, depth):
    """Returns the unfolded cube: face key (axis, sign) -> ((left, top, width, height), map), and the size of the net.

    The map takes a vertex position normalized to the box (0..1 per axis) and returns (u, v) inside the
    panel, v down. Panels are in texels, the front face in the middle of the net.

    width: box size across, in texels
    height: box size up, in texels
    depth: box size front to back, in texels
    """
    return {
        (2, 1): ((depth, 0, width, depth), lambda x, y, z: (x, 1 - y)),
        (0, -1): ((0, depth, depth, height), lambda x, y, z: (1 - y, 1 - z)),
        (1, -1): ((depth, depth, width, height), lambda x, y, z: (x, 1 - z)),
        (0, 1): ((depth + width, depth, depth, height), lambda x, y, z: (y, 1 - z)),
        (1, 1): ((2 * depth + width, depth, width, height), lambda x, y, z: (1 - x, 1 - z)),
        (2, -1): ((depth, depth + height, width, depth), lambda x, y, z: (x, y)),
    }, (2 * depth + 2 * width, 2 * depth + height)


def uv_get_net_back_center(width, height, depth):
    """Returns the same net for the head, which has no front panel: the back is in the middle and the +X side borders
    the separate face block.

    width: box size across, in texels
    height: box size up, in texels
    depth: box size front to back, in texels
    """
    return {
        (0, 1): ((0, depth, depth, height), lambda x, y, z: (y, 1 - z)),
        (1, 1): ((depth, depth, width, height), lambda x, y, z: (1 - x, 1 - z)),
        (0, -1): ((depth + width, depth, depth, height), lambda x, y, z: (1 - y, 1 - z)),
        (2, 1): ((depth, 0, width, depth), lambda x, y, z: (1 - x, y)),
        (2, -1): ((depth, depth + height, width, depth), lambda x, y, z: (1 - x, 1 - y)),
    }, (2 * depth + width, 2 * depth + height)


def uv_compute_island_size(part):
    """Returns the texture space one part needs, in texels. The head carries its face block beside its net.

    part: box name
    """
    width, depth, height = BODY.get_part_size(part)
    if part == "Head":
        net_width, net_height = uv_get_net_back_center(width, height, depth)[1]
        return width * FACE_DENSITY + net_width, max(height * FACE_DENSITY, net_height)
    return uv_get_net_front_center(width, height, depth)[1]


def uv_pack_islands():
    """Returns the top-left corner of every part's island, keyed by part name.

    Rows run left to right in Body.parts order; rows past the bottom of the texture are not checked.
    """
    left, top, row_height = 1, 1, 0
    origins = {}
    for part in BODY.parts:
        width, height = uv_compute_island_size(part)
        if left + width > TEX_SIZE - 1:
            left, top, row_height = 1, top + row_height + UV_PADDING, 0
        origins[part] = (left, top)
        left += width + UV_PADDING
        row_height = max(row_height, height)
    return origins


def uv_unwrap_cube(cube, part, origin):
    """Lays the six faces of one box onto its island of the texture.

    cube: the box object to unwrap
    part: its box name
    origin: the island's top-left corner, in texels
    """
    box_width, box_depth, box_height = BODY.get_part_size(part)
    mesh = bmesh.new()
    mesh.from_mesh(cube.data)
    uv_layer = mesh.loops.layers.uv.active
    low = Vector([min(vert.co[i] for vert in mesh.verts) for i in range(3)])
    high = Vector([max(vert.co[i] for vert in mesh.verts) for i in range(3)])
    for face in mesh.faces:
        axis = max(range(3), key=lambda i: abs(face.normal[i]))
        key = (axis, 1 if face.normal[axis] > 0 else -1)
        origin_x, origin_y = origin
        if part == "Head" and key == (1, -1):
            (left, top, width, height) = (0, 0, box_width * FACE_DENSITY, box_height * FACE_DENSITY)
            to_panel = lambda x, y, z: (x, 1 - z)
        elif part == "Head":
            (left, top, width, height), to_panel = uv_get_net_back_center(box_width, box_height, box_depth)[0][key]
            origin_x += box_width * FACE_DENSITY
        else:
            (left, top, width, height), to_panel = uv_get_net_front_center(box_width, box_height, box_depth)[0][key]
        for loop in face.loops:
            panel_u, panel_v = to_panel(*[(loop.vert.co[i] - low[i]) / (high[i] - low[i]) for i in range(3)])
            loop[uv_layer].uv = ((origin_x + left + panel_u * width) / TEX_SIZE,
                                 1 - (origin_y + top + panel_v * height) / TEX_SIZE)
    mesh.to_mesh(cube.data)
    mesh.free()


# ---- Mesh ---------------------------------------------------------------------------------------------------

def make_material():
    """Builds the character material: one unfiltered texture, no alpha."""
    image = bpy.data.images.new(NAME + "_Skin", TEX_SIZE, TEX_SIZE)
    image.generated_color = TEX_FILL
    material = bpy.data.materials.new(NAME)
    nodes = material.node_tree.nodes
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    tex = nodes.new("ShaderNodeTexImage")
    tex.location = (-350, 0)
    tex.image = image
    tex.interpolation = 'Closest'
    # texture alpha stays unlinked: a linked Alpha exports as alphaMode BLEND, which EdenSpark draws without depth write
    material.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return material


def make_mesh(material):
    """Builds the body as a single mesh of per-part boxes, every box weighted to the bone of the same name.

    material: what to put on the mesh
    """
    origins = uv_pack_islands()
    cubes = []
    for part, (low, high) in BODY.parts.items():
        low, high = Vector(low) * PX, Vector(high) * PX
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(low + high) / 2, scale=high - low)
        cube = bpy.context.object
        cube.vertex_groups.new(name=part).add(range(len(cube.data.vertices)), 1.0, 'REPLACE')
        uv_unwrap_cube(cube, part, origins[part])
        cubes.append(cube)
    for cube in cubes:
        cube.select_set(True)
    bpy.context.view_layer.objects.active = cubes[0]
    bpy.ops.object.join()
    bpy.ops.object.transform_apply()
    obj = bpy.context.object
    obj.name = obj.data.name = NAME
    obj.data.materials.append(material)
    return obj


# ---- Rig ----------------------------------------------------------------------------------------------------

def make_rig():
    """Builds the armature: the deforming bones of the body plus the IK and pole controls."""
    bpy.ops.object.armature_add(enter_editmode=True)
    rig = bpy.context.object
    rig.name = rig.data.name = NAME + "Rig"
    rig.show_in_front = True
    bones = rig.data.edit_bones
    bones.remove(bones[0])
    controls = {name for name, head, tail, parent in BODY.controls}
    for name, head, tail, parent in BODY.bones + BODY.controls:
        bone = bones.new(name)
        bone.head, bone.tail = Vector(head) * PX, Vector(tail) * PX
        bone.use_deform = name not in controls
        if parent:
            bone.parent = bones[parent]
            bone.use_connect = bone.parent.tail == bone.head
    bpy.ops.object.mode_set(mode='OBJECT')
    rig_add_ik(rig)
    return rig


def rig_calibrate_pole_angle(rig, ik, chain):
    """Sets the pole angle that keeps the rest pose, so the IK bends the chain only as far as its target moved.

    rig: the character armature
    ik: the IK constraint to calibrate
    chain: names of the two bones it drives
    """
    def twist(angle):
        ik.pole_angle = math.radians(angle)
        bpy.context.view_layer.update()
        return sum(abs(bone.matrix.to_quaternion().rotation_difference(bone.bone.matrix_local.to_quaternion()).w) * -1
                   for bone in (rig.pose.bones[name] for name in chain))

    best = min(range(-180, 180), key=twist)
    step, angle = 0.5, float(best)
    while step > 1e-4:
        angle = min((angle - step, angle, angle + step), key=twist)
        step /= 2
    ik.pole_angle = math.radians(angle)


def rig_add_ik(rig):
    """Adds two-bone IK with a pole target to both arms and both legs, and makes each hand and foot copy the
    rotation of its target.

    rig: the character armature
    """
    for side in "LR":
        for upper, lower, end, target, pole in (("UpperLeg", "LowerLeg", "Foot", "IK_Foot", "Pole_Knee"),
                                                ("UpperArm", "LowerArm", "Hand", "IK_Hand", "Pole_Elbow")):
            ik = rig.pose.bones[lower + "." + side].constraints.new('IK')
            ik.target, ik.subtarget = rig, target + "." + side
            ik.pole_target, ik.pole_subtarget = rig, pole + "." + side
            ik.chain_count = 2
            rig_calibrate_pole_angle(rig, ik, (upper + "." + side, lower + "." + side))
            copy = rig.pose.bones[end + "." + side].constraints.new('COPY_ROTATION')
            copy.target, copy.subtarget = rig, target + "." + side


def rig_get_rest_matrix(rig, name):
    """Returns where a bone sits in the rest pose, in armature space.

    rig: the character armature
    name: bone or control name
    """
    return rig.data.bones[name].matrix_local


def rig_get_foot_copy_rotation(rig, side):
    """Returns the constraint that makes a foot follow the rotation of its IK target.

    rig: the character armature
    side: "L" or "R"
    """
    return rig.pose.bones["Foot." + side].constraints["Copy Rotation"]


def rig_compute_foot_lowest_z(rig, side):
    """Returns the height of the lowest corner of the foot box in the pose of the current frame, in meters.

    rig: the character armature
    side: "L" or "R"
    """
    foot = rig.pose.bones["Foot." + side]
    deform = foot.matrix @ foot.bone.matrix_local.inverted()
    low, high = BODY.get_part_box("Foot." + side)
    return min((deform @ (Vector((x, y, z)) * PX)).z
               for x in (low[0], high[0]) for y in (low[1], high[1]) for z in (low[2], high[2]))


# ---- Keys and actions ---------------------------------------------------------------------------------------

def pose_compute_rotation_around_head(pose_bone, rotation):
    """Returns the pose rotation that turns a bone around its own head.

    pose_bone: the bone to turn
    rotation: what to turn by, in rest armature space
    """
    rest = pose_bone.bone.matrix_local
    head = rest.to_translation()
    pivot = Matrix.Translation(head) @ rotation.to_4x4() @ Matrix.Translation(-head)
    return (rest.inverted() @ pivot @ rest).to_quaternion()


def key_insert_rotation(pose_bone, rotation, frame):
    """Keys a bone turned around its head.

    pose_bone: the bone to key
    rotation: what to turn by, in rest armature space
    frame: the frame to key on
    """
    basis = pose_compute_rotation_around_head(pose_bone, rotation)
    basis.make_compatible(pose_bone.rotation_quaternion)
    pose_bone.rotation_quaternion = basis
    pose_bone.keyframe_insert("rotation_quaternion", frame=frame, group=pose_bone.name)


def key_insert_matrix(pose_bone, matrix, frame):
    """Keys a control bone so that, with its parent at rest, it lands where the matrix says.

    pose_bone: the control to key
    matrix: where it should end up, in armature space
    frame: the frame to key on
    """
    basis = pose_bone.bone.matrix_local.inverted() @ matrix
    rotation = basis.to_quaternion()
    rotation.make_compatible(pose_bone.rotation_quaternion)
    pose_bone.location, pose_bone.rotation_quaternion = basis.to_translation(), rotation
    pose_bone.keyframe_insert("location", frame=frame, group=pose_bone.name)
    pose_bone.keyframe_insert("rotation_quaternion", frame=frame, group=pose_bone.name)


def action_start(rig):
    """Clears the pose and starts recording a new action.

    rig: the character armature
    """
    rig.animation_data_create()
    rig.animation_data.action = None
    for pose_bone in rig.pose.bones:
        pose_bone.matrix_basis = Matrix()
    for side in "LR":
        rig_get_foot_copy_rotation(rig, side).influence = 1.0


def action_finish(rig, name):
    """Names the recorded action, keeps it in the file, makes every key linear and returns it.

    rig: the character armature
    name: the action name, which becomes the clip name in the export
    """
    action = rig.animation_data.action
    action.name = name
    action.use_fake_user = True
    for fcurve in anim_utils.action_get_channelbag_for_slot(action, rig.animation_data.action_slot).fcurves:
        for keyframe in fcurve.keyframe_points:
            keyframe.interpolation = 'LINEAR'
    return action


# ---- IK targets ---------------------------------------------------------------------------------------------

def target_compute_arm(rig, side, forward_deg, elbow_deg):
    """Returns the IK_Hand and Pole_Elbow matrices (chest at rest) of an arm lowered from the T-pose.

    rig: the character armature
    side: "L" or "R"
    forward_deg: how far the arm swings forward from hanging down
    elbow_deg: how far the elbow bends
    """
    sign = 1 if side == "L" else -1
    upper = rotate_around_point(BODY.get_bone_head("UpperArm." + side), rotate_around_x(-forward_deg) @ Matrix.Rotation(math.radians(90 * sign), 3, 'Y'))
    lower = upper @ rotate_around_point(BODY.get_bone_head("LowerArm." + side), rotate_around_z(-elbow_deg * sign))
    pole = upper @ rig_get_rest_matrix(rig, "Pole_Elbow." + side)
    return lower @ rig_get_rest_matrix(rig, "IK_Hand." + side), pole


def target_compute_foot(rig, side, center, yaw_deg):
    """Returns the IK_Foot matrix of a foot standing flat.

    rig: the character armature
    side: "L" or "R"
    center: where the sole's center stands, in meters
    yaw_deg: how far the toe points to the character's left
    """
    low, high = BODY.get_part_box("Foot." + side)
    center_rest = Vector(((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2])) * PX
    rest = rig_get_rest_matrix(rig, "IK_Foot." + side)
    turn = rotate_around_z(yaw_deg)
    ankle = center + turn @ (rest.to_translation() - center_rest)
    return Matrix.Translation(ankle) @ turn.to_4x4() @ rest.to_3x3().to_4x4()


def target_compute_hand(rig, side, wrist, aim):
    """Returns the IK_Hand matrix of a hand holding something.

    rig: the character armature
    side: "L" or "R"
    wrist: where the wrist goes, in meters
    aim: the direction the hand points, which is where a held weapon aims
    """
    rest = rig_get_rest_matrix(rig, "IK_Hand." + side)
    turn = (rest.to_3x3() @ Vector((0, 1, 0))).rotation_difference(aim).to_matrix()
    return Matrix.Translation(wrist) @ (turn @ rest.to_3x3()).to_4x4()


def target_compute_pole_at(rig, name, point):
    """Returns a pole target matrix at a given point, keeping the rest orientation.

    rig: the character armature
    name: the pole control name
    point: where to put it, in meters
    """
    return Matrix.Translation(point) @ rig_get_rest_matrix(rig, name).to_3x3().to_4x4()


def target_rotate_limb(rig, root, target, pole, turn):
    """Returns the IK and pole matrices of a whole limb turned around its root joint, which keeps the limb straight.

    rig: the character armature
    root: the bone the limb turns around, such as "UpperArm.L"
    target: the IK control to move
    pole: the pole control to move
    turn: the rotation to apply, in armature space
    """
    pivot = rotate_around_point(BODY.get_bone_head(root), turn)
    return pivot @ rig_get_rest_matrix(rig, target), pivot @ rig_get_rest_matrix(rig, pole)


# ---- Run ----------------------------------------------------------------------------------------------------

def run_compute_hips_yaw_deg(direction):
    """Returns how far the hips turn toward the run direction, in degrees to the left, capped at RUN_HIPS_MAX_TURN_DEG.

    Measured from the nearer of the forward and back axes, so running backward turns the hips as little as
    running forward.

    direction: where the character runs, in the ground plane
    """
    angle = math.degrees(math.atan2(direction.x, -direction.y))
    if abs(angle) > 90:
        angle -= math.copysign(180, angle)
    return max(-RUN_HIPS_MAX_TURN_DEG, min(RUN_HIPS_MAX_TURN_DEG, angle * RUN_HIPS_TURN))


def run_is_foot_on_ground(side, frame):
    """Returns whether a foot stands on the ground on this frame.

    side: "L" or "R"
    frame: cycle frame, 1-based
    """
    land, lift = RUN_FOOT_CONTACT[side]
    return (frame - land) % RUN_CYCLE_FRAMES <= (lift - land) % RUN_CYCLE_FRAMES


def run_compute_hips_height(frame):
    """Returns the hips height relative to standing, in meters: lowest RUN_BOB_LOW_FRAMES after a landing.

    frame: cycle frame, 1-based
    """
    land = RUN_FOOT_CONTACT["L"][0]
    bob = -math.cos(2 * math.pi * (frame - land - RUN_BOB_LOW_FRAMES) / (RUN_CYCLE_FRAMES // 2))
    return (RUN_BOB_PX * bob - RUN_HIPS_DROP_PX) * PX


def run_compute_foot_ground_offset(side, frame):
    """Returns how far the foot center is from the hip joint along the run direction while it stands, in meters.

    It slides from RUN_STRIDE_FRONT_PX ahead to RUN_STRIDE_BACK_PX behind as the body passes over it.

    side: "L" or "R"
    frame: cycle frame, 1-based, inside the foot's ground window
    """
    land, lift = RUN_FOOT_CONTACT[side]
    progress = ((frame - land) % RUN_CYCLE_FRAMES) / ((lift - land) % RUN_CYCLE_FRAMES)
    return (RUN_STRIDE_FRONT_PX * (1 - progress) - RUN_STRIDE_BACK_PX * progress) * PX


def run_compute_foot_position(side, frame):
    """Returns where the foot center is on a run frame: (distance from the hip joint along the run direction,
    height above the ground, share of the outward spread).

    In the air it swings from the liftoff to the landing point along an arc RUN_STEP_HEIGHT_PX high, never
    lower than RUN_FOOT_AIR_CLEARANCE_PX.

    side: "L" or "R"
    frame: cycle frame, 1-based
    """
    if run_is_foot_on_ground(side, frame):
        return run_compute_foot_ground_offset(side, frame), 0.0, 0.0
    land, lift = RUN_FOOT_CONTACT[side]
    air = (land - lift) % RUN_CYCLE_FRAMES
    flight = ((frame - lift) % RUN_CYCLE_FRAMES) / air
    eased = smoothstep(flight)
    to_peak = flight / RUN_STEP_PEAK if flight < RUN_STEP_PEAK else (1 - flight) / (1 - RUN_STEP_PEAK)
    arc = smoothstep(to_peak)
    from_lift = run_compute_foot_ground_offset(side, lift)
    to_land = run_compute_foot_ground_offset(side, land)
    height = max(RUN_STEP_HEIGHT_PX * arc, RUN_FOOT_AIR_CLEARANCE_PX) * PX
    return from_lift + (to_land - from_lift) * eased, height, math.sin(math.pi * flight)


def run_compute_foot_bend(side, frame):
    """Returns how far the foot is bent to a right angle with the shin: 0 while it lies level on the ground, 1 in
    the middle of the flight.

    side: "L" or "R"
    frame: cycle frame, 1-based
    """
    if run_is_foot_on_ground(side, frame):
        return 0.0
    land, lift = RUN_FOOT_CONTACT[side]
    since_lift = (frame - lift) % RUN_CYCLE_FRAMES
    until_land = (land - frame) % RUN_CYCLE_FRAMES
    return min(1.0, since_lift / RUN_FOOT_LIFT_BLEND_FRAMES, until_land / RUN_FOOT_LAND_BLEND_FRAMES)


def run_insert_body_keys(rig, direction, i):
    """Keys the hips, spine and chest turn and both arms on one quarter key of the run cycle. The hips turn
    toward the run direction, the spine and chest turn back; the arms swing the same in every direction.

    rig: the character armature
    direction: where the character runs, in the ground plane
    i: which quarter key, 0..4 for frames 1, 5, 9, 13, 17
    """
    frame = 1 + i * (RUN_CYCLE_FRAMES // 4)
    hips_turn_deg = run_compute_hips_yaw_deg(direction)
    key_insert_rotation(rig.pose.bones["Hips"], rotate_around_z(hips_turn_deg), frame)
    key_insert_rotation(rig.pose.bones["Spine"], rotate_around_z(-hips_turn_deg * RUN_SPINE_UNTURN), frame)
    key_insert_rotation(rig.pose.bones["Chest"], rotate_around_z(-hips_turn_deg * (1 - RUN_SPINE_UNTURN)), frame)
    for side, sign in (("L", 1), ("R", -1)):
        forward = -RUN_PHASE[i] * sign * RUN_ARM_SWING_DEG
        hand, pole = target_compute_arm(rig, side, forward, RUN_ELBOW_DEG + RUN_ELBOW_SWING_DEG * forward / RUN_ARM_SWING_DEG)
        key_insert_matrix(rig.pose.bones["IK_Hand." + side], hand, frame)
        key_insert_matrix(rig.pose.bones["Pole_Elbow." + side], pole, frame)


def make_run_action(rig, name, direction):
    """Builds one run cycle: the body on the quarter keys, the hips height and the foot IK targets on every
    frame, and the foot level-to-right-angle blend (the Copy Rotation influence), kept as level as needed to
    hold the toe in the air above RUN_FOOT_AIR_CLEARANCE_PX.

    rig: the character armature
    name: the action name
    direction: where the character runs, in the ground plane
    """
    action_start(rig)
    heading = Vector(direction).normalized()
    hips_turn_deg = run_compute_hips_yaw_deg(heading)
    for i in range(5):
        run_insert_body_keys(rig, heading, i)
    hips = rig.pose.bones["Hips"]
    armature_to_hips = hips.bone.matrix_local.to_3x3().inverted()
    for frame in range(1, RUN_CYCLE_FRAMES + 2):
        height = run_compute_hips_height(frame)
        hips.location = armature_to_hips @ Vector((0, 0, height))
        hips.keyframe_insert("location", frame=frame, group="Hips")
        hips_matrix = Matrix.Translation((0, 0, height)) @ rotate_around_point(BODY.get_bone_head("Hips"), rotate_around_z(hips_turn_deg))
        for side, sign in (("L", 1), ("R", -1)):
            along, lift, spread = run_compute_foot_position(side, frame)
            hip = (hips_matrix @ BODY.get_bone_head("UpperLeg." + side)).xy
            outward = (rotate_around_z(hips_turn_deg) @ Vector((sign, 0, 0))).xy
            sideways = abs((rotate_around_z(-hips_turn_deg) @ Vector((heading.x, heading.y, 0))).x)
            center = hip + heading * along + outward * RUN_AIR_FOOT_SPREAD_PX * PX * sideways * spread
            key_insert_matrix(rig.pose.bones["IK_Foot." + side], target_compute_foot(rig, side, Vector((center.x, center.y, lift)), hips_turn_deg), frame)
    for side in "LR":
        key_insert_matrix(rig.pose.bones["Pole_Knee." + side], rig_get_rest_matrix(rig, "Pole_Knee." + side), 1)
        key_insert_matrix(rig.pose.bones["Pole_Knee." + side], rig_get_rest_matrix(rig, "Pole_Knee." + side), RUN_CYCLE_FRAMES + 1)

    action_finish(rig, name)
    scene = bpy.context.scene
    influences = {}
    for side in "LR":
        copy = rig_get_foot_copy_rotation(rig, side)
        for frame in range(1, RUN_CYCLE_FRAMES + 1):
            scene.frame_set(frame)
            level = 1.0 - run_compute_foot_bend(side, frame)
            copy.influence = level
            bpy.context.view_layer.update()
            if level < 1.0 and rig_compute_foot_lowest_z(rig, side) < RUN_FOOT_AIR_CLEARANCE_PX * PX:
                bent, level_enough = level, 1.0
                for _ in range(20):
                    copy.influence = (bent + level_enough) / 2
                    bpy.context.view_layer.update()
                    if rig_compute_foot_lowest_z(rig, side) < RUN_FOOT_AIR_CLEARANCE_PX * PX:
                        bent = copy.influence
                    else:
                        level_enough = copy.influence
                level = level_enough
            influences[side, frame] = level
    for side in "LR":
        copy = rig_get_foot_copy_rotation(rig, side)
        for frame in range(1, RUN_CYCLE_FRAMES + 2):
            copy.influence = influences[side, (frame - 1) % RUN_CYCLE_FRAMES + 1]
            copy.keyframe_insert("influence", frame=frame, group="Foot." + side)
    return action_finish(rig, name)


def make_run_actions(rig):
    """Builds a run cycle per direction in RUN_DIRECTIONS and leaves the first one on the rig.

    rig: the character armature
    """
    actions = [make_run_action(rig, name, direction) for name, direction in RUN_DIRECTIONS.items()]
    rig.animation_data.action = actions[0]
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, RUN_CYCLE_FRAMES
    scene.frame_set(1)


# ---- Idle ---------------------------------------------------------------------------------------------------

def idle_compute_hips_height(frame):
    """Returns the hips height relative to standing, in meters: sinks by IDLE_BOB_PX at mid-clip, easing like a
    cosine.

    frame: clip frame, 1-based
    """
    phase = (1 - math.cos(2 * math.pi * (frame - 1) / IDLE_FRAMES)) / 2
    return -(IDLE_HIPS_DROP_PX + IDLE_BOB_PX * phase) * PX


def make_idle_action(rig):
    """Builds the idle clip: the hips are keyed every frame; the foot targets, the knee poles (turned with the
    toes), the arms and the straight torso stay the same, keyed at the clip ends.

    rig: the character armature
    """
    action_start(rig)
    hips = rig.pose.bones["Hips"]
    armature_to_hips = hips.bone.matrix_local.to_3x3().inverted()
    for frame in range(1, IDLE_FRAMES + 2):
        hips.location = armature_to_hips @ Vector((0, 0, idle_compute_hips_height(frame)))
        hips.keyframe_insert("location", frame=frame, group="Hips")
    for frame in (1, IDLE_FRAMES + 1):
        for bone in ("Hips", "Spine", "Chest"):
            key_insert_rotation(rig.pose.bones[bone], Matrix.Identity(3), frame)
        for side, sign in (("L", 1), ("R", -1)):
            out, forward, toe_out = IDLE_FEET[side]
            yaw = sign * toe_out
            key_insert_matrix(rig.pose.bones["IK_Foot." + side], target_compute_foot(rig, side, Vector((sign * out, -forward, 0)) * PX, yaw), frame)
            pole = rotate_around_point(BODY.get_bone_head("UpperLeg." + side), rotate_around_z(yaw)) @ rig_get_rest_matrix(rig, "Pole_Knee." + side)
            key_insert_matrix(rig.pose.bones["Pole_Knee." + side], pole, frame)
            hand, elbow_pole = target_compute_arm(rig, side, 0.0, IDLE_ELBOW_DEG)
            key_insert_matrix(rig.pose.bones["IK_Hand." + side], hand, frame)
            key_insert_matrix(rig.pose.bones["Pole_Elbow." + side], elbow_pole, frame)
            rig_get_foot_copy_rotation(rig, side).keyframe_insert("influence", frame=frame, group="Foot." + side)
    return action_finish(rig, "Idle")


# ---- Aim ----------------------------------------------------------------------------------------------------

def aim_compute_axes(pitch_deg):
    """Returns the forward, up and left directions of an aim.

    pitch_deg: how far the aim points up; negative points down
    """
    pitch = math.radians(pitch_deg)
    return (Vector((0, -math.cos(pitch), math.sin(pitch))), Vector((0, math.sin(pitch), math.cos(pitch))),
            Vector((1, 0, 0)))


def aim_compute_pistol_targets(rig, pitch_deg):
    """Returns the pistol pose: how far the shoulders turn, and the IK_Hand.R, Pole_Elbow.R, IK_Hand.L and
    Pole_Elbow.L matrices that hold the gun on the aim.

    rig: the character armature
    pitch_deg: how far the aim points up; negative points down
    """
    forward, up, left = aim_compute_axes(pitch_deg)
    shoulder = BODY.get_bone_head("UpperArm.R")
    reach = (BODY.get_bone_head("IK_Hand.R") - shoulder).length
    gun = Vector((0, 0, shoulder.z)) + forward * math.sqrt(reach ** 2 - shoulder.x ** 2)
    arm_turn = (BODY.get_bone_head("IK_Hand.R") - shoulder).rotation_difference(gun - shoulder).to_matrix()
    right_pole = rotate_around_point(shoulder, arm_turn) @ rig_get_rest_matrix(rig, "Pole_Elbow.R")

    hand_left, hand_back, hand_down = (offset * PX for offset in AIM_SUPPORT_HAND_PX)
    support = gun + left * hand_left - forward * hand_back - up * hand_down
    elbow_left, elbow_forward, elbow_down = (offset * PX for offset in AIM_SUPPORT_ELBOW_PX)
    left_pole = target_compute_pole_at(rig, "Pole_Elbow.L", BODY.get_bone_head("UpperArm.L")
                                       + left * elbow_left + forward * elbow_forward - up * elbow_down)
    return 0.0, (target_compute_hand(rig, "R", gun, forward), right_pole, target_compute_hand(rig, "L", support, forward), left_pole)


def aim_compute_rifle_targets(rig, pitch_deg):
    """Returns the same for the rifle, which is held across the body with the left hand far out on it.

    rig: the character armature
    pitch_deg: how far the aim points up; negative points down
    """
    forward, up, left = aim_compute_axes(pitch_deg)
    turn_deg = -RIFLE_TORSO_TURN_DEG
    right_shoulder = rotate_around_z(turn_deg) @ BODY.get_bone_head("UpperArm.R")
    left_shoulder = rotate_around_z(turn_deg) @ BODY.get_bone_head("UpperArm.L")
    axis = Vector((-RIFLE_AXIS_PX[0] * PX, 0, right_shoulder.z - RIFLE_AXIS_PX[1] * PX))
    drop = up * RIFLE_HAND_DROP_PX * PX

    stock = axis + forward * RIFLE_STOCK_PX * PX
    grip = stock + forward * RIFLE_GRIP_PX * PX

    reach = (BODY.get_bone_head("IK_Hand.L") - left_shoulder).length * 0.999
    to_axis = axis - drop - left_shoulder
    behind = to_axis.dot(forward)
    along = -behind + math.sqrt(max(behind ** 2 - to_axis.length_squared + reach ** 2, 0.0))
    farthest = (RIFLE_STOCK_PX + RIFLE_LENGTH_PX - RIFLE_SUPPORT_BACK_PX) * PX
    support = axis - drop + forward * min(along, farthest)

    elbow_right, elbow_back, elbow_down = (offset * PX for offset in RIFLE_ELBOW_PX)
    right_pole = target_compute_pole_at(rig, "Pole_Elbow.R", right_shoulder
                                        - left * elbow_right - forward * elbow_back - up * elbow_down)
    support_left, support_forward, support_down = (offset * PX for offset in RIFLE_SUPPORT_ELBOW_PX)
    left_pole = target_compute_pole_at(rig, "Pole_Elbow.L", left_shoulder
                                       + left * support_left + forward * support_forward - up * support_down)
    return turn_deg, (target_compute_hand(rig, "R", grip, forward), right_pole, target_compute_hand(rig, "L", support, forward), left_pole)


def make_aim_action(rig, name, pose):
    """Builds one aim clip, held still: legs at rest, the shoulders turned over the spine and the chest, both
    arms on the weapon. The arm targets hang on the chest, so the turn is taken out of them to leave them
    where the pose puts them.

    rig: the character armature
    name: the action name
    pose: what a weapon's aim_compute_*_targets returned
    """
    turn_deg, arms = pose
    unturn = rotate_around_z(-turn_deg).to_4x4()
    action_start(rig)
    for frame in (1, AIM_FRAMES + 1):
        hips = rig.pose.bones["Hips"]
        hips.keyframe_insert("location", frame=frame, group="Hips")
        key_insert_rotation(rig.pose.bones["Hips"], Matrix.Identity(3), frame)
        for bone in ("Spine", "Chest"):
            key_insert_rotation(rig.pose.bones[bone], rotate_around_z(turn_deg / 2), frame)
        for side in "LR":
            for control in ("IK_Foot.", "Pole_Knee."):
                key_insert_matrix(rig.pose.bones[control + side], rig_get_rest_matrix(rig, control + side), frame)
            rig_get_foot_copy_rotation(rig, side).keyframe_insert("influence", frame=frame, group="Foot." + side)
        for control, matrix in zip(("IK_Hand.R", "Pole_Elbow.R", "IK_Hand.L", "Pole_Elbow.L"), arms):
            key_insert_matrix(rig.pose.bones[control], unturn @ matrix, frame)
    return action_finish(rig, name)


# ---- Death --------------------------------------------------------------------------------------------------

def death_compute_limb_rotations(side):
    """Returns the limb rotations the death clip blends between, around the shoulder or the hip from the T-pose,
    in the body frame: the arm straight forward, and the arm and the leg pointing at the feet spread outward.

    A rotated rest target stays at full reach, so the limb stays straight.

    side: "L" or "R"
    """
    sign = 1 if side == "L" else -1
    arm_forward = Matrix.Rotation(math.radians(-90 * sign), 3, 'Z')
    arm_spread = Matrix.Rotation(math.radians((90 - DEATH_ARM_SPREAD_DEG) * sign), 3, 'Y')
    leg_spread = Matrix.Rotation(math.radians(-DEATH_LEG_SPREAD_DEG * sign), 3, 'Y')
    return arm_forward, arm_spread, leg_spread


def make_death_action(rig):
    """Builds the death clip, every frame keyed. The body (the hips) turns back around the heel line; the foot
    targets hang on the root, so they are carried with it, while the arm and knee targets ride on the body
    already.

    rig: the character armature
    """
    action_start(rig)
    fall_start = 1 + DEATH_STRAIGHTEN_FRAMES
    settle_start = fall_start + DEATH_FALL_FRAMES
    last = settle_start + DEATH_SETTLE_FRAMES
    heels = Vector((0, Body.LEG_THICKNESS / 2, 0)) * PX
    lying = rotate_around_point(heels, Matrix.Rotation(math.radians(-90), 3, 'X'))
    lift = Body.CHEST_SIZE[1] / 2 * PX - (lying @ BODY.get_bone_head("Hips")).z

    # idle targets in the body frame: the feet stand on the floor below the lowered hips
    idle = {}
    for side, sign in (("L", 1), ("R", -1)):
        out, forward, toe_out = IDLE_FEET[side]
        foot = target_compute_foot(rig, side, Vector((sign * out, -forward, 0)) * PX, sign * toe_out)
        idle["IK_Foot." + side] = Matrix.Translation((0, 0, IDLE_HIPS_DROP_PX * PX)) @ foot
        idle["Pole_Knee." + side] = rotate_around_point(BODY.get_bone_head("UpperLeg." + side), rotate_around_z(sign * toe_out)) @ rig_get_rest_matrix(rig, "Pole_Knee." + side)
        idle["IK_Hand." + side], idle["Pole_Elbow." + side] = target_compute_arm(rig, side, 0.0, IDLE_ELBOW_DEG)

    for frame in range(1, last + 1):
        straighten = smoothstep((frame - 1) / DEATH_STRAIGHTEN_FRAMES)
        fall = max(0.0, min(1.0, (frame - fall_start) / DEATH_FALL_FRAMES)) ** 2
        settle = smoothstep((frame - settle_start) / DEATH_SETTLE_FRAMES)

        body = Matrix.Translation((0, 0, lift * fall - IDLE_HIPS_DROP_PX * PX * (1 - straighten)))
        body = body @ rotate_around_point(heels, Matrix.Rotation(math.radians(-90 * fall), 3, 'X'))
        key_insert_matrix(rig.pose.bones["Hips"], body @ rig_get_rest_matrix(rig, "Hips"), frame)
        for bone in ("Spine", "Chest"):
            key_insert_rotation(rig.pose.bones[bone], Matrix.Identity(3), frame)

        for side in "LR":
            arm_forward, arm_spread, leg_spread = death_compute_limb_rotations(side)
            arm = arm_forward.to_quaternion().slerp(arm_spread.to_quaternion(), settle).to_matrix()
            hand, elbow = target_rotate_limb(rig, "UpperArm." + side, "IK_Hand." + side, "Pole_Elbow." + side, arm)
            leg_forward = Matrix.Rotation(math.radians(-DEATH_LEG_FORWARD_DEG), 3, 'X')
            leg = leg_forward.to_quaternion().slerp(leg_spread.to_quaternion(), settle).to_matrix()
            foot, knee = target_rotate_limb(rig, "UpperLeg." + side, "IK_Foot." + side, "Pole_Knee." + side, leg)
            targets = {"IK_Hand.": hand, "Pole_Elbow.": elbow, "IK_Foot.": foot, "Pole_Knee.": knee}
            for control, matrix in targets.items():
                name = control + side
                matrix = lerp_matrix(idle[name], matrix, straighten)
                key_insert_matrix(rig.pose.bones[name], body @ matrix if control == "IK_Foot." else matrix, frame)
            rig_get_foot_copy_rotation(rig, side).keyframe_insert("influence", frame=frame, group="Foot." + side)
    return action_finish(rig, "Death")


# ---- Main ---------------------------------------------------------------------------------------------------

def main():
    """Builds the character, its actions and the glTF exporter, and saves the .blend next to this script."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    collection = bpy.data.collections.new("Collection")
    bpy.context.scene.collection.children.link(collection)
    bpy.context.view_layer.active_layer_collection = bpy.context.view_layer.layer_collection.children[collection.name]

    obj = make_mesh(make_material())
    rig = make_rig()
    obj.select_set(True)
    bpy.ops.object.parent_set(type='ARMATURE')
    make_idle_action(rig)
    make_death_action(rig)
    for name, pitch in AIM_PITCHES.items():
        make_aim_action(rig, "Aim_" + name, aim_compute_pistol_targets(rig, pitch))
        make_aim_action(rig, "AimRifle_" + name, aim_compute_rifle_targets(rig, pitch))
    make_run_actions(rig)

    with bpy.context.temp_override(collection=collection):
        bpy.ops.collection.exporter_add(name="IO_FH_gltf2")
    export = collection.exporters[0].export_properties
    export.filepath = EXPORT_PATH
    export.export_format = 'GLB'
    export.export_def_bones = True

    bpy.ops.wm.save_as_mainfile(filepath=OUT)


main()
