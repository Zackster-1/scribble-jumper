extends SceneTree
## Dumps all procedurally generated art to PNG files for inspection.

func _initialize() -> void:
	var art: Node = load("res://scripts/art.gd").new()
	get_root().add_child(art)
	# let _ready run across frames
	for i in range(5):
		await process_frame
	art.save_all()
	print("dump complete")
	quit()