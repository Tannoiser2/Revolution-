extends SceneTree
## Il tutorial guidato arriva fino in fondo senza bloccarsi (si legge ogni passo e si fanno le offerte).
## Uso: godot --headless --path . -s tests/tutorial.gd
func _init() -> void:
	var scena = load("res://scenes/main.tscn").instantiate()
	root.add_child(scena)
	await create_timer(0.3).timeout
	scena._inizia_tutorial()
	scena.velocita = 2
	var passi_visti := {}
	var t0 := Time.get_ticks_msec()
	var rng := RandomNumberGenerator.new()
	while Time.get_ticks_msec() - t0 < 240000:
		await create_timer(0.25).timeout
		scena._aggiorna_passo()
		var p: int = scena.tut_passo
		passi_visti[p] = true
		if p == 90:
			break
		var testo: Dictionary = Testi.tutorial(p, scena)
		if str(testo.titolo) == "":
			print("ERRORE: passo senza testo ", p)
			quit(1)
			return
		if bool(testo.get("avanti", true)) and not scena.tut_letti.has(p):
			scena.tut_letti[p] = true
		var m: Motore = scena.m
		if m.s.fase == "offerte" and not m.s.gioc[0].pronto:
			scena.bozza = IA.offerta(m, 0, rng, "facile")
			scena._conferma_offerta()
		if m.s.fase == "scelta" and int(m.s.scelta.g) == 0 and scena.tut_letti.has(20):
			m.scegli(0, IA.scelta(m, 0))
	print("passi visti: ", passi_visti.keys())
	print("turno ", scena.m.s.turno, " fase ", scena.m.s.fase)
	var ok: bool = scena.tut_passo == 90
	print("tutorial completo" if ok else "ERRORE: tutorial bloccato al passo %d" % scena.tut_passo)
	quit(0 if ok else 1)
