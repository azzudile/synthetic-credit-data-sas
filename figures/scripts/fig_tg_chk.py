exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
import pandas as pd
r=pd.read_csv('results/relations_by_run.csv')
rows=[('Real training data','real_data',0),
      ('3 AE epochs, log-frequency','tabulargan_e300_orig',1),
      ('3 AE epochs','tabulargan_e300_default',1),
      ('150 AE epochs, seed 1','tabulargan_e300_ae150_default',1),
      ('150 AE epochs, seed 2','tabulargan_e300_ae150_default',2),
      ('150 AE epochs, seed 3','tabulargan_e300_ae150_default',3)]
fig,ax=plt.subplots(figsize=(15.5*CM,6.6*CM))
y=np.arange(len(rows))[::-1]
for yi,(lab,m,s) in zip(y,rows):
    g=r[(r.method==m)&(r.seed==s)].iloc[0]
    a,b=g.bad_rate_no_checking,g.bad_rate_other
    ax.plot([a,b],[yi,yi],color='#cccccc',lw=1.6,zorder=1)
    ax.scatter(a,yi,s=36,color=ORANGE,zorder=3,label='best account status' if yi==y[0] else None)
    ax.scatter(b,yi,s=36,color=BLUE,zorder=3,label='other applicants' if yi==y[0] else None)
    ax.text(0.62,yi,f'{a:.0%}  /  {b:.0%}',va='center',fontsize=7.6,color='#444444')
ax.set_yticks(y); ax.set_yticklabels([x[0] for x in rows],fontsize=8)
ax.set_xlim(0,0.7); ax.set_xticks([0,0.1,0.2,0.3,0.4,0.5]); ax.set_xticklabels(['0%','10%','20%','30%','40%','50%'],fontsize=8)
ax.set_xlabel('Share of defaulters',fontsize=8.5); ax.grid(axis='x',color='#e6e6e6',lw=0.6); ax.set_axisbelow(True)
ax.spines['left'].set_visible(False); ax.tick_params(axis='y',length=0)
ax.legend(loc='lower center',ncol=2,fontsize=7.8,bbox_to_anchor=(0.45,1.0),frameon=False)
fig.tight_layout(); fig.savefig(OUT+'fig4_tg_checking.pdf')
