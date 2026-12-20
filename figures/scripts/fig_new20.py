import numpy as np, pandas as pd, matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager as fm
for f in ['texgyretermes-regular.otf','texgyretermes-italic.otf','texgyretermes-bold.otf','texgyretermes-bolditalic.otf']:
    fm.fontManager.addfont('/usr/share/texmf/fonts/opentype/public/tex-gyre/'+f)
plt.rcParams.update({'font.family':'TeX Gyre Termes','mathtext.fontset':'stix','font.size':9.5,
    'axes.spines.top':False,'axes.spines.right':False,'axes.edgecolor':'#555555','axes.linewidth':0.8,
    'xtick.color':'#555555','ytick.color':'#555555','axes.labelcolor':'#222222','text.color':'#222222',
    'pdf.fonttype':3,'legend.frameon':False})
BLUE='#257de0'; ORANGE='#f47230'; GRAY='#9a9a9a'; INK='#222222'; LIGHT='#e9eef5'
OUT='figures/'; CM=1/2.54; D='results/'
def grid(ax): ax.grid(axis='y',color='#e6e6e6',lw=0.6); ax.set_axisbelow(True)

# ---- reconstruction attack
r=pd.read_csv(D+'smote_reconstruction.csv')
fig,ax=plt.subplots(figsize=(15.5*CM,6.4*CM))
ax.axvspan(3.3,24,color=LIGHT,lw=0,zorder=0)
ax.text(8.9,1.07,'range in which Aldermore found a gain',ha='center',fontsize=7.8,color='#555555')
rng=np.random.default_rng(3)
def jit(x): return x*np.exp(rng.uniform(-0.06,0.06,len(x)))
a=r[r.group=='A_unrounded']; b=r[r.group=='B_unrounded']; c=r[r.group=='C_published']
ax.scatter(jit(a.ratio.values),a.recall_raw,s=26,color=BLUE,label='SMOTE regenerated without rounding, full training data',zorder=3,edgecolor='white',lw=0.5)
ax.scatter(jit(b.ratio.values),b.recall_raw,s=30,marker='^',color=ORANGE,label='SMOTE regenerated without rounding, low default sets',zorder=3,edgecolor='white',lw=0.5)
ax.scatter(jit(c.ratio.values),c.recall_raw,s=22,marker='x',color=GRAY,label='published files, values rounded to whole numbers',zorder=3,lw=1.0)
ax.set_xscale('log'); ax.set_xticks([1.33,2.89,5,7.08,20]); ax.set_xticklabels(['1.33','2.9','5','7.1','20'])
ax.minorticks_off(); ax.set_xlim(1.1,26); ax.set_ylim(-0.05,1.12)
ax.set_yticks([0,0.25,0.5,0.75,1]); ax.set_yticklabels(['0%','25%','50%','75%','100%'])
ax.set_xlabel('Synthetic defaulters for each real defaulter (log scale)'); ax.set_ylabel('Real defaulters reconstructed')
grid(ax); ax.legend(loc='center left',bbox_to_anchor=(0.0,0.62),fontsize=7.8,handletextpad=0.3)
fig.tight_layout(); fig.savefig(OUT+'fig4_recon.pdf'); plt.close(fig)

# ---- audit score against AUC
a=pd.read_csv(D+'audit_step_scores.csv'); a['overall']=pd.to_numeric(a.overall_similarity_pct.astype(str).str.replace('%',''),errors='coerce')
a=a[a['mode']=='full']
run=pd.read_csv(D+'results_by_run.csv')[['file','AUC_logreg']]
m=a.merge(run,on='file',how='inner').dropna(subset=['AUC_logreg'])
def grp(x):
    if x.startswith('dm_mst'): return 'MST, Data Maker'
    if x.startswith('dm_privbayes'): return 'PrivBayes, Data Maker'
    if x.startswith('dm_pe'): return 'Private Evolution, Data Maker'
    if x.startswith('dpmm'): return 'dpmm'
    if x.startswith('tabulargan'): return 'TABULARGAN'
    return 'other'
m['g']=m.method.map(grp)
col={'MST, Data Maker':ORANGE,'PrivBayes, Data Maker':BLUE,'Private Evolution, Data Maker':'#00b894','dpmm':'#8a6fd1','TABULARGAN':'#f2a600','other':GRAY}
mk={'MST, Data Maker':'o','PrivBayes, Data Maker':'s','Private Evolution, Data Maker':'D','dpmm':'^','TABULARGAN':'v','other':'o'}
fig,ax=plt.subplots(figsize=(15.5*CM,7.6*CM))
for g,d in m.groupby('g'):
    ax.scatter(d.overall,d.AUC_logreg,s=26,color=col[g],marker=mk[g],label=g,edgecolor='white',lw=0.5,zorder=3)
ax.axvline(95.9,color=GRAY,lw=0.8,ls='--'); ax.text(95.6,0.82,'real test set\nagainst training set',ha='right',va='top',fontsize=7.6,color='#555555')
ax.axhline(0.777,color=GRAY,lw=0.8,ls=':'); ax.text(80.5,0.787,'AUC of the real scorecard',fontsize=7.6,color='#555555')
ax.axhline(0.5,color='#cccccc',lw=0.6)
x=m[(m.method=='dm_mst')&(m.eps.astype(str)=='10000')]
ax.annotate('MST at the control,\nthree seeds',xy=(x.overall.mean(),x.AUC_logreg.mean()),xytext=(86.5,0.38),fontsize=7.6,arrowprops=dict(arrowstyle='-',color='#888888',lw=0.6))
y=m[(m.method=='dpmm_privbayes_deg1')&(m.eps.astype(str)=='100')]
ax.annotate('dpmm, independent\ncolumns',xy=(y.overall.iloc[0],y.AUC_logreg.iloc[0]),xytext=(88.5,0.31),fontsize=7.6,arrowprops=dict(arrowstyle='-',color='#888888',lw=0.6))
ax.set_xlim(69,98); ax.set_ylim(0.28,0.84); ax.set_xlabel('Overall similarity score of the SAS audit step (%)'); ax.set_ylabel('AUC, logistic regression')
grid(ax); ax.legend(loc='upper center',bbox_to_anchor=(0.5,-0.2),fontsize=7.6,ncol=5,handletextpad=0.2,columnspacing=0.9)
fig.tight_layout(); fig.savefig(OUT+'fig4_audit.pdf'); plt.close(fig)
print(len(m))
