"""Downloads the Godot that GitHub exports the game with (.github/workflows/game.yml), and its Windows templates.

  python tools/get_godot.py <version, such as 4.7.2-stable> <folder>

GODOT_SUM and TEMPLATES_SUM in the environment are what the two downloads' SHA-512s have to be.
"""
import hashlib, os, shutil, sys, urllib.request, zipfile
from pathlib import Path

version, folder = sys.argv[1], Path(sys.argv[2]).expanduser()
templates = folder / "editor_data/export_templates" / version.replace("-", ".")
templates.mkdir(parents=True, exist_ok=True)

def get(name: str, said: str) -> Path:
    to = folder / name
    with urllib.request.urlopen(f"https://github.com/godotengine/godot/releases/download/{version}/{name}", timeout=60) as data, open(to, "wb") as out:
        shutil.copyfileobj(data, out, 1 << 20)
    with open(to, "rb") as file:
        if hashlib.file_digest(file, "sha512").hexdigest() != said:
            sys.exit(f"{name} isn't what it should be.")
    return to

def take(archive: Path, wanted: dict[str, Path]) -> None:
    with zipfile.ZipFile(archive) as files:
        for name, to in wanted.items():
            with files.open(name) as data, open(to, "wb") as out:
                shutil.copyfileobj(data, out, 1 << 20)
    archive.unlink()

take(get(f"Godot_v{version}_win64.exe.zip", os.environ["GODOT_SUM"]), {
    f"Godot_v{version}_win64.exe": folder / "godot.exe"})
take(get(f"Godot_v{version}_export_templates.tpz", os.environ["TEMPLATES_SUM"]), {
    f"templates/{name}": templates / name for name in ("version.txt", "windows_release_x86_64.exe", "windows_debug_x86_64.exe")})
(folder / "_sc_").touch() # it keeps its settings and templates here with it
print("Godot", version)
