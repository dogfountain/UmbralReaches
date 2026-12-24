"""Surfaces shared by the foes with flesh: skin relief, dead skin, raw flesh, horn, linen, wraps round a body, hair. Called from foe.py: `import flesh; flesh.G=globals()` once inside the first hook."""
import numpy as np
from anatomy import *
F=np.float32
col=lambda *c:np.array(c,F)[None]; mix=lambda a,b,t:a*(1-t)+b*t
def relief(pc,p,w,DS=2.3,k=1.,veins=1.,crease=1.,rough=1.,linen=False):
    """height in metres and the masks paint() reads. slots: skin, raw, horn, ember, dark (linen=True: slot 4 is wet cloth drawn over the body)"""
    a=(lic(p,pc.vol,46*DS,3.1,.0070/DS,11)-.5)/.105; fib=(lic(p,pc.vol,120*DS,9.2,.0028/DS,9)-.5)/.105; lump=noise(p,24*DS,5.5,3)-.5; W1,_=worley(p,150*DS*k**.4,2.2); pore=1-ss(.05,.35,W1); c1,c2=worley(p,34*DS,7.7); cr=1-ss(.0,.09,c2-c1)
    ve=np.abs(noise(p,7*DS,8.8,3)-.5); ve=(1-ss(.004,.020,ve))*ss(.46,.58,noise(p,4*DS,3.9,2)); ck=np.abs(noise(p,10*DS,1.8,4)-.5); ck=1-ss(.002,.012,ck)
    hs=rough*.0010*lump+.00045*fib+.00055*a*ss(.45,.7,noise(p,3*DS,2.2,2))-.00028*pore-.0009*crease*cr*ss(.40,.62,noise(p,5*DS,4.4,3))+.0011*veins*ve; hr=.0009*fib+.0016*lump; hb=.0004*fib-.0009*ck+.0010*lump; m=dict(fib=fib,lump=lump,pore=pore,crease=cr,vein=ve,crack=ck); hd=hr
    if linen: f1=noise(p,11*DS,2.7,2)-.5; big=(lic(p,pc.vol,20*DS,6.6,.0160/DS,13)-.5)/.105; m['fold']=ss(.35,1.7,big); hd=.0030*f1+.0011*np.clip(big,-2,2)+.0014*m['fold']+.00035*a+.00022*fib       # folds run the way the cloth hangs; the weave is far too fine to see at this map size
    return w[:,0]*hs+w[:,1]*hr+w[:,2]*hb+w[:,3]*.0018*lump+w[:,4]*hd,m
def dead(p,m,w,av,pale=(.300,.272,.250),deep=(.120,.108,.104),bruise=(.120,.055,.060),mould=(.115,.120,.095),dirt=None,bone=((.42,.34,.235),(.66,.57,.42)),raw=((.055,.012,.012),(.200,.040,.034)),dark=((.020,.018,.018),(.060,.052,.048)),wet=0.,blot=.66,linen=None):
    """albedo (linear), roughness. dirt: 0..1 mask of earth or soot over skin and horn"""
    n1=noise(p,8,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,17,2.4,4)[:,None]; W_=[w[:,i:i+1] for i in range(5)]; fib=np.clip(m['fib']*.5+.5,0,1)[:,None]; dirt=np.zeros((len(p),1),F) if dirt is None else dirt.reshape(-1,1); cr,ve=m['crease'][:,None],m['vein'][:,None]
    s=mix(col(*deep),col(*pale),ss(.30,.68,n1))*(.84+.30*n2); s=mix(s,col(*bruise),ss(.52,.68,n3)*blot); s=mix(s,col(*mould),ss(.56,.72,noise(p,11,8.4,3))[:,None]*.50); s=mix(s,col(*bruise)*.8,ve*.55); s=mix(s,s*.55,cr*.55); s=mix(s,col(.030,.022,.019)*(.7+.9*n2),dirt*(.62+.38*ss(.35,.6,n3)))
    f=mix(col(*raw[0]),col(*raw[1]),n2)*(.6+.7*fib); h=mix(col(*bone[0]),col(*bone[1]),ss(.3,.66,n1)); h=mix(h,col(.030,.022,.018),(dirt*.86).clip(0,.86)); h=mix(h,col(.16,.085,.045),ss(.45,.62,n3)*.55)*(.85+.25*fib); h=mix(h,h*.35,m['crack'][:,None]*.7)
    if linen is None: d=mix(col(*dark[0]),col(*dark[1]),n1)*(.7+.6*fib); rd=.78
    else: d=mix(col(*linen[0]),col(*linen[1]),ss(.25,.75,n1)*.6+.4*m['fold'][:,None])*(.75+.35*n2); d=mix(d,col(.10,.060,.035),ss(.50,.70,n3)*.55); d=mix(d,col(.030,.022,.019),dirt*.8); rd=.90
    a=W_[0]*s+W_[1]*f+W_[2]*h+W_[3]*col(.02,.012,.01)+W_[4]*d; r=W_[0]*(.74-.16*ve+.10*n2-.10*dirt-.34*wet)+W_[1]*.38+W_[2]*(.46+.2*n2)+W_[3]*.5+W_[4]*rd; cav=ss(.20,.78,av)[:,None]; a=a*(.30+.70*cav); a=mix(a,a*col(.88,.62,.60),(1-cav)*.6); return a,r.ravel()
def wrap(G,z0,z1,rx,ry,fx,fy,u0,u1,ph=.7,rows=9,cols=61,cy=.0,a0=np.pi/2,span=2*np.pi,skew=0.,tilt=.02,bones=None,wave=.017,drop=.30):
    """a cloth tube or part of one round the hips: G is foe.py's globals(); u0..u1 its strip of the cloth map; bones(T,a) -> weights by name"""
    U,T=G['grid'](rows,cols); a=U*span+a0; fo=G['folds'](a,ph)*T**.8; d=1+drop*np.sin(a+skew)*T; X=np.cos(a)*(rx+fx*T**.8+wave*fo); Y=cy+np.sin(a)*(ry+fy*T**.8+wave*fo); Z=z0+(z1-z0)*T*d+.012*np.sin(2*a+ph)*(1-T)-tilt*np.cos(a)*(1-T); L=ss(-.35,.35,np.cos(a)); s=np.clip(T*1.2-.05,0,1)*.82
    w=bones(T,a) if bones else dict(Hips=1-s,LeftUpperLeg=s*L,RightUpperLeg=s*(1-L)); FT=G['FOOT']; G['sheet'](np.stack([X,Y,Z],-1),np.stack([u0+U*(u1-u0),1-FT+.006+T*(FT-.012)],-1),G['W_'](U.shape,**w))
def linen_strip(X,Y,N_n,lo=(.060,.046,.034),hi=(.215,.170,.118),stain=(.085,.020,.016),hem=.62,tear=.70,holes=.655,soil=.80,stained=.55):
    """woven cloth: linear albedo, roughness, alpha with a torn hem, height"""
    H,S=X.shape; fo=N_n(75,1.6,1.,2); fine=N_n(260,5,2.,3); big=N_n(16,4,3.,4); mot=N_n(60,14,4.,3); we=.5+.25*np.sin(X*S*np.pi/2.4)+.25*np.sin(Y*H*np.pi/2.4); mx=lambda a,b,t:a*(1-t)+b*t
    a=mx(np.array(lo,F),np.array(hi,F),(ss(.25,.8,fo)*.6+.4*big)[...,None])*(.62+.55*we*.8+.25*fine)[...,None]; a=mx(a,np.array([.030,.022,.018],F),(ss(.30,1.,Y+.35*(mot-.5))*soil)[...,None]); a=mx(a,np.array(stain,F),(ss(.60,.72,big)*stained)[...,None])
    edge=hem+tear*(N_n(42,0.,5.,3)-.5)+.42*(N_n(150,0.6,6.,2)-.5); al=(Y<edge).astype(F); al[((N_n(48,7,7.,3)>holes)&(Y>.18))|((np.abs(N_n(26,.5,8.,2)-.5)<.012)&(Y>.35))]=0; return a,.94+0*fo,al,(fo*2.0+fine*.6+we*.12).astype(F)
def rope_region(X,Y,x0,x1,a,ro,al,Hm,c=(.17,.125,.075)):
    H,S=X.shape; m=(X>x0)&(X<x1); t=.5+.5*np.sin(X*900+Y*H*.16); a[m]=(np.array(c,F)*(.45+.75*t[...,None]))[m]; al[m]=1; Hm[m]+=(t*2.2)[m]
def hair_region(X,Y,N_n,x0,a,ro,al,Hm,lo=(.022,.019,.020),hi=(.150,.140,.145),thin=.33,cell=.0385):
    m=X>x0; st=N_n(620,2.2,9.,2); s2=N_n(210,1.,4.,2); q=((X-x0-.0015)%cell)/cell; a[m]=((np.array(lo,F)*(1-ss(.35,.75,st)[...,None])+np.array(hi,F)*ss(.35,.75,st)[...,None])*(.8+.4*s2[...,None]))[m]; ro[m]=.55; al[m]=((st>thin+.30*Y)&(q>.03)&(q<.93)).astype(F)[m]; Hm[m]+=(st*2.5)[m]
