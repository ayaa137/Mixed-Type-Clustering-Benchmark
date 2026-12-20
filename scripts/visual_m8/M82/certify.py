from sources import *
import re,base64,zlib
from PIL import Image
import numpy as np
begin('certify')
def eq(x,y):assert math.isclose(float(x),float(y),abs_tol=1e-10,rel_tol=1e-11),(x,y)
D=rows(out/'diagnostics.csv');A=rows(out/'axes.csv');C=rows(out/'clusters.csv');I=rows(out/'identities.csv')
assert len(D)==len(A)==28 and len(I)==14 and len(C)==2*sum(int(x['K']) for x in cases)
H=(out/'M82.html').read_text(encoding='utf8')
M=(out/'M82.md').read_text(encoding='utf8')
with zipfile.ZipFile(out/'M82.docx') as w:
 assert w.testzip()==None
 hashes={hashlib.sha256(w.read(k)).hexdigest() for k in w.namelist() if k.startswith('word/media/')}
 xml=w.read('word/document.xml').decode()
 assert len(hashes)==xml.count('<w:tbl>')==H.count('<table')==14
for j,(x,src) in enumerate(verify()):
 i=x['dataset_id'];p=diag(i)
 assert I[j]['dataset']==i and I[j]['diagnostics']==sha(p/'seal.json') and all(I[j][k]==sha(f) for k,f in src.items())
 png=out/'figures'/(i+'.png')
 assert sha(png) in hashes and base64.b64encode(png.read_bytes()).decode() in H
 with Image.open(png) as im:
  assert im.size==(3200,1920) and all(round(t/.0254)==round(320/.0254) for t in im.info['dpi'])
  im.verify()
 b=png.with_suffix('.pdf').read_bytes()
 assert b.startswith(b'%PDF') and b.rstrip().endswith(b'%%EOF') and b'/Subtype /Image' not in b
 assert int(b.split(b'startxref')[-1].split()[0])==b.index(b'\nxref')+1
 y=np.array([int(t['true_cluster']) for t in rows(src['labels'])])
 for h,m in enumerate(['famd','umap']):
  guard();r=D[2*j+h];ax=A[2*j+h]
  assert r['dataset_id']==ax['dataset']==i and r['method']==ax['method']==m
  for f in ['unsupervised','supervised']:
   t,=chosen(p/(f+'.csv'),m)
   assert t.items()<=r.items()
  pts=chosen(p/('points_gower_'+m+'.csv'),m)
  counts=[round(float(t['preservation'])*15) for t in pts]
  eq(counts.count(0),r['zero_overlap'])
  eq(15*len(y)-sum(counts),r['intrusions']);eq(r['intrusions'],r['omissions'])
  eq(float(r['intrusions'])/len(y),r['mean_missed'])
  for k in ['intrusion','omission']:eq(sum(float(t[k]) for t in pts)/len(y),r['mean_'+k+'_penalty'])
  eq(1-float(r['global']),r['rank_loss'])
  subset=[t for t in C if t['dataset_id']==i and t['method']==m]
  for t,v in zip(chosen(p/'clusters.csv',m),subset,strict=True):
   assert t.items()<=v.items()
   eq(float(t['coverage'])*int(t['size']),v['eligible_points'])
  for k,z in [('size','minority_size'),('eligible_points','minority_eligible')]:eq(sum(int(t[k]) for t in subset if t['smallest']=='TRUE'),r[z])
  xy=np.array([[float(t[a]) for a in ('dim_1','dim_2')] for t in rows(src[m])])
  assert np.max(abs(xy-[float(ax['cx']),float(ax['cy'])]))<float(ax['half_span'])
  sums=np.zeros(2);ns=np.zeros(2)
  for q in range(1,len(y)):
   dist=np.hypot(*(xy[:q]-xy[q]).T);mask=y[:q]==y[q]
   sums+=[dist[mask].sum(),dist[~mask].sum()];ns+=[mask.sum(),(~mask).sum()]
  W,B=sums/ns
  eq(W,r['map_W']);eq(B,r['map_B']);eq(W/B,r['map_ratio'])
  for k in 'preservation trust continuity global minority map_ratio'.split():
   val=f"{float(r[k]):.4f}"
   assert all(val in s for s in (xml,M,H))
L=rows(out/'differences.csv')
assert len(L)==20
lookup={t['dataset_id']+' '+t['method']:t for t in D}
for t in L:
 for k in list(t)[2:]:eq(t[k],float(lookup[t['first']][k])-float(lookup[t['second']][k]))
guard();print('verified',len(C),len(D),len(L))
import sources
sources.log.close()
with (out/'SHA256SUMS').open('x') as f:
 for p in sorted(out.rglob('*')):
  if p.is_file() and p.name!='SHA256SUMS':f.write(sha(p)+'  '+p.relative_to(out).as_posix()+'\n')
