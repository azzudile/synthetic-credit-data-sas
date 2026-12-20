from PIL import Image; import numpy as np, sys
def load(f):
    im=np.array(Image.open(f).convert('RGB')).astype(float)
    g=im.sum(2); mask=g<745
    r=mask.sum(1); 
    # heatmap rows: contiguous block from top
    rows=np.where(r>300)[0]
    # split blocks
    blocks=np.split(rows, np.where(np.diff(rows)>3)[0]+1)
    hm=blocks[0]; 
    cols=np.where(mask[hm[0]:hm[-1]].sum(0)>(hm[-1]-hm[0])*0.8)[0]
    y0,y1,x0,x1=hm[0],hm[-1],cols[0],cols[-1]
    # colorbar: last block of rows
    cb=blocks[-1]; cy=(cb[0]+cb[-1])//2
    cbcols=np.where(mask[cy]>0)[0]
    cbar=im[cy, cbcols[0]+3:cbcols[-1]-3]
    return im,(y0,y1,x0,x1),cbar
def vals(f,n=21):
    im,(y0,y1,x0,x1),cbar=load(f)
    hs=(y1-y0)/n; ws=(x1-x0)/n
    M=np.zeros((n,n))
    for i in range(n):
        for j in range(n):
            c=im[int(y0+(i+.5)*hs)-2:int(y0+(i+.5)*hs)+3, int(x0+(j+.5)*ws)-3:int(x0+(j+.5)*ws)+4].reshape(-1,3).mean(0)
            k=np.argmin(((cbar-c)**2).sum(1)); M[i,j]=k/(len(cbar)-1)
    return M,(y0,y1,x0,x1)
if __name__=='__main__':
    np.set_printoptions(precision=2,linewidth=250,suppress=True)
    for f in sys.argv[1:]:
        M,b=vals(f); print(f,b); print(M)
