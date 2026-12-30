# Model-space pivots from the two Rocketbox move textures, in tools/people.gd order.
# Each child pivot solves parent * pivot = child * pivot over every baked frame.
# Hinge centers are on the fitted axes perpendicular to the incoming limb.
# Hip centers use the clips whose horizontal root motion averages to zero.
# The baked deformation maps already include the original rest rotations.
# Pivot frames therefore keep model axes. Posed frame = skin matrix * pivot frame.
extends RefCounted

const BONES = ["Pelvis", "Spine", "Spine1", "Spine2", "Neck", "Head", "L Clavicle", "L UpperArm", "L Forearm", "L Hand", "R Clavicle", "R UpperArm", "R Forearm", "R Hand", "L Thigh", "L Calf", "L Foot", "L Toe0", "R Thigh", "R Calf", "R Foot", "R Toe0", "L Finger0", "L Finger01", "L Finger1", "L Finger11", "L Finger2", "L Finger21", "L Finger3", "L Finger31", "L Finger4", "L Finger41", "R Finger0", "R Finger01", "R Finger1", "R Finger11", "R Finger2", "R Finger21", "R Finger3", "R Finger31", "R Finger4", "R Finger41"]
const PARENT = [-1, 0, 1, 2, 3, 4, 4, 6, 7, 8, 4, 10, 11, 12, 1, 14, 15, 16, 1, 18, 19, 20, 9, 22, 9, 24, 9, 26, 9, 28, 9, 30, 13, 32, 13, 34, 13, 36, 13, 38, 13, 40]

const F = [
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 0.923294, 0.000000)), # 0 Pelvis
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.043541, 0.001578)), # 1 Spine
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.167581, 0.004451)), # 2 Spine1
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.288864, 0.017687)), # 3 Spine2
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.453840, 0.071729)), # 4 Neck
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.522371, 0.056134)), # 5 Head
	Transform3D(Basis.IDENTITY, Vector3(-0.076511, 1.402798, 0.056191)), # 6 L Clavicle
	Transform3D(Basis.IDENTITY, Vector3(-0.172128, 1.380043, 0.060530)), # 7 L UpperArm
	Transform3D(Basis.IDENTITY, Vector3(-0.358875, 1.209847, 0.062789)), # 8 L Forearm
	Transform3D(Basis.IDENTITY, Vector3(-0.524411, 1.063053, -0.030609)), # 9 L Hand
	Transform3D(Basis.IDENTITY, Vector3(0.076511, 1.402798, 0.056191)), # 10 R Clavicle
	Transform3D(Basis.IDENTITY, Vector3(0.172128, 1.380043, 0.060530)), # 11 R UpperArm
	Transform3D(Basis.IDENTITY, Vector3(0.358875, 1.209847, 0.062789)), # 12 R Forearm
	Transform3D(Basis.IDENTITY, Vector3(0.524411, 1.063053, -0.030609)), # 13 R Hand
	Transform3D(Basis.IDENTITY, Vector3(-0.088370, 0.923294, 0.000000)), # 14 L Thigh
	Transform3D(Basis.IDENTITY, Vector3(-0.103955, 0.498722, 0.032028)), # 15 L Calf
	Transform3D(Basis.IDENTITY, Vector3(-0.118498, 0.099671, 0.062511)), # 16 L Foot
	Transform3D(Basis.IDENTITY, Vector3(-0.151893, 0.002404, -0.068639)), # 17 L Toe0
	Transform3D(Basis.IDENTITY, Vector3(0.088370, 0.923294, 0.000000)), # 18 R Thigh
	Transform3D(Basis.IDENTITY, Vector3(0.103955, 0.498722, 0.032028)), # 19 R Calf
	Transform3D(Basis.IDENTITY, Vector3(0.118498, 0.099671, 0.062511)), # 20 R Foot
	Transform3D(Basis.IDENTITY, Vector3(0.151893, 0.002404, -0.068639)), # 21 R Toe0
	Transform3D(Basis.IDENTITY, Vector3(-0.525560, 1.044059, -0.070413)), # 22 L Finger0
	Transform3D(Basis.IDENTITY, Vector3(-0.524043, 1.023779, -0.087837)), # 23 L Finger01
	Transform3D(Basis.IDENTITY, Vector3(-0.567047, 0.997195, -0.084479)), # 24 L Finger1
	Transform3D(Basis.IDENTITY, Vector3(-0.585696, 0.966904, -0.097217)), # 25 L Finger11
	Transform3D(Basis.IDENTITY, Vector3(-0.577142, 0.993940, -0.066065)), # 26 L Finger2
	Transform3D(Basis.IDENTITY, Vector3(-0.594616, 0.956441, -0.076890)), # 27 L Finger21
	Transform3D(Basis.IDENTITY, Vector3(-0.578081, 0.989787, -0.043741)), # 28 L Finger3
	Transform3D(Basis.IDENTITY, Vector3(-0.592988, 0.955439, -0.054140)), # 29 L Finger31
	Transform3D(Basis.IDENTITY, Vector3(-0.572369, 0.987077, -0.024246)), # 30 L Finger4
	Transform3D(Basis.IDENTITY, Vector3(-0.577478, 0.958383, -0.030993)), # 31 L Finger41
	Transform3D(Basis.IDENTITY, Vector3(0.525560, 1.044059, -0.070413)), # 32 R Finger0
	Transform3D(Basis.IDENTITY, Vector3(0.524043, 1.023779, -0.087837)), # 33 R Finger01
	Transform3D(Basis.IDENTITY, Vector3(0.567047, 0.997195, -0.084479)), # 34 R Finger1
	Transform3D(Basis.IDENTITY, Vector3(0.585696, 0.966904, -0.097217)), # 35 R Finger11
	Transform3D(Basis.IDENTITY, Vector3(0.577142, 0.993940, -0.066065)), # 36 R Finger2
	Transform3D(Basis.IDENTITY, Vector3(0.594616, 0.956441, -0.076890)), # 37 R Finger21
	Transform3D(Basis.IDENTITY, Vector3(0.578081, 0.989787, -0.043741)), # 38 R Finger3
	Transform3D(Basis.IDENTITY, Vector3(0.592988, 0.955439, -0.054140)), # 39 R Finger31
	Transform3D(Basis.IDENTITY, Vector3(0.572369, 0.987077, -0.024246)), # 40 R Finger4
	Transform3D(Basis.IDENTITY, Vector3(0.577478, 0.958383, -0.030993)), # 41 R Finger41
]

# Fitted elbow and knee axes in bind space. Signs chosen toward positive X.
const F_HINGE = {
	8: Vector3(0.6730650, -0.7389113, -0.0315227),
	12: Vector3(0.6730647, 0.7389117, 0.0315184),
	15: Vector3(0.9599108, -0.0559026, -0.2746745),
	19: Vector3(0.9599106, 0.0559045, 0.2746750),
}

const M = [
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 0.895208, 0.000000)), # 0 Pelvis
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.015441, 0.001633)), # 1 Spine
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.168420, 0.008608)), # 2 Spine1
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.321177, 0.019714)), # 3 Spine2
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.520864, 0.012150)), # 4 Neck
	Transform3D(Basis.IDENTITY, Vector3(0.000000, 1.587031, -0.008136)), # 5 Head
	Transform3D(Basis.IDENTITY, Vector3(-0.072818, 1.459451, 0.023604)), # 6 L Clavicle
	Transform3D(Basis.IDENTITY, Vector3(-0.210368, 1.428112, 0.025400)), # 7 L UpperArm
	Transform3D(Basis.IDENTITY, Vector3(-0.416143, 1.229871, 0.019218)), # 8 L Forearm
	Transform3D(Basis.IDENTITY, Vector3(-0.587635, 1.045575, -0.080877)), # 9 L Hand
	Transform3D(Basis.IDENTITY, Vector3(0.072818, 1.459451, 0.023604)), # 10 R Clavicle
	Transform3D(Basis.IDENTITY, Vector3(0.210368, 1.428112, 0.025400)), # 11 R UpperArm
	Transform3D(Basis.IDENTITY, Vector3(0.416143, 1.229871, 0.019218)), # 12 R Forearm
	Transform3D(Basis.IDENTITY, Vector3(0.587635, 1.045575, -0.080877)), # 13 R Hand
	Transform3D(Basis.IDENTITY, Vector3(-0.088373, 0.895208, 0.000000)), # 14 L Thigh
	Transform3D(Basis.IDENTITY, Vector3(-0.109490, 0.497044, -0.016299)), # 15 L Calf
	Transform3D(Basis.IDENTITY, Vector3(-0.116977, 0.101630, 0.014534)), # 16 L Foot
	Transform3D(Basis.IDENTITY, Vector3(-0.151157, 0.002446, -0.119269)), # 17 L Toe0
	Transform3D(Basis.IDENTITY, Vector3(0.088373, 0.895208, 0.000000)), # 18 R Thigh
	Transform3D(Basis.IDENTITY, Vector3(0.109490, 0.497044, -0.016299)), # 19 R Calf
	Transform3D(Basis.IDENTITY, Vector3(0.116977, 0.101630, 0.014534)), # 20 R Foot
	Transform3D(Basis.IDENTITY, Vector3(0.151157, 0.002446, -0.119269)), # 21 R Toe0
	Transform3D(Basis.IDENTITY, Vector3(-0.588586, 1.026740, -0.118608)), # 22 L Finger0
	Transform3D(Basis.IDENTITY, Vector3(-0.586940, 1.005749, -0.137590)), # 23 L Finger01
	Transform3D(Basis.IDENTITY, Vector3(-0.638080, 0.981203, -0.133126)), # 24 L Finger1
	Transform3D(Basis.IDENTITY, Vector3(-0.651333, 0.954454, -0.142444)), # 25 L Finger11
	Transform3D(Basis.IDENTITY, Vector3(-0.646439, 0.976519, -0.111193)), # 26 L Finger2
	Transform3D(Basis.IDENTITY, Vector3(-0.660152, 0.942464, -0.120973)), # 27 L Finger21
	Transform3D(Basis.IDENTITY, Vector3(-0.647047, 0.974613, -0.088645)), # 28 L Finger3
	Transform3D(Basis.IDENTITY, Vector3(-0.656569, 0.943575, -0.097722)), # 29 L Finger31
	Transform3D(Basis.IDENTITY, Vector3(-0.639534, 0.972669, -0.068435)), # 30 L Finger4
	Transform3D(Basis.IDENTITY, Vector3(-0.642851, 0.944646, -0.075416)), # 31 L Finger41
	Transform3D(Basis.IDENTITY, Vector3(0.588586, 1.026740, -0.118608)), # 32 R Finger0
	Transform3D(Basis.IDENTITY, Vector3(0.586940, 1.005749, -0.137590)), # 33 R Finger01
	Transform3D(Basis.IDENTITY, Vector3(0.638080, 0.981203, -0.133126)), # 34 R Finger1
	Transform3D(Basis.IDENTITY, Vector3(0.651333, 0.954454, -0.142444)), # 35 R Finger11
	Transform3D(Basis.IDENTITY, Vector3(0.646439, 0.976519, -0.111193)), # 36 R Finger2
	Transform3D(Basis.IDENTITY, Vector3(0.660152, 0.942464, -0.120973)), # 37 R Finger21
	Transform3D(Basis.IDENTITY, Vector3(0.647047, 0.974613, -0.088645)), # 38 R Finger3
	Transform3D(Basis.IDENTITY, Vector3(0.656569, 0.943575, -0.097722)), # 39 R Finger31
	Transform3D(Basis.IDENTITY, Vector3(0.639534, 0.972669, -0.068435)), # 40 R Finger4
	Transform3D(Basis.IDENTITY, Vector3(0.642851, 0.944646, -0.075416)), # 41 R Finger41
]

# Fitted elbow and knee axes in bind space. Signs chosen toward positive X.
const M_HINGE = {
	8: Vector3(0.6843583, -0.7148510, 0.1436724),
	12: Vector3(0.6843549, 0.7148535, -0.1436758),
	15: Vector3(0.9605042, -0.0396537, -0.2754255),
	19: Vector3(0.9605045, 0.0396559, 0.2754244),
}
