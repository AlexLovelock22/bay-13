"""Splits the packed game so that people only download what's changed since they last did.

  python tools/split.py <Bay13.exe, as exported> <tag> [--last game.json] [--fresh] [--launcher Bay13-Launcher.exe]
      Makes the files of a release in builds/Release, and in builds/Release/Bay13 the game's own folder with the new ones in it.
  python tools/split.py --needs <game.json>
      Which pictures have changed since that release, for git lfs pull --include. The rest can be stand-ins (tools/stand_ins.py).
  python tools/split.py --fetch <game.json> <folder>
      Downloads whatever that release has that isn't in the folder already.

Bay13.pck, the code, has everything small: scripts, shaders, scenes, settings. It's all new each time. The art, which is anything
that Git LFS keeps, goes in art-*.pck. Each release only adds what's new, and nothing's ever taken out of an old one: packs.json,
inside Bay13.pck, lists them newest first, and start.gd takes each thing from the first that has it. --fresh starts again with
everything in new ones, which drops the old copies but has to be downloaded whole.

game.json is what the release is: every file the game needs, where it's kept (often an older release), and what's in it.

Art counts as changed when its file in Git does, or how it's imported. What came out isn't compared, as importing the same picture
twice, or on another computer, needn't give the same bytes.
"""
import argparse, gzip, hashlib, json, re, shutil, struct, subprocess, sys, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "builds/Release"
FROM = "https://github.com/AlexLovelock22/bay-13/releases/download"
BIGGEST = 400_000_000 # bytes in one file of art, before it's squeezed. GitHub takes up to 2 GB, but a smaller one is less to lose
STALE = 700_000_000 # bytes of old copies, or
MANY = 30 # files of art, before it's worth starting again
HEAD = struct.Struct("<4s4IIQQ64x")

def git(*said: str, text: str | None = None) -> str:
    return subprocess.run(["git", *said], cwd=ROOT, input=text, capture_output=True, check=True, encoding="utf8").stdout

# --- What art there is, and what makes it what it is ---

class Art:
    def __init__(self) -> None:
        self.blobs = {}
        for line in git("ls-tree", "-r", "-z", "HEAD").split("\0"):
            if line:
                about, name = line.split("\t", 1)
                self.blobs[name] = about.split()[2]
        self.big = {name for name in git("lfs", "ls-files", "-n", "HEAD").splitlines()}
        self.godot = re.search(r"^  GODOT: (\S+)", (ROOT / ".github/workflows/game.yml").read_text(encoding="utf8"), re.M)[1]
        self.sources = {} # what's packed -> what it's made from
        self.keys = {}
        for name in self.big:
            about = ROOT / (name + ".import")
            key = [self.godot, self.blobs[name]]
            self.sources[name] = name
            if name + ".import" in self.blobs:
                text = about.read_text(encoding="utf8")
                key.append(self.blobs[name + ".import"])
                script = re.search(r'^import_script/path="res://(.+)"', text, re.M)
                if script:
                    key.append(self.blobs[script[1]])
                for made in re.findall(r'"res://(\.godot/imported/[^"]+)"', text):
                    self.sources[made] = name
            self.keys[name] = hashlib.sha256(" ".join(key).encode()).hexdigest()[:20]

    def key(self, packed: str) -> str | None:
        return self.keys.get(self.sources.get(packed, ""))

    def check(self, names: set[str]) -> None:
        """That these are the real files, not pointers, stand-ins or something that isn't in Git yet."""
        for name in sorted(names):
            said = re.search(r"sha256:(\w+)", git("cat-file", "blob", self.blobs[name]))[1]
            with open(ROOT / name, "rb") as file:
                if hashlib.file_digest(file, "sha256").hexdigest() != said:
                    sys.exit(f"{name} isn't what's in Git: it needs downloading, or committing.")

# --- Godot's packs ---

class Pack:
    """One that Godot made, to read from."""
    def __init__(self, path: Path) -> None:
        self.file = open(path, "rb")
        magic, *self.version, flags, self.base, at = HEAD.unpack(self.file.read(HEAD.size))
        if magic != b"GDPC" or self.version[0] != 4 or flags & ~2:
            sys.exit(f"{path} isn't the kind of pack this knows.")
        self.file.seek(at)
        self.files = {}
        for _ in range(self._number("<I")):
            name = self.file.read(self._number("<I")).rstrip(b"\0").decode()
            at, size = struct.unpack("<QQ", self.file.read(16))
            md5, flags = self.file.read(16), self._number("<I")
            if flags:
                sys.exit(f"{name} is packed in a way this doesn't know.")
            self.files[name] = (at, size, md5)

    def _number(self, how: str) -> int:
        return struct.unpack(how, self.file.read(struct.calcsize(how)))[0]

    def read(self, name: str) -> bytes:
        at, size, _ = self.files[name]
        self.file.seek(self.base + at)
        return self.file.read(size)

def write_pack(path: Path, version: list[int], names: list[str], read) -> None:
    base = 112
    with open(path, "wb") as file:
        file.write(b"\0" * base)
        listed = []
        for name in names:
            data = read(name)
            file.write(b"\0" * (-file.tell() % 32 if file.tell() > base else 0))
            listed.append((name.encode(), file.tell() - base, len(data), hashlib.md5(data).digest()))
            file.write(data)
        file.write(b"\0" * (-file.tell() % 32))
        at = file.tell()
        file.write(struct.pack("<I", len(listed)))
        for name, where, size, md5 in listed:
            name += b"\0" * (-len(name) % 4)
            file.write(struct.pack("<I", len(name)) + name + struct.pack("<QQ", where, size) + md5 + struct.pack("<I", 0))
        file.seek(0)
        file.write(HEAD.pack(b"GDPC", *version, 2, base, at))

# --- The release ---

def digest(path: Path) -> str:
    with open(path, "rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()

def newest(arts: list[dict]) -> dict:
    """What's packed -> [its key, its size], as the game will find it."""
    found = {}
    for file in reversed(arts): # they're newest first
        found.update(file["has"])
    return found

def split(exe: Path, tag: str, last: dict | None, fresh: bool, launcher: Path | None) -> None:
    protocol = int(re.search(r"^const VERSION := (\d+)", (ROOT / "net/link.gd").read_text(encoding="utf8"), re.M)[1])
    shutil.rmtree(OUT, ignore_errors=True)
    play = OUT / "Bay13"
    play.mkdir(parents=True)
    art, whole = Art(), Pack(exe.with_suffix(".pck"))
    arts = [] if fresh or not last else [file for file in last["files"] if "has" in file] # newest first

    have = newest(arts)
    keys = {name: art.key(name) for name in whole.files}
    code = [name for name in whole.files if not keys[name]]
    new = [name for name in whole.files if keys[name] and have.get(name, [""])[0] != keys[name]]
    art.check({art.sources[name] for name in new})

    parts = [[]]
    room = BIGGEST
    for name in new:
        size = whole.files[name][1]
        if parts[-1] and size > room:
            parts.append([])
            room = BIGGEST
        parts[-1].append(name)
        room -= size
    for number, names in enumerate(parts if new else [], 1):
        path = play / f"art-{tag}-{number}.pck"
        write_pack(path, whole.version, names, whole.read)
        arts.insert(0, {"name": path.name, "size": path.stat().st_size, "has": {name: [keys[name], whole.files[name][1]] for name in names}})

    listing = json.dumps({"version": tag, "packs": [[file["name"], file["size"]] for file in arts]}).encode()
    write_pack(play / "Bay13.pck", whole.version, code + ["packs.json"], lambda name: listing if name == "packs.json" else whole.read(name))
    for file in [exe, *exe.parent.glob("*.dll")]:
        shutil.copy2(file, play / file.name)

    before = {(file["name"], file["sha256"]): file for file in last["files"]} if last else {}
    files, sent = [], 0
    for path in sorted(play.glob("*"), key=lambda path: path.name):
        about = next((file for file in arts if file["name"] == path.name), {"name": path.name})
        about |= {"size": path.stat().st_size, "sha256": digest(path)}
        same = before.get((path.name, about["sha256"]))
        if same: # still where it was, so nobody needs it again
            about |= {"url": same["url"], "download": same["download"]}
        else:
            packed = OUT / (path.name + ".gz")
            with open(path, "rb") as file, open(packed, "wb") as raw, gzip.GzipFile("", "wb", 6, raw, 0) as squeezed:
                shutil.copyfileobj(file, squeezed, 1 << 20)
            about |= {"url": f"{FROM}/{tag}/{packed.name}", "download": packed.stat().st_size}
            sent += about["download"]
            print(f"{about['download'] / 1e6:8.1f} MB  {path.name}")
        if "has" not in about:
            files.append(about)
    files += arts
    release = {"version": tag, "protocol": protocol, "files": files}
    if launcher: # so that older ones know to replace themselves (launcher/Updater.cs)
        shutil.copy2(launcher, OUT / "Bay13-Launcher.exe")
        number = int(re.search(r"const int NUMBER = (\d+)", (ROOT / "launcher/Updater.cs").read_text(encoding="utf8"))[1])
        release["launcher"] = {"number": number, "url": f"{FROM}/{tag}/Bay13-Launcher.exe", "size": launcher.stat().st_size, "sha256": digest(launcher)}
    (OUT / "game.json").write_text(json.dumps(release, indent=1), encoding="utf8", newline="\n")

    # It's all there: everything that was exported is in the code, or in the art as it is now
    now = newest(arts)
    lost = [name for name in whole.files if keys[name] and now.get(name, [""])[0] != keys[name]]
    if lost:
        sys.exit(f"These have been lost: {lost}")
    everything = sum(file["download"] for file in files)
    stale = sum(file["size"] for file in arts) - sum(size for name, (_, size) in now.items() if name in whole.files)
    print(f"{sent / 1e6:8.1f} MB to update, {everything / 1e6:.0f} MB from nothing, in {len(files)} files. {len(new)} pieces of art are new")
    if last and not fresh and (stale > STALE or len(arts) > MANY):
        print(f"::notice::There's {stale / 1e6:.0f} MB of old art in {len(arts)} files. It may be time for a fresh start: see the README")

def needs(last: dict) -> None:
    art = Art()
    had = {key for key, _ in newest([file for file in last["files"] if "has" in file]).values()}
    print(",".join(name for name in sorted(art.big) if name.endswith(".png") and not name.startswith(("art/", "tools/")) and art.keys[name] not in had))

def fetch(listed: Path, folder: Path) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    for file in json.loads(listed.read_text(encoding="utf8"))["files"]:
        to = folder / file["name"]
        if to.exists() and digest(to) == file["sha256"]:
            continue
        print(f"Downloading {file['name']}: {file['download'] / 1e6:.1f} MB", flush=True)
        part = folder / (file["name"] + ".part")
        with urllib.request.urlopen(file["url"], timeout=60) as raw, gzip.GzipFile(fileobj=raw) as data, open(part, "wb") as out:
            shutil.copyfileobj(data, out, 1 << 20)
        if digest(part) != file["sha256"]:
            sys.exit(f"{file['name']} arrived damaged.")
        part.replace(to)

def main() -> None:
    said = argparse.ArgumentParser()
    said.add_argument("exe", nargs="?", type=Path)
    said.add_argument("tag", nargs="?")
    said.add_argument("--last", type=Path)
    said.add_argument("--fresh", action="store_true")
    said.add_argument("--launcher", type=Path)
    said.add_argument("--needs", type=Path)
    said.add_argument("--fetch", nargs=2, type=Path)
    said = said.parse_args()
    if said.fetch:
        fetch(*said.fetch)
    elif said.needs:
        needs(json.loads(said.needs.read_text(encoding="utf8")))
    elif said.exe and said.tag:
        split(said.exe, said.tag, json.loads(said.last.read_text(encoding="utf8")) if said.last else None, said.fresh, said.launcher)
    else:
        sys.exit(__doc__)

main()
