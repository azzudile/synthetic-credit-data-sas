import numpy as np, matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager as fm
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch
for f in ['texgyretermes-regular.otf','texgyretermes-italic.otf','texgyretermes-bold.otf','texgyretermes-bolditalic.otf']:
    fm.fontManager.addfont('/usr/share/texmf/fonts/opentype/public/tex-gyre/'+f)
plt.rcParams.update({'font.family':'TeX Gyre Termes','mathtext.fontset':'stix','font.size':10,
    'axes.spines.top':False,'axes.spines.right':False,'axes.edgecolor':'#555555','axes.linewidth':0.8,
    'xtick.color':'#555555','ytick.color':'#555555','axes.labelcolor':'#222222','text.color':'#222222',
    'pdf.fonttype':3})
BLUE='#257de0'; ORANGE='#f47230'; GRAY='#9a9a9a'; INK='#222222'; LIGHT='#e9eef5'
OUT='figures/'
CM=1/2.54

# ---------------- F1 SMOTE in two dimensions (illustrative data)
rng=np.random.default_rng(7)
maj=np.column_stack([rng.normal(55,9,60), rng.normal(4.2,1.6,60)])
mino=np.array([[30,7.5],[34,9.8],[27,10.6],[38,8.2],[31,12.4],[42,11.0]])
fig,ax=plt.subplots(figsize=(14*CM,7*CM))
ax.scatter(maj[:,0],maj[:,1],s=14,color=GRAY,alpha=0.55,linewidths=0,label='good borrowers')
ax.scatter(mino[:,0],mino[:,1],s=42,color=BLUE,zorder=3,edgecolors='white',linewidths=1,label='defaulters (real)')
xi,xn=mino[0],mino[3]
ax.plot([xi[0],xn[0]],[xi[1],xn[1]],color=BLUE,lw=1.2,ls='--',zorder=2)
pairs=[(0,3),(1,4),(2,4),(5,3),(1,5)]
new=[]
for a,b in pairs:
    lam=rng.uniform(0.2,0.8); p=mino[a]+lam*(mino[b]-mino[a]); new.append(p)
    if (a,b)!=(0,3): ax.plot([mino[a][0],mino[b][0]],[mino[a][1],mino[b][1]],color=BLUE,lw=0.7,alpha=0.35,zorder=1)
new=np.array(new)
ax.scatter(new[:,0],new[:,1],s=46,marker='D',color=ORANGE,zorder=4,edgecolors='white',linewidths=1,label='defaulters (synthetic)')
ax.annotate(r'$x_i$',xi,xytext=(-14,-12),textcoords='offset points',fontsize=11)
ax.annotate(r'$x_{nn}$',xn,xytext=(6,-12),textcoords='offset points',fontsize=11)
ax.annotate(r'$\tilde{x}=x_i+\lambda\,(x_{nn}-x_i)$',new[0],xytext=(21.5,2.2),textcoords='data',fontsize=10,
            arrowprops=dict(arrowstyle='-',color=INK,lw=0.6,shrinkA=2,shrinkB=4))
ax.set_xlabel('Age (years)'); ax.set_ylabel('Credit amount (thousand DM)')
ax.legend(frameon=False,loc='upper right',fontsize=9)
ax.set_xlim(20,80); ax.set_ylim(0,15)
fig.tight_layout(); fig.savefig(OUT+'fig_smote.pdf'); plt.close(fig)

# ---------------- F2 Laplace mechanism on neighbouring datasets
def lap(x,mu,b): return np.exp(-np.abs(x-mu)/b)/(2*b)
fig,axs=plt.subplots(1,2,figsize=(15*CM,6.4*CM),sharey=False)
for ax,eps,lo,hi in [(axs[0],1.0,92,109),(axs[1],0.1,40,160)]:
    x=np.linspace(lo,hi,1200); b=1/eps
    ax.plot(x,lap(x,100,b),color=BLUE,lw=2,label=r'output on $D$ (true count 100)')
    ax.plot(x,lap(x,101,b),color=ORANGE,lw=2,ls='--',label=r"output on $D'$ (true count 101)")
    ax.set_title(r'$\varepsilon = %s$, noise scale $b = %g$' % (('1' if eps==1 else '0.1'), b),fontsize=10)
    ax.set_xlabel('Released count'); ax.set_yticks([])
    ax.set_ylabel('Density' if eps==1 else '')
h,l=axs[0].get_legend_handles_labels()
fig.legend(h,l,loc='upper center',ncol=2,frameon=False,fontsize=9,bbox_to_anchor=(0.5,1.0))
fig.tight_layout(rect=(0,0,1,0.88)); fig.savefig(OUT+'fig_laplace.pdf'); plt.close(fig)

# ---------------- F3 Bound on membership inference AUC
e=np.logspace(-2,1,400); bnd=np.exp(e)/(1+np.exp(e))
fig,ax=plt.subplots(figsize=(13*CM,6.5*CM))
ax.plot(e,bnd,color=BLUE,lw=2)
ax.axhline(0.5,color=GRAY,lw=0.8,ls=':'); ax.text(11,0.508,'random guessing (0.5)',fontsize=8.5,color='#555555',ha='right')
offs={0.1:(-78,8),1:(8,-14),10:(-62,-48)}
for v in [0.1,1,10]:
    y=np.exp(v)/(1+np.exp(v)); ax.scatter([v],[y],s=40,color=BLUE,zorder=3,edgecolors='white',linewidths=1)
    ax.annotate(r'$\varepsilon=%s$: %.3f' % (('0.1' if v==0.1 else str(int(v))), y),(v,y),
                xytext=offs[v],textcoords='offset points',fontsize=9,
                arrowprops=dict(arrowstyle='-',color='#777777',lw=0.5,shrinkB=4) if v==10 else None)
ax.set_xscale('log'); ax.set_xlim(0.01,12); ax.set_ylim(0.48,1.02)
ax.set_xlabel(r'Privacy budget $\varepsilon$ (log scale)'); ax.set_ylabel('Maximum attack AUC')
ax.grid(axis='y',color='#e6e6e6',lw=0.6)
fig.tight_layout(); fig.savefig(OUT+'fig_mia_bound.pdf'); plt.close(fig)

# ---------------- helpers for diagrams (coordinates in cm)
def canvas(w,h):
    fig=plt.figure(figsize=(w*CM,h*CM)); ax=fig.add_axes([0,0,1,1]); ax.set_xlim(0,w); ax.set_ylim(0,h); ax.axis('off'); return fig,ax
def box(ax,x,y,w,h,title,sub='',fc='white',ec=INK,lw=1.0,fs=9.5):
    ax.add_patch(FancyBboxPatch((x,y),w,h,boxstyle='round,pad=0,rounding_size=0.18',fc=fc,ec=ec,lw=lw))
    if sub:
        ax.text(x+w/2,y+h-0.45,title,ha='center',va='center',fontsize=fs,fontweight='bold')
        ax.text(x+w/2,(y+h-0.8+y)/2,sub,ha='center',va='center',fontsize=8.3,color='#444444',linespacing=1.15)
    else:
        ax.text(x+w/2,y+h/2,title,ha='center',va='center',fontsize=fs,fontweight='bold')
def arrow(ax,x0,y0,x1,y1,color=INK,ls='-'):
    ax.add_patch(FancyArrowPatch((x0,y0),(x1,y1),arrowstyle='-|>',mutation_scale=10,color=color,lw=1.0,linestyle=ls,shrinkA=0,shrinkB=0))

# ---------------- F4 select-measure-generate
W,H=15.5,5.6; fig,ax=canvas(W,H)
ax.add_patch(FancyBboxPatch((2.3,0.85),7.8,4.55,boxstyle='round,pad=0,rounding_size=0.2',fc=LIGHT,ec=BLUE,lw=1.0,ls='--'))
ax.text(6.2,5.0,'steps that read the real data and spend the budget',ha='center',va='center',fontsize=8.5,color=BLUE)
box(ax,0.1,2.15,1.7,1.5,'Real data','$D$')
box(ax,2.6,1.9,3.3,2.0,'1. Select','which marginals\n(exponential mech.)')
box(ax,6.5,1.9,3.3,2.0,'2. Measure','noisy counts\n(Laplace / Gaussian)')
box(ax,10.55,1.9,2.75,2.0,'3. Generate','fit a model, sample\n(e.g. Private-PGM)')
box(ax,13.75,2.15,1.65,1.5,'Synthetic',r'$\tilde{D}$')
for a,b in [(1.8,2.6),(5.9,6.5),(9.8,10.55),(13.3,13.75)]: arrow(ax,a,2.9,b,2.9)
ax.text(4.25,1.35,r'budget $\varepsilon_1$',ha='center',va='center',fontsize=9)
ax.text(8.15,1.35,r'budget $\varepsilon_2$',ha='center',va='center',fontsize=9)
ax.text(11.925,1.35,'no budget',ha='center',va='center',fontsize=9)
ax.text(W/2,0.3,r'total guarantee: $\varepsilon = \varepsilon_1 + \varepsilon_2$ (composition); step 3 adds no privacy cost (post-processing)',ha='center',va='center',fontsize=8.5,color='#444444')
fig.savefig(OUT+'fig_smg.pdf'); plt.close(fig)

# ---------------- F5 evaluation design
W,H=15.5,8.0; fig,ax=canvas(W,H)
box(ax,0.1,3.3,2.6,1.5,'German Credit','1,000 records')
ax.text(1.4,2.95,'stratified 70/30 split',ha='center',va='center',fontsize=8,color='#444444')
box(ax,3.7,5.7,2.9,1.5,'Training set','700 (210 defaults)',fc=LIGHT,ec=BLUE)
box(ax,3.7,0.6,2.9,1.5,'Test set','300 (90 defaults)',fc='#fdeee6',ec=ORANGE)
arrow(ax,2.7,4.25,3.7,6.45); arrow(ax,2.7,3.85,3.7,1.35)
box(ax,7.35,5.5,3.6,1.9,'Generator','SMOTE, TABULARGAN,\nData Maker')
arrow(ax,6.6,6.45,7.35,6.45)
box(ax,12.0,5.7,2.6,1.5,'Synthetic',r'$\tilde{D}$')
arrow(ax,10.95,6.45,12.0,6.45)
box(ax,7.35,3.2,3.6,1.5,'Members $M$','300 drawn from training',fs=9.5)
arrow(ax,5.15,5.7,7.35,3.95,color=GRAY,ls='--')
ax.add_patch(FancyBboxPatch((11.45,0.4),3.95,4.3,boxstyle='round,pad=0,rounding_size=0.18',fc='white',ec=INK,lw=1.0))
ax.text(13.425,4.25,'Evaluation',ha='center',va='center',fontsize=9.5,fontweight='bold')
for i,t in enumerate([r'Fidelity: $\tilde{D}$ vs training set',r'Utility: train on $\tilde{D}$,'+'\n'+'score on the test set',r'Privacy: $M$ vs test set,'+'\n'+r'distances to $\tilde{D}$']):
    ax.text(11.7,[3.55,2.55,1.25][i],t,ha='left',va='center',fontsize=8.3,linespacing=1.15)
arrow(ax,13.3,5.7,13.3,4.7); arrow(ax,10.95,3.95,11.45,3.95); arrow(ax,6.6,1.35,11.45,1.35)
ax.text(9.0,1.6,'never seen by the generator',fontsize=8,color='#444444',ha='center',va='center')
fig.savefig(OUT+'fig_design.pdf'); plt.close(fig)
print('done')
