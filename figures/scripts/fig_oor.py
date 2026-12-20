exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
import pandas as pd
R=pd.read_csv('data/german_credit_train.csv')
S=pd.concat([pd.read_csv(f'results/g_e300_a150_default_s{s}_raw.csv') for s in [1,2,3]])
V=[('duration_months','(a) Duration (months)',np.arange(-30,111,5)),('credit_amount','(b) Credit amount (DM)',np.arange(-6000,22001,1000)),('age_years','(c) Age (years)',np.arange(10,96,2.5))]
fig,axs=plt.subplots(1,3,figsize=(15.5*CM,5.6*CM))
for ax,(c,t,b) in zip(axs,V):
    ax.hist(R[c],bins=b,density=True,color=GRAY,alpha=0.55,label='real training data')
    ax.hist(S[c],bins=b,density=True,histtype='step',color=BLUE,lw=1.3,label='TABULARGAN, before correction')
    lo,hi=R[c].min(),R[c].max()
    for x in (lo,hi): ax.axvline(x,color=ORANGE,lw=0.9,ls='--')
    out=((S[c].round()<lo)|(S[c].round()>hi)).mean()
    ax.set_title(f'{t}, {out:.0%} outside',fontsize=8.6,loc='left'); ax.set_yticks([]); ax.spines['left'].set_visible(False)
    ax.tick_params(axis='x',labelsize=7.2)
axs[1].ticklabel_format(axis='x',style='plain')
h,l=axs[0].get_legend_handles_labels()
fig.legend(h+[plt.Line2D([],[],color=ORANGE,lw=0.9,ls='--')],l+['minimum and maximum of the real data'],loc='upper center',ncol=3,fontsize=7.8,bbox_to_anchor=(0.5,1.0))
fig.tight_layout(rect=(0,0,1,0.88),w_pad=0.8)
fig.savefig(OUT+'fig4_tg_range.pdf')
