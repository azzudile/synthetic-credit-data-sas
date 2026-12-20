exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
import pandas as pd
d=pd.read_csv('data/german_credit_train.csv')
lab={'foreign_worker':'(a) Foreign worker','credit_risk':'(b) Credit risk','purpose':'(c) Purpose'}
fig,axs=plt.subplots(1,3,figsize=(15.5*CM,6.4*CM),gridspec_kw={'width_ratios':[1,1,3.2]})
for ax,v in zip(axs,lab):
    c=d[v].value_counts(); n=c.values
    f=n/n.sum(); lf=np.log(n+1)/np.log(n+1).sum()
    x=np.arange(len(c)); w=0.38
    ax.bar(x-w/2-0.01,f,w,color=BLUE,label='observed frequency')
    ax.bar(x+w/2+0.01,lf,w,color=ORANGE,label='log-frequency (USEORIGLEVELFREQ)')
    names=[s.replace('_',' ') for s in c.index]
    ax.set_xticks(x); ax.set_xticklabels(names,rotation=40 if v=='purpose' else 0,ha='right' if v=='purpose' else 'center',fontsize=7.2)
    ax.set_title(lab[v],fontsize=9,loc='left'); grid(ax); ax.set_ylim(0,1)
    if v=='foreign_worker':
        for xi,a,b in zip(x,f,lf): ax.text(xi-w/2,a+0.02,f'{a:.1%}',ha='center',fontsize=6.5); ax.text(xi+w/2,b+0.02,f'{b:.0%}',ha='center',fontsize=6.5)
axs[0].set_ylabel('Weight in the conditional sampling',fontsize=8.3)
h,l=axs[0].get_legend_handles_labels()
fig.legend(h,l,loc='upper center',ncol=2,fontsize=8,bbox_to_anchor=(0.5,1.0))
fig.tight_layout(rect=(0,0,1,0.9),w_pad=0.6)
fig.savefig(OUT+'fig4_logfreq.pdf')
print(d.foreign_worker.value_counts().to_dict(), d.credit_risk.value_counts().to_dict())
