"""Collect verified private checkpoints plus one archived deterministic PAM partition per dataset."""
import csv,sys,hashlib,io,json,os
from pathlib import Path
from select_design import D,read,sha,write,design
def require(test,why):
    if not test:raise ValueError(why)
def assignment(f,n,k,i=None):
    rows=read(f)
    require(len(rows)==n and [int(r['observation_id']) for r in rows]==list(range(1,n+1)),f)
    if i:require(all(r['dataset_id']==i for r in rows),i)
    labels=[int(r['cluster']) for r in rows]
    require(set(labels)==set(range(1,k+1)),f)
    return ''.join(map(str,labels))
def collect(root):
    import yaml
    v=root/'v2';o=v/'output'
    freeze=sha(D/'FREEZE.sha256')
    require(freeze=='5589646d789d47e2082c2915921474621e854117807eba59d193c16b3f52a797','freeze')
    for s in (D/'FREEZE.sha256').read_text().splitlines():require(sha(D/s[66:])==s[:64],s)
    for r in read(D/'source_hashes.csv'):require(sha(root/r['path'])==r['sha256'],r['path'])
    rows=read(D/'selection.csv');keys=read(D/'release_keys.csv');jobs=read(D/'streams.csv')
    summary=o/'summaries/report-30f411317b6f/run_summary.csv'
    require(sha(summary)=='0796e042f7a90c4f783c1c176010f256b436cf7642b585fd957dcb5161f2bbe4','certified summary')
    chosen={r['dataset_id'] for r in rows}
    with summary.open() as f:
        pam={r['dataset_id']:r for r in csv.DictReader(f) if r['method']=='gower_pam' and r['dataset_id'] in chosen}
    fits=[];refs=[];parts=[]
    for j,(r,key) in enumerate(zip(rows,keys)):
        i=r['dataset_id'];n=int(r['n']);k=int(r['K']);data=o/'data'/i
        require(i==key['dataset_id'] and float(r['PiLow'])==1 and pam[i]['status']=='success',i)
        require(sha(o/'releases'/(i+'.csv'))==key['marker_sha256'],i)
        for t,fn in [('manifest','manifest.csv'),('metadata','metadata.yml'),('feature','features.csv')]:
            require(sha(data/fn)==key[t+'_sha256'],fn)
        for field in ('feature_sha256','manifest_sha256','label_sha256'):require(key[field]==pam[i][field],i)
        require(hashlib.sha256(''.join(f'{a}\n' for a in range(1,n+1)).encode()).hexdigest()==key['observation_ids_sha256'],i)
        ref=o/'results'/(i+'__gower_pam')
        chk,=read(ref/'checkpoint.csv')
        require(sha(ref/'fit.yml')==chk['fit_sha256'] and sha(ref/'assignments.csv')==pam[i]['assignments_sha256']==chk['assignments_sha256'],i)
        log=yaml.safe_load((ref/'fit.yml').read_bytes())
        m=log['fit']
        require(log['dataset_id']==i and m['method']=='gower_pam' and m['state'] is None and m['status']=='success' and m['parameters']['pam']['variant']=='original' and m['parameters']['pam']['do.swap'],i)
        labels=assignment(ref/'assignments.csv',n,k,i)
        refs.append(dict(dataset_id=i,method='gower_pam',n=n,K=k,source='certified V2',rng='deterministic',**chk))
        parts.append(dict(dataset_id=i,method='gower_pam',initialization=0,n=n,K=k,partition=labels))
        for job in jobs[j*10:j*10+10]:
            path=D/'checkpoints'/('%03d'%int(job['job']))
            hs=(path/'sums').read_text().splitlines()
            require([sha(path/f) for f in ('fit.csv','partition.csv')]==hs,path)
            t,=read(path/'fit.csv')
            require(all(t[f]==job[f] for f in ('job','dataset_id','method','initialization','stream')) and t['dataset_id']==i and t['freeze_sha256']==freeze and t['feature_sha256']==key['feature_sha256'],path)
            require(t['status']=='success' and t['converged']=='TRUE' and not t['errors'] and int(t['iterations'])<=100 and float(t['PiLow'])==1 and t['nstart']=='20' and t['iter_max']=='100',path)
            labels=assignment(path/'partition.csv',n,k)
            fits.append(dict(**t,fit_sha256=hs[0],partition_sha256=hs[1]))
            parts.append(dict(dataset_id=i,method=t['method'],initialization=t['initialization'],n=n,K=k,partition=labels))
    require((len(fits),len(refs),len(parts))==(240,24,264),'fit counts')
    write('fits.csv',fits);write('pam.csv',refs);write('partitions.csv',parts)
    print('Collected',len(fits),'stochastic and',len(refs),'certified reference partitions')
if __name__=='__main__':collect(Path(sys.argv[1]).resolve())