exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
import pandas as pd
P=pd.read_csv('results/low_default_profile.csv')
L=pd.read_csv('results/low_default_results.csv')
lv={'p10':0.10,'p05':0.05,'p02':0.02}; jit={1:-0.12,2:0,3:0.12}
# ---- figure 1: share of defaulters generated, PrivBayes and MST
fig,ax=plt.subplots(figsize=(15.5*CM,6.4*CM))
xs={'p10':0,'p05':1,'p02':2}
for src,col,lab,off in [('dm_privbayes_eps1',BLUE,'PrivBayes',-0.15),('dm_mst_eps1',ORANGE,'MST',0.15)]:
    g=P[P.source==src]
    ax.scatter([xs[l]+off+jit[d]*0.5 for l,d in zip(g.level,g.draw)],g.share_bad,s=30,color=col,label=lab,zorder=3,edgecolor='white',linewidth=0.5)
for l,x in xs.items():
    ax.plot([x-0.38,x+0.38],[lv[l]]*2,color=INK,lw=1.4,zorder=2)
ax.plot([],[],color=INK,lw=1.4,label='share in the real reduced set')
ax.set_xticks([0,1,2]); ax.set_xticklabels(['10 per cent','5 per cent','2 per cent'],fontsize=8)
ax.set_xlabel('Share of defaulters kept in the real training data',fontsize=8.5)
ax.set_ylabel('Share of defaulters\nin the synthetic data',fontsize=8.5)
ax.set_ylim(-0.02,0.6); ax.yaxis.set_major_formatter(plt.FuncFormatter(lambda v,_: f'{v:.0%}')); grid(ax)
ax.legend(fontsize=7.8,loc='upper center',ncol=3,bbox_to_anchor=(0.5,1.15),frameon=False)
fig.tight_layout(); fig.savefig(OUT+'fig4_ld_share.pdf'); plt.close(fig)
# ---- figure 2: profile of defaulters
order=[('real_reduced','Real defaulters',INK),('smote','SMOTE',GRAY),('tabulargan','TABULARGAN',YELLOW),('dm_privbayes_eps1','PrivBayes',BLUE),('dm_mst_eps1','MST',ORANGE)]
fig,axs=plt.subplots(1,2,figsize=(15.5*CM,6.6*CM))
for k,(src,lab,col) in enumerate(order):
    g=P[(P.source==src)&(P.n_bad>0)]
    for j,(l,mk) in enumerate([('p10','o'),('p05','s'),('p02','^')]):
        h=g[g.level==l]
        axs[0].scatter(k+(j-1)*0.18+np.array([jit[d]*0.4 for d in h.draw]),h.bad_share_no_checking,s=22,color=col,marker=mk,edgecolor='white',linewidth=0.4,zorder=3)
        axs[1].scatter(k+(j-1)*0.18+np.array([jit[d]*0.4 for d in h.draw]),h.bad_mean_duration,s=22,color=col,marker=mk,edgecolor='white',linewidth=0.4,zorder=3)
allnc=P[P.source=='real_reduced'].all_share_no_checking.mean()
axs[0].axhline(allnc,color=GRAY,lw=0.9,ls='--'); axs[0].text(4.45,allnc+0.012,'all real borrowers',fontsize=6.8,ha='right',color='#555555')
gd=P[P.source=='real_reduced'].good_mean_duration.mean()
axs[1].axhline(gd,color=GRAY,lw=0.9,ls='--'); axs[1].text(4.45,gd-1.6,'real good borrowers',fontsize=6.8,ha='right',color='#555555')
axs[0].set_title('(a) Defaulters with the best account status',fontsize=8.6,loc='left'); axs[0].yaxis.set_major_formatter(plt.FuncFormatter(lambda v,_: f'{v:.0%}')); axs[0].set_ylim(0,0.6)
axs[1].set_title('(b) Mean duration of defaulters (months)',fontsize=8.6,loc='left'); axs[1].set_ylim(10,34)
for ax in axs:
    ax.set_xticks(range(5)); ax.set_xticklabels([o[1] for o in order],fontsize=7,rotation=25,ha='right'); grid(ax)
hs=[plt.Line2D([],[],marker=m,ls='',color='#555555',markersize=5) for m in ['o','s','^']]
fig.legend(hs,['10 per cent','5 per cent','2 per cent'],loc='upper center',ncol=3,fontsize=7.6,bbox_to_anchor=(0.5,1.0),frameon=False)
fig.tight_layout(rect=(0,0,1,0.92),w_pad=1.0); fig.savefig(OUT+'fig4_ld_profile.pdf'); plt.close(fig)
# ---- figure 3: gain in AUC per draw
meth=[('smote','SMOTE',GRAY),('tabulargan','TABULARGAN',YELLOW),('dm_privbayes_eps1','PrivBayes',BLUE),('dm_mst_eps1','MST',ORANGE)]
fig,axs=plt.subplots(1,2,figsize=(15.5*CM,6.8*CM),sharey=True)
for ax,(var,t) in zip(axs,[('gain_logreg','(a) Logistic regression'),('gain_rf','(b) Random forest')]):
    ax.axhline(0,color=INK,lw=0.9)
    for i,l in enumerate(['p10','p05','p02']):
        for m,(mm,lab,col) in enumerate(meth):
            h=L[(L.level==l)&(L.method==mm)]
            if mm=='dm_mst_eps1': h=h[h.synthetic_added>0]
            x=i+(m-1.5)*0.2
            ax.scatter(x+np.linspace(-0.05,0.05,len(h)),h[var],s=18,color=col,edgecolor='white',linewidth=0.4,zorder=3,label=lab if i==0 else None)
            ax.plot([x-0.08,x+0.08],[h[var].mean()]*2,color=col,lw=2,zorder=2)
    ax.set_xticks([0,1,2]); ax.set_xticklabels(['10 per cent','5 per cent','2 per cent'],fontsize=8); ax.set_title(t,fontsize=8.8,loc='left'); grid(ax)
axs[0].set_ylabel('AUC with synthetic defaulters\nminus AUC with real data only',fontsize=8.2)
h,l=axs[0].get_legend_handles_labels(); fig.legend(h,l,loc='upper center',ncol=4,fontsize=7.8,bbox_to_anchor=(0.5,1.0),frameon=False)
fig.tight_layout(rect=(0,0,1,0.92),w_pad=0.8); fig.savefig(OUT+'fig4_ld_gain.pdf')
