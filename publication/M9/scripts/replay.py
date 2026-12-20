"""Usage: replay.py EXTRACTED_PRIVATE_HANDOFF NEW_OUTPUT"""
import os,sys,subprocess,shutil,csv,math
from pathlib import Path
import argparse
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("handoff",type=Path)
parser.add_argument("output",type=Path)
parser.add_argument("--check-only",action="store_true")
args=parser.parse_args()
B=Path(__file__).resolve().parents[1]
if not __debug__:raise SystemExit('Use Python without optimization')
private=args.handoff.resolve(strict=True)
dest=args.output.resolve()
if dest.is_relative_to(private) or dest.is_relative_to(B.parents[1]):raise SystemExit('Output must be outside the repository and handoff')
if dest.is_relative_to(B):raise SystemExit('Choose a new directory outside the package')
def run(file,*args):
    subprocess.run([sys.executable,'-B',str(file),*map(str,args)],check=True,cwd=file.parent)
if dest.exists():raise SystemExit('Choose an unused output path')
run(B/'verify.py',private)
if args.check_only:raise SystemExit(0)
dest.mkdir(parents=True,exist_ok=False)
for f in ['protocol.md','freeze.json']:shutil.copyfile(B/f,dest/f)
shutil.copytree(private/'tables',dest/'tables')
for name in ['M9.3','M9.4','M9.5']:
    work=dest/name
    shutil.copytree(B/'scripts'/name,work)
    if name=='M9.5':
        shutil.copyfile(dest/'tables/sensitivity.npz',work/'inputs.npz')
        run(work/'results.py')
        import numpy as np
        with np.load(work/'inputs.npz',allow_pickle=False) as t:
            group,size,pts=t['group'],t['sizes'],t['points']
        with (dest/'tables/integrated.csv').open() as f:n=np.array([int(r['n']) for r in csv.DictReader(f)])
        fields='reference k support sample datasets defined partial undefined eligible_minima total_minima eligible_points points_in_included_minima points_in_all_minima'.split()
        with (work/'eligibility.csv').open('x',newline='') as h:
            wr=csv.writer(h);wr.writerow(fields)
            for j in range(18):
                for support,eligible in [('available',pts[j]>0),('common_minima',(pts>0).all(0))]:
                    count=np.bincount(group[eligible],minlength=2400);total=np.bincount(group)
                    for tag,I in [('all',n>0),('n100',n==100),('n1000',n==1000)]:
                        sub=eligible&I[group]
                        wr.writerow([['gower','rms','unordered'][j//6],['5','10','15','20','30','relative'][j%6],support,tag,I.sum(),sum(count[I]>0),sum((count[I]>0)&(count[I]<total[I])),sum(count[I]==0),sub.sum(),I[group].sum(),pts[j,sub].sum(),size[sub].sum(),size[I[group]].sum()])
    else:
        run(work/('compute.py' if name=='M9.3' else 'analyze.py'))
        run(work/'finish.py')
    for f in (private/'results'/name).glob('*.csv'):

        with f.open(newline='') as a,(work/f.name).open(newline='') as b:
            import itertools
            for line,(x,y) in enumerate(itertools.zip_longest(csv.reader(a),csv.reader(b)),1):
                assert x and y and len(x)==len(y),(f.name,line)
                for u,v in zip(x,y):
                    if u!=v:assert math.isclose(float(u),float(v),abs_tol=2e-10,rel_tol=0),(f.name,line,u,v)
    print(name,'numeric replay passed')
run(B/'scripts/figures.py',dest/'joint',dest)
