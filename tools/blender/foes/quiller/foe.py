"""The Quiller: one of the Ossuary dead that tore out its own ribs to have something to throw. They grew back wrong: out through the back, over the right shoulder, a leaning sheaf taller than its head, and it reaches
up and plucks the next. In front the left breast is an empty cage, snapped off at the bone and laced shut with gut. It aims with one eye; the other is bound."""
from anatomy import *
import flesh
NAME='quiller'; FOOT=.20; MATERIALS=('Husk','Shroud'); CLAY=[(.13,.11,.12),(.17,.05,.05),(.66,.58,.44),(.5,.75,1.),(.33,.29,.24)]; O=J['Head']+V(0,.004,.004)
# ------------------------------------------------ the sheaf: (root x, root z, lean from upright in degrees, + to its right, length, 0 whole 1 snapped 2 just plucked)
SH=((.050,1.415,-30,.40,0),(.012,1.452,-9,.58,0),(-.040,1.430,8,.70,0),(.020,1.372,20,.45,1),(-.072,1.402,27,.78,0),(-.030,1.350,38,.60,0),(-.092,1.352,47,.72,0),(-.046,1.300,60,.40,2),(-.104,1.296,66,.62,0),(-.062,1.246,80,.52,0),(-.098,1.232,97,.40,0),(-.036,1.196,112,.27,1))
def quill(i):
    x,z,a,L,k=SH[i]; rng=np.random.default_rng(40+i); a=np.radians(a+rng.uniform(-4,4)); s,c=-np.sin(a),np.cos(a); n=16; P=[V(x,.070,z)]
    for j in range(n-1):                                    # out of the back, up, and round again at the end the way a rib goes
        t=j/(n-2); y=np.interp(t,[0,.16,.45,.75,1],[1.7,1.15,.42,-.16,-.62])+rng.normal(0,.03); d=V(s*.95,y,c*.95+.10*np.sin(3*t+i)); P.append(P[-1]+d/np.linalg.norm(d)*(L+.05)/(n-1))
    P=np.array(P); w=np.cross(np.gradient(P,axis=0),V(c,0,-s)); w/=np.linalg.norm(w,axis=1,keepdims=True); m=n if k==0 else 8 if k==1 else 0; r=np.interp(np.linspace(0,1,n),[0,.10,.30,.70,.90,1],[.0150,.0128,.0118,.0098,.0052,.0010])*(.84+.32*L); return P[:m],w[:m],r[:m],k
def ribshape(p,P,w,r,rng,snap=False,ember=True):           # flat like a rib: two edges and what is between, a groove under it
    side=np.cross(np.gradient(P,axis=0),w); side/=np.linalg.norm(side,axis=1,keepdims=True); [p.chain(P+side*(s*r*.72)[:,None],r*.66,k=.0050,mat=BONE) for s in(1,-1)]
    if snap:
        e,d=P[-1],P[-1]-P[-2]; d/=np.linalg.norm(d); [p.chain([e+side[-1]*q-d*.010,e+side[-1]*q+d*l],[r[-1]*.55,.0012],k=.002,mat=BONE) for q,l in((-.008,.026),(.001,.012),(.008,.034))]
        if ember: p.ell(e+d*.004,(r[-1]*.80,)*3,k=.001,mat=EMBER)
def quills():
    p=LP(); p.cur='UpperChest'; rng=np.random.default_rng(1)
    for i in range(len(SH)):
        P,w,r,k=quill(i)
        if len(P): ribshape(p,P,w,r,rng,k==1); p.ell(P[2]+w[2]*.004,(r[2]*1.25,)*3,k=.010,mat=BONE)
    return p
def body():
    rng=np.random.default_rng(31); p=LP(); torso(p,1.,.70,ribs=9,rng=rng); neck(p,1.,.85); arm(p,'Left',1.,.72,claws=.018,curl=.30,fingers=1.15,rng=rng); arm(p,'Right',.62,1.12,claws=.016,curl=.20,fingers=1.15,rng=rng); leg(p,'Left',.95,.80,nails=.010,rng=rng); leg(p,'Right',.95,.80,nails=.010,rng=rng)
    p.cur='UpperChest'; p.ell(V(-.080,.082,1.372),(.092,.056,.110),k=.050,mat=SKIN); p.ell(V(-.060,.090,1.262),(.066,.042,.070),k=.050,mat=SKIN); p.cur='RightUpperArm'; p.ell(J['RightUpperArm']+V(-.012,.010,-.014),(.036,.044,.056),k=.036,mat=SKIN); p.cur='UpperChest'                                        # the back swollen under them, the throwing shoulder thick
    for i,(x,z,a,L,k) in enumerate(SH):                     # each comes through a lip of torn hide
        P=quill(i)[0]; s=V(x-np.sin(np.radians(a))*.022,.126 if x<-.02 else .112,z+np.cos(np.radians(a))*.022); q=P[2] if len(P) else s; d=(P[3]-P[1]) if len(P) else V(-.25,1.,.2); d/=np.linalg.norm(d); u=np.cross(d,V(.2,.1,1.)); u/=np.linalg.norm(u); v=np.cross(d,u); R=.0215*(.8+.4*L)
        p.chain([q-d*.050,q-d*.012],[R*1.65,R*1.05],k=.026,mat=SKIN); th=np.linspace(0,2*np.pi,11); p.chain([q-d*.004+(u*np.cos(t)+v*np.sin(t))*R*(.92+.16*np.sin(2*t+i)) for t in th],.0062+.0022*np.sin(3*th+i),k=.008,mat=SKIN)
        for t in rng.uniform(0,6.28,4): e=u*np.cos(t)+v*np.sin(t); p.chain([q-d*.004+e*R*.95,q+d*.010+e*R*.80,q+d*rng.uniform(.020,.036)+e*R*.62],[.0045,.0028,.0009],k=.004,mat=SKIN)
        if k==2: p.ell(q+d*.006,(R*.72,)*3,k=.004,mat=SINEW,op=1); p.ell(q-d*.012,(R*.52,)*3,k=.002,mat=EMBER)
    C=V(.064,-.092,1.318); p.ell(C,(.050,.066,.092),k=.012,mat=SINEW,op=1); p.ell(C+V(.030,.020,-.004),(.040,.052,.074),k=.010,mat=SINEW,op=1); A_,B_=[],[]                                                # the cage it emptied
    for i in range(6):
        z=1.392-.0290*i; m=(.0,.006,-.004,.008,.002,-.003)[i]; a=[V(.146,-.014,z+.016),V(.128,-.058,z+.008),V(.104-m*2,-.086,z)]; b=[V(.006,-.103+.001*i,z+.004),V(.022,-.108,z+.001),V(.032+m,-.106,z-.005)]
        for q in(a,b): c=crv(q,5); p.chain(c,np.array([.0070,.0074,.0074,.0076,.0080]),k=.004,mat=BONE); d=c[-1]-c[-2]; d/=np.linalg.norm(d); p.chain([c[-1]+V(0,.002,.004),c[-1]+d*(.010+abs(m))+V(0,0,.005)],[.0040,.0009],k=.0015,mat=BONE); p.ell(c[-1]+d*.0035-V(0,.0015,0),(.0055,)*3,k=.001,mat=EMBER)
        A_.append(a[2]); B_.append(b[2])
    for i in range(5):                                      # laced with gut, badly
        for a,b,s in((A_[i],B_[i+1],1),(B_[i],A_[i+1],-1)):
            if (i,s) in((1,1),(3,-1)): p.chain(crv([a+V(0,-.007,0),lerp(a,b,.3)+V(0,-.012,-.010),lerp(a,b,.42)+V(0,-.010,-.052)],6),[.0024]*6,k=.002,mat=SINEW); continue
            p.chain([a+V(0,-.008,0),lerp(a,b,.5)+V(0,-.012,-.004),b+V(0,-.008,0)],[.0026,.0022,.0026],k=.002,mat=SINEW)
    b,c=J['LeftLowerArm'],J['LeftHand']; d,f,o,L=frame(b,c); p.cur='LeftLowerArm'                                                                                                                             # an archer's guard of split ribs down the left forearm
    for t,l0,l1 in((-.75,.10,.80),(-.25,.02,.90),(.25,.06,.86),(.75,.14,.74)): e=f*np.cos(t)+o*np.sin(t); q=crv([b+d*L*l0+e*.040,b+d*L*lerp(l0,l1,.5)+e*.0365,b+d*L*l1+e*.030],8); p.chain(q,np.array([.0040,.0072,.0086,.0088,.0086,.0080,.0068,.0030]),k=.0025,mat=BONE)
    for t in(.24,.29,.60,.655): r=lerp(.042,.033,t); p.chain([b+d*(L*t+.003*np.sin(2*a))+(f*np.cos(a)+o*np.sin(a))*(r+.0035*np.cos(a)) for a in np.linspace(0,2*np.pi,17)],[.0034]*17,k=.002,mat=SINEW)
    S=J['LeftUpperArm']; p.cur='LeftUpperArm'; n=V(.62,-.10,.78); n/=np.linalg.norm(n); u=V(.78,.0,-.62); v=np.cross(n,u); c0=S+n*.044+u*.012                                                                 # somebody's shoulder blade for a pauldron
    for i in range(14): t=i/13; hw=lerp(.066,.018,t**1.2)*(1+.05*np.sin(i*2.3)); q=c0+u*(-.052+.150*t)-n*(.030*(t-.35)**2*4); p.chain([q-v*hw-n*.014,q-v*hw*.4+n*.002,q+v*hw*.45+n*.002,q+v*hw*.9-n*.012],[.0060,.0052,.0052,.0068],k=.014,mat=BONE)
    p.chain(crv([c0-u*.050+v*.056-n*.004,c0+u*.010+v*.024+n*.014,c0+u*.092+n*.004],7),[.0080,.0088,.0090,.0084,.0074,.0062,.0046],k=.008,mat=BONE); p.ell(c0+u*.022-v*.022,(.0110,.0130,.0110),k=.004,mat=SINEW,op=1)
    p.cur='UpperChest'; [p.chain(crv([c0-u*.040+v*s*.036+n*.004,V(.072,-s*.080-.010,1.492),V(.010,-s*.094,1.440)],9),[.0040]*9,k=.003,mat=SINEW) for s in(1,)]
    N=J['Neck']                                             # the shroud rolled down round the neck, thick and heavy
    for j,(z,R,Q,r,ph) in enumerate(((.052,.070,.066,.0165,.3),(.022,.086,.078,.0200,1.9),(-.012,.104,.090,.0190,3.6))): a=np.linspace(0,2*np.pi,27); p.cur='Neck' if j<2 else 'UpperChest'; p.chain(np.stack([np.cos(a)*(R+.006*np.sin(3*a+ph)),N[1]+.014+np.sin(a)*(Q+.005*np.sin(4*a+ph)),N[2]+z+.022*np.sin(a+.4)+.007*np.sin(5*a+ph)],1),r*(1+.22*np.sin(4*a+ph)),k=.010,mat=DARK)
    return p
def bare():
    p=LP(); head(p,1.,nose=0,lips=0,eye=.86,ears=.55,brow=1.25,mouth=.35,seed=6); p.cur='Head'; T=lambda x,y,z:O+V(x,y,z)                                                                                     # hide dried onto a skull, and on the side it aims with it has split to the bone
    p.chain(crv([T(-.070,-.030,.066),T(-.052,-.0760,.077),T(-.026,-.0965,.0755),T(-.004,-.0940,.069)],8),np.array([.006,.009,.0105,.0110,.0112,.0108,.010,.008]),k=.007,mat=BONE); p.chain(crv([T(-.030,-.0880,.014),T(-.052,-.0755,.0225),T(-.0690,-.0430,.0310),T(-.0745,-.004,.036)],8),np.array([.0070,.0098,.0118,.0118,.0108,.0095,.0080,.0062]),k=.007,mat=BONE); p.ell(T(-.014,-.0950,.050),(.0060,.0080,.0150),k=.006,mat=BONE); p.ell(T(-.030,.030,.164),(.036,.042,.028),k=.010,mat=BONE); p.ell(T(-.060,-.024,.048),(.0150,.0340,.0240),k=.012,mat=SINEW)
    p.cur='Jaw'; p.chain(crv([T(-.0615,-.012,-.018),T(-.0530,-.034,-.052),T(-.0280,-.0720,-.070)],7),np.array([.0085,.0105,.0115,.0112,.0110,.0110,.0100]),k=.006,mat=BONE)
    return p
_H=[None]
def skull():
    if _H[0] is None:
        p=bare(); f=Field(p,(-.16,-.22,1.52),(.16,.18,1.92),cs=.02); p.cur='Head'; rng=np.random.default_rng(2)                                                                                              # the bandage: over the left eye, turned three times, not carefully
        for j,(off,tilt) in enumerate(((-.0165,-.50),(-.0095,-.50),(-.0025,-.52),(.0045,-.53),(.0115,-.54),(.0185,-.50),(.0060,-.30),(.0130,-.29),(.0200,-.28))):
            a=np.linspace(0,2*np.pi,49)[:-1]; z=O[2]+.0600+off+tilt*np.cos(a)*.074+.002*np.sin(3*a+j); o=np.stack([0*a,0*a+O[1]-.004,z],1); d=np.stack([np.cos(a),np.sin(a),0*a],1); q=o+d*.17
            for _ in range(60): q=q-d*np.clip(f.pts(q.astype(F)),0,.02)[:,None]*.85
            r=np.linalg.norm(q-o,axis=1)
            for _ in range(5): r=np.maximum(r,(np.roll(r,1)+np.roll(r,-1))/2)
            q=o+d*(r+.0018+.0016*(j%3==0)+(.0030 if j>5 else 0))[:,None]; p.chain(np.r_[q,q[:1]],np.full(49,.0046+.0007*(j%2)),k=.0030,mat=DARK)
        K=T_=O+V(-.030,.094,.076); [p.ell(K+V(x,.006,z),r,k=.006,mat=DARK) for x,z,r in((0,0,(.015,.012,.013)),(-.016,.006,(.014,.008,.009)),(.014,-.006,(.013,.008,.009)))]; _H[0]=p
    return _H[0]
PH=J['Prop_hand_r']; PA=V(0,-1.,0)
def held():                                                 # the one in its fist: scraped to a point, gut round the butt
    p=LP(); p.cur='Prop_hand_r'; t=np.linspace(-.18,.47,18); a=PA; s=np.cross(a,V(1,0,0)); s/=np.linalg.norm(s); s*=np.sign(s[2]) or 1; w=np.cross(a,s); P=PH+a*t[:,None]+s*(.085*((t-.17)/.35)**2*-1+.085*(.17/.35)**2)[:,None]; P+=PH-np.array([np.interp(0,t,P[:,c]) for c in range(3)]); r=np.interp(t,[-.18,-.16,-.10,.05,.28,.41,.47],[.0125,.0155,.0120,.0118,.0108,.0062,.0010]); ribshape(p,P,s+0*P,r,None); p.ell(P[0],(.0150,.0150,.0150),k=.008,mat=BONE)
    for u in np.arange(-.085,.075,.0085): q=np.array([np.interp(u,t,P[:,c]) for c in range(3)]); p.chain([q+(s*np.cos(b)*1.0+w*np.sin(b)*1.25)*.0125+a*.0085*b/6.28 for b in np.linspace(0,2*np.pi,9)],[.0030]*9,k=.0012,mat=SINEW)
    return p
PARTS=dict(body=(body,(-.84,-.36,-.02),(.84,.34,1.68),.0040,25000),head=(skull,(-.16,-.22,1.50),(.16,.18,1.92),.0020,8200),quills=(quills,(-.95,-.10,1.00),(.55,.62,2.35),.0027,6400),held=(held,(-1.10,-.80,.40),(-.30,.40,1.50),.0026,1100))
DENS=dict(body=1.,head=1.85,quills=1.05,held=1.3); WBLEND=dict(body=.013,head=.006); WSMOOTH=dict(body=10,head=4)
from scipy.spatial import cKDTree
_K=[None]
def along(p):                                               # 0 at a quill's root, 1 at its point; and how far off
    if _K[0] is None: Q=[quill(i)[0] for i in range(len(SH))]; T=[np.linspace(0,len(q)/16,len(q)*6) for q in Q if len(q)]; X=[np.stack([np.interp(t,np.linspace(0,len(q)/16,len(q)),q[:,c]) for c in range(3)],1) for t,q in zip(T,[q for q in Q if len(q)])]; _K[0]=(cKDTree(np.concatenate(X)),np.concatenate(T))
    d,i=_K[0][0].query(p); return _K[0][1][i],d
def height(pc,p,w):
    h,m=flesh.relief(pc,p,w,DS,k=2. if pc.name=='head' else 1.,veins=1.,crease=.8,rough=.9,linen=True)
    if pc.name=='quills': t,_=along(p); m['t']=t; h=h+w[:,2]*(.0009*(noise(np.stack([t*0,t*0,t*46],1),1.,3.,2)-.5)*ss(1.,.6,t)-.0008*(noise(p,55,8.,3)>.62))                                                       # ridges of growth, one for each time
    return h,m
def paint(pc,p,m,w,gn,av):
    n1=noise(p,9,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,19,2.4,4)[:,None]; z=p[:,2]; ax=np.abs(p[:,0]); e=np.zeros((len(p),3),F); CO=col(.50,.76,1.); hd=pc.name in('head','quills','held'); dirt=0*z if hd else np.maximum(ss(.50,.66,ax+.10*(n1[:,0]-.5))*.7,ss(.40,.05,z+.18*(n1[:,0]-.5))*.85)
    a,r=flesh.dead(p,m,w,av,pale=(.225,.196,.200),deep=(.066,.054,.066),bruise=(.100,.036,.062),mould=(.100,.104,.100),dirt=dirt,blot=.50,bone=((.46,.385,.275),(.76,.685,.53)),raw=((.028,.008,.012),(.115,.026,.030)),linen=((.075,.064,.058),(.270,.232,.190))); sk=w[:,:1]
    if pc.name=='quills':
        t=m['t'][:,None]; a=mix(a,col(.115,.030,.026)*(.5+n2),ss(.24,.07,t+.10*(n3-.5))*.86); a=mix(a,a*col(.62,.50,.42),ss(.46,.60,n1)*.45*(1-ss(.6,.9,t))); a=mix(a,col(.86,.80,.68),ss(.72,.95,t)*.55); r=r-.12*ss(.24,.07,t)[:,0]                 # still wet at the root, scraped white at the point
    if pc.name=='body':
        for i,(x,z_,q,L,k) in enumerate(SH):
            P=quill(i)[0]; c=P[2] if len(P) else V(x+.018,.126,z_+.01); d=np.linalg.norm(p-c.astype(F),axis=1)[:,None]; a=mix(a,col(.120,.028,.036)*(.5+n2),ss(.052,.018,d+.022*(n3-.5))*sk*.80)
            if k==2: e+=CO*(.30*np.exp(-(d/.020)**2)*(1-w[:,3:4]))
        d=np.linalg.norm((p-V(.066,-.100,1.318).astype(F))*np.array([1,.7,.62],F),axis=1)[:,None]; a=mix(a,col(.110,.024,.034)*(.5+n2),ss(.082,.045,d+.02*(n3-.5))*sk*.75); e+=CO*(.055*np.exp(-(d/.040)**2)*w[:,1:2])
    e+=CO*(w[:,3:4]*(.55+.45*n2))*(0 if pc.name=='head' else .8)
    if pc.name=='head':
        c=(O+V(-.0312,-.0740,.0425)).astype(F); v=p-c; q=np.linalg.norm(p-(c+V(-.0015,-.0108,-.001).astype(F)),axis=1); near=np.linalg.norm(v,axis=1)<.022; ir=ss(.0074,.0040,q); e+=(CO*(ir*.70+.10)[:,None]+col(1.,1.,1.)*ss(.0032,.0014,q)[:,None]*.5)*(w[:,3]*near)[:,None]; g=np.exp(-(np.linalg.norm(p-(c+V(0,-.012,0).astype(F)),axis=1)/.013)**2)*(1-w[:,3]); e+=CO*(.20*g)[:,None]
        s=np.linalg.norm(p-(O+V(.032,-.092,.046)).astype(F),axis=1)[:,None]; a=mix(a,col(.105,.026,.022)*(.5+n2),ss(.026,.008,s+.012*(n3-.5))*w[:,4:5]*.85)                                                  # what came through the bandage
    return a,r,e
def cloth():
    G=globals(); rng=np.random.default_rng(9); H=J['Hips']; N=J['Neck']; zt=H[2]+.090
    flesh.wrap(G,zt,H[2]-.40,.134,.114,.022,.034,.004,.235,1.4,cy=H[1]+.012,drop=.42,skew=.9); flesh.wrap(G,zt+.006,H[2]-.17,.141,.121,.030,.034,.240,.375,3.1,rows=7,cols=49,cy=H[1]+.012,skew=2.6)
    U,T=grid(6,49); a=U*2*np.pi; b=T*2*np.pi; rr=.0088+.0020*np.sin(16*a+b*2); P=np.stack([np.cos(a)*(.143+np.cos(b)*rr),H[1]+.012+np.sin(a)*(.123+np.cos(b)*rr),zt-.008-.020*np.cos(a)+np.sin(b)*rr],-1); sheet(P[::-1],np.stack([.382+U*.090,1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=np.ones_like(U)))                                 # belt of rope
    def hang(P0,l,u0,u1,seed,back,w0,w1,rows=11):          # a strip that hangs from a line of points
        k=P0.shape[0]; U,T=grid(rows,k); P=P0[None]+np.stack([.030*np.sin(5*T+seed)*T,back*T**.8+.022*np.sin(6*T+4*U+seed)*T,-l*T*(1+.25*np.sin(3*U+seed))],-1); s=np.clip(T*1.1,0,1)*.7; sheet(P,np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,**{w0:1-s,w1:s}))
    for i,t0,t1,l,u0,u1 in((1,.34,.60,.34,.480,.545),(4,.30,.56,.56,.550,.635),(6,.36,.60,.42,.640,.715),(8,.34,.60,.50,.720,.790)):                                                                      # the shroud they came through, still caught on them
        q=quill(i)[0]; x=np.linspace(0,1,len(q)); hang(np.stack([np.interp(np.linspace(t0,t1,7),x,q[:,c]) for c in range(3)],1)+V(0,.004,.008),l,u0,u1,i*1.7,-.03,'UpperChest','Spine')
    hang(np.stack([np.linspace(-.044,-.016,3),np.full(3,O[1]+.106),np.full(3,O[2]+.074)],1),.26,.796,.822,.8,.05,'Head','Neck',8)                                                                                               # the end of the bandage
    U,T=grid(10,53); a=U*np.pi*.68+np.pi*.80; fo=folds(a*1.3,2.2)*T**.6; ca,sa=np.cos(a),np.sin(a); dr=.150+.120*np.maximum(-sa,0); P=np.stack([ca*(.092+.132*T**.75+.014*fo),N[1]+.012+sa*(.084+.066*T**.7+.014*fo),N[2]-.004-.012*T-dr*T**1.4-.018*fo*T],-1); L=ss(.05,.9,ca)*T; R_=ss(.05,.9,-ca)*T; sheet(P,np.stack([.480+U*.310,1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Neck=(1-T)*.5,UpperChest=.4+T*(1-.45*(L+R_)),LeftUpperArm=.42*L,RightUpperArm=.42*R_))      # what is left of it on the shoulders, open behind where they stand
    for a_,b_,t0,t1,r0,r1,u0,u1 in(('LeftLowerLeg','LeftFoot',.30,.88,.045,.032,.830,.905),('RightLowerLeg','RightFoot',.52,.90,.040,.032,.830,.905),('RightLowerArm','RightHand',.50,.98,.037,.030,.912,.985)):
        A0,B0=J[a_],J[b_]; d,f_,o_,L=frame(A0,B0); U,T=grid(9,17); a=U*2*np.pi; r=lerp(r0,r1,T)+.0035*np.sin(T*26+a)+.0016*np.sin(5*a+9*T); c=A0+d*(L*lerp(t0,t1,T))[...,None]; P=c+f_*(np.cos(a)*r)[...,None]+o_*(np.sin(a)*r)[...,None]; sheet(P,np.stack([u0+U*(u1-u0),1-FOOT+.006+T*.55*(FOOT-.012)],-1),W_(U.shape,**{a_:np.ones_like(U)}))
def paint_cloth(X,Y,N_n): a,r,al,h=flesh.linen_strip(X,Y,N_n,(.066,.056,.052),(.245,.210,.172),stain=(.090,.022,.020),hem=.76,tear=.75,holes=.66,soil=.72,stained=.45); flesh.rope_region(X,Y,.380,.474,a,r,al,h); return a,r,al,h
