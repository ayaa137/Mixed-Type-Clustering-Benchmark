from sources import *
begin('analysis')
mean=statistics.mean
def close(x,y):assert abs(float(x)-float(y))<1e-10,(x,y)
results=[];clusters=[];audit=[]
for x,src in verify():
 i=x['dataset_id'];p=diag(i);n=int(x['n'])
 y=[r['true_cluster'] for r in rows(src['labels'])]
 assert len(y)==n and len(set(y))==int(x['K'])
 audit.append(dict(dataset=i,role=x['role'],production=x['seal'],diagnostics=sha(p/'seal.json'),**{k:sha(v) for k,v in src.items()}))
 for m in ['famd','umap']:
  guard()
  u,=chosen(p/'unsupervised.csv',m);s,=chosen(p/'supervised.csv',m)
  z=chosen(p/f'points_gower_{m}.csv',m);l=chosen(p/f'labels_gower_{m}.csv',m)
  assert len(z)==len(l)==n
  for j,(b,t) in enumerate(zip(z,l),1):
   assert int(b['observation_id'])==int(t['observation_id'])==j and t['cluster']==y[j-1]
   if int(t['eligible']):close(t['retention'],int(t['retained'])/int(t['eligible']))
   else:assert t['retention']=='NA'
  avg=lambda k:mean(float(b[k]) for b in z)
  for k in ['preservation','trust','continuity']:close(avg(k),u[k])
  close(u['preservation'],x[m+'_local']);close(u['global'],x[m+'_global_rank'])
  for a1,b1 in [('trust','intrusion'),('continuity','omission')]:close(u[a1],1-2*avg(b1)/(15*(2*n-46)))
  small=[];eligible=size=0
  for h in chosen(p/'clusters.csv',m):
   group=[t for t in l if t['cluster']==h['cluster']]
   vals=[float(t['retention']) for t in group if int(t['eligible'])]
   close(len(vals)/len(group),h['coverage'])
   if vals:close(mean(vals),h['retention'])
   else:assert h['retention']=='NA'
   if h['smallest']=='TRUE':
    size+=len(group);eligible+=len(vals)
    if vals:small.append(mean(vals))
   clusters.append(dict(h,eligible_points=len(vals)))
  if small:close(mean(small),s['minority'])
  else:assert s['minority']=='NA'
  misses=round(15*n*(1-avg('preservation')))
  results.append(dict(u,role=x['role'],n=n,intrusions=misses,omissions=misses,mean_missed=misses/n,mean_intrusion_penalty=avg('intrusion'),mean_omission_penalty=avg('omission'),zero_overlap=sum(float(b['preservation'])==0 for b in z),rank_loss=1-float(u['global']),minority_eligible=eligible,minority_size=size,**{k:v for k,v in s.items() if k not in u}))
write('diagnostics.csv',results);write('clusters.csv',clusters);write('identities.csv',audit)
keys='preservation global trust continuity minority map_ratio'.split()
def delta(a,b):
 return dict(first=a['dataset_id']+' '+a['method'],second=b['dataset_id']+' '+b['method'],**{k:float(a[k])-float(b[k]) if 'NA' not in (a[k],b[k]) else 'NA' for k in keys})
write('differences.csv',[delta(b,a) for a,b in zip(results[::2],results[1::2])]+[delta(results[j+2],results[j]) for j in [0,1,4,5,8,9]])
for r in results:print(r['dataset_id'][4:],r['method'],*[round(float(r[k]),3) if r[k]!='NA' else '-' for k in 'trust continuity minority minority_eligible minority_size ref_ratio map_ratio mean_missed zero_overlap'.split()])
