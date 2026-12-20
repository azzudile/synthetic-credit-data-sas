exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
import pandas as pd
d=pd.read_csv('results/relations_pairs.csv')
P=[('dm_mst','10','(a) MST, ε = 10'),('dm_privbayes','10','(b) PrivBayes, ε = 10'),
   ('dm_mst','10000','(c) MST, ε = 10,000'),('dm_privbayes','10000','(d) PrivBayes, ε = 10,000')]
fig,axs=plt.subplots(2,2,figsize=(15.5*CM,13.2*CM),sharex=True,sharey=True)
for ax,(m,e,t) in zip(axs.flat,P):
    g=d[(d.method==m)&(d.epsilon.astype(str)==e)]
    age=(g.VAR_A=='AGE_C')|(g.VAR_B=='AGE_C')
    ax.plot([0,0.6],[0,0.6],color=GRAY,lw=0.8,ls='--',zorder=1)
    ax.scatter(g.V_REAL[~age],g.V_SYN[~age],s=14,color=BLUE,alpha=0.75,edgecolor='white',linewidth=0.4,label='other pairs',zorder=2)
    ax.scatter(g.V_REAL[age],g.V_SYN[age],s=16,color=ORANGE,alpha=0.9,edgecolor='white',linewidth=0.4,label='pairs with age',zorder=3)
    ax.set_title(t,fontsize=9,loc='left'); ax.set_xlim(-0.02,0.6); ax.set_ylim(-0.02,0.6); grid(ax)
    ax.set_aspect('equal')
for ax in axs[1]: ax.set_xlabel("Cramér's V, real training data",fontsize=8.5)
for ax in axs[:,0]: ax.set_ylabel("Cramér's V, synthetic data",fontsize=8.5)
h,l=axs[0,0].get_legend_handles_labels()
fig.legend(h+[plt.Line2D([],[],color=GRAY,lw=0.8,ls='--')],l+['same value in both'],loc='upper center',ncol=3,fontsize=8.2,bbox_to_anchor=(0.5,1.0))
fig.tight_layout(rect=(0,0,1,0.95),h_pad=0.8,w_pad=0.5)
fig.savefig(OUT+'fig4_pairs.pdf')
