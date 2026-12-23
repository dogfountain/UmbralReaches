"""A human body in muscle and bone on any UmbralHumanoid skeleton: the base for foes with flesh. Every group follows its bone (p.cur), so one merged piece skins itself
(give it WBLEND and WSMOOTH in foe.py). x left, -y forward, z up. Slots: SKIN flesh, SINEW raw or dark, BONE teeth and nails, EMBER light, DARK.
starve 0..1 pulls the flesh onto the bone; bulk scales muscle; both can differ per call, left and right, so nobody is symmetric."""
from humanoid import *
SKIN,SINEW=BARK,ROOT; DARK=HOOF; V=lambda *q:A(q,float)
def lerp(a,b,t): return a+(b-a)*t
def mus(p,pts,r,k=.014,mat=SKIN,n=9,a=.30,b=.30,peak=.45):                  # a muscle: a spindle along a curve, tendon ends of a and b
    t=np.linspace(0,1,n); w=np.where(t<peak,t/peak,(1-t)/(1-peak)); w=np.sin(np.clip(w,0,1)*np.pi/2)**.8; e=np.interp(t,[0,1],[a,b]); p.chain(crv([V(*q) for q in pts],n),r*(e+(1-e)*w),k=k,mat=mat)
def bez3(a,b,c,n=7): return crv([a,b,c],n)
def frame(a,b,ref=(0,-1,0)):                                                  # along the limb, its front, its outside
    d=b-a; L=np.linalg.norm(d); d/=L; f=V(*ref)-d*np.dot(ref,d); f/=np.linalg.norm(f); return d,f,np.cross(d,f),L
def torso(p,starve=.6,bulk=1.,belly=0.,ribs=9,rng=None):
    rng=rng or np.random.default_rng(1); S0,S1,S2,HI,NK=J['Spine'],J['Chest'],J['UpperChest'],J['Hips'],J['Neck']; w=abs(J['LeftUpperArm'][0]); zt=NK[2]; zb=S2[2]-.02; y0=S2[1]-.012; f=1-starve
    C=V(0,y0,lerp(zb,zt,.42)); R=V(w*.80,w*.60+.012*f,(zt-zb)*.60)
    p.cur='UpperChest'; p.ell(C,tuple(R),k=.02,mat=SKIN); p.ell(C+V(0,.004,R[2]*.52),(R[0]*.80,R[1]*.74,R[2]*.50),k=.05,mat=SKIN)
    p.cur='Spine'; ab=V(0,S0[1]-.028+.012*starve,lerp(HI[2],zb,.52)); p.ell(ab,(w*.60+.014*f*bulk,w*.42+.02*f+.07*belly,(zb-HI[2])*.80),k=.055,mat=SKIN)
    if belly>0: p.ell(ab+V(0,-.045*belly,-.035),(w*.66+.05*belly,w*.50+.06*belly,.11+.03*belly),k=.05,mat=SKIN)
    p.cur='Hips'; p.ell(HI+V(0,.004,.012),(w*.76,w*.54,.088),k=.045,mat=SKIN)
    # the cage reads through: ribs laid over it, the arch, the notch
    p.cur='UpperChest'; rr=.0052+.0035*starve
    for x in (1,-1):
        for i in range(ribs):
            u=i/(ribs-1); z=lerp(zt-.055,zb+.012,u); th=np.linspace(2.75,.38 if i<ribs-3 else .62+.28*(i-ribs+3),13); zz=z-(.062+.02*u)*(1-np.cos(th-.38))*.0-.075*np.sin(np.clip((2.75-th)/2.4,0,1)*np.pi*.5)
            q=np.maximum(1-((zz-C[2])/(R[2]*1.02))**2,.06)**.5; P=np.stack([x*np.sin(th)*R[0]*q,C[1]-np.cos(th)*R[1]*q,zz],1); P+=rng.normal(0,.0010,P.shape); p.chain(P,np.interp(np.linspace(0,1,13),[0,.15,.85,1],[.6,1,1,.7])*rr,k=.010+.012*f,mat=SKIN)
        arch=[V(x*.012,C[1]-R[1]*.97,zb+.075),V(x*w*.30,C[1]-R[1]*.90,zb+.022),V(x*w*.62,C[1]-R[1]*.45,zb-.030)]; p.chain(crv(arch,8),np.full(8,.0085+.003*starve),k=.020,mat=SKIN)
    if starve>.25: p.cur='Spine'; p.ell(V(0,C[1]-R[1]*1.06,zb-.045),(w*.40,.050*starve+.012,.075),k=.045,mat=SKIN,op=1)        # the hollow under it
    p.cur='UpperChest'; p.chain(crv([V(0,C[1]-R[1]*.90,zt-.052),V(0,C[1]-R[1]*1.03,lerp(zt,zb,.45)),V(0,C[1]-R[1]*.98,zb+.080)],7),[.012,.013,.011,.011,.011,.010,.007],k=.018,mat=SKIN)
    for x,sd in ((1,'Left'),(-1,'Right')):
        SH=J[sd+'UpperArm']; ac=SH+V(x*.004,.004,.030); st=V(x*.018,C[1]-R[1]*.80,zt-.044); p.cur=sd+'Shoulder'
        p.chain(crv([st,V(x*w*.42,C[1]-R[1]*.66,zt-.028),V(x*w*.74,y0+.008,zt-.030),ac],9),[.0115,.0095,.008,.0075,.0075,.008,.0085,.0095,.011],k=.010+.008*f,mat=SKIN)                      # clavicle
        p.cur='UpperChest'; p.ell(V(x*w*.58,y0+.022,zt-.052),(w*.34,.040,.032),k=.040,mat=SKIN); p.ell(V(x*w*.72,C[1]+R[1]*.55,lerp(zt,zb,.30)),(.034,.030,.060),k=.040,mat=SKIN); t=.018+.018*bulk*f                                                                                                                                              # pectoral: three heads to one tendon
        for a_,b_ in ((.12,.022),(.35,.004),(.62,-.022)): mus(p,[(x*.022,C[1]-R[1]*.93,lerp(zt-.05,zb+.07,a_)),(x*w*.48,C[1]-R[1]*.92,lerp(zt-.055,zb+.09,a_)),(SH[0]-x*.004,SH[1]-.018,SH[2]-.030+b_*.3)],t,k=.026,peak=.5)
        p.cur='UpperChest'; sc=V(x*w*.56,C[1]+R[1]*.86,lerp(zt,zb,.36)); p.ell(sc,(.046,.010+.008*bulk,.070),k=.020,mat=SKIN,yaw=x*.40,pitch=-.10); p.chain([sc+V(-x*.045,.006,.040),sc+V(x*.012,.012,.058),ac+V(0,.012,-.004)],[.007,.0085,.009],k=.012,mat=SKIN); p.chain([sc+V(-x*.040,.004,.050),sc+V(-x*.034,.008,-.020),sc+V(-x*.004,.004,-.072)],[.006,.006,.005],k=.012,mat=SKIN)       # scapula, spine, inner edge
        mus(p,[(x*.030,C[1]+R[1]*.85,zb-.02),(x*w*.72,C[1]+R[1]*.42,lerp(zb,zt,.25)),(SH[0]-x*.018,SH[1]+.020,SH[2]-.055)],.020+.016*bulk*f,k=.034,peak=.6)                                    # latissimus
        p.cur='Neck'; mus(p,[(x*.020,NK[1]+.030,zt+.055),(x*w*.38,NK[1]+.040,zt+.004),(ac[0]-x*.006,ac[1]+.012,ac[2]+.002)],.016+.018*bulk*f,k=.022,a=.7,b=.4)                                 # trapezius
        p.cur='Hips'; ic=[V(x*.040,HI[1]+w*.46,HI[2]+.072),V(x*w*.66,HI[1]+.010,HI[2]+.098),V(x*w*.66,HI[1]-w*.40,HI[2]+.050)]; p.chain(crv(ic,9),np.interp(np.linspace(0,1,9),[0,.5,1],[.010,.0115,.013])*(.85+.3*starve),k=.020,mat=SKIN)       # iliac crest
        p.cur='Spine'; mus(p,[(x*.020,ab[1]+w*.42,HI[2]+.05),(x*.028,ab[1]+w*.46,zb+.01),(x*.026,C[1]+R[1]*.93,lerp(zb,zt,.4))],.015+.010*bulk*f,k=.018,a=.6,b=.6)                              # erectors
        mus(p,[(x*w*.62,ab[1],HI[2]+.085),(x*w*.66,ab[1]-.012,lerp(HI[2],zb,.55)),(x*w*.66,C[1]-.02,zb+.03)],.016+.012*bulk*f,k=.030,a=.7,b=.5)                                                 # oblique
        for i in range(4): u=i/3; p.cur='Spine' if i<3 else 'UpperChest'; z_=lerp(HI[2]+.045,zb+.045,u); p.ell(V(x*.026,ab[1]-w*.42-.01*f-.06*belly*np.sin(u*3.1)+.018*starve*np.sin(u*3.1),z_),(.024,.011,.026),k=.020,mat=SKIN)                      # rectus
    for i in range(15):                                                                                                                                                                       # the row of the spine
        u=i/14; z=lerp(HI[2]+.03,zt+.02,u); y=np.interp(z,[HI[2],S0[2]+.05,S2[2]+.05,zt-.06,zt+.04],[HI[1]+w*.46,ab[1]+w*.42+.004,C[1]+R[1]*.90,C[1]+R[1]*.92,NK[1]+.040]); p.cur='Hips' if u<.1 else 'Spine' if u<.32 else 'UpperChest' if u<.92 else 'Neck'; p.ell(V(0,y+.004+.004*starve,z),(.0085,.010+.005*starve,.0115),k=.012+.010*f,mat=SKIN)
def neck(p,starve=.6,bulk=1.):
    N,H=J['Neck'],J['Head']; zt=N[2]; p.cur='Neck'; p.chain(crv([N+V(0,.018,-.045),lerp(N,H,.5)+V(0,.014,0),H+V(0,.026,.030)],7),np.array([.056,.052,.048,.0465,.046,.047,.050])*(1-.13*starve+.06*bulk),k=.024,mat=SKIN)
    for x in (1,-1):
        mus(p,[(x*.014,N[1]-.052,zt-.060),(x*.036,lerp(N,H,.5)[1]-.022,lerp(zt,H[2],.45)),(x*.056,H[1]+.030,H[2]+.030)],.0095+.004*bulk,k=.012,a=.7,b=.8)                                       # the strap to the ear
        mus(p,[(x*.022,H[1]+.052,H[2]+.030),(x*.034,N[1]+.040,zt+.02),(x*.050,N[1]+.045,zt-.03)],.014,k=.016,a=.7)
    p.chain([N+V(0,-.040,-.050),lerp(N,H,.45)+V(0,-.036,0),H+V(0,-.030,-.012)],[.017,.0175,.018],k=.014,mat=SKIN); p.ell(lerp(N,H,.42)+V(0,-.056,0),(.010,.010,.013),k=.010,mat=SKIN)      # windpipe
def arm(p,side,starve=.6,bulk=1.,claws=.02,curl=.25,fingers=1.,rng=None):
    rng=rng or np.random.default_rng(3); x=1 if side=='Left' else -1; f=1-starve; G=lambda n:J[side+n].copy(); a,b,c=G('UpperArm'),G('LowerArm'),G('Hand'); d,fr,ou,L=frame(a,b); ou*=-1 if np.dot(ou,V(x,0,.5))<0 else 1; m=bulk*(.78+.30*f)
    p.cur=side+'UpperArm'; p.chain(crv([a+V(-x*.012,0,0),a+d*L*.5,b],6),np.array([.036,.031,.027,.026,.027,.0285])*(.70+.30*f),k=.020,mat=SKIN)
    p.cur=side+'UpperArm'
    for q,r_ in ((fr*.020+ou*.010,.022),(ou*.028+V(0,.004,.006),.026),(-fr*.022+ou*.010,.022)): p.ell(a+q*(.8+.3*m)+d*.026,(r_*m+.006,r_*m+.006,.046),k=.022,mat=SKIN)                                                                  # deltoid
    mus(p,[a+fr*.018+d*.03,a+d*L*.55+fr*.026*(.7+.4*m),b+fr*.010-ou*.004],.0215*m+.002,k=.014,a=.35,b=.25); mus(p,[a-fr*.012+d*.04+ou*.008,a+d*L*.52-fr*.022*(.7+.4*m)+ou*.010,b-fr*.018],.021*m+.002,k=.014,a=.4,b=.35); mus(p,[a-fr*.012+d*.05-ou*.012,a+d*L*.56-fr*.020*(.7+.4*m)-ou*.012,b-fr*.016],.018*m+.002,k=.014,a=.4,b=.3)
    p.cur=side+'LowerArm'; d2,f2,o2,L2=frame(b,c); o2*=-1 if np.dot(o2,ou)<0 else 1
    p.ell(b-f2*.0195+d2*.002,(.0125,.0110,.0170),k=.016,mat=SKIN); [p.ell(b+o2*s*.0185-d*.008,(.0110,.0120,.0140),k=.018,mat=SKIN) for s in (1,-1)]                                                                                            # the elbow's three points
    p.chain(crv([b,b+d2*L2*.35,b+d2*L2*.72,c],8),np.array([.027,.026,.024,.0215,.0185,.0170,.0165,.0175])*(.78+.22*f),k=.016,mat=SKIN)
    for s,q,r_,e in ((1,.010,.0205,.72),(.35,.020,.017,.80),(-.45,.017,.018,.82),(-1,.004,.0165,.74)): mus(p,[b+o2*s*.014+f2*q*.4-d2*.022*(s>.5),b+d2*L2*.27+o2*s*.019+f2*q,b+d2*L2*e+o2*s*.010+f2*q*.5],r_*m+.001,k=.011,a=.45,b=.20,peak=.38)
    p.chain([b+d2*.02-f2*.020,b+d2*L2*.5-f2*.0165,c-d2*.012-f2*.013],[.0068,.0062,.0070],k=.009,mat=SKIN); p.ell(c-d2*.016+o2*.0165-f2*.006,(.0085,.0085,.0095),k=.008,mat=SKIN); p.ell(c-d2*.014-o2*.0150-f2*.004,(.0080,.0080,.0090),k=.008,mat=SKIN)   # ulna ridge, wrist heads
    hand(p,side,starve,claws,curl,fingers,rng)
def hand(p,side,starve=.6,claws=.02,curl=.25,length=1.,rng=None):
    rng=rng or np.random.default_rng(3); x=1 if side=='Left' else -1; G=lambda n:J[side+n].copy(); c=G('Hand'); mid=G('MiddleProximal'); d=mid-c; W=np.linalg.norm(d); d/=W; pal=np.cross(d,G('IndexProximal')-G('LittleProximal')); pal/=np.linalg.norm(pal); pal*=-1 if np.dot(pal,V(-x,0,-1))<0 else 1; f=1-starve
    p.cur=side+'Hand'; F4=('Index','Middle','Ring','Little'); p.ell(c+d*W*.20,(.0230,.0225,.0190),k=.014,mat=SKIN)
    for i,n in enumerate(F4):
        q=[G(n+'Proximal'),G(n+'Intermediate'),G(n+'Distal')]; r0=(.0088,.0090,.0084,.0074)[i]*(.88+.16*f); p.cur=side+'Hand'; h0=c+d*W*.14+(q[0]-c-d*W)*.42
        p.chain(crv([h0,lerp(h0,q[0],.5)-pal*.003,q[0]],5),np.array([1.35,1.20,1.10,1.12,1.22])*r0,k=.014,mat=SKIN); p.chain([h0-pal*.009,lerp(h0,q[0],.55)-pal*.0115,q[0]-pal*.0085],[.0026,.0030,.0034],k=.004,mat=SKIN)                       # metacarpal, tendon
        p.cur=side+n+'Proximal'; p.ell(q[0]-pal*.003,(r0*1.22,)*3,k=.006,mat=SKIN); p.chain([q[0],lerp(q[0],q[1],.5)+pal*.0012,q[1]],[r0*1.02,r0*.90,r0*.98],k=.005,mat=SKIN); p.cur=side+n+'Intermediate'; p.ell(q[1]-pal*.0018,(r0*1.10,)*3,k=.004,mat=SKIN)
        p.chain([q[1],lerp(q[1],q[2],.5),q[2]],[r0*.94,r0*.82,r0*.88],k=.004,mat=SKIN); p.cur=side+n+'Distal'; u=(q[2]-q[1])/np.linalg.norm(q[2]-q[1]); u=u+pal*curl*.8; u/=np.linalg.norm(u); e=q[2]+u*.021*length; p.ell(q[2]-pal*.0012,(r0*.98,)*3,k=.004,mat=SKIN); p.chain([q[2],e],[r0*.86,r0*.66],k=.004,mat=SKIN)
        L=claws*rng.uniform(.8,1.2); t=e-u*.008-pal*r0*.42; p.chain(crv([t,e+u*L*.5-pal*r0*.30,e+u*L+pal*L*.35],5),np.array([.0052,.0050,.0040,.0026,.0009]),k=.0022,mat=BONE)
    t0,t1,t2=G('ThumbMetacarpal'),G('ThumbProximal'),G('ThumbDistal'); p.cur=side+'ThumbMetacarpal'; mus(p,[c+d*.012+pal*.006,lerp(c,t1,.6)+pal*.010,t1],.0165*(.8+.25*f),k=.012,a=.7,b=.6); p.chain([t0,t1],[.0120,.0108],k=.008,mat=SKIN); p.cur=side+'ThumbProximal'; p.ell(t1,(.0112,)*3,k=.005,mat=SKIN); p.chain([t1,t2],[.0095,.0092],k=.004,mat=SKIN)
    p.cur=side+'ThumbDistal'; u=(t2-t1)/np.linalg.norm(t2-t1); e=t2+u*.022*length; p.chain([t2,e],[.0095,.0070],k=.004,mat=SKIN); L=claws*.9; p.chain(crv([e-u*.008-pal*.004,e+u*L*.5-pal*.003,e+u*L+pal*L*.3],5),np.array([.0062,.0060,.0048,.0030,.0010]),k=.0022,mat=BONE)
def leg(p,side,starve=.6,bulk=1.,toes=5,nails=.006,rng=None):
    rng=rng or np.random.default_rng(5); x=1 if side=='Left' else -1; f=1-starve; m=bulk*(.76+.32*f); G=lambda n:J[side+n].copy(); a,b,c,t=G('UpperLeg'),G('LowerLeg'),G('Foot'),G('Toes'); d,fr,ou,L=frame(a,b); ou*=-1 if ou[0]*x<0 else 1
    p.cur='Hips'; p.ell(a+V(-x*.018,.052,.004),(.052*(.8+.25*m),.044*(.55+.5*m),.062),k=.034,mat=SKIN); p.cur=side+'UpperLeg'; p.ell(a+V(x*.036,.004,-.004),(.0165,.019,.030),k=.022,mat=SKIN)                                                   # glute, trochanter
    p.chain(crv([a+V(0,.004,.02),a+d*L*.35+V(-x*.004,0,0),a+d*L*.75,b],8),np.array([.060,.057,.052,.046,.041,.037,.0345,.0345])*(.60+.40*f),k=.028,mat=SKIN)
    for q in ([a+fr*.028+V(x*.012,0,.02),a+d*L*.45+fr*.036*(.75+.3*m),b+fr*.020-d*.030],[a+ou*.030-d*.01,a+d*L*.52+ou*.032*(.75+.3*m)+fr*.012,b+ou*.018+fr*.012-d*.035],[a+d*L*.25-ou*.012+fr*.014,a+d*L*.70-ou*.024*(.75+.3*m)+fr*.016,b-ou*.020+fr*.012-d*.012]): mus(p,q,.0295*m+.002,k=.018,a=.4,b=.30,peak=.55)
    mus(p,[a-fr*.020+V(-x*.010,.03,-.05),a+d*L*.50-fr*.032*(.75+.3*m)+ou*.010,b-fr*.012+ou*.018+d*.020],.026*m+.002,k=.018,a=.5,b=.22); mus(p,[a-fr*.020+V(-x*.022,.02,-.05),a+d*L*.52-fr*.028*(.75+.3*m)-ou*.012,b-fr*.012-ou*.018+d*.020],.024*m+.002,k=.018,a=.5,b=.22)
    mus(p,[V(x*.030,a[1]-.004,a[2]-.020),a+d*L*.30-ou*.034,a+d*L*.62-ou*.018],.030*m+.004,k=.030,a=.7,b=.4)                                                                                                                                         # adductors
    p.cur=side+'LowerLeg'; d2,f2,o2,L2=frame(b,c); o2*=-1 if o2[0]*x<0 else 1; p.ell(b+fr*.0270+d*.002,(.0190,.0125,.0230),k=.014+.008*f,mat=SKIN); [p.ell(b+ou*s*.022+d*.004,(.0170,.0210,.0200),k=.016,mat=SKIN) for s in (1,-1)]; p.ell(b+f2*.026+d2*.046,(.010,.008,.014),k=.012,mat=SKIN)   # kneecap, condyles, tubercle
    p.chain(crv([b,b+d2*L2*.4,b+d2*L2*.8,c-d2*.02],8),np.array([.034,.032,.029,.0255,.0225,.0205,.0200,.0215])*(.72+.28*f),k=.018,mat=SKIN); p.chain(crv([b+f2*.022+d2*.04,b+d2*L2*.5+f2*.0195-o2*.004,c-d2*.05-o2*.012+f2*.010],8),np.full(8,.0088),k=.010+.006*f,mat=SKIN)                             # shin
    mus(p,[b-f2*.016-o2*.014,b+d2*L2*.27-f2*.028*(.7+.35*m)-o2*.016,b+d2*L2*.62-f2*.016],.0245*m+.002,k=.014,a=.4,b=.25,peak=.42); mus(p,[b-f2*.016+o2*.014,b+d2*L2*.24-f2*.024*(.7+.35*m)+o2*.018,b+d2*L2*.58-f2*.016],.0225*m+.002,k=.014,a=.4,b=.25,peak=.42); mus(p,[b+o2*.024+d2*.03,b+d2*L2*.35+o2*.022+f2*.006,b+d2*L2*.75+o2*.014],.0140*m+.002,k=.012,a=.4,b=.3)
    p.chain([b+d2*L2*.58-f2*.018,c-d2*.045-f2*.021,c+V(0,.028,-.030)],[.0100,.0080,.0120],k=.014,mat=SKIN); p.cur=side+'Foot'; p.ell(c+V(x*.026,.010,.002),(.0115,.0125,.0140),k=.009,mat=SKIN); p.ell(c+V(-x*.024,.000,.010),(.0115,.0130,.0145),k=.009,mat=SKIN)                                       # Achilles, ankle bones
    fl=t[2]+.004; p.ell(V(c[0],c[1]+.026,.031),(.0250,.0300,.0300),k=.026,mat=SKIN); p.ell(V(c[0],c[1]+.004,c[2]-.018),(.0255,.0350,.0300),k=.026,mat=SKIN); p.ell(V(c[0],c[1]-.030,c[2]-.026),(.0275,.0440,.0250),k=.026,mat=SKIN); p.ell(V(c[0]+x*.004,lerp(c[1],t[1],.60),.034),(.0330,.0480,.0200),k=.022,mat=SKIN); p.ell(V(c[0]-x*.030,lerp(c[1],t[1],.45),.004),(.022,.036,.016),k=.018,mat=SKIN,op=1)     # heel, instep, arch
    for i in range(5):
        u=(i-1.6)*.0165*x*-1 if False else (1.7-i)*-.0158*x; big=1.45 if i==0 else 1.-.07*i; m0=V(t[0]-x*.026+x*i*.0165,t[1]+.012+.0065*max(i-1,0),.0165); p.cur=side+'Foot'; p.chain([V(c[0]+(m0[0]-c[0])*.55,c[1]-.040,c[2]-.030),lerp(V(c[0],c[1]-.04,c[2]-.03),m0,.55)+V(0,0,.006),m0],[.0095,.0098,.0100*big**.5],k=.012,mat=SKIN)
        p.chain([V(c[0]+(m0[0]-c[0])*.5,c[1]-.035,c[2]-.016),m0+V(0,.004,.009*big)],[.0026,.0030],k=.004,mat=SKIN)
        if i>=toes: continue
        p.cur=side+'Toes'; l=(.050 if i==0 else .046-.0055*i); e=m0+V(x*(i-1.5)*.0025,-l,-.0065); k_=lerp(m0,e,.5)+V(0,0,.0055); p.chain([m0,k_,e],np.array([.0096,.0084,.0074])*big**.75,k=.006,mat=SKIN); p.ell(k_,(.0090*big**.7,)*3,k=.004,mat=SKIN); p.chain([e+V(0,.004,.0050*big),e+V(0,-nails*.6-.004,.0036*big),e+V(0,-nails*1.4-.007,-.001)],np.array([.0050,.0046,.0014])*big**.7,k=.002,mat=BONE)
def head(p,starve=.6,nose=1.,ears=1.,eye=1.,sc=1.,teeth=True,lips=1.,brow=1.,mouth=0.,jowl=0.,seed=0):
    """a head with a skull in it. eye 0 empty sockets, nose 0 rotted away, lips 0 teeth bare, mouth 0..1 hangs open (its own Jaw bone follows)"""
    O=J['Head']+V(0,.004,.004); rng=np.random.default_rng(seed); T=lambda x,y,z:V(x,y,z)*sc+O; f=1-starve; p.cur='Head'; e=lambda c,r,k=.014,op=0,mat=SKIN,**q:p.ell(T(*c),tuple(sc*v for v in r),k=k*sc,op=op,mat=mat,**q); c=lambda pts,r,k=.010,mat=SKIN,n=0:p.chain(crv([T(*q) for q in pts],n) if n else [T(*q) for q in pts],sc*(np.interp(np.linspace(0,1,n),np.linspace(0,1,len(r)),A(r,float)) if n else A(r,float)),k=k*sc,mat=mat)
    e((0,-.034,-.010),(.0430,.0330,.0330),.010,0,SINEW)                                      # the dark of the mouth: nothing shows through
    e((0,.014,.108),(.0735,.0930,.0800)); e((0,-.046,.098),(.0600,.0460,.0560),.03); e((0,-.044,.026),(.0520,.0440,.0560),.026); e((0,-.070,-.002),(.0360,.0330,.0260),.018)
    for x in (1,-1):
        j=rng.uniform(-.0015,.0015); c([(x*.060,-.052,.060+j),(x*.044,-.0800,.073+j),(x*.022,-.0920,.070),(0,-.0890,.064)],np.array([.0085,.0110,.0110,.0095])*(.75+.4*brow),.010)
        c([(x*.024,-.0850,.012),(x*.048,-.0740,.021),(x*.0660,-.0420,.030),(x*.0730,.000,.034)],np.array([.0100,.0135,.0105,.0070])*(.9+.18*starve),.012); e((x*.073,-.008,.074),(.014,.034,.034),.022,1)                                                         # cheekbone, temple
        if starve>.2: e((x*.0735,-.046,-.004),(.0185*starve+.004,.0270,.0250),.022,1)                                                                                                                                                                            # hollow cheek
        e((x*.0315,-.0905,.0425),(.0185,.0195,.0130),.009,1,SINEW); EC=(x*.0312,-.0740,.0425)
        if eye>0: e(EC,(.0122*eye,)*3,.0012,0,EMBER); c([(x*.0165,-.0850,.0400),(x*.0310,-.0892,.0500),(x*.0465,-.0800,.0440)],[.0028,.0042,.0030],.004,n=7); c([(x*.0170,-.0852,.0385),(x*.0320,-.0868,.0335),(x*.0460,-.0795,.0400)],[.0026,.0036,.0028],.004,n=7)        # lids; under them
        c([(x*.018,-.0880,.030),(x*.034,-.0860,.0225),(x*.049,-.0730,.030)],[.0022,.0034,.0022],.007,n=7); c([(x*.0145,-.0930,.014),(x*.0290,-.0870,-.006),(x*.0320,-.0740,-.030)],[.0030,.0045,.0030],.009,n=7)                                                  # pouch, fold beside the mouth
        if ears>0: e((x*.0775,.008,.034),(.0062,.0165*ears,.0265*ears),.005,0,SKIN,yaw=-x*.35); e((x*.0835,.003,.036),(.0050,.0085,.0150),.005,1); c([(x*.0800,-.004,.050),(x*.0855,.012,.060),(x*.0865,.024,.044),(x*.0800,.014,.012)],[.0032,.0034,.0032,.0030],.003,n=9)
    if nose>0: c([(0,-.0900,.056),(0,-.1040,.036),(0,-.1150,.0165)],np.array([.0085,.0090,.0100])*(.6+.4*nose),.010); e((0,-.1130,.0115),(.0100,.0100,.0085),.008); [e((x*.0115,-.1030,.0095),(.0080,.0100,.0070),.007) for x in (1,-1)]; [e((x*.0066,-.1080,.0025),(.0042,.0062,.0048),.003,1,SINEW) for x in (1,-1)]
    else: e((0,-.0990,.0180),(.0110,.0220,.0170),.006,1,SINEW); e((0,-.0900,.0200),(.0018,.0130,.0170),.002)
    if teeth:
        for i in range(12):
            th=(i-5.5)/5.5*1.22; u=V(.0265*np.sin(th),-.0700-.0265*np.cos(th),-.0205); L=(.0125,.0100,.0085)[min(abs(int(i-5.5+.5)),2)] if i%4 else .0105; p.cone(T(*u),T(*(u*V(.98,1,1)+V(rng.normal(0,.0006),0,-L))),.0040*sc,.0033*sc,k=.0010,mat=BONE)
    if lips>0: c([(.0300,-.0780,-.0180),(.0160,-.0960,-.0165),(0,-.1005,-.0150),(-.0160,-.0960,-.0165),(-.0300,-.0780,-.0180)],np.array([.0030,.0046,.0044,.0046,.0030])*lips,.006,n=11)
    p.cur='Jaw'; op=-.030*mouth; bk=.010*mouth; ch=T(0,-.0880+bk,-.0660+op)
    for x in (1,-1): c([(x*.0640,-.006,.0200),(x*.0600,-.014,-.0200+op*.3),(x*.0500,-.034+bk*.5,-.0450+op*.7),(x*.0260,-.0720+bk,-.0600+op),(0,-.0890+bk,-.0620+op)],np.array([.0090,.0110,.0115,.0118,.0130])*(1-.10*starve+.25*jowl),.012,n=11); mus(p,[T(x*.0630,-.040,.0240),T(x*.0610,-.034,-.0080+op*.3),T(x*.0540,-.028+bk*.5,-.0380+op*.6)],.0115*(.7+.4*f)*sc,k=.012,a=.6,b=.5)
    p.ell(ch,(.0150*sc,.0110*sc,.0105*sc),k=.012,mat=SKIN); p.ell(T(0,-.050+bk*.6,-.0490+op*.8),(.0320*sc,.0360*sc,.0100*sc),k=.016,mat=SKIN)
    if teeth:
        for i in range(12):
            th=(i-5.5)/5.5*1.20; u=V(.0250*np.sin(th),-.0665+bk-.0255*np.cos(th),-.0480+op)
            if rng.random()<.10: continue
            p.cone(T(*u),T(*(u+V(rng.normal(0,.0007),0,.0120))),.0039*sc,.0029*sc,k=.0010,mat=BONE)
    if lips>0: c([(.0290,-.0750+bk*.7,-.0330+op*.8),(.0150,-.0930+bk,-.0375+op),(0,-.0965+bk,-.0385+op),(-.0150,-.0930+bk,-.0375+op),(-.0290,-.0750+bk*.7,-.0330+op*.8)],np.array([.0030,.0048,.0052,.0048,.0030])*lips,.006,n=11)
