"""Use the publication numerical replay driver with verified V2 inputs."""
from pathlib import Path
import sys, yaml, numpy as np, pandas as pd
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'M5'))
from audit import B,O,R,T,M,rows
D=T.parent/'M5.1'
def save(df,name):
    df.to_csv(D/(name+'.csv'),index=False,float_format='%.10g')

def match(c):
    a,b=c.sum(1),c.sum(0)
    den=a[:,None]+b
    best=(2*c/den).argmax(1)
    i=np.arange(len(a))
    # Integer cross products preserve all exact maxima, regardless of label order.
    hits=c*den[i,best,None]==den*c[i,best,None]
    return np.column_stack([hits.sum(1),*((hits*v).sum(1)/hits.sum(1)
        for v in (c/b,c/a[:,None],2*c/den))])

def labels(path,i,n,k,fit=False):
    data=rows(path.read_bytes())
    next(data)
    z=[int(r[-1])-1 for j,r in enumerate(data,1)
       if int(r[-2])==j and (not fit or r[0]==i)]
    assert len(z)==n and set(z)==set(range(k)),i
    return np.array(z)

def extract():
    paired=pd.read_csv(T/'paired.csv')
    assert len(paired)==paired.dataset_id.nunique()==2400
    clusters=[]; cov=[]; states=set()
    for x in paired.itertuples():
        i,k,n,p=x.dataset_id,x.K,x.n,x.p
        base=O/'data'/i
        y=labels(base/'labels.csv',i,n,k)
        doc=yaml.load((base/'metadata.yml').read_bytes(),Loader=getattr(yaml,'CSafeLoader',yaml.SafeLoader))
        assert doc['dataset_id']==i and doc['rng']['stream_index']==x.stream_index
        states.add(tuple(doc['rng']['states']['mixture']))
        g=doc['generation']
        sizes=np.bincount(y)
        assert list(sizes)==list(g['cluster_counts'].values())
        S=np.array(g['covariances'],float)
        assert S.shape==(k,p,p) and np.allclose(S,S.transpose(0,2,1))
        u,v=np.triu_indices(p,1)
        rho=abs(S[:,u,v]/np.sqrt(S[:,u,u]*S[:,v,v]))
        assert np.isfinite(rho).all() and rho.max()<=1+1e-10
        for j,r in enumerate(rho):
            cov.append((i,j+1,len(r),(r>1e-12).sum(),r.mean(),r.max(),(r>=.5).sum()))
        for m in M:
            z=labels(O/'results'/(i+'__'+m)/'assignments.csv',i,n,k,True)
            c=np.bincount(k*y+z,minlength=k*k).reshape(k,k)
            scores=match(c)
            assert np.allclose(scores,match(c[::-1,::-1])[::-1])
            for j,(ties,pr,rc,f) in enumerate(scores):
                clusters.append((i,m,j+1,sizes[j],int(sizes[j]==sizes.min()),int(ties),pr,rc,f))
    assert len(states)==2400
    a=pd.DataFrame(clusters,columns='dataset_id method true_cluster size smallest best_matches precision recall f1'.split())
    b=pd.DataFrame(cov,columns='dataset_id true_cluster pairs abs_rho_gt_1e_12 mean_abs_rho max_abs_rho abs_rho_ge_0_5'.split())
    assert len(a)==3*len(b)==3*paired.K.sum()
    save(a,'clusters');save(b,'covariance')
    print(len(a),len(b),b.sum(numeric_only=True),b.mean_abs_rho.mean(),b.max_abs_rho.describe(),a.best_matches.value_counts())
if __name__=='__main__':extract()
