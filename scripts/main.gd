extends Control
## Il tavolo di Revolution! (TV, iPad o computer): a sinistra il tabellone della città con i cubi d'influenza
## e il percorso del Supporto, a destra i giocatori, il tabellone delle offerte con i 12 personaggi e i comandi.
## I giocatori entrano con il telefono (QR code), giocano su questo schermo o sono IA.

const LEGNO := Color("1d140f")
const LEGNO_2 := Color("3a2618")
const CREMA := Color("f2e4c2")
const CARTA := Color("e8d3a4")
const INCHIOSTRO := Color("24170f")
const ORO := Color("d6a43a")
const ORO_SCURO := Color("8f6a1e")
const ROSSO := Color("a8231b")
const VERDE := Color("3f7a3a")
const BLU := Color("2f4a6b")
const GRIGIO := Color("7d6c5a")

## posizione dei cartigli con il valore delle aree (per l'anello di chi la controlla), rispetto al tabellone
const CARTIGLI := {
	"piantagione": Vector2(0.105, 0.262), "taverna": Vector2(0.441, 0.256), "cattedrale": Vector2(0.745, 0.323),
	"municipio": Vector2(0.105, 0.507), "fortezza": Vector2(0.661, 0.552), "mercato": Vector2(0.106, 0.816),
	"porto": Vector2(0.441, 0.881),
}

var rete: Rete
var m := Motore.new()
var rng := RandomNumberGenerator.new()
var schermata := "menu"          # menu | gioco
var sovrapposto := ""            # "" | regole | diario | zoom | finale
var pagina_regole := 0
var zone: Array = []
var f_titolo: Font
var f_testo: Font
var f_grassetto: Font
var f_corsivo: Font
var tex_tab: Texture2D
var tex_cop: Texture2D
var tex_tok := {}
var tex_bomba: Array = []
var tex_cento: Array = []
var tex_pers := {}

# sala d'attesa
var posti: Dictionary = {}        # posto del telefono -> {uid, nome}
var locali: Array = []            # nomi dei giocatori su questo schermo
var ia_menu: Array = [{"liv": "normale"}, {"liv": "esperto"}]
var rimborsi := false
var bonus := false
var velocita := 1                 # 0 lenta, 1 normale, 2 veloce
var qr_mod := ""
var codice := ""
var salvata = null
var errore := ""
var campo_nome: LineEdit
var campo_nome_i := -1

# partita
var mappa_posti: Dictionary = {}  # indice giocatore -> posto del telefono (-1 = nessuno)
var attese: Dictionary = {}       # decisioni IA in programma
var prossimo_passo := 0.0
var bozza := {}                   # offerta in preparazione del giocatore su questo schermo: id -> {F,R,O}
var tipo_sel := "F"
var attivo := -1                  # giocatore su questo schermo che ha alzato la tendina
var sel_cubo := {}                # Speziale: primo cubo scelto {a, i}
var punti_vis: Array = []
var lampi: Array = []             # effetti: {pos, t0, col, testo}
var err_tel: Dictionary = {}
var sug_tel: Dictionary = {}
var zoom_id := ""
var attesa_tel := {}              # da quando si aspetta un telefono
var messaggio := ""
var messaggio_t := 0.0

# tutorial
var tutorial := false
var tut_passo := 0
var tut_letti := {}

func _ready() -> void:
	rng.randomize()
	f_titolo = load("res://assets/font/IMFellEnglishSC.ttf")
	f_testo = _variante("res://assets/font/LibreCaslonText.ttf", 400)
	f_grassetto = _variante("res://assets/font/LibreCaslonText.ttf", 700)
	f_corsivo = _variante("res://assets/font/LibreCaslonText-Italic.ttf", 400)
	tex_tab = load("res://assets/img/tabellone.webp")
	tex_cop = load("res://assets/img/copertina.webp")
	for t in ["F", "R", "O"]:
		tex_tok[t] = load("res://assets/img/%s.png" % {"F": "forza", "R": "ricatto", "O": "oro"}[t])
	for c in Regole.COLORI:
		tex_bomba.append(load("res://assets/img/bomba_%s.png" % c.id))
		tex_cento.append(load("res://assets/img/cento_%s.png" % c.id))
	for p in Regole.PERSONAGGI:
		tex_pers[p.id] = load("res://assets/img/personaggi/%s.webp" % p.id)
	rete = Rete.new()
	add_child(rete)
	rete.evento.connect(_evento)
	campo_nome = LineEdit.new()
	campo_nome.max_length = 14
	campo_nome.add_theme_font_override("font", f_testo)
	campo_nome.add_theme_font_size_override("font_size", 28)
	campo_nome.visible = false
	campo_nome.text_submitted.connect(func(_t): _nome_fatto())
	campo_nome.focus_exited.connect(_nome_fatto)
	add_child(campo_nome)
	var p := rete.parametri()
	if p.has("prova"):
		# partita di prova da riga di comando: prova=N giocatori IA (più uno su questo schermo con "io")
		var n := clampi(int(p.prova), 2, 4)
		ia_menu = []
		if p.has("io"):
			locali = ["Stefano"]
			n = mini(n, 3)
		if p.has("due"):
			locali = ["Stefano", "Giulia"]
			n = mini(n, 2)
		for i in n:
			ia_menu.append({"liv": ["normale", "esperto", "facile"][i % 3]})
		if p.has("veloce"):
			velocita = 2
		_inizia()
		if p.has("turni"):
			_avanza_prova(int(p.turni))
	elif p.has("tutorial"):
		_inizia_tutorial()
	rete.avvia(rete.carica("revolution_stanza"))
	rete.cerca_partita()

func _variante(p: String, peso: int) -> Font:
	var v := FontVariation.new()
	v.base_font = load(p)
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): peso}
	return v

func _ora() -> float:
	return Time.get_ticks_msec() / 1000.0

## per le schermate di prova: fa giocare l'IA anche al posto dei giocatori umani per n turni
func _avanza_prova(turni: int) -> void:
	var giri := 0
	var solo_offerte := rete.parametri().has("offerte")
	while m.s.fase != "fine" and int(m.s.turno) <= turni and giri < 3000:
		giri += 1
		if solo_offerte and int(m.s.turno) == turni and m.s.fase == "offerte":
			# si ferma all'inizio delle offerte: l'IA ha già deciso, il giocatore qui no
			for i in m.mancano():
				if m.s.gioc[i].tipo == "ia":
					m.offri(i, IA.offerta(m, i, rng, "facile", _car(i)))
			bozza = IA.offerta(m, _locale_di_turno(), rng, "facile") if rete.parametri().has("bozza") else {}
			break
		match m.s.fase:
			"offerte":
				for i in m.mancano():
					m.offri(i, IA.offerta(m, i, rng, "facile", _car(i)))
			"risoluzione":
				if int(m.s.turno) == turni and int(m.s.k) >= 7:
					break
				m.passo()
			"scelta":
				var g := int(m.s.scelta.g)
				m.scegli(g, IA.scelta(m, g))
	punti_vis = []
	for g in m.s.gioc:
		punti_vis.append(float(g.punti))
	_dopo_azione()

# ------------------------------------------------------------------ rete e telefoni
func _evento(e: Dictionary) -> void:
	match str(e.get("e", "")):
		"stanza":
			codice = str(e.codice)
			rete.salva("revolution_stanza", codice)
			qr_mod = rete.qr(str(e.url))
		"errore":
			errore = "Online non disponibile: " + str(e.get("msg", ""))
		"salvata":
			var testo := str(e.get("stato", ""))
			var j = JSON.parse_string(testo) if testo != "" else null
			if j is Dictionary and j.has("motore") and str(j.motore.get("fase", "fine")) != "fine":
				salvata = j
		"posto":
			var i := int(e.i)
			var nuovo := not posti.has(i)
			posti[i] = {"uid": e.uid, "nome": str(e.nome).strip_edges().left(14)}
			if nuovo:
				rete.suono("entra")
			if schermata == "gioco":
				_posto_in_partita(i)
		"via":
			var i := int(e.i)
			posti.erase(i)
			if schermata == "gioco":
				for g in m.n_gioc():
					if int(mappa_posti.get(g, -1)) == i:
						mappa_posti[g] = -1
						m.s.gioc[g].tipo = "ia"
						if not m.s.gioc[g].has("liv"):
							m.s.gioc[g].liv = "normale"
						m._diario("%s ha lasciato il tavolo: gioca l'IA al suo posto." % m.nome(g))
		"azione":
			_azione_telefono(int(e.s), str(e.k), str(e.v))
	_pubblica()
	queue_redraw()

## un telefono entrato a partita iniziata prende il posto di un giocatore IA (o ritrova il suo)
func _posto_in_partita(i: int) -> void:
	for g in m.n_gioc():
		if int(mappa_posti.get(g, -1)) == i:
			m.s.gioc[g].nome = posti[i].nome
			return
	for g in m.n_gioc():
		if m.s.gioc[g].tipo == "ia" and int(mappa_posti.get(g, -1)) < 0:
			mappa_posti[g] = i
			m.s.gioc[g].tipo = "tel"
			var vecchio := m.nome(g)
			m.s.gioc[g].nome = posti[i].nome
			m._diario("%s prende il posto di %s." % [posti[i].nome, vecchio])
			return

func _gioc_del_posto(p: int) -> int:
	for g in m.n_gioc():
		if int(mappa_posti.get(g, -1)) == p:
			return g
	return -1

func _azione_telefono(p: int, k: String, v: String) -> void:
	if schermata != "gioco":
		return
	var g := _gioc_del_posto(p)
	if g < 0:
		return
	var d = JSON.parse_string(v) if v != "" else {}
	if not d is Dictionary:
		d = {}
	var e := ""
	match k:
		"off":
			e = m.offri(g, d.get("o", {}))
			if e == "":
				rete.suono("pronto")
		"rit":
			m.ritira(g)
		"sce":
			e = m.scegli(g, d)
			if e == "":
				prossimo_passo = _ora() + _durata() * 1.2
		"ia":
			_decide_ia(g)
			return
		"sug":
			if m.s.fase == "offerte":
				var off := IA.offerta(m, g, rng, "normale")
				sug_tel = {"p": g, "o": off, "n": Time.get_ticks_msec()}
			elif m.s.fase == "scelta" and int(m.s.scelta.g) == g:
				sug_tel = {"p": g, "c": IA.scelta(m, g), "n": Time.get_ticks_msec()}
	if e != "":
		err_tel = {"p": g, "msg": e, "n": Time.get_ticks_msec()}
	_dopo_azione()

func _pubblica() -> void:
	if schermata != "gioco":
		var pp: Array = []
		for i in posti:
			pp.append(posti[i].nome)
		rete.stato({"fase": "attesa", "codice": codice, "posti": pp})
		rete.fase("attesa")
		return
	var d := m.pubblico()
	for i in d.gioc.size():
		d.gioc[i]["s"] = int(mappa_posti.get(i, -1))
	d["err"] = err_tel
	d["sug"] = sug_tel
	d["codice"] = codice
	rete.stato(d)
	rete.fase(str(m.s.fase))

func _salva() -> void:
	if tutorial:
		return
	if schermata == "gioco" and m.s.fase != "fine":
		rete.salva_partita({"motore": m.s, "posti": mappa_posti})
	else:
		rete.salva_partita({})

# ------------------------------------------------------------------ inizio partita
func _giocatori_menu() -> Array:
	var r: Array = []
	for i in posti:
		r.append({"nome": posti[i].nome, "tipo": "tel", "posto": i})
	for n in locali:
		r.append({"nome": n, "tipo": "schermo", "posto": -1})
	for k in ia_menu.size():
		r.append({"nome": "", "tipo": "ia", "posto": -1, "liv": ia_menu[k].liv, "k": k})
	return r

func _inizia() -> void:
	var gs := _giocatori_menu()
	if gs.size() < 3:
		errore = "Servono almeno 3 giocatori: aggiungi l'IA o un giocatore su questo schermo."
		queue_redraw()
		return
	if gs.size() > 4:
		errore = "Il gioco base è per 3 o 4 giocatori: togline qualcuno."
		queue_redraw()
		return
	var caratteri: Array = range(Regole.CARATTERI.size())
	caratteri.shuffle()
	var lista: Array = []
	mappa_posti = {}
	for i in gs.size():
		var g: Dictionary = gs[i]
		var d := {"nome": g.nome, "colore": i, "tipo": g.tipo}
		if g.tipo == "ia":
			var c: int = caratteri.pop_front()
			d.car = c
			d.liv = g.liv
			d.nome = Regole.CARATTERI[c].nome
		lista.append(d)
		mappa_posti[i] = int(g.posto)
	m = Motore.new()
	m.nuova(lista, {"rimborsi": rimborsi, "bonus": bonus})
	_entra_in_gioco()

func _entra_in_gioco() -> void:
	schermata = "gioco"
	sovrapposto = ""
	attese = {}
	attivo = -1
	bozza = {}
	sel_cubo = {}
	lampi = []
	errore = ""
	punti_vis = []
	for g in m.s.gioc:
		punti_vis.append(float(g.punti))
	if m.s.fase == "risoluzione":
		prossimo_passo = _ora() + 1.5
	_dopo_azione()

func _riprendi() -> void:
	if salvata == null:
		return
	m = Motore.new()
	m.carica(salvata.motore)
	mappa_posti = {}
	for k in salvata.posti:
		mappa_posti[int(k)] = int(salvata.posti[k])
	for g in m.n_gioc():
		var p := int(mappa_posti.get(g, -1))
		if p >= 0 and not posti.has(p):
			mappa_posti[g] = -1
			if m.s.gioc[g].tipo == "tel":
				m.s.gioc[g].tipo = "ia"
				if not m.s.gioc[g].has("liv"):
					m.s.gioc[g].liv = "normale"
	salvata = null
	_entra_in_gioco()

func _inizia_tutorial() -> void:
	tutorial = true
	tut_passo = 0
	tut_letti = {}
	var lista := [
		{"nome": "Tu", "colore": 0, "tipo": "schermo"},
		{"nome": "Il Cittadino Marat", "colore": 1, "tipo": "ia", "car": 1, "liv": "normale"},
		{"nome": "Conte di Mirabeau", "colore": 2, "tipo": "ia", "car": 2, "liv": "normale"},
		{"nome": "Madame Roland", "colore": 3, "tipo": "ia", "car": 0, "liv": "normale"},
	]
	m = Motore.new()
	m.nuova(lista, {}, 1789)
	mappa_posti = {0: -1, 1: -1, 2: -1, 3: -1}
	_entra_in_gioco()

func _torna_al_menu() -> void:
	if schermata == "gioco" and m.s.fase != "fine" and not tutorial:
		_salva()
		salvata = {"motore": m.s.duplicate(true), "posti": mappa_posti.duplicate()}
	schermata = "menu"
	tutorial = false
	sovrapposto = ""
	_pubblica()
	queue_redraw()

# ------------------------------------------------------------------ svolgimento
func _durata() -> float:
	return [2.6, 1.6, 0.8][velocita]

func _dopo_azione() -> void:
	if attivo >= 0 and not attivo in m.mancano():
		attivo = -1
	if m.s.fase == "fine" and sovrapposto == "":
		sovrapposto = "finale"
		rete.suono("vittoria")
	_salva()
	_pubblica()
	queue_redraw()

func _car(i: int) -> Dictionary:
	return Regole.CARATTERI[int(m.s.gioc[i].get("car", i)) % Regole.CARATTERI.size()]

func _decide_ia(i: int) -> void:
	var g: Dictionary = m.s.gioc[i]
	match m.s.fase:
		"offerte":
			if not g.pronto:
				var off := IA.offerta(m, i, rng, str(g.get("liv", "normale")), _car(i))
				m.offri(i, off)
				rete.suono("pronto")
		"scelta":
			if int(m.s.scelta.g) == i:
				m.scegli(i, IA.scelta(m, i))
				prossimo_passo = _ora() + _durata() * 1.3
	_dopo_azione()

func _quando_rivelato() -> void:
	prossimo_passo = _ora() + 2.2
	rete.suono("rivela")
	bozza = {}
	attivo = -1

func _process(_d: float) -> void:
	if schermata != "gioco":
		queue_redraw()
		return
	# i segnalini sul percorso avanzano una casella alla volta
	for i in mini(punti_vis.size(), m.n_gioc()):
		var t := float(m.s.gioc[i].punti)
		if punti_vis[i] < t:
			punti_vis[i] = minf(t, punti_vis[i] + _d * 14.0)
		elif punti_vis[i] > t:
			punti_vis[i] = t
	if sovrapposto == "finale" or (tutorial and not _tutorial_lascia_andare()):
		queue_redraw()
		return
	var prima: String = m.s.fase
	match m.s.fase:
		"offerte":
			for i in m.mancano():
				if m.s.gioc[i].tipo != "ia":
					continue
				var k := "o:%d:%d" % [m.s.turno, i]
				if not attese.has(k):
					attese[k] = _ora() + rng.randf_range(1.5, 5.0) + (2.0 if tutorial else 0.0)
				elif _ora() >= float(attese[k]):
					attese.erase(k)
					_decide_ia(i)
					break
		"risoluzione":
			if _ora() >= prossimo_passo:
				var turno := int(m.s.turno)
				var e := m.passo()
				if not e.is_empty():
					_anima_esito(e)
					var vuoto: bool = e.chi.is_empty()
					prossimo_passo = _ora() + (_durata() * 0.35 if vuoto else _durata())
				elif m.s.fase == "offerte" and int(m.s.turno) > turno:
					rete.suono("turno")
					_messaggio("Turno %d: Mecenatismo fatto, nuove offerte." % m.s.turno)
				_dopo_azione()
		"scelta":
			var g := int(m.s.scelta.g)
			if m.s.gioc[g].tipo == "ia":
				var k := "s:%d:%d" % [m.s.turno, m.s.k]
				if not attese.has(k):
					attese[k] = _ora() + 1.6
				elif _ora() >= float(attese[k]):
					attese.erase(k)
					_decide_ia(g)
	if prima == "offerte" and m.s.fase == "risoluzione":
		_quando_rivelato()
		_dopo_azione()
	queue_redraw()

func _anima_esito(e: Dictionary) -> void:
	if int(e.vince) >= 0:
		rete.suono("vince")
		if int(e.sup) > 0:
			lampi.append({"g": int(e.vince), "testo": "+%d" % int(e.sup), "t0": _ora()})
	elif bool(e.pari):
		rete.suono("pari")

func _messaggio(t: String) -> void:
	messaggio = t
	messaggio_t = _ora()

# ------------------------------------------------------------------ input
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		for i in range(zone.size() - 1, -1, -1):
			if zone[i].r.has_point(ev.position):
				rete.suono("click")
				zone[i].f.call()
				accept_event()
				queue_redraw()
				return

func _zona(r: Rect2, f: Callable) -> void:
	zone.append({"r": r, "f": f})

# ------------------------------------------------------------------ attrezzi di disegno
func _box(r: Rect2, col: Color, bordo := Color.TRANSPARENT, spess := 0, raggio := 14, ombra := false) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(raggio)
	if spess > 0:
		s.border_color = bordo
		s.set_border_width_all(spess)
	if ombra:
		s.shadow_color = Color(0, 0, 0, 0.45)
		s.shadow_size = 10
		s.shadow_offset = Vector2(0, 4)
	s.anti_aliasing = true
	draw_style_box(s, r)

## carta invecchiata: crema con bordo bruno
func _pergamena(r: Rect2, ombra := true) -> void:
	_box(r, CREMA, ORO_SCURO, 3, 12, ombra)
	_box(r.grow(-6), Color(0, 0, 0, 0), Color(ORO_SCURO, 0.35), 1, 8)

## una riga di testo dentro un rettangolo: si rimpicciolisce se non ci sta (mai a capo, mai tagliata)
func _scritta(r: Rect2, txt: String, font: Font, px: int, col: Color, allinea := HORIZONTAL_ALIGNMENT_LEFT, contorno := 0, col_contorno := INCHIOSTRO) -> void:
	if txt == "" or r.size.x < 4:
		return
	var s := px
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	if w > r.size.x:
		s = maxi(9, int(floor(s * r.size.x / w)))
		w = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	var x := r.position.x
	if allinea == HORIZONTAL_ALIGNMENT_CENTER:
		x += (r.size.x - w) / 2.0
	elif allinea == HORIZONTAL_ALIGNMENT_RIGHT:
		x += r.size.x - w
	var y := r.position.y + (r.size.y - font.get_height(s)) / 2.0 + font.get_ascent(s)
	if contorno > 0:
		draw_string_outline(font, Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s, contorno, col_contorno)
	draw_string(font, Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)

## testo su più righe dentro un rettangolo: si rimpicciolisce finché non ci sta in altezza
func _paragrafo(r: Rect2, txt: String, font: Font, px: int, col: Color, allinea := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var s := px
	while s > 11 and font.get_multiline_string_size(txt, allinea, r.size.x, s).y > r.size.y:
		s -= 1
	draw_multiline_string(font, r.position + Vector2(0, font.get_ascent(s)), txt, allinea, r.size.x, s, -1, col)

func _bottone(r: Rect2, txt: String, f: Callable, col := ROSSO, px := 30, acceso := true) -> void:
	_box(r, col if acceso else Color(col, 0.35), Color(INCHIOSTRO, 0.9), 3, 12, acceso)
	_box(Rect2(r.position + Vector2(4, 4), Vector2(r.size.x - 8, r.size.y * 0.42)), Color(1, 1, 1, 0.10 if acceso else 0.03), Color.TRANSPARENT, 0, 9)
	_scritta(r.grow(-10), txt, f_grassetto, px, Color(CREMA, 1.0 if acceso else 0.55), HORIZONTAL_ALIGNMENT_CENTER)
	if acceso:
		_zona(r, f)

func _scelta(r: Rect2, txt: String, acceso: bool, f: Callable, px := 24) -> void:
	_box(r, ORO if acceso else Color(CREMA, 0.6), INCHIOSTRO if acceso else Color(INCHIOSTRO, 0.3), 3 if acceso else 2, 10)
	_scritta(r.grow(-8), txt, f_grassetto, px, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
	_zona(r, f)

func _colore(i: int) -> Color:
	return Regole.COLORI[int(m.s.gioc[i].colore) % 4].c if schermata == "gioco" else Regole.COLORI[i % 4].c

func _colore_scuro(i: int) -> Color:
	return Regole.COLORI[int(m.s.gioc[i].colore) % 4].scuro

## il segnalino bomba del giocatore (lato «100!» oltre i 99 punti)
func _segnalino(c: Vector2, lato: float, i: int, cento := false, alfa := 1.0) -> void:
	var col := int(m.s.gioc[i].colore) % 4 if schermata == "gioco" else i % 4
	var t: Texture2D = tex_cento[col] if cento else tex_bomba[col]
	draw_texture_rect(t, Rect2(c - Vector2(lato, lato) / 2, Vector2(lato, lato)), false, Color(1, 1, 1, alfa))

## un cubo d'influenza in prospettiva
func _cubo(c: Vector2, lato: float, col: Color, scuro: Color, alfa := 1.0) -> void:
	var h := lato / 2.0
	var p := lato * 0.18
	draw_rect(Rect2(c - Vector2(h - p * 0.4, h - p * 0.4) + Vector2(p * 0.5, p * 0.5), Vector2(lato, lato)), Color(0, 0, 0, 0.35 * alfa))
	draw_rect(Rect2(c - Vector2(h, h), Vector2(lato, lato)), Color(scuro, alfa))
	draw_rect(Rect2(c - Vector2(h, h), Vector2(lato - p, lato - p)), Color(col, alfa))
	draw_rect(Rect2(c - Vector2(h, h) + Vector2(lato * 0.1, lato * 0.1), Vector2(lato * 0.45, lato * 0.18)), Color(1, 1, 1, 0.35 * alfa))
	draw_rect(Rect2(c - Vector2(h, h), Vector2(lato, lato)), Color(0, 0, 0, 0.7 * alfa), false, maxf(1.0, lato * 0.06))

func _gettone(r: Rect2, t: String, alfa := 1.0) -> void:
	var tx: Texture2D = tex_tok[t]
	var sc := minf(r.size.x / tx.get_width(), r.size.y / tx.get_height())
	var d := Vector2(tx.get_width(), tx.get_height()) * sc
	draw_texture_rect(tx, Rect2(r.position + (r.size - d) / 2, d), false, Color(1, 1, 1, alfa))

## gettoni in fila: icona e quantità per ogni tipo; restituisce la larghezza usata
func _borsa(pos: Vector2, alto: float, b: Dictionary, col := INCHIOSTRO, tutti := true) -> float:
	var x := pos.x
	for t in Regole.TIPI:
		var n := int(b.get(t, 0))
		if n == 0 and not tutti:
			continue
		_gettone(Rect2(x, pos.y, alto, alto), t, 1.0 if n > 0 else 0.3)
		x += alto + 2
		var s := str(n)
		_scritta(Rect2(x, pos.y, alto * 0.75, alto), s, f_grassetto, int(alto * 0.8), Color(col, 1.0 if n > 0 else 0.4))
		x += alto * 0.62 + 6
	return x - pos.x

func _sfondo() -> void:
	var s := get_size()
	draw_rect(Rect2(Vector2.ZERO, s), LEGNO)
	# venature del legno (deterministiche)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 60:
		var y := r.randf() * s.y
		draw_line(Vector2(0, y), Vector2(s.x, y + r.randf_range(-30, 30)), Color(LEGNO_2, r.randf_range(0.15, 0.45)), r.randf_range(1, 5))

# ------------------------------------------------------------------ disegno
func _draw() -> void:
	zone = []
	_sfondo()
	if schermata == "menu":
		_disegna_menu()
	else:
		_disegna_gioco()
	match sovrapposto:
		"regole":
			_disegna_regole()
		"diario":
			_disegna_diario()
		"zoom":
			_disegna_zoom()
		"finale":
			_disegna_finale()
	_posiziona_campi()

# ------------------------------------------------------------------ sala d'attesa
func _disegna_menu() -> void:
	var s := get_size()
	var sc := minf(s.x / 1920.0, s.y / 1080.0)
	var o := (s - Vector2(1920, 1080) * sc) / 2.0
	draw_set_transform(o, 0, Vector2(sc, sc))
	_menu_dentro()
	draw_set_transform(Vector2.ZERO)
	# le zone sono state registrate in coordinate 1920x1080: si riportano sullo schermo
	for z in zone:
		z.r = Rect2(o + z.r.position * sc, z.r.size * sc)
	_menu_scala = sc
	_menu_o = o

var _menu_scala := 1.0
var _menu_o := Vector2.ZERO

func _menu_dentro() -> void:
	# copertina a sinistra
	var cop := Rect2(40, 30, 700, 500)
	draw_texture_rect(tex_cop, cop, false)
	_box(cop, Color(0, 0, 0, 0), ORO_SCURO, 4, 4)
	_paragrafo(Rect2(50, 545, 680, 120), "Oro, ricatto, forza. La città ribolle e il vecchio regime sta per cadere: con offerte segrete conquistate i personaggi che contano e l'influenza sui luoghi del potere. Chi avrà più Supporto quando la rivoluzione sarà compiuta?", f_corsivo, 24, CREMA)
	# giocatori
	var pg := Rect2(40, 680, 700, 370)
	_pergamena(pg)
	_scritta(Rect2(pg.position + Vector2(22, 8), Vector2(400, 52)), "Al tavolo", f_titolo, 44, INCHIOSTRO)
	var gs := _giocatori_menu()
	_scritta(Rect2(pg.position + Vector2(380, 14), Vector2(296, 40)), "%d su 4 (minimo 3)" % gs.size(), f_corsivo, 24, GRIGIO, HORIZONTAL_ALIGNMENT_RIGHT)
	var y := pg.position.y + 64
	for i in gs.size():
		var g: Dictionary = gs[i]
		var riga := Rect2(pg.position.x + 18, y, pg.size.x - 36, 52)
		_box(riga, Color(1, 1, 1, 0.55), Color(INCHIOSTRO, 0.25), 2, 10)
		if i < 4:
			draw_texture_rect(tex_bomba[i], Rect2(riga.position + Vector2(6, 3), Vector2(46, 46)), false)
		var nome: String = g.nome if g.tipo != "ia" else "Giocatore IA"
		_scritta(Rect2(riga.position + Vector2(62, 2), Vector2(230, 48)), nome, f_grassetto, 28, INCHIOSTRO if i < 4 else ROSSO)
		var tipo: String = {"tel": "telefono", "schermo": "su questo schermo", "ia": ""}[g.tipo]
		if g.tipo == "ia":
			var k: int = g.k
			var lv: String = g.liv
			var bx := riga.position.x + 300
			for nl in ["facile", "normale", "esperto"]:
				var l: String = nl
				_scelta(Rect2(bx, riga.position.y + 6, 100, 40), IA.NOMI_LIVELLI[l], lv == l, func(): ia_menu[k].liv = l, 20)
				bx += 104
		else:
			_scritta(Rect2(riga.position + Vector2(300, 2), Vector2(300, 48)), tipo, f_corsivo, 22, GRIGIO, HORIZONTAL_ALIGNMENT_RIGHT)
		var via := Rect2(riga.end.x - 46, riga.position.y + 8, 36, 36)
		_box(via, Color(ROSSO, 0.9), INCHIOSTRO, 2, 18)
		draw_line(via.get_center() - Vector2(8, 8), via.get_center() + Vector2(8, 8), CREMA, 3)
		draw_line(via.get_center() + Vector2(-8, 8), via.get_center() + Vector2(8, -8), CREMA, 3)
		var gg := g
		_zona(via, func(): _togli(gg))
		if g.tipo == "schermo":
			var ii := locali.find(g.nome)
			_zona(Rect2(riga.position + Vector2(60, 0), Vector2(240, 52)), func(): _modifica_nome(ii))
		y += 58
	if gs.size() > 4:
		_scritta(Rect2(pg.position.x + 20, y, 660, 30), "Troppi giocatori: il gioco base è per 3 o 4.", f_grassetto, 22, ROSSO)
	var yb := pg.end.y - 66
	_bottone(Rect2(pg.position.x + 18, yb, 320, 54), "+ su questo schermo", _aggiungi_locale, BLU, 24, gs.size() < 4)
	_bottone(Rect2(pg.position.x + 358, yb, 320, 54), "+ giocatore IA", func(): ia_menu.append({"liv": "normale"}), VERDE, 24, gs.size() < 4)
	# opzioni
	var po := Rect2(780, 30, 620, 1020)
	_pergamena(po)
	_scritta(Rect2(po.position + Vector2(24, 10), Vector2(560, 56)), "La partita", f_titolo, 46, INCHIOSTRO)
	var yo := po.position.y + 84
	_scritta(Rect2(po.position.x + 26, yo, 560, 34), "Regole facoltative del regolamento", f_grassetto, 26, INCHIOSTRO)
	yo += 44
	_scelta(Rect2(po.position.x + 26, yo, 568, 58), "Rimborso delle offerte perse: " + ("sì" if rimborsi else "no"), rimborsi, func(): rimborsi = not rimborsi, 23)
	_paragrafo(Rect2(po.position.x + 30, yo + 64, 560, 60), "Chi perde o pareggia un personaggio si riprende i gettoni offerti per il turno dopo (e valgono punti alla fine).", f_corsivo, 20, GRIGIO)
	yo += 132
	_scelta(Rect2(po.position.x + 26, yo, 568, 58), "Bonus per l'area tutta tua: " + ("sì" if bonus else "no"), bonus, func(): bonus = not bonus, 23)
	_paragrafo(Rect2(po.position.x + 30, yo + 64, 560, 60), "Chi riempie da solo tutte le caselle di un'area non può più perderla (niente Spia né Speziale lì) e prende 10 punti in più.", f_corsivo, 20, GRIGIO)
	yo += 140
	_scritta(Rect2(po.position.x + 26, yo, 560, 34), "Velocità della risoluzione", f_grassetto, 26, INCHIOSTRO)
	yo += 44
	var nv := ["Lenta", "Normale", "Veloce"]
	for k in 3:
		var kk: int = k
		_scelta(Rect2(po.position.x + 26 + k * 192, yo, 184, 54), nv[k], velocita == k, func(): velocita = kk, 23)
	yo += 80
	_paragrafo(Rect2(po.position.x + 30, yo, 560, 330), "Come si gioca\n- La TV fa da tavolo: il tabellone della città, i personaggi e i punteggi.\n- Con il telefono si inquadra il QR code e si preparano in segreto le offerte (anche da casa, con lo stesso codice).\n- Senza telefono si gioca su questo schermo: una tendina nasconde le offerte agli altri.\n- I posti vuoti li gioca l'IA, a tre livelli: impara le abitudini di ognuno e cerca di batterle di misura.", f_testo, 22, INCHIOSTRO)
	# destra: QR e comandi
	var pd := Rect2(1440, 30, 440, 1020)
	_pergamena(pd)
	var q := Rect2(pd.position.x + 70, pd.position.y + 26, 300, 300)
	_qr(q)
	_scritta(Rect2(pd.position.x + 20, q.end.y + 6, 400, 56), codice if codice != "" else "senza rete", f_titolo, 50, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
	_scritta(Rect2(pd.position.x + 20, q.end.y + 60, 400, 30), "inquadra con il telefono per entrare", f_corsivo, 22, GRIGIO, HORIZONTAL_ALIGNMENT_CENTER)
	var yd := q.end.y + 110
	_bottone(Rect2(pd.position.x + 30, yd, 380, 92), "Inizia", _inizia, ROSSO, 46, gs.size() >= 3 and gs.size() <= 4)
	yd += 108
	if salvata != null:
		_bottone(Rect2(pd.position.x + 30, yd, 380, 66), "Riprendi la partita", _riprendi, VERDE, 28)
		yd += 80
	_bottone(Rect2(pd.position.x + 30, yd, 380, 66), "Tutorial guidato", _inizia_tutorial, BLU, 28)
	yd += 80
	_bottone(Rect2(pd.position.x + 30, yd, 380, 66), "Regolamento", func(): sovrapposto = "regole"; pagina_regole = 0, BLU, 28)
	yd += 80
	_bottone(Rect2(pd.position.x + 30, yd, 380, 60), "Schermo intero", func(): rete.schermo_intero(), Color(LEGNO_2, 1.0), 24)
	if errore != "":
		_box(Rect2(40, 1000, 1360, 50), Color(ROSSO, 0.95), INCHIOSTRO, 2, 10)
		_scritta(Rect2(60, 1004, 1320, 42), errore, f_grassetto, 22, CREMA, HORIZONTAL_ALIGNMENT_CENTER)

func _qr(r: Rect2) -> void:
	_box(r, Color.WHITE, INCHIOSTRO, 3, 10)
	if qr_mod == "":
		_scritta(r, "QR", f_titolo, 40, GRIGIO, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var n := int(sqrt(float(qr_mod.length())))
	var lato := (minf(r.size.x, r.size.y) - 24.0) / n
	var o := r.position + (r.size - Vector2(lato, lato) * n) / 2.0
	for yy in n:
		for xx in n:
			if qr_mod[yy * n + xx] == "1":
				draw_rect(Rect2(o + Vector2(xx, yy) * lato, Vector2(lato + 0.6, lato + 0.6)), Color.BLACK)

func _togli(g: Dictionary) -> void:
	match g.tipo:
		"tel":
			rete.caccia(int(g.posto))
			posti.erase(int(g.posto))
		"schermo":
			locali.erase(g.nome)
		"ia":
			ia_menu.remove_at(int(g.k))
	_pubblica()

func _aggiungi_locale() -> void:
	var n := "Giocatore %d" % (locali.size() + 1)
	while n in locali:
		n += "+"
	locali.append(n)
	_modifica_nome(locali.size() - 1)

func _modifica_nome(i: int) -> void:
	if i < 0 or i >= locali.size():
		return
	campo_nome_i = i
	campo_nome.text = locali[i]
	campo_nome.visible = true
	campo_nome.grab_focus()
	campo_nome.select_all()

func _nome_fatto() -> void:
	if campo_nome_i >= 0 and campo_nome_i < locali.size():
		var t := campo_nome.text.strip_edges().left(14)
		if t != "":
			locali[campo_nome_i] = t
	campo_nome_i = -1
	campo_nome.visible = false
	queue_redraw()

func _posiziona_campi() -> void:
	if campo_nome.visible and schermata == "menu" and campo_nome_i >= 0:
		var idx := posti.size() + campo_nome_i
		var p := Vector2(40 + 18 + 60, 680 + 64 + idx * 58 + 4)
		campo_nome.position = _menu_o + p * _menu_scala
		campo_nome.size = Vector2(230, 44) * _menu_scala
		campo_nome.add_theme_font_size_override("font_size", int(26 * _menu_scala))
	elif campo_nome.visible:
		campo_nome.visible = false

# ------------------------------------------------------------------ partita: geometria
var L := {}

func _impagina() -> void:
	var s := get_size()
	var mg := 16.0
	var lato := minf(s.y - 2 * mg, s.x * 0.545)
	var tab := Rect2(mg, (s.y - lato) / 2.0, lato, lato)
	var px := tab.end.x + mg
	var pan := Rect2(px, mg, s.x - px - mg, s.y - 2 * mg)
	var barra := Rect2(pan.position, Vector2(pan.size.x, 60))
	var carte := Rect2(pan.position.x, barra.end.y + 10, pan.size.x, 150)
	var basso := Rect2(pan.position.x, pan.end.y - 52, pan.size.x, 52)
	var comandi := Rect2(pan.position.x, basso.position.y - 10 - 118, pan.size.x, 118)
	var griglia := Rect2(pan.position.x, carte.end.y + 10, pan.size.x, comandi.position.y - 10 - carte.end.y - 10)
	# tessere dei personaggi: 4 colonne e 3 righe, oppure 3 colonne e 4 righe se lo schermo è più alto (iPad)
	var gap := 10.0
	var striscia := 62.0
	var col := 4
	var tw := (griglia.size.x - 3 * gap) / 4.0
	var th := tw * 272.0 / 440.0
	var tw3 := (griglia.size.x - 2 * gap) / 3.0
	var th3 := tw3 * 272.0 / 440.0
	if 4 * (th3 + striscia) + 3 * 6.0 <= griglia.size.y:
		col = 3
		tw = tw3
		th = th3
	var righe := 12 / col
	var alto_riga := th + striscia
	var gy := (griglia.size.y - righe * alto_riga) / float(righe)
	if gy < 6:
		alto_riga = (griglia.size.y - (righe - 1) * 6.0) / float(righe)
		th = alto_riga - striscia
		tw = th * 440.0 / 272.0
		gy = 6.0
	gy = minf(gy, 26.0)
	var y0 := griglia.position.y + (griglia.size.y - righe * alto_riga - (righe - 1) * gy) / 2.0
	var tessere: Array = []
	var gx := (griglia.size.x - col * tw) / float(col - 1)
	for k in 12:
		var c := k % col
		var r := k / col
		var pos := Vector2(griglia.position.x + c * (tw + gx), y0 + r * (alto_riga + gy))
		tessere.append({"t": Rect2(pos, Vector2(tw, th)), "s": Rect2(pos + Vector2(0, th + 2), Vector2(tw, striscia - 4))})
	L = {"tab": tab, "pan": pan, "barra": barra, "carte": carte, "griglia": griglia, "comandi": comandi, "basso": basso, "tessere": tessere}

func _punto_tab(p: Vector2) -> Vector2:
	var t: Rect2 = L.tab
	return t.position + Vector2(p.x * t.size.x, p.y * t.size.y)

## il giocatore su questo schermo che deve fare qualcosa adesso (-1 nessuno)
func _locale_di_turno() -> int:
	if m.s.fase == "offerte":
		for i in m.mancano():
			if m.s.gioc[i].tipo == "schermo":
				return i
	elif m.s.fase == "scelta":
		var g := int(m.s.scelta.g)
		if m.s.gioc[g].tipo == "schermo":
			return g
	return -1

func _locali_in_partita() -> int:
	var n := 0
	for g in m.s.gioc:
		if g.tipo == "schermo":
			n += 1
	return n

## si possono mostrare le offerte di chi gioca qui? (con più giocatori sullo schermo serve la tendina)
func _offerta_visibile(i: int) -> bool:
	if i < 0:
		return false
	return _locali_in_partita() <= 1 or attivo == i

# ------------------------------------------------------------------ partita: disegno
func _disegna_gioco() -> void:
	_impagina()
	_disegna_tabellone()
	_disegna_barra()
	_disegna_giocatori()
	_disegna_personaggi()
	_disegna_comandi()
	_disegna_basso()
	if tutorial:
		_disegna_tutorial()

func _disegna_tabellone() -> void:
	var t: Rect2 = L.tab
	_box(t.grow(6), LEGNO_2, ORO_SCURO, 3, 8, true)
	draw_texture_rect(tex_tab, t, false)
	var lato := Regole.LATO * t.size.x * 1.25
	var scelta_mia := _locale_di_turno() if m.s.fase == "scelta" else -1
	# chi controlla le aree adesso: anello del suo colore attorno al cartiglio del valore
	for a in Regole.AREE:
		var c := m.controllo(a.id)
		var p := _punto_tab(CARTIGLI[a.id])
		if c >= 0:
			draw_arc(p, t.size.x * 0.032, 0, TAU, 40, Color(0, 0, 0, 0.6), t.size.x * 0.009)
			draw_arc(p, t.size.x * 0.032, 0, TAU, 40, _colore(c), t.size.x * 0.0055)
		if m.bloccata(a.id):
			_scritta(Rect2(p + Vector2(-60, t.size.x * 0.034), Vector2(120, 22)), "protetta", f_grassetto, 18, CREMA, HORIZONTAL_ALIGNMENT_CENTER, 4)
	var ul: Dictionary = m.s.get("ultimo", {})
	for a in Regole.AREE:
		var v: Array = m.s.aree[a.id]
		for i in v.size():
			var c := _punto_tab(a.caselle[i])
			var o := int(v[i])
			if o >= 0:
				_cubo(c, lato, _colore(o), _colore_scuro(o))
			# evidenza dell'ultimo cubo messo o spostato
			if (str(ul.get("cubo", "")) == a.id and o == int(ul.get("vince", -2)) and i == _ultima_casella(a.id)) \
					or (str(ul.get("a", "")) == a.id and int(ul.get("i", -1)) == i) or (str(ul.get("b", "")) == a.id and int(ul.get("j", -1)) == i):
				var pulse := 0.5 + 0.5 * sin(_ora() * 6.0)
				draw_arc(c, lato * (0.85 + 0.15 * pulse), 0, TAU, 30, Color(ORO, 0.9), 3)
			# scelta della Spia / dello Speziale su questo schermo
			if scelta_mia >= 0 and o >= 0 and not m.bloccata(a.id):
				var tipo := str(m.s.scelta.tipo)
				var ok := (tipo == "spia" and o != scelta_mia) or tipo == "speziale"
				if ok:
					var sel: bool = str(sel_cubo.get("a", "")) == a.id and int(sel_cubo.get("i", -1)) == i
					draw_rect(Rect2(c - Vector2(lato, lato) * 0.7, Vector2(lato, lato) * 1.4), Color(ORO, 0.95) if sel else Color(1, 1, 1, 0.75), false, 3 if not sel else 5)
					var aa: String = a.id
					var ii: int = i
					_zona(Rect2(c - Vector2(lato, lato) * 0.8, Vector2(lato, lato) * 1.6), func(): _tocca_cubo(aa, ii))
	# segnalini sul percorso del Supporto
	var conteggio := {}
	var ord: Array = range(m.n_gioc())
	for i in ord:
		var pv := int(floor(punti_vis[i] if i < punti_vis.size() else float(m.s.gioc[i].punti)))
		var casella := pv % 100
		var k := int(conteggio.get(casella, 0))
		conteggio[casella] = k + 1
		var c := _punto_tab(Regole.PERCORSO[casella]) + Vector2(k * 9, -k * 9)
		_segnalino(c, t.size.x * 0.05, i, pv >= 100)
	# punti appena presi che salgono dal segnalino
	var vivi: Array = []
	for l in lampi:
		var dt := _ora() - float(l.t0)
		if dt > 1.6:
			continue
		vivi.append(l)
		var g: int = l.g
		var c := _punto_tab(Regole.PERCORSO[int(m.s.gioc[g].punti) % 100]) - Vector2(0, 40 + dt * 40)
		_scritta(Rect2(c - Vector2(60, 22), Vector2(120, 44)), str(l.testo), f_grassetto, 34, Color(_colore(g), 1.0 - dt / 1.6), HORIZONTAL_ALIGNMENT_CENTER, 6, Color(0, 0, 0, 1.0 - dt / 1.6))
	lampi = vivi

func _ultima_casella(a: String) -> int:
	var v: Array = m.s.aree[a]
	var u := -1
	for i in v.size():
		if int(v[i]) >= 0:
			u = i
	return u

func _tocca_cubo(a: String, i: int) -> void:
	var g := _locale_di_turno()
	if g < 0 or m.s.fase != "scelta":
		return
	var tipo := str(m.s.scelta.tipo)
	var e := ""
	if tipo == "spia":
		e = m.scegli(g, {"a": a, "i": i})
	else:
		if sel_cubo.is_empty():
			sel_cubo = {"a": a, "i": i}
			return
		if str(sel_cubo.a) == a and int(sel_cubo.i) == i:
			sel_cubo = {}
			return
		e = m.scegli(g, {"a": sel_cubo.a, "i": sel_cubo.i, "b": a, "j": i})
		sel_cubo = {}
	if e != "":
		_messaggio(e)
	else:
		prossimo_passo = _ora() + _durata() * 1.2
	_dopo_azione()

func _nome_fase() -> String:
	match str(m.s.fase):
		"offerte":
			return "Offerte segrete"
		"risoluzione":
			return "Risoluzione"
		"scelta":
			return "Spia" if str(m.s.scelta.tipo) == "spia" else "Speziale"
		"fine":
			return "Fine della partita"
	return ""

func _disegna_barra() -> void:
	var b: Rect2 = L.barra
	_box(b, Color(LEGNO_2, 0.95), ORO_SCURO, 2, 10)
	var titolo := "Turno %d  ·  %s" % [int(m.s.turno), _nome_fase()]
	var lt := b.size.x - 430
	_scritta(Rect2(b.position + Vector2(16, 2), Vector2(lt, 34)), titolo, f_titolo, 32, ORO)
	_scritta(Rect2(b.position + Vector2(18, 34), Vector2(lt, 24)), "%d caselle d'influenza libere su 43" % m.vuote(), f_corsivo, 18, CREMA)
	var bx := b.end.x - 412
	_bottone(Rect2(bx, b.position.y + 8, 96, 44), "Regole", func(): sovrapposto = "regole"; pagina_regole = 0, BLU, 19)
	_bottone(Rect2(bx + 102, b.position.y + 8, 96, 44), "Diario", func(): sovrapposto = "diario", BLU, 19)
	_bottone(Rect2(bx + 204, b.position.y + 8, 102, 44), "Schermo", func(): rete.schermo_intero(), BLU, 19)
	_bottone(Rect2(bx + 312, b.position.y + 8, 92, 44), "Menu", _torna_al_menu, ROSSO, 19)

func _stato_giocatore(i: int) -> String:
	var g: Dictionary = m.s.gioc[i]
	match str(m.s.fase):
		"offerte":
			if g.pronto:
				return "pronto"
			if g.tipo == "ia":
				return "sta tramando..."
			if g.tipo == "tel":
				return "prepara l'offerta"
			return "tocca a lui"
		"scelta":
			if int(m.s.scelta.g) == i:
				return "sceglie i cubi"
		"risoluzione":
			var vinti := 0
			for e in m.s.esiti:
				if int(e.vince) == i:
					vinti += 1
			return "vinti %d personaggi" % vinti
	return ""

func _disegna_giocatori() -> void:
	var r: Rect2 = L.carte
	var n := m.n_gioc()
	var w := (r.size.x - (n - 1) * 10.0) / n
	for i in n:
		var g: Dictionary = m.s.gioc[i]
		var c := Rect2(r.position.x + i * (w + 10), r.position.y, w, r.size.y)
		var mio_turno: bool = i in m.mancano() and g.tipo != "ia"
		_box(c, CREMA, ORO if mio_turno else ORO_SCURO, 4 if mio_turno else 2, 12, true)
		_box(Rect2(c.position, Vector2(12, c.size.y)), _colore(i), Color.TRANSPARENT, 0, 6)
		draw_texture_rect(tex_bomba[int(g.colore) % 4], Rect2(c.position + Vector2(16, 8), Vector2(48, 48)), false)
		_scritta(Rect2(c.position + Vector2(68, 4), Vector2(w - 76, 28)), str(g.nome), f_grassetto, 22, INCHIOSTRO)
		var tipo: String = "telefono" if g.tipo == "tel" else ("su questo schermo" if g.tipo == "schermo" else "IA " + IA.NOMI_LIVELLI.get(str(g.get("liv", "normale")), ""))
		_scritta(Rect2(c.position + Vector2(68, 32), Vector2(w - 136, 26)), tipo, f_corsivo, 16, GRIGIO)
		_scritta(Rect2(c.end.x - 66, c.position.y + 28, 58, 34), str(int(g.punti)), f_grassetto, 30, INCHIOSTRO, HORIZONTAL_ALIGNMENT_RIGHT)
		# borsa (Spionaggio: si vede sempre) e, durante la risoluzione, i gettoni vinti per il turno dopo
		var yb := c.position.y + 62
		var bb: Dictionary = g.borsa if m.s.fase == "offerte" else g.prossimi
		var lb := 28.0
		var largo := 3 * (lb + 2 + lb * 0.62 + 6)
		_borsa(Vector2(c.position.x + 16 + maxf(0, (w - 22 - largo) / 2.0), yb), lb, bb)
		# cubi rimasti e stato
		var yc := c.position.y + 102
		_cubo(Vector2(c.position.x + 28, yc + 16), 18, _colore(i), _colore_scuro(i))
		_scritta(Rect2(c.position.x + 42, yc + 2, 44, 30), "%d" % int(g.cubi), f_grassetto, 20, INCHIOSTRO)
		var st := _stato_giocatore(i)
		var colst := VERDE if st == "pronto" else INCHIOSTRO
		if m.s.fase != "offerte" and st == "":
			st = "vinti per il turno dopo"
		_scritta(Rect2(c.position.x + 82, yc + 2, w - 92 - (24 if g.pronto else 0), 30), st, f_corsivo, 18, colst)
		if g.pronto and m.s.fase == "offerte":
			_spunta(Vector2(c.end.x - 26, c.end.y - 24), 14, VERDE)
		# il telefono di qualcuno si è addormentato: si può far decidere l'IA
		if g.tipo == "tel" and i in m.mancano():
			var k := "%s:%d:%d" % [m.s.fase, m.s.turno, i]
			if not attesa_tel.has(k):
				attesa_tel[k] = _ora()
			elif _ora() - float(attesa_tel[k]) > 45.0:
				var ii: int = i
				_bottone(Rect2(c.end.x - 120, c.end.y - 40, 110, 32), "Decide l'IA", func(): _decide_ia(ii), GRIGIO, 15)

func _spunta(c: Vector2, r: float, col: Color) -> void:
	draw_circle(c, r + 3, Color(INCHIOSTRO, 0.8))
	draw_circle(c, r, col)
	draw_polyline(PackedVector2Array([c + Vector2(-r * 0.5, 0), c + Vector2(-r * 0.1, r * 0.4), c + Vector2(r * 0.55, -r * 0.45)]), CREMA, 3)

## le offerte su un personaggio, da mostrare adesso: [[giocatore, {F,R,O}], ...]
func _offerte_visibili(id: String) -> Array:
	var r: Array = []
	if m.s.fase == "offerte":
		var li := _locale_di_turno()
		if _offerta_visibile(li) and bozza.has(id):
			r.append([li, bozza[id]])
		return r
	if m.s.fase == "fine" and m.s.offerte.is_empty():
		return r
	for i in m.n_gioc():
		var o := m.offerta_di(i, id)
		if not Regole.vuota(o):
			r.append([i, o])
	return r

func _disegna_personaggi() -> void:
	var li := _locale_di_turno()
	var preparo: bool = m.s.fase == "offerte" and _offerta_visibile(li)
	var corrente := int(m.s.k) if m.s.fase in ["risoluzione", "scelta"] else -1
	var esiti := {}
	for e in m.s.esiti:
		esiti[str(e.id)] = e
	for k in 12:
		var p: Dictionary = Regole.PERSONAGGI[k]
		var tr: Rect2 = L.tessere[k].t
		var sr: Rect2 = L.tessere[k].s
		var vietato: bool = preparo and tipo_sel in p.vieta
		var e: Dictionary = esiti.get(p.id, {})
		var appena: bool = not e.is_empty() and int(e.k) == corrente - 1 and m.s.fase in ["risoluzione", "scelta"]
		var alfa := 1.0
		if vietato:
			alfa = 0.45
		elif m.s.fase == "risoluzione" and k >= corrente and corrente >= 0:
			alfa = 0.75
		draw_texture_rect(tex_pers[p.id], tr, false, Color(1, 1, 1, alfa))
		if appena:
			var pulse := 0.5 + 0.5 * sin(_ora() * 5.0)
			_box(tr.grow(4), Color(0, 0, 0, 0), Color(ORO, 0.7 + 0.3 * pulse), 5, 10)
		elif preparo and bozza.has(p.id):
			_box(tr.grow(2), Color(0, 0, 0, 0), Color(_colore(li), 0.95), 4, 10)
		if vietato:
			_scritta(Rect2(tr.position + Vector2(0, tr.size.y - 30), Vector2(tr.size.x, 26)), "niente " + Regole.NOME_TIPO[tipo_sel], f_grassetto, 18, CREMA, HORIZONTAL_ALIGNMENT_CENTER, 4)
		# la striscia delle offerte
		_box(sr, Color(LEGNO_2, 0.75), Color(ORO_SCURO, 0.5), 1, 8)
		var lst := _offerte_visibili(p.id)
		_chips(sr.grow(-3), lst, {} if m.s.fase == "offerte" else e)
		# chi l'ha vinto
		if not e.is_empty():
			if m.s.fase == "offerte":
				# durante le offerte: chi l'aveva vinto al turno prima, in piccolo in fondo alla striscia
				if int(e.vince) >= 0:
					_segnalino(Vector2(sr.end.x - 18, sr.get_center().y), 28, int(e.vince), false, 0.55)
			elif int(e.vince) >= 0:
				var w := int(e.vince)
				_box(tr.grow(3), Color(0, 0, 0, 0), _colore(w), 6, 10)
			elif bool(e.pari):
				_box(tr.grow(3), Color(0, 0, 0, 0), Color(GRIGIO, 0.9), 5, 10)
				var pr := Rect2(sr.end.x - 64, sr.position.y + 4, 58, sr.size.y - 8)
				_box(pr, Color(INCHIOSTRO, 0.9), CREMA, 1, 6)
				_scritta(pr, "pari", f_grassetto, 20, CREMA, HORIZONTAL_ALIGNMENT_CENTER)
		var pid: String = p.id
		if preparo:
			_zona(tr, func(): _aggiungi_gettone(pid))
			if bozza.has(p.id):
				_zona(sr, func(): _togli_gettone(pid))
		else:
			_zona(tr, func(): zoom_id = pid; sovrapposto = "zoom")

## i gettoni offerti da ognuno su un personaggio, come piccole etichette colorate
func _chips(r: Rect2, lst: Array, e: Dictionary) -> void:
	if lst.is_empty():
		return
	var alto := r.size.y if lst.size() <= 2 else (r.size.y - 2) / 2.0
	var per_riga := mini(2, lst.size()) if lst.size() > 1 else 1
	var w := (r.size.x - (per_riga - 1) * 3.0) / per_riga
	for k in lst.size():
		var g: int = lst[k][0]
		var o: Dictionary = lst[k][1]
		var c := Rect2(r.position.x + (k % per_riga) * (w + 3), r.position.y + (k / per_riga) * (alto + 2), w, alto)
		var vince := not e.is_empty() and int(e.vince) == g
		var perde := not e.is_empty() and not vince
		_box(c, Color(_colore(g), 0.35 if perde else 0.95), ORO if vince else Color(INCHIOSTRO, 0.7), 3 if vince else 1, 6)
		# contenuto: icone e numeri, rimpiccioliti se non ci stanno
		var tipi: Array = []
		for t in Regole.TIPI:
			if int(o.get(t, 0)) > 0:
				tipi.append(t)
		var ico := minf(c.size.y - 4, 26)
		var serve := tipi.size() * (ico + ico * 0.7 + 4)
		var sc := minf(1.0, (c.size.x - 6) / maxf(1.0, serve))
		ico *= sc
		var x := c.position.x + (c.size.x - serve * sc) / 2.0
		for t in tipi:
			_gettone(Rect2(x, c.get_center().y - ico / 2, ico, ico), t, 0.5 if perde else 1.0)
			x += ico + 1
			_scritta(Rect2(x, c.position.y, ico * 0.7 + 2, c.size.y), str(int(o[t])), f_grassetto, int(ico * 0.85), Color(INCHIOSTRO, 0.6 if perde else 1.0))
			x += ico * 0.7 + 3

# ------------------------------------------------------------------ offerta su questo schermo
func _usati(t: String) -> int:
	var n := 0
	for id in bozza:
		n += int(bozza[id].get(t, 0))
	return n

func _restano(i: int, t: String) -> int:
	return int(m.s.gioc[i].borsa.get(t, 0)) - _usati(t)

func _aggiungi_gettone(id: String) -> void:
	var i := _locale_di_turno()
	if i < 0 or m.s.fase != "offerte":
		return
	var p := Regole.personaggio(id)
	if tipo_sel in p.vieta:
		_messaggio("Al %s non si può offrire %s (tessera %s)." % [p.nome, Regole.NOME_TIPO[tipo_sel], "rossa" if tipo_sel == "F" else "nera"])
		return
	if _restano(i, tipo_sel) <= 0:
		# passa da solo al tipo di gettone che resta
		for t in Regole.TIPI:
			if _restano(i, t) > 0 and not t in p.vieta:
				tipo_sel = t
				break
		if _restano(i, tipo_sel) <= 0 or tipo_sel in p.vieta:
			_messaggio("Hai già messo tutti i gettoni di quel tipo: toccali sotto un personaggio per riprenderli.")
			return
	if not bozza.has(id) and bozza.size() >= Regole.MAX_PERSONAGGI:
		_messaggio("Al massimo 6 personaggi per turno.")
		return
	if not bozza.has(id):
		bozza[id] = {"F": 0, "R": 0, "O": 0}
	bozza[id][tipo_sel] += 1
	rete.suono("gettone")
	if _restano(i, tipo_sel) <= 0:
		for t in Regole.TIPI:
			if _restano(i, t) > 0:
				tipo_sel = t
				break

func _togli_gettone(id: String) -> void:
	if not bozza.has(id):
		return
	var o: Dictionary = bozza[id]
	# toglie prima il tipo selezionato, se c'è, poi l'Oro, il Ricatto, la Forza
	var ord := [tipo_sel, "O", "R", "F"]
	for t in ord:
		if int(o.get(t, 0)) > 0:
			o[t] -= 1
			break
	if Regole.vuota(o):
		bozza.erase(id)

func _conferma_offerta() -> void:
	var i := _locale_di_turno()
	if i < 0:
		return
	var e := m.offri(i, bozza)
	if e != "":
		_messaggio(e)
		return
	rete.suono("pronto")
	bozza = {}
	attivo = -1
	_dopo_azione()

func _suggerisci() -> void:
	var i := _locale_di_turno()
	if i < 0:
		return
	bozza = IA.offerta(m, i, rng, "normale")
	_messaggio("Il consiglio dell'IA: puoi cambiarlo prima di confermare.")

func _disegna_comandi() -> void:
	var r: Rect2 = L.comandi
	_pergamena(r, false)
	var li := _locale_di_turno()
	var dentro := r.grow(-12)
	if m.s.fase == "offerte" and li >= 0:
		if not _offerta_visibile(li):
			# tendina: gli altri non devono vedere
			_scritta(Rect2(dentro.position, Vector2(dentro.size.x - 260, 48)), "Tocca a %s: gli altri non guardino!" % m.nome(li), f_grassetto, 28, INCHIOSTRO)
			_scritta(Rect2(dentro.position + Vector2(0, 50), Vector2(dentro.size.x - 260, 40)), "Le offerte si preparano in segreto, dietro lo schermo.", f_corsivo, 22, GRIGIO)
			var ii := li
			_bottone(Rect2(dentro.end.x - 240, dentro.position.y + 10, 240, 74), "Sono io", func(): attivo = ii; bozza = {}, ROSSO, 30)
			return
		var g: Dictionary = m.s.gioc[li]
		if _restano(li, tipo_sel) <= 0:
			for t in Regole.TIPI:
				if _restano(li, t) > 0:
					tipo_sel = t
					break
		_scritta(Rect2(dentro.position, Vector2(330, 30)), "Offerta di %s" % g.nome, f_grassetto, 22, INCHIOSTRO)
		_scritta(Rect2(dentro.position + Vector2(0, 28), Vector2(330, 26)), "scegli il gettone, poi tocca i personaggi", f_corsivo, 17, GRIGIO)
		# i tre gettoni da scegliere
		var x := dentro.position.x
		for t in Regole.TIPI:
			var rr := Rect2(x, dentro.position.y + 56, 106, 38)
			var acceso: bool = tipo_sel == t
			_box(rr, ORO if acceso else Color(1, 1, 1, 0.5), INCHIOSTRO if acceso else Color(INCHIOSTRO, 0.3), 3 if acceso else 1, 8)
			_gettone(Rect2(rr.position + Vector2(6, 3), Vector2(34, 32)), t)
			_scritta(Rect2(rr.position + Vector2(44, 2), Vector2(58, 34)), "%d" % _restano(li, t), f_grassetto, 26, INCHIOSTRO if _restano(li, t) > 0 else GRIGIO)
			var tt: String = t
			_zona(rr, func(): tipo_sel = tt)
			x += 112
		var restano := _restano(li, "F") + _restano(li, "R") + _restano(li, "O")
		var bx := dentro.end.x - 470
		_bottone(Rect2(bx, dentro.position.y + 4, 140, 42), "Azzera", func(): bozza = {}, GRIGIO, 18)
		_bottone(Rect2(bx, dentro.position.y + 52, 140, 42), "Consiglio", _suggerisci, BLU, 18)
		_bottone(Rect2(bx + 150, dentro.position.y + 4, 320, 90), "Conferma" if restano == 0 else "Restano %d gettoni" % restano, _conferma_offerta, VERDE, 26, restano == 0)
		_scritta(Rect2(dentro.position.x + 350, dentro.position.y, bx - dentro.position.x - 360, 30), "%d / 6 personaggi" % bozza.size(), f_corsivo, 18, GRIGIO, HORIZONTAL_ALIGNMENT_RIGHT)
	elif m.s.fase == "scelta" and li >= 0:
		var tipo := str(m.s.scelta.tipo)
		var t: String = "Spia: tocca sul tabellone il cubo di un avversario da sostituire con uno tuo." if tipo == "spia" \
			else ("Speziale: tocca il primo cubo da scambiare." if sel_cubo.is_empty() else "Speziale: ora tocca il secondo cubo (in un'altra area).")
		_paragrafo(Rect2(dentro.position, Vector2(dentro.size.x - 260, dentro.size.y)), "%s, %s" % [m.nome(li), t], f_grassetto, 24, INCHIOSTRO)
		var ii := li
		_bottone(Rect2(dentro.end.x - 240, dentro.position.y + 4, 240, 42), "Consiglio", func(): _consiglio_scelta(ii), BLU, 20)
		_bottone(Rect2(dentro.end.x - 240, dentro.position.y + 52, 240, 42), "Rinuncia", func(): m.scegli(ii, {}); sel_cubo = {}; _dopo_azione(), GRIGIO, 20)
	else:
		_paragrafo(dentro, _spiegazione(), f_testo, 22, INCHIOSTRO)

func _consiglio_scelta(i: int) -> void:
	var c := IA.scelta(m, i)
	if c.is_empty():
		_messaggio("Non c'è un colpo utile: puoi anche rinunciare.")
		return
	if str(m.s.scelta.tipo) == "spia":
		_messaggio("Consiglio: il cubo di %s in %s." % [m.nome(int(m.s.aree[c.a][c.i])), Regole.area(c.a).nome])
	else:
		_messaggio("Consiglio: scambia il cubo di %s in %s con quello di %s in %s." % [m.nome(int(m.s.aree[c.a][c.i])), Regole.area(c.a).nome, m.nome(int(m.s.aree[c.b][c.j])), Regole.area(c.b).nome])

## cosa sta succedendo, in parole
func _spiegazione() -> String:
	if messaggio != "" and _ora() - messaggio_t < 6.0:
		return messaggio
	match str(m.s.fase):
		"offerte":
			var att: Array = []
			for i in m.mancano():
				att.append(m.nome(i))
			if att.is_empty():
				return "Tutti pronti: giù gli schermi!"
			return "Spionaggio: ognuno vede le borse degli altri (in alto). Si aspettano le offerte di: %s." % ", ".join(att)
		"risoluzione":
			var u: Dictionary = m.s.get("ultimo", {})
			if u.has("id"):
				var p := Regole.personaggio(str(u.id))
				if int(u.vince) >= 0:
					return "%s: lo vince %s. Si risolvono i personaggi in ordine, da sinistra a destra e dall'alto in basso." % [p.nome, m.nome(int(u.vince))]
				elif bool(u.pari):
					return "%s: offerte migliori pari, non lo vince nessuno." % p.nome
				return "%s: nessuna offerta." % p.nome
			return "Giù gli schermi! Ora si risolvono i personaggi uno alla volta: vince l'offerta più forte (Forza, poi Ricatto, poi Oro)."
		"scelta":
			var g := int(m.s.scelta.g)
			return "%s sceglie i cubi per %s..." % [m.nome(g), "la Spia" if str(m.s.scelta.tipo) == "spia" else "lo Speziale"]
		"fine":
			return "La rivoluzione è compiuta."
	return ""

func _disegna_basso() -> void:
	var b: Rect2 = L.basso
	_box(b, Color(CREMA, 0.93), ORO_SCURO, 2, 10)
	var ultime: Array = m.s.diario.slice(maxi(0, m.s.diario.size() - 1))
	var testo := str(ultime[0].x) if ultime.size() else ""
	_scritta(Rect2(b.position + Vector2(16, 4), Vector2(b.size.x - 32, b.size.y - 8)), testo, f_testo, 21, INCHIOSTRO)
	_zona(b, func(): sovrapposto = "diario")

# ------------------------------------------------------------------ sovrapposti
func _velo() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_size()), Color(0, 0, 0, 0.65))
	_zona(Rect2(Vector2.ZERO, get_size()), func(): pass)

func _disegna_zoom() -> void:
	_velo()
	var s := get_size()
	var p := Regole.personaggio(zoom_id)
	if p.is_empty():
		sovrapposto = ""
		return
	var w := minf(900.0, s.x - 80)
	var h := w * 272.0 / 440.0
	var r := Rect2((s.x - w) / 2, 40, w, h)
	draw_texture_rect(tex_pers[p.id], r, false)
	var box := Rect2(r.position.x, r.end.y + 16, w, minf(210.0, s.y - r.end.y - 120))
	_pergamena(box)
	_paragrafo(box.grow(-20), _descrizione(p), f_testo, 24, INCHIOSTRO)
	_bottone(Rect2(s.x / 2 - 110, box.end.y + 14, 220, 60), "Chiudi", func(): sovrapposto = "", ROSSO, 26)
	_zona(r, func(): sovrapposto = "")

func _descrizione(p: Dictionary) -> String:
	var t := ""
	var v: Array = p.vieta
	if v.size() == 2:
		t += "Tessera rossa e nera: si può offrire solo Oro.\n"
	elif "F" in v:
		t += "Tessera rossa: non si può offrire Forza (pugno).\n"
	elif "R" in v:
		t += "Tessera nera: non si può offrire Ricatto (busta).\n"
	else:
		t += "Tessera marrone: si può offrire qualsiasi gettone.\n"
	var e: Array = []
	if int(p.sup) > 0:
		e.append("avanza di %d sul percorso del Supporto" % int(p.sup))
	for k in p.gett:
		e.append("prende %d %s per il turno dopo" % [int(p.gett[k]), Regole.NOME_TIPO[k]])
	if str(p.area) != "":
		e.append("mette un suo cubo d'influenza in %s (se c'è posto)" % Regole.area(p.area).nome)
	if str(p.get("speciale", "")) == "spia":
		e.append("sostituisce un cubo d'influenza di un altro giocatore, in qualsiasi area, con uno dei suoi")
	if str(p.get("speciale", "")) == "speziale":
		e.append("scambia di posto due cubi d'influenza qualsiasi in due aree diverse (anche di altri giocatori)")
	t += "Chi lo vince " + ", ".join(e) + "."
	var k := Regole.indice(p.id)
	t += "\nÈ il personaggio numero %d nell'ordine di risoluzione." % (k + 1)
	return t

func _disegna_diario() -> void:
	_velo()
	var s := get_size()
	var r := Rect2(s.x / 2 - 700, 40, 1400, s.y - 80)
	_pergamena(r)
	_scritta(Rect2(r.position + Vector2(30, 12), Vector2(600, 60)), "Diario della rivoluzione", f_titolo, 46, INCHIOSTRO)
	var righe := int((r.size.y - 180) / 34.0)
	var d: Array = m.s.diario.slice(maxi(0, m.s.diario.size() - righe))
	var y := r.position.y + 84
	for x in d:
		_scritta(Rect2(r.position.x + 30, y, r.size.x - 60, 32), "%d · %s" % [int(x.t), str(x.x)], f_testo, 21, INCHIOSTRO)
		y += 34
	_bottone(Rect2(r.end.x - 230, r.end.y - 80, 200, 60), "Chiudi", func(): sovrapposto = "" if m.s.fase != "fine" else "finale", ROSSO, 26)

func _disegna_regole() -> void:
	_velo()
	var s := get_size()
	var r := Rect2(s.x / 2 - 820, 24, 1640, s.y - 48)
	_pergamena(r)
	var pagine := Testi.REGOLE
	pagina_regole = clampi(pagina_regole, 0, pagine.size() - 1)
	var p: Dictionary = pagine[pagina_regole]
	_scritta(Rect2(r.position + Vector2(40, 14), Vector2(r.size.x - 340, 70)), str(p.titolo), f_titolo, 50, INCHIOSTRO)
	_scritta(Rect2(r.end.x - 300, r.position.y + 26, 260, 50), "pagina %d di %d" % [pagina_regole + 1, pagine.size()], f_corsivo, 24, GRIGIO, HORIZONTAL_ALIGNMENT_RIGHT)
	_paragrafo(Rect2(r.position + Vector2(50, 96), Vector2(r.size.x - 100, r.size.y - 200)), str(p.testo), f_testo, 27, INCHIOSTRO)
	var x := r.position.x + 40
	for k in pagine.size():
		var kk: int = k
		_scelta(Rect2(x + k * 58, r.end.y - 82, 50, 56), str(k + 1), k == pagina_regole, func(): pagina_regole = kk, 22)
	_bottone(Rect2(r.end.x - 600, r.end.y - 86, 180, 62), "Indietro", func(): pagina_regole -= 1, BLU, 26, pagina_regole > 0)
	_bottone(Rect2(r.end.x - 410, r.end.y - 86, 180, 62), "Avanti", func(): pagina_regole += 1, BLU, 26, pagina_regole < pagine.size() - 1)
	_bottone(Rect2(r.end.x - 220, r.end.y - 86, 180, 62), "Chiudi", func(): sovrapposto = "finale" if schermata == "gioco" and m.s.fase == "fine" else "", ROSSO, 26)

func _disegna_finale() -> void:
	_velo()
	var s := get_size()
	var w := minf(1500.0, s.x - 60)
	var r := Rect2((s.x - w) / 2, 30, w, s.y - 60)
	_pergamena(r)
	var v := m.vincitori()
	var nomi: Array = []
	for i in v:
		nomi.append(m.nome(i))
	_scritta(Rect2(r.position + Vector2(30, 14), Vector2(w - 60, 70)), "La rivoluzione è compiuta!", f_titolo, 58, ROSSO, HORIZONTAL_ALIGNMENT_CENTER)
	_scritta(Rect2(r.position + Vector2(30, 84), Vector2(w - 60, 50)), "%s %s con %d punti di Supporto" % [" e ".join(nomi), "vince" if v.size() == 1 else "vincono", int(m.s.gioc[v[0]].punti)], f_grassetto, 34, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
	# tabella: righe = voci, colonne = giocatori
	var f: Dictionary = m.s.finale
	var n := m.n_gioc()
	var x0 := r.position.x + 40
	var col0 := 330.0
	var cw := (w - 80 - col0) / n
	var y := r.position.y + 150
	var ord := m.classifica()
	for k in n:
		var i: int = ord[k]
		var c := Rect2(x0 + col0 + k * cw, y, cw - 8, 56)
		_box(c, Color(_colore(i), 0.9), INCHIOSTRO, 2, 8)
		_scritta(c.grow(-6), m.nome(i), f_grassetto, 24, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
	y += 64
	var righe: Array = []
	var dalle_aree: Array = []
	dalle_aree.resize(n)
	dalle_aree.fill(0)
	for a in Regole.AREE:
		var cc := int(f.get("aree", {}).get(a.id, -1))
		var vals: Array = []
		for i in n:
			var cn := int(m.conta(a.id)[i])
			var testo := str(cn)
			if cc == i:
				var pt := int(a.valore) + (10 if f.get("bonus", {}).has(a.id) else 0)
				testo += "  +%d" % pt
				dalle_aree[i] += pt
			vals.append(testo)
		righe.append(["%s (%d)" % [a.nome, int(a.valore)], vals, cc])
	var tok: Array = f.get("gettoni", [])
	var rv: Array = []
	for i in n:
		rv.append("+%d" % (int(tok[i]) if i < tok.size() else 0))
	righe.append(["Gettoni in mano", rv, -1])
	var rp: Array = []
	for i in n:
		var t: int = int(m.s.gioc[i].punti) - dalle_aree[i] - (int(tok[i]) if i < tok.size() else 0)
		rp.append(str(t))
	righe.insert(0, ["Supporto durante la partita", rp, -1])
	var tot: Array = []
	for i in n:
		tot.append(str(int(m.s.gioc[i].punti)))
	righe.append(["Totale", tot, -1])
	var alto := minf(58.0, (r.end.y - 110 - y) / righe.size())
	for rr in righe:
		_box(Rect2(x0, y, w - 80, alto - 6), Color(1, 1, 1, 0.35), Color.TRANSPARENT, 0, 6)
		_scritta(Rect2(x0 + 10, y, col0 - 20, alto - 6), str(rr[0]), f_grassetto if rr[0] == "Totale" else f_testo, 24, INCHIOSTRO)
		for k in n:
			var i: int = ord[k]
			var evid: bool = int(rr[2]) == i
			_scritta(Rect2(x0 + col0 + k * cw, y, cw - 8, alto - 6), str(rr[1][i]), f_grassetto if rr[0] == "Totale" or evid else f_testo, 30 if rr[0] == "Totale" else 24, ROSSO if evid else INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
		y += alto
	_bottone(Rect2(r.position.x + 40, r.end.y - 86, 260, 64), "Diario", func(): sovrapposto = "diario", BLU, 26)
	_bottone(Rect2(r.position.x + 310, r.end.y - 86, 260, 64), "Guarda il tavolo", func(): sovrapposto = "", BLU, 24)
	_bottone(Rect2(r.end.x - 300, r.end.y - 86, 260, 64), "Torna al menu", _torna_al_menu, ROSSO, 26)

# ------------------------------------------------------------------ tutorial guidato
## il tutorial tiene ferma la partita finché non si è letta la spiegazione (tranne nei passi in cui si gioca)
func _tutorial_lascia_andare() -> bool:
	if tut_passo >= 99:
		return true
	var p := Testi.tutorial(tut_passo, self)
	return tut_letti.has(tut_passo) or not bool(p.get("avanti", true))

func _disegna_tutorial() -> void:
	_aggiorna_passo()
	if tut_passo >= 99:
		return
	var t: Rect2 = L.tab
	var r := Rect2(t.position.x + t.size.x * 0.17, t.position.y + t.size.y * 0.30, t.size.x * 0.66, t.size.y * 0.42)
	_box(r, Color(CREMA, 0.97), ORO, 4, 16, true)
	var p := Testi.tutorial(tut_passo, self)
	_scritta(Rect2(r.position + Vector2(22, 8), Vector2(r.size.x - 44, 50)), str(p.titolo), f_titolo, 36, ROSSO)
	_paragrafo(Rect2(r.position + Vector2(22, 62), Vector2(r.size.x - 44, r.size.y - 140)), str(p.testo), f_testo, 22, INCHIOSTRO)
	var pp := tut_passo
	if tut_passo == 90:
		_bottone(Rect2(r.position.x + 22, r.end.y - 70, 300, 56), "Continua a giocare", func(): tut_passo = 99, VERDE, 24)
		_bottone(Rect2(r.end.x - 230, r.end.y - 70, 208, 56), "Menu", _torna_al_menu, ROSSO, 24)
	elif bool(p.get("avanti", true)) and not tut_letti.has(tut_passo):
		_bottone(Rect2(r.end.x - 230, r.end.y - 70, 208, 56), "Ho capito", func(): tut_letti[pp] = true, VERDE, 26)
	else:
		_scritta(Rect2(r.position.x + 22, r.end.y - 66, r.size.x - 44, 48), str(p.get("attesa", "")), f_corsivo, 20, GRIGIO)

## sceglie il passo del tutorial dallo stato vero della partita
func _aggiorna_passo() -> void:
	if tut_passo >= 99:
		return
	var f: String = m.s.fase
	var t := int(m.s.turno)
	var k := int(m.s.k)
	var nuovo := tut_passo
	var letto := func(x): return tut_letti.has(x)
	if f == "scelta" and not letto.call(20):
		nuovo = 20
	elif t == 1:
		if f == "offerte":
			nuovo = 4
			for x in [0, 1, 2, 3]:
				if not letto.call(x):
					nuovo = x
					break
		elif k <= 0:
			nuovo = 5
		elif k <= 1:
			nuovo = 6
		elif k < 12:
			nuovo = 7
		else:
			nuovo = 8
	elif t == 2:
		if f == "offerte":
			nuovo = 9 if not letto.call(9) else 10
		else:
			nuovo = 11 if k < 12 else 12
	else:
		nuovo = 13 if not letto.call(13) else 90
	tut_passo = nuovo
