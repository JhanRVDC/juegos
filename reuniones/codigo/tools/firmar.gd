extends SceneTree
## godot --headless -s tools/firmar.gd -- <clave.key> <juego.pck> <versión> <código> <salida.json>
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var key := CryptoKey.new()
	if not FileAccess.file_exists(a[0]):
		key = Crypto.new().generate_rsa(3072)
		key.save(a[0])
		key.save("res://actualizaciones.pub", true)
		print("clave nueva")
	key.load(a[0])
	var d := FileAccess.get_file_as_bytes(a[1])
	if d.is_empty():
		quit()
		return
	var c := HashingContext.new()
	c.start(HashingContext.HASH_SHA256)
	c.update(d)
	var h := {"v": a[2], "code": int(a[3]), "sha": c.finish().hex_encode()}
	h["sig"] = Marshalls.raw_to_base64(Crypto.new().sign(HashingContext.HASH_SHA256, ("reuniones|%s|%d|%s" % [h.v, h.code, h.sha]).sha256_buffer(), key))
	FileAccess.open(a[4], FileAccess.WRITE).store_string(JSON.stringify(h))
	print("firmado ", h.v, " ", d.size())
	quit()
