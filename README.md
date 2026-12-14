# Revolution!

Versione digitale di *Revolution!* (Philip duBarry, Steve Jackson Games, 2009), il gioco di offerte segrete,
bluff e maggioranze per 3-4 giocatori: Oro, Ricatto e Forza per conquistare i dodici personaggi della città
e l'influenza sui sette luoghi del potere. Fatta con Godot 4.7 per la ludoteca.

- **Il tavolo** (TV, iPad o computer): a sinistra il tabellone della città con i cubi d'influenza, gli anelli di chi
  controlla ogni luogo e il percorso del Supporto con le bombe dei giocatori; a destra le schede dei giocatori (punti,
  borsa visibile a tutti: lo Spionaggio), i 12 personaggi con la striscia delle offerte sotto ognuno, i comandi e il diario.
- **I telefoni**: si inquadra il QR code (o si apre `telefono.html` e si scrive il codice di 4 lettere). Sul telefono si
  prepara l'offerta segreta (si tocca il gettone e poi i personaggi), si usano la Spia e lo Speziale toccando i cubi; la
  scheda *Città* mostra punti, borse, luoghi e diario, quindi si gioca anche da lontano con lo stesso codice.
- **Su questo schermo**: chi non ha il telefono gioca sul tavolo; con più giocatori sullo schermo una tendina nasconde
  le offerte finché il giocatore giusto non tocca «Sono io».
- **L'IA** gioca i posti vuoti (il gioco non ha un solitario), a tre livelli, con sei caratteri diversi.

Si gioca qui: **https://tannoiser2.github.io/Revolution-/**

## Le regole

Gioco base per 3-4 giocatori, con le due regole facoltative del regolamento (si scelgono nella sala d'attesa):
rimborso delle offerte perse e bonus di 10 punti (con area protetta) per chi riempie da solo un luogo.
Il regolamento completo, a pagine, è nel gioco (pulsante *Regolamento*), e c'è un **tutorial guidato**: una partita
vera contro tre IA con la spiegazione di ogni fase, calcolata su quello che succede.

Materiale: il modulo Tabletop Simulator in `Desktop/Ludoteca/Revolution!` è l'edizione coreana. Il tabellone e la
tabella dei personaggi sono stati tradotti in italiano mantenendo la grafica originale (`tools/tabellone_it.py`,
`tools/personaggi_it.py`: tolgono le scritte coreane e le riscrivono in IM Fell English SC). Testi in Libre Caslon Text.

## Come ragiona l'IA

Dai consigli dell'autore (*Winning the Revolution*, Philip duBarry) e dei giocatori esperti:
- **Valore dei luoghi**: per ogni luogo calcola in modo esatto la probabilità di controllarlo a fine partita (tutte le
  combinazioni delle caselle che mancano), quindi quanto vale un cubo in più lì, per sé e per gli altri.
- **Spia e Speziale** valgono il colpo migliore possibile in quel momento: poco all'inizio, moltissimo alla fine.
- **Gettoni**: Forza e Ricatto per le offerte del turno dopo; l'Oro poco, perché con il Mecenatismo si torna a 5.
  All'ultimo turno valgono quanto il punteggio finale (5, 3, 1).
- **Gli avversari**: simula molte volte le loro offerte probabili, in parte «furbe» (calcolate come farebbe un'IA
  veloce, perché anche gli altri cercano gli affari) e con le abitudini viste nei turni passati; poi cerca l'offerta
  che rende di più in media, spostando un gettone alla volta. Conta anche quello che prendono gli altri, soprattutto
  chi è in testa, ma senza guerre a due.
- Livelli: *Facile* (poche simulazioni, molto imprevedibile), *Normale*, *Esperto* (più simulazioni e avversari furbi).
  In 120 partite automatiche fra i tre livelli l'Esperto ha vinto il 30% delle volte, il Normale il 25%, il Facile il 19%
  (punti medi 169, 167 e 148): la differenza fra Esperto e Normale è piccola, quella con il Facile netta.

## Online

Firebase della ludoteca (progetto condiviso, radice `revolution`, regola comune): stanza in `revolution/rooms/<CODICE>`,
partita in corso salvata in `revolution/salvataggi/<uid>` (dal menu: *Riprendi la partita*). Se un telefono esce, al suo
posto gioca l'IA finché non rientra; un telefono che entra a partita iniziata prende il posto di un giocatore IA.
Sul tavolo, «Decide l'IA» sceglie per un telefono che non risponde da 45 secondi.

## Sviluppo

- `scripts/regole.gd` dati (personaggi, luoghi, caselle, percorso), `scripts/motore.gd` regole, `scripts/ia.gd` IA,
  `scripts/main.gd` tavolo, `scripts/testi.gd` regolamento e tutorial, `scripts/rete.gd` ponte con la pagina web.
- `web/` pagina dei telefoni (`telefono.html`, `js/telefono.js`), ponte con Firebase (`js/ponte.js`, `js/rete.js`).
- Prove: `godot --headless --path . -s tests/sim.gd` (partite automatiche tutte IA, con le vittorie per livello),
  `xvfb-run godot --path . -s tests/foto.gd -- prova=4 io turni=3` (schermate), `python3 tests/browser.py` (tavolo e
  due telefoni nel browser, rete di prova locale), `python3 tools/controlla_glifi.py` (nessun carattere senza glifo).
- Pubblicazione solo a richiesta: Actions → *Pubblica* → *Run workflow*, oppure un commit con `[pubblica]` nel
  messaggio. La ludoteca privata su Cloudflare prende il pacchetto da qui.
