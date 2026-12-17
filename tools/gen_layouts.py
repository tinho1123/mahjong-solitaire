#!/usr/bin/env python3
"""Gera assets/layouts.json com layouts extras e valida cada um.

Regras checadas: exatamente 144 posições, nenhuma sobreposição na mesma
camada e toda peça acima da camada 0 apoiada em alguma peça logo abaixo.
Coordenadas em meias-peças (cada peça ocupa 2x2), como em layouts.gd.

Uso: python3 tools/gen_layouts.py
"""
import json
import os
import sys


def rect(s, c0, c1, r0, r1, z):
    for r in range(r0, r1 + 1):
        for c in range(c0, c1 + 1):
            s.append((c * 2, r * 2, z))


def centered(s, first_row, widths, z, center=7):
    for k, w in enumerate(widths):
        if w > 0:
            rect(s, center - w // 2, center + w // 2 - 1, first_row + k, first_row + k, z)


def muralha():
    s = []
    rect(s, 0, 15, 0, 4, 0)
    rect(s, 0, 15, 1, 3, 1)
    rect(s, 4, 11, 1, 2, 2)
    return s


def arena():
    s = []
    rect(s, 0, 11, 0, 7, 0)
    for c in range(12):
        for r in range(8):
            if c in (0, 11) or r in (0, 7):
                s.append((c * 2, r * 2, 1))
    for (c, r) in [(0, 0), (1, 0), (0, 1), (11, 0), (10, 0), (11, 1),
                   (0, 7), (1, 7), (0, 6), (11, 7), (10, 7), (11, 6)]:
        s.append((c * 2, r * 2, 2))
    return s


def ponte():
    s = []
    rect(s, 0, 4, 0, 7, 0)
    rect(s, 11, 15, 0, 7, 0)
    rect(s, 5, 10, 3, 4, 0)
    rect(s, 5, 10, 3, 4, 1)
    rect(s, 1, 4, 1, 5, 1)
    rect(s, 11, 14, 1, 5, 1)
    return s


def olho():
    s = []
    centered(s, 0, [4, 8, 10, 12, 12, 12, 12, 10, 8, 4], 0)
    centered(s, 2, [4, 6, 8, 8, 6, 4], 1)
    centered(s, 3, [4, 4, 4, 4], 2)
    return s


def ampulheta():
    s = []
    centered(s, 0, [12, 10, 8, 6, 4, 4, 6, 8, 10, 12], 0)
    centered(s, 0, [10, 8, 6, 4, 2, 2, 4, 6, 8, 10], 1)
    centered(s, 4, [2, 2], 2)
    return s


def coracao():
    s = []
    rect(s, 1, 5, 0, 0, 0)
    rect(s, 8, 12, 0, 0, 0)
    rect(s, 0, 13, 1, 3, 0)
    centered(s, 4, [12, 10, 8, 6, 4, 2], 0)
    rect(s, 2, 4, 1, 1, 1)
    rect(s, 9, 11, 1, 1, 1)
    rect(s, 2, 11, 2, 3, 1)
    centered(s, 4, [8, 6, 4, 2], 1)
    rect(s, 6, 7, 3, 4, 2)
    return s


def xadrez():
    s = []
    rect(s, 0, 11, 0, 7, 0)
    for r in range(8):
        for c in range(12):
            if (r + c) % 2 == 0:
                s.append((c * 2, r * 2, 1))
    return s


def pilares():
    s = []
    rect(s, 0, 13, 0, 5, 0)
    for c0 in (0, 3, 6, 9, 12):
        for z in (1, 2, 3):
            rect(s, c0, c0 + 1, 2, 3, z)
    return s


def zigue_zague():
    s = []
    starts = [0, 1, 2, 3, 4, 3, 2, 1, 0, 1]
    for r, c0 in enumerate(starts):
        rect(s, c0, c0 + 7, r, r, 0)
        rect(s, c0 + 1, c0 + 6, r, r, 1)
    rect(s, 6, 7, 3, 4, 2)
    return s


def plataforma():
    s = []
    rect(s, 0, 15, 0, 5, 0)
    rect(s, 2, 13, 1, 4, 1)
    return s


def triangulo():
    s = []
    centered(s, 0, [14, 12, 10, 8, 6, 4, 2], 0)
    centered(s, 0, [12, 10, 8, 6, 4, 2], 1)
    centered(s, 0, [10, 8, 6, 4, 2], 2)
    centered(s, 0, [8, 6, 2], 3)
    return s


# ---------- Evento de Natal ----------

def arvore():
    s=[]
    centered(s,0,[2,4,6,4,8,10,6,10,12,14,8,12,14,2,2],0,center=8)  # 114
    centered(s,4,[2,4,0,2,6,8,0,4,4],1,center=8)
    return s

def estrela():
    s=[]
    centered(s,0,[2,2,4,4,16,14,10,8,10,10,8,4],0,center=8)         # 92
    centered(s,4,[12,10,6,4,4,4],1,center=8)                        # 40
    centered(s,5,[4,2,2],2,center=8)                                # 8
    centered(s,6,[2,2],3,center=8)                                  # 4
    return s

def sino():
    s=[]
    centered(s,0,[2,4,6,6,6,8,8,10,12,14,2],0,center=8)            # 78
    centered(s,1,[2,4,4,4,6,6,8,10],1,center=8)                     # 44
    centered(s,3,[2,2,4,4,4],2,center=8)                            # 16
    centered(s,4,[2,2,2],3,center=8)                                # 6
    return s

def boneco():
    s=[]
    centered(s,0,[4,6,6,4,6,8,8,6,10,12,12,10],0,center=8)          # 92
    centered(s,1,[4,4,0,0,4,6,4,0,8,8,8],1,center=8)                 # 46
    centered(s,9,[2,4],2,center=8)                                  # 6
    return s

def presente():
    s=[]
    centered(s,0,[4,8,4],0,center=8)        # 16
    rect(s,2,13,3,9,0)                      # 84
    rect(s,3,12,4,7,1)                      # 40
    rect(s,7,8,4,5,2)                       # 4
    return s


LAYOUTS = {
    "muralha": ({"pt": "Muralha", "en": "Great Wall", "es": "Muralla"}, muralha),
    "arena": ({"pt": "Arena", "en": "Arena", "es": "Arena"}, arena),
    "ponte": ({"pt": "Ponte", "en": "Bridge", "es": "Puente"}, ponte),
    "olho": ({"pt": "Olho", "en": "Eye", "es": "Ojo"}, olho),
    "ampulheta": ({"pt": "Ampulheta", "en": "Hourglass", "es": "Reloj de arena"}, ampulheta),
    "coracao": ({"pt": "Coração", "en": "Heart", "es": "Corazón"}, coracao),
    "xadrez": ({"pt": "Xadrez", "en": "Checkers", "es": "Ajedrez"}, xadrez),
    "pilares": ({"pt": "Pilares", "en": "Pillars", "es": "Pilares"}, pilares),
    "zigue": ({"pt": "Zigue-zague", "en": "Zigzag", "es": "Zigzag"}, zigue_zague),
    "plataforma": ({"pt": "Plataforma", "en": "Platform", "es": "Plataforma"}, plataforma),
    "triangulo": ({"pt": "Triângulo", "en": "Triangle", "es": "Triángulo"}, triangulo),
}

def tutorial():
    s = []
    rect(s, 0, 5, 0, 2, 0)
    rect(s, 2, 3, 0, 2, 1)
    return s


## Tabuleiros de evento: ficam fora do jogo livre e dos níveis.
EVENT_LAYOUTS = {
    "arvore": ("natal", {"pt": "Árvore", "en": "Tree", "es": "Árbol"}, arvore),
    "estrela": ("natal", {"pt": "Estrela", "en": "Star", "es": "Estrella"}, estrela),
    "sino": ("natal", {"pt": "Sino", "en": "Bell", "es": "Campana"}, sino),
    "boneco": ("natal", {"pt": "Boneco de Neve", "en": "Snowman", "es": "Muñeco de Nieve"}, boneco),
    "presente": ("natal", {"pt": "Presente", "en": "Gift", "es": "Regalo"}, presente),
    "tutorial": ("guia", {"pt": "Primeira partida", "en": "First game", "es": "Primera partida"}, tutorial),
}


def validate(name, slots, expected=144):
    errors = []
    if len(slots) != expected:
        errors.append(f"{len(slots)} posições (precisa {expected})")
    if len(set(slots)) != len(slots):
        errors.append("posições repetidas")
    for i, a in enumerate(slots):
        supported = a[2] == 0
        for j, b in enumerate(slots):
            if i == j:
                continue
            overlap = abs(a[0] - b[0]) < 2 and abs(a[1] - b[1]) < 2
            if overlap and a[2] == b[2]:
                errors.append(f"sobreposição {a} {b}")
            if overlap and b[2] == a[2] - 1:
                supported = True
        if not supported:
            errors.append(f"flutuando {a}")
    return errors


def main():
    out = {}
    ok = True
    for lid, (names, fn) in LAYOUTS.items():
        slots = fn()
        errs = validate(lid, slots)
        if errs:
            ok = False
            print(f"{lid}: {errs[:4]}")
        else:
            print(f"{lid}: ok")
        out[lid] = {"name": names, "slots": [list(p) for p in slots]}
    for lid, (event, names, fn) in EVENT_LAYOUTS.items():
        slots = fn()
        errs = validate(lid, slots, 24 if event == "guia" else 144)
        if errs:
            ok = False
            print(f"{lid}: {errs[:4]}")
        else:
            print(f"{lid} ({event}): ok")
        out[lid] = {"name": names, "event": event, "slots": [list(p) for p in slots]}
    if not ok:
        sys.exit(1)
    path = os.path.join(os.path.dirname(__file__), "..", "assets", "layouts.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("salvo", os.path.normpath(path))


if __name__ == "__main__":
    main()
