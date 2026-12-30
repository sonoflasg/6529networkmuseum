import json, glob, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from family_receipt_check import check_receipt, TOPIC_OWNERSHIP
HERE = os.path.dirname(__file__)
EVID = os.path.join(HERE, "..", "evidence")
obs = {o["fixture"]: o for o in json.load(open(os.path.join(EVID, "receipt_observations.json")))}
block_logs = {o["fixture"]: o["logs"] for o in json.load(open(os.path.join(EVID, "block_logs", "same_block_work_logs.json")))}
results = []
for fam in ("face-to-face", "artificial-after-all"):
    for f in sorted(glob.glob(os.path.join(HERE, "fixtures", fam, "*.json"))):
        b = json.load(open(f))
        name = os.path.basename(f)
        works = sorted({l["address"].lower() for l in b["receipt"]["logs"] if l["topics"] and l["topics"][0] == TOPIC_OWNERSHIP})
        for w in works:
            r = check_receipt(b, w, obs[name], block_logs=block_logs[name])
            r["family"] = fam
            r["fixture"] = name
            results.append(r)
            print(fam, r["fixture"], w[-4:], r["call_path"], r["decision"], "| before", (r["owner_immediately_before"] or "")[-6:],
                  "after", (r["owner_immediately_after"] or "")[-6:], "| listed_before", r["listed_before_transfer"],
                  "| reasons:", r["reasons"], "| review:", r["review"])
json.dump(results, open(os.path.join(EVID, "checker_results.json"), "w"), indent=1)
