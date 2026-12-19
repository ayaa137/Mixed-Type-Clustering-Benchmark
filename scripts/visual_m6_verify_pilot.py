"""Independent streaming pilot checks. Requires a completed, unsealed pilot directory."""
from pathlib import Path
import math,csv,hashlib,sys,json,statistics,itertools
if not __debug__:raise RuntimeError("Assertions required")
root=Path(sys.argv[1]).resolve()
assert root.parent==Path("..").resolve() and root.name.startswith("VisualDiagnostics-pilot-")
plan=json.loads((root/"plan.json").read_text())
assert len(plan)==12 and len(list(root.glob("*.done")))==12
def read(p):
    with p.open() as f: yield from csv.DictReader(f)
def check(x,y):
    assert (x=="NA" and y is None) or abs(float(x)-y)<1e-10,(x,y)
def sha(p):
    with p.open("rb") as f:return hashlib.file_digest(f,"sha256").hexdigest()
def mean(a):return statistics.mean(a) if a else None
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
paths=sorted(p for p in root.rglob("*") if p.is_file())
with (root/"SHA256SUMS").open("x") as f:
    for p in paths:f.write(sha(p)+"  "+p.relative_to(root).as_posix()+"\n")
for line in (root/"SHA256SUMS").read_text().splitlines():
    h,p=line.split("  ")
    assert sha(root/p)==h
print("Verified",len(paths),"files")
