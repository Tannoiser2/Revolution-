// Suoni sintetizzati (nessun file audio da scaricare): tamburi, campanelle, monete.
let ctx = null;
export function sbloccaAudio() {
  try {
    if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
    if (ctx.state === 'suspended') ctx.resume();
  } catch (e) { /* niente audio */ }
}
function nota(f, t0, dur, tipo = 'sine', vol = 0.2, f2 = null) {
  if (!ctx) return;
  const o = ctx.createOscillator(), g = ctx.createGain();
  o.type = tipo;
  o.frequency.setValueAtTime(f, ctx.currentTime + t0);
  if (f2) o.frequency.exponentialRampToValueAtTime(f2, ctx.currentTime + t0 + dur);
  g.gain.setValueAtTime(0.0001, ctx.currentTime + t0);
  g.gain.exponentialRampToValueAtTime(vol, ctx.currentTime + t0 + 0.01);
  g.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + t0 + dur);
  o.connect(g).connect(ctx.destination);
  o.start(ctx.currentTime + t0);
  o.stop(ctx.currentTime + t0 + dur + 0.05);
}
function rumore(t0, dur, vol = 0.3, filtro = 1200) {
  if (!ctx) return;
  const n = Math.floor(ctx.sampleRate * dur), b = ctx.createBuffer(1, n, ctx.sampleRate), d = b.getChannelData(0);
  for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 3);
  const s = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
  s.buffer = b; f.type = 'lowpass'; f.frequency.value = filtro; g.gain.value = vol;
  s.connect(f).connect(g).connect(ctx.destination);
  s.start(ctx.currentTime + t0);
}
// colpo di tamburo
function tamburo(t0, vol = 0.35) { nota(120, t0, 0.25, 'sine', vol, 45); rumore(t0, 0.12, vol * 0.4, 600); }
const SUONI = {
  click() { nota(700, 0, 0.05, 'triangle', 0.08); },
  gettone() { nota(1800, 0, 0.06, 'square', 0.05); nota(2600, 0.04, 0.12, 'triangle', 0.06); },
  entra() { nota(660, 0, 0.12, 'triangle', 0.12); nota(990, 0.1, 0.18, 'triangle', 0.1); },
  pronto() { tamburo(0, 0.25); },
  rivela() { tamburo(0); tamburo(0.18); tamburo(0.36, 0.45); rumore(0.36, 0.5, 0.15, 3000); },
  vince() { nota(1320, 0, 0.08, 'square', 0.05); nota(1760, 0.06, 0.18, 'triangle', 0.08); },
  pari() { nota(300, 0, 0.25, 'sawtooth', 0.06, 200); },
  turno() { [392, 523, 659].forEach((f, i) => nota(f, i * 0.12, 0.2, 'triangle', 0.11)); },
  tocca() { nota(880, 0, 0.12, 'sine', 0.25); nota(1320, 0.13, 0.25, 'sine', 0.25); },
  vittoria() { tamburo(0); tamburo(0.2); [523, 659, 784, 1047, 784, 1047, 1319].forEach((f, i) => nota(f, 0.4 + i * 0.15, 0.3, 'square', 0.06)); },
};
export function suona(n) { try { sbloccaAudio(); SUONI[n]?.(); } catch (e) { /* ok */ } }
