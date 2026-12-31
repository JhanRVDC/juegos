"""Copia semanal de mazos públicos de Archidekt para el buscador de Reuniones Mágicas.
Uso: python3 mazos.py <salida.gz>. Solo vuelve a pedir los que han cambiado desde la última copia."""
import urllib.request, json, gzip, time, sys, os, collections, datetime
OUT = sys.argv[1]
WANT = {1: 400, 2: 500, 3: 1000, 4: 600, 5: 500}
PAUSE = 0.35
def get(u):
    for i in range(3):
        try:
            r = urllib.request.Request(u, headers={"User-Agent": "ReunionesMagicas/1.8 (copia semanal)", "Accept": "application/json"})
            return json.load(urllib.request.urlopen(r, timeout=40))
        except Exception as e:
            err = e
            time.sleep(4 * (i + 1))
    print("no se pudo", u, err)
    return None
old = {}
if os.path.exists(OUT):
    j = json.loads(gzip.open(OUT).read())
    for d in j["decks"]:
        old[d["id"]] = dict(d, _c=[(j["cards"][i], 1) for i in d["l"]] + [(j["cards"][i], q) for i, q in d["m"]], _k=[j["cards"][i] for i in d["k"]])
decks, seen, fresh = [], set(), 0
for b, n in WANT.items():
    got = pg = 0
    while got < n and pg < 40:
        pg += 1
        j = get("https://archidekt.com/api/decks/v3/?deckFormat=3&edhBracket=%d&orderBy=-viewCount&page=%d" % (b, pg))
        time.sleep(PAUSE)
        if not j or not j.get("results"):
            break
        for x in j["results"]:
            if got >= n:
                break
            if x["size"] != 100 or x["private"] or x.get("unlisted") or x.get("theorycrafted") or x["id"] in seen:
                continue
            seen.add(x["id"])
            o = old.get(x["id"])
            if o and o["u"] == x["updatedAt"]:
                k, c = o["_k"], o["_c"]
            else:
                d = get("https://archidekt.com/api/decks/%d/" % x["id"])
                time.sleep(PAUSE)
                fresh += 1
                if not d:
                    continue
                skip = {q["name"] for q in d.get("categories", []) if not q.get("includedInDeck", True)}
                k, c = [], []
                for e in d.get("cards", []):
                    cats = e.get("categories") or []
                    if e.get("deletedAt") or any(q in skip for q in cats):
                        continue
                    one = [e["card"]["oracleCard"]["name"], e["card"]["uid"]]
                    if "Commander" in cats:
                        k.append(one)
                    else:
                        c.append((one, e["quantity"]))
            if not 1 <= len(k) <= 2 or len(k) + sum(q for _, q in c) != 100:
                continue
            col = x.get("colors") or {}
            decks.append({"id": x["id"], "n": x["name"][:70], "by": (x.get("owner") or {}).get("username", ""), "v": x["viewCount"], "ci": "".join(q for q in "WUBRG" if (col.get(q) or 0) > 0), "b": b, "u": x["updatedAt"], "_k": k, "_c": c})
            got += 1
    print("bracket", b, got, flush=True)
if len(decks) < 200:
    sys.exit("muy pocos mazos: se queda la copia de antes")
# una sola edición por carta: la que más sale
use = collections.defaultdict(collections.Counter)
for d in decks:
    for o in d["_k"] + [o for o, _ in d["_c"]]:
        use[o[0]][o[1]] += 1
names = sorted(use, key=lambda n: -sum(use[n].values()))
at = {n: i for i, n in enumerate(names)}
for d in decks:
    d["k"] = [at[o[0]] for o in d.pop("_k")]
    c = d.pop("_c")
    d["l"] = sorted(at[o[0]] for o, q in c if q == 1)
    d["m"] = sorted([at[o[0]], q] for o, q in c if q > 1)
data = {"v": 1, "day": datetime.date.today().isoformat(), "cards": [[n, use[n].most_common(1)[0][0]] for n in names], "decks": decks}
with gzip.GzipFile(OUT + ".tmp", "wb", 9, mtime=0) as f:
    f.write(json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode())
os.replace(OUT + ".tmp", OUT)
print(len(decks), "mazos,", len(names), "cartas,", os.path.getsize(OUT) // 1024, "KB,", fresh, "pedidos")
