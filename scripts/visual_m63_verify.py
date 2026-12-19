"""Supplementary Part A checks derived from the accepted independent pilot verifier."""
from pathlib import Path
import math,csv,hashlib,sys,json,statistics,itertools
if not __debug__:raise RuntimeError("Assertions required")
root=Path(sys.argv[1]).resolve()
assert root.parent==Path("..").resolve() and root.name.startswith("VisualSupplement-A-")
plan=json.loads((root/"plan.json").read_text())
assert set(plan)=={'v2_s219_r01','v2_s001_r05','v2_s187_r07'} and len(list(root.glob("*.done")))==3
def read(p):
    with p.open() as f: yield from csv.DictReader(f)
def check(x,y):
    assert (x=="NA" and y is None) or abs(float(x)-y)<1e-10,(x,y)
def sha(p):
    with p.open("rb") as f:return hashlib.file_digest(f,"sha256").hexdigest()
def mean(a):return statistics.mean(a) if a else None
# Isolated Part A checkpoint fixtures. Never modify originals.
import subprocess,os
def seal(folder):
    expected={"clusters.csv","supervised.csv","unsupervised.csv"}
    expected.update(f"{p}_{g}_{m}.csv" for p in ("points","labels") for g in ("gower","rms","unordered") for m in ("famd","umap"))
    if not folder.is_dir() or {p.name for p in folder.iterdir()}!=expected:
        raise ValueError("incomplete")
    return {f:sha(folder/f) for f in sorted(expected)}
def verify(folder,token):
    if not token.is_file():return "unsealed"
    try: actual=seal(folder)
    except ValueError:return "incomplete"
    return "valid" if json.loads(token.read_text())==actual else "corrupted"
if len(sys.argv)>2:
    print(os.getpid(),verify(root/sys.argv[2],root/sys.argv[3]))
    sys.exit(0)
keys=["dataset_id","reference","method","condition","k"]
def key(r):return tuple(r[k] for k in keys)
totals=[]
labels=[]
for id,row in plan.items():
    n=int(row["n"])
    path=root/id
    inp=root/"inputs"/id
    for f,h in zip(("features","labels","famd","umap"),("feature","label","famd_coordinate","umap_coordinate")):
        assert sha(inp/(f+".csv"))==row[h+"_sha256"]
    y=[int(r["true_cluster"]) for r in read(inp/"labels.csv")]
    assert [y.count(i+1) for i in range(int(row["K"]))]==json.loads(row["counts"])
    X=list(read(inp/"features.csv"))
    assert len(X)==len(y)==n
    active={c for c in X[0] if len({r[c] for r in X})>1}
    num=[float(r["numeric_1"]) for r in X]
    span=max(num)-min(num)
    def distance(i,j,g):
        d=[abs(num[i]-num[j])/span]
        for c in sorted(active-{"numeric_1"}):
            a,b=X[i][c],X[j][c]
            d.append(abs(int(a[-1])-int(b[-1]))/7 if c.startswith("ordinal") and g=="rms" else int(a!=b))
        return sum(t*t for t in d)/len(d)
    u=list(read(path/"unsupervised.csv"))
    s=list(read(path/"supervised.csv"))
    clusters=list(read(path/"clusters.csv"))
    assert len(u)==len(s)==len(set(map(key,u)))==36 and list(map(key,u))==list(map(key,s))
    assert len(clusters)==36*int(row["K"])
    for g,m in itertools.product(("gower","rms","unordered"),("famd","umap")):
        xy=[(float(r["dim_1"]),float(r["dim_2"])) for r in read(inp/(m+".csv"))]
        points=read(path/("points_"+g+"_"+m+".csv"))
        lab=read(path/("labels_"+g+"_"+m+".csv"))
        examples={}
        for i in (0,n//2,n-1):
            js=[j for j in range(n) if j!=i]
            A=sorted(js,key=lambda j:distance(i,j,g)) if g!="gower" else []
            B=sorted(js,key=lambda j:math.dist(xy[i],xy[j]))
            examples[i]=(A,B)
        for k,cond in [(k,"fixed") for k in (5,10,15,20,30)]+[(round(.05*(n-1)),"relative")]:
            idx=(id,g,m,cond,str(k))
            a,=[r for r in u if key(r)==idx]
            b,=[r for r in s if key(r)==idx]
            check(a["chance"],k/(n-1))
            if g=="gower" and k==15:
                check(a["preservation"],float(row[m+"_local"]))
                check(a["global"],float(row[m+"_global_rank"]))
            assert -1<=float(a["global"])<=1
            by={c:[] for c in set(y)}
            sums=dict.fromkeys(("preservation","adjusted","trust","continuity"),0.)
            for i in range(n):
                p=next(points); l=next(lab)
                assert key(p)==key(l)==idx and int(p["observation_id"])==int(l["observation_id"])==i+1
                assert int(l["cluster"])==y[i]
                P=float(p["preservation"])
                assert 0<=P<=1
                check(p["adjusted"],((n-1)*P-k)/(n-1-k))
                for score,pen in (("trust","intrusion"),("continuity","omission")):
                    check(p[score],1-2*int(p[pen])/(k*(2*n-3*k-1)))
                    assert 0<=float(p[score])<=1
                for c in sums:sums[c]+=float(p[c])
                d=int(l["eligible"]); v=int(l["retained"])
                assert 0<=v<=d<=k
                check(l["retention"],v/d if d else None)
                if d:by[y[i]].append(v/d)
                if i in examples and g!="gower":
                    A,B=examples[i]
                    U,V=set(A[:k]),set(B[:k])
                    check(p["preservation"],len(U&V)/k)
                    check(p["intrusion"],sum(A.index(j)+1-k for j in V-U))
                    check(p["omission"],sum(B.index(j)+1-k for j in U-V))
                    S={j for j in U if y[i]==y[j]}
                    assert len(S)==d and len(S&V)==v
            for c in sums:check(a[c],sums[c]/n)
            for c in by:
                t,=[r for r in clusters if key(r)==idx and int(r["cluster"])==c]
                check(t["retention"],mean(by[c]))
                check(t["coverage"],len(by[c])/y.count(c))
            check(b["macro"],mean([mean(v) for v in by.values() if v]))
            check(b["minority"],mean([mean(v) for c,v in by.items() if v and y.count(c)==int(row["min_count"])]))
            for prefix in ("map","ref"):
                check(b[prefix+"_ratio"],float(b[prefix+"_W"])/float(b[prefix+"_B"]))
            check(b["change"],float(b["map_ratio"])-float(b["ref_ratio"]))
        assert next(points,None)==next(lab,None)==None
    totals.extend(u);labels.extend(s)
for name,data in (("unsupervised",totals),("supervised",labels)):
    with (root/(name+".csv")).open("x",newline="") as f:
        w=csv.DictWriter(f,fieldnames=data[0].keys());w.writeheader();w.writerows(data)
    for r in read(root/(name+".csv")):assert r==data.pop(0)
    assert not data
# Verify plan rows against the accepted analytical collection.
paired=Path("../VisualAnalysis-M6-final/paired.csv")
assert sha(paired)=="070feea27895dccdecaf8c697e462bd5ef8780b16a6e1409c159e5b581a817f2"
assert plan=={r["dataset_id"]:r for r in read(paired) if r["dataset_id"] in plan}
log=[]
def recover(name,token,expected):
    result=subprocess.check_output([sys.executable,"-B",__file__,str(root),name,token],text=True).split()
    assert result[1]==expected and int(result[0])!=os.getpid()
    log.append([name,*result])
for id in plan:
    token=id+".seal.json"
    with (root/token).open("x") as f:json.dump(seal(root/id),f,sort_keys=True)
    recover(id,token,"valid")
    txt=(root/(id+".log")).read_text()
    assert "PASS degenerate" in txt and "RELEASED_MiB" in txt
    if "s219" in id:assert "PASS RNG" in txt
    else:assert float(plan[id]["famd_local"])>float(plan[id]["umap_local"])
    mm=[r for r in read(root/"monitor.csv") if r["id"]==id]
    assert any(int(r["processes"])>=2 and int(r["peak"])>int(r["launcher_peak"]) for r in mm)
    print(id,txt.split("RELEASED_MiB")[-1].strip(),max(int(r["peak"]) for r in mm)/2**20)
id="v2_s219_r01"
for kind in ("corrupted","incomplete","unsealed"):
    d=root/kind
    d.mkdir()
    for f in (root/id).iterdir():
        if kind=="incomplete" and f.name=="clusters.csv":continue
        raw=f.read_bytes()
        if kind=="corrupted" and f.name=="supervised.csv":raw=raw[:-2]+bytes([raw[-2]^1])+raw[-1:]
        with (d/f.name).open("xb") as h:h.write(raw)
        if kind=="unsealed":break
    recover(kind,"absent.seal" if kind=="unsealed" else id+".seal.json",kind)
recover(id,id+".seal.json","valid")
with (root/"recovery.json").open("x") as f:json.dump(log,f)
print(log)
with (root/"sources.json").open("x") as f:
    json.dump({p.name:sha(p) for p in list(Path("scripts").glob("visual_m63*"))+[Path("scripts/visual_m6_diagnostics.R")]},f)
paths=sorted(p for p in root.rglob("*") if p.is_file())
with (root/"SHA256SUMS").open("x") as f:
    for p in paths:f.write(sha(p)+"  "+p.relative_to(root).as_posix()+"\n")
for line in (root/"SHA256SUMS").read_text().splitlines():
    h,p=line.split("  ")
    assert sha(root/p)==h
print("Verified",len(paths),"files")
