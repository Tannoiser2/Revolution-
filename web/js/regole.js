// Dati del gioco per la pagina dei telefoni (gli stessi di scripts/regole.gd).
export const TIPI = ['F', 'R', 'O'];
export const NOME_TIPO = { F: 'Forza', R: 'Ricatto', O: 'Oro' };
export const IMG_TIPO = { F: 'img/forza.png', R: 'img/ricatto.png', O: 'img/oro.png' };
export const PERSONAGGI = [
  { id: 'generale', nome: 'Generale', vieta: ['F'], eff: '+1 Supporto, +1 Forza', area: 'Fortezza' },
  { id: 'capitano', nome: 'Capitano', vieta: ['F'], eff: '+1 Supporto, +1 Forza', area: 'Porto' },
  { id: 'locandiere', nome: 'Locandiere', vieta: ['R'], eff: '+3 Supporto, +1 Ricatto', area: 'Taverna' },
  { id: 'magistrato', nome: 'Magistrato', vieta: ['R'], eff: '+1 Supporto, +1 Ricatto', area: 'Municipio' },
  { id: 'sacerdote', nome: 'Sacerdote', vieta: [], eff: '+6 Supporto', area: 'Cattedrale' },
  { id: 'aristocratico', nome: 'Aristocratico', vieta: [], eff: '+5 Supporto, +3 Oro', area: 'Piantagione' },
  { id: 'mercante', nome: 'Mercante', vieta: [], eff: '+3 Supporto, +5 Oro', area: 'Mercato' },
  { id: 'tipografo', nome: 'Tipografo', vieta: [], eff: '+10 Supporto', area: '' },
  { id: 'furfante', nome: 'Furfante', vieta: ['F', 'R'], eff: '+2 Ricatto', area: '' },
  { id: 'spia', nome: 'Spia', vieta: ['R'], eff: 'sostituisce un cubo altrui con uno tuo', area: '' },
  { id: 'speziale', nome: 'Speziale', vieta: ['F'], eff: 'scambia due cubi qualsiasi', area: '' },
  { id: 'mercenario', nome: 'Mercenario', vieta: ['F', 'R'], eff: '+3 Supporto, +1 Forza', area: '' },
];
export const AREE = [
  { id: 'fortezza', nome: 'Fortezza', valore: 50 },
  { id: 'porto', nome: 'Porto', valore: 40 },
  { id: 'taverna', nome: 'Taverna', valore: 20 },
  { id: 'municipio', nome: 'Municipio', valore: 45 },
  { id: 'cattedrale', nome: 'Cattedrale', valore: 35 },
  { id: 'piantagione', nome: 'Piantagione', valore: 30 },
  { id: 'mercato', nome: 'Mercato', valore: 25 },
];
export const COLORI = [
  { id: 'giallo', c: '#f3e21b' }, { id: 'rosso', c: '#e3241d' }, { id: 'viola', c: '#a64aa8' }, { id: 'rosa', c: '#ffaec9' },
];
export function confronta(a, b) {
  for (const t of TIPI) { const d = (a?.[t] || 0) - (b?.[t] || 0); if (d) return d; }
  return 0;
}
export function vuota(o) { return !o || ((o.F || 0) + (o.R || 0) + (o.O || 0)) === 0; }
export function testoOfferta(o) {
  const p = TIPI.filter((t) => (o?.[t] || 0) > 0).map((t) => `${o[t]} ${NOME_TIPO[t]}`);
  return p.length ? p.join(', ') : 'niente';
}
