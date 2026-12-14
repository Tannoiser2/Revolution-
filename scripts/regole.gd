class_name Regole
extends RefCounted
## I dati del gioco: personaggi del tabellone delle offerte, aree della città, colori, valori.
## Revolution! di Philip duBarry (Steve Jackson Games, 2009), gioco base per 3-4 giocatori.

## gettoni: F = Forza (pugno rosso), R = Ricatto (busta nera), O = Oro (moneta)
const TIPI := ["F", "R", "O"]
const NOME_TIPO := {"F": "Forza", "R": "Ricatto", "O": "Oro"}
const VALORE_FINALE := {"F": 5, "R": 3, "O": 1}
const BANCA := {"F": 12, "R": 12, "O": 32}
const INIZIALI := {"F": 1, "R": 1, "O": 3}
const CUBI := 25
const MAX_PERSONAGGI := 6

## i 12 personaggi, nell'ordine di risoluzione (righe da sinistra a destra, dall'alto in basso).
## vieta: i gettoni che non si possono offrire (rosso = niente Forza, nero = niente Ricatto, metà e metà = solo Oro)
## sup = punti Supporto, gett = gettoni guadagnati, area = dove si mette un cubo d'influenza
const PERSONAGGI := [
	{"id": "generale", "nome": "Generale", "vieta": ["F"], "sup": 1, "gett": {"F": 1}, "area": "fortezza"},
	{"id": "capitano", "nome": "Capitano", "vieta": ["F"], "sup": 1, "gett": {"F": 1}, "area": "porto"},
	{"id": "locandiere", "nome": "Locandiere", "vieta": ["R"], "sup": 3, "gett": {"R": 1}, "area": "taverna"},
	{"id": "magistrato", "nome": "Magistrato", "vieta": ["R"], "sup": 1, "gett": {"R": 1}, "area": "municipio"},
	{"id": "sacerdote", "nome": "Sacerdote", "vieta": [], "sup": 6, "gett": {}, "area": "cattedrale"},
	{"id": "aristocratico", "nome": "Aristocratico", "vieta": [], "sup": 5, "gett": {"O": 3}, "area": "piantagione"},
	{"id": "mercante", "nome": "Mercante", "vieta": [], "sup": 3, "gett": {"O": 5}, "area": "mercato"},
	{"id": "tipografo", "nome": "Tipografo", "vieta": [], "sup": 10, "gett": {}, "area": ""},
	{"id": "furfante", "nome": "Furfante", "vieta": ["F", "R"], "sup": 0, "gett": {"R": 2}, "area": ""},
	{"id": "spia", "nome": "Spia", "vieta": ["R"], "sup": 0, "gett": {}, "area": "", "speciale": "spia"},
	{"id": "speziale", "nome": "Speziale", "vieta": ["F"], "sup": 0, "gett": {}, "area": "", "speciale": "speziale"},
	{"id": "mercenario", "nome": "Mercenario", "vieta": ["F", "R"], "sup": 3, "gett": {"F": 1}, "area": ""},
]

## le 7 aree della città: valore in Supporto per chi ha più cubi a fine partita,
## caselle = posizione delle caselle d'influenza sul tabellone (0-1, rispetto all'immagine)
const AREE := [
	{"id": "fortezza", "nome": "Fortezza", "valore": 50, "caselle": [Vector2(0.7593, 0.4638), Vector2(0.7926, 0.4640), Vector2(0.7250, 0.4982), Vector2(0.7591, 0.4983), Vector2(0.7927, 0.4985), Vector2(0.8265, 0.4985), Vector2(0.7590, 0.5317), Vector2(0.7925, 0.5316)]},
	{"id": "porto", "nome": "Porto", "valore": 40, "caselle": [Vector2(0.6934, 0.6860), Vector2(0.5434, 0.7267), Vector2(0.8279, 0.7346), Vector2(0.6621, 0.7994), Vector2(0.5298, 0.8470), Vector2(0.7760, 0.8636)]},
	{"id": "taverna", "nome": "Taverna", "valore": 20, "caselle": [Vector2(0.5071, 0.1776), Vector2(0.5076, 0.2115), Vector2(0.5411, 0.1784), Vector2(0.5415, 0.2115)]},
	{"id": "municipio", "nome": "Municipio", "valore": 45, "caselle": [Vector2(0.1322, 0.4353), Vector2(0.1468, 0.4697), Vector2(0.1667, 0.4350), Vector2(0.1816, 0.4694), Vector2(0.2012, 0.4342), Vector2(0.2167, 0.4689), Vector2(0.2340, 0.4340)]},
	{"id": "cattedrale", "nome": "Cattedrale", "valore": 35, "caselle": [Vector2(0.7867, 0.2106), Vector2(0.8208, 0.1767), Vector2(0.8218, 0.2109), Vector2(0.8558, 0.2117), Vector2(0.8212, 0.2458), Vector2(0.8217, 0.2803), Vector2(0.8220, 0.3150)]},
	{"id": "piantagione", "nome": "Piantagione", "valore": 30, "caselle": [Vector2(0.1101, 0.1586), Vector2(0.1449, 0.1575), Vector2(0.1097, 0.1922), Vector2(0.1446, 0.1912), Vector2(0.1090, 0.2264), Vector2(0.1443, 0.2255)]},
	{"id": "mercato", "nome": "Mercato", "valore": 25, "caselle": [Vector2(0.1567, 0.6486), Vector2(0.1574, 0.7335), Vector2(0.2732, 0.7349), Vector2(0.1587, 0.8178), Vector2(0.2731, 0.8198)]},
]
## lato di una casella d'influenza (rispetto alla larghezza del tabellone)
const LATO := 0.0212

## percorso del Supporto: casella 0 (il punto esclamativo in alto a sinistra) ... 99
const PERCORSO := [
	Vector2(0.0391, 0.0425), Vector2(0.0840, 0.0425), Vector2(0.1139, 0.0425), Vector2(0.1432, 0.0425), Vector2(0.1742, 0.0425),
	Vector2(0.2197, 0.0425), Vector2(0.2653, 0.0425), Vector2(0.2956, 0.0425), Vector2(0.3255, 0.0425), Vector2(0.3564, 0.0425),
	Vector2(0.4020, 0.0425), Vector2(0.4486, 0.0425), Vector2(0.4801, 0.0425), Vector2(0.5111, 0.0425), Vector2(0.5420, 0.0425),
	Vector2(0.5892, 0.0425), Vector2(0.6364, 0.0425), Vector2(0.6673, 0.0425), Vector2(0.6976, 0.0425), Vector2(0.7292, 0.0425),
	Vector2(0.7747, 0.0425), Vector2(0.8203, 0.0425), Vector2(0.8512, 0.0425), Vector2(0.8822, 0.0425), Vector2(0.9115, 0.0425),
	Vector2(0.9554, 0.0425), Vector2(0.9554, 0.0874), Vector2(0.9554, 0.1173), Vector2(0.9554, 0.1466), Vector2(0.9554, 0.1775),
	Vector2(0.9554, 0.2231), Vector2(0.9554, 0.2686), Vector2(0.9554, 0.2989), Vector2(0.9554, 0.3288), Vector2(0.9554, 0.3598),
	Vector2(0.9554, 0.4053), Vector2(0.9554, 0.4519), Vector2(0.9554, 0.4834), Vector2(0.9554, 0.5143), Vector2(0.9554, 0.5453),
	Vector2(0.9554, 0.5924), Vector2(0.9554, 0.6396), Vector2(0.9554, 0.6705), Vector2(0.9554, 0.7008), Vector2(0.9554, 0.7324),
	Vector2(0.9554, 0.7779), Vector2(0.9554, 0.8235), Vector2(0.9554, 0.8544), Vector2(0.9554, 0.8853), Vector2(0.9554, 0.9146),
	Vector2(0.9554, 0.9586), Vector2(0.9105, 0.9586), Vector2(0.8805, 0.9586), Vector2(0.8512, 0.9586), Vector2(0.8203, 0.9586),
	Vector2(0.7747, 0.9586), Vector2(0.7292, 0.9586), Vector2(0.6989, 0.9586), Vector2(0.6689, 0.9586), Vector2(0.6380, 0.9586),
	Vector2(0.5924, 0.9586), Vector2(0.5459, 0.9586), Vector2(0.5143, 0.9586), Vector2(0.4834, 0.9586), Vector2(0.4525, 0.9586),
	Vector2(0.4053, 0.9586), Vector2(0.3581, 0.9586), Vector2(0.3271, 0.9586), Vector2(0.2969, 0.9586), Vector2(0.2653, 0.9586),
	Vector2(0.2197, 0.9586), Vector2(0.1742, 0.9586), Vector2(0.1432, 0.9586), Vector2(0.1123, 0.9586), Vector2(0.0830, 0.9586),
	Vector2(0.0391, 0.9586), Vector2(0.0391, 0.9136), Vector2(0.0391, 0.8837), Vector2(0.0391, 0.8544), Vector2(0.0391, 0.8235),
	Vector2(0.0391, 0.7779), Vector2(0.0391, 0.7324), Vector2(0.0391, 0.7021), Vector2(0.0391, 0.6722), Vector2(0.0391, 0.6413),
	Vector2(0.0391, 0.5957), Vector2(0.0391, 0.5492), Vector2(0.0391, 0.5176), Vector2(0.0391, 0.4867), Vector2(0.0391, 0.4558),
	Vector2(0.0391, 0.4086), Vector2(0.0391, 0.3614), Vector2(0.0391, 0.3305), Vector2(0.0391, 0.3002), Vector2(0.0391, 0.2686),
	Vector2(0.0391, 0.2231), Vector2(0.0391, 0.1775), Vector2(0.0391, 0.1466), Vector2(0.0391, 0.1157), Vector2(0.0391, 0.0864)
]

## colori dei giocatori (come i segnalini del gioco)
const COLORI := [
	{"id": "giallo", "nome": "giallo", "c": Color("f3e21b"), "scuro": Color("8a7a00")},
	{"id": "rosso", "nome": "rosso", "c": Color("e3241d"), "scuro": Color("7a0d08")},
	{"id": "viola", "nome": "viola", "c": Color("a64aa8"), "scuro": Color("4e1a50")},
	{"id": "rosa", "nome": "rosa", "c": Color("ffaec9"), "scuro": Color("a3536d")},
]

## i personaggi dell'IA: ogni carattere ha il suo stile di offerta
## tip = amore per il Tipografo, aree = peso delle aree, gett = peso dei gettoni, rischio = quanto osa, bluff = imprevedibilità
const CARATTERI := [
	{"nome": "Madame Roland", "motto": "la tessitrice di alleanze", "tip": 1.0, "aree": 1.15, "gett": 1.0, "rischio": 0.5, "bluff": 0.25},
	{"nome": "Il Cittadino Marat", "motto": "il tribuno del popolo", "tip": 1.5, "aree": 0.9, "gett": 0.9, "rischio": 0.7, "bluff": 0.3},
	{"nome": "Conte di Mirabeau", "motto": "l'oratore calcolatore", "tip": 1.0, "aree": 1.0, "gett": 1.25, "rischio": 0.4, "bluff": 0.2},
	{"nome": "Generale Lafayette", "motto": "il soldato delle due rivoluzioni", "tip": 0.8, "aree": 1.3, "gett": 1.1, "rischio": 0.8, "bluff": 0.15},
	{"nome": "Abate Sieyès", "motto": "il cospiratore paziente", "tip": 1.1, "aree": 1.1, "gett": 1.0, "rischio": 0.35, "bluff": 0.4},
	{"nome": "Fouché", "motto": "il ministro delle spie", "tip": 0.9, "aree": 1.2, "gett": 1.05, "rischio": 0.6, "bluff": 0.35},
]

static func personaggio(id: String) -> Dictionary:
	for p in PERSONAGGI:
		if p.id == id:
			return p
	return {}

static func indice(id: String) -> int:
	for k in PERSONAGGI.size():
		if PERSONAGGI[k].id == id:
			return k
	return -1

static func area(id: String) -> Dictionary:
	for a in AREE:
		if a.id == id:
			return a
	return {}

static func caselle_totali() -> int:
	var n := 0
	for a in AREE:
		n += a.caselle.size()
	return n

## confronto fra due offerte {F, R, O}: >0 se a è più forte di b, 0 se pari
static func confronta(a: Dictionary, b: Dictionary) -> int:
	for t in TIPI:
		var d := int(a.get(t, 0)) - int(b.get(t, 0))
		if d != 0:
			return d
	return 0

static func vuota(o: Dictionary) -> bool:
	return int(o.get("F", 0)) + int(o.get("R", 0)) + int(o.get("O", 0)) == 0

static func totale(o: Dictionary) -> int:
	return int(o.get("F", 0)) + int(o.get("R", 0)) + int(o.get("O", 0))

## descrizione breve di un'offerta: «1 Forza, 2 Oro»
static func testo_offerta(o: Dictionary) -> String:
	var p: Array = []
	for t in TIPI:
		var n := int(o.get(t, 0))
		if n > 0:
			p.append("%d %s" % [n, NOME_TIPO[t]])
	return "niente" if p.is_empty() else ", ".join(p)
