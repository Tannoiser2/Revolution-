extends SceneTree
## Diagnosi dello squilibrio: per ogni giocatore personaggi vinti, pari, offerte perse, gettoni per turno.
func _init() -> void:
	var rng := RandomNumberGenerator.new()
	var liv := "normale"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("liv="): liv = a.substr(4)
		elif a.begins_with("ia="):
			for kv in a.substr(3).split(","):
				var x := kv.split(":")
				match x[0]:
					"LAMBDA": IA.LAMBDA = float(x[1])
					"CAPO_SCALA": IA.CAPO_SCALA = float(x[1])
					"CAPO_MIN": IA.CAPO_MIN = float(x[1])
					"CAPO_MAX": IA.CAPO_MAX = float(x[1])

	var spread_tot := 0.0
	var pari_tot := 0
	var tipi_pari := {}
	var minimi: Array = []
	var N := 12
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="): N = int(a.substr(2))
	for p in N:
		rng.seed = 300 + p
		var gs: Array = []
		for i in 4:
			gs.append({"nome": "G%d" % i, "colore": i, "tipo": "ia", "car": i, "liv": liv})
		var m := Motore.new()
		m.nuova(gs, {"rimborsi": "rimborsi" in OS.get_cmdline_user_args(), "bonus": "bonus" in OS.get_cmdline_user_args()}, 700 + p)
		var vinti := [0, 0, 0, 0]
		var per_pers := {}
		var pari := [0, 0, 0, 0]
		var persi := [0, 0, 0, 0]
		var forza := [0, 0, 0, 0]
		var oro_solo := [0, 0, 0, 0]
		while m.s.fase != "fine":
			match m.s.fase:
				"offerte":
					for i in 4:
						var b: Dictionary = m.s.gioc[i].borsa
						forza[i] += int(b.F) + int(b.R)
						if int(b.F) + int(b.R) == 0: oro_solo[i] += 1
					for i in m.mancano():
						if liv == "caso":
							var v: Array = []
							for k in 12: v.append(rng.randf())
							m.offri(i, IA._in_dizionario(IA.alloca(v, m.s.gioc[i].borsa, rng, 0.0, rng.randf())))
						else:
							m.offri(i, IA.offerta(m, i, rng, liv, Regole.CARATTERI[i]))
				"risoluzione":
					var e := m.passo()
					if not e.is_empty():
						for g in e.chi:
							if int(e.vince) == g:
								vinti[g] += 1
								if not per_pers.has(e.id): per_pers[e.id] = [0, 0, 0, 0]
								per_pers[e.id][g] += 1
							elif bool(e.pari):
								pari[g] += 1
								var k := "%s %s" % [e.id, Regole.testo_offerta(m.offerta_di(g, e.id))]
								tipi_pari[k] = tipi_pari.get(k, 0) + 1
							else: persi[g] += 1
				"scelta":
					var g := int(m.s.scelta.g)
					m.scegli(g, IA.scelta(m, g) if liv != "caso" else IA._qualunque(m, g, str(m.s.scelta.tipo)))
		var pt: Array = []
		for i in 4: pt.append(int(m.s.gioc[i].punti))
		var mx: int = pt.max()
		var mn: int = pt.min()
		spread_tot += mx - mn
		for x in pari: pari_tot += x
		minimi.append(mn)
		if "pers" in OS.get_cmdline_user_args():
			print("   punti %s  tipografo %s sacerdote %s aristocratico %s mercenario %s generale %s" % [pt, per_pers.get("tipografo", []), per_pers.get("sacerdote", []), per_pers.get("aristocratico", []), per_pers.get("mercenario", []), per_pers.get("generale", [])])
		if not "zitto" in OS.get_cmdline_user_args(): print("p%d t%d punti %s | vinti %s pari %s persi %s | F+R medi %s | turni solo oro %s" % [p, m.s.turno, pt, vinti, pari, persi, forza.map(func(x): return snappedf(float(x) / m.s.turno, 0.1)), oro_solo])
	if "pari" in OS.get_cmdline_user_args():
		var ks := tipi_pari.keys()
		ks.sort_custom(func(a, b): return tipi_pari[a] > tipi_pari[b])
		for k in ks.slice(0, 20): print("   pari: ", k, " x", tipi_pari[k])
	var media_min := 0.0
	var sotto60 := 0
	for x in minimi:
		media_min += x
		if x < 60: sotto60 += 1
	print("%s scarto medio %.0f  ultimo medio %.0f  ultimi sotto 60: %d/%d  pari/giocatore %.1f" % [OS.get_cmdline_user_args(), spread_tot / N, media_min / N, sotto60, N, pari_tot / (4.0 * N)])
	quit()
