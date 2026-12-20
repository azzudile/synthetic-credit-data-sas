import json, numpy as np, matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager as fm
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch
for f in ['texgyretermes-regular.otf','texgyretermes-italic.otf','texgyretermes-bold.otf','texgyretermes-bolditalic.otf']:
    fm.fontManager.addfont('/usr/share/texmf/fonts/opentype/public/tex-gyre/'+f)
plt.rcParams.update({'font.family':'TeX Gyre Termes','mathtext.fontset':'stix','font.size':9.5,
    'axes.spines.top':False,'axes.spines.right':False,'axes.edgecolor':'#555555','axes.linewidth':0.8,
    'xtick.color':'#555555','ytick.color':'#555555','axes.labelcolor':'#222222','text.color':'#222222',
    'pdf.fonttype':3,'legend.frameon':False})
BLUE='#257de0'; ORANGE='#f47230'; AQUA='#00b894'; YELLOW='#f2a600'; GRAY='#9a9a9a'; INK='#222222'; LIGHT='#e9eef5'; PEACH='#fdeee6'
OUT='figures/'; CM=1/2.54
def grid(ax): ax.grid(axis='y',color='#e6e6e6',lw=0.6); ax.set_axisbelow(True)

# ---------- helpers for diagrams
def canvas(w,h):
    fig=plt.figure(figsize=(w*CM,h*CM)); ax=fig.add_axes([0,0,1,1]); ax.set_xlim(0,w); ax.set_ylim(0,h); ax.axis('off'); return fig,ax
def box(ax,x,y,w,h,title,sub='',fc='white',ec=INK,lw=1.0,fs=9.2):
    ax.add_patch(FancyBboxPatch((x,y),w,h,boxstyle='round,pad=0,rounding_size=0.18',fc=fc,ec=ec,lw=lw))
    if sub:
        ax.text(x+w/2,y+h-0.4,title,ha='center',va='center',fontsize=fs,fontweight='bold')
        ax.text(x+w/2,(y+h-0.75+y)/2,sub,ha='center',va='center',fontsize=7.9,color='#444444',linespacing=1.2)
    else:
        ax.text(x+w/2,y+h/2,title,ha='center',va='center',fontsize=fs,fontweight='bold')
def arrow(ax,x0,y0,x1,y1,color=INK,ls='-'):
    ax.add_patch(FancyArrowPatch((x0,y0),(x1,y1),arrowstyle='-|>',mutation_scale=9,color=color,lw=0.9,linestyle=ls,shrinkA=0,shrinkB=0))

# ---------- F1 scheme of the experiment
W,H=15.5,9.6; fig,ax=canvas(W,H)
box(ax,0.1,4.1,2.5,1.5,'German Credit','1,000 records')
box(ax,3.3,6.9,3.3,1.6,'Full training set','700 records,\n210 defaulters (30%)',fc=LIGHT,ec=BLUE)
box(ax,3.3,3.55,3.3,2.6,'15 reduced sets','490 good borrowers +\n54, 26 or 10 defaulters\n(10, 5, 2%), 5 draws\neach',fc=LIGHT,ec=BLUE)
box(ax,3.3,0.4,3.3,1.6,'Test set','300 records,\n90 defaulters',fc=PEACH,ec=ORANGE)
arrow(ax,2.6,5.25,3.3,7.7); arrow(ax,2.6,4.85,3.3,4.85); arrow(ax,2.6,4.45,3.3,1.2)
box(ax,7.3,6.5,4.3,2.6,'Generators','SMOTE, 10 seeds\nTABULARGAN, 3 seeds\nPrivBayes, MST: ε = 0.1, 1, 10\ncontrols: ε = 10,000, dpmm MST')
box(ax,7.3,3.3,4.3,2.6,'Generators','SMOTE, draws 1 to 5\nTABULARGAN, draws 1 to 3\nPrivBayes, MST: ε = 1,\ndraws 1 to 3')
arrow(ax,6.6,7.7,7.3,7.7); arrow(ax,6.6,4.85,7.3,4.6)
box(ax,12.3,3.3,3.1,5.8,'Evaluation','fidelity and\nrelations against\nthe training data\n\nutility: models\nscored on the\ntest set\n\nprivacy: members\nagainst test\nrecords')
arrow(ax,11.6,7.8,12.3,7.8); arrow(ax,11.6,4.6,12.3,4.6)
arrow(ax,6.6,1.2,13.85,1.2); arrow(ax,13.85,1.2,13.85,3.3)
ax.text(9.6,1.45,'never seen by the generators',ha='center',va='center',fontsize=7.9,color='#444444')
ax.text(4.95,6.48,'defaulters removed at random',ha='center',va='center',fontsize=7.6,color='#444444')
arrow(ax,4.95,6.9,4.95,6.15,color=GRAY,ls='--')
fig.savefig(OUT+'fig4_design.pdf'); plt.close(fig)

# ---------- F2 TABULARGAN losses, seed 1, final configuration (SAS log)
L=json.load(open('figures/scripts/tg_loss_seed1_ae150.json'))
fig,axs=plt.subplots(1,2,figsize=(15.5*CM,5.6*CM),gridspec_kw={'width_ratios':[1,1.5]})
ax=axs[0]; e=np.arange(1,151)
ax.axvspan(0.5,3.5,color=LIGHT,lw=0); ax.annotate('runs with three\nepochs stop here',xy=(3,0.19),xytext=(25,0.22),fontsize=7.6,color='#555555',va='center',arrowprops=dict(arrowstyle='-',color='#888888',lw=0.6))
ax.plot(e,L['ae'],color=BLUE,lw=1.4); ax.set_xlabel('Autoencoder epoch'); ax.set_ylabel('Autoencoder loss'); ax.set_xlim(0,151); ax.set_ylim(0,0.27); grid(ax)
ax.set_title('(a) Autoencoder, 150 epochs',fontsize=9.5,loc='left')
ax=axs[1]; e=np.arange(1,301)
ax.axhline(0,color='#bbbbbb',lw=0.6)
ax.plot(e,L['g'],color=BLUE,lw=1.0,label='generator'); ax.plot(e,L['d'],color=ORANGE,lw=1.0,label='critic')
ax.set_xlabel('GAN epoch'); ax.set_ylabel('Loss'); ax.set_xlim(0,301); grid(ax)
ax.text(10,1.78,'generator',fontsize=8.3,color=INK); ax.text(10,0.22,'critic',fontsize=8.3,color=INK); ax.set_ylim(-1.6,2.0); ax.set_title('(b) Generator and critic, 300 epochs',fontsize=9.5,loc='left')
fig.tight_layout(); fig.savefig(OUT+'fig4_tg_loss.pdf'); plt.close(fig)

# ---------- F3 SMOTE categories (SAS PROC FREQ, seed 1; hmeq example of the guide)
panels=[('Other debtors (German Credit)',['co-applicant','guarantor','none'],[7.62,2.38,90.00],[34.64,33.21,32.14]),
        ('Foreign worker (German Credit)',['no','yes'],[1.43,98.57],[46.79,53.21]),
        ('Job (German Credit)',['management, self-employed','skilled employee','unemployed or unskilled\nnon-resident','unskilled resident'],[16.19,61.90,2.86,19.05],[25.71,30.00,23.21,21.07]),
        ('Job (hmeq example of the SAS guide)',['Mgr','Office','Other','ProfExe','Sales','Self'],[15.00,12.67,44.00,19.33,4.67,4.33],[19.00,14.80,16.80,15.10,17.00,17.30])]
fig,axs=plt.subplots(2,2,figsize=(15.5*CM,10.5*CM),gridspec_kw={'height_ratios':[1,1.35]})
for ax,(t,cats,r,s) in zip(axs.flat,panels):
    y=np.arange(len(cats)); h=0.38
    ax.barh(y-h/2-0.01,r,h,color=BLUE,label='real defaulters'); ax.barh(y+h/2+0.01,s,h,color=ORANGE,label='SMOTE records')
    ax.axvline(100/len(cats),color=GRAY,lw=0.8,ls=':')
    ax.set_yticks(y); ax.set_yticklabels(cats,fontsize=8); ax.invert_yaxis(); ax.set_xlim(0,100); ax.set_xlabel('Per cent',fontsize=8.5)
    ax.set_title(t,fontsize=9.2,loc='left'); ax.grid(axis='x',color='#e6e6e6',lw=0.6); ax.set_axisbelow(True)
    for yi,(a,b) in enumerate(zip(r,s)):
        ax.text(a+1,yi-h/2-0.01,f'{a:.1f}',va='center',fontsize=7,color='#444444'); ax.text(b+1,yi+h/2+0.01,f'{b:.1f}',va='center',fontsize=7,color='#444444')
h1,l1=axs[0,0].get_legend_handles_labels()
fig.legend(h1+[plt.Line2D([],[],color=GRAY,lw=0.8,ls=':')],l1+['equal share of all categories'],loc='upper center',ncol=3,fontsize=8.3,bbox_to_anchor=(0.5,1.0))
fig.tight_layout(rect=(0,0,1,0.94)); fig.savefig(OUT+'fig4_smote_cats.pdf'); plt.close(fig)

# ---------- F4 Data Maker against epsilon (Tables 4.8 and 4.9)
xl=['0.1','1','10','10,000\n(control)']; x=np.arange(4)
hist={'PrivBayes':[64,65,79,94],'MST':[65,88,97.6,99.4]}; mi={'PrivBayes':[64,65,64,79],'MST':[63,67,70,70]}
auc={'PrivBayes':[0.566,0.406,0.465,0.740],'MST':[0.466,0.563,0.467,0.474]}
fig,axs=plt.subplots(1,3,figsize=(15.5*CM,5.4*CM))
for ax,(d,t,yl) in zip(axs,[(hist,'(a) Histogram similarity','Per cent (Data Maker)'),(mi,'(b) Mutual information similarity','Per cent (Data Maker)'),(auc,'(c) TSTR AUC, logistic','AUC on the test set')]):
    for k,c,mk in [('PrivBayes',BLUE,'o'),('MST',ORANGE,'s')]:
        ax.plot(x,d[k],color=c,lw=1.5,marker=mk,ms=4.5,label=k,markeredgecolor='white',markeredgewidth=0.8)
    ax.set_xticks(x); ax.set_xticklabels(xl,fontsize=7.8); ax.set_xlabel('ε',fontsize=9); ax.set_title(t,fontsize=9,loc='left'); ax.set_ylabel(yl,fontsize=8.3); grid(ax)
axs[0].set_ylim(50,100); axs[1].set_ylim(50,100)
axs[2].axhline(0.777,color=GRAY,lw=0.9,ls='--'); axs[2].text(0.0,0.787,'real training data 0.777',fontsize=7.4,color='#555555')
axs[2].axhline(0.5,color='#cccccc',lw=0.7,ls=':'); axs[2].set_ylim(0.35,0.85)
axs[0].legend(loc='lower right',fontsize=8)
fig.tight_layout(); fig.savefig(OUT+'fig4_dm_eps.pdf'); plt.close(fig)

# ---------- F5 relations, Table 4.10
groups=['property\n– housing','current account\n– default','duration\n– amount','mean of ten\nstrongest pairs']
S10=[('Real training data',GRAY,[0.557,0.339,0.278,0.347]),('Data Maker PrivBayes',BLUE,[0.501,0.349,0.253,0.281]),
     ('Data Maker MST',ORANGE,[0.000,0.054,0.000,0.068]),('dpmm MST, default discretiser',AQUA,[0.557,0.339,0.187,0.235]),
     ('dpmm MST, 100 equal-width bins',YELLOW,[0.558,0.340,0.304,0.250])]
S1=[('Real training data',GRAY,[0.557,0.339,0.278,0.347]),('Data Maker MST',ORANGE,[0.000,0.071,0.000,0.021]),
    ('dpmm MST, default discretiser',AQUA,[0.000,0.513,0.165,0.227]),('dpmm MST, 100 equal-width bins',YELLOW,[0.150,0.229,0.208,0.190])]
fig,axs=plt.subplots(1,2,figsize=(15.5*CM,7.0*CM),sharey=True,gridspec_kw={'width_ratios':[1.25,1]})
for ax,S,t in [(axs[0],S10,'(a) ε = 10,000'),(axs[1],S1,'(b) ε = 1')]:
    n=len(S); w=0.8/n; x=np.arange(len(groups))
    for i,(lab,c,v) in enumerate(S):
        ax.bar(x-0.4+w/2+i*w,v,w*0.92,color=c,label=lab)
    ax.set_xticks(x); ax.set_xticklabels(groups,fontsize=7.2); ax.set_title(t,fontsize=9.2,loc='left'); grid(ax); ax.set_ylim(0,0.62)
axs[0].set_ylabel("Cramér's V (bias-corrected)",fontsize=8.5)
h,l=axs[0].get_legend_handles_labels()
fig.legend(h,l,loc='upper center',ncol=3,fontsize=7.9,bbox_to_anchor=(0.5,1.0))
fig.tight_layout(rect=(0,0,1,0.86)); fig.savefig(OUT+'fig4_relations.pdf'); plt.close(fig)

# ---------- F6 the four MST tests, synthetic heat maps from Data Maker
import matplotlib.image as mpimg
up='data_maker/screenshots/'
P=[('A. Without differential privacy',up+'screenshot_9e9a707e.png'),('B. Without compression of domains',up+'screenshot_5dfb2da2.png'),
   ('C. 10,000 iterations',up+'screenshot_6a639730.png'),('D. Without duration, amount and age',up+'screenshot_b8565f30.png')]
fig,axs=plt.subplots(2,2,figsize=(15.5*CM,15.0*CM))
for ax,(t,p) in zip(axs.flat,P):
    im=mpimg.imread(p); ax.imshow(im); ax.axis('off'); ax.set_title(t,fontsize=9)
fig.tight_layout(pad=0.4); fig.savefig(OUT+'fig4_mst_tests.pdf',dpi=300); plt.close(fig)
print('done')

# ---------- F7 pilots, histogram similarity of credit risk (Data Maker screenshots)
from PIL import Image
P=[('PrivBayes, 3 parents, 100 bins (82%)',up+'screenshot_562f3b85.png',58),('PrivBayes, 1 parent, 10 bins (74%)',up+'screenshot_b25e7432.png',52),('MST, defaults (94%)',up+'screenshot_645256d3.png',57)]
fig,axs=plt.subplots(1,3,figsize=(15.5*CM,4.6*CM))
for ax,(t,p,top) in zip(axs,P):
    im=Image.open(p); w,h=im.size; im=im.crop((0,top,w,h))
    ax.imshow(im); ax.axis('off'); ax.set_title(t,fontsize=8.5)
fig.tight_layout(pad=0.3); fig.savefig(OUT+'fig4_pilots_risk.pdf',dpi=300); plt.close(fig)
print('pilots done')
