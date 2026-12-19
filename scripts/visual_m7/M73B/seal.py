from production import *
driver.resources()
ids,J,P,B=registry()
assert scan(fits,B)==240 and len(list(rows(out/"independent.csv")))==288
assert len(list(rows(out/"all_scores.csv")))==288
assert not stop.exists()
assert all(digest(out/k)==v for k,v in json.loads((out/"certified.json").read_text()).items())
assert len(list(out.glob("v*_time.json")))==20
assert sum(len([l for l in p.read_text().splitlines() if l.endswith(" starting")]) for p in out.glob("v*.log"))==240
manifest=out/"SHA256SUMS"
files=sorted(p for p in out.rglob("*") if p.is_file())
with manifest.open("x",encoding="utf8") as f:
 for p in files:f.write(digest(p)+"  "+p.relative_to(out).as_posix()+"\n")
print(len(files),digest(manifest))