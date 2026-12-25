extends RefCounted

const Kit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const SANDSTONE := preload("res://world/tracks/solana_strait/cliff_face.jpg")
const GRANITE := preload("res://world/drylands/rock_face_03.jpg")
const SHALE := preload("res://world/drylands/rock_face_04.jpg")


static func material(shader: Shader, quality: int, bedrock := SANDSTONE, fragments := GRANITE) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = shader
	surface.set_shader_parameter(&"slab", Kit.tiled_texture(bedrock))
	surface.set_shader_parameter(&"talus", Kit.tiled_texture(fragments))
	surface.set_shader_parameter(&"mineral", Kit.tiled_texture(preload("res://world/tracks/solana_strait/coast_grain.png")))
	surface.set_shader_parameter(&"fine", quality > 0)
	return surface
