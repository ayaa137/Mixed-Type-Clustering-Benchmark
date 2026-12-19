from evidence import *
import subprocess
begin('synthesis')
confirm()
S=rows(a/'screens.csv');D=rows(b/'diagnostics.csv');X=rows(a/'cases.csv')
sc=[t for t in rows(a/'scenarios.csv') if t['scope']=='pooled' and int(t['all_four'])]
def short(i):return i[3:].replace('_',' ').upper()
def screen(g,k,t=10,s='pooled'):
 r,=[r for r in S if [r[z] for z in ('reference','k','tail_pct','scope')]==[g,str(k),str(t),s]]
 return r
def table(name,head,body):
 data=[dict(zip(head.split('|'),line,strict=True)) for line in body]
 write(name+'.csv',data)
 return '\n| '+head.replace('|',' | ')+' |\n|:--|'+'--:|'*head.count('|')+'\n'+''.join('| '+' | '.join(map(str,t.values()))+' |\n' for t in data)+'\n'
def picture(name,title):
 for ext in ['.pdf','.png']:
  with (out/(name+ext)).open('xb') as f:shutil.copyfileobj((a/(name+ext)).open('rb'),f)
 return f'\n![{title}]({name}.png){{width=6.1in}}\n\n'
text="""---
title: "When mixed-data maps lose local and global structure"
subtitle: "M8.3 · Full-grid evidence and 14 comparative case studies"
lang: en
---

# Principal finding

The methods ranked differently on local and global fidelity in **1,407 of 2,400 datasets (58.63%)**. Only **42 (1.75%)** scored in the lowest decile on all four measures. A trade-off between competing strengths was much more common than joint difficulty. In S217, S219 and S220 all 30 repetitions favored Gower–UMAP locally and FAMD globally, yet 24 met the all-four criterion [A, D].

These frequencies describe the fixed benchmark. A low score records fidelity loss relative to other completed maps. It does not indicate an execution failure or establish a minimum acceptable score for an application.

# Full-grid evidence

## What the screen measures

Each of 240 scenarios contributes ten generated datasets. The experimental unit is one dataset with paired maps. Local preservation is the mean fraction of the 15 nearest Gower neighbors retained in the map. Global agreement is Spearman correlation over unordered pairs of original and mapped distances. Canonical observation order resolves neighborhood ties and average ranks handle distance ties [A].

For each method and metric, the screen includes scores at or below the empirical quantile, interpolated at zero-based position (N − 1)q. Joint local difficulty requires both local scores to enter their own lower tails. Joint global difficulty uses both global scores. All-four difficulty requires both events. Ranking disagreement requires opposite nonzero signs of the two method differences.

The pooled decile identified 97 joint local and 87 joint global cases. Of these, 55 were local only, 45 global only and 42 shared. Across the grid, 142 datasets met at least one joint criterion. All 1,407 disagreements favored Gower–UMAP locally and FAMD globally. All 111 strict FAMD local wins also favored FAMD globally [A].
"""
text+=picture('paired_fidelity','Figure 1. Paired scores on the full grid. The diagonal marks equality. Orange highlights the intersection of the four lower tails [A].')
text+="""## Threshold and reference sensitivity

**Table 1. Joint lower-tail counts among 2,400 datasets [B].** Within-size calibration estimates separate thresholds at each sample size before combining counts.
"""
text+=table('thresholds','Calibration|Tail|Local|Global|All four',[[label,str(q)+'%',*[r[z] for z in ['both_local','both_global_rank','all_four']]] for q in (5,10,20) for s,label in [('pooled','Pooled'),('by_n','Within size')] for r in [screen('gower',15,q,s)]])
text+="""At the decile, calibration within sample size retained 29 of the original 42, with 13 departures and three additions. Random neighborhoods have expected overlap fraction 15/(n − 1). Fixed neighborhood size therefore represents different fractions of the candidate set at n = 100 and n = 1,000.

**Table 2. Pooled decile all-four counts by reference and neighborhood [B].** Relative neighborhoods use 5 and 50 neighbors respectively. Each column reassesses the same maps.
"""
ks=[5,10,15,20,30,'relative']
text+=table('geometry','Geometry|5|10|15|20|30|Relative',[[label,*[screen(g,k)['all_four'] for k in ks]] for g,label in [('gower','Gower'),('rms','Ordered RMS'),('unordered','Unordered RMS')]])
text+="""Gower produced 42 cases under both fixed 15 and relative neighborhoods, with only 27 in common. Equal counts can conceal substantial turnover. Ordered root-mean-square distance gives each feature equal weight and respects ordinal rank gaps. The unordered variant scores unequal ordinal levels as mismatches. At 15 neighbors the ordered screen retained 31 of the original cases. The unordered screen identified 83 ordinal cases with no overlap with the original 42 [B].

Changing the treatment of ordinal features also changes pooled cutoffs for nominal datasets. Membership can therefore change even where individual scores do not. Gower is the fitting geometry for Gower–UMAP. The alternatives test dependence on the evaluation definition. None provides universally neutral ground truth.
"""
text+=picture('membership_changes','Figure 2. Membership relative to the primary screen. Counts across settings share datasets [B].')
text+="""## Factors and their joint patterns

All 42 cases had 1,000 observations, nine features and nominal nonnumerical variables. Both joint screens occurred exclusively at nine features. All 111 FAMD local wins occurred at three features. Eight clusters accounted for 35 of 1,200 cases compared with seven of 1,200 at three clusters. The two proportion regimes each contributed 21 of 1,200. Across increasing target overlaps of 0.01, 0.03, 0.05, 0.075 and 0.10 the counts were 0, 0, 8, 12 and 22 per 480 datasets [C].

**Table 3. Selected all-four interactions in percentage points [C].** Each entry subtracts the first factor's rate difference at the lower second level from that at the higher level. Directions are large minus small sample, nine minus three features, eight minus three clusters, 0.10 minus 0.01 overlap, ordinal minus nominal and native minus balanced proportions.
"""
L=rows(a/'interactions.csv')
pairs=[('n','p','Sample size × features'),('K','BarOmega','Clusters × overlap'),('composition','BarOmega','Ordinal contrast × overlap'),('K','PiLow','Clusters × proportions'),('BarOmega','PiLow','Overlap × proportions')]
text+=table('interactions','Contrast|Pooled|Within size',[[label,*[f"{float(t['interaction_pp']):+.3f}" for s in ('pooled','by_n') for t in L if t['scope']==s and t['flag']=='all_four' and t['factor1']==k and t['factor2']==z and t['high1']!='E']] for k,z,label in pairs])
text+="""The overlap gradient was more pronounced in nominal than ordinal data under the primary screen. Equal marginal counts by proportion regime can coexist with different subgroup patterns. Sparse cells and a cutoff estimated from the same grid limit interpretation. These contrasts describe the design and do not establish significant or causal effects.

## Concentration and repetition variability

Nine scenarios contributed all 42 cases. Eight included both flagged and unflagged repetitions. The three priority scenarios contributed 24/42 (57.14%). S217 used native proportions and target overlap 0.075. S219 and S220 shared target overlap 0.10 with native and balanced proportions respectively. Under within-size calibration their counts changed from 6, 8 and 10 to 3, 8 and 10 [D].

**Table 4. All affected scenarios [D].** Counts use ten repetitions per row. Differences are Gower–UMAP minus FAMD, reported as mean (sample SD). The SD describes variability between datasets within a scenario.
"""
def delta(r,k):return f"{float(r['delta_'+k+'_mean']):+.4f} ({float(r['delta_'+k+'_sd']):.4f})"
text+=table('scenarios','Scenario|All four|Local gap|Global gap',[[short(r['scenario_id']),r['all_four'],delta(r,'local'),delta(r,'global')] for r in sc])
text+=picture('repetitions','Figure 3. Repetition-level classifications in the nine affected scenarios [D].')
text+="""# Selected illustrations

M8.1 deliberately selected contrasting observations of the screening outcomes. For each priority scenario the first repetition shown minimizes the strongest percentile and the comparator maximizes the weakest remaining percentile. The comparator can still be difficult. Other selections illustrate persistent difficulty, selective losses, contrasting rankings and high-performing cases. The reverse disagreement slot was empty. These cases illustrate patterns and cannot estimate prevalence [E].

**Table 5. Registered cases at 15 neighbors [E, F].** Every score pair shows FAMD first and Gower–UMAP second. Eligible counts refer to the smallest observed cluster or tied smallest clusters. Local and global scores use no labels. Minority retention uses labels only after fitting.
"""
def paired(j,k):return ' / '.join(f'{float(r[k]):.3f}' for r in D[2*j:2*j+2])
text+=table('cases','Case|Local|Global|Minority|Eligible',[[short(x['dataset_id']),*[paired(j,k) for k in ['preservation','global','minority']],r['minority_eligible']+'/'+r['minority_size']] for j,x in enumerate(X) for r in [D[2*j]]])
text+="""## What a lost neighbor means

An intrusion enters the mapped neighborhood from outside the reference neighborhood. An omission leaves it. Equal neighborhood sizes imply equal error counts, but the rank penalties differ. Trustworthiness penalizes intrusions far down the original ranking. Continuity penalizes omissions far down the map ranking. Many near-boundary replacements can preserve relatively high rank scores despite few exact matches.

Minority retention measures how many same-label reference neighbors remain, as a fraction of those originally available for each eligible observation. An observation with no such neighbors has undefined retention. Average within each smallest cluster over eligible observations and equally across defined tied clusters. Differences in eligibility limit direct comparisons. The within-to-between ratio divides pooled mean within-label distance by pooled mean between-label distance. Lower ratios indicate relative separation but cannot establish recovery of individual neighborhoods [F].

## Priority cases

**S217.** From R01 to R04 both global scores rose above their respective lower-decile cutoffs, while both local scores remained low. FAMD minority retention fell despite the gain in global agreement. The eligible population changed between repetitions [A, F].

**S219.** In R05, FAMD lost a mean of 13.941 neighbors and Gower–UMAP lost 10.633. Complete loss affected 430 and 12 observations respectively. Trustworthiness was 0.657 and 0.824, while continuity was 0.773 and 0.794. The larger trustworthiness gap points to a stronger difference in intrusion severity. In R02 only FAMD left the global lower tail. Both local scores remained low [A, F].

**S220.** Both R09 and R08 met all four criteria. The within-to-between ratios fell from 0.783 to 0.696 for FAMD and from 0.772 to 0.716 for Gower–UMAP. Minority retention also fell for each method. More apparent separation coincided with weaker retention in these two different samples [F].

## Contrasts beyond the priority scenarios

S218 R04 and S097 R08 extend joint difficulty beyond the priority scenarios. In S100 R07 both methods had low local preservation but FAMD escaped the global tail. In S240 R04 both global scores were low but Gower–UMAP escaped the local tail. These cases show how an intersection can hide a specific weakness [A, E].

S075 R08 shows the cost of relying on one criterion. Gower–UMAP preserved more neighbors but its global agreement was much lower. Its within-to-between ratio rose from 0.515 in the reference to 1.030 in the map. A plausible interpretation is that relative placement of distant neighborhoods was poorly preserved. These summaries cannot identify the fitting mechanism [F].

FAMD led on both measures in S181 R07. It lost only 0.244 neighbors on average, yet three observations lost all neighbors. Gower–UMAP lost 2.015 on average with no complete losses. S022 R01 and S061 R06 were selected for high performance at different sample sizes. The former favored Gower–UMAP locally and FAMD globally. The latter favored FAMD on both measures [E, F].
"""
name=X[2]['dataset_id']
for ext in ['.pdf','.png']:
 with (out/('S219_R05'+ext)).open('xb') as f:shutil.copyfileobj((b/'figures'/(name+ext)).open('rb'),f)
text+="""![Figure 4. S219 R05. Native dimensions 1 and 2 have equal units within each panel. Origins, orientations and scales are method-specific. Colors identify generating clusters after fitting [F].](S219_R05.png){width=6.1in}

# Interpretation and limits

For neighborhood inspection, consider exact retention alongside the severity and concentration of losses. For broad spatial relationships, inspect global agreement separately. A method can win a comparison even when both maps fall in the lower tail. Where both scores are low, visual separation alone is weak support for an interpretation of the original data.

These findings depend on the simulated design, fitted maps and evaluation geometry. Ten repetitions give coarse scenario frequencies. Repeated settings, point pairs and selected cases do not add independent datasets. The contrasts are descriptive. No numerical clustering results enter this synthesis.

# Internal evidence and reproduction

The following sources are relative to the accepted M8.1 directory for A through E and M8.2 for F. Figures reproduce the accepted files without changes.

"""
refs={'A':'protocol.md datasets.csv paired_fidelity.png','B':'screens.csv overlap.csv membership.csv membership_changes.png','C':'factors.csv interactions.csv','D':'scenarios.csv repetitions.png','E':'cases.csv selection_trace.csv','F':'diagnostics.csv clusters.csv M82.md figures/'+name+'.png'}
index=[]
for key,files in refs.items():
 base=b if key=='F' else a
 text+='- **['+key+']** '+', '.join('`'+v+'`' for v in files.split())+'\n'
 for v in files.split():index.append(dict(key=key,directory=base.name,file=v,sha256=sha(base/v)))
write('citations.csv',index)
text+='\nThe citation index records file fingerprints. See protocol.md for the exact run order and SHA256SUMS for file integrity. The final M8.2 verifier is certify.py.\n'
with (out/'M83.md').open('x',encoding='utf8') as fp:fp.write(text)
exe=Path(os.environ['ProgramFiles'])/'Quarto/bin/tools/pandoc.exe'
for ext,opts in [('docx',[]),('html',['--standalone','--embed-resources','--toc','--toc-depth=2','--css=../VisualAnalysis-M81/print.css'])]:
 guard()
 with (out/('M83.'+ext)).open('xb') as fp:
  proc=subprocess.Popen([str(exe),'M83.md','-t',ext,'-o','-',*opts],cwd=out,stdout=fp)
  try:
   while proc.poll() is None:time.sleep(.5);guard()
  finally:proc.wait()
 assert proc.returncode==0
