import pandas as pd, numpy as np, recompute as rc
R=rc.R
def load(p):
    d=pd.read_csv(p)
    if not set(rc.numvars+rc.nominal)<=set(d.columns): return None
    return rc.load(p)
def prep(d):
    o=d[rc.nominal+['credit_risk']].copy()
    o['dur_c']=rc.cut(d.duration_months,*rc.DUR); o['amt_c']=rc.cut(d.credit_amount,*rc.AMT); o['age_c']=rc.cut(d.age_years,*rc.AGE)
    for c,n in [('installment_rate_pct','ir_c'),('residence_since','rs_c'),('existing_credits','ec_c'),('num_dependents','nd_c')]:
        o[n]=[rc.best12(v) for v in d[c]]
    return o
cv=rc.nominal+['credit_risk','dur_c','amt_c','age_c','ir_c','rs_c','ec_c','nd_c']
train=rc.load(R+'/data/german_credit_train.csv'); Rr=prep(train)
pairs=[(cv[i],cv[j]) for i in range(len(cv)) for j in range(i+1,len(cv))]
vr=np.array([rc.cramer(Rr[a],Rr[b]) for a,b in pairs])
top=np.argsort(-np.nan_to_num(vr,nan=-1),kind='stable')[:10]
rel=pd.read_csv(R+'/results/relations_by_run.csv')
out=[]; skipped=[]
for _,r in rel.iterrows():
    f=r['file']
    d=train if f=='REAL' else load(R+'/synthetic/full/'+f)
    if d is None: skipped.append(f); continue
    S=prep(d)
    vs=np.array([rc.cramer(S[a],S[b]) for a,b in pairs])
    ts=vs[top]
    no=(S.checking_account=='no_checking_account'); bad=(S.credit_risk=='bad')
    out.append(dict(file=f,ph=rc.cramer(S.property,S.housing),cr=rc.cramer(S.checking_account,S.credit_risk),da=rc.cramer(S.dur_c,S.amt_c),
      top_s=np.nanmean(ts),top_r=np.nanmean(vr[top]),all_s=np.nanmean(vs),br_no=(no&bad).sum()/no.sum() if no.sum() else np.nan,
      br_oth=((~no)&bad).sum()/(~no).sum() if (~no).sum() else np.nan, med=d.credit_amount.median()))
o=pd.DataFrame(out); m=rel.merge(o,on='file')
print('compared',len(m),'skipped',skipped)
for a,b in [('V_property_housing','ph'),('V_checking_default','cr'),('V_duration_amount','da'),('meanV_top10_real_pairs','top_s'),('meanV_top10_in_real_data','top_r'),('meanV_all_pairs','all_s'),('bad_rate_no_checking','br_no'),('bad_rate_other','br_oth'),('credit_amount_median','med')]:
    d=(m[a]-m[b]).abs(); print('%-26s max diff %.5f %s'%(a,d.max(), m.loc[d.idxmax(),'file'] if d.notna().any() else ''))
