"""The Wretch: somebody who starved digging the graves open. Hands grown into hooks, one arm heavier than the other, the spine come through the skin of the back; it carries nothing."""
from anatomy import *
NAME='wretch'; FOOT=.20; MATERIALS=('Flesh','Rags'); CLAY=[(.42,.33,.29),(.24,.07,.06),(.62,.53,.40),(1.,.55,.12),(.10,.09,.09)]
def hooks(p,side,L,rng):                                   # what digging made of the hands: long uneven horn, black at the root
    x=1 if side=='Left' else -1; G=lambda n:J[side+n].copy(); pal=np.cross(G('MiddleProximal')-G('Hand'),G('IndexProximal')-G('LittleProximal')); pal/=np.linalg.norm(pal); pal*=-1 if np.dot(pal,V(-x,0,-1))<0 else 1
    for n,k in (('Index',1.),('Middle',1.18),('Ring',1.02),('Little',.72)):
        a,b=G(n+'Intermediate'),G(n+'Distal'); u=(b-a)/np.linalg.norm(b-a); p.cur=side+n+'Distal'; l=L*k*rng.uniform(.85,1.12); t=b+u*.004-pal*.002; q=crv([t,t+u*l*.45-pal*l*.10,t+u*l*.85+pal*l*.06,t+u*l*1.0+pal*l*.34],9); p.chain(q,np.interp(np.linspace(0,1,9),[0,.12,.6,1],[.0095,.0092,.0062,.0010]),k=.004,mat=BONE); p.ell(t,(.0112,.0112,.0112),k=.006,mat=SKIN)
def spines(p,rng):                                         # the row of the back, broken out
    N,U,S0=J['Neck'],J['UpperChest'],J['Spine']
    for i in range(11):
        u=i/10; z=lerp(N[2]+.005,S0[2]+.03,u); y=np.interp(z,[S0[2],U[2]+.03,N[2]-.07,N[2]+.02],[.085,.118,.118,.060]); l=(.028+.085*np.exp(-((u-.30)/.26)**2))*rng.uniform(.75,1.15); p.cur='Neck' if u<.08 else 'UpperChest' if u<.70 else 'Spine'; a=V(rng.uniform(-.004,.004),y,z); e=a+V(rng.uniform(-.012,.012),l*.86,l*(.55-.75*u)); m=lerp(a,e,.5)+V(0,.006,.010)
        p.ell(a+V(0,.002,0),(.0165,.0145,.0165),k=.014,mat=SKIN); p.chain([a-V(0,.012,0),m,e],[.0105,.0072,.0020],k=.005,mat=BONE)
        for x in (1,-1): p.chain([a+V(0,.006,0),a+V(x*.024,.004,-.004)],[.0070,.0045],k=.008,mat=BONE if i%3==0 else SKIN)
def body():
    rng=np.random.default_rng(11); p=LP(); torso(p,.95,.85,rng=rng); neck(p,.9)
    arm(p,'Left',.85,.90,claws=.0,rng=rng); arm(p,'Right',.45,1.35,claws=.0,rng=rng); leg(p,'Left',.80,.95,nails=.012,rng=rng); leg(p,'Right',.80,.95,nails=.012,rng=rng); spines(p,rng); hooks(p,'Left',.075,rng); hooks(p,'Right',.135,rng)
    G=J['RightUpperArm']; p.cur='RightUpperArm'; p.ell(G+V(-.012,.012,.016),(.050,.052,.052),k=.030,mat=SKIN); p.cur='UpperChest'; p.ell(V(-.105,.070,1.372),(.075,.052,.052),k=.045,mat=SKIN)          # the digging side has thickened and pulls the back over
    for k in range(5): a=rng.uniform(-.8,.8); p.chain(crv([V(-.06+.02*k,-.070,1.36-.018*k),V(-.12,-.062+.01*k,1.35-.02*k),G+V(-.01,-.030,-.03-.012*k)],7),rng.uniform(.0030,.0048)*np.array([.6,1,1.1,1,1,.9,.7]),k=.007,mat=SKIN)
    return p
def skull():
    p=LP(); head(p,.95,nose=.35,mouth=.95,lips=.55,brow=1.15,ears=.75,eye=.92,seed=4); rng=np.random.default_rng(9); O=J['Head']+V(0,.004,.004)
    p.cur='Head'; p.ell(O+V(.030,.020,.182),(.022,.030,.009),k=.010,mat=SKIN,op=1)                                                                                                                     # a dent somebody left
    p.ell(O+V(0,-.050,-.018),(.0230,.0230,.0200),k=.006,mat=EMBER)                                                                                                                                     # the coal it swallowed, far back in the throat
    return p
PARTS=dict(body=(body,(-.84,-.35,-.02),(.80,.33,1.62),.0040,33000),head=(skull,(-.14,-.20,1.42),(.14,.14,1.80),.0020,7500))
DENS=dict(body=1.,head=1.9); WBLEND=dict(body=.014,head=.006); WSMOOTH=dict(body=10,head=4)
def height(pc,p,w):
    k=2.2 if pc.name=='head' else 1.; a=(lic(p,pc.vol,46*DS,3.1,.0070/DS,11)-.5)/.105; fib=(lic(p,pc.vol,120*DS,9.2,.0028/DS,9)-.5)/.105; lump=noise(p,24*DS,5.5,3)-.5; W1,W2=worley(p,150*DS*k**.4,2.2); pore=1-ss(.05,.35,W1); c1,c2=worley(p,34*DS,7.7); crease=1-ss(.0,.09,c2-c1)                 # creases like dried mud
    vein=np.abs(noise(p,7*DS,8.8,3)-.5); vein=(1-ss(.004,.020,vein))*ss(.46,.58,noise(p,4*DS,3.9,2)); crack=np.abs(noise(p,10*DS,1.8,4)-.5); crack=1-ss(.002,.012,crack)
    hs=.0010*lump+.00045*fib+.00055*a*ss(.45,.7,noise(p,3*DS,2.2,2))-.00055*pore*.5-.0009*crease*ss(.40,.62,noise(p,5*DS,4.4,3))+.0011*vein; hr=.0009*fib+.0016*lump; hb=.0004*fib-.0009*crack+.0010*lump; h=w[:,0]*hs+w[:,1]*hr+w[:,2]*hb+w[:,3]*.0018*lump+w[:,4]*hr
    return h,dict(fib=fib,lump=lump,pore=pore,crease=crease,vein=vein,crack=crack)
O_=J['Head']+V(0,.004,.004); EY=[O_+V(x*.0312,-.0740,.0425) for x in (1,-1)]
def paint(pc,p,m,w,gn,av):
    n1=noise(p,8,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,17,2.4,4)[:,None]; W_=[w[:,i:i+1] for i in range(5)]; fib=np.clip(m['fib']*.5+.5,0,1)[:,None]; cr=m['crease'][:,None]; ve=m['vein'][:,None]
    ash=mix(col(.120,.108,.104),col(.300,.272,.250),ss(.30,.68,n1)); ash=ash*(.84+.30*n2); ash=mix(ash,col(.120,.055,.060),ss(.52,.68,n3)*.66); ash=mix(ash,col(.115,.120,.095),ss(.56,.72,noise(p,11,8.4,3))[:,None]*.50); ash=mix(ash,col(.10,.062,.075),ve*.55); ash=mix(ash,ash*.55,cr*.55)      # dead skin: bruise, mould, veins
    z=p[:,2]; ax=np.abs(p[:,0]); dirt=np.maximum(ss(.40,.60,ax+.10*(n1[:,0]-.5)),ss(.42,.05,z+.16*(n1[:,0]-.5))*.85)[:,None]                                                                          # earth to the elbows and the knees
    if pc.name=='head': dirt=(ss(.045,.012,np.linalg.norm(p-(O_+V(0,-.085,-.030)).astype(F),axis=1)+.02*(n2[:,0]-.5))*.85)[:,None]                                                                    # and round the mouth
    ash=mix(ash,col(.030,.022,.019)*(.7+.9*n2),dirt*(.62+.38*ss(.35,.6,n3)))
    raw=mix(col(.055,.012,.012),col(.200,.040,.034),n2)*(.6+.7*fib); horn=mix(col(.42,.34,.235),col(.66,.57,.42),ss(.3,.66,n1)); tip=ss(.012,.0,np.abs(m['crack'][:,None]-1)); horn=mix(horn,col(.030,.022,.018),(dirt*.86).clip(0,.86)); horn=mix(horn,col(.16,.085,.045),ss(.45,.62,n3)*.55)*(.85+.25*fib)
    a=W_[0]*ash+W_[1]*raw+W_[2]*horn+W_[3]*col(.02,.012,.01)+W_[4]*col(.03,.025,.025); r=W_[0]*(.74-.16*ve+.10*n2-.10*dirt)+W_[1]*.38+W_[2]*(.46+.2*n2)+W_[3]*.5+W_[4]*.8; cav=ss(.20,.78,av)[:,None]; a=a*(.30+.70*cav); a=mix(a,a*col(.88,.62,.60),(1-cav)*.6); e=np.zeros((len(p),3),F); EM=col(1.,.42,.09); HOT=col(1.,.70,.28)
    if pc.name=='head':
        de=np.min([np.linalg.norm(p-q.astype(F),axis=1) for q in EY],0); iris=np.min([np.linalg.norm(p-(q+V(0,-.0112,0)).astype(F),axis=1) for q in EY],0); k=(ss(.0072,.0042,iris)*1.0+.22*ss(.0135,.008,iris))*W_[3][:,0]*(de<.02); mo=np.linalg.norm(p-(O_+V(0,-.055,-.018)).astype(F),axis=1); k2=.85*W_[3][:,0]*(mo<.05)*ss(.4,.8,noise(p,90,2.,3)*1.3)+.30*np.exp(-(mo/.034)**2)*W_[1][:,0]; e+=mix(EM,HOT,ss(.5,1.,k)[:,None])*(k+k2)[:,None]
    return a,r.ravel(),e
# ------------------------------------------------ what is left of its sack: a wrap at the hips, a rope, a scrap on the thick shoulder; lank hair
def cloth():
    rng=np.random.default_rng(5); H=J['Hips']; zt=H[2]+.105
    def wrap(z0,z1,rx,ry,fx,fy,ph,u0,u1,rows,cols,sk=0.):
        U,T=grid(rows,cols); a=U*2*np.pi+np.pi/2; fo=folds(a,ph)*T**.8; d=1+.30*np.sin(a*1.0+sk)*T; X=np.cos(a)*(rx+fx*T**.8+.017*fo); Y=H[1]+.006+np.sin(a)*(ry+fy*T**.8+.017*fo); Z=z0+(z1-z0)*T*d+.012*np.sin(2*a+ph)*(1-T)-.020*np.cos(a)*(1-T); L=ss(-.35,.35,np.cos(a)); s=np.clip(T*1.2-.05,0,1)*.82; sheet(np.stack([X,Y,Z],-1),np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=1-s,LeftUpperLeg=s*L,RightUpperLeg=s*(1-L)))
    wrap(zt,.56,.142,.104,.030,.040,.7,.004,.360,9,61); wrap(zt+.004,.735,.149,.111,.040,.046,3.4,.366,.560,6,49,1.3)
    U,T=grid(6,49); a=U*2*np.pi; b=T*2*np.pi; r=.0095+.0022*np.sin(16*a+b*2); X=np.cos(a)*(.150+np.cos(b)*r); Y=H[1]+.006+np.sin(a)*(.113+np.cos(b)*r); Z=zt-.006-.020*np.cos(a)+np.sin(b)*r; sheet(np.stack([X,Y,Z],-1)[::-1],np.stack([.566+U*.150,1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=np.ones_like(U)))                    # rope
    O=J['Head']+V(0,.004,.004)                               # hair: strips laid down the skull and hanging, cut to strands by alpha
    for i in range(24):
        t=(i/23-.5)*2*2.35+rng.uniform(-.1,.1); 
        if abs(t)<.50: continue
        l=rng.uniform(.13,.30); dr=V(np.sin(t),-np.cos(t),0); U,T=grid(7,3); wd=.024*(1-.35*T); q=T*1.9; R0=lerp(.0,1.,np.minimum(q,1)); up=np.cos(np.minimum(q,1)*np.pi/2*.93); side=V(np.cos(t),np.sin(t),0)
        P=np.zeros(U.shape+(3,)); rad=.0790+.0140*abs(np.cos(t)); P[...,0]=O[0]+dr[0]*np.sin(np.minimum(q,1)*np.pi/2)*(.0775+.004); P[...,1]=O[1]+.012+dr[1]*np.sin(np.minimum(q,1)*np.pi/2)*(.0965+.004); P[...,2]=O[2]+.108+up*.0845-np.maximum(q-1,0)*l*1.05; hang=np.maximum(q-1,0); P+=(U-.5)[...,None]*2*wd[...,None]*side+hang[...,None]*(dr*.022+V(0,.010,0))+(np.sin(9*T+i)*.004*T)[...,None]*side
        sheet(P,np.stack([.722+(i%7+U*.96)*.0385,1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Head=np.ones_like(U)))
def paint_cloth(X,Y,N_n):
    H,S=X.shape; fo=N_n(75,1.6,1.,2); fine=N_n(260,5,2.,3); big=N_n(16,4,3.,4); mot=N_n(60,14,4.,3); weave=.5+.25*np.sin(X*S*np.pi/2.4)+.25*np.sin(Y*H*np.pi/2.4)
    a=mix(np.array([.060,.046,.034],F),np.array([.215,.170,.118],F),(ss(.25,.8,fo)*.6+.4*big)[...,None])*(.62+.55*weave*.8+.25*fine)[...,None]; a=mix(a,np.array([.030,.022,.018],F),(ss(.30,1.,Y+.35*(mot-.5))*.80)[...,None]); a=mix(a,np.array([.085,.020,.016],F),(ss(.60,.72,big)*.55)[...,None]); ro=.94+0*fo
    edge=.62+.70*(N_n(42,0.,5.,3)-.5)+.42*(N_n(150,0.6,6.,2)-.5); al=(Y<edge).astype(F); al[((N_n(48,7,7.,3)>.655)&(Y>.18))|((np.abs(N_n(26,.5,8.,2)-.5)<.012)&(Y>.35))]=0; rope=(X>.563)&(X<.719); al[rope]=1; tw=.5+.5*np.sin((X*900+Y*H*.16)*1.0); a[rope]=(np.array([.17,.125,.075],F)*(.45+.75*tw[...,None]))[rope]
    hr=X>.7205; st=N_n(620,2.2,9.,2); st2=N_n(210,1.,4.,2); a[hr]=(mix(np.array([.022,.019,.020],F),np.array([.150,.140,.145],F),ss(.35,.75,st)[...,None])*(.8+.4*st2[...,None]))[hr]; ro[hr]=.55; thin=.33+.30*Y; al[hr]=((st>thin)&(((X-.722)%.0385)/.0385>.03)&(((X-.722)%.0385)/.0385<.93)).astype(F)[hr]
    return a,ro,al,(fo*2.0+fine*.6+weave*.12+np.where(rope,tw*2.2,0)+np.where(hr,st*2.5,0)).astype(F)
