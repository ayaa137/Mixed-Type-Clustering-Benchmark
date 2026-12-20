"""Offline publication inventory, privacy and schema checks. No fitting or statistical analysis."""
import ast
import csv
import hashlib
import json
import re
from pathlib import Path

P = Path(__file__).resolve().parent
ROOT = P.parent

def require(test, name):
    if not test:
        raise SystemExit(f"Publication check failed: {name}")

def check_m10():
    """Only summary tables and known release assets belong in this supplement."""
    base = P / "M10"
    provenance = json.loads((base/"provenance.json").read_text(encoding="utf-8"))
    require(provenance["archive_sha256"]=="90d0b9d597a87208f90c25d0191dba994e8f1de8724009a232bb69d5b082af43", "M10 release")
    for rel,expected in provenance["unchanged"].items():
        f = base / rel
        require(f.resolve().is_relative_to(base) and hashlib.sha256(f.read_bytes()).hexdigest()==expected,rel)
    files = set(provenance["unchanged"]) | {"README.md","CAPTIONS.md","provenance.json","scripts/figures.py",
        "figures/01_paired_comparisons.pdf","figures/01_paired_comparisons.png"}
    actual = {f.relative_to(base).as_posix() for f in base.rglob("*") if f.is_file()}
    require(actual==files and len(files)==21,"Unexpected or missing M10 files")
    limits={"methods.csv":2,"factors.csv":28,"paired_summary.csv":15}
    for name,n in limits.items():
        with (base/"results"/name).open(encoding="utf-8",newline="") as stream:
            tab=list(csv.DictReader(stream))
        require(len(tab)==n and all(4<=int(t["datasets"])<=24 for t in tab),name)
        require(not set(tab[0])&{"partition","partition_sha256","selection","job","initialization","stream","stream_index","seed","first","second","scenario_id","fit_sha256","assignment"},name)
        for t in tab:
            if name=="paired_summary.csv":
                require(sum(int(t[k]) for k in ("gower_higher","equal","huang_higher"))==int(t["datasets"]),name)
            else:
                require(int(t["comparisons"])==10*int(t["datasets"]),name)
    require(not any(f.is_symlink() for f in base.rglob("*")), "M10 links")

def main():
    check_m10()
    allowed = (P/"ALLOWLIST.txt").read_text(encoding="utf-8").splitlines()
    require(len(allowed) == len(set(allowed)), "duplicate paths")
    sums = (P/"SHA256SUMS").read_text(encoding="utf-8").splitlines()
    require(len(sums) == len(allowed)-1, "inventory count")
    digests = {line[66:]:line[:64] for line in sums}
    require(set(digests) == set(allowed)-{"publication/SHA256SUMS"}, "inventory names")
    private = re.compile(r"(?i)(?:[a-z]:[\\/]+(?:users|documents and settings)[\\/]|/(?:home|users|mnt/data)/|(?:api_key|password|access_token)\s*=\s*['\x22][^'\x22]+|-----BEGIN [A-Z ]*PRIVATE KEY-----)")
    total = 0
    for name,h in digests.items():
        path = ROOT/name
        require(not path.is_symlink() and path.resolve().is_relative_to(ROOT) and path.is_file(), name)
        require(name in {"README.md",".gitignore"} or name.startswith("publication/"), name)
        raw = path.read_bytes()
        if path.suffix in {".py",".R",".txt"} or path.name in {".gitignore",".gitattributes"} or name=="README.md":
            raw = raw.replace(b"\r\n",b"\n")
        require(hashlib.sha256(raw).hexdigest()==h,name)
        if path.suffix in {".pdf",".png"}:
            require((name.startswith("publication/M9/joint/") and path.name.startswith(("01_associations.","02_difficulty."))) or
                    (name.startswith("publication/M10/figures/") and path.name.startswith(("01_paired_comparisons.","02_factors."))),name)
            continue
        text = raw.decode("utf-8-sig")
        require(not private.search(text),name)
        if path.suffix==".py":
            ast.parse(text,filename=name)
        if path.suffix==".csv" and name.startswith(("publication/M9/","publication/M10/")):
            with path.open(encoding="utf-8-sig",newline="") as stream:
                reader=csv.reader(stream)
                header=next(reader)
                require(not set(header)&{"dataset_id","observation_id","true_cluster","repetition","feature_sha256","label_sha256","dim_1","dim_2","cluster","m82_role"},name)
                for row in reader:
                    require(len(row)==len(header) and not any(re.search(r"v2_s\d{3}_r\d{2}",s) for s in row),name)
                    total+=1
    for rel in ("R/benchmark_generation.R","R/benchmark_clustering.R","R/full_benchmark_summary.R","config/benchmark_run_plan.csv","renv.lock","renv/activate.R","renv/settings.json",".Rprofile"):
        require((ROOT/rel).is_file(),rel)
    print(f"PASS {len(allowed)} publication paths, {total} aggregate table rows. Scientific inputs were not executed.")

if __name__=="__main__":
    main()