"""Lets GitHub's builds keep what Godot makes of the art when it imports it, as that takes 11 minutes and little of it changes.
import.yml makes it on main and keeps it, and game.yml and server.yml start from that.

  python tools/kept_imports.py --key
      A name for the art as it is now. The same art has the same name.
  python tools/kept_imports.py --note
      After importing: writes down what each file was made from.
  python tools/kept_imports.py --drop
      Before importing: deletes whatever wouldn't be made the same now, for Godot to make again.

Godot sees for itself when a picture or model has changed, stand-ins (tools/stand_ins.py) included. It doesn't when only how it's
imported has, or the script that does some of it, and an old one would go out to everybody.
"""
import hashlib, json, re, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MADE = ROOT / ".godot/imported"
NOTE = MADE / "made_from.json"

def art() -> dict[str, tuple[str, list[str]]]:
    """Each thing that's imported -> what decides how it comes out, and the files that makes."""
    said = subprocess.run(["git", "ls-tree", "-r", "-z", "HEAD"], cwd=ROOT, capture_output=True, check=True).stdout.decode()
    blobs = {}
    for line in said.split("\0"):
        if line:
            about, name = line.split("\t", 1)
            blobs[name] = about.split()[2]
    found = {}
    for name in blobs:
        source = name.removesuffix(".import")
        if source == name or source not in blobs:
            continue
        text = (ROOT / name).read_text(encoding="utf8")
        key = [blobs[name]]
        if not source.endswith(".png"): # those are stand-ins here
            key.append(blobs[source])
        script = re.search(r'^import_script/path="res://(.+)"', text, re.M)
        if script:
            key.append(blobs[script[1]])
        found[source] = " ".join(key), re.findall(r'"res://\.godot/imported/([^"]+)"', text)
    return found

def drop() -> None:
    noted = json.loads(NOTE.read_text(encoding="utf8")) if NOTE.exists() else {}
    fine = {NOTE.name}
    for source, (key, made) in art().items():
        if noted.get(source) == key and (ROOT / source).exists():
            for name in made:
                fine |= {name, re.sub(r"\.(\w+\.)?\w+$", ".md5", name)}
    gone = [file for file in MADE.glob("*") if file.name not in fine]
    for file in gone:
        file.unlink()
    print(f"{len(fine) - 1} imported files kept, {len(gone)} dropped")

if sys.argv[1:] == ["--key"]:
    print(hashlib.sha256(json.dumps(sorted((source, key) for source, (key, _) in art().items())).encode()).hexdigest()[:20], end="")
elif sys.argv[1:] == ["--note"]:
    NOTE.write_text(json.dumps({source: key for source, (key, _) in art().items()}, indent=1), encoding="utf8", newline="\n")
elif sys.argv[1:] == ["--drop"]:
    drop()
else:
    sys.exit(__doc__)
