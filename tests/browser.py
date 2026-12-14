#!/usr/bin/env python3
"""Prova completa nel browser: tavolo (Godot web) + due telefoni nella stessa finestra del browser
(rete di prova "locale", senza Firebase). Uso: python3 tests/browser.py [secondi]
Serve build/web (tools/costruisci_web.sh). Salva le schermate in build/foto/."""
import os, sys, time, threading, http.server, functools
from playwright.sync_api import sync_playwright

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FOTO = os.path.join(R, 'build', 'foto')
os.makedirs(FOTO, exist_ok=True)
DURATA = int(sys.argv[1]) if len(sys.argv) > 1 else 150
PORTA = 8793

class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORTA), functools.partial(H, directory=os.path.join(R, 'build', 'web')))
threading.Thread(target=srv.serve_forever, daemon=True).start()
B = f'http://127.0.0.1:{PORTA}/'
errori = []
visti = set()

with sync_playwright() as pw:
    br = pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=no-user-gesture-required'])
    ctx = br.new_context(viewport={'width': 1920, 'height': 1080})
    tv = ctx.new_page()
    tv.on('console', lambda m: errori.append('TV ' + m.text) if m.type == 'error' else None)
    tv.on('pageerror', lambda e: errori.append('TV ' + str(e)))
    tv.goto(B + 'index.html?rete=locale&auto')
    tv.wait_for_timeout(20000)
    codice = tv.evaluate('window.FR && window.FR.codice()')
    print('codice', codice, flush=True)
    tel = []
    for nome in ['Anna', 'Bruno']:
        p = ctx.new_page()
        p.set_viewport_size({'width': 390, 'height': 844})
        p.on('pageerror', lambda e, n=nome: errori.append(n + ' ' + str(e)))
        p.on('console', lambda m, n=nome: errori.append(n + ' ' + m.text) if m.type == 'error' else None)
        p.goto(B + f'telefono.html?rete=locale&s={codice}')
        p.wait_for_timeout(1500)
        if p.locator('#nome').count():
            p.fill('#nome', nome)
            p.fill('#codice', codice)
            p.click('#entra')
        p.wait_for_timeout(5000)
        tel.append(p)
    tv.wait_for_timeout(3000)
    tv.screenshot(path=os.path.join(FOTO, 'b_menu.png'))
    tel[0].screenshot(path=os.path.join(FOTO, 'b_tel_attesa.png'))
    tv.mouse.click(1660, 512)   # Inizia
    tv.wait_for_timeout(4000)
    fine = time.time() + DURATA
    n = 0
    while time.time() < fine:
        for k, p in enumerate(tel):
            try:
                if p.locator('#ok').count() and p.locator('#ok').is_enabled() is False and p.locator('#sug').count():
                    # offerta: a mano per il primo telefono (tocca gettoni e personaggi), con il consiglio per il secondo
                    if k == 0 and 'mano' not in visti:
                        visti.add('mano')
                        for i in range(8):
                            p.locator('[data-a]').nth([7, 4, 0, 11, 8, 6, 7, 4][i]).click()
                            p.wait_for_timeout(150)
                            if p.locator('#ok').is_enabled():
                                break
                        p.screenshot(path=os.path.join(FOTO, 'b_tel_offerta_a_mano.png'))
                        if not p.locator('#ok').is_enabled():
                            p.locator('#sug').click(); p.wait_for_timeout(2500)
                    else:
                        p.locator('#sug').click(); p.wait_for_timeout(2500)
                    if p.locator('#ok').count() and p.locator('#ok').is_enabled():
                        if 'offerta' not in visti:
                            visti.add('offerta'); p.screenshot(path=os.path.join(FOTO, f'b_tel{k}_offerta.png'))
                        p.locator('#ok').click()
                elif p.locator('[data-c]').count():
                    if 'scelta' not in visti:
                        visti.add('scelta'); p.screenshot(path=os.path.join(FOTO, f'b_tel{k}_scelta.png'))
                    p.locator('[data-c]').first.click()
                    p.wait_for_timeout(400)
                    if p.locator('[data-c]').count() > 1:
                        p.locator('[data-c]').last.click()
                elif p.locator('#ritira').count() and 'inviata' not in visti:
                    visti.add('inviata'); p.screenshot(path=os.path.join(FOTO, f'b_tel{k}_inviata.png'))
                elif p.locator('.tessera.corrente').count() and 'risol' not in visti:
                    visti.add('risol'); p.screenshot(path=os.path.join(FOTO, f'b_tel{k}_risoluzione.png'))
            except Exception as e:
                errori.append(f'tel{k}: {e}')
        tv.wait_for_timeout(1200)
        n += 1
        if n % 10 == 0:
            tv.screenshot(path=os.path.join(FOTO, f'b_tv_{n // 10}.png'))
    tv.screenshot(path=os.path.join(FOTO, 'b_tv_fine.png'))
    tel[1].locator('[data-s="citta"]').click()
    tel[1].wait_for_timeout(500)
    tel[1].screenshot(path=os.path.join(FOTO, 'b_tel1_citta.png'))
    tel[0].locator('[data-s="regole"]').click()
    tel[0].screenshot(path=os.path.join(FOTO, 'b_tel0_regole.png'))
    stato = tv.evaluate("localStorage.getItem('revolution_partita') || ''")
    print('stato salvato:', len(stato), 'caratteri')
    br.close()
print('viste:', sorted(visti))
print('errori:', len(errori))
for e in errori[:25]:
    print(' ', e)
