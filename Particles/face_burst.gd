extends CPUParticles2D

@export var face_textures : Array [Texture2D]

func burst(face_id: int) -> void:
	texture = face_textures[face_id]
	emitting = true
	await  get_tree().create_timer(lifetime).timeout
	queue_free()
