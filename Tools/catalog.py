"""Builds the app's conference catalog (Resources/catalog.json) from the full ccf-deadlines list.
Usage: python3 -I Tools/catalog.py <allconf.yml> <GitHub tree.json> <output>"""
import json, sys, yaml
allconf, tree, out = sys.argv[1:]
paths = [x["path"][len("conference/"):] for x in json.load(open(tree))["tree"]
         if x["path"].startswith("conference/") and x["path"].count("/") == 2 and x["path"].endswith(".yml")]
FIXED = {"ACM SIGGRAPH": "CG/sig.yml", "ACM SIGGRAPH ASIA": "CG/siga.yml", "SAI": "MX/sai-computing.yml", "IFIP WG 11.9": "SC/ifip119.yml"}
# Topics: a default per source folder, then finer topics per conference (the first is the main one). Ids must match Topic in Sources/Core/Catalog.swift.
SUB = {"AI": "ml", "CG": "graphics", "DB": "data", "DS": "systems", "NW": "networks", "SC": "security", "SE": "software", "HI": "hci", "CT": "theory", "MX": "other"}
TOPICS = {}
for topics, names in {
    "vision": "AI/cvpr AI/iccv AI/eccv AI/accv AI/bmvc AI/wacv AI/cvc AI/fg AI/icpr AI/icdar AI/ijcb AI/euvip CG/prcv CG/icip",
    "vision graphics": "CG/3dv", "graphics vision": "CG/cvm",
    "nlp": "AI/acl AI/coling AI/conll AI/eacl AI/emnlp AI/ijcnlp AI/naacl AI/nlpcc", "nlp ml": "AI/colm",
    "robotics": "AI/icra AI/iros AI/rss", "robotics ml": "AI/corl",
    "speech": "CG/icassp CG/eusipco CG/ncmmsc", "speech nlp": "CG/interspeech CG/slt",
    "multimedia": "CG/mmasia CG/mmm CG/icme CG/icmr CG/dcc", "multimedia graphics": "CG/mm", "networks multimedia": "NW/mmsys NW/nossdav",
    "visualization graphics": "CG/vis CG/eurovis CG/pacificvis CG/vinci", "graphics visualization": "CG/icvrv",
    "graphics hci": "CG/vr CG/ismar HI/gi", "hci graphics": "HI/uist", "hci multimedia": "HI/icmi", "hci data": "HI/icwsm",
    "graphics ml": "CG/cog", "theory graphics": "CG/cccg CT/socg", "theory": "MX/wine",
    "bio": "MX/apbc MX/bibm MX/isbra MX/ismb MX/recomb MX/chase", "bio vision": "MX/miccai",
    "ml systems": "MX/mlsys", "ml": "MX/icic", "ml other": "MX/icaif", "other ml": "MX/smc", "systems": "MX/cloud MX/emsoft MX/rtss",
    "data": "MX/bigdata MX/sigspatial MX/www", "data ml": "DB/pkdd DB/sigkdd DB/icdm", "security ml": "SC/satml",
}.items():
    for n in names.split():
        TOPICS[n + ".yml"] = topics.split()
norm = lambda s: "".join(c for c in str(s).lower() if c.isalnum())
index = {}
for p in paths:
    sub, name = p[:-4].split("/")
    index[(sub, norm(name))] = p
rows, missing = [], []
for c in yaml.safe_load(open(allconf)):
    ids = {norm("".join(ch for ch in str(e.get("id", "")).lower() if not ch.isdigit())) for e in c["confs"]}
    keys = [norm(c["title"]), norm(c["dblp"]), *sorted(ids)]
    path = FIXED.get(c["title"]) or next((index[(c["sub"], k)] for k in keys if (c["sub"], k) in index), None)
    if not path:
        missing.append((c["sub"], c["title"], c["dblp"])); continue
    years = sorted({e["year"] for e in c["confs"]})
    gaps = [b - a for a, b in zip(years, years[1:])]
    rows.append({"name": str(c["title"]), "full": c["description"], "path": path, "topics": TOPICS.get(path, [SUB[c["sub"]]]), "period": 2 if gaps and min(gaps[-3:]) >= 2 else 1})
rows.sort(key=lambda r: r["name"].lower())
json.dump(rows, open(out, "w"), ensure_ascii=False, separators=(",", ":"))
used = [r["path"] for r in rows]
assert set(TOPICS) <= set(used), set(TOPICS) - set(used)
print(len(rows), "matched,", "missing", missing, "dups", {p for p in used if used.count(p) > 1}, "unused", sorted(set(paths) - set(used)))
print("biennial", [r["name"] for r in rows if r["period"] == 2])
