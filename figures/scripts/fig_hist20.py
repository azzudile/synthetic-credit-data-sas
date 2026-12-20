exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
from PIL import Image; import numpy as np
U='data_maker/screenshots/'
def crop(f,box): return np.array(Image.open(U+'screenshot_'+f+'.png').convert('RGB').crop(box))
pan=[('PrivBayes, default settings (3 parents, 100 bins): similarity 41%',crop('7bab8ad1',(0,60,1371,730))),
     ('PrivBayes, 1 parent and 10 bins: similarity 53%',crop('eabb8579',(14,200,1413,864))),
     ('MST, default settings: similarity 43%',crop('168461ad',(15,212,1423,881)))]
fig,axs=plt.subplots(3,1,figsize=(13.5*CM,20*CM))
for ax,(t,im) in zip(axs,pan): ax.imshow(im); ax.axis('off'); ax.set_title(t,fontsize=9)
fig.tight_layout(pad=0.3,h_pad=0.8)
fig.savefig(OUT+'fig4_pilots_amount.pdf',dpi=300)
Image.fromarray(crop('b0f99e07',(5,92,1379,856))).save(OUT+'fig4_ld_mst_risk.png')
