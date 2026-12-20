exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
import pandas as pd
d=pd.read_csv('results/mst_pairs.csv')
short={'CHECKING_ACCOUNT':'current account','CREDIT_HISTORY':'credit history','PURPOSE':'purpose','SAVINGS_ACCOUNT':'savings',
'EMPLOYMENT_SINCE':'employment','PERSONAL_STATUS_SEX':'personal status','OTHER_DEBTORS':'other debtors','PROPERTY':'property',
'OTHER_INSTALLMENT_PLANS':'other instalments','HOUSING':'housing','JOB':'job','TELEPHONE':'telephone','FOREIGN_WORKER':'foreign worker',
'CREDIT_RISK':'DEFAULT','DURATION_MONTHS':'duration','CREDIT_AMOUNT':'amount','INSTALLMENT_RATE_PCT':'instalment rate',
'RESIDENCE_SINCE':'residence','AGE_YEARS':'age','EXISTING_CREDITS':'existing credits','NUM_DEPENDENTS':'dependants'}
order=['CREDIT_RISK','CHECKING_ACCOUNT','CREDIT_HISTORY','EXISTING_CREDITS','OTHER_INSTALLMENT_PLANS','PURPOSE','PROPERTY','HOUSING','RESIDENCE_SINCE',
'OTHER_DEBTORS','FOREIGN_WORKER','JOB','TELEPHONE','EMPLOYMENT_SINCE','AGE_YEARS','NUM_DEPENDENTS','PERSONAL_STATUS_SEX','SAVINGS_ACCOUNT',
'INSTALLMENT_RATE_PCT','CREDIT_AMOUNT','DURATION_MONTHS']
n=len(order); ang=np.pi/2-2*np.pi*np.arange(n)/n; pos={v:(np.cos(a),np.sin(a)) for v,a in zip(order,ang)}
P=[('dpmm_control','(a) MST of dpmm, ε = 10,000'),('control_seed1','(b) MST of SAS Data Maker, ε = 10,000')]
fig,axs=plt.subplots(1,2,figsize=(15.5*CM,7.6*CM))
for ax,(lab,t) in zip(axs,P):
    g=d[d.label==lab]
    strong=g[g.V_REAL>=0.10]
    kept=strong[(strong.V_SYN-strong.V_REAL).abs()<=0.03]
    lost=strong[(strong.V_REAL>=0.20)&~strong.index.isin(kept.index)]
    for _,r in lost.iterrows():
        (x1,y1),(x2,y2)=pos[r.VAR_A],pos[r.VAR_B]; ax.plot([x1,x2],[y1,y2],color='#d0d0d0',lw=0.8,ls=(0,(3,2)),zorder=1)
    for _,r in kept.iterrows():
        (x1,y1),(x2,y2)=pos[r.VAR_A],pos[r.VAR_B]; ax.plot([x1,x2],[y1,y2],color=BLUE,lw=0.8+5*r.V_REAL,alpha=0.9,zorder=2,solid_capstyle='round')
    for v,(x,y) in pos.items():
        deg=((kept.VAR_A==v)|(kept.VAR_B==v)).sum()
        ax.scatter(x,y,s=26,color=ORANGE if v=='AGE_YEARS' and lab=='control_seed1' else (INK if v=='CREDIT_RISK' else '#666666'),zorder=3)
        ha='left' if x>0.05 else ('right' if x<-0.05 else 'center'); va='bottom' if y>0.9 else ('top' if y<-0.9 else 'center')
        ax.text(x*1.08,y*1.08,short[v],ha=ha,va=va,fontsize=6.6,fontweight='bold' if v=='CREDIT_RISK' else 'normal')
    ax.set_title(t+f'\n{len(kept)} of {len(strong)} strong pairs kept',fontsize=8.6)
    ax.set_xlim(-1.6,1.6); ax.set_ylim(-1.22,1.22); ax.set_aspect('equal'); ax.axis('off')
fig.legend([plt.Line2D([],[],color=BLUE,lw=2.5),plt.Line2D([],[],color='#bbbbbb',lw=0.9,ls=(0,(3,2)))],
           ["pair kept within 0.03 of its real Cramér's V (width: strength)","pair with V ≥ 0.20 in the real data, not kept"],
           loc='lower center',ncol=2,fontsize=7.4,bbox_to_anchor=(0.5,0.0))
fig.tight_layout(rect=(0,0.05,1,1),w_pad=0.2)
fig.savefig(OUT+'fig4_star.pdf')
