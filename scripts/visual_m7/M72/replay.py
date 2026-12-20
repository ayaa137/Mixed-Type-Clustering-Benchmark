import analysis as a
import hashlib,statistics,math,json
a.start("replay")
np=a.np
out=a.out
data,F=a.source()
rows=list(a.read(out/"intervals.csv"))
R=np.load(out/"full.npy",mmap_mode="r")
assert R.shape==(10000,173)
def mask(s):
 if s.startswith("omega"):return ("BarOmega",float(s[5:]),.01)
 return {"n":("n",1000,100),"p":("p",9,3),"K":("K",8,3),"native":("PiLow",.05,1),"O-C":("composition","O","C"),"E-C":("composition","E","C")}[s]
def decode(r):
 name=r["target"].split("/")
 if len(name)>2:
  d=data[tuple(name[:3])]
  keep=np.isfinite(d).all(1) if len(name)==4 else np.ones(240,bool)
  return d,keep/keep.sum()
 metric,formula=name
 k="all_k" if metric=="global" else "k15"
 d=data["gower",k,metric]
 terms=formula.split("*")
 if terms[0].endswith("-gower"):d=data[terms.pop(0).split("-")[0],k,metric]-d
 elif terms[0]=="relative-k15":terms.pop(0);d=data["gower","relative_5pct",metric]-d
 w=np.ones(240)
 for t in terms:
  f,hi,lo=mask(t);v=F[f] if isinstance(hi,str) else F[f].astype(float)
  w*=np.where(v==hi,1,np.where(v==lo,-1,0))
 return d,w*(2**len(terms)/sum(w!=0))
targets=[decode(r) for r in rows]
err=0
def check(x,y):
 global err
 assert abs(x-y)<1e-10,(x,y)
 err=max(err,abs(float(x-y)))
for j,(d,w) in enumerate(targets):
 a.sample()
 means=[];vars=[]
 for u,z in zip(w,d):
  if u==0:continue
  t=z[np.isfinite(z)].tolist()
  means.append(u*statistics.mean(t));vars.append(u*u*statistics.variance(t)/len(t))
 check(math.fsum(means),float(rows[j]["estimate"]))
 check(math.sqrt(math.fsum(vars)),float(rows[j]["analytical_se"]))
# Form counts by repeated increments for every draw, independently of bincount.
# Compute complete-cell means from uncentered observations, reconstruct incomplete cells directly.
A=np.stack([x for x,w in targets],axis=0)
W=np.stack([w for x,w in targets])
N=np.isfinite(A).sum(2)
P=np.nanmean(A,axis=2)
C=np.where(N==10,W,0)
matrix=(np.nan_to_num(A)*C[:,:,None]).reshape(173,-1)
offset=(P*C).sum(1)
ii,jj=np.where((N<10)&(W!=0))
bit=np.random.PCG64(20261219072)
carry=np.array([],dtype=np.uint8)
h=hashlib.sha256()
for i in range(0,10000,25):
 a.sample()
 # Reconstruct each original 50-replicate call from raw words.
 if i%50==0:
  buf=np.concatenate([carry,bit.random_raw(16000).view(np.uint8)])
  product=buf.astype(np.uint16)*10
  accepted=np.flatnonzero(product%256>=6)[:120000]
  assert len(accepted)==120000
  carry=buf[4*(accepted[-1]//4+1):]
  draws=(product[accepted]//256).astype(np.uint8).reshape(50,240,10)
 ix=draws[i%50:i%50+25]
 h.update(ix.tobytes())
 cnt=np.zeros((6000,10))
 for col in ix.reshape(6000,10).T:cnt[np.arange(6000),col]+=1
 V=(cnt.reshape(25,2400)@matrix.T/10-offset)*math.sqrt(10/9)
 Y=A[ii[:,None,None],jj[:,None,None],ix[:,jj,:].transpose(1,0,2)]
 with np.errstate(invalid="ignore"):
  extra=(np.nanmean(Y,axis=2)-P[ii,jj,None])*W[ii,jj,None]*np.sqrt(N[ii,jj,None]/(N[ii,jj,None]-1))
 np.add.at(V.T,ii,extra)
 assert np.array_equal(np.isnan(V),np.isnan(R[i:i+25]))
 check(np.nanmax(abs(V-R[i:i+25])),0.)
assert h.hexdigest()==(out/"full_rng.txt").read_text()
se=np.array([float(r["analytical_se"]) for r in rows])
for j,r in enumerate(rows):
 a.sample()
 sel=[k for k,t in enumerate(rows) if k==j or r["family"]!="pointwise" and t["family"]==r["family"]]
 mx=np.sort(np.abs(R[:,sel]/se[sel]).max(axis=1))
 m=np.isfinite(mx).sum();assert 10000-m==int(r["undefined"])
 q=.95*(m-1);v=mx[int(q)]+(q-int(q))*(mx[int(q)+1]-mx[int(q)])
 est=float(r["estimate"])
 check(v,float(r["critical"]))
 for sign,col in [(-1,"lower"),(1,"upper")]:check(est+sign*v*se[j],float(r[col]))
 check(np.nanstd(R[:,j],ddof=1),float(r["corrected_se"]))
 if r["adjusted_p"]:check((1+np.count_nonzero(mx>=abs(est/se[j])))/10001,float(r["adjusted_p"]))
summary=dict(max_error=err,draw_sha256=h.hexdigest(),replicate_target_values=R.size,targets=len(rows),undefined=int(np.isnan(R).sum()),max_complete_se_gap=max(abs(float(r["corrected_se"])/float(r["analytical_se"])-1) for r in rows if int(r["valid_pairs"])==10*int(r["cells"])))
print(summary)
with (out/"verification.json").open("x") as f:json.dump(summary,f,indent=2)
a.finish()
