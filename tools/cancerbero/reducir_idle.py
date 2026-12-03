#!/usr/bin/env python3
"""Reduce el idle del Cancerbero a pixel art del tamaño del juego.

La artista entregó 59 fotogramas de 2031×1142 (fondo transparente): un pixel art agrandado
unas 12 veces y suavizado, con bloques de tamaño irregular, así que no hay una rejilla exacta
que muestrear. Se reduce el recorte común de todos los fotogramas con un filtro de caja hasta
que el dibujo mida ALTO px (la altura del jefe en px de mundo) y el alfa se deja en 0/255,
como el resto del pixel art del juego.

Salida, en el formato de tools/export_strips.lua para que tools/build_sprite_frames.gd la
convierta en resources/sprite_frames/cancerbero.tres:
  assets/sprites/strips/cancerbero/idle.png   (tira horizontal, una celda por fotograma)
  assets/sprites/strips/cancerbero/cancerbero.json
  assets/ui/provisional/icono_cancerbero.png  (las tres cabezas del primer fotograma: trofeo
                                               PROVISIONAL de la pantalla de Continuar)

Uso (desde la raíz del proyecto; los originales están fuera de git):
  python3 -I tools/cancerbero/reducir_idle.py [carpeta_fuente]
  por defecto: fuente/nivel4/cancerbero/idle
"""
import glob
import json
import os
import sys

import numpy as np
from PIL import Image

# Altura del dibujo en px de mundo (Leonidas mide ~25; la arena va a ×2).
ALTO = 84
FPS = 24
UMBRAL_ALFA = 110
SALIDA = "assets/sprites/strips/cancerbero"
ICONO = "assets/ui/provisional/icono_cancerbero.png"


def main() -> None:
    fuente = sys.argv[1] if len(sys.argv) > 1 else "fuente/nivel4/cancerbero/idle"
    rutas = sorted(glob.glob(os.path.join(fuente, "*.png")))
    if not rutas:
        sys.exit(f"No hay PNG en {fuente}")
    fotos = [Image.open(r).convert("RGBA") for r in rutas]

    # Rectángulo común a todos los fotogramas (el idle se mueve un poco).
    x0, y0, x1, y1 = 10**9, 10**9, -1, -1
    for f in fotos:
        a = np.array(f)[..., 3] > 0
        ys, xs = np.nonzero(a)
        x0, y0 = min(x0, xs.min()), min(y0, ys.min())
        x1, y1 = max(x1, xs.max()), max(y1, ys.max())
    escala = ALTO / (y1 + 1 - y0)
    # Celda de tamaño entero; el recorte se amplía para que la escala sea la misma en x e y.
    ancho = int(np.ceil((x1 + 1 - x0) * escala)) + 2
    alto = ALTO + 1
    rx0 = (x0 + x1 + 1) / 2 - ancho / escala / 2
    caja = (rx0, y0, rx0 + ancho / escala, y0 + alto / escala)

    tira = Image.new("RGBA", (ancho * len(fotos), alto), (0, 0, 0, 0))
    for i, f in enumerate(fotos):
        r = f.resize((ancho, alto), Image.BOX, box=caja)
        a = np.array(r)
        opaco = a[..., 3] > UMBRAL_ALFA
        a[..., 3] = np.where(opaco, 255, 0)
        a[~opaco, :3] = 0
        tira.paste(Image.fromarray(a), (i * ancho, 0))

    # Pies: la fila opaca más baja del primer fotograma; el origen va en el centro de la celda.
    primera = np.array(tira.crop((0, 0, ancho, alto)))[..., 3] > 0
    pie = int(np.nonzero(primera.any(axis=1))[0].max())

    os.makedirs(SALIDA, exist_ok=True)
    tira.save(os.path.join(SALIDA, "idle.png"))
    n = len(fotos)
    manifiesto = {
        "animations": {
            "idle": {
                "duplicates": [],
                "durations_ms": [round(1000 / FPS)] * n,
                "empty_frames": [],
                "file": "idle.png",
                "foot": pie,
                "frame_count": n,
                "loop": True,
                "period": n,
                "region": [0, 0, ancho, alto],
                "unique_frames": n,
            }
        },
        "cell": {"h": alto, "w": ancho},
        "name": "cancerbero",
        "origin": {"x": ancho // 2, "y": pie},
        "side_faces": "ninguna",
        "source": "fuente/nivel4/cancerbero/idle (fuera de git)",
        "warnings": [],
    }
    with open(os.path.join(SALIDA, "cancerbero.json"), "w", encoding="utf-8") as fh:
        json.dump(manifiesto, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    # Icono: recorte de las cabezas (el alto de la fila de cabezas, todo el ancho que ocupan).
    cabezas = np.array(tira.crop((0, 0, ancho, 28)))
    cols = np.nonzero((cabezas[..., 3] > 0).any(axis=0))[0]
    filas = np.nonzero((cabezas[..., 3] > 0).any(axis=1))[0]
    Image.fromarray(cabezas).crop((int(cols.min()), int(filas.min()), int(cols.max()) + 1, 28)).save(ICONO)

    print(f"cancerbero: {n} fotogramas de {ancho}×{alto}, pies en y {pie}")


if __name__ == "__main__":
    main()
