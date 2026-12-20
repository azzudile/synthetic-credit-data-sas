import sys; sys.path.insert(0,'figures/scripts')
exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
from PIL import Image; import numpy as np
from matplotlib.patches import Rectangle
from mi_px import load
S='data_maker/screenshots/'
rows=[('PrivBayes','pb_e10000'),('MST','mst_e10000')]
cols=[('real training data','source'),('synthetic data','synthetic'),('similarity','similarity')]
fig,axs=plt.subplots(2,3,figsize=(15.5*CM,9.6*CM))
for i,(rn,d) in enumerate(rows):
    for j,(cn,f) in enumerate(cols):
        p=S+d+'/'+f+'.png'; im=np.array(Image.open(p).convert('RGB'))
        _,(y0,y1,x0,x1),_=load(p)
        ax=axs[i,j]; ax.imshow(im); ax.axis('off')
        ax.set_title(f'{rn}, {cn}',fontsize=8.6)
        n=21; hs=(y1-y0)/n; ws=(x1-x0)/n
        for (r,c) in [(9,16),(16,9)]:   # housing (10th) x property (17th), 0-based
            ax.add_patch(Rectangle((x0+c*ws-1,y0+r*hs-1),ws+2,hs+2,fill=False,ec=ORANGE,lw=1.1))
fig.tight_layout(pad=0.3,h_pad=0.6,w_pad=0.4)
fig.savefig(OUT+'fig4_mi_control.pdf',dpi=300)
