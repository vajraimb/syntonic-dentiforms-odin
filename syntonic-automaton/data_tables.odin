//------------------------------------------------------------------------------
//  data_tables -- the assets this film uses.
//
//  The first eight meshes keep the order of the original demo: the room cube
//  and its six reflective faces.  Everything after that is the robot, built
//  from the .dmesh files in data/mesh by tools/gen_assets.py.
//------------------------------------------------------------------------------
package main

Data_Texture :: enum int {
	SPOT_LIGHT,
	LINE1,
	WHITE,
	BLACK,
	SUBTITLES,
	TITLE,
	END_CARD,
	COUNT,
}

data_texture_paths := [int(Data_Texture.COUNT)]string{
	"data/tex/SpotLight.png",
	"data/tex/White.png",
	"data/tex/White.png",
	"data/tex/Black.png",
	"data/tex/Subtitles.png",
	"data/tex/Title.png",
	"data/tex/EndCard.png",
}

Data_Mesh :: enum int {
	BOX,
	CUBE,
	CUBE_NX,
	CUBE_NY,
	CUBE_NZ,
	CUBE_PX,
	CUBE_PY,
	CUBE_PZ,

	PELVIS,
	ABDOMEN,
	TORSO,
	HEAD,
	FACE_PLATE,
	EYE_RING,
	EYE,
	CORE,
	ANTENNA,
	UPPER_ARM,
	FOREARM,
	HAND,
	THIGH,
	SHIN,
	FOOT,
	JOINT,
	CYLINDER,
	CHEST_PLATE,
	GEAR_LARGE,
	GEAR_SMALL,
	SPINE,

	COUNT,
}

data_mesh_paths := [int(Data_Mesh.COUNT)]string{
	"data/mesh/Box.dmesh",
	"data/mesh/Cube.dmesh",
	"data/mesh/CubeNX.dmesh",
	"data/mesh/CubeNY.dmesh",
	"data/mesh/CubeNZ.dmesh",
	"data/mesh/CubePX.dmesh",
	"data/mesh/CubePY.dmesh",
	"data/mesh/CubePZ.dmesh",

	"data/mesh/Pelvis.dmesh",
	"data/mesh/Abdomen.dmesh",
	"data/mesh/Torso.dmesh",
	"data/mesh/Head.dmesh",
	"data/mesh/FacePlate.dmesh",
	"data/mesh/EyeRing.dmesh",
	"data/mesh/Eye.dmesh",
	"data/mesh/Core.dmesh",
	"data/mesh/Antenna.dmesh",
	"data/mesh/UpperArm.dmesh",
	"data/mesh/Forearm.dmesh",
	"data/mesh/Hand.dmesh",
	"data/mesh/Thigh.dmesh",
	"data/mesh/Shin.dmesh",
	"data/mesh/Foot.dmesh",
	"data/mesh/Joint.dmesh",
	"data/mesh/Cylinder.dmesh",
	"data/mesh/ChestPlate.dmesh",
	"data/mesh/GearLarge.dmesh",
	"data/mesh/GearSmall.dmesh",
	"data/mesh/Spine.dmesh",
}
