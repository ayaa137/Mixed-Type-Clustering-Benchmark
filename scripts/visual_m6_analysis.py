"""Run from the visual worktree with Python -B. Inputs are the certified production snapshot."""
import os
for var in ("OMP_NUM_THREADS","OPENBLAS_NUM_THREADS","MKL_NUM_THREADS","NUMEXPR_NUM_THREADS"):
    os.environ[var]="1"
import csv, io, sys, json, zipfile, hashlib, itertools, math
from pathlib import Path
import psutil, yaml, pandas as pd, numpy as np

if not __debug__:
    raise RuntimeError("Run without -O so validation is active")
archive, out = map(Path,sys.argv[1:])
def guard():
    if psutil.virtual_memory().available < 350*1024**2 or psutil.disk_usage(str(out.parent.resolve())).free < 2**30:
        raise RuntimeError("Insufficient resources; rerun in a fresh directory")
guard()
with archive.open("rb") as f:
    snapshot=hashlib.file_digest(f,"sha256").hexdigest()
assert snapshot=="2bd85ff41795d59c549c521c35e99be3d8d4bfa833797576931e5106686990a4"
z=zipfile.ZipFile(archive)
def csvrows(key):
    return csv.DictReader(io.StringIO(z.read(key).decode("utf-8-sig")))
def sha(key):
    return hashlib.sha256(z.read(key)).hexdigest()

base="CanonicalProduction/"+"v2"+"/"
prod="VisualProduction/production/"
frozen=json.loads(z.read("visual/docs/visual_m4_candidate.json"))
registry=list(csvrows(base+"config/datasets.csv"))
ids=[r["dataset_id"] for r in registry]
assert ids==["v2_s%03d_r%02d"%(s,r) for s in range(1,241) for r in range(1,11)]
assert {f.split("/")[2] for f in z.namelist() if f.startswith(prod) and f.count("/")==3}==set(ids)
rng={(r["dataset_id"],r["stage"]):[int(r["s%d"%j]) for j in range(7)]
     for r in csvrows(base+"config/streams.csv") if r["stage"] in ("famd","umap")}
logs={}
for f in z.namelist():
    if f.startswith(prod+"batch-"):
        row,=csvrows(f)
        assert row["status"]=="success" and row["mode"]=="production" and row["dataset_id"] not in logs
        logs[row["dataset_id"]]=row
assert set(logs)==set(ids)
factors=["K","n","p","composition","BarOmega","PiLow"]
methods=["famd","umap"]
data=[]
for i,row in enumerate(registry):
    if i%100==0:guard()
    id=ids[i]
    n=int(row["n"])
    path=prod+id+"/"
    canonical=base+"output/data/"+id+"/"
    marker=base+"output/releases/"+id+".csv"
    release,=csvrows(marker)
    meta=yaml.load(z.read(canonical+"metadata.yml"),Loader=getattr(yaml,"CSafeLoader",yaml.SafeLoader))
    g=meta["generation"]
    pr=json.loads(z.read(path+"provenance.json"))
    ident=pr["input"]
    assert pr["status"]=="success" and ident["mode"]=="production" and ident["dataset_id"]==id==release["dataset_id"]
    assert all(frozen[k]==v for k,v in pr["config"].items())
    assert ident["scenario_id"]==row["scenario_id"] and ident["protocol_version"]==frozen["contract"]
    assert ident["marker_sha256"]==sha(marker)
    for k,f in zip(("manifest","feature","label","metadata"),("manifest.csv","features.csv","labels.csv","metadata.yml")):
        field=k+"_sha256"
        assert sha(canonical+f)==ident[field]
        if k!="metadata":assert release[field]==ident[field]
    for k in ["dataset_id","scenario_id","repetition","K","n","p","composition"]:
        assert str(meta[k])==row[k]
    assert g["requested_BarOmega"]==float(row["BarOmega"]) and g["PiLow"]==float(row["PiLow"])
    assert abs(g["achieved_BarOmega"]-g["requested_BarOmega"])<=1e-6
    counts=[g["cluster_counts"]["cluster_%d"%j] for j in range(1,meta["K"]+1)]
    probs=g["mixing_proportions"]
    assert len(probs)==len(counts) and abs(sum(probs)-1)<1e-12
    labels=list(csvrows(canonical+"labels.csv"))
    assert [int(r["observation_id"]) for r in labels]==list(range(1,n+1))
    assert np.bincount([int(r["true_cluster"]) for r in labels])[1:].tolist()==counts
    for v,k in [(probs,"probability_ratio"),(counts,"count_ratio")]:
        assert math.isclose(max(v)/min(v),g[k])
    hashes=[sha(path+f) for f in ("famd.csv","umap.csv","fidelity.csv","provenance.json")]
    seal=z.read(path+"SUCCESS").decode().strip()
    assert hashlib.sha256(chr(10).join([pr["key"]]+hashes).encode()).hexdigest()==seal
    a={k:meta[k] for k in ("dataset_id","scenario_id","repetition","K","n","p","composition","protocol_version")}
    a.update(BarOmega=g["requested_BarOmega"],achieved_overlap=g["achieved_BarOmega"],PiLow=g["PiLow"],
             probabilities=json.dumps(probs),counts=json.dumps(counts),probability_ratio=g["probability_ratio"],
             count_ratio=g["count_ratio"],min_count=min(counts),min_probability=min(probs),
             dataset_seconds=float(logs[id]["elapsed_seconds"]),checkpoint_key=pr["key"],seal=seal,
             fidelity_sha256=hashes[2],provenance_sha256=hashes[3])
    a.update({k:v for k,v in ident.items() if k.endswith("_sha256")})
    scores=list(csvrows(path+"fidelity.csv"))
    assert [r["method"] for r in scores]==methods
    for j,r in enumerate(scores):
        m=methods[j]
        assert all(r[k]==a[k] for k in ("dataset_id","scenario_id","manifest_sha256","feature_sha256","label_sha256"))
        assert r["mode"]=="production" and r["composition"]==a["composition"] and int(r["k"])==15
        assert all(float(r[k])==a[k] for k in factors if k!="composition")
        assert pr["coordinate_sha256"][m]==hashes[j] and ident["states"][m]==rng[id,m]
        assert rng[id,m]==meta["rng"]["states"][m]
        seen=0
        for seen,xy in enumerate(csvrows(path+m+".csv"),1):
            assert xy["dataset_id"]==id and xy["method"]==m and int(xy["observation_id"])==seen
            assert all(math.isfinite(float(xy[k])) for k in ("dim_1","dim_2"))
        assert seen==n
        local,glob=float(r["mean_preservation"]),float(r["spearman"])
        assert 0<=local<=1 and -1<=glob<=1
        data.append(dict(a,method=m,local=local,global_rank=glob,fit_seconds=pr["fit_seconds"][m],
                         state=json.dumps(rng[id,m]),coordinate_sha256=hashes[j]))
z.close()
long=pd.DataFrame(data)
assert len(long)==4800 and not long.duplicated(["dataset_id","method"]).any()
vary=["local","global_rank","fit_seconds","state","coordinate_sha256"]
shared=[c for c in long.columns if c not in vary+["method"]]
wide=long[shared].drop_duplicates().set_index("dataset_id")
assert wide.index.is_unique
for method in methods:
    part=long[long.method==method].set_index("dataset_id")[vary].add_prefix(method+"_")
    wide=wide.join(part,validate="one_to_one")
wide=wide.reset_index()
assert len(wide)==2400 and not wide.isna().any().any()
assert len(wide[factors].drop_duplicates())==240 and wide.groupby("scenario_id").size().eq(10).all()
assert wide.groupby("scenario_id").repetition.nunique().eq(10).all()
metrics=["local","global_rank"]
for k in metrics:
    wide["delta_"+k]=wide["umap_"+k]-wide["famd_"+k]
cols=[m+"_"+k for k in metrics for m in methods+["delta"]]
assert np.allclose(wide[cols].mean(),[.41166258333333333,.6333940833333334,.2217315,.5617477384974086,.5380622138925034,-.023685524604905125],rtol=0,atol=1e-12)
assert (wide.delta_local<0).sum()==111 and (wide.delta_global_rank>0).sum()==882
out.mkdir()
def save(df,name):
    df.to_csv(out/(name+".csv"),index=False,mode="x")
save(long,"long")
save(wide,"paired")
def stats(df):
    return df[cols].agg(["mean","median","std","min","max"]).T.join(df[cols].quantile([.05,.1,.25,.75,.9,.95]).T)
save(stats(wide).rename_axis("measure").reset_index(),"overall")
summaries=[]
for keys,group in wide.groupby(["scenario_id"]+factors):
    table=stats(group).rename_axis("measure").reset_index()
    for col,val in zip(["scenario_id"]+factors,keys):table[col]=val
    table["repetitions"]=len(group)
    summaries.append(table)
save(pd.concat(summaries),"scenario_stats")
sc=wide.groupby(["scenario_id"]+factors)[cols].mean().reset_index()
save(sc,"scenario_means")
def grouped(keys):
    return wide.groupby(keys).agg(**{c:(c,"mean") for c in cols},datasets=("dataset_id","size")).reset_index()
save(pd.concat([grouped([k]).rename(columns={k:"level"}).assign(factor=k) for k in factors]),"factor_means")
save(pd.concat([grouped([a,b]).rename(columns={a:"level_a",b:"level_b"}).assign(factor_a=a,factor_b=b)
                for a,b in itertools.combinations(factors,2)]),"two_way")
save(grouped(["BarOmega","n","p","composition"]),"overlap_strata")
curves=[]
for keys,gp in sc.groupby([k for k in factors if k!="BarOmega"]):
    gp=gp.sort_values("BarOmega")
    for col in cols:
        steps=np.diff(gp[col])
        curves.append(dict(zip(["K","n","p","composition","PiLow"],keys),metric=col,
                           endpoint_change=steps.sum(),nonincreasing=all(steps<=0),nondecreasing=all(steps>=0)))
save(pd.DataFrame(curves),"overlap_shapes")

# Method-specific empirical tails. Repeat within sample sizes as a scale sensitivity check.
results=[]
for scope,df in [("pooled",wide),("n100",wide[wide.n==100]),("n1000",wide[wide.n==1000])]:
    for q in [.05,.10,.20]:
        cut=df[[c for c in cols if not c.startswith("delta")]].quantile(q)
        low=df[cut.index].le(cut)
        screen=df.copy()
        for c in cut.index:screen["low_"+c]=low[c]
        for k in metrics:screen["both_"+k]=low["famd_"+k]&low["umap_"+k]
        screen["all_four"]=low.all(axis=1)
        screen["discordant"]=df.delta_local*df.delta_global_rank<0
        screen["famd_local_win"]=df.delta_local<0
        screen["hard_nominal"]=(df.composition=="C")&(df.BarOmega>=.075)&(screen.both_local|screen.both_global_rank)
        flags=list(screen.columns[len(df.columns):])
        results.append(dict(scope=scope,q=q,N=len(df),**cut.add_prefix("cut_").to_dict(),**screen[flags].sum().to_dict()))
        if scope!="pooled" and q==.10:save(screen,"screen_"+scope)
        if scope=="pooled" and q==.10:
            save(screen,"screen_all")
            save(screen[screen.famd_local_win],"famd_local_wins")
            rates=screen.groupby(["scenario_id"]+factors)[flags].sum().reset_index()
            save(rates,"screen_by_scenario")
            save(screen[screen[flags].any(axis=1)].sort_values(["all_four","hard_nominal","both_local"],ascending=False),"m8_candidates")
            # Deliberate case sampling for follow-up, retaining full flag list separately.
            picks=[]
            for flag,order in [("all_four","umap_local"),("both_local","famd_local"),
                ("both_global_rank","umap_global_rank"),("discordant","delta_global_rank"),
                ("famd_local_win","delta_local"),("hard_nominal","umap_local")]:
                picks.append(screen[screen[flag]].sort_values([order,"dataset_id"]).drop_duplicates("scenario_id").head(3).assign(reason=flag))
            save(pd.concat(picks),"m8_shortlist")
save(pd.DataFrame(results),"sensitivity")
print("Verified",long.shape,wide.shape,"peak RSS MiB",psutil.Process().memory_info().peak_wset/2**20)
