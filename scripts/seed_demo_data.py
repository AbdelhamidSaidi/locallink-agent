import json, random, sys
inv = json.load(open(sys.argv[1]))
want = {"The Tech Billionaire Shark", "The Customer Shark", "The Numbers Shark", "The Skeptic Shark",
        "The Market Shark", "The Operator Shark", "The Legal Shark"}
for seed in range(1, 50000):
    panel = random.Random(seed).sample(inv, 7)
    if {p["name"] for p in panel} == want:
        print(seed, [p["name"] for p in panel])
        break
