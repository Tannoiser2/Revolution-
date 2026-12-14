class_name Motore
extends RefCounted
## Le regole di Revolution! (gioco base, 3-4 giocatori), con le regole facoltative del regolamento:
## rimborso delle offerte perse e bonus per il controllo totale di un'area.
## Lo stato è un dizionario semplice: si salva su Firebase e si manda ai telefoni così com'è (JSON).
##
## Fasi di ogni turno:
##   "offerte"      tutti preparano in segreto le offerte dietro lo schermo (lo Spionaggio è la borsa visibile)
##   "risoluzione"  si scoprono le offerte e si risolvono i 12 personaggi in ordine (passo dopo passo)
##   "scelta"       chi ha vinto la Spia o lo Speziale sceglie i cubi
##   "fine"         partita finita
## Il Mecenatismo (si riporta a 5 gettoni con l'Oro) avviene fra un turno e l'altro.

var s: Dictionary = {}
var rng := RandomNumberGenerator.new()

## giocatori: [{nome, colore, tipo ("ia"/"tel"/"schermo"), car (carattere IA), liv (livello IA)}]
## opz: {rimborsi: bool, bonus: bool}
func nuova(giocatori: Array, opz: Dictionary = {}, seme: int = 0) -> void:
	if seme == 0:
		rng.randomize()
	else:
		rng.seed = seme
	var gs: Array = []
	for g in giocatori:
		var d: Dictionary = g.duplicate()
		d["borsa"] = Regole.INIZIALI.duplicate()
		d["prossimi"] = {"F": 0, "R": 0, "O": 0}
		d["punti"] = 0
		d["cubi"] = Regole.CUBI
		d["pronto"] = false
		gs.append(d)
	var aree := {}
	for a in Regole.AREE:
		var v: Array = []
		for c in a.caselle:
			v.append(-1)
		aree[a.id] = v
	s = {
		"gioc": gs, "aree": aree, "bloccate": [],
		"opz": {"rimborsi": bool(opz.get("rimborsi", false)), "bonus": bool(opz.get("bonus", false))},
		"turno": 1, "fase": "offerte",
		"offerte": {}, "k": 0, "esiti": [], "scelta": {}, "ultimo": {},
		"diario": [], "stat": {}, "finale": {}, "seme": seme,
	}
	_diario("Inizia la partita: %d giocatori. Ognuno parte con 1 Forza, 1 Ricatto e 3 Oro." % gs.size())
	_diario("Turno 1: preparate le offerte.")

func carica(d: Dictionary) -> void:
	s = d
	rng.randomize()

func n_gioc() -> int:
	return s.gioc.size()

func nome(i: int) -> String:
	return str(s.gioc[i].nome)

func _diario(t: String) -> void:
	s.diario.append({"x": t, "t": int(s.get("turno", 1))})
	if s.diario.size() > 400:
		s.diario = s.diario.slice(s.diario.size() - 400)

# ------------------------------------------------------------------ tabellone
func vuote() -> int:
	var n := 0
	for k in s.aree:
		for o in s.aree[k]:
			if int(o) < 0:
				n += 1
	return n

func libere(area: String) -> int:
	var n := 0
	for o in s.aree[area]:
		if int(o) < 0:
			n += 1
	return n

## cubi di ogni giocatore in un'area
func conta(area: String) -> Array:
	var c: Array = []
	c.resize(n_gioc())
	c.fill(0)
	for o in s.aree[area]:
		if int(o) >= 0:
			c[int(o)] += 1
	return c

## chi controlla l'area (più cubi, senza pari): -1 se nessuno
func controllo(area: String) -> int:
	var c := conta(area)
	var best := -1
	var bv := 0
	var pari := false
	for i in c.size():
		if c[i] > bv:
			bv = c[i]
			best = i
			pari = false
		elif c[i] == bv and bv > 0:
			pari = true
	return -1 if pari else best

func bloccata(area: String) -> bool:
	return area in s.bloccate

## con la regola del bonus: un'area tutta di un colore non si tocca più
func _aggiorna_blocchi() -> void:
	if not s.opz.bonus:
		return
	for a in Regole.AREE:
		if a.id in s.bloccate:
			continue
		var v: Array = s.aree[a.id]
		var primo := int(v[0])
		if primo < 0:
			continue
		var tutti := true
		for o in v:
			if int(o) != primo:
				tutti = false
		if tutti:
			s.bloccate.append(a.id)
			_diario("%s ha riempito da solo l'area %s: i suoi cubi lì non si toccano più (+10 a fine partita)." % [nome(primo), a.nome])

func _metti_cubo(g: int, area: String) -> bool:
	if s.gioc[g].cubi <= 0:
		return false
	var v: Array = s.aree[area]
	for i in v.size():
		if int(v[i]) < 0:
			v[i] = g
			s.gioc[g].cubi -= 1
			return true
	return false

# ------------------------------------------------------------------ offerte
## offerta: {id_personaggio: {F, R, O}}. Restituisce "" se va bene, altrimenti il motivo.
func errore_offerta(g: int, off: Dictionary) -> String:
	var borsa: Dictionary = s.gioc[g].borsa
	var usati := {"F": 0, "R": 0, "O": 0}
	var quanti := 0
	for id in off:
		var p := Regole.personaggio(str(id))
		if p.is_empty():
			return "Personaggio sconosciuto."
		var o: Dictionary = off[id]
		if Regole.vuota(o):
			continue
		quanti += 1
		for t in Regole.TIPI:
			var n := int(o.get(t, 0))
			if n < 0:
				return "Offerta non valida."
			if n > 0 and t in p.vieta:
				return "Al %s non si può offrire %s." % [p.nome, Regole.NOME_TIPO[t]]
			usati[t] += n
	if quanti > Regole.MAX_PERSONAGGI:
		return "Si può fare un'offerta al massimo a 6 personaggi."
	for t in Regole.TIPI:
		if usati[t] > int(borsa.get(t, 0)):
			return "Non hai tutti quei gettoni."
		if usati[t] < int(borsa.get(t, 0)):
			return "Devi usare tutti i gettoni: ti resta ancora %s." % Regole.testo_offerta({t: int(borsa[t]) - usati[t]})
	return ""

## solo le voci non vuote, con le chiavi complete
static func pulisci(off: Dictionary) -> Dictionary:
	var r := {}
	for id in off:
		var o: Dictionary = off[id]
		if Regole.vuota(o):
			continue
		r[str(id)] = {"F": int(o.get("F", 0)), "R": int(o.get("R", 0)), "O": int(o.get("O", 0))}
	return r

func offri(g: int, off: Dictionary) -> String:
	if s.fase != "offerte":
		return "Non è il momento delle offerte."
	off = pulisci(off)
	var e := errore_offerta(g, off)
	if e != "":
		return e
	s.offerte[str(g)] = off
	s.gioc[g].pronto = true
	if mancano().is_empty():
		_rivela()
	return ""

## ripensamento: si torna dietro lo schermo (finché non sono pronti tutti)
func ritira(g: int) -> void:
	if s.fase == "offerte":
		s.offerte.erase(str(g))
		s.gioc[g].pronto = false

func mancano() -> Array:
	var r: Array = []
	if s.fase == "offerte":
		for i in n_gioc():
			if not s.gioc[i].pronto:
				r.append(i)
	elif s.fase == "scelta":
		r.append(int(s.scelta.g))
	return r

func _rivela() -> void:
	s.fase = "risoluzione"
	s.k = 0
	s.esiti = []
	s.ultimo = {}
	_diario("Giù gli schermi! Si scoprono le offerte del turno %d." % s.turno)
	_impara()

## l'IA si ricorda come gioca ognuno: quante volte punta su ogni personaggio e con che forza
func _impara() -> void:
	for gi in n_gioc():
		var k := str(gi)
		if not s.stat.has(k):
			s.stat[k] = {}
		var st: Dictionary = s.stat[k]
		var off: Dictionary = s.offerte.get(k, {})
		for p in Regole.PERSONAGGI:
			var o: Dictionary = off.get(p.id, {})
			var f := 1.0 if not Regole.vuota(o) else 0.0
			var forza := 0.0
			if f > 0:
				forza = forza_offerta(o)
			var vecchio: Dictionary = st.get(p.id, {"f": 0.3, "v": 0.0})
			st[p.id] = {"f": snappedf(lerpf(float(vecchio.f), f, 0.35), 0.001),
				"v": snappedf(lerpf(float(vecchio.v), forza, 0.35) if f > 0 else float(vecchio.v), 0.001)}

## una misura numerica della forza di un'offerta (per le statistiche dell'IA)
static func forza_offerta(o: Dictionary) -> float:
	return int(o.get("F", 0)) * 100.0 + int(o.get("R", 0)) * 10.0 + int(o.get("O", 0))

func offerta_di(g: int, id: String) -> Dictionary:
	return s.offerte.get(str(g), {}).get(id, {})

## risolve il prossimo personaggio. Restituisce l'esito (per l'animazione), {} se non c'è più niente da fare.
func passo() -> Dictionary:
	if s.fase != "risoluzione":
		return {}
	if int(s.k) >= Regole.PERSONAGGI.size():
		_fine_turno()
		return {}
	var p: Dictionary = Regole.PERSONAGGI[int(s.k)]
	var migliore := -1
	var mo := {}
	var pari := false
	var chi: Array = []
	for g in n_gioc():
		var o := offerta_di(g, p.id)
		if Regole.vuota(o):
			continue
		chi.append(g)
		if migliore < 0:
			migliore = g
			mo = o
			continue
		var c := Regole.confronta(o, mo)
		if c > 0:
			migliore = g
			mo = o
			pari = false
		elif c == 0:
			pari = true
	var e := {"id": p.id, "k": int(s.k), "vince": -1, "chi": chi, "pari": false, "cubo": "", "sup": 0}
	if chi.is_empty():
		_diario("%s: nessuna offerta." % p.nome)
	elif pari:
		e.pari = true
		_diario("%s: offerte pari (%s), non vince nessuno." % [p.nome, Regole.testo_offerta(mo)])
	else:
		e.vince = migliore
		_assegna(migliore, p, e, mo)
	# rimborsi (regola facoltativa): chi non vince si riprende i gettoni
	if s.opz.rimborsi:
		for g in chi:
			if g != e.vince:
				var o := offerta_di(g, p.id)
				for t in Regole.TIPI:
					s.gioc[g].prossimi[t] += int(o.get(t, 0))
	s.esiti.append(e)
	s.ultimo = e
	s.k = int(s.k) + 1
	if s.fase == "risoluzione" and int(s.k) >= Regole.PERSONAGGI.size():
		pass
	return e

func _assegna(g: int, p: Dictionary, e: Dictionary, mo: Dictionary) -> void:
	var gg: Dictionary = s.gioc[g]
	var pezzi: Array = []
	if int(p.sup) > 0:
		gg.punti += int(p.sup)
		e.sup = int(p.sup)
		pezzi.append("+%d Supporto" % int(p.sup))
	for t in p.gett:
		gg.prossimi[t] += int(p.gett[t])
		pezzi.append("+%d %s" % [int(p.gett[t]), Regole.NOME_TIPO[t]])
	if str(p.area) != "":
		var a := Regole.area(p.area)
		if libere(p.area) <= 0:
			pezzi.append("%s è piena: nessun cubo" % a.nome)
		elif gg.cubi <= 0:
			pezzi.append("niente cubi rimasti")
		elif _metti_cubo(g, p.area):
			e.cubo = p.area
			pezzi.append("un cubo in %s" % a.nome)
			_aggiorna_blocchi()
	var sp := str(p.get("speciale", ""))
	if sp != "":
		if bersagli(g, sp):
			s.fase = "scelta"
			s.scelta = {"g": g, "tipo": sp}
			pezzi.append("ora sceglie i cubi")
		else:
			pezzi.append("ma non ha nulla da fare")
	_diario("%s: lo vince %s con %s (%s)." % [p.nome, nome(g), Regole.testo_offerta(mo), ", ".join(pezzi)])

## c'è qualcosa da fare con la Spia (un cubo altrui da sostituire) o lo Speziale (due cubi da scambiare)?
func bersagli(g: int, tipo: String) -> bool:
	if tipo == "spia":
		if s.gioc[g].cubi <= 0:
			return false
		for a in s.aree:
			if bloccata(a):
				continue
			for o in s.aree[a]:
				if int(o) >= 0 and int(o) != g:
					return true
		return false
	# speziale: servono due cubi di colori diversi in due aree diverse
	var colori := {}
	for a in s.aree:
		if bloccata(a):
			continue
		for o in s.aree[a]:
			if int(o) >= 0:
				if not colori.has(int(o)):
					colori[int(o)] = {}
				colori[int(o)][a] = true
	var cs := colori.keys()
	for i in cs.size():
		for j in range(i + 1, cs.size()):
			for a in colori[cs[i]]:
				for b in colori[cs[j]]:
					if a != b:
						return true
	return false

## Spia: {a: area, i: casella}. Speziale: {a: area, i: casella, b: area, j: casella}. {} = rinuncia.
func scegli(g: int, d: Dictionary) -> String:
	if s.fase != "scelta" or int(s.scelta.g) != g:
		return "Non tocca a te scegliere."
	var tipo := str(s.scelta.tipo)
	if d.is_empty():
		_diario("%s rinuncia a usare %s." % [nome(g), "la Spia" if tipo == "spia" else "lo Speziale"])
		_chiudi_scelta()
		return ""
	var a := str(d.get("a", ""))
	var i := int(d.get("i", -1))
	if not s.aree.has(a) or i < 0 or i >= s.aree[a].size():
		return "Scegli un cubo sul tabellone."
	if bloccata(a):
		return "Quell'area è protetta: chi la riempie da solo non può perderla."
	if tipo == "spia":
		var o := int(s.aree[a][i])
		if o < 0:
			return "Lì non c'è nessun cubo."
		if o == g:
			return "Con la Spia si sostituisce il cubo di un altro giocatore."
		s.aree[a][i] = g
		s.gioc[g].cubi -= 1
		s.gioc[o].cubi += 1
		s.ultimo = {"spia": true, "a": a, "i": i, "da": o, "g": g}
		_diario("La Spia di %s sostituisce un cubo di %s in %s." % [nome(g), nome(o), Regole.area(a).nome])
	else:
		var b := str(d.get("b", ""))
		var j := int(d.get("j", -1))
		if not s.aree.has(b) or j < 0 or j >= s.aree[b].size():
			return "Scegli il secondo cubo."
		if bloccata(b):
			return "Quell'area è protetta: chi la riempie da solo non può perderla."
		var o1 := int(s.aree[a][i])
		var o2 := int(s.aree[b][j])
		if o1 < 0 or o2 < 0:
			return "Lo Speziale scambia due cubi: tutte e due le caselle devono essere occupate."
		if a == b and i == j:
			return "Scegli due cubi diversi."
		s.aree[a][i] = o2
		s.aree[b][j] = o1
		s.ultimo = {"speziale": true, "a": a, "i": i, "b": b, "j": j, "g": g}
		if o1 == o2:
			_diario("Lo Speziale di %s scambia due cubi dello stesso colore: non cambia nulla." % nome(g))
		else:
			_diario("Lo Speziale di %s scambia un cubo di %s in %s con uno di %s in %s." % [nome(g), nome(o1), Regole.area(a).nome, nome(o2), Regole.area(b).nome])
	_aggiorna_blocchi()
	_chiudi_scelta()
	return ""

func _chiudi_scelta() -> void:
	s.scelta = {}
	s.fase = "risoluzione"

func _fine_turno() -> void:
	s.offerte = s.offerte  # restano visibili fino al turno dopo
	if vuote() == 0:
		_finale()
		return
	# Mecenatismo: chi ha meno di 5 gettoni prende Oro fino ad averne 5
	for i in n_gioc():
		var g: Dictionary = s.gioc[i]
		var tot := Regole.totale(g.prossimi)
		if tot < 5:
			g.prossimi.O += 5 - tot
			_diario("Mecenatismo: %s riceve %d Oro." % [g.nome, 5 - tot])
		g.borsa = g.prossimi.duplicate()
		g.prossimi = {"F": 0, "R": 0, "O": 0}
		g.pronto = false
	s.turno += 1
	s.fase = "offerte"
	s.k = 0
	s.vecchie = s.offerte
	s.offerte = {}
	_diario("Turno %d: restano %d caselle d'influenza libere. Preparate le offerte." % [s.turno, vuote()])

## fine partita: gettoni dell'ultimo turno (Forza 5, Ricatto 3, Oro 1) e controllo delle aree
func _finale() -> void:
	var f := {"gettoni": [], "aree": {}, "bonus": {}}
	_diario("Tutte le caselle d'influenza sono piene: la rivoluzione è compiuta! Si contano i punti.")
	for i in n_gioc():
		var g: Dictionary = s.gioc[i]
		var v := 0
		for t in Regole.TIPI:
			v += int(g.prossimi[t]) * int(Regole.VALORE_FINALE[t])
		f.gettoni.append(v)
		g.punti += v
		if v > 0:
			_diario("%s: %s in mano, +%d Supporto." % [g.nome, Regole.testo_offerta(g.prossimi), v])
	for a in Regole.AREE:
		var c := controllo(a.id)
		f.aree[a.id] = c
		if c >= 0:
			s.gioc[c].punti += int(a.valore)
			_diario("%s: la controlla %s, +%d Supporto." % [a.nome, nome(c), int(a.valore)])
			if s.opz.bonus and a.id in s.bloccate:
				s.gioc[c].punti += 10
				f.bonus[a.id] = c
				_diario("%s: area tutta di %s, +10 di bonus." % [a.nome, nome(c)])
		else:
			_diario("%s: parità, nessuno prende i %d punti." % [a.nome, int(a.valore)])
	s.finale = f
	s.fase = "fine"
	var v := vincitori()
	var nomi: Array = []
	for i in v:
		nomi.append(nome(i))
	_diario("%s %s con %d punti di Supporto!" % [" e ".join(nomi), "vince" if v.size() == 1 else "vincono", int(s.gioc[v[0]].punti)])

func vincitori() -> Array:
	var best := -1
	for g in s.gioc:
		best = maxi(best, int(g.punti))
	var r: Array = []
	for i in n_gioc():
		if int(s.gioc[i].punti) == best:
			r.append(i)
	return r

## classifica: indici dei giocatori dal primo all'ultimo
func classifica() -> Array:
	var r: Array = range(n_gioc())
	r.sort_custom(func(a, b): return int(s.gioc[a].punti) > int(s.gioc[b].punti))
	return r

## lo stato per i telefoni: durante le offerte quelle degli altri restano segrete
func pubblico() -> Dictionary:
	var d := s.duplicate(true)
	d.erase("stat")
	if d.fase == "offerte":
		d.offerte = {}
	if d.diario.size() > 60:
		d.diario = d.diario.slice(d.diario.size() - 60)
	return d
