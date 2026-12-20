"""Verify a private handoff offline. Supply its extracted directory as the first argument. Python 3.11+, standard library only."""
import sys,hashlib,csv,json
from pathlib import Path
from collections import Counter
def require(ok,msg):
    if not ok:raise SystemExit('FAIL '+str(msg))
def sha(p):
    with p.open('rb') as h:return hashlib.file_digest(h,'sha256').hexdigest()
def verify(root):
    require(sha(root/'SHA256SUMS')=='a8400e8398d5aca9e66b73eec4035eb46e99ea1e6aee2a882fe411188dcd934f','Unexpected private release')
    lines=(root/'SHA256SUMS').read_text(encoding='utf-8').splitlines()
    declared={}
    for s in lines:
        digest,sep,name=s.partition('  ')
        require(sep and name not in declared and len(digest)==64 and (root/name).resolve().is_relative_to(root),name)
        declared[name]=digest
    files=list(root.rglob('*'))
    require(not any(p.is_symlink() for p in files),'symbolic link')
    actual={p.relative_to(root).as_posix() for p in files if p.is_file()}
    require(actual==set(declared)|{'SHA256SUMS'},'inventory mismatch')
    for name,h in declared.items():require(sha(root/name)==h,name)
    require(declared['protocol.md']==json.loads((root/'freeze.json').read_text())['protocol_sha256'],'freeze')
    def data(f):
        with (root/f).open(encoding='utf-8-sig',newline='') as h:return list(csv.DictReader(h))
    ids={f'v2_s{s:03}_r{j:02}' for s in range(1,241) for j in range(1,11)}
    r=data('tables/integrated.csv')
    require(len(r)==2400 and {x['dataset_id'] for x in r}==ids,'integrated IDs')
    r=data('tables/minority_matched.csv')
    require(len(r)==7200 and len({(x['dataset_id'],x['algorithm']) for x in r})==7200,'minority keys')
    require(Counter(x['eligibility'] for x in r)==dict(complete=7170,partial=9,undefined=21),'eligibility')
    for f,n in [('joint/primary_joint.csv',54),('results/M9.3/contrasts.csv',72),('results/M9.4/minority.csv',162),('results/M9.4/factors.csv',10710),('results/M9.5/agreement.csv',5832),('results/M9.5/associations.csv',13932),('results/M9.5/cases.csv',30)]:
        require(len(data(f))==n,f)
    print('PASS',len(actual),'files including SHA256SUMS')
if __name__=='__main__':verify(Path(sys.argv[1]).resolve(strict=True))