class_name IA
extends RefCounted
## L'IA di Revolution! (anche se il gioco non ha un solitario, i posti vuoti li gioca lei).
##
## Come ragiona, con i consigli di Philip duBarry (l'autore) e dei giocatori esperti:
## - Valore delle aree: per ogni area calcola in modo esatto la probabilità di controllarla a fine partita
##   (tutte le combinazioni dei cubi che mancano) e quindi quanto vale un cubo in più lì, per sé e per gli altri.
##   Un cubo dove si è già avanti di molto, o dove la partita è persa, vale poco; uno che rompe una parità tanto.
## - Spia e Speziale: valgono quanto il miglior colpo possibile in quel momento (più cubi ci sono, più valgono).
## - Gettoni: Forza e Ricatto valgono per le offerte del turno dopo; l'Oro conta poco perché con il Mecenatismo
##   si torna comunque a 5 gettoni. All'ultimo turno valgono quanto il punteggio finale (5, 3, 1).
## - Gli avversari: simula molte volte le loro offerte probabili (con le abitudini che ha visto: chi vince sempre
##   il Tipografo, chi fa il «motore» Generale-Locandiere...) e cerca l'offerta che rende di più in media,
##   battendo di poco le offerte «solite» (un Oro in più dell'usuale manda all'aria i motori degli altri).
## - Non solo i propri punti: conta anche quello che prendono gli altri, soprattutto chi è in testa
##   (ma senza accanirsi: una guerra fra due fa vincere il terzo).

const PESI_NORMALI := {"F": 4.2, "R": 2.6, "O": 1.0}
## quanto conta per l'IA quello che guadagnano gli avversari (0 = pensa solo ai suoi punti).
## Prove con tests/diagnosi.gd (150 partite a 4): cambiare questo peso o quello di chi è in testa non cambia lo scarto
## fra primo e ultimo (circa 120 punti), uguale a quello di giocatori che offrono a caso: lo scarto viene dal gioco
## (luoghi da 20-50 punti che vanno solo a chi ha più cubi), non dall'IA.
static var LAMBDA := 0.55
## quanto si bada a chi è in testa: peso = LAMBDA/(n-1) * clamp(1 + distacco / CAPO_SCALA, CAPO_MIN, CAPO_MAX)
static var CAPO_SCALA := 40.0
static var CAPO_MIN := 0.5
static var CAPO_MAX := 1.9
static var LIVELLI := {
	"facile": {"iter": 25, "camp": 6, "temp": 2.5, "furbi": 0},
	"normale": {"iter": 100, "camp": 12, "temp": 0.5, "furbi": 2},
	"esperto": {"iter": 200, "camp": 20, "temp": 0.5, "furbi": 4},
	"rapido": {"iter": 18, "camp": 4, "temp": 0.0, "furbi": 0},
}
const NOMI_LIVELLI := {"facile": "Facile", "normale": "Normale", "esperto": "Esperto"}

static var _memo := {}

## codifica di un'offerta in un solo numero confrontabile: Forza, poi Ricatto, poi Oro
static func codice(f: int, r: int, o: int) -> int:
	return f * 10000 + r * 100 + o

static func decodifica(c: int) -> Array:
	return [c / 10000, (c / 100) % 100, c % 100]

# ------------------------------------------------------------------ valore delle aree
## valore atteso di ogni giocatore in un'area: valore × probabilità di avere più cubi (senza pari) a fine partita,
## supponendo che le caselle libere si riempiano a caso.
static func ev_area(valore: int, conti: Array, libere: int) -> Array:
	var n := conti.size()
	var chiave := "%d|%s|%d" % [valore, ",".join(conti.map(func(x): return str(x))), libere]
	if _memo.has(chiave):
		return _memo[chiave]
	var ev: Array = []
	ev.resize(n)
	ev.fill(0.0)
	var comp := _composizioni(libere, n)
	for k in comp:
		var pr: float = k[1]
		var best := -1
		var bv := -1
		var pari := false
		for i in n:
			var c: int = conti[i] + k[0][i]
			if c > bv:
				bv = c
				best = i
				pari = false
			elif c == bv:
				pari = true
		if not pari and bv > 0:
			ev[best] += pr * valore
	if _memo.size() > 20000:
		_memo.clear()
	_memo[chiave] = ev
	return ev

static var _memo_comp := {}

## tutte le distribuzioni di r cubi fra n giocatori, con la loro probabilità (multinomiale uniforme)
static func _composizioni(r: int, n: int) -> Array:
	var ch := "%d|%d" % [r, n]
	if _memo_comp.has(ch):
		return _memo_comp[ch]
	var out: Array = []
	var fatt := [1.0]
	for i in range(1, r + 1):
		fatt.append(fatt[i - 1] * i)
	var base := pow(1.0 / n, r)
	var cur: Array = []
	cur.resize(n)
	cur.fill(0)
	_comp_rec(r, n, 0, cur, out, fatt, base)
	_memo_comp[ch] = out
	return out

static func _comp_rec(rest: int, n: int, i: int, cur: Array, out: Array, fatt: Array, base: float) -> void:
	if i == n - 1:
		cur[i] = rest
		var p: float = fatt[fatt.size() - 1]
		for x in cur:
			p /= fatt[x]
		out.append([cur.duplicate(), p * base])
		return
	for k in range(rest + 1):
		cur[i] = k
		_comp_rec(rest - k, n, i + 1, cur, out, fatt, base)

# ------------------------------------------------------------------ contesto del turno
## prepara tutto quello che serve per valutare gli esiti: effetti di ogni personaggio per ogni vincitore
static func contesto(m: Motore) -> Dictionary:
	var n := m.n_gioc()
	var conti := {}
	var lib := {}
	var ev := {}
	for a in Regole.AREE:
		conti[a.id] = m.conta(a.id)
		lib[a.id] = m.libere(a.id)
		ev[a.id] = ev_area(int(a.valore), conti[a.id], lib[a.id])
	# eff[w][c] = vettore dei guadagni (in punti attesi) di tutti se w vince il personaggio c (gettoni a parte)
	var eff: Array = []
	var scelte: Array = []
	for w in n:
		var riga: Array = []
		var sc := {}
		for p in Regole.PERSONAGGI:
			var v: Array = []
			v.resize(n)
			v.fill(0.0)
			v[w] += float(p.sup)
			if str(p.area) != "" and int(lib[p.area]) > 0 and int(m.s.gioc[w].cubi) > 0:
				var c2: Array = conti[p.area].duplicate()
				c2[w] += 1
				var e2 := ev_area(int(Regole.area(p.area).valore), c2, int(lib[p.area]) - 1)
				for i in n:
					v[i] += float(e2[i]) - float(ev[p.area][i])
			var sp := str(p.get("speciale", ""))
			if sp != "":
				var best := _miglior_colpo(m, w, sp, conti, lib, ev)
				sc[sp] = best
				if not best.is_empty():
					for i in n:
						v[i] += float(best.delta[i])
			riga.append(v)
		eff.append(riga)
		scelte.append(sc)
	# quanto pesano gli avversari per ognuno: di più chi è avanti
	var pesi: Array = []
	for me in n:
		var pw: Array = []
		for o in n:
			if o == me:
				pw.append(0.0)
			else:
				var d := float(int(m.s.gioc[o].punti) - int(m.s.gioc[me].punti))
				pw.append(LAMBDA / float(n - 1) * clampf(1.0 + d / CAPO_SCALA, CAPO_MIN, CAPO_MAX))
		pesi.append(pw)
	return {"n": n, "eff": eff, "scelte": scelte, "pesi": pesi, "vuote": m.vuote(), "lib": lib, "m": m}

## il colpo migliore con la Spia o lo Speziale per il giocatore w (secondo il suo interesse)
static func _miglior_colpo(m: Motore, w: int, tipo: String, conti: Dictionary, lib: Dictionary, ev: Dictionary) -> Dictionary:
	var n := m.n_gioc()
	var best := {}
	var bu := 0.05
	var pw: Array = []
	for o in n:
		pw.append(0.0 if o == w else LAMBDA / float(n - 1))
	if tipo == "spia":
		if int(m.s.gioc[w].cubi) <= 0:
			return {}
		for a in Regole.AREE:
			if m.bloccata(a.id):
				continue
			for o in n:
				if o == w or int(conti[a.id][o]) <= 0:
					continue
				var c2: Array = conti[a.id].duplicate()
				c2[o] -= 1
				c2[w] += 1
				var e2 := ev_area(int(a.valore), c2, int(lib[a.id]))
				var d: Array = []
				var u := 0.0
				for i in n:
					d.append(float(e2[i]) - float(ev[a.id][i]))
					u += d[i] if i == w else -pw[i] * d[i]
				if u > bu:
					bu = u
					best = {"a": a.id, "da": o, "delta": d, "u": u}
		return best
	# speziale: un cubo di x nell'area a scambiato con un cubo di y nell'area b
	for a in Regole.AREE:
		if m.bloccata(a.id):
			continue
		for b in Regole.AREE:
			if b.id <= a.id or m.bloccata(b.id):
				continue
			for x in n:
				if int(conti[a.id][x]) <= 0:
					continue
				for y in n:
					if y == x or int(conti[b.id][y]) <= 0:
						continue
					var ca: Array = conti[a.id].duplicate()
					var cb: Array = conti[b.id].duplicate()
					ca[x] -= 1
					ca[y] += 1
					cb[y] -= 1
					cb[x] += 1
					var ea := ev_area(int(a.valore), ca, int(lib[a.id]))
					var eb := ev_area(int(b.valore), cb, int(lib[b.id]))
					var d: Array = []
					var u := 0.0
					for i in n:
						d.append(float(ea[i]) - float(ev[a.id][i]) + float(eb[i]) - float(ev[b.id][i]))
						u += d[i] if i == w else -pw[i] * d[i]
					if u > bu:
						bu = u
						best = {"a": a.id, "x": x, "b": b.id, "y": y, "delta": d, "u": u}
	return best

## valore dei gettoni del turno dopo (con il Mecenatismo), o del punteggio finale all'ultimo turno
static func valore_gettoni(f: int, r: int, o: int, finale: bool, mult := 1.0) -> float:
	if finale:
		return f * 5.0 + r * 3.0 + o * 1.0
	var tot := f + r + o
	if tot < 5:
		o += 5 - tot
	return (f * PESI_NORMALI.F + r * PESI_NORMALI.R + o * PESI_NORMALI.O) * mult

# ------------------------------------------------------------------ valutazione di un esito
## vincitori: per ogni personaggio l'indice del vincitore o -1. Restituisce i guadagni di tutti.
static func guadagni(ctx: Dictionary, vincitori: Array, car_mult: Array) -> Array:
	var n: int = ctx.n
	var g: Array = []
	g.resize(n)
	g.fill(0.0)
	var tok: Array = []
	for i in n:
		tok.append([0, 0, 0])
	var piazzati := 0
	for c in vincitori.size():
		var w: int = vincitori[c]
		if w < 0:
			continue
		var e: Array = ctx.eff[w][c]
		for i in n:
			g[i] += e[i]
		var p: Dictionary = Regole.PERSONAGGI[c]
		if p.gett.has("F"):
			tok[w][0] += int(p.gett.F)
		if p.gett.has("R"):
			tok[w][1] += int(p.gett.R)
		if p.gett.has("O"):
			tok[w][2] += int(p.gett.O)
		if str(p.area) != "" and int(ctx.lib[p.area]) > 0:
			piazzati += 1
	var finale: bool = piazzati >= int(ctx.vuote)
	for i in n:
		g[i] += valore_gettoni(tok[i][0], tok[i][1], tok[i][2], finale, car_mult[i]) - valore_gettoni(0, 0, 0, finale, car_mult[i])
	return g

static func utilita(ctx: Dictionary, me: int, g: Array) -> float:
	var u: float = g[me]
	var pw: Array = ctx.pesi[me]
	for i in g.size():
		if i != me:
			u -= pw[i] * g[i]
	return u

# ------------------------------------------------------------------ come offrono gli altri (modello)
## quanto vale per il giocatore p vincere ogni personaggio (da solo, gettoni compresi in modo approssimato)
static func valori_di(ctx: Dictionary, p: int, car: Dictionary, abitudini: Dictionary) -> Array:
	var v: Array = []
	var n: int = ctx.n
	var finale_vicino: bool = int(ctx.vuote) <= 4
	for c in Regole.PERSONAGGI.size():
		var pers: Dictionary = Regole.PERSONAGGI[c]
		var e: Array = ctx.eff[p][c]
		var x: float = e[p]
		for i in n:
			if i != p:
				x -= ctx.pesi[p][i] * e[i]
		# i gettoni: Forza e Ricatto valgono, l'Oro poco (Mecenatismo)
		var gt := 0.0
		for t in pers.gett:
			var q := int(pers.gett[t])
			if finale_vicino:
				gt += q * float(Regole.VALORE_FINALE[t])
			else:
				gt += q * {"F": 3.2, "R": 1.6, "O": 0.45}[t]
		x += gt * float(car.get("gett", 1.0))
		if pers.id == "tipografo":
			x *= float(car.get("tip", 1.0))
		elif str(pers.area) != "":
			x *= lerpf(1.0, float(car.get("aree", 1.0)), 0.6)
		# le abitudini viste nei turni passati
		var ab: Dictionary = abitudini.get(pers.id, {})
		if not ab.is_empty():
			x *= 0.75 + 0.6 * float(ab.get("f", 0.3))
		v.append(maxf(0.05, x))
	return v

## un'offerta plausibile: la Forza sui personaggi migliori che l'accettano, il Ricatto sui migliori rimasti,
## l'Oro sparso sui personaggi «da Oro» e sugli altri importanti
static func alloca(vals: Array, borsa: Dictionary, rng: RandomNumberGenerator, rumore: float, rischio := 0.5) -> Array:
	var nc := Regole.PERSONAGGI.size()
	var v: Array = []
	var media := 0.0
	for x in vals:
		media += float(x)
	media /= float(nc)
	for c in nc:
		v.append(float(vals[c]) + rng.randfn(0.0, rumore * maxf(1.0, media)))
	var F: Array = []
	var R: Array = []
	var O: Array = []
	for c in nc:
		F.append(0)
		R.append(0)
		O.append(0)
	var scelti := {}
	var ordine: Array = range(nc)
	ordine.sort_custom(func(a, b): return v[a] > v[b])
	# Forza
	for k in int(borsa.get("F", 0)):
		var preso := -1
		for c in ordine:
			if "F" in Regole.PERSONAGGI[c].vieta or F[c] > 0:
				continue
			if not scelti.has(c) and scelti.size() >= Regole.MAX_PERSONAGGI:
				continue
			preso = c
			break
		if preso < 0:
			for c in ordine:
				if F[c] > 0:
					preso = c
					break
		if preso < 0:
			for c in ordine:
				if not "F" in Regole.PERSONAGGI[c].vieta and (scelti.has(c) or scelti.size() < Regole.MAX_PERSONAGGI):
					preso = c
					break
		F[preso] += 1
		scelti[preso] = true
	# Ricatto
	for k in int(borsa.get("R", 0)):
		var preso := -1
		for c in ordine:
			if "R" in Regole.PERSONAGGI[c].vieta or F[c] > 0 or R[c] > 0:
				continue
			if not scelti.has(c) and scelti.size() >= Regole.MAX_PERSONAGGI:
				continue
			if v[c] < 0.15 * float(v[ordine[0]]):
				continue
			preso = c
			break
		if preso < 0:
			for c in ordine:
				if R[c] > 0:
					preso = c
					break
		if preso < 0:
			for c in ordine:
				if not "R" in Regole.PERSONAGGI[c].vieta and (scelti.has(c) or scelti.size() < Regole.MAX_PERSONAGGI):
					preso = c
					break
		R[preso] += 1
		scelti[preso] = true
	# Oro: ogni moneta dove rende di più (rendimento decrescente; poco sui personaggi già coperti da Forza/Ricatto)
	var calo := lerpf(0.45, 0.75, rischio)
	for k in int(borsa.get("O", 0)):
		var preso := -1
		var bs := -1.0
		for c in nc:
			if not scelti.has(c) and scelti.size() >= Regole.MAX_PERSONAGGI:
				continue
			var sc: float = v[c] * pow(calo, O[c])
			if F[c] > 0 or R[c] > 0:
				sc *= 0.12
			if sc > bs:
				bs = sc
				preso = c
		O[preso] += 1
		scelti[preso] = true
	var r: Array = []
	for c in nc:
		r.append(codice(F[c], R[c], O[c]))
	return r

# ------------------------------------------------------------------ la decisione
## l'offerta dell'IA per il giocatore me: {id_personaggio: {F, R, O}}
static func offerta(m: Motore, me: int, rng: RandomNumberGenerator, livello := "normale", car: Dictionary = {}) -> Dictionary:
	return _in_dizionario(_offerta(contesto(m), m, me, rng, livello, car))

static func _offerta(ctx: Dictionary, m: Motore, me: int, rng: RandomNumberGenerator, livello: String, car: Dictionary) -> Array:
	var L: Dictionary = LIVELLI.get(livello, LIVELLI.normale)
	if car.is_empty():
		car = {"tip": 1.0, "aree": 1.0, "gett": 1.0, "rischio": 0.5, "bluff": 0.2}
	var n: int = ctx.n
	var nc := Regole.PERSONAGGI.size()
	var car_mult: Array = []
	for i in n:
		car_mult.append(float(car.get("gett", 1.0)) if i == me else 1.0)
	# campioni delle offerte avversarie
	var campioni: Array = []
	var valori_avv := {}
	for o in n:
		if o == me:
			continue
		var ab: Dictionary = m.s.stat.get(str(o), {})
		valori_avv[o] = valori_di(ctx, o, {}, ab)
	# alcune offerte avversarie sono «furbe»: calcolate come le calcolerebbe un'IA veloce (anche gli altri cercano gli affari)
	var furbe := {}
	for o in n:
		if o != me and int(L.furbi) > 0:
			furbe[o] = []
			for k in int(L.furbi):
				furbe[o].append(_offerta(ctx, m, o, rng, "rapido", {"tip": 1.0, "aree": 1.0, "gett": 1.0, "rischio": rng.randf(), "bluff": 0.0}))
	for k in int(L.camp):
		var cam: Array = []   # per personaggio: [codice migliore avversario, chi (-1 = pari o nessuno)]
		for c in nc:
			cam.append([0, -1])
		for o in n:
			if o == me:
				continue
			var off: Array
			if furbe.has(o) and k % 2 == 0:
				off = furbe[o][(k / 2) % furbe[o].size()]
			else:
				off = alloca(valori_avv[o], m.s.gioc[o].borsa, rng, 0.35 + 0.25 * rng.randf(), rng.randf())
			for c in nc:
				var x: int = off[c]
				if x <= 0:
					continue
				if x > cam[c][0]:
					cam[c] = [x, o]
				elif x == cam[c][0]:
					cam[c][1] = -1
		campioni.append(cam)
	var miei := valori_di(ctx, me, car, {})
	var borsa: Dictionary = m.s.gioc[me].borsa
	var valuta := func(off: Array) -> float:
		var tot := 0.0
		for cam in campioni:
			var vinc: Array = []
			for c in nc:
				var mio: int = off[c]
				var best: int = cam[c][0]
				if mio > best:
					vinc.append(me)
				elif mio == best:
					vinc.append(-1 if mio > 0 else cam[c][1])
				else:
					vinc.append(cam[c][1])
			tot += utilita(ctx, me, guadagni(ctx, vinc, car_mult))
		return tot / float(campioni.size())
	# punti di partenza: offerte «a buon senso» con rumore diverso
	var cand: Array = []
	for k in 6:
		var off := alloca(miei, borsa, rng, 0.05 + 0.15 * k, float(car.get("rischio", 0.5)))
		cand.append([valuta.call(off), off])
	cand.sort_custom(func(a, b): return a[0] > b[0])
	var best: Array = cand[0][1]
	var bv: float = cand[0][0]
	# ricerca locale: sposta un gettone (o tutti quelli di un tipo) da un personaggio a un altro
	for it in int(L.iter):
		var nuovo := _mossa(best, rng)
		if nuovo.is_empty():
			continue
		var v: float = valuta.call(nuovo)
		if v > bv + 0.0001:
			bv = v
			best = nuovo
			cand.append([v, nuovo])
	# a livello facile/normale un po' di imprevedibilità: si sceglie fra le migliori
	var t: float = float(L.temp) + float(car.get("bluff", 0.2)) * (0.5 if livello != "esperto" else 0.1)
	if t > 0.01 and cand.size() > 1:
		cand.sort_custom(func(a, b): return a[0] > b[0])
		var top: Array = cand.slice(0, mini(5, cand.size()))
		var pesi: Array = []
		var somma := 0.0
		for c in top:
			var p := exp((float(c[0]) - bv) / t)
			pesi.append(p)
			somma += p
		var x := rng.randf() * somma
		for i in top.size():
			x -= pesi[i]
			if x <= 0:
				best = top[i][1]
				break
	return best

static func _in_dizionario(off: Array) -> Dictionary:
	var d := {}
	for c in off.size():
		if int(off[c]) > 0:
			var x := decodifica(int(off[c]))
			d[Regole.PERSONAGGI[c].id] = {"F": x[0], "R": x[1], "O": x[2]}
	return d

static func _mossa(off: Array, rng: RandomNumberGenerator) -> Array:
	var nc := off.size()
	var da := rng.randi_range(0, nc - 1)
	var tries := 0
	while int(off[da]) == 0 and tries < 30:
		da = rng.randi_range(0, nc - 1)
		tries += 1
	if int(off[da]) == 0:
		return []
	var x := decodifica(int(off[da]))
	var tipi: Array = []
	for k in 3:
		if x[k] > 0:
			tipi.append(k)
	var t: int = tipi[rng.randi_range(0, tipi.size() - 1)]
	var tipo: String = Regole.TIPI[t]
	var a := rng.randi_range(0, nc - 1)
	if a == da or tipo in Regole.PERSONAGGI[a].vieta:
		return []
	var quanti := 1 if rng.randf() < 0.75 else int(x[t])
	var r := off.duplicate()
	x[t] -= quanti
	r[da] = codice(x[0], x[1], x[2])
	var y := decodifica(int(r[a]))
	y[t] += quanti
	r[a] = codice(y[0], y[1], y[2])
	var usati := 0
	for c in nc:
		if int(r[c]) > 0:
			usati += 1
	if usati > Regole.MAX_PERSONAGGI:
		return []
	return r

## la scelta della Spia o dello Speziale: {a, i} oppure {a, i, b, j}; {} = rinuncia
static func scelta(m: Motore, g: int) -> Dictionary:
	var tipo := str(m.s.scelta.get("tipo", ""))
	var conti := {}
	var lib := {}
	var ev := {}
	for a in Regole.AREE:
		conti[a.id] = m.conta(a.id)
		lib[a.id] = m.libere(a.id)
		ev[a.id] = ev_area(int(a.valore), conti[a.id], lib[a.id])
	var b := _miglior_colpo(m, g, tipo, conti, lib, ev)
	if b.is_empty():
		# nessun colpo utile: con la Spia si ruba comunque il cubo che fa meno danno a sé (mai a vuoto)
		return _qualunque(m, g, tipo)
	if tipo == "spia":
		return {"a": b.a, "i": _casella(m, b.a, int(b.da))}
	return {"a": b.a, "i": _casella(m, b.a, int(b.x)), "b": b.b, "j": _casella(m, b.b, int(b.y))}

static func _casella(m: Motore, a: String, chi: int) -> int:
	var v: Array = m.s.aree[a]
	for i in v.size():
		if int(v[i]) == chi:
			return i
	return -1

static func _qualunque(m: Motore, g: int, tipo: String) -> Dictionary:
	if tipo != "spia":
		return {}
	for a in Regole.AREE:
		if m.bloccata(a.id):
			continue
		var v: Array = m.s.aree[a.id]
		for i in v.size():
			if int(v[i]) >= 0 and int(v[i]) != g:
				return {"a": a.id, "i": i}
	return {}
