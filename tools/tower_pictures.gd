extends SceneTree
## 탑 모델을 찍어 건설 카드의 그림으로 저장한다. 모델을 바꾸면 다시 돌린다.
## godot --path . -s res://tools/tower_pictures.gd


func _initialize() -> void:
	await process_frame
	var view := SubViewport.new()
	view.size = Vector2i(440, 440)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 30, 0)
	sun.light_color = Color("fff0d0")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	view.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("b6c4de")
	env.environment.ambient_light_energy = 0.8
	view.add_child(env)
	var eye := Camera3D.new()
	eye.fov = 30.0
	view.add_child(eye)
	eye.look_at_from_position(Vector3(1.5, 1.15, 2.05), Vector3(0, 0.47, 0))
	var prop: GDScript = load("res://game/prop.gd")
	for id: StringName in [&"ballista", &"mortar", &"frost"]:
		var m: Node3D = prop.make(id, 1.0)
		view.add_child(m)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var im := view.get_texture().get_image()
		im.resize(220, 220, Image.INTERPOLATE_LANCZOS)
		im.save_webp("res://assets/pictures/tower-%s.webp" % id, true, 0.92)
		m.queue_free()
	quit()
