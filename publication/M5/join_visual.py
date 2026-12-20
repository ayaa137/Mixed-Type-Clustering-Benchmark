"""Join normalized visual measurements to paired.csv. Arguments: normalized-visual.csv output.csv paired.csv. Requires pandas."""
import pandas as pd
def join(numerical,visual):
    keys=['dataset_id','feature_sha256','label_sha256','manifest_sha256']
    axes=['embedding','metric']
    required=keys+axes+['value']
    v=visual[required].copy()
    def require(ok,message):
        if not ok: raise ValueError(message)
    require(len(numerical)==2400 and numerical.dataset_id.is_unique,'Expected 2400 unique numerical datasets')
    require(len(v)==9600 and not v.isna().any().any(),'Missing visual rows or fields')
    require(not v.duplicated(['dataset_id']+axes).any(),'Duplicate measurement')
    require(set(v.embedding)=={'famd','umap'} and v.metric.nunique()==2,'Unexpected methods or metric count')
    require(pd.to_numeric(v.value,errors='raise').abs().lt(float('inf')).all(),'Nonfinite measurement')
    wide=v.pivot(index=keys,columns=axes,values='value')
    require(len(wide)==2400 and not wide.isna().any().any(),'Inconsistent hashes or incomplete pairing')
    wide.columns=['visual_'+e+'_'+m for e,m in wide.columns]
    out=numerical.merge(wide.reset_index(),how='outer',on=keys,validate='one_to_one',indicator=True)
    require(out._merge.eq('both').all(),'Dataset ID or release hash mismatch')
    return out.drop(columns='_merge')
if __name__=='__main__':
    from sys import argv
    join(pd.read_csv(argv[3],float_precision='round_trip'),pd.read_csv(argv[1],float_precision='round_trip')).to_csv(argv[2],index=False,mode='x')
