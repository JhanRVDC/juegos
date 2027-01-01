extends Node
func _ready():
	var o := FileAccess.open("/tmp/rep.txt", FileAccess.WRITE)
	for e in Replay.read(OS.get_environment("REP")): o.store_line(JSON.stringify(e))
	o.close(); print("LEIDA"); get_tree().quit()
