"""Streaming diagnostic checkpoint verifier. Also executed in a fresh batch process."""
from pathlib import Path
import math,csv,hashlib,sys,json,statistics,itertools,os
if not __debug__: raise RuntimeError("Assertions required")
PAIR=Path("../VisualAnalysis-M6-final/paired.csv")
RWORK=Path("scripts/visual_m6_diagnostics.R")
VERIFY=Path("scripts/visual_m63_check.py")
DRIVER=Path("scripts/supervise_visual_diagnostics.py")
M5=Path("scripts/supervise_visual_production.py")
CASES=["v2_s001_r05","v2_s145_r03","v2_s219_r01"]
def read(p):
    with p.open(newline="") as f:
        reader=csv.DictReader(f)
        for r in reader:
            assert None not in r and None not in r.values()
            yield r
def check(x,y):
    assert (x=="NA" and y is None) or abs(float(x)-y)<1e-10,(x,y)
def sha(p):
    with p.open("rb") as f:return hashlib.file_digest(f,"sha256").hexdigest()
def mean(a):return statistics.mean(a) if a else None
keys=["dataset_id","reference","method","condition","k"]
def key(r):return tuple(r[k] for k in keys)

def registry():
    assert sha(PAIR)=="070feea27895dccdecaf8c697e462bd5ef8780b16a6e1409c159e5b581a817f2"
    rows=list(read(PAIR))
    assert [r["dataset_id"] for r in rows]==["v2_s%03d_r%02d"%(s,r) for s in range(1,241) for r in range(1,11)]
    return {r["dataset_id"]:r for r in rows}

def identity(mode):
    assert mode in ("cert","production")
    assert sha(RWORK)=="9c77c63daa4ed3051c716e817bafa8496458c97edbb1ac4c170356b0d9e67f52"
    assert sha(M5)=="5583b7af66c22014ed5f6d1efaec4997167127557a753d9d4a259cd8fdb28e79"
    return dict(mode=mode,files={p.name:sha(p) for p in (PAIR,RWORK,VERIFY,DRIVER,M5,
      Path("R/benchmark_visualization.R"),Path("renv.lock"),Path("docs/visual_m4_candidate.json"))})

def inputs(row):
    id=row["dataset_id"]
    data=Path("../CanonicalProduction")/"v2"/"output"/"data"/id
    prod=Path("../VisualProduction/production")/id
    src={f:(data if f in ("features","labels") else prod)/(f+".csv") for f in ("features","labels","famd","umap")}
    for f,h in zip(src,("feature","label","famd_coordinate","umap_coordinate")):
        assert sha(src[f])==row[h+"_sha256"],(id,f)
    assert sha(prod/"fidelity.csv")==row["fidelity_sha256"] and sha(prod/"provenance.json")==row["provenance_sha256"]
    assert (prod/"SUCCESS").read_text().strip()==row["seal"]
    ids=list(range(1,int(row["n"])+1))
    assert [int(r["observation_id"]) for r in read(src["labels"])]==ids
    for m in ("famd","umap"):
        coords=list(read(src[m]))
        assert [int(r["observation_id"]) for r in coords]==ids
        assert all(r["dataset_id"]==id and r["method"]==m and all(math.isfinite(float(r[c])) for c in ("dim_1","dim_2")) for r in coords)
    return src

schema={"unsupervised.csv":"chance global preservation adjusted trust continuity reference_tie map_tie",
        "supervised.csv":"coverage macro minority ref_W ref_B ref_ratio map_W map_B map_ratio change",
        "clusters.csv":"cluster size coverage retention smallest"}
for g,m in itertools.product(("gower","rms","unordered"),("famd","umap")):
    schema[f"points_{g}_{m}.csv"]="observation_id preservation error adjusted intrusion omission trust continuity reference_tie map_tie"
    schema[f"labels_{g}_{m}.csv"]="observation_id cluster eligible retained retention"

def payload(path,row,config):
    return dict(config=config,record=row,files={f:sha(path/f) for f in schema})
def sealed(path,row,config):
    assert {p.name for p in path.iterdir()}==set(schema)|{"seal.json"},path
    assert json.loads((path/"seal.json").read_text())==payload(path,row,config),path
def validate(path,row):
    id=row["dataset_id"]
    src=inputs(row)
    for f,suffix in schema.items():
        with (path/f).open() as h:assert next(csv.reader(h))==keys+suffix.split(),f
    n=int(row["n"])
    y=[int(r["true_cluster"]) for r in read(src["labels"])]
    assert [y.count(i+1) for i in range(int(row["K"]))]==json.loads(row["counts"])
    X=list(read(src["features"]))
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
        xy=[(float(r["dim_1"]),float(r["dim_2"])) for r in read(src[m])]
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
            ties={"reference_tie":0,"map_tie":0}
            by={c:[] for c in set(y)}
            sums=dict.fromkeys(("preservation","adjusted","trust","continuity"),0.)
            for i in range(n):
                p=next(points); l=next(lab)
                assert key(p)==key(l)==idx and int(p["observation_id"])==int(l["observation_id"])==i+1
                assert int(l["cluster"])==y[i]
                P=float(p["preservation"])
                assert 0<=P<=1
                check(p["error"],1-P)
                for flag in ties:
                    assert p[flag] in ("TRUE","FALSE")
                    ties[flag]+=int(p[flag]=="TRUE")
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
            for flag in ties:check(a[flag],ties[flag]/n)
            check(b["coverage"],sum(map(len,by.values()))/n)
            for c in by:
                t,=[r for r in clusters if key(r)==idx and int(r["cluster"])==c]
                assert int(t["size"])==y.count(c) and t["smallest"]==str(y.count(c)==int(row["min_count"])).upper()
                check(t["retention"],mean(by[c]))
                check(t["coverage"],len(by[c])/y.count(c))
            check(b["macro"],mean([mean(v) for v in by.values() if v]))
            check(b["minority"],mean([mean(v) for c,v in by.items() if v and y.count(c)==int(row["min_count"])]))
            for prefix in ("map","ref"):
                w,d=[b[prefix+"_"+c] for c in ("W","B")]
                check(b[prefix+"_ratio"],None if "NA" in (w,d) or float(d)==0 else float(w)/float(d))
            check(b["change"],None if "NA" in (b["map_ratio"],b["ref_ratio"]) else float(b["map_ratio"])-float(b["ref_ratio"]))
        assert next(points,None)==next(lab,None)==None

if __name__=="__main__":
    root=Path(sys.argv[1])
    config=identity(sys.argv[2])
    assert json.loads((root/"identity.json").read_text())==config
    rows=registry()
    for id in sys.argv[3:]:
        path=root/"completed"/id
        sealed(path,rows[id],config)
        validate(path,rows[id])
        print(id,"verified",flush=True)
