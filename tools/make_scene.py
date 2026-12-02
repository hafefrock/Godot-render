#!/usr/bin/env python3
"""Ubah cerita jadi file adegan JSON lewat Gemini.

Pemakaian: python3 tools/make_scene.py "cerita" hasil.json
Butuh variabel GEMINI_API_KEY (opsional GEMINI_MODEL).

Bawaan: adegan 3D (dunia seperti game dengan karakter low-poly).
Awali cerita dengan "2d:" untuk adegan teks 2D yang lama, atau "3d:" untuk menegaskan 3D.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request

PROMPT_2D = """Ubah cerita berikut menjadi JSON adegan video 1280x720.
Keluarkan HANYA JSON mentah yang valid. Jangan pakai ```, jangan pakai garis miring terbalik.

Format:
{"language": "id", "background": "#101A2B",
 "items": [
  {"type":"text","text":"JUDUL","x":0,"y":200,"w":1280,"size":72,"color":"#FFFFFF","start":0.3,"end":4,"fade":0.5,"to_y":180},
  {"type":"text","text":"kalimat narasi","narrate":true,"x":80,"y":600,"w":1120,"size":52,"color":"#FFD400","fade":0.3,"to_y":585}
 ]}

Aturan:
- "language" adalah "id" atau "en", sesuai bahasa cerita.
- Item narasi (subtitle) memakai "narrate": true dan TIDAK memakai start/end. Waktunya diatur otomatis mengikuti suara.
- Satu kalimat pendek (maksimal 12 kata) per item narasi, urut sesuai cerita.
- Item judul tidak memakai narrate. Pakai start dan end tetap, maksimal 4 detik, di awal.
- Jangan menambah field lain di luar contoh.
- Bahasa teks sama dengan bahasa cerita.

Cerita:
{story}
"""

PROMPT_3D = """Ubah cerita berikut menjadi JSON adegan video 3D (dunia seperti game, karakter low-poly), 1280x720.
Keluarkan HANYA JSON mentah yang valid. Jangan pakai ```, jangan pakai garis miring terbalik.

Satuan: detik dan meter. Arah: depan = -Z, kanan = +X, atas = +Y. Tanah ada di y=0.
Kamera bawaan berada di +Z dan menghadap -Z. "face": 180 = karakter menghadap kamera, 0 = membelakangi kamera.

Struktur:
{"language": "id",
 "world": {"preset": "day", "timeline": 24},
 "props": [ ...benda... ],
 "actors": [ ...karakter... ],
 "camera": {"keys": [ ...kunci kamera... ]},
 "items": [ ...subtitle... ]}

world.preset: "day", "sunset", "night", atau "overcast". "timeline" = panjang adegan dalam detik (15 sampai 40).
Semua "t" di actors dan camera memakai skala timeline itu.

props (maksimal 60), tiap benda: {"type":..., "pos":[x,0,z], "rot": derajat, "scale": angka, "color": "#RRGGBB"}
  Jenis: tree (field "shape": "pine" untuk pinus atau "round" untuk pohon bulat), house (pintu di sisi +Z, field "wall" untuk warna dinding),
  rock, lamp, bench, bush (semak), fence (pagar, field "length" dalam meter), pond (kolam, field "radius"), flower (kelompok bunga),
  box/road/path (field "size":[lebar,tinggi,panjang]), sphere (radius), cylinder (radius,height),
  cone (radius,height), cloud (taruh tinggi, y=25 sampai 45), mountain (radius,height; taruh jauh, z=-80 sampai -110).
  Rumput dan bunga kecil di tanah ditambahkan otomatis, jadi tidak perlu dibuat sendiri.
  Untuk jalan: {"type":"road","pos":[0,0,-14],"size":[5,0.02,60]} (garis putus-putus otomatis).
  Campur pohon pinus dan bulat, tambahkan semak, pagar di depan rumah, dan satu kolam supaya dunia terlihat hidup.
  "pos" adalah titik di tanah (dasar benda). Sebar benda agar dunia terlihat hidup, tapi jangan taruh di atas karakter.

actors (1 sampai 4), tiap karakter:
  {"id":"budi","label":"Budi","color":"#E74C3C","hair":"#2B1B12","pants":"#2C3E50","skin":"#E8B98F",
   "hairstyle":"short","outfit":"tshirt",
   "keys":[{"t":0,"pos":[x,0,z],"anim":"idle","face":180,"say":"teks balon bicara"}, ...]}
  - "hairstyle": short, long, bun, spiky, ponytail, atau bald. "outfit": tshirt atau dress. "hat": "#RRGGBB" bila memakai topi (opsional).
  - Buat tiap karakter tampak berbeda: gaya rambut, warna rambut, dan pakaian tidak boleh sama semua.
  - Posisi diinterpolasi lurus antar kunci. Karakter yang berpindah posisi otomatis berjalan (anim "auto"),
    lari bila lebih dari 3,6 m/s. Jalan wajar: 1,2 sampai 2 m/s.
  - anim: auto, idle, walk, run, wave, cheer, jump, dance, sit, sad, point, talk.
  - "face": derajat, atau id karakter lain (menghadap dia). Saat bergerak, arah hadap mengikuti gerakan.
  - "say": teks pendek (maksimal 8 kata) muncul sebagai balon bicara sampai kunci berikutnya. Kosongkan "" untuk menghilangkan.
  - Beri warna baju berbeda untuk tiap karakter.

camera.keys: {"t":0,"pos":[x,y,z],"look":[x,y,z],"fov":55}
  - Kamera bergerak halus antar kunci. Tambahkan "cut":true untuk pindah mendadak.
  - Opsi lain: "follow":"id" dengan "offset":[x,y,z] (mengikuti karakter), "look_actor":"id" (menatap karakter),
    "orbit":{"target":"id","radius":8,"height":3,"angle":0,"speed":15} (berputar mengelilingi karakter).
  - Mulai dengan bidikan lebar, ganti sudut kamera tiap 3 sampai 6 detik. Jarak kamera ke karakter 4 sampai 10 m,
    tinggi kamera 1,5 sampai 3 m, supaya karakter selalu terlihat.

items: subtitle 2D. Format: {"type":"text","text":"kalimat","narrate":true,"x":80,"y":600,"w":1120,"size":48,"color":"#FFFFFF","fade":0.3}
  - Satu kalimat pendek (maksimal 12 kata) per item, urut sesuai cerita, TANPA start/end (waktu diatur otomatis mengikuti suara).
  - Gerakan dan kamera akan menyesuaikan panjang narasi, jadi susun adegan sesuai urutan kalimat.

Contoh kecil:
{"language":"id","world":{"preset":"day","timeline":12},
 "props":[{"type":"tree","pos":[-6,0,-6]},{"type":"house","pos":[8,0,-10],"color":"#C8553D"},{"type":"mountain","pos":[0,0,-95],"radius":30,"height":38}],
 "actors":[{"id":"budi","label":"Budi","color":"#E74C3C","keys":[{"t":0,"pos":[-6,0,2],"anim":"auto"},{"t":6,"pos":[2,0,2],"anim":"wave","face":180,"say":"Halo!"},{"t":12,"pos":[2,0,2],"anim":"cheer","face":180}]}],
 "camera":{"keys":[{"t":0,"pos":[0,2.5,11],"look":[-2,1.2,2],"fov":55},{"t":6,"pos":[2,1.7,7],"look_actor":"budi","fov":42}]},
 "items":[{"type":"text","text":"Budi tiba di desa.","narrate":true,"x":80,"y":600,"w":1120,"size":48,"color":"#FFFFFF","fade":0.3}]}

Aturan: bahasa teks sama dengan bahasa cerita. Jangan menambah field di luar yang dijelaskan.

Cerita:
{story}
"""

ALLOWED_TYPES = {"text", "rect", "image"}
THREE_D_KEYS = ("world", "props", "actors", "camera")
ALLOWED_PROPS = {"box", "road", "path", "sphere", "cylinder", "cone", "tree", "house",
                 "rock", "lamp", "bench", "cloud", "mountain", "bush", "fence", "pond", "flower"}
ALLOWED_HAIRSTYLES = {"short", "long", "bun", "spiky", "ponytail", "bald"}
ALLOWED_OUTFITS = {"tshirt", "dress"}
ALLOWED_SHAPES = {"pine", "round"}
ALLOWED_ANIMS = {"auto", "idle", "walk", "run", "wave", "cheer", "jump", "dance",
                 "sit", "sad", "point", "talk"}
ALLOWED_PRESETS = {"day", "sunset", "night", "overcast"}
MAX_PROPS = 120
MAX_ACTORS = 6


def call_gemini(prompt):
    key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not key:
        sys.exit("GEMINI_API_KEY belum diisi. Isi di Settings > Secrets and variables > Actions > Secrets.")
    model = os.environ.get("GEMINI_MODEL", "gemini-2.5-flash")
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    body = json.dumps({
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"responseMimeType": "application/json", "temperature": 0.4},
    }).encode("utf-8")
    req = urllib.request.Request(
        url, data=body,
        headers={"Content-Type": "application/json", "x-goog-api-key": key},
    )
    try:
        with urllib.request.urlopen(req, timeout=180) as resp:
            data = json.load(resp)
    except urllib.error.HTTPError as err:
        sys.exit(f"Gemini menolak permintaan (kode {err.code}): {err.read().decode('utf-8', 'replace')[:300]}")
    except urllib.error.URLError as err:
        sys.exit(f"Tidak bisa menghubungi Gemini: {err.reason}")
    try:
        return data["candidates"][0]["content"]["parts"][0]["text"]
    except (KeyError, IndexError, TypeError):
        sys.exit("Jawaban Gemini kosong atau tidak dikenali: " + json.dumps(data)[:300])


def clean_json(text):
    """Bersihkan sisa format dari AI, lalu ubah jadi objek Python."""
    text = text.strip()
    text = re.sub(r"^```[a-zA-Z]*\s*", "", text)
    text = re.sub(r"\s*```$", "", text)
    text = text.replace("\\[", "[").replace("\\]", "]")
    start, end = text.find("{"), text.rfind("}")
    if start == -1 or end == -1 or end < start:
        raise ValueError("Tidak ada objek JSON di jawaban AI.")
    return json.loads(text[start:end + 1])


def is_3d(scene):
    return any(k in scene for k in THREE_D_KEYS)


def check_items(items, required):
    """Periksa item teks/kotak/gambar 2D (juga dipakai sebagai subtitle di adegan 3D)."""
    if not isinstance(items, list):
        raise ValueError('Field "items" harus berupa daftar.')
    if required and not items:
        raise ValueError('Field "items" harus berupa daftar yang tidak kosong.')
    for i, item in enumerate(items, 1):
        if not isinstance(item, dict):
            raise ValueError(f"Item {i} bukan objek.")
        if item.get("type", "text") not in ALLOWED_TYPES:
            raise ValueError(f"Item {i} memakai type yang tidak dikenal: {item.get('type')}")
        if item.get("type", "text") == "text" and not str(item.get("text", "")).strip():
            raise ValueError(f"Item {i} bertipe text tapi teksnya kosong.")


# ---------------------------------------------------------------- 3D

def _num(v, default=0.0):
    try:
        return float(v)
    except (TypeError, ValueError):
        return default


def _vec(v):
    """Daftar 3 angka, atau None bila bentuknya salah."""
    if isinstance(v, (list, tuple)) and len(v) >= 3:
        try:
            return [float(v[0]), float(v[1]), float(v[2])]
        except (TypeError, ValueError):
            return None
    return None


def _clean_vecs(obj, names):
    for name in names:
        if name in obj:
            vec = _vec(obj[name])
            if vec is None:
                del obj[name]
            else:
                obj[name] = vec


def sanitize_3d(scene):
    """Rapikan adegan 3D dari AI: buang yang tidak dikenal, paksa angka dan batas."""
    world = scene.get("world") if isinstance(scene.get("world"), dict) else {}
    if world.get("preset") not in ALLOWED_PRESETS:
        world["preset"] = "day"

    props = []
    for p in scene.get("props") or []:
        if not isinstance(p, dict) or p.get("type") not in ALLOWED_PROPS:
            continue
        _clean_vecs(p, ("pos", "size"))
        if p.get("type") == "tree" and p.get("shape") not in ALLOWED_SHAPES:
            p.pop("shape", None)
        for fld in ("length", "radius", "scale"):
            if fld in p:
                p[fld] = min(80.0, max(0.05, _num(p[fld], 1.0)))
        props.append(p)
    scene["props"] = props[:MAX_PROPS]

    actors, seen = [], set()
    for a in (scene.get("actors") or [])[:MAX_ACTORS]:
        if not isinstance(a, dict):
            continue
        aid = str(a.get("id") or f"aktor{len(actors) + 1}")
        while aid in seen:
            aid += "_"
        seen.add(aid)
        a["id"] = aid
        if a.get("hairstyle") not in ALLOWED_HAIRSTYLES:
            a.pop("hairstyle", None)
        if a.get("outfit") not in ALLOWED_OUTFITS:
            a.pop("outfit", None)
        if a.get("hat") is not None and not isinstance(a.get("hat"), str):
            a.pop("hat", None)
        _clean_vecs(a, ("pos",))
        keys = []
        for k in a.get("keys") or []:
            if not isinstance(k, dict):
                continue
            k["t"] = _num(k.get("t"))
            _clean_vecs(k, ("pos",))
            if k.get("anim", "auto") not in ALLOWED_ANIMS:
                k["anim"] = "auto"
            if "say" in k:
                k["say"] = str(k["say"])[:90]
            keys.append(k)
        a["keys"] = keys
        actors.append(a)
    scene["actors"] = actors

    cam = scene.get("camera") if isinstance(scene.get("camera"), dict) else {}
    cam_keys = []
    for k in cam.get("keys") or []:
        if not isinstance(k, dict):
            continue
        k["t"] = _num(k.get("t"))
        _clean_vecs(k, ("pos", "look", "offset", "look_offset"))
        if "fov" in k:
            k["fov"] = min(100.0, max(20.0, _num(k["fov"], 60.0)))
        if "orbit" in k and not isinstance(k["orbit"], dict):
            del k["orbit"]
        cam_keys.append(k)
    if not cam_keys:
        cam_keys = [{"t": 0, "pos": [0, 2.5, 10], "look": [0, 1.2, 0], "fov": 55}]
    cam["keys"] = cam_keys
    scene["camera"] = cam

    all_t = [k["t"] for a in actors for k in a["keys"]] + [k["t"] for k in cam_keys]
    timeline = max(max(all_t, default=0.0), _num(world.get("timeline"), 0.0), 5.0)
    world["timeline"] = round(timeline, 2)
    items = scene.get("items") if isinstance(scene.get("items"), list) else []
    narrated = any(isinstance(it, dict) and it.get("narrate") for it in items)
    # Bila ada narasi, durasi video mengikuti suara dan gerakan 3D diskalakan menyesuaikan.
    world["fit"] = bool(narrated)
    scene["world"] = world
    scene["items"] = items
    scene.setdefault("duration", world["timeline"])
    return scene


def validate(scene):
    if not isinstance(scene, dict):
        raise ValueError("JSON harus berupa objek.")
    if is_3d(scene):
        scene = sanitize_3d(scene)
        check_items(scene["items"], required=False)
        if not scene["actors"] and not scene["props"]:
            raise ValueError("Adegan 3D kosong: tidak ada karakter maupun benda.")
        scene.setdefault("background", "#000000")
        return scene
    check_items(scene.get("items"), required=True)
    scene.setdefault("background", "#101A2B")
    scene.setdefault("duration", 10)
    return scene


def pick_prompt(story):
    """Pilih prompt dari awalan cerita. Bawaan: 3D."""
    low = story.lower()
    if low.startswith("2d:"):
        return PROMPT_2D, story[3:].strip()
    if low.startswith("3d:"):
        story = story[3:].strip()
    return PROMPT_3D, story


def main():
    if len(sys.argv) != 3:
        sys.exit('Pemakaian: make_scene.py "cerita" hasil.json')
    story = sys.argv[1].strip()
    if not story:
        sys.exit("Ceritanya kosong.")
    prompt, story = pick_prompt(story)
    if not story:
        sys.exit("Ceritanya kosong.")
    raw = call_gemini(prompt.replace("{story}", story))
    try:
        scene = validate(clean_json(raw))
    except ValueError as err:
        sys.exit(f"Hasil AI tidak bisa dipakai: {err}\n--- jawaban AI ---\n{raw[:1500]}")
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        json.dump(scene, f, ensure_ascii=False, indent=2)
    if is_3d(scene):
        print(f"Adegan 3D dibuat: {len(scene['actors'])} karakter, {len(scene['props'])} benda, "
              f"{len(scene['items'])} subtitle -> {sys.argv[2]}")
    else:
        print(f"Adegan dibuat: {len(scene['items'])} item -> {sys.argv[2]}")


if __name__ == "__main__":
    main()
