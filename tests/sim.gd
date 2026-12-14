extends SceneTree
## Partite automatiche tutte IA: controlla che le regole non si blocchino e che i conti tornino.
## Uso: godot --headless --path . -s tests/sim.gd -- [corto] [livelli=esperto,facile,...]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var corto := "corto" in args
	var partite := 4 if corto else 30
	var livelli_scelti: Array = []
	var seme_base := 1000
	for a in args:
		if a.begins_with("livelli="):
			livelli_scelti = a.substr(8).split(",")
		elif a.begins_with("seme="):
			seme_base = int(a.substr(5))
		elif a.begins_with("partite="):
			partite = int(a.substr(8))
		elif a.begins_with("esp="):
			# esp=chiave:valore,chiave:valore per provare parametri del livello esperto
			for kv in a.substr(4).split(","):
				var x := kv.split(":")
				IA.LIVELLI.esperto[x[0]] = float(x[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var errori := 0
	var vittorie := {}
	var punti_liv := {}
	var turni_tot := 0
	var t0 := Time.get_ticks_msec()
	var decisioni := 0
	var max_pubblico := 0
	for p in partite:
		var n := 3 + p % 2
		var gs: Array = []
		for i in n:
			var liv: String = livelli_scelti[i % livelli_scelti.size()] if livelli_scelti.size() else ["normale", "esperto", "facile", "normale"][i]
			gs.append({"nome": "%s-%d" % [liv, i], "colore": i, "tipo": "ia", "car": i % Regole.CARATTERI.size(), "liv": liv})
		var m := Motore.new()
		m.nuova(gs, {"rimborsi": p % 3 == 1, "bonus": p % 3 == 2}, seme_base + p)
		rng.seed = seme_base * 7 + p
		var passi := 0
		while m.s.fase != "fine" and passi < 5000:
			passi += 1
			var lung := JSON.stringify(m.pubblico()).length()
			if lung > max_pubblico:
				max_pubblico = lung
			match m.s.fase:
				"offerte":
					for i in m.mancano():
						var g: Dictionary = m.s.gioc[i]
						var off := IA.offerta(m, i, rng, g.liv, Regole.CARATTERI[int(g.car)])
						decisioni += 1
						var e := m.offri(i, off)
						if e != "":
							print("ERRORE offerta: ", e, " ", off, " borsa ", g.borsa)
							errori += 1
							m.offri(i, _riserva(m, i))
				"risoluzione":
					m.passo()
				"scelta":
					var g := int(m.s.scelta.g)
					var e := m.scegli(g, IA.scelta(m, g))
					if e != "":
						print("ERRORE scelta: ", e)
						errori += 1
						m.scegli(g, {})
		# controlli: cubi sul tabellone + in riserva = 25 a testa
		for i in m.n_gioc():
			var sul := 0
			for a in m.s.aree:
				for o in m.s.aree[a]:
					if int(o) == i:
						sul += 1
			if sul + int(m.s.gioc[i].cubi) != Regole.CUBI:
				print("ERRORE cubi giocatore ", i)
				errori += 1
		if m.s.fase != "fine":
			print("ERRORE: partita bloccata")
			errori += 1
		var v := m.vincitori()
		var riga := []
		for i in m.n_gioc():
			riga.append("%s %d" % [m.nome(i), int(m.s.gioc[i].punti)])
			var lv: String = m.s.gioc[i].liv
			if not punti_liv.has(lv):
				punti_liv[lv] = [0, 0]
			punti_liv[lv][0] += int(m.s.gioc[i].punti)
			punti_liv[lv][1] += 1
		turni_tot += int(m.s.turno)
		print("partita %d: %d turni — %s" % [p, m.s.turno, ", ".join(riga)])
		for i in v:
			var lv: String = m.s.gioc[i].liv
			vittorie[lv] = vittorie.get(lv, 0) + 1
	print("turni medi: %.1f" % (float(turni_tot) / partite))
	print("vittorie per livello: ", vittorie)
	for lv in punti_liv:
		print("punti medi %s: %.1f" % [lv, float(punti_liv[lv][0]) / punti_liv[lv][1]])
	print("tempo medio per decisione: %.0f ms" % (float(Time.get_ticks_msec() - t0) / maxf(1, decisioni)))
	print("stato più lungo per i telefoni: %d caratteri (limite Firebase 20000)" % max_pubblico)
	if max_pubblico > 19000:
		print("ERRORE: stato troppo lungo per la regola comune di Firebase")
		errori += 1
	print("errori: ", errori)
	quit(1 if errori else 0)

func _riserva(m: Motore, i: int) -> Dictionary:
	var b: Dictionary = m.s.gioc[i].borsa
	return {"tipografo": {"F": b.F, "R": b.R, "O": b.O}}
