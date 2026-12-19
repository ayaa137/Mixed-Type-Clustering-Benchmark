from evidence import *
import evidence,base64,xml.etree.ElementTree as ET,re,html
from PIL import Image
begin('independent')
assert [r['entries'] for r in confirm()]==[50,53]
R=rows(a/'datasets.csv')
ids={r['dataset_id']:r for r in R}
assert len(R)==len(ids)==2400
keys='famd_local umap_local famd_global_rank umap_global_rank'.split()
def classify(G,q):
 cuts=[statistics.quantiles([float(r[k]) for r in G],n=100,method='inclusive')[q-1] for k in keys]
 ans={}
 for r in G:
  x,y,z,w=[float(r[k])<=v for k,v in zip(keys,cuts)]
  ans[r['dataset_id']]=(x and y,z and w)
 return ans
sets={}
for t in rows(out/'thresholds.csv'):
 q=int(t['Tail'][:-1]);by=t['Calibration']=='Within size'
 groups=[[r for r in R if r['n']==n] for n in ('100','1000')] if by else [R]
 val={k:v for g in groups for k,v in classify(g,q).items()}
 sets[q,by]={i for i,v in val.items() if all(v)}
 assert [sum(x) for x in zip(*val.values())]+[len(sets[q,by])]==[int(t[k]) for k in ['Local','Global','All four']]
 guard()
A=sets[10,False];B=sets[10,True]
assert (len(A),len(B),len(A&B))==(42,32,29)
assert all((ids[i]['n'],ids[i]['p'],ids[i]['composition'])==('1000','9','C') for i in A)
def diff(r,g):return float(r['umap_'+g])-float(r['famd_'+g])
wins=[];op=[];groups=collections.defaultdict(list)
for r in R:
 l=diff(r,'local');g=diff(r,'global_rank')
 if l<0:wins.append(r);assert g<0 and r['p']=='3'
 if l*g<0:op.append(r);assert l>0
 groups[r['scenario_id'][3:].upper()].append(r)
 if r['both_local']=='1' or r['both_global_rank']=='1':assert r['p']=='9'
assert len(wins)==111 and len(op)==1407 and len(groups)==240 and all(len(v)==10 for v in groups.values())
assert sum(int(r['both_local']) for r in R)==97 and sum(int(r['both_global_rank']) for r in R)==87
assert (97-42,87-42,97+87-42)==(55,45,142)
assert abs(1407/24-58.63)<=.00501 and 42/24==1.75
for k,l,counts in [('K',[3,8],[7,35]),('PiLow',[.05,1],[21,21]),('BarOmega',[.01,.03,.05,.075,.1],[0,0,8,12,22])]:
 for v,count in zip(l,counts):
  group=[r for r in R if float(r[k])==v]
  assert len(group)==2400//len(l) and sum(r['dataset_id'] in A for r in group)==count
tests=[('n',1000,100,'p',9,3),('K',8,3,'BarOmega',.1,.01),('composition','O','C','BarOmega',.1,.01),('K',8,3,'PiLow',.05,1),('BarOmega',.1,.01,'PiLow',.05,1)]
for line,(k,h,l,z,v,w) in zip(rows(out/'interactions.csv'),tests,strict=True):
 for F,col in [(A,'Pooled'),(B,'Within size')]:
  def rate(x,y):return statistics.mean(r['dataset_id'] in F for r in R if (r[k] if k=='composition' else float(r[k]))==x and float(r[z])==y)
  assert abs(float(line[col])-100*(rate(h,v)-rate(l,v)-rate(h,w)+rate(l,w)))<.00051
 guard()
assert len(set(i[:7] for i in A))==9
for r in rows(out/'scenarios.csv'):
 G=groups[r['Scenario']]
 assert sum(t['dataset_id'] in A for t in G)==int(r['All four'])
 for k,col in [('local','Local gap'),('global_rank','Global gap')]:
  v=[diff(t,k) for t in G]
  assert r[col]==f'{statistics.mean(v):+.4f} ({statistics.stdev(v):.4f})'
for k,u,v,o,p in [('S217',6,3,.075,.05),('S219',8,8,.1,.05),('S220',10,10,.1,1)]:
 G=groups[k]
 assert all(r in op and float(r['BarOmega'])==o and float(r['PiLow'])==p for r in G)
 assert [sum(t['dataset_id'] in F for t in G) for F in (A,B)]==[u,v]
assert round(2400/42,2)==57.14
geo=collections.defaultdict(set)
for j,r in enumerate(stream(a/'membership.csv')):
 if j%3000==0:guard()
 if r['scope']=='pooled' and r['tail_pct']=='10' and r['all_four']=='1':geo[r['reference'],r['k']].add(r['dataset_id'])
for line,g in zip(rows(out/'geometry.csv'),['gower','rms','unordered'],strict=True):
 for k,v in list(line.items())[1:]:assert len(geo[g,k.lower()])==int(v)
assert geo['gower','15']==A and len(A&geo['gower','relative'])==27 and len(A&geo['rms','15'])==31
assert not A&geo['unordered','15'] and all(ids[i]['composition']=='O' for i in geo['unordered','15'])
print('grid verified')
D=rows(b/'diagnostics.csv');C=rows(b/'clusters.csv')
trace=[t['dataset_id'] for t in rows(a/'selection_trace.csv') if t['rank']=='1']
for t,x in zip(rows(out/'cases.csv'),rows(a/'cases.csv'),strict=True):
 i=x['dataset_id'];assert i in trace and t['Case']==i[3:].replace('_',' ').upper()
 for j,m in enumerate(['famd','umap']):
  r,=[z for z in D if z['dataset_id']==i and z['method']==m]
  small=[z for z in C if z['dataset_id']==i and z['method']==m and z['smallest']=='TRUE']
  assert t['Eligible']=='/'.join(str(sum(int(z[k]) for z in small)) for k in ['eligible_points','size'])
  for col,num in [('Local',float(ids[i][m+'_local'])),('Global',float(ids[i][m+'_global_rank'])),('Minority',statistics.mean(float(z['retention']) for z in small if z['retention']!='NA'))]:
   assert abs(float(t[col].split(' / ')[j])-num)<.000501
  assert abs(float(r['mean_missed'])-15*(1-float(r['preservation'])))<1e-9
  assert abs(float(r['map_W'])/float(r['map_B'])-float(r['map_ratio']))<1e-9
assert len(trace)==14 and len(D)==28
for j,k,v in [(4,'mean_missed',[13.941,10.633]),(4,'zero_overlap',[430,12]),(4,'trust',[.657,.824]),(4,'continuity',[.773,.794]),(8,'map_ratio',[.783,.772,.696,.716]),(20,'ref_ratio',[.515]),(21,'map_ratio',[1.030]),(22,'mean_missed',[.244,2.015]),(22,'zero_overlap',[3,0])]:
 assert all(abs(float(D[j+h][k])-w)<.000501 for h,w in enumerate(v)),(j,k)
md=(out/'M83.md').read_text(encoding='utf8')
H=(out/'M83.html').read_text(encoding='utf8')
with zipfile.ZipFile(out/'M83.docx') as z:
 assert z.testzip() is None
 doc=ET.fromstring(z.read('word/document.xml'))
 media={hashlib.sha256(z.read(p)).hexdigest() for p in z.namelist() if p.startswith('word/media/')}
assert len(media)==4 and H.count('<img ')==4 and H.count('<table')==5
assert not re.search(r'(?:src|href)="(?:https?:|file:|\.\.)',H)
for name in ['paired_fidelity','membership_changes','repetitions','S219_R05']:
 guard()
 for ext in ['.png','.pdf']:
  p=out/(name+ext);original=a/p.name if name!='S219_R05' else b/'figures'/('v2_s219_r05'+ext)
  assert sha(p)==sha(original)
  if ext=='.png':
   with Image.open(p) as im:im.verify()
   assert sha(p) in media and base64.b64encode(p.read_bytes()).decode() in H and p.name in md
  else:assert p.read_bytes().rstrip().endswith(b'%%EOF')
def norm(v):return ' '.join(v.split())
plain=norm(html.unescape(re.sub('<[^>]*>','',H)))
word=norm(' '.join(t.text or '' for t in doc.iterfind('.//{*}t')))
for t in rows(out/'citations.csv'):
 assert sha(root/t['directory']/t['file'])==t['sha256']
 for s in [md,plain,word]:assert t['file'] in s and '['+t['key']+']' in s
for table,n in zip(doc.findall('.//{*}tbl'),['thresholds','geometry','interactions','scenarios','cases'],strict=True):
 expected=rows(out/(n+'.csv'))
 actual=[[norm(''.join(v.text or '' for v in cell.findall('.//{*}t'))) for cell in row.findall('{*}tc')] for row in table.findall('{*}tr')]
 assert actual==[list(expected[0])]+[list(v.values()) for v in expected],n
 for line in actual:
  for item in line:assert item in md and item in plain,item
print('cases, citations, tables and figures verified')
guard();evidence.log.close()
with (out/'SHA256SUMS').open('x') as f:
 for p in sorted(out.iterdir()):
  if p.name!='SHA256SUMS':f.write(sha(p)+'  '+p.name+'\n')
