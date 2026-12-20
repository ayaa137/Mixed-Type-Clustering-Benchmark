"""Offline verifier for an extracted M10 delivery. Python 3.11+ standard library only."""
import csv,hashlib,itertools,json,math,statistics,sys
from collections import Counter,defaultdict
from pathlib import Path
D=Path(__file__).resolve().parent
def check(ok,key):
    if not ok:raise ValueError(str(key))
def sha(f):
    with f.open('rb') as h:return hashlib.file_digest(h,'sha256').hexdigest()
def read(s):
    with (D/(s+'.csv')).open(encoding='utf-8-sig',newline='') as h:return list(csv.DictReader(h))
def check_manifest(name):
    lines=(D/name).read_text().splitlines();names=set()
    for line in lines:
        path=line[66:];p=D/path
        check(path not in names and p.parent==D and not p.is_symlink() and sha(p)==line[:64],path)
        names.add(path)
    return names
def adjusted(a,b):
    def pairs(v):return sum(n*(n-1)//2 for n in Counter(v).values())
    n=len(a)*(len(a)-1)//2
    x=pairs(a);y=pairs(b);joint=pairs(zip(a,b))
    return (2*joint*n-2*x*y)/((x+y)*n-2*x*y)
def same(a,b):
    return len(set(zip(a,b)))==len(set(a))==len(set(b))
def close(a,b):check(math.isclose(float(a),float(b),rel_tol=0,abs_tol=1e-12),(a,b))
def statcheck(r,x,p=''):
    x=sorted(x);n=len(x);mu=math.fsum(x)/n
    vals=[mu,(x[n//2]+x[(n-1)//2])/2,math.sqrt(math.fsum((v-mu)**2 for v in x)/(n-1)),x[0],x[-1],x[-1]-x[0]]
    for k,v in zip(('mean','median','sd','min','max','range'),vals):close(r[p+k],v)
def test():
    seal='5589646d789d47e2082c2915921474621e854117807eba59d193c16b3f52a797'
    check(sha(D/'FREEZE.sha256')==seal,'freeze digest')
    check(len(check_manifest('FREEZE.sha256'))==8,'freeze')
    sel=read('selection');ids=[r['dataset_id'] for r in sel];modes=['huang','gower_kproto']
    vec='431042401230210103324314'
    check(len(sel)==len(set(ids))==24,'sample size')
    for j,(s,(a,b,c,h)) in enumerate(zip(sel,itertools.product(range(2),range(2),range(2),range(3)))):
        sc=2+120*a+60*b+30*c+10*h+2*int(vec[j]);rep=1+(7*j+3)%10
        check(s['dataset_id']==f'v2_s{sc:03}_r{rep:02}' and int(s['repetition'])==rep and float(s['PiLow'])==1,'design')
        check((int(s['K']),int(s['n']),int(s['p']),s['composition'],float(s['BarOmega']))==([3,8][a],[100,1000][b],[3,9][c],'COE'[h],[.01,.03,.05,.075,.1][int(vec[j])]),'factors')
    keys=read('release_keys');jobs=read('streams');fits=read('fits');pam=read('pam')
    check([k['dataset_id'] for k in keys]==ids==[r['dataset_id'] for r in pam],'registry')
    check(len(jobs)==len(fits)==len({tuple(j['s'+str(t)] for t in range(7)) for j in jobs})==240,'streams')
    expected=[(i,m,str(u)) for i in ids for m in modes for u in range(1,6)]
    for j,(job,fit,key) in enumerate(zip(jobs,fits,expected)):
        for t in (job,fit):
            check((t['dataset_id'],t['method'],t['initialization'])==key and int(t['job'])==j+1 and int(t['stream'])==2401+j,'fit keys')
        check(fit['feature_sha256']==keys[j//10]['feature_sha256'] and fit['freeze_sha256']==seal and fit['status']=='success' and fit['converged']=='TRUE' and not fit['errors'],'status')
        check(int(fit['nstart'])==20 and int(fit['iter_max'])==100 and 0<=int(fit['iterations'])<=100 and float(fit['elapsed_seconds'])>=0,'fit contract')
    parts={}
    for r in read('partitions'):
        i=r['dataset_id'];k=i,r['method'],r['initialization'];a=r['partition'];s=sel[ids.index(i)]
        check(k not in parts and len(a)==int(s['n']) and set(a)==set(str(j) for j in range(1,int(s['K'])+1)),'partition')
        parts[k]=a
    check(set(parts)==set(expected)|{(i,'gower_pam','0') for i in ids},'complete partitions')
    check(adjusted('1122','2211')==1 and same('1122','2211') and adjusted('1122','1212')==-.5 and not same('1122','1212'),'ARI fixtures')
    pairs=read('pairwise');errors=[];eq=Counter();scores=defaultdict(list);seen=set()
    for r in pairs:
        i,m,u,v=(r[s] for s in ('dataset_id','method','first','second'))
        check((i,m,u,v) not in seen and m in modes and 1<=int(u)<int(v)<=5,'pair')
        seen.add((i,m,u,v));a=parts[i,m,u];b=parts[i,m,v]
        z=adjusted(a,b);errors.append(abs(z-float(r['ari'])));scores[i,m].append(z)
        check((r['identical']=='TRUE')==same(a,b)==(z==1),'permutation equality')
        eq[i,m]+=int(z==1)
    check(len(seen)==480 and max(errors)<1e-12,'pairwise ARI')
    cross=defaultdict(list);seen=set()
    for t in read('pam_agreement'):
        i,m,u=t['dataset_id'],t['method'],t['initialization'];check((i,m,u) not in seen,'duplicate PAM')
        seen.add((i,m,u));z=adjusted(parts[i,m,u],parts[i,'gower_pam','0']);close(z,t['ari_vs_pam']);cross[i,m].append(z)
    check(seen==set(expected),'PAM agreement')
    mu={k:math.fsum(v)/10 for k,v in scores.items()}
    tab=read('datasets');check(len(tab)==len({(r['dataset_id'],r['method']) for r in tab})==48,'datasets')
    for t in tab:
        k=t['dataset_id'],t['method'];statcheck(t,scores[k]);close(t['identical_fraction'],eq[k]/10)
        check(int(t['identical_pairs'])==eq[k] and int(t['all_five_identical'])==(eq[k]==10),'identity totals')
        close(t['mean_agreement_with_pam'],statistics.mean(cross[k]))
    tab=read('methods')+read('factors')
    groups={('overall','all')}|{(f,r[f]) for r in sel for f in ('K','n','p','composition','BarOmega')}
    check(len(groups)==15 and len(tab)==len(groups)*len(modes) and {(r['factor'],r['level'],r['method']) for r in tab}=={(f,l,m) for f,l in groups for m in modes},'factor levels')
    def subset(r):return [s['dataset_id'] for s in sel if r['factor']=='overall' or s[r['factor']]==r['level']]
    for t in tab:
        ks=[(i,t['method']) for i in subset(t)];vals=[v for k in ks for v in scores[k]]
        statcheck(t,[mu[k] for k in ks],'dataset_');statcheck(t,vals,'pair_')
        check(int(t['datasets'])==len(ks) and int(t['comparisons'])==len(vals) and int(t['identical_pairs'])==vals.count(1) and int(t['all_five_identical'])==sum(eq[k]==10 for k in ks),'group totals')
        close(t['identical_fraction'],vals.count(1)/len(vals));close(t['mean_agreement_with_pam'],statistics.mean(v for k in ks for v in cross[k]))
    delta={i:mu[i,modes[1]]-mu[i,modes[0]] for i in ids}
    for t in read('paired_datasets'):close(delta[t['dataset_id']],t['gower_minus_huang'])
    for t in read('paired_summary'):
        vals=[delta[i] for i in subset(t)];statcheck(t,vals)
        check(int(t['gower_higher'])==sum(v>1e-12 for v in vals) and int(t['equal'])==sum(abs(v)<=1e-12 for v in vals) and int(t['huang_higher'])==sum(v< -1e-12 for v in vals),'paired directions')
    return dict(datasets=24,stochastic_fits=240,distinct_streams=240,successful=240,converged=240,failures=0,fits_with_warnings=sum(bool(t['warnings']) for t in fits),pam_references=24,stability_pairs=480,pam_agreements=240,max_ari_error=max(errors),factor_groups=len(groups)-1)
if __name__=='__main__':
    listed=check_manifest('SHA256SUMS')
    check({f.name for f in D.iterdir()}==listed|{'SHA256SUMS'},'inventory')
    check(test()==json.loads((D/'validation.json').read_text())['results'],'validation record')
    print('PASS',len(listed)+1,'files, 240 fits, 480 stability pairs and 240 PAM comparisons')