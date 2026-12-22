"""Makes the two downloads, in builds/:
  Bay13-Game-Windows.zip     the game, set up to join our server
  Bay13-Server-Linux.tar.gz  the server, with no art or sound in it

  python tools/package.py [address:port]

Needs the standard (not .NET) Godot 4.7.2, with its export templates installed. Set GODOT_EXPORT to it if it isn't at
~/Bay13-Tools/godot. The password both use is in builds/password.txt: change it there and run this again.
"""
import io, os, secrets, shutil, subprocess, sys, tarfile, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "builds"
GODOT = os.environ.get("GODOT_EXPORT", str(Path.home() / "Bay13-Tools/godot/Godot_v4.7.2-stable_win64_console.exe"))
ADDRESS = sys.argv[1] if len(sys.argv) > 1 else "mc.sconch.cc:8442"
PORT = ADDRESS.rpartition(":")[2]

GAME_CFG = """; The server that PLAY joins.
[join]
address="{address}"
password="{password}"
"""
GAME_README = """Right click the zip
Extract all

run the .exe

Build a robot, then press N
Click PLAY
Your name is in the settings (Esc), under Player

It's team deathmatch, 6 against 6, first to 50 kills. Bots fill the gaps.
If it's full you go in a queue, and can keep building while you wait.

Hold Tab: scores
T: leave, to change your robot


IF SOMETHING GOES WRONG

Windows says it doesn't know the program: click More info, then Run anyway.
It won't let you play: your robot needs a pilot seat first.
It says the versions are different: get the newest download.
It runs badly or crashes: press Esc, click Reports, and send the file it shows. After a crash, start the game again and
wait a minute first: the file to send then has "crashed" in its name. Nothing is sent by itself.
"""
SERVER_CFG = """[server]
; UDP, not TCP
port={port}
password="{password}"
; the most people at once: 12 at most. Anyone else waits in a queue
players=12
; bots make each side up to this many: 0 for none, 6 at most
fill=6
; a team wins with this many kills, or by being ahead after this many minutes
kills=50
minutes=15
"""
SERVER_SH = """#!/bin/sh
# Runs the Bay 13 server until it's stopped with Ctrl+C. Its settings are in server.cfg.
cd "$(dirname "$0")" && exec ./bay13-server --headless "$@"
"""
SERVER_README = """BAY 13 SERVER, for 64-bit Intel/AMD Linux

1. tar xzf Bay13-Server-Linux.tar.gz
2. Let UDP port {port} through the firewall and router. It has to be UDP: a TCP rule isn't enough.
   With ufw, for example: sudo ufw allow {port}/udp
3. ./Bay13-Server/start.sh

It should say "Bay 13 server: listening on UDP port {port}", and then who joins and leaves. It needs no graphics card,
screen or sound, and it shouldn't be run as root. Ctrl+C stops it.

Port, password, bots, how many can play and what it takes to win are in server.cfg. Restart it after changing them.
To update it, stop it and unpack the new download over the top. That replaces server.cfg too.
"""

def export(preset: str, to: Path) -> None:
    shutil.rmtree(to.parent, ignore_errors=True)
    to.parent.mkdir(parents=True)
    ran = subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--export-release", preset, str(to)],
                         capture_output=True, text=True, encoding="utf8", errors="replace")
    (OUT / f"{preset}.log").write_text(ran.stdout + ran.stderr, encoding="utf8")
    if ran.returncode or not to.exists() or not to.with_suffix(".pck").exists():
        sys.exit(f"The {preset} export failed: see {OUT / (preset + '.log')}")

def main() -> None:
    OUT.mkdir(exist_ok=True)
    (OUT / ".gdignore").touch()
    kept = OUT / "password.txt"
    if not kept.exists():
        kept.write_text(secrets.token_hex(5))
    password = kept.read_text().strip()
    if set('"\\') & set(password):
        sys.exit('The password can\'t have " or \\ in it.')
    said = {"address": ADDRESS, "port": PORT, "password": password}

    game, server = OUT / "Bay13", OUT / "Bay13-Server"
    export("Game", game / "Bay13.exe")
    export("Server", server / "bay13-server")
    for folder, name, text in [(game, "server.cfg", GAME_CFG), (game, "READ ME.txt", GAME_README),
                               (server, "server.cfg", SERVER_CFG), (server, "README.txt", SERVER_README), (server, "start.sh", SERVER_SH)]:
        (folder / name).write_text(text.format(**said) if name != "start.sh" else text, encoding="utf8", newline="\n")

    with zipfile.ZipFile(OUT / "Bay13-Game-Windows.zip", "w", zipfile.ZIP_DEFLATED, compresslevel=6) as made:
        for file in sorted(game.iterdir()):
            made.write(file, f"Bay13/{file.name}")
    with tarfile.open(OUT / "Bay13-Server-Linux.tar.gz", "w:gz") as made:
        for file in sorted(server.iterdir()):
            entry = made.gettarinfo(file, f"Bay13-Server/{file.name}")
            entry.mode = 0o755 if file.name in ("bay13-server", "start.sh") else 0o644 # Windows doesn't know which can be run
            entry.uid = entry.gid = 0
            entry.uname = entry.gname = "root"
            made.addfile(entry, io.BytesIO(file.read_bytes()))
    for name in ("Bay13-Game-Windows.zip", "Bay13-Server-Linux.tar.gz"):
        print(f"{OUT / name}  {(OUT / name).stat().st_size / 1e6:.0f} MB")

main()
