extends SceneTree
## CLI: godot --headless --path . --script res://tools/build_sprite_frames.gd [-- nombre ...]
## Construye resources/sprite_frames/*.tres a partir de assets/sprites/strips/*/.
## Con nombres (p. ej. `-- cancerbero`), solo esos.

const Builder := preload("res://tools/sprite_frames_builder.gd")


func _init() -> void:
	var nombres := OS.get_cmdline_user_args()
	var saved := PackedStringArray()
	if nombres.is_empty():
		saved = Builder.build_all()
	else:
		for nombre in nombres:
			var out := Builder.build("%s/%s/%s.json" % [Builder.STRIPS_DIR, nombre, nombre])
			if out != "":
				saved.append(out)
	quit(0 if saved.size() > 0 else 1)
