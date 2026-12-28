extends Node
## Persistent high-score storage (plain file, no engine-specific editor format).

const SAVE_PATH := "user://scribble_highscore.txt"

var high_score := 0


func _ready() -> void:
	load_high_score()


func load_high_score() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			var txt := f.get_as_text().strip_edges()
			f.close()
			if txt.is_valid_int():
				high_score = int(txt)


func submit_score(score: int) -> bool:
	## Returns true if this beat the previous record.
	if score > high_score:
		high_score = score
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(str(score))
			f.close()
		return true
	return false
