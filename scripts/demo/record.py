#!/usr/bin/env python3
"""Enregistre les démos asciinema de homelab-forge (site GitHub Pages + GIF du README).

Prérequis : asciinema 2.x, pexpect, whiptail, Docker ; agg pour les GIF (facultatif).
    python3 -m venv .venv && .venv/bin/pip install asciinema pexpect
    PATH=.venv/bin:$PATH python3 scripts/demo/record.py [--agg /chemin/agg]

Tout se passe dans un HL_ROOT jetable, services liés à 127.0.0.1 puis supprimés.
Les chemins locaux sont remplacés par /srv/homelab dans les enregistrements et le nom
de machine est forcé à « homelab » : rien de la machine qui enregistre n'apparaît
(vérifié à la fin, l'enregistrement est refusé sinon).
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import pexpect

REPO = Path(__file__).resolve().parents[2]
COLS, ROWS = 100, 30
DOWN, UP, SPACE, ENTER, BS, PGDN = "\x1b[B", "\x1b[A", " ", "\r", "\x7f", "\x1b[6~"


def env_for(root: Path, bindir: Path) -> dict:
    env = dict(os.environ)
    env.update(PATH=f"{bindir}:{env['PATH']}", HL_ROOT=str(root), TERM="xterm-256color")
    env.pop("NO_COLOR", None)
    return env


def fake_bin(tmp: Path) -> Path:
    b = tmp / "bin"
    b.mkdir()
    (b / "hostname").write_text("#!/bin/sh\necho homelab\n")
    (b / "hostname").chmod(0o755)
    (b / "homelab").symlink_to(REPO / "homelab")
    return b


def sanitize(cast: Path, root: Path, replaces=()):
    """Remplace le HL_ROOT jetable par /srv/homelab et retire l'environnement de l'en-tête."""
    lines = cast.read_text().splitlines()
    hdr = json.loads(lines[0])
    hdr.pop("env", None)
    out = [json.dumps(hdr, ensure_ascii=False)]
    for ln in lines[1:]:
        ev = json.loads(ln)
        if isinstance(ev[2], str):
            ev[2] = ev[2].replace(str(root), "/srv/homelab")
            for old, new in replaces:
                ev[2] = ev[2].replace(old, new)
        out.append(json.dumps(ev, ensure_ascii=False))
    cast.write_text("\n".join(out) + "\n")


def spawn_rec(cast: Path, cmd: str, title: str, env: dict, timeout: int):
    args = ["rec", "--overwrite", "-q", "-i", "1.5", "-t", title, "-c", cmd, str(cast)]
    return pexpect.spawn("asciinema", args, env=env, dimensions=(ROWS, COLS), encoding="utf-8", timeout=timeout)


def record_tour(out: Path, tmp: Path, bindir: Path, replaces=()) -> Path:
    root = tmp / "tour"
    cast = out / "cli-tour.cast"
    env = env_for(root, bindir)
    child = spawn_rec(cast, f"bash {REPO}/scripts/demo/cli-tour.sh", "homelab-forge — tour de la CLI", env, 600)
    child.expect(pexpect.EOF)
    child.close()
    subprocess.run(["homelab", "--yes", "disable", "--purge", "it-tools", "uptime-kuma"], env=env,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    sanitize(cast, root, replaces)
    return cast


def record_wizard(out: Path, tmp: Path, bindir: Path) -> Path:
    root = tmp / "wizard"
    cast = out / "wizard.cast"
    env = env_for(root, bindir)
    env["HL_UI"] = "whiptail"
    c = spawn_rec(cast, "homelab --dry-run wizard", "homelab-forge — assistant (homelab wizard)", env, 60)

    def key(k, pause=0.7):
        time.sleep(pause)
        c.send(k)

    def typ(text, pause=0.6):
        time.sleep(pause)
        for ch in text:
            c.send(ch)
            time.sleep(0.06)

    c.expect("Bienvenue"); key(ENTER, 3)
    c.expect("Nom de la machine"); key(ENTER, 1.2)
    c.expect("Fuseau"); key(BS * 24, 0.8); typ("Europe/Paris"); key(ENTER)
    c.expect("interfaces"); key(ENTER, 1.5)                          # tailscale (défaut)
    c.expect("Docker est toujours"); key(DOWN, 1.2); key(DOWN, 0.4); key(SPACE, 0.5); key(ENTER, 1)
    c.expect("Swap"); key(ENTER, 1)
    if c.expect(["Clé d'authentification", "Domaine public"]) == 0:  # Tailscale pas encore connecté
        key(ENTER, 1.2); c.expect("Domaine public")
    typ("exemple.org"); key(ENTER)
    c.expect("Canal"); key(DOWN, 1); key(DOWN, 0.4); key(SPACE, 0.4); key(ENTER, 0.8)   # ntfy
    c.expect("URL du sujet"); typ("https://ntfy.sh/mon-homelab"); key(ENTER)
    c.expect("Profil de"); time.sleep(1)
    for _ in range(8):                                                # → productivity
        key(DOWN, 0.2)
    key(SPACE, 0.5); key(ENTER, 1)
    c.expect("Espace pour cocher"); time.sleep(1.5)
    for _ in range(4):
        key(DOWN, 0.2)
    key(SPACE, 0.6)
    for _ in range(14):
        key(DOWN, 0.12)
    key(SPACE, 0.6)
    for _ in range(6):
        key(DOWN, 0.12)
    key(SPACE, 0.6); key(ENTER, 1.2)
    c.expect("Maintenance automatique"); key(ENTER, 1.5)
    c.expect("jours"); key(BS * 4, 0.8); typ("14"); key(ENTER)
    c.expect("exécuter maintenant"); key(ENTER, 1.5)
    c.expect("Lancer"); time.sleep(3); key(PGDN, 0.5); time.sleep(3)
    key("\t", 0.5); key(ENTER, 0.6)                                   # Tab → <Oui>, dry-run : n'exécute rien
    c.expect(pexpect.EOF, timeout=30)
    c.close()
    sanitize(cast, root)
    return cast


def check_no_leak(cast: Path, forbidden):
    text = cast.read_text()
    bad = [f for f in forbidden if f and len(f) > 2 and f in text]
    if bad:
        cast.unlink()
        sys.exit(f"Fuite détectée dans {cast.name} : {bad} — enregistrement supprimé")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", default=str(REPO / "site" / "casts"))
    ap.add_argument("--agg", help="binaire agg pour produire les GIF")
    ap.add_argument("--gif-dir", default=str(REPO / "docs" / "assets"))
    ap.add_argument("--only", choices=["tour", "wizard"])
    ap.add_argument("--replace", action="append", default=[], metavar="ANCIEN=NOUVEAU",
                    help="remplace un texte propre à ta machine (ex. point de montage) dans l'enregistrement")
    ap.add_argument("--forbid", action="append", default=[], help="texte qui ne doit pas apparaître (IP, domaine…)")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix="hl-demo-"))
    bindir = fake_bin(tmp)
    forbidden = [os.uname().nodename, str(Path.home()), os.environ.get("USER", "")] + a.forbid
    try:
        casts = []
        if a.only in (None, "wizard"):
            casts.append(record_wizard(out, tmp, bindir))
        if a.only in (None, "tour"):
            casts.append(record_tour(out, tmp, bindir, [r.split("=", 1) for r in a.replace]))
        for cst in casts:
            check_no_leak(cst, forbidden)
            print(f"✓ {cst}")
            if a.agg:
                gif = Path(a.gif_dir) / (cst.stem + ".gif")
                gif.parent.mkdir(parents=True, exist_ok=True)
                subprocess.run([a.agg, "--theme", "monokai", "--font-size", "16", "--idle-time-limit", "1.5", "--last-frame-duration", "6",
                                str(cst), str(gif)], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                print(f"✓ {gif}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
