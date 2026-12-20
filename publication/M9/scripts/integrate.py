"""Optional upstream replay. python -B integrate.py EXTERNAL_FOLDER NEW_OUTPUT"""
import csv, io, json, math, sys, zipfile, ctypes, platform
from collections import defaultdict, Counter
import hashlib,os
from pathlib import Path
D=Path(__file__).resolve().parents[1]
R=Path(sys.argv[1]).resolve()
def digest(p):
    with p.open('rb') as h:return hashlib.file_digest(h,'sha256').hexdigest()
M=('huang','gower_kproto','gower_pam')
E=('famd','umap')
P=('precision','recall','f1')
V='VisualAnalysis-M6-final/'
C='VisualAnalysis-M63-final/'
N=S=H=R
pins=[
(R/'Meriam-V2.zip','5413bad166428101618bfc2da8f13d790bf189109fe1190e847914951572de68'),
(R/'Meriam-M5.1.zip','95f618ea90762561469b1070e606a1b8a584a97e7f983a19884f3287715927e5'),
(H/'M6_visual_integration.zip','970870f5ec721c2f4b9d915b6e6c7cc88338d707795ed68c357b1b21910145ae'),
(H/'M7_M8_visual_integration.zip','ff46023faeaad19efeb5fed705cf5fdaecdc2505e124183b18330d9dab8e37d0')]
def sha(b):return hashlib.sha256(b).hexdigest()
def rows(z,f):
    with z.open(f) as raw,io.TextIOWrapper(raw,encoding='utf-8-sig',newline='') as t:
        yield from csv.DictReader(t)
def index(it,*fields):
    out={}
    for x in it:
        k=tuple(x[f] for f in fields)
        if len(k)==1:k=k[0]
        if k in out:raise ValueError(('duplicate',k))
        out[k]=x
    return out
def same(x,y,fields):
    for f in fields:
        if x[f]!=y[f]:raise ValueError((f,x[f],y[f]))
def num(x,lo=0,hi=1):
    v=float(x)
    if not lo<=v<=hi:raise ValueError(x)
    return v
def near(x,y):
    if abs(float(x)-float(y))>1e-9 or not math.isfinite(float(x)-float(y)):raise ValueError((x,y))
def aligned(b,i,n,method=None,assignment=False):
    rd=csv.reader(io.StringIO(b.decode('utf-8-sig')))
    header=next(rd)
    if assignment:assert header==['dataset_id','observation_id','cluster']
    elif method:assert header==['dataset_id','method','observation_id','dim_1','dim_2']
    else:assert header==['observation_id','true_cluster']
    counts=Counter();j=0
    for j,r in enumerate(rd,1):
        if method:assert r[0]==i
        if assignment:assert int(r[1])==j
        elif method:
            assert r[1]==method and int(r[2])==j and all(math.isfinite(float(v)) for v in r[3:])
        else:assert int(r[0])==j
        if not method or assignment:counts[r[-1]]+=1
    assert j==n
    return counts
def anchor(z,name):
    return (r for r in rows(z,C+name+'.csv') if r['reference']=='gower' and r['condition']=='fixed' and r['k']=='15')
def mean(xs):return sum(xs)/len(xs) if xs else 'NA'
def write(out,name,data):
    with (out/name).open('x',encoding='utf-8',newline='') as f:
        w=csv.DictWriter(f,fieldnames=list(data[0]),lineterminator='\n')
        w.writeheader();w.writerows(data)
def run(out):
    if not __debug__:raise RuntimeError('Assertions required')
    assert not out.exists() and not out.is_relative_to(D.parents[1]) and not out.is_relative_to(R)
    available=None
    assert digest(D/'freeze.json')=='15cf26a5b4e7476c983c65f76cadbfea02ed004c6131383e1370e67cbba4e39c'
    freeze=json.loads((D/'freeze.json').read_text())
    assert digest(D/'protocol.md')==freeze['protocol_sha256']
    sources={}
    for path,h in pins:
        assert digest(path)==h,path
        sources[path.name]=h
    a,b,v,w=[zipfile.ZipFile(p) for p,h in pins]
    for path in [N/'data.zip',N/'releases.zip',S/'run_summary.csv']:
        sources[path.name]=digest(path)
    data,markers=[zipfile.ZipFile(N/f) for f in ('data.zip','releases.zip')]
    assert v.read('integration/keys.csv')==w.read('integration/keys.csv')
    assert {Path(p).name:h for p,h in sources.items()}==json.loads((D/'checks.json').read_text())['sources']
    keys=index(rows(v,'integration/keys.csv'),'dataset_id')
    design=index(rows(v,'integration/datasets.csv'),'dataset_id')
    paired=index(rows(a,'paired.csv'),'dataset_id')
    visual=index(rows(v,V+'paired.csv'),'dataset_id')
    screen=index(rows(w,'VisualAnalysis-M81/datasets.csv'),'dataset_id')
    assert set(keys)==set(paired)==set(visual)==set(screen)==set(design)=={f'v2_s{s:03}_r{r:02}' for s in range(1,241) for r in range(1,11)}
    with (S/'run_summary.csv').open(encoding='utf-8-sig') as f:runs=index(csv.DictReader(f),'dataset_id','method')
    assert len(runs)==7200
    tiny=index(rows(b,'smallest.csv'),'dataset_id','method')
    cls=index(rows(b,'clusters.csv'),'dataset_id','method','true_cluster')
    vis=index(anchor(v,'clusters'),'dataset_id','method','cluster')
    sup=index(anchor(v,'supervised'),'dataset_id','method')
    assert (len(tiny),len(cls),len(vis),len(sup))==(7200,39600,26400,4800)
    wide=[];mini=[];detail=[]
    hashes=['feature_sha256','label_sha256','manifest_sha256']
    factors=['scenario_id','repetition','K','n','p','composition']
    scores=[e+'_'+f for e in E for f in ('local','global_rank')]
    flags=['all_four','both_local','both_global_rank','famd_local_win','discordant']
    for i,k in sorted(keys.items()):
        x,y,t=paired[i],visual[i],screen[i]
        n=int(k['n']);K=int(k['K'])
        assert k['protocol_version']=='2.0.0-rc1' and i==k['scenario_id']+'_r%02d'%int(k['repetition'])
        for r in (x,y,t,design[i]):
            same(k,r,factors)
            for f in ['PiLow','BarOmega']:assert float(k[f])==float(r[f])
        same(k,x,hashes);same(k,y,hashes+['protocol_version','metadata_sha256','marker_sha256','seal'])
        same(k,t,['feature_sha256','manifest_sha256','seal'])
        near(x['achieved_BarOmega'],k['achieved_overlap']);near(y['achieved_overlap'],k['achieved_overlap'])
        marker=markers.read('releases/'+i+'.csv')
        assert sha(marker)==k['marker_sha256']
        rel,=csv.DictReader(io.StringIO(marker.decode()))
        same(k,rel,hashes+['protocol_version','dataset_id'])
        assert sha(''.join(f'{j}\n' for j in range(1,n+1)).encode())==k['observation_ids_sha256']
        path='data/'+i+'/'
        for fn,field in [('manifest.csv','manifest'),('metadata.yml','metadata'),('features.csv','feature'),('labels.csv','label')]:
            raw=data.read(path+fn)
            assert sha(raw)==k[field+'_sha256']
        counts=aligned(raw,i,n)
        assert set(counts)==set(map(str,range(1,K+1)))
        low=min(counts.values());mins=sorted(g for g in counts if counts[g]==low)
        near(low/n,x['min_share'])
        pre='VisualProduction/production/'+i+'/'
        assert v.read(pre+'SUCCESS').decode().strip()==k['seal']
        assert sha(v.read('diagnostic_seals/'+i+'.json'))==k['diagnostic_seal_sha256']
        outrow=dict(k,stream_index=x['stream_index'],pilot=x['pilot'],count_ratio=x['count_ratio'],probability_ratio=x['probability_ratio'],min_share=x['min_share'])
        for e in E:
            f=e+'_coordinate_sha256'
            same(k,y,[f]);same(k,t,[f])
            raw=v.read(pre+e+'.csv')
            assert sha(raw)==k[f]
            aligned(raw,i,n,e)
            for f in ('local','global_rank'):
                name=e+'_'+f
                num(y[name],-1 if f=='global_rank' else 0);near(y[name],t[name])
                outrow[name]=y[name]
        for f in flags:
            assert t[f] in ('0','1')
            outrow['m81_'+f]=t[f]
        for m in M:
            r=runs[i,m];same(k,r,hashes+factors)
            assert r['status']==x[m+'_status']=='success'
            num(r['ari'],-1);num(r['runtime_seconds'],0,1e100)
            for f in ('ari','runtime_seconds'):
                near(r[f],x[m+'_'+f]);outrow[m+'_'+f]=x[m+'_'+f]
            raw=a.read('results/'+i+'__'+m+'/assignments.csv')
            assert sha(raw)==r['assignments_sha256']
            assert set(aligned(raw,i,n,m,True))==set(counts)
        base=dict(dataset_id=i,scenario_id=k['scenario_id'],repetition=k['repetition'],min_count=low,minima=len(mins))
        keep=[];eligible_points=0
        for g,size in sorted(counts.items()):
            d=dict(base,true_cluster=g)
            for m in M:
                u=cls[i,m,g]
                assert int(u['size'])==size and int(u['smallest'])==int(g in mins)
                for f in P:d[m+'_'+f]=num(u[f])
            for e in E:
                q=vis[i,e,g]
                assert int(q['size'])==size and q['smallest']==str(g in mins).upper()
                h=num(q['coverage'])*size;near(h,round(h))
                assert (q['retention']=='NA')==(round(h)==0)
                if e=='famd':d['eligible_points']=round(h)
                else:assert round(h)==d['eligible_points']
                d[e+'_retention']='NA' if q['retention']=='NA' else num(q['retention'])
            if g in mins:
                detail.append(d);eligible_points+=d['eligible_points']
                if d['eligible_points']:keep.append(d)
        state='undefined' if not keep else 'complete' if len(keep)==len(mins) else 'partial'
        base.update(eligible_minima=len(keep),eligibility=state,eligible_points=eligible_points,coverage=eligible_points/(low*len(mins)))
        for e in E:
            f=e+'_retention';val=mean([d[f] for d in keep])
            archived=sup[i,e]['minority']
            if keep:near(val,archived)
            else:assert archived=='NA'
            base[f]=val
        for m in M:
            u=tiny[i,m];assert int(u['min_count'])==low and int(u['minima'])==len(mins)
            row=dict(base,algorithm=m)
            for f in P:
                near(mean([float(cls[i,m,g][f]) for g in mins]),u[f])
                row['all_minima_'+f]=u[f]
                row['matched_'+f]=mean([d[m+'_'+f] for d in keep])
            mini.append(row)
        wide.append(outrow)
    status=Counter(r['eligibility'] for r in mini if r['algorithm']==M[0])
    assert status==dict(complete=2390,partial=3,undefined=7)
    out.mkdir()
    for name,lst in [('integrated.csv',wide),('minority_matched.csv',mini),('minority_clusters.csv',detail)]:write(out,name,lst)
    report=dict(python=platform.python_version(),workers=1,available_MiB=available,inputs=sources,rows=[len(wide),len(mini),len(detail)],eligibility=status,anchor='gower fixed 15',aligned_assignment_rows=sum(int(r['n']) for r in runs.values()),aligned_coordinate_rows=2*sum(int(r['n']) for r in keys.values()),protocol=freeze['protocol_sha256'])
    (out/'validation.json').write_text(json.dumps(report,indent=2))
    print(report['rows'],status)
if __name__=='__main__':run(Path(sys.argv[2]).resolve())