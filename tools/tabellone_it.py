#!/usr/bin/env python3
"""Tabellone in italiano: toglie le scritte coreane dai cartigli e ci scrive i nomi italiani,
curvati come il nastro. Uso: python3 tabellone_it.py ingresso.png uscita.webp font.ttf"""
import sys, cv2, numpy as np
from PIL import Image, ImageDraw, ImageFont

src, dst, fontp = sys.argv[1:4]
im = cv2.imread(src)
S = 2.194
B = {'PIANTAGIONE': (365, 137, 195, 88), 'TAVERNA': (757, 149, 195, 85), 'CATTEDRALE': (1131, 144, 250, 86),
     'MUNICIPIO': (262, 458, 190, 90), 'FORTEZZA': (1078, 541, 218, 70), 'MERCATO': (393, 880, 200, 82),
     'PORTO': (796, 845, 195, 85)}
for nome, (x, y, cx, cy) in B.items():
    X, Y = int(x * S), int(y * S)
    c = im[Y - 90:Y + 90, X - 200:X + 200]
    hsv = cv2.cvtColor(c, cv2.COLOR_BGR2HSV)
    nero = ((hsv[:, :, 2] < 95)).astype(np.uint8)
    m = np.zeros_like(nero)
    m[cy - 30:cy + 30, cx - 118:cx + 118] = 1
    mask = (nero & m)
    mask = cv2.dilate(mask, np.ones((7, 7), np.uint8))
    # colore del nastro: mediana dei pixel chiari vicini al testo
    zona = c[cy - 30:cy + 30, cx - 100:cx + 100].reshape(-1, 3)
    chiari = zona[cv2.cvtColor(c[cy - 30:cy + 30, cx - 100:cx + 100], cv2.COLOR_BGR2HSV).reshape(-1, 3)[:, 2] > 170]
    col = np.median(chiari, axis=0)
    out = c.copy()
    out[mask > 0] = col
    out = cv2.inpaint(out, mask, 5, cv2.INPAINT_TELEA)
    # testo italiano, curvato
    px = 50
    f = ImageFont.truetype(fontp, px)
    while f.getlength(nome) > 200 and px > 20:
        px -= 1
        f = ImageFont.truetype(fontp, px)
    w = int(f.getlength(nome)) + 20
    t = Image.new('L', (w, 90), 0)
    ImageDraw.Draw(t).text((10, 45), nome, font=f, fill=255, anchor='lm')
    t = np.array(t)
    # piega: arco verso l'alto al centro come il nastro
    curv = np.zeros_like(t)
    for xx in range(w):
        d = (xx - w / 2) / 110.0
        sh = int(round(9 * d * d))
        col_ = np.roll(t[:, xx], sh)
        curv[:, xx] = col_
    a = curv.astype(np.float32) / 255.0
    x0 = cx - w // 2; y0 = cy - 45 - 3
    reg = out[y0:y0 + 90, x0:x0 + w].astype(np.float32)
    ink = np.array([20, 28, 48], np.float32)  # inchiostro bruno scuro (BGR)
    reg = reg * (1 - a[..., None]) + ink * a[..., None]
    out[y0:y0 + 90, x0:x0 + w] = reg.astype(np.uint8)
    im[Y - 90:Y + 90, X - 200:X + 200] = out
im = cv2.resize(im, (2048, int(2048 * im.shape[0] / im.shape[1])), interpolation=cv2.INTER_AREA)
cv2.imwrite(dst, im, [cv2.IMWRITE_WEBP_QUALITY, 90])
print('ok', im.shape)
