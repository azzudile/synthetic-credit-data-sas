import numpy as np, matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager as fm
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch
for f in ['texgyretermes-regular.otf','texgyretermes-italic.otf','texgyretermes-bold.otf','texgyretermes-bolditalic.otf']:
    fm.fontManager.addfont('/usr/share/texmf/fonts/opentype/public/tex-gyre/'+f)
plt.rcParams.update({'font.family':'TeX Gyre Termes','mathtext.fontset':'stix','font.size':10,'text.color':'#222222'})
BLUE='#257de0'; ORANGE='#f47230'; GRAY='#9a9a9a'; INK='#222222'; LIGHT='#e9eef5'; LORANGE='#fdeee6'; SUB='#444444'
CM=1/2.54; OUT='figures/'
import os; os.makedirs(OUT,exist_ok=True)
def canvas(w,h):
    fig=plt.figure(figsize=(w*CM,h*CM)); ax=fig.add_axes([0,0,1,1]); ax.set_xlim(0,w); ax.set_ylim(0,h); ax.axis('off'); return fig,ax
def rbox(ax,x,y,w,h,fc='white',ec=INK,lw=1.0,ls='-'):
    ax.add_patch(FancyBboxPatch((x,y),w,h,boxstyle='round,pad=0,rounding_size=0.18',fc=fc,ec=ec,lw=lw,ls=ls))
def arrow(ax,x0,y0,x1,y1,color=INK,ls='-',style='-|>',cs=None):
    kw=dict(arrowstyle=style,mutation_scale=10,color=color,lw=1.0,linestyle=ls,shrinkA=0,shrinkB=0)
    if cs: kw['connectionstyle']=cs
    ax.add_patch(FancyArrowPatch((x0,y0),(x1,y1),**kw))
def save(fig,name):
    fig.savefig(OUT+name+'.png',dpi=300); fig.savefig(OUT+name+'.pdf'); plt.close(fig)

# ---------- Figure 1.1  demands in opposite directions
W,H=15.5,7.2; fig,ax=canvas(W,H)
L=dict(x=0.05,w=5.55); R=dict(x=9.9,w=5.55); top=6.1; bot=0.5
rbox(ax,L['x'],bot,L['w'],top-bot,fc=LIGHT,ec=BLUE)
rbox(ax,R['x'],bot,R['w'],top-bot,fc=LORANGE,ec=ORANGE)
ax.text(L['x']+L['w']/2,top-0.45,'Use less personal data',ha='center',va='center',fontsize=10,fontweight='bold')
ax.text(R['x']+R['w']/2,top-0.45,'Use more and better data',ha='center',va='center',fontsize=10,fontweight='bold')
left=['GDPR, Art. 5(1)(c): only the data\nthat are necessary',
      'GDPR, Arts. 6 and 9: a legal basis;\nstricter rules for special categories',
      'GDPR, Art. 25: data protection\nby design and by default',
      'AI Act, Recital 69: minimisation and\nprotection by design apply to AI']
right=['AI Act, Art. 10: representative,\ncomplete and error-free data',
       'BCBS 239 and ECB guide (2024):\naccurate and complete risk data',
       'EBA (2020): data that represent\nthe population, without bias',
       'EBA AML/CFT (2023): effective\ncontrols, which must detect rare cases']
for k,(a,b) in enumerate(zip(left,right)):
    y=top-1.35-k*1.2
    ax.text(L['x']+0.3,y,a,ha='left',va='center',fontsize=8.6,linespacing=1.15)
    ax.text(R['x']+0.3,y,b,ha='left',va='center',fontsize=8.6,linespacing=1.15)
cx,cw=6.05,3.4; rbox(ax,cx,1.45,cw,3.7,fc='white',ec=INK,lw=1.3)
ax.text(cx+cw/2,4.7,'Synthetic data',ha='center',va='center',fontsize=10.5,fontweight='bold')
ax.text(cx+cw/2,3.0,'if anonymous\n(Recital 26):\noutside the GDPR, yet\nproduced in any volume,\nweighted towards rare\ncases, checked for quality',ha='center',va='center',fontsize=8.6,color=SUB,linespacing=1.2)
arrow(ax,cx,3.3,L['x']+L['w'],3.3); arrow(ax,cx+cw,3.3,R['x'],3.3)
ax.text(W/2,6.75,'more real data clashes with the rules on the left, less real data with those on the right',ha='center',va='center',fontsize=8.6,color=SUB,style='italic')
save(fig,'fig1_1_tensions')

# ---------- Figure 2.1  options for test data (qualitative)
W,H=14.5,8.0; fig,ax=canvas(W,H)
x0,y0,x1,y1=1.0,0.9,14.2,7.7
arrow(ax,x0,y0,x1,y0,style='-|>'); arrow(ax,x0,y0,x0,y1,style='-|>')
ax.text((x0+x1)/2,0.35,'Protection of customers  (low → high)',ha='center',va='center',fontsize=9)
ax.text(0.45,(y0+y1)/2,'Value for testing credit models  (low → high)',ha='center',va='center',fontsize=9,rotation=90)
def opt(x,y,t,s,fc='white',ec=INK,ls='-',w=3.4):
    rbox(ax,x-w/2,y-0.6,w,1.2,fc=fc,ec=ec,ls=ls)
    ax.text(x,y+0.22,t,ha='center',va='center',fontsize=9.3,fontweight='bold')
    ax.text(x,y-0.25,s,ha='center',va='center',fontsize=8.3,color=SUB)
opt(3.1,6.7,'Production data','DORA: exception only',fc='#f2f2f2',ec=GRAY)
opt(4.6,4.9,'Pseudonymised data','still personal data (EDPB)')
opt(9.3,3.1,'Anonymised data','hard to achieve, less useful')
opt(11.9,1.55,'Randomised data','no patterns left to test',w=3.6)
opt(11.6,6.3,'Synthetic data','position to be verified (Ch. 4)',fc=LIGHT,ec=BLUE,ls='--',w=3.9)
ax.text(6.6,7.35,'DORA allows only these three in non-production:',fontsize=8.3,color=SUB,ha='left') if False else None
save(fig,'fig2_1_test_data')

# ---------- Figure 2.2  problems -> requirements -> measures
W,H=15.5,8.2; fig,ax=canvas(W,H)
cols=[(0.6,3.9),(5.4,3.6),(10.4,5.0)]
heads=['Problem (Chapter 2)','Requirement (Section 2.4)','Measured in Chapter 4 by']
for (x,w),h in zip(cols,heads): ax.text(x+w/2,7.85,h,ha='center',va='center',fontsize=9.3,fontweight='bold',color=SUB)
rows=[6.75,4.95,3.15,1.35]; bh=1.25
reqs=['1. Rare outcomes','2. Fidelity','3. Privacy','4. No amplified\ndistortion']
meas=['AUC, Brier score and coefficients\nof models trained on synthetic data,\ntested on real records; low-default runs',
      'TVD, JSD and Spearman correlation;\nCramér\'s V between pairs of variables',
      'distance to closest record; membership\nand attribute inference; budget ε',
      'share of defaults, calibration of PDs,\nbias metrics across age groups']
for y,r,m in zip(rows,reqs,meas):
    x,w=cols[1]; rbox(ax,x,y-bh/2,w,bh,fc=LIGHT,ec=BLUE); ax.text(x+w/2,y,r,ha='center',va='center',fontsize=9.5,fontweight='bold',linespacing=1.1)
    x2,w2=cols[2]; rbox(ax,x2,y-bh/2,w2,bh); ax.text(x2+0.25,y,m,ha='left',va='center',fontsize=8.4,linespacing=1.15)
    arrow(ax,x+w,y,x2,y)
probs=[(rows[0],'2.1 Too few defaults'),((rows[1]+rows[3])/2+0.0,'2.2 Data quality\nand aggregation'),(rows[2],'')]
x,w=cols[0]
# problem boxes
pP=[(rows[0],'2.1  Too few defaults'),(rows[1],'2.2  Data quality\nand aggregation'),(rows[2],'2.3  Data that cannot be\nreused, shared or tested')]
for y,t in pP:
    rbox(ax,x,y-bh/2,w,bh,fc=LORANGE,ec=ORANGE); ax.text(x+0.25,y,t,ha='left',va='center',fontsize=9.3,linespacing=1.15)
xr=cols[1][0]
arrow(ax,x+w,rows[0],xr,rows[0]); arrow(ax,x+w,rows[1],xr,rows[1]); arrow(ax,x+w,rows[2],xr,rows[2])
# 2.2 -> 4 routed along the left margin, below 2.3
xl=0.2
ax.plot([x,xl,xl,x+1.2],[rows[1],rows[1],rows[3],rows[3]],color=INK,lw=1.0,solid_joinstyle='miter')
arrow(ax,x+1.2,rows[3],xr,rows[3])
save(fig,'fig2_2_requirements')
print('ok')
