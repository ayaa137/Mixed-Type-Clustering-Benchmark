"""Freeze from design first. Verify selected release identities afterward."""
from pathlib import Path
import csv,hashlib,itertools,sys,json,datetime
D=Path(__file__).resolve().parent
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def read(f):
    with f.open(encoding='utf-8-sig',newline='') as h:return list(csv.DictReader(h))
def write(name,items):
    with (D/name).open('x',encoding='utf-8',newline='') as f:
        w=csv.DictWriter(f,fieldnames=items[0],lineterminator='\n');w.writeheader();w.writerows(items)
def design(rows):
    levels=[(3,8),(100,1000),(3,9),'COE'];vec='431042401230210103324314'
    out=[]
    for i,(k,n,p,c) in enumerate(itertools.product(*levels)):
        omega=(.01,.03,.05,.075,.10)[int(vec[i])];rep=1+(7*i+3)%10
        r,=[r for r in rows if (int(r['K']),int(r['n']),int(r['p']),r['composition'],float(r['BarOmega']),float(r['PiLow']),int(r['repetition']))==(k,n,p,c,omega,1.,rep)]
        out.append(dict(selection=i+1,**{f:r[f] for f in ['dataset_id','scenario_id','repetition','K','n','p','composition','BarOmega','PiLow','stream_index']}))
    return out
if __name__=='__main__':
    if not __debug__:raise SystemExit('Assertions required')
    root=Path(sys.argv[1]).resolve();v=root/'v2';cert=Path(sys.argv[2]).resolve()
    selected=design(read(v/'config/datasets.csv'))
    write('selection.csv',selected)
    assert sha(cert)=='16ce7a86410c7414108fc726e85f2394349de6d18f46d6298714cc872d8f9245'
    keys=['dataset_id','feature_sha256','label_sha256','metadata_sha256','manifest_sha256','marker_sha256','observation_ids_sha256']
    ref={r['dataset_id']:{k:r[k] for k in keys} for r in read(cert)}
    release=[]
    for r in selected:
        i=r['dataset_id'];d=v/'output/data'/i;z=ref[i]
        assert sha(v/'output/releases'/(i+'.csv'))==z['marker_sha256']
        for name,f in [('feature','features.csv'),('manifest','manifest.csv'),('metadata','metadata.yml')]:
            assert sha(d/f)==z[name+'_sha256']
        assert hashlib.sha256(''.join(f'{j}\n' for j in range(1,int(r['n'])+1)).encode()).hexdigest()==z['observation_ids_sha256']
        release.append(z)
    write('release_keys.csv',release)
    src=['v2/'+s for s in ('reader.R','plan.R','fit.R','config/streams.csv','config/datasets.csv')]+['R/benchmark_clustering.R']
    write('source_hashes.csv',[dict(path=f,sha256=sha(root/f)) for f in src])
    print('Selection frozen',sha(D/'selection.csv'))