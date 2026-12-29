"""Turns the game's models, robots and yard into what the website loads (website/assets).
First: Godot --headless --path . --script res://tools/website_robots.gd -- <robots.json>
Then:  python tools/make_website.py <robots.json>
"""
import json, os, struct, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(HERE, "website", "assets")
TYPES = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
MANY = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
SKIN_SIZE = 512

class Glb:
	def __init__(self, name):
		raw = open(os.path.join(HERE, "parts", name), "rb").read()
		long = struct.unpack("<I", raw[12:16])[0]
		self.j = json.loads(raw[20:20 + long])
		self.bin = raw[28 + long:]
		self.meshes = {m["name"].split(".")[0]: m for m in self.j["meshes"]}

	def read(self, i):
		a = self.j["accessors"][i]
		v = self.j["bufferViews"][a["bufferView"]]
		kind, many = np.dtype(TYPES[a["componentType"]]), MANY[a["type"]]
		start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
		step = v.get("byteStride", kind.itemsize * many)
		rows = np.lib.stride_tricks.as_strided(np.frombuffer(self.bin, "u1", offset=start), (a["count"], kind.itemsize * many), (step, 1))
		return np.frombuffer(rows.tobytes(), kind).reshape(a["count"], many)

def main():
	told = json.load(open(sys.argv[1]))
	for folder in ("models", "skins"):
		os.makedirs(os.path.join(OUT, folder), exist_ok=True)
	files = [Glb(n) for n in ("slim.glb", "parts.glb", "plates.glb", "tesla4.glb")]
	models, skins = {}, set()
	for name in told["models"]:
		if name.endswith("Arcs"):
			continue # the page makes those itself
		glb = next(g for g in files if name in g.meshes)
		at, normal, uv, index, sections, so_far = [], [], [], [], [], 0
		for one in glb.meshes[name]["primitives"]:
			of = one["attributes"]
			p = glb.read(of["POSITION"]).astype(float)
			i = glb.read(one["indices"]).ravel().astype(int) if "indices" in one else np.arange(len(p))
			slot = glb.j["materials"][one["material"]]["name"].split(".")[0]
			if slot.endswith("SKIN"):
				skins.add(slot)
			sections.append([slot, sum(map(len, index)), len(i)])
			at.append(p); normal.append(glb.read(of["NORMAL"]).astype(float)); index.append(i + so_far)
			uv.append(glb.read(of["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in of else np.zeros((len(p), 2)))
			so_far += len(p)
		at, normal, uv, index = map(np.concatenate, (at, normal, uv, index))
		low, high = at.min(0), at.max(0)
		uv_low, uv_high = uv.min(0), uv.max(0)
		rows = np.zeros(len(at), [("p", "<u2", 4), ("n", "i1", 4), ("t", "<u2", 2)])
		rows["p"][:, :3] = np.rint((at - low) / np.maximum(high - low, 1e-9) * 65535)
		rows["n"][:, :3] = np.rint(normal * 127)
		rows["t"] = np.rint((uv - uv_low) / np.maximum(uv_high - uv_low, 1e-9) * 65535)
		wide = len(at) > 65535
		with open(os.path.join(OUT, "models", name + ".bin"), "wb") as to:
			to.write(rows.tobytes() + index.astype("<u4" if wide else "<u2").tobytes())
		models[name] = {"verts": len(at), "wide": wide, "low": low.round(5).tolist(), "high": high.round(5).tolist(), "uv": [*uv_low.round(6).tolist(), *uv_high.round(6).tolist()], "sections": sections}
	pictures = {"SKIN": "plasma", "GUNSKIN": "buildgun"}
	for slot in sorted(skins):
		words = slot[:-4]
		name = pictures.get(slot)
		if not name:
			for word, n in (("ONE", 1), ("TWO", 2), ("THREE", 3), ("FOUR", 4), ("FIVE", 5)):
				if words.endswith(word):
					words = words[:-len(word)] + str(n)
			name = words.lower()
		def get(what):
			im = Image.open(os.path.join(HERE, "parts", f"{name}_{what}.png"))
			return np.asarray(im.convert("RGBA" if what == "color" else "RGB").resize((SKIN_SIZE, SKIN_SIZE), Image.BOX)).astype(float)
		colour, orm = get("color"), get("orm")
		shade = 0.6 + 0.4 * orm[..., :1] / 255
		save(colour[..., :3] * shade ** (1 / 2.2), slot, 84)
		save(np.dstack([colour[..., 3], orm[..., 1], orm[..., 2]]), slot + "_more", 80) # where the robot's paint shows, roughness, metal
		save(get("normal"), slot + "_bump", 84)
	save(np.asarray(Image.open(os.path.join(HERE, "parts", "block_mask.png")).convert("RGB").resize((SKIN_SIZE, SKIN_SIZE))).astype(float), "block", 88)
	save(np.asarray(Image.open(os.path.join(HERE, "parts", "block_normal.png")).convert("RGB").resize((SKIN_SIZE, SKIN_SIZE))).astype(float), "block_bump", 90)

	names = told["models"]
	json.dump({"models": models, "arcs": told["arcs"], "paint": told["paint"]}, open(os.path.join(OUT, "models.json"), "w"), separators=(",", ":"))
	json.dump({"models": names, "turns": told["turns"], "robots": told["robots"]}, open(os.path.join(OUT, "robots.json"), "w"), separators=(",", ":"))
	json.dump({"models": names, "turns": told["turns"], "places": told["places"], "palette": told["palette"], "accented": told["accented"]}, open(os.path.join(OUT, "places.json"), "w"), separators=(",", ":"))
	for kind in told["kinds"]:
		kind["pieces"] = [[names[p[0]], *(round(v, 4) for v in p[1:])] for p in kind["pieces"]]
	json.dump({"kinds": told["kinds"], "marks": told["marks"]}, open(os.path.join(OUT, "parts.json"), "w"), separators=(",", ":"))

	high = os.path.join(HERE, "builds", "yard_height_2048.r16")
	if os.path.exists(high): # left there by Update yard.bat
		h = np.fromfile(high, "<u2").reshape(2048, 2048).astype(float).reshape(256, 8, 256, 8).mean((1, 3))
		((h - h.min()) / (h.max() - h.min()) * 65535).astype("<u2").tofile(os.path.join(OUT, "yard.bin"))
	pics = os.path.join(OUT, "img"); os.makedirs(pics, exist_ok=True)
	for name in ["core"] + [f"tech_{i}" for i in (1, 2, 3, 4, 5, "any")]:
		Image.open(os.path.join(HERE, "build", name + ".png")).save(os.path.join(pics, name + ".webp"), quality=90)
	size = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(OUT) for f in fs)
	print(f"WEBSITE {len(models)} models, {len(skins)} skins, {size / 1e6:.1f} MB")

def save(picture, name, quality):
	Image.fromarray(np.clip(picture, 0, 255).astype("u1")).save(os.path.join(OUT, "skins", name + ".webp"), quality=quality, method=4)

main()
