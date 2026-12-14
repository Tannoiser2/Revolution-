// Lo schermo segreto del giocatore di Revolution!: si entra con il QR code (o con il codice di 4 lettere),
// si preparano le offerte (si tocca il gettone, poi i personaggi), si usano la Spia e lo Speziale.
// La scheda «Città» mostra i punti, le borse di tutti, i luoghi con i cubi e il diario: si gioca anche da lontano.
import { creaRete, RADICE } from './rete.js';
import { suona, sbloccaAudio } from './suoni.js';
import { TIPI, NOME_TIPO, IMG_TIPO, PERSONAGGI, AREE, COLORI, vuota, testoOfferta } from './regole.js';

const q = new URLSearchParams(location.search);
const app = document.getElementById('app');
const MAX = 4;

let rete = null;
let codice = (q.get('s') || '').toUpperCase();
let nome = carica('revolution_nome');
let posto = -1;
let stato = null;
let scheda = 'offerta';
let errore = '';
let avviso = '';
let stacca = [];
let occupato = false;
let bozza = {};          // id -> {F,R,O}
let tipoSel = 'F';
let chiaveBozza = '';
let selCubo = null;      // Speziale: primo cubo {a, i}
let ultimoErr = 0;
let ultimoSug = 0;
let inviato = '';

function carica(k) { try { return localStorage.getItem(k) || ''; } catch (e) { return ''; } }
function salva(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* ok */ } }
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const colore = (g) => COLORI[(g?.colore ?? 0) % 4];
const bomba = (g, cls = 'bomba') => `<img class="${cls}" src="img/bomba_${colore(g).id}.png" alt="">`;

// ---------------------------------------------------------------- ingresso
function disegnaIngresso() {
  app.innerHTML = `
  <div class="logo">Revolution!</div>
  <div class="motto">Oro. Ricatto. Forza.</div>
  <div class="foglio">
    <input id="nome" class="campo" maxlength="14" placeholder="Il tuo nome" value="${esc(nome)}" autocomplete="off">
    <input id="codice" class="campo codice" maxlength="4" placeholder="CODICE" value="${esc(codice)}" autocomplete="off" autocapitalize="characters">
    <button id="entra" class="bottone verde largo">Entra al tavolo</button>
    <div class="errore">${esc(errore)}</div>
    <div class="piccolo">Il codice di 4 lettere è sul tavolo (la TV), sotto il QR code.</div>
  </div>`;
  document.getElementById('nome').addEventListener('input', (e) => { nome = e.target.value; });
  document.getElementById('codice').addEventListener('input', (e) => { codice = e.target.value.toUpperCase(); });
  document.getElementById('entra').addEventListener('click', () => entra());
}

async function entra() {
  if (occupato) return;
  sbloccaAudio();
  nome = (nome || '').trim().slice(0, 14);
  codice = (codice || '').trim().toUpperCase();
  if (!nome) { errore = 'Scrivi il tuo nome.'; return disegnaIngresso(); }
  if (codice.length !== 4) { errore = 'Scrivi il codice di 4 lettere che vedi sul tavolo.'; return disegnaIngresso(); }
  occupato = true;
  errore = '';
  salva('revolution_nome', nome);
  try {
    if (!rete) { rete = creaRete(); await rete.init(); }
    const host = await rete.get(`${RADICE}/${codice}/host`);
    if (!host) throw new Error('Stanza non trovata: controlla il codice.');
    const seats = (await rete.get(`${RADICE}/${codice}/seats`)) || {};
    let mio = -1;
    for (const [k, v] of Object.entries(seats)) if (v && v.uid === rete.uid) mio = Number(k);
    const dati = { uid: rete.uid, name: nome };
    if (mio >= 0) await rete.set(`${RADICE}/${codice}/seats/${mio}`, dati);
    else {
      for (let i = 0; i < MAX && mio < 0; i++) {
        if (seats[i]) continue;
        try { await rete.set(`${RADICE}/${codice}/seats/${i}`, dati); mio = i; } catch (e) { /* posto appena preso */ }
      }
      if (mio < 0) throw new Error('Il tavolo è pieno (al massimo 4 giocatori).');
    }
    posto = mio;
    salva('revolution_stanza', codice);
    try { const u = new URL(location.href); u.searchParams.set('s', codice); history.replaceState(null, '', u); } catch (e) { /* ok */ }
    ascolta();
    schermoAcceso();
  } catch (e) {
    errore = String(e?.message || e);
    occupato = false;
    disegnaIngresso();
    return;
  }
  occupato = false;
  disegna();
}

function ascolta() {
  for (const f of stacca) { try { f(); } catch (e) { /* ok */ } }
  stacca = [];
  let visto = false;
  stacca.push(rete.on(`${RADICE}/${codice}/seats`, (v) => {
    const posti = v || {};
    if (posti[posto]?.uid === rete.uid) visto = true;
    else if (visto) { esci(v ? 'Sei stato tolto dal tavolo.' : 'La stanza è stata chiusa.'); }
  }));
  stacca.push(rete.on(`${RADICE}/${codice}/game`, (v) => {
    let s = null;
    try { s = typeof v === 'string' ? JSON.parse(v) : v; } catch (e) { s = null; }
    const prima = stato;
    stato = s;
    avvisi(prima, s);
    disegna();
  }));
}

function esci(msg) {
  for (const f of stacca) { try { f(); } catch (e) { /* ok */ } }
  stacca = [];
  posto = -1;
  stato = null;
  errore = msg || '';
  disegnaIngresso();
}

async function lascia() {
  const c = codice, i = posto;
  salva('revolution_stanza', '');
  esci('');
  try { if (i >= 0) await rete.remove(`${RADICE}/${c}/seats/${i}`); } catch (e) { /* ok */ }
}

async function schermoAcceso() {
  try { if ('wakeLock' in navigator) await navigator.wakeLock.request('screen'); } catch (e) { /* ok */ }
}
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible' && posto >= 0) schermoAcceso(); });

// ---------------------------------------------------------------- partita
function io() { return stato?.gioc ? stato.gioc.findIndex((x) => x.s === posto) : -1; }

function devoAgire(s, me) {
  if (!s || me < 0) return false;
  if (s.fase === 'offerte') return !s.gioc[me].pronto;
  if (s.fase === 'scelta') return s.scelta?.g === me;
  return false;
}

function avvisi(prima, s) {
  if (!s) return;
  const me = io();
  const chiave = `${s.fase}:${s.turno}`;
  if (s.fase === 'offerte' && chiaveBozza !== `${s.turno}`) { chiaveBozza = `${s.turno}`; bozza = {}; tipoSel = primoTipo(s, me); inviato = ''; }
  if (s.fase !== 'scelta') selCubo = null;
  if (devoAgire(s, me) && !devoAgire(prima, me)) {
    suona('tocca'); try { navigator.vibrate?.(200); } catch (e) { /* ok */ }
    if (s.fase === 'scelta') scheda = 'offerta';
  }
  if (prima && prima.fase === 'offerte' && s.fase === 'risoluzione') suona('rivela');
  if (s.err && s.err.p === me && s.err.n !== ultimoErr) { ultimoErr = s.err.n; avviso = s.err.msg; inviato = ''; }
  if (s.sug && s.sug.p === me && s.sug.n !== ultimoSug) {
    ultimoSug = s.sug.n;
    if (s.fase === 'offerte' && s.sug.o) { bozza = JSON.parse(JSON.stringify(s.sug.o)); avviso = 'Ecco il consiglio dell’IA: puoi cambiarlo prima di confermare.'; }
    else if (s.fase === 'scelta' && s.sug.c) avviso = consiglioScelta(s, s.sug.c);
  }
  if (s.fase === 'fine' && prima?.fase !== 'fine') { suona('vittoria'); scheda = 'offerta'; }
  void chiave;
}

function primoTipo(s, me) {
  if (!s || me < 0) return 'F';
  const b = s.gioc[me].borsa;
  for (const t of TIPI) if ((b[t] || 0) > 0) return t;
  return 'O';
}

function consiglioScelta(s, c) {
  if (!c || !c.a) return 'Non c’è un colpo utile: puoi anche rinunciare.';
  const n = (a, i) => s.gioc[s.aree[a][i]]?.nome || '?';
  const na = (a) => AREE.find((x) => x.id === a)?.nome || a;
  if (s.scelta.tipo === 'spia') return `Consiglio: prendi il cubo di ${n(c.a, c.i)} in ${na(c.a)}.`;
  return `Consiglio: scambia il cubo di ${n(c.a, c.i)} in ${na(c.a)} con quello di ${n(c.b, c.j)} in ${na(c.b)}.`;
}

function invia(k, v) {
  if (!rete || posto < 0) return;
  inviato = `${stato?.fase}:${stato?.turno}:${k}`;
  avviso = '';
  rete.push(`${RADICE}/${codice}/acts`, { s: posto, k, v: JSON.stringify(v || {}) }).catch((e) => { avviso = 'Non riesco a mandare la scelta: ' + e.message; inviato = ''; disegna(); });
  suona('click');
  disegna();
}

const usati = (t) => Object.values(bozza).reduce((n, o) => n + (o[t] || 0), 0);
const restano = (g, t) => (g.borsa[t] || 0) - usati(t);

function chip(o, cls = '', col = '') {
  const pezzi = TIPI.filter((t) => (o?.[t] || 0) > 0).map((t) => `<img src="${IMG_TIPO[t]}" alt="">${o[t]}`).join(' ');
  return `<span class="chip ${cls}" ${col ? `style="background:${col}"` : ''}>${pezzi}</span>`;
}

function tessera(p, { cls = '', dentro = '', azione = '' } = {}) {
  return `<div class="tessera ${cls}" ${azione ? `data-a="${azione}"` : ''} style="background-image:url(img/personaggi/fondo_${p.id}.webp)">
    <div class="titolo">${esc(p.nome)}</div>
    <div class="eff">${esc(p.eff)}</div>
    ${p.area ? `<div class="dove">cubo: ${esc(p.area)}</div>` : ''}
    ${dentro}
  </div>`;
}

function disegna() {
  if (posto < 0) return disegnaIngresso();
  const s = stato;
  const me = io();
  let h = '';
  if (!s || s.fase === 'attesa' || me < 0) {
    h += `<div class="logo">Revolution!</div>`;
    h += `<div class="foglio"><div style="font-size:19px">Ciao <b>${esc(nome)}</b>, sei al tavolo <b>${esc(codice)}</b>.<br>Aspetta che la partita cominci sulla TV.</div>`;
    if (s?.posti?.length) h += `<div class="piccolo">Con il telefono: ${s.posti.map(esc).join(', ')}</div>`;
    h += `<button class="bottone grigio largo" id="lascia">Lascia il tavolo</button></div>`;
    app.innerHTML = h;
    document.getElementById('lascia').onclick = lascia;
    return;
  }
  const g = s.gioc[me];
  h += `<div class="testa">${bomba(g)}<span class="nome">${esc(g.nome)}</span><span class="punti">${g.punti}</span></div>`;
  h += `<div class="schede"><button data-s="offerta" class="${scheda === 'offerta' ? 'su' : ''}">${s.fase === 'offerte' ? 'Offerta' : 'Personaggi'}</button><button data-s="citta" class="${scheda === 'citta' ? 'su' : ''}">Città</button><button data-s="regole" class="${scheda === 'regole' ? 'su' : ''}">Regole</button></div>`;
  h += '<div class="corpo">';
  if (scheda === 'citta') h += vistaCitta(s, me);
  else if (scheda === 'regole') h += vistaRegole();
  else if (s.fase === 'fine') h += vistaFine(s, me);
  else if (s.fase === 'scelta' && s.scelta.g === me) h += vistaScelta(s, me);
  else if (s.fase === 'offerte') h += vistaOfferta(s, me);
  else h += vistaRisoluzione(s, me);
  h += '</div>';
  app.innerHTML = h;
  collega(s, me);
}

function vistaOfferta(s, me) {
  const g = s.gioc[me];
  let h = '';
  if (g.pronto) {
    const off = s.offerte?.[me] || bozza;
    h += `<div class="fase">Turno ${s.turno}: offerta inviata</div>`;
    const att = s.gioc.filter((x) => !x.pronto).map((x) => x.nome);
    h += `<div class="avviso">Hai fatto la tua offerta. ${att.length ? 'Si aspetta: ' + att.map(esc).join(', ') + '.' : ''}<br>Finché gli altri non sono pronti puoi ancora ritirarla e cambiarla.</div>`;
    h += '<div class="griglia">';
    PERSONAGGI.forEach((p) => {
      const o = off[p.id];
      h += tessera(p, { cls: o ? 'mia' : '', dentro: o ? `<div class="gettoni">${chip(o, 'mio')}</div>` : '' });
    });
    h += '</div>';
    h += `<div class="comandi"><button class="bottone grigio" id="ritira">Ritira e cambia</button></div>`;
    return h;
  }
  h += `<div class="fase">Turno ${s.turno}: la tua offerta segreta</div>`;
  h += '<div class="borsa">';
  for (const t of TIPI) {
    const r = restano(g, t);
    h += `<button data-t="${t}" class="${tipoSel === t ? 'su' : ''} ${r <= 0 ? 'vuoto' : ''}"><img src="${IMG_TIPO[t]}" alt="">${r}</button>`;
  }
  h += '</div>';
  if (avviso) h += `<div class="avviso">${esc(avviso)}</div>`;
  h += '<div class="griglia">';
  PERSONAGGI.forEach((p, k) => {
    const o = bozza[p.id];
    const no = p.vieta.includes(tipoSel);
    h += tessera(p, { cls: `${o ? 'mia' : ''} ${no ? 'no' : ''}`, azione: `p${k}`, dentro: o ? `<div class="gettoni" data-r="${k}">${chip(o, 'mio')}</div>` : '' });
  });
  h += '</div>';
  const tot = TIPI.reduce((n, t) => n + restano(g, t), 0);
  const att = inviato.startsWith(`offerte:${s.turno}:off`);
  h += `<div class="comandi"><button class="bottone grigio" id="azzera">Azzera</button><button class="bottone blu" id="sug">Consiglio</button>
    <button class="bottone verde grande" id="ok" ${tot > 0 || att ? 'disabled' : ''}>${att ? 'Invio...' : (tot > 0 ? `Restano ${tot}` : 'Conferma')}</button></div>`;
  return h;
}

function vistaRisoluzione(s, me) {
  const esiti = {};
  for (const e of s.esiti || []) esiti[e.id] = e;
  let h = `<div class="fase">Turno ${s.turno}: risoluzione</div>`;
  const u = s.ultimo || {};
  if (u.id) {
    const p = PERSONAGGI.find((x) => x.id === u.id);
    const testo = u.vince >= 0 ? `${p.nome}: lo vince ${s.gioc[u.vince].nome}${u.vince === me ? ' (tu!)' : ''}.` : (u.pari ? `${p.nome}: offerte pari, nessuno vince.` : `${p.nome}: nessuna offerta.`);
    h += `<div class="avviso">${esc(testo)}</div>`;
  } else if (s.fase === 'scelta') {
    h += `<div class="avviso">${esc(s.gioc[s.scelta.g].nome)} sceglie i cubi per ${s.scelta.tipo === 'spia' ? 'la Spia' : 'lo Speziale'}...</div>`;
  } else h += '<div class="avviso">Giù gli schermi! Si risolvono i personaggi in ordine.</div>';
  h += '<div class="griglia">';
  PERSONAGGI.forEach((p, k) => {
    const e = esiti[p.id];
    let dentro = '';
    if (e) {
      if (e.vince >= 0) dentro += `<img class="vincitore" src="img/bomba_${colore(s.gioc[e.vince]).id}.png" alt="">`;
      else if (e.pari) dentro += '<span class="pari">pari</span>';
    }
    const ch = [];
    s.gioc.forEach((x, i) => {
      const o = s.offerte?.[i]?.[p.id];
      if (!vuota(o)) ch.push(chip(o, e ? (e.vince === i ? 'vince' : 'perde') : '', colore(x).c));
    });
    if (ch.length) dentro += `<div class="gettoni">${ch.join('')}</div>`;
    h += tessera(p, { cls: k === s.k && s.fase === 'risoluzione' ? 'corrente' : '', dentro });
  });
  h += '</div>';
  const g = s.gioc[me];
  h += `<div class="avviso">Conquistati da te per il turno dopo: ${esc(testoOfferta(g.prossimi))}</div>`;
  return h;
}

function vistaScelta(s, me) {
  const spia = s.scelta.tipo === 'spia';
  let h = `<div class="fase">${spia ? 'La tua Spia' : 'Il tuo Speziale'}</div>`;
  h += `<div class="avviso">${spia ? 'Tocca il cubo di un altro giocatore: diventerà tuo.' : (selCubo ? 'Ora tocca il secondo cubo, in un altro luogo.' : 'Tocca il primo dei due cubi da scambiare di posto.')}</div>`;
  if (avviso) h += `<div class="avviso">${esc(avviso)}</div>`;
  h += '<div class="lista">';
  for (const a of AREE) {
    const prot = (s.bloccate || []).includes(a.id);
    h += `<div class="area"><div class="t"><span>${esc(a.nome)} (${a.valore})</span><span>${prot ? 'protetta' : ''}</span></div><div class="cubi">`;
    s.aree[a.id].forEach((o, i) => {
      if (o < 0) { h += '<span class="cubo libero"></span>'; return; }
      const ok = !prot && (!spia || o !== me);
      const sc = selCubo && selCubo.a === a.id && selCubo.i === i;
      h += `<span class="cubo ${ok ? 'tocca' : 'prot'} ${sc ? 'scelto' : ''}" style="background:${colore(s.gioc[o]).c}" ${ok ? `data-c="${a.id}:${i}"` : ''}></span>`;
    });
    h += '</div></div>';
  }
  h += '</div>';
  h += `<div class="comandi"><button class="bottone blu" id="sugs">Consiglio</button><button class="bottone grigio" id="rinuncia">Rinuncia</button></div>`;
  return h;
}

function vistaCitta(s, me) {
  let h = '<div class="lista">';
  const ord = s.gioc.map((x, i) => i).sort((a, b) => s.gioc[b].punti - s.gioc[a].punti);
  for (const i of ord) {
    const x = s.gioc[i];
    const b = s.fase === 'offerte' ? x.borsa : x.prossimi;
    const mini = TIPI.map((t) => `<span class="mini"><img src="${IMG_TIPO[t]}" alt="">${b[t] || 0}</span>`).join('');
    h += `<div class="riga">${bomba(x)}<span class="n">${esc(x.nome)}${i === me ? ' (tu)' : ''}<br><span class="piccolo">${s.fase === 'offerte' ? 'borsa' : 'vinti'}</span>${mini}</span><span class="p">${x.punti}</span></div>`;
  }
  h += '<div class="luoghi">';
  for (const a of AREE) {
    const v = s.aree[a.id];
    const conti = s.gioc.map((x, i) => v.filter((o) => o === i).length);
    const max = Math.max(...conti);
    const chi = max > 0 && conti.filter((c) => c === max).length === 1 ? conti.indexOf(max) : -1;
    h += `<div class="area piccola"><div class="t"><span>${esc(a.nome)} ${a.valore}</span></div><div class="chi">${chi >= 0 ? esc(s.gioc[chi].nome) : (max > 0 ? 'parità' : 'nessuno')}</div><div class="cubi">`;
    v.forEach((o) => { h += o < 0 ? '<span class="cubo libero"></span>' : `<span class="cubo" style="background:${colore(s.gioc[o]).c}"></span>`; });
    h += '</div></div>';
  }
  h += '</div>';
  h += '<div class="diario">' + (s.diario || []).slice(-6).reverse().map((d) => `<div>${esc(d.x)}</div>`).join('') + '</div>';
  h += `<button class="bottone grigio largo" id="lascia">Lascia il tavolo</button>`;
  h += '</div>';
  return h;
}

function vistaRegole() {
  return `<div class="lista"><div class="regole">
  <h3>Lo scopo</h3>Conquistare con offerte segrete i personaggi della città, per avere Supporto (punti), gettoni e cubi d'influenza nei sette luoghi. Quando tutte le caselle sono piene vince chi ha più Supporto.
  <h3>L'offerta</h3>Ogni turno usi <b>tutti</b> i tuoi gettoni, su al massimo <b>6</b> personaggi. Tocca il gettone in alto, poi il personaggio; tocca i gettoni sotto un personaggio per riprenderli. Tessera rossa: niente Forza. Nera: niente Ricatto. Metà e metà: solo Oro.
  <h3>Chi vince</h3>La Forza batte qualsiasi quantità di Ricatto e Oro; il Ricatto batte qualsiasi quantità di Oro. A parità di gettone più forte vince chi ne ha di più; se tutto è pari non vince nessuno. Tutti i gettoni offerti vanno persi.
  <h3>L'ordine</h3>Si risolve dal Generale al Mercenario, riga per riga. I gettoni vinti servono al turno dopo. Chi ha meno di 5 gettoni riceve Oro fino a 5.
  <h3>Spia e Speziale</h3>Spia: un cubo di un altro diventa tuo. Speziale: scambia due cubi qualsiasi in due luoghi diversi.
  <h3>La fine</h3>Quando tutte le 43 caselle sono piene: i gettoni dell'ultimo turno valgono Forza 5, Ricatto 3, Oro 1; ogni luogo dà il suo valore a chi ci ha più cubi (se c'è parità, a nessuno).
  <h3>Consigli</h3>Cerca gli affari dove gli altri non vanno; tieni d'occhio le borse degli altri; un Oro in più del solito rompe i «motori» degli avversari; non farti trascinare in una guerra a due.
  </div></div>`;
}

function vistaFine(s, me) {
  const ord = s.gioc.map((x, i) => i).sort((a, b) => s.gioc[b].punti - s.gioc[a].punti);
  const best = s.gioc[ord[0]].punti;
  const vinc = ord.filter((i) => s.gioc[i].punti === best);
  let h = `<div class="fase">La rivoluzione è compiuta!</div>`;
  h += `<div class="avviso" style="font-size:18px;text-align:center">${vinc.includes(me) ? '<b>Hai vinto!</b> ' : ''}${vinc.map((i) => esc(s.gioc[i].nome)).join(' e ')} ${vinc.length > 1 ? 'vincono' : 'vince'} con ${best} punti.</div>`;
  h += '<div class="lista"><table class="fine"><tr><th></th>' + ord.map((i) => `<th>${bomba(s.gioc[i], 'bomba" style="width:26px')}<br>${esc(s.gioc[i].nome)}</th>`).join('') + '</tr>';
  for (const a of AREE) {
    const c = s.finale?.aree?.[a.id];
    h += `<tr><td>${esc(a.nome)}</td>` + ord.map((i) => `<td>${s.aree[a.id].filter((o) => o === i).length}${c === i ? ` <b>+${a.valore}</b>` : ''}</td>`).join('') + '</tr>';
  }
  h += '<tr><td>Gettoni</td>' + ord.map((i) => `<td>+${s.finale?.gettoni?.[i] ?? 0}</td>`).join('') + '</tr>';
  h += '<tr><td><b>Totale</b></td>' + ord.map((i) => `<td><b>${s.gioc[i].punti}</b></td>`).join('') + '</tr></table></div>';
  return h;
}

function collega(s, me) {
  app.querySelectorAll('[data-s]').forEach((b) => { b.onclick = () => { scheda = b.dataset.s; avviso = ''; suona('click'); disegna(); }; });
  const l = document.getElementById('lascia');
  if (l) l.onclick = () => { if (confirm('Vuoi lasciare il tavolo? Al tuo posto giocherà l’IA.')) lascia(); };
  if (scheda !== 'offerta') return;
  const g = s.gioc[me];
  app.querySelectorAll('[data-t]').forEach((b) => { b.onclick = () => { tipoSel = b.dataset.t; avviso = ''; suona('click'); disegna(); }; });
  app.querySelectorAll('[data-r]').forEach((d) => {
    d.onclick = (ev) => {
      ev.stopPropagation();
      const p = PERSONAGGI[Number(d.dataset.r)];
      const o = bozza[p.id];
      if (!o) return;
      for (const t of [tipoSel, 'O', 'R', 'F']) if ((o[t] || 0) > 0) { o[t]--; break; }
      if (vuota(o)) delete bozza[p.id];
      suona('click'); disegna();
    };
  });
  app.querySelectorAll('[data-a]').forEach((d) => {
    d.onclick = () => {
      const p = PERSONAGGI[Number(d.dataset.a.slice(1))];
      avviso = '';
      if (p.vieta.includes(tipoSel)) { avviso = `Al ${p.nome} non si può offrire ${NOME_TIPO[tipoSel]}.`; disegna(); return; }
      if (restano(g, tipoSel) <= 0) {
        const altro = TIPI.find((t) => restano(g, t) > 0 && !p.vieta.includes(t));
        if (!altro) { avviso = 'Hai già messo tutti i gettoni: tocca quelli sotto un personaggio per riprenderli.'; disegna(); return; }
        tipoSel = altro;
      }
      if (!bozza[p.id] && Object.keys(bozza).length >= 6) { avviso = 'Al massimo 6 personaggi per turno.'; disegna(); return; }
      bozza[p.id] = bozza[p.id] || { F: 0, R: 0, O: 0 };
      bozza[p.id][tipoSel]++;
      if (restano(g, tipoSel) <= 0) tipoSel = TIPI.find((t) => restano(g, t) > 0) || tipoSel;
      suona('gettone'); disegna();
    };
  });
  const az = document.getElementById('azzera');
  if (az) az.onclick = () => { bozza = {}; tipoSel = primoTipo(s, me); suona('click'); disegna(); };
  const sg = document.getElementById('sug');
  if (sg) sg.onclick = () => invia('sug', {});
  const ok = document.getElementById('ok');
  if (ok) ok.onclick = () => invia('off', { o: bozza });
  const rt = document.getElementById('ritira');
  if (rt) rt.onclick = () => { bozza = JSON.parse(JSON.stringify(s.offerte?.[me] || bozza)); invia('rit', {}); };
  // Spia e Speziale
  app.querySelectorAll('[data-c]').forEach((c) => {
    c.onclick = () => {
      const [a, i] = c.dataset.c.split(':');
      const ii = Number(i);
      if (s.scelta.tipo === 'spia') { invia('sce', { a, i: ii }); return; }
      if (!selCubo) { selCubo = { a, i: ii }; suona('click'); disegna(); return; }
      if (selCubo.a === a && selCubo.i === ii) { selCubo = null; disegna(); return; }
      const d = { a: selCubo.a, i: selCubo.i, b: a, j: ii };
      selCubo = null;
      invia('sce', d);
    };
  });
  const sgs = document.getElementById('sugs');
  if (sgs) sgs.onclick = () => invia('sug', {});
  const rin = document.getElementById('rinuncia');
  if (rin) rin.onclick = () => invia('sce', {});
}

// ---------------------------------------------------------------- avvio
if (codice && nome) entra(); else disegnaIngresso();
