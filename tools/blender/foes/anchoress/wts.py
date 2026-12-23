"""which bone each piece follows"""
from fk import *; from lib import *
ix={n:i for i,n in enumerate(names)}; NB=len(names)
def W0(n,**k):
    w=np.zeros((n,NB),F)
    for b,x in k.items(): w[:,ix[b]]=x
    return w
def labelw(P,v,soft):
    lab=sorted(set(P.lab)); D=np.full((len(v),len(lab)),9.,F); R=P.arr()
    for r,l in zip(R,P.lab):
        if r[1]!=0: continue
        k=lab.index(l); a,b=r[4:7],r[7:10]; t=int(r[0])
        if t in(0,4,5): ba=b-a; h=np.clip(((v-a)@ba)/(ba@ba+1e-12),0,1); rr=r[10]+(r[11]-r[10])*h; q=np.linalg.norm(v-a-h[:,None]*ba,axis=1)-rr
        elif t in(1,3): q=(np.linalg.norm((v-a)/b,axis=1)-1)*b.min()
        else: x=v-a; hh=x@b; q=np.sqrt((np.sqrt(np.maximum((x*x).sum(1)-hh*hh,0))-r[10])**2+hh*hh)-r[11]
        D[:,k]=np.minimum(D[:,k],q)
    e=np.exp(-(D-D.min(1,keepdims=True))/soft); e/=e.sum(1,keepdims=True); w=np.zeros((len(v),NB),F)
    for k,l in enumerate(lab): w[:,ix[l]]=e[:,k]
    return w
def wsmooth(w,f,n):
    from scipy.sparse import coo_matrix,diags
    N=len(w); i=np.r_[f[:,0],f[:,1],f[:,2],f[:,1],f[:,2],f[:,0]]; j=np.r_[f[:,1],f[:,2],f[:,0],f[:,0],f[:,1],f[:,2]]; M=coo_matrix((np.ones(len(i)),(i,j)),shape=(N,N)).tocsr(); M=diags(1/np.maximum(np.asarray(M.sum(1)).ravel(),1))@M
    for _ in range(n): w=.5*w+.5*(M@w)
    return w.astype(F)
CA=np.array([np.arctan2(J[f'Cloth_robe_{k}_0'][1]+.02,J[f'Cloth_robe_{k}_0'][0]) for k in range(8)])
def robew(v,cloth=.30):
    """hips above, then half the sprung hem chains and half the leg inside: it swings, and no knee comes through it."""
    n=len(v); w=np.zeros((n,NB),F); x,y,z=v.T; s=1-ss(.42,.97,z); a=np.arctan2(y+.02,x); d=np.abs((a[:,None]-CA[None]+np.pi)%(2*np.pi)-np.pi); k=np.argsort(d,1)[:,:2]; dd=np.take_along_axis(d,k,1); u=dd[:,1]/(dd.sum(1)+1e-9); sg=np.clip((.68-z)/.265,0,2); i0=np.minimum(sg.astype(int),1); fr=sg-i0; r=np.arange(n)
    for j,uu in ((0,u),(1,1-u)):
        for m,ff in ((0,1-fr),(1,fr)): b=np.array([[ix[f'Cloth_robe_{c}_{q}'] for q in range(3)] for c in range(8)])[k[:,j],i0+m]; np.add.at(w,(r,b),s*cloth*uu*ff)
    L=ss(-.085,.085,x); kn=ss(.34,.56,z); lg=s*(1-cloth); w[:,ix['LeftUpperLeg']]+=lg*L*kn; w[:,ix['LeftLowerLeg']]+=lg*L*(1-kn); w[:,ix['RightUpperLeg']]+=lg*(1-L)*kn; w[:,ix['RightLowerLeg']]+=lg*(1-L)*(1-kn); w[:,ix['Hips']]+=1-s; return w
def weigh(k,P,v,f):
    n=len(v)
    if k=='crag': return W0(n,UpperChest=1.)
    if k=='robe': return robew(v)
    if k=='anchor': return W0(n,Prop_anchor=1.)
    if k=='lantern': return W0(n,Cloth_lantern_0=1.)
    soft,it={'habit':(.020,14),'veil':(.016,12),'head':(.007,5),'hand_l':(.005,3),'hand_r':(.005,3),'feet':(.006,5)}[k]; w=labelw(P,v,soft); return wsmooth(w,f,it)
