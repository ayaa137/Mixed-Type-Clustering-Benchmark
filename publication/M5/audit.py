from pathlib import Path
import csv,hashlib,yaml,io,json,math
from collections import Counter
import pandas as pd
import os
B=Path(__file__).resolve().parents[1]/'v2'
O=Path(os.environ['V2_OUTPUT']).resolve(strict=True)
R=O/'summaries'/os.environ.get('V2_REPORT','report-30f411317b6f')
T=Path(os.environ['NUMERICAL_RESULTS']).resolve(strict=True)/'M5'
if not __debug__: raise RuntimeError('Assertions required')
M=['huang','gower_kproto','gower_pam']
def sha(b):return hashlib.sha256(b).hexdigest()
def rows(b):return csv.reader(io.StringIO(b.decode('utf-8-sig')))
def read(p):return list(csv.DictReader(io.StringIO(p.read_text(encoding='utf-8-sig'))))
def one(p):
 x,=read(p);return x
def pairs(x):return sum(i*(i-1)//2 for i in Counter(x).values())
def audit():
 d=read(B/'config/datasets.csv'); ids={x['dataset_id'] for x in d}
 assert len(d)==2400 and ids=={f'v2_s{i:03}_r{j:02}' for i in range(1,241) for j in range(1,11)}
 expected={(i,m) for i in ids for m in M}
 for p in ['data','releases','results']:
  names=[x.stem for x in (O/p).iterdir() if not x.name.startswith('.stage-')]
  assert set(names)==(ids if p!='results' else {i+'__'+m for i,m in expected}),p
 for p in [B/'config/clustering.csv',R/'run_summary.csv']:
  a=read(p);runs={(x['dataset_id'],x['method']):x for x in a}
  assert len(a)==7200 and set(runs)==expected
 keys=read(R/'integration_keys.csv');assert len(keys)==2400
 keys={x['dataset_id']:x for x in keys}
 states={(x['dataset_id'],x['stage']):[int(x[f's{j}']) for j in range(7)] for x in read(B/'config/streams.csv')}
 for x in read(R/'report_hashes.csv'):assert sha((R/x['path']).read_bytes())==x['sha256'],x
 err=obs=0; versions=set()
 for x in d:
  i=x['dataset_id']; n=int(x['n']); k=int(x['K']); D=O/'data'/i
  rel=one(O/'releases'/(i+'.csv'));assert all(rel[z]==v for z,v in keys[i].items())
  assert rel['dataset_id']==i and sha((D/'manifest.csv').read_bytes())==rel['manifest_sha256']
  files={}
  for y in read(D/'manifest.csv'):
   f=y['file_role']; b=files[f]=(D/Path(y['relative_path']).name).read_bytes()
   assert y['dataset_id']==i and sha(b)==y['sha256']
   if f!='metadata':assert sha(b)==rel[f[:-1]+'_sha256']
  assert set(files)=={'metadata','labels','features'}
  h,*features=rows(files['features']); assert len(features)==n and all(len(r)==len(h)==int(x['p']) and not set(r)&{'','NA','NaN'} for r in features)
  h,*lab=rows(files['labels']);seq=list(map(str,range(1,n+1)));truth=[r[1] for r in lab]
  assert [r[0] for r in lab]==seq and set(truth)==set(seq[:k])
  obs+=n
  for m in M:
   r=runs[i,m]; A=O/'results'/(i+'__'+m); c=one(A/'checkpoint.csv')
   b=(A/'assignments.csv').read_bytes();u=(A/'fit.yml').read_bytes()
   assert sha(b)==c['assignments_sha256']==r['assignments_sha256'] and sha(u)==c['fit_sha256']
   doc=yaml.load(u,Loader=getattr(yaml,'CSafeLoader',yaml.SafeLoader));f=doc['fit']
   assert all(doc[z]==v for z,v in rel.items()) and all(r[z]==v for z,v in {**x,**keys[i]}.items()),i
   assert all(v not in ('','NA','NaN') for z,v in r.items() if z not in ('warnings','converged'))
   assert f['method']==m and f['status']==r['status']=='success' and not (f['warnings'] or f['errors'] or r['warnings'])
   versions.add(str(f['package_versions']))
   assert f['state']==states.get((i,m)) and (m=='gower_pam' or (f['converged'] and r['converged']=='TRUE' and f['rng']==["L'Ecuyer-CMRG","Inversion","Rejection"]))
   t=float(r['runtime_seconds']);assert math.isfinite(t) and t>=0 and abs(t-f['runtime_seconds'])<1e-10
   h,*a=rows(b);pred=[q[2] for q in a]
   assert h==['dataset_id','observation_id','cluster'] and [q[1] for q in a]==seq and all(q[0]==i for q in a) and set(pred)==set(seq[:k]),(i,m)
   e=pairs(truth)*pairs(pred)/(n*(n-1)/2)
   ari=(pairs(zip(truth,pred))-e)/((pairs(truth)+pairs(pred))/2-e)
   for v in [doc['ari'],float(r['ari'])]:
    assert -1<=v<=1 and abs(ari-v)<1e-12,(i,m,v,ari)
    err=max(err,abs(ari-v))
 df=pd.read_csv(R/'run_summary.csv')
 out=dict(datasets=len(ids),unique_features=len({v['feature_sha256'] for v in keys.values()}),runs=len(runs),assignments=obs*3,max_abs_ari_error=err,packages=sorted(versions),runtime_range=[df.runtime_seconds.min(),df.runtime_seconds.max()],zero_seconds=int((df.runtime_seconds==0).sum()),failures=0,warnings=0,duplicate_runs=0,missing_required=0,hash_errors=0,alignment_errors=0,invalid_ari=0,invalid_runtime=0,nonconverged_kprototypes=0,report_hashes_checked=len(read(R/'report_hashes.csv')))
 print(out);(T/'validation.json').write_text(json.dumps(out,indent=2))
if __name__=='__main__':audit()
