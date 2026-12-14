extends SceneTree
## Schermate del tavolo per controllare l'impaginazione:
## xvfb-run godot --path . --resolution 1920x1080 -s tests/foto.gd -- prova=4 io turni=3 foto=build/foto/a.png
## altri parametri: regole=N (pagina N del regolamento), diario, zoom=<personaggio>, finale, tutorial, menu, dopo=secondi
func _init() -> void:
	var par := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		par[kv[0]] = kv[1] if kv.size() > 1 else ""
	var scena = load("res://scenes/main.tscn").instantiate()
	root.add_child(scena)
	await create_timer(0.4).timeout
	if par.has("regole"):
		scena.sovrapposto = "regole"
		scena.pagina_regole = int(par.regole)
	if par.has("diario"):
		scena.sovrapposto = "diario"
	if par.has("zoom"):
		scena.zoom_id = str(par.zoom)
		scena.sovrapposto = "zoom"
	if par.has("finale"):
		while scena.m.s.fase != "fine":
			scena._avanza_prova(999)
		scena.sovrapposto = "finale"
	if par.has("scelta"):
		scena.m.s.fase = "scelta"
		scena.m.s.scelta = {"g": 0, "tipo": str(par.scelta)}
		if par.has("primo"):
			for a in scena.m.s.aree:
				for i in scena.m.s.aree[a].size():
					if int(scena.m.s.aree[a][i]) >= 0 and scena.sel_cubo.is_empty():
						scena.sel_cubo = {"a": a, "i": i}
	if par.has("tutorial_passi"):
		for k in int(par.tutorial_passi):
			scena.tut_letti[k] = true
	await create_timer(float(par.get("dopo", 1.5))).timeout
	await RenderingServer.frame_post_draw
	var f: String = par.get("foto", "build/foto/foto.png")
	DirAccess.make_dir_recursive_absolute(f.get_base_dir())
	root.get_texture().get_image().save_png(f)
	print("salvata ", f)
	quit()
