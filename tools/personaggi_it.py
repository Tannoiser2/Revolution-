#!/usr/bin/env python3
"""Le 12 tessere dei personaggi in italiano, ritagliate dalla tabella originale del modulo TTS:
si tolgono le scritte coreane e si riscrivono in italiano. Uso: personaggi_it.py tabella.png cartella_uscita font_titolo font_testo"""
import sys, os, cv2, numpy as np
from PIL import Image, ImageDraw, ImageFont

src, out, ft, fx = sys.argv[1:5]
os.makedirs(out, exist_ok=True)
im = cv2.imread(src)
s = 1990 / 1400
cols = [(48, 350), (383, 686), (718, 1022), (1053, 1357)]
rows = [(45, 232), (263, 452), (485, 672)]
P = [
    ('generale', 'GENERALE', ['1 Supporto', '1 Forza', 'Influenza: Fortezza']),
    ('capitano', 'CAPITANO', ['1 Supporto', '1 Forza', 'Influenza: Porto']),
    ('locandiere', 'LOCANDIERE', ['3 Supporto', '1 Ricatto', 'Influenza: Taverna']),
    ('magistrato', 'MAGISTRATO', ['1 Supporto', '1 Ricatto', 'Influenza: Municipio']),
    ('sacerdote', 'SACERDOTE', ['6 Supporto', 'Influenza: Cattedrale']),
    ('aristocratico', 'ARISTOCRATICO', ['5 Supporto', '3 Oro', 'Influenza: Piantagione']),
    ('mercante', 'MERCANTE', ['3 Supporto', '5 Oro', 'Influenza: Mercato']),
    ('tipografo', 'TIPOGRAFO', ['10 Supporto']),
    ('furfante', 'FURFANTE', ['2 Ricatto']),
    ('spia', 'SPIA', ['Sostituisci un cubo', 'd’influenza altrui', 'con uno tuo']),
    ('speziale', 'SPEZIALE', ['Scambia due cubi', 'd’influenza qualsiasi', 'sul tabellone']),
    ('mercenario', 'MERCENARIO', ['3 Supporto', '1 Forza']),
]
W, H = 440, 272
k = 0
fogli = []
for r in rows:
    for c in cols:
        t = im[int(r[0] * s):int(r[1] * s), int(c[0] * s):int(c[1] * s)]
        t = cv2.resize(t, (W, H), interpolation=cv2.INTER_CUBIC)
        hsv = cv2.cvtColor(t, cv2.COLOR_BGR2HSV)
        testo = ((hsv[:, :, 2] > 150) & (hsv[:, :, 1] < 110)).astype(np.uint8)
        m = np.zeros_like(testo); m[30:H - 30, 40:W - 40] = 1
        testo &= m
        testo = cv2.dilate(testo, np.ones((9, 9), np.uint8))
        t = cv2.inpaint(t, testo, 9, cv2.INPAINT_TELEA)
        # un velo per uniformare il fondo dove c'era il testo
        blur = cv2.GaussianBlur(t, (0, 0), 14)
        a = cv2.GaussianBlur(m.astype(np.float32), (0, 0), 10)[..., None] * 0.85
        t = (t * (1 - a) + blur * a).astype(np.uint8)
        img = Image.fromarray(cv2.cvtColor(t, cv2.COLOR_BGR2RGB))
        img.resize((W // 2, H // 2), Image.LANCZOS).save(os.path.join(out, 'fondo_' + P[k][0] + '.webp'), quality=88)
        d = ImageDraw.Draw(img)
        nome, titolo, righe = P[k]
        px = 66
        f = ImageFont.truetype(ft, px)
        while f.getlength(titolo) > W - 90:
            px -= 2; f = ImageFont.truetype(ft, px)
        n = len(righe)
        y_t = 92 if n >= 2 else 112
        d.text((W / 2 + 2, y_t + 3), titolo, font=f, fill=(0, 0, 0), anchor='mm')
        d.text((W / 2, y_t), titolo, font=f, fill=(255, 244, 214), anchor='mm')
        fb = ImageFont.truetype(fx, 30)
        fb.set_variation_by_axes([600])
        y = y_t + 50
        for riga in righe:
            pp = 30
            while fb.getlength(riga) > W - 80:
                pp -= 1; fb = ImageFont.truetype(fx, pp); fb.set_variation_by_axes([600])
            d.text((W / 2 + 1, y + 2), riga, font=fb, fill=(0, 0, 0), anchor='mm')
            d.text((W / 2, y), riga, font=fb, fill=(250, 236, 200), anchor='mm')
            y += 36
        img.save(os.path.join(out, nome + '.webp'), quality=92)
        fogli.append(img)
        k += 1
foglio = Image.new('RGB', (W * 4, H * 3))
for i, f in enumerate(fogli):
    foglio.paste(f, ((i % 4) * W, (i // 4) * H))
foglio.save(os.path.join(out, '_foglio.jpg'), quality=80)
print('ok')
