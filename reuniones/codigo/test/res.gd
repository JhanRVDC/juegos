extends Node
func _ready():
	var m = get_parent(); await get_tree().create_timer(3).timeout
	await RenderingServer.frame_post_draw
	print(get_viewport().get_texture().get_size(), " ov ", TextServerManager.get_primary_interface().font_get_global_oversampling())
	get_viewport().get_texture().get_image().save_png(OS.get_environment("MESA_OUT") + "/res.png"); get_tree().quit()
