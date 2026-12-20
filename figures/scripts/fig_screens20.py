exec(open('figures/scripts/make_figs4.py').read().split('# ---------- helpers')[0])
from PIL import Image; import numpy as np
U='data_maker/screenshots/'
# versions list without the creation-date column and without the filter row
im=Image.open(U+'screenshot_49005fb5.png').convert('RGB').crop((385,255,1622,640))
a=np.array(im); a=np.concatenate([a[:86],a[126:]]); Image.fromarray(a).save(OUT+'fig4_dm_versions.png')
Image.open(U+'screenshot_9c872d79.png').convert('RGB').save(OUT+'fig4_dm_cards.png')
Image.open(U+'screenshot_a8313d9e.png').convert('RGB').crop((0,0,1125,542)).save(OUT+'fig4_dm_generate.png')
# MST control, seeds 2 and 3
rows=[('seed 2',['629b3726','8d35b0dc']),('seed 3',['9bb3d17d','fbeab83e'])]
fig,axs=plt.subplots(2,2,figsize=(11*CM,10.6*CM))
for i,(rn,fs) in enumerate(rows):
    for j,(cn,f) in enumerate(zip(['synthetic data','similarity'],fs)):
        ax=axs[i,j]; ax.imshow(np.array(Image.open(U+'screenshot_'+f+'.png').convert('RGB'))); ax.axis('off')
        ax.set_title(f'MST, {rn}, {cn}',fontsize=8.6)
fig.tight_layout(pad=0.3,h_pad=0.6,w_pad=0.4)
fig.savefig(OUT+'fig4_mst_seeds.pdf',dpi=300)
print(OUT)
