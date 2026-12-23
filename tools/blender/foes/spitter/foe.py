"""The Spitter: a hollowed one sunk in the Hollow Fen under its three stones. The stone over its eyes is still tied on, the one on its heart has grown into the chest; the one in its mouth it spat out,
and the throat that tore doing it has healed into a sac. The back is pitted like a spawning toad's, and something is curled up in every pit. The Brood-Mother is this body at 1.7."""
from anatomy import *
import flesh
NAME='spitter'; FOOT=.20; MATERIALS=('Drowned','Weed'); CLAY=[(.085,.090,.085),(.15,.045,.045),(.50,.42,.30),(.12,.9,.55),(.05,.055,.045)]
H_=J['Head']; HO=H_+V(0,-.040,.022); HS=1.17; SACC=V(0,-.071,1.335)
def march(f,o,d,far=.34):                                   # the skin met from outside along -d
    o=np.asarray(o,float); d=np.asarray(d,float); d=d/np.linalg.norm(d,axis=1,keepdims=True); q=o+d*far
    for _ in range(70): q=q-d*np.clip(f.pts(q.astype(F)),0,.03)[:,None]*.8
    return q
def trunk():
    rng=np.random.default_rng(21); p=LP(); torso(p,.20,.75,belly=.85,rng=rng)
    p.cur='UpperChest'; p.ell(V(-.030,.094,1.295),(.152,.108,.156),k=.06,mat=SKIN); p.ell(V(.034,.082,1.360),(.110,.082,.084),k=.05,mat=SKIN); p.ell(V(-.070,.082,1.408),(.076,.076,.076),k=.045,mat=SKIN)              # the hump: one side higher
    p.cur='Neck'; p.chain(crv([V(0,.060,1.350),V(0,.014,1.425),V(0,-.052,1.496)],6),np.array([.084,.082,.078,.074,.070,.066]),k=.04,mat=SKIN)
    for z,y,r in ((1.424,.104,.0190),(1.468,.070,.0175)): p.chain(crv([V(-.084,y-.090,z-.022),V(-.056,y-.020,z),V(.004,y,z+.006),V(.058,y-.018,z-.004),V(.086,y-.090,z-.020)],11),np.interp(np.linspace(0,1,11),[0,.3,.5,.7,1],[.6,1,1.1,.95,.6])*r,k=.018,mat=SKIN)          # rolls of the nape
    for x in (1,-1): p.cur='UpperChest'; p.chain([V(x*.040,.062,1.372),V(x*.098,.044,1.338),V(x*.146,.004,1.300)],[.058,.050,.034],k=.045,mat=SKIN)                                                              # and carried down into the shoulders
    p.cur='Spine'; p.ell(V(.006,-.104,.988),(.156,.172,.150),k=.055,mat=SKIN); p.ell(V(.004,-.078,1.082),(.134,.128,.120),k=.065,mat=SKIN); p.cur='Hips'; p.ell(V(.026,-.168,.886),(.134,.128,.096),k=.050,mat=SKIN); p.chain(crv([V(-.120,-.045,.880),V(-.074,-.172,.846),V(.024,-.214,.834),V(.108,-.164,.848),V(.136,-.040,.884)],11),np.array([.3,.6,.9,1.1,1.2,1.2,1.2,1.1,.9,.6,.3])*.022,k=.030,mat=SKIN)      # the belly, and where it has slid to
    for x in (1,-1):
        p.cur='Spine'; p.chain(crv([V(x*.060,.108,1.000),V(x*.128,.064,.985),V(x*.146,-.010,.965),V(x*.128,-.090,.960)],9),np.array([.4,.8,1.1,1.2,1.2,1.1,.9,.6,.3])*.021,k=.026,mat=SKIN); p.cur='UpperChest'; p.chain(crv([V(x*.128,-.030,1.190),V(x*.096,-.100,1.128),V(x*.040,-.108,1.128)],7),np.array([.5,1,1.3,1.35,1.2,.9,.5])*.026,k=.030,mat=SKIN)    # flank roll, slack breast
    return p
def base():
    rng=np.random.default_rng(22); p=trunk()
    arm(p,'Left',.70,.80,claws=.016,curl=.10,fingers=1.7,rng=rng); arm(p,'Right',.80,.72,claws=.020,curl=.10,fingers=1.9,rng=rng); leg(p,'Left',.72,.86,toes=0,rng=rng); leg(p,'Right',.80,.80,toes=0,rng=rng)
    for sd,x in (('Left',1),('Right',-1)):                    # wasted thighs in skin that was filled once
        a,b=J[sd+'UpperLeg'],J[sd+'LowerLeg']; p.cur=sd+'UpperLeg'
        for t,r,y in (((.60,.0110,0),(.86,.0125,0)) if x>0 else ((.78,.0120,0),)): c=lerp(a,b,t); p.chain(crv([c+V(-x*.040,.022,.020),c+V(-x*.030,-.034,-.004),c+V(x*.016,-.044,-.012),c+V(x*.042,-.004,.012)],9),r*np.array([.2,.5,.9,1.15,1.25,1.1,.8,.5,.2]),k=.022,mat=SKIN)
    for sd,x in (('Left',1),('Right',-1)):                    # webs of the hands and feet, skin slipped to the wrist like a wet glove
        G=lambda n:J[sd+n].copy(); F4=('Index','Middle','Ring','Little'); pal=np.cross(G('MiddleProximal')-G('Hand'),G('IndexProximal')-G('LittleProximal')); pal/=np.linalg.norm(pal); pal*=-1 if np.dot(pal,V(-x,0,-1))<0 else 1
        for i in range(3):
            A_,B_=[[G(n+'Proximal'),G(n+'Intermediate'),G(n+'Distal'),G(n+'Distal')+(G(n+'Distal')-G(n+'Intermediate'))*.7] for n in F4[i:i+2]]
            for k,t in enumerate(np.linspace(0,.86,11)):
                a_,b_=[np.array([np.interp(t*3,[0,1,2,3],[q[j][c] for j in range(4)]) for c in range(3)]) for q in (A_,B_)]; u=(A_[2]-A_[0])/np.linalg.norm(A_[2]-A_[0]); p.cur=sd+F4[i+(k%2)]+('Proximal' if t<.33 else 'Intermediate'); p.chain([a_,(a_+b_)/2-u*.016*t+pal*.0015,b_],[.0034,.0026,.0034],k=.004,mat=SKIN)
        t=G('Toes'); p.cur=sd+'Toes'; TT=[]
        for i in range(5):                                    # long toes, spread, a web between them
            m0=V(t[0]-x*.026+x*i*.0165,t[1]+.014+.0065*max(i-1,0),.0165); an=x*(i-1.7)*.20; l=(.066,.088,.090,.078,.058)[i]*rng.uniform(.93,1.07); u=V(np.sin(an),-np.cos(an),0); r=(.0118,.0100,.0098,.0092,.0086)[i]; Q=[m0,m0+u*l*.45+V(0,0,.0065),m0+u*l*.80+V(0,0,-.0015),m0+u*l+V(0,0,-.0075)]; TT.append(Q); p.chain(crv(Q,8),np.array([1.1,.95,.92,.98,.86,.84,.86,.72])*r,k=.006,mat=SKIN); e_=Q[3]; p.chain([e_-u*.006+V(0,0,.004),e_+u*.010+V(0,0,.002),e_+u*.022+V(0,0,-.0065)],[.0050,.0042,.0010],k=.002,mat=BONE)
        for i in range(4):
            for u_ in np.linspace(.05,.74,9): a_,b_=[np.array([np.interp(u_*3,[0,1,2,3],[q[j][c] for j in range(4)]) for c in range(3)]) for q in TT[i:i+2]]; p.chain([a_,(a_+b_)/2+V(0,.012*u_,-.0015),b_],[.0040,.0030,.0040],k=.004,mat=SKIN)
        c,e=G('Hand'),G('LowerArm'); d=(e-c)/np.linalg.norm(e-c); s=np.cross(d,V(0,1,0)); s/=np.linalg.norm(s); w_=np.cross(d,s); p.cur=sd+'LowerArm'
        for j,(l,r) in enumerate(((.022,.0245),(.036,.0265),(.052,.0285))[:3 if x>0 else 2]): p.chain([c+d*(l+.007*np.sin(3*a+j)+rng.normal(0,.0016))+(s*np.cos(a)+w_*np.sin(a))*(r+rng.normal(0,.0012)) for a in np.linspace(0,2*np.pi,15)],np.r_[[(.0045+.0022*np.sin(2*a+j)) for a in np.linspace(0,2*np.pi,15)]],k=.006,mat=SKIN)
    return p
_B=[None]
def shared():                                               # the bare body once, for what is laid on it: ropes, stone, pits
    if _B[0] is None:
        p=base(); f=Field(trunk(),(-.35,-.38,.70),(.35,.36,1.62),cs=.02); R=[]
        for z0,am,ph,n in ((1.140,.088,3.25,96),(1.000,.040,.35,96),(.868,.060,4.75,96)):
            a=np.linspace(0,2*np.pi,n+1)[:-1]; o=np.stack([0*a,0*a-.02,z0+am*np.cos(a+ph)],1); d=np.stack([np.cos(a),np.sin(a),0*a-.0],1); R.append(march(f,o,d,.40))
        S=march(f,[V(.050,0,1.140)],[V(.16,-1.,.10)])[0]; rng=np.random.default_rng(8); PT=[]
        for x,z,r,kind in ((-.060,1.325,.030,1),(.010,1.372,.024,0),(.066,1.330,.027,1),(-.108,1.270,.024,2),(-.012,1.302,.034,2),(.044,1.262,.022,0),(-.066,1.246,.033,1),(.094,1.252,.026,1),(.012,1.222,.029,1),(-.112,1.196,.020,0),(-.036,1.180,.022,2),(.062,1.188,.025,2),(.104,1.170,.015,0),(-.082,1.142,.018,1),(.014,1.146,.017,0),(-.020,1.400,.016,2),(-.135,1.232,.015,0),(.120,1.310,.017,0)):
            o=V(x*.55,.02,z-.02); q=march(f,[o],[V(x*.9,.115,(z-1.25)*.55+.02)])[0]; n=f.grad(np.array([q],F))[0].astype(float); PT.append((q,n,r*rng.uniform(.92,1.08),kind,rng.uniform(0,6.28)))
        _B[0]=(p,f,R,S,PT)
    return _B[0]
def zbone(z): return 'Hips' if z<.90 else 'Spine' if z<1.03 else 'UpperChest'
def body():
    p0,f,R,S,PT=shared(); p=LP(); p.p=list(p0.p); p.lab=list(p0.lab); rng=np.random.default_rng(5); gr=lambda P:f.grad(np.asarray(P,F)).astype(float)
    for P in R:                                               # the fen's ropes, bitten into swollen flesh
        N=gr(P); n=len(P)
        for s in (1,-1):
            for i in range(0,n,3): p.cur=zbone(P[i][2]); q=[P[(i+j)%n]+V(0,0,s*.021)-N[(i+j)%n]*.0095 for j in range(4)]; r=.0125+.0035*np.sin(i*.21+s); p.chain(q,[r]*4,k=.014,mat=SKIN)
        for i in range(0,n,3): p.chain([P[(i+j)%n] for j in range(4)],[.0082]*4,k=.010,mat=-1,op=1)
    p.cur='UpperChest'; p.ell(S+V(0,-.010,.002),(.060,.030,.058),k=.016,mat=SINEW,op=1)                                                       # the heart's stone sits in a socket of grown flesh
    for q,n,r,kind,ph in PT:                                  # the brood pits
        t=np.cross(n,V(.1,.2,1.)); t/=np.linalg.norm(t); b=np.cross(n,t); a=np.linspace(0,2*np.pi,12); rr=r*(1+.13*np.sin(2*a+ph)+.09*np.sin(3*a+2*ph)); rr[-1]=rr[0]; p.cur='UpperChest'
        p.ell(q-n*r*.35,(r*1.35,)*3,k=.020,mat=SKIN); ring=[q+n*r*.16*(1 if kind else 1.2)+(t*np.cos(x)+b*np.sin(x)*1.12)*y for x,y in zip(a,rr)]; p.chain(ring,r*(.26+.07*np.sin(a*2+ph)),k=.010,mat=SKIN)
        if kind==0: p.ell(q-n*r*.02,(r*.80,)*3,k=.010,mat=SKIN); continue                                                                                                                       # still shut
        p.ell(q+n*r*.55,(r*.86,)*3,k=.006,mat=SINEW,op=1); p.ell(q-n*r*.10,(r*.74,)*3,k=.008,mat=SINEW,op=1)
        if kind==1: p.ell(q-n*r*.42,(r*.92,)*3,k=.004,mat=EMBER)                                                                                                                                  # ripe: a skin over a light
        else: [p.chain([q+(t*np.cos(x)+b*np.sin(x))*r*.92+n*r*.20,q+(t*np.cos(x+.3)+b*np.sin(x+.3))*r*.60+n*r*.42,q+(t*np.cos(x+.7)+b*np.sin(x+.7))*r*.45+n*r*.16],[r*.17,r*.11,r*.04],k=.005,mat=SKIN) for x in ph+np.array([0.,1.5,2.6,4.4])]      # hatched: the lid hangs in rags
    # the throat, torn from the jaw to the breastbone: the sac hangs in it (spitter.gd puts it on Prop_sac)
    p.cur='UpperChest'; p.ell(V(0,-.080,1.352),(.104,.060,.078),k=.035,mat=SKIN); p.ell(SACC+V(0,-.034,.006),(.074,.072,.072),k=.014,mat=SINEW,op=1); a=np.linspace(-.35*np.pi,1.35*np.pi,17)-np.pi*1.; L=[]
    for x in a: q=SACC+V(.086*np.cos(x),0,.004+.078*np.sin(x)); L.append(march(f,[V(q[0]*.9,-.02,q[2])],[V(q[0]*.5,-1.,0)])[0])
    L=np.array(L); L[:,1]=np.minimum(L[:,1]-.010,-.098); p.chain(L,.0095+.0032*np.sin(np.arange(17)*1.9),k=.012,mat=SKIN)
    for x in (1,-1): p.cur='Neck'; p.chain(crv([V(x*.078,-.040,1.462),V(x*.092,-.070,1.405),V(x*.096,-.086,1.335),V(x*.074,-.108,1.262)],9),np.array([.017,.016,.0145,.0125,.0115,.0115,.012,.013,.012]),k=.018,mat=SKIN); p.chain(crv([V(x*.060,-.060,1.450),V(x*.084,-.104,1.392),V(x*.078,-.126,1.330),V(x*.046,-.128,1.262)],9),np.array([.009,.007,.0055,.0045,.0040,.0045,.005,.006,.007]),k=.008,mat=SKIN)      # curtains of throat skin
    for x0,x1,yo,r in ((-.052,-.046,-.168,.0048),(-.019,-.026,-.180,.0060),(.026,.012,-.182,.0040),(.050,.044,-.170,.0056)):
        P=crv([V(x0,-.128,1.432),V(lerp(x0,x1,.35)*1.12,yo+.004,1.374),V(lerp(x0,x1,.7)*1.12,yo+.010,1.308),V(x1,-.124,1.252)],11); p.cur='UpperChest'; p.chain(P,r*np.array([1.7,1.2,.95,.85,.8,.8,.85,.9,1.05,1.4,1.9]),k=.006,mat=SINEW)       # what is left of the gullet strings across it
    p.cur='Spine'; q=march(f,[V(.014,-.02,.950)],[V(.05,-1.,-.05)])[0]; p.chain([q+V(.0155*np.cos(x),.002+.004*np.sin(x)**2,.0125*np.sin(x)) for x in np.linspace(0,2*np.pi,13)],.0058+.0022*np.sin(np.linspace(0,2*np.pi,13)+1.),k=.010,mat=SKIN); p.ell(q+V(0,-.004,0),(.0085,.012,.0065),k=.006,mat=SINEW,op=1); p.ell(q+V(.001,.002,-.001),(.0060,.0070,.0050),k=.004,mat=SKIN)
    p.cur='Spine'; q=march(f,[V(-.09,-.02,.962)],[V(-.62,-1.,0)])[0]; p.chain([q+V(-.026,.016,.040),q,q+V(.020,-.008,-.040)],[.0040,.0095,.0030],k=.008,mat=SINEW,op=1)                               # a seam the gas has opened
    return p
def slab(p,C,X,Z,w,h,th,rng,bow=0.,mat=SKIN):               # a flat worn stone: thick round edges, a level face, its corners not alike
    Y=np.cross(Z,X)
    for i,v in enumerate(np.linspace(-1,1,7)):
        l=w*(1-.30*abs(v)**2.6); a,b=-l*(1+.10*v),l*(1-.13*v); P=[C+X*lerp(a,b,t)+Z*v*(h-th)+Y*bow*(lerp(a,b,t)/w)**2 for t in np.linspace(0,1,5)]; p.chain(P,[th*.86,th,th*1.02,th,th*.84],k=.010,mat=mat)
def ropepath(P,n):
    P=np.r_[P,P[:1]]; s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]; t=np.linspace(0,s[-1],int(s[-1]/n)); return np.stack([np.interp(t,s,P[:,i]) for i in range(3)],1)
def rope(p,P,R=.0085,pitch=.034,bone=None,mat=SINEW,end=False):  # three strands laid round a path
    T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True)+1e-9; n=np.cross(T,V(.12,.21,.97)); n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9; b=np.cross(T,n); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]
    for k in range(3):
        a=s/pitch*2*np.pi+k*2.0944; Q=P+(n*np.cos(a)[:,None]+b*np.sin(a)[:,None])*R*.50
        for i in range(0,len(P)-1,8): p.cur=bone or zbone(P[i][2]); w=.60*(1-.5*(i/len(P))**6 if end else 1.); p.chain(Q[i:i+9],[R*w]*len(Q[i:i+9]),k=.0014,mat=mat)
def gear():
    p0,f,R,S,PT=shared(); p=LP(); rng=np.random.default_rng(2)
    for i,P in enumerate(R): N=f.grad(P.astype(F)).astype(float); rope(p,ropepath(P+N*.0002,.0032),.0088)
    p.cur='UpperChest'; nS=f.grad(np.array([S],F))[0].astype(float); nS=nS+V(0,-.35,-.25); nS/=np.linalg.norm(nS); Z=V(.10,0,1.)-nS*np.dot(V(.10,0,1.),nS); Z/=np.linalg.norm(Z); X=np.cross(-nS,Z); X*=np.sign(X[0]); slab(p,S+V(.002,-.024,.002),X,Z,.050,.054,.0215,rng)                               # the heart's stone, chipped
    Yo=-np.cross(Z,X); Yo*=np.sign(-Yo[1]); [p.ell(S+V(.002,-.024,.002)+X*x+Z*z+Yo*y,r,k=.002,mat=-1,op=1,yaw=yw) for x,z,y,r,yw in ((.066,.050,.010,(.030,.040,.030),.5),(-.060,-.046,.030,(.036,.022,.028),-.4),(.000,.070,.022,(.034,.026,.024),.2))]
    F_=lambda x,z:S+V(.002,-.024,.002)+X*x+Z*z+Yo*.0208
    for q in ([F_(-.020,.030),F_(-.021,-.004),F_(-.019,-.034)],[F_(.000,.034),F_(.001,.000),F_(-.001,-.038)],[F_(.020,.028),F_(.019,-.006),F_(.021,-.030)]): p.chain(q,[.0022,.0036,.0020],k=.002,mat=DARK,op=1)      # three strokes: the heart's
    f2=Field(p,(-.3,-.35,.8),(.3,.33,1.4),cs=.02)
    for a,b in ((V(-.034,-.150,1.196),V(.108,-.140,1.064)),(V(.104,-.120,1.182),V(-.020,-.165,1.066))):          # crossed twice over it and tied
        t=np.linspace(0,1,44)[:,None]; Q=a*(1-t)+b*t; D=np.tile(V(.12,-1.,0),(44,1)); q1=march(f,Q+V(0,.10,0),D); q2=march(f2,Q+V(0,.10,0),D); P=np.where((q2[:,1]<q1[:,1])[:,None],q2,q1); P=P+V(.05,-1.,0)*.004
        for _ in range(5): P[1:-1]=(P[:-2]+2*P[1:-1]+P[2:])/4
        rope(p,P,.0062,pitch=.026,bone='UpperChest')
    k=S+V(.006,-.058,-.014); [p.chain(crv([k+V(-.014*s,.002,.010),k+V(.002*s,-.010,.002),k+V(.015*s,.001,-.010)],6),[.0070]*6,k=.002,mat=SINEW) for s in (1,-1)]; P=crv([k,k+V(-.012,-.006,-.030),k+V(-.020,-.002,-.075),k+V(-.014,-.004,-.108)],30); rope(p,P,.0060,bone='UpperChest',end=True)
    q=R[2][int(len(R[2])*.60)]; P=crv([q,q+V(-.012,-.012,-.050),q+V(-.022,-.010,-.150),q+V(-.012,-.012,-.262)],70); rope(p,P,.0080,bone='Hips',end=True); q=R[2][int(len(R[2])*.60)]; p.cur='Hips'; [p.chain(crv([q+V(-.013*s,-.004,.013),q+V(0,-.014,0),q+V(.013*s,-.004,-.013)],6),[.0085]*6,k=.002,mat=SINEW) for s in (1,-1)]
    return p
# ------------------------------------------------ the head: a drowned face pulled wide as a toad's
def L_(x,y,z): return HO+V(x,y,z)*HS
def toad():
    p=LP(); rng=np.random.default_rng(3); e=lambda c,r,k=.014,op=0,mat=SKIN,**q:p.ell(L_(*c),tuple(HS*v for v in r),k=k*HS,op=op,mat=mat,**q); c=lambda P,r,k=.010,mat=SKIN,n=0,op=0:p.chain(crv([L_(*q) for q in P],n or 2*len(P)+1),HS*np.interp(np.linspace(0,1,n or 2*len(P)+1),np.linspace(0,1,len(r)),r),k=k*HS,mat=mat,op=op)
    p.cur='Head'; e((0,.004,.070),(.078,.088,.060)); e((0,-.060,.060),(.080,.062,.044),.03); e((0,-.084,.026),(.082,.062,.034),.03); e((.012,.048,.056),(.060,.050,.052),.04)
    p.cur='Jaw'; e((0,-.076,-.036),(.084,.068,.030),.012); e((0,-.104,-.046),(.056,.044,.024),.03); e((0,-.030,-.040),(.076,.050,.032),.03)                                                          # the jaw, a bowl
    p.cur='Head'; e((0,-.118,-.012),(.110,.094,.0225),.007,1,SINEW); e((0,-.092,-.014),(.066,.070,.030),.010,1,SINEW)                                                                                # the mouth cut through it from hinge to hinge
    for x in (1,-1):
        c([(x*.014,-.140,.058),(x*.044,-.134,.082),(x*.074,-.100,.086),(x*.084,-.050,.066)],[.0075,.0105,.0115,.0080],.018); e((x*.050,-.116,.066),(.0235,.0220,.0205),.014)                          # the ridge over the eye, the eye's own swelling
        c([(x*.040,-.138,.030),(x*.070,-.104,.032),(x*.086,-.050,.030)],[.008,.0125,.009],.022); e((x*.074,-.006,.110),(.022,.044,.030),.03,1); e((x*.062,-.130,.036),(.016,.012,.007),.012,1)         # cheekbone; temple; the hollow over the lip
        e((x*.0070,-.150,.034),(.0046,.0120,.0062),.004,1,SINEW,yaw=x*.35)
        for j in range(3): u=j/2; c([(x*(.078+.004*u),-.044-.014*u,.010-.004*u),(x*(.0905+.004*u),-.018+.006*u,-.010-.014*u),(x*.082,.018,-.030-.020*u)],[.0030,.0060,.0030],.010)                    # slack folds behind the hinge
        e((x*.083,.020,.046),(.006,.016,.024),.006,0,SKIN,yaw=-x*.35); e((x*.090,.014,.046),(.006,.010,.014),.005,1)
    c([(0,-.132,.066),(.001,-.146,.050),(0,-.146,.034)],[.006,.0080,.0090],.014)
    lipu=[(-.083,-.040,.002),(-.078,-.088,.006),(-.050,-.130,.010),(0,-.146,.013),(.050,-.130,.010),(.078,-.088,.005),(.083,-.040,.001)]; c(lipu,[.0030,.0050,.0056,.0050,.0058,.0050,.0030],.006,n=21)
    e((.052,-.134,.068),(.0200,.0190,.0150),.006,1,SINEW); e((.0515,-.1235,.0680),(.0178,)*3,.0012,0,EMBER)                                                                                          # the one eye out from under the stone
    c([(.0300,-.1390,.0660),(.0480,-.1460,.0835),(.0730,-.1290,.0700)],[.0036,.0060,.0036],.004); c([(.0305,-.1400,.0620),(.0500,-.1450,.0535),(.0730,-.1280,.0630)],[.0034,.0052,.0034],.004); c([(.034,-.142,.047),(.054,-.138,.041),(.075,-.120,.049)],[.003,.0045,.003],.007)
    for i in range(19):                                                                                                                                                                              # teeth: gums drawn back, half of them gone
        if i in (2,3,8,13,16): continue
        t=(i-9)/9*1.30; u=V(.0740*np.sin(t),-.046-.0900*np.cos(t)**.9,.007); l=(.012,.022,.017,.010)[i%4]*rng.uniform(.85,1.2); r=(.0050,.0056,.0044)[i%3]; p.chain([L_(*(u+V(0,.002,.006))),L_(*(u*V(.985,1.,1.)+V(rng.normal(0,.0020),.0015,-l*.6))),L_(*(u*V(.96,.985,1)+V(rng.normal(0,.0030),.004,-l)))],HS*np.array([r,r*.82,.0012]),k=.0016,mat=BONE); e(u+V(0,.0015,.0015),(.0066,.0066,.0062),.005,0,SINEW)
    p.cur='Jaw'; c([(-.083,-.040,-.024),(-.076,-.088,-.032),(-.048,-.126,-.038),(0,-.141,-.041),(.048,-.127,-.044),(.077,-.088,-.037),(.083,-.040,-.026)],[.0030,.0055,.0064,.0064,.0080,.0062,.0030],.007,n=21)
    for i in range(17):
        if i in (1,5,6,11,14): continue
        t=(i-8)/8*1.24; u=V(.0700*np.sin(t),-.046-.0860*np.cos(t)**.9,-.034-.005*(i>9)); l=(.012,.019,.009)[i%3]*rng.uniform(.85,1.2); p.chain([L_(*(u-V(0,0,.005))),L_(*(u+V(rng.normal(0,.0018),.001,l*.6))),L_(*(u*V(.98,.99,1)+V(rng.normal(0,.0026),.003,l)))],HS*np.array([.0046,.0038,.0011]),k=.0016,mat=BONE); e(u-V(0,0,.001),(.0062,.0062,.0055),.005,0,SINEW)
    c([(.004,-.040,-.036),(.010,-.100,-.028),(.024,-.140,-.028),(.036,-.158,-.044),(.040,-.158,-.078)],[.018,.0205,.0165,.0135,.0060],.006,SINEW,n=13)                                                 # the tongue, swollen, slid out over the lip
    for x in (1,-1):                                                                                                                                                                                # cheeks torn to strings
        for j in range(4): u=j/3; a,b=L_(x*(.085-.005*u),-.036-.036*u,.004),L_(x*(.085-.006*u),-.040-.034*u,-.028); m=lerp(a,b,.5)+V(-x*.004,.003,0); r=(.0050,.0032,.0038,.0026)[j]*HS; p.cur='Head'; p.chain([a,m],[r*1.9,r],k=.006,mat=SINEW); p.cur='Jaw'; p.chain([m,b],[r,r*1.9],k=.006,mat=SINEW)
    p.cur='Neck'; e((0,-.008,-.052),(.066,.056,.034),.03); e((0,.036,.004),(.064,.050,.052),.04)
    return p
_H=[None]
def hshared():
    if _H[0] is None:
        p=toad(); f=Field(p,(-.18,-.34,1.34),(.18,.12,1.70),cs=.02); _H[0]=(p,f)
    return _H[0]
def bind():                                                 # the stone for the eyes, broken across, and the cord that holds it
    p0,f=hshared(); p=LP(); p.cur='Head'; yw=-.42; C=L_(-.035,-.1385,.0735); X_=V(np.cos(yw),np.sin(yw),.04); X_/=np.linalg.norm(X_); Z_=V(0,.30,.955); Z_-=X_*np.dot(Z_,X_); Z_/=np.linalg.norm(Z_); Y_=np.cross(Z_,X_); q=lambda x,y,z:C+X_*x+Y_*y+Z_*z
    slab(p,C,X_,Z_,.069,.050,.0165,np.random.default_rng(1),bow=.024)
    for c_,r,y_ in ((q(.074,0,.030),(.022,.070,.028),.5),(q(.064,0,-.020),(.018,.070,.020),-.4),(q(.050,0,.054),(.018,.070,.016),.2),(q(-.066,-.024,-.040),(.026,.018,.022),.3),(q(-.036,-.032,.050),(.040,.020,.014),.0)): p.ell(c_,r,k=.002,mat=-1,op=1,yaw=y_)      # river-worn, then broken across
    g=lambda x,z:q(x,-.0168+.024*(x/.069)**2,z)
    p.chain([g(-.046,.006),g(-.034,-.007),g(-.012,-.013),g(.010,-.008),g(.022,.005)],[.0022,.0034,.0038,.0034,.0020],k=.002,mat=DARK,op=1)                                                          # a shut eye, cut by whoever laid it on
    for x0,z0,x1,z1 in ((-.036,-.008,-.043,-.018),(-.022,-.0125,-.026,-.0245),(-.008,-.0130,-.008,-.0250),(.006,-.0095,.011,-.0200)): p.chain([g(x0,z0),g(x1,z1)],[.0030,.0016],k=.002,mat=DARK,op=1)
    p.chain([q(.044,-.013,.012),q(.030,-.016,.022),q(.034,-.015,.048)],[.0016,.0020,.0012],k=.002,mat=-1,op=1)
    fs_=Field(p,(-.18,-.34,1.34),(.18,.12,1.70),cs=.02)
    for z0,am,ph,R in ((.099,.010,.25,.0058),(.040,.014,2.6,.0054)):
        a=np.linspace(0,2*np.pi,90)[:-1]; o=np.stack([0*a,0*a-.050,HO[2]+z0+am*np.cos(a+ph)],1)+V(0,HO[1],0); d=np.stack([np.cos(a),np.sin(a),0*a],1); q1=march(f,o,d,.24); q2=march(fs_,o,d,.24); r1=np.linalg.norm(q1-o,axis=1); r2=np.where(np.abs(fs_.pts(q2.astype(F)))<.002,np.linalg.norm(q2-o,axis=1),0); r=np.maximum(r1,r2)
        for _ in range(4): r=np.maximum(r,(np.roll(r,1)+np.roll(r,-1))/2)
        rope(p,ropepath(o+d*(r+R*.35)[:,None],.0024),R,pitch=.022,bone='Head')
    return p
PARTS=dict(body=(body,(-.76,-.38,-.02),(.76,.34,1.60),.0040,24300),gear=(gear,(-.30,-.38,.50),(.30,.33,1.36),.0028,5700),head=(lambda:hshared()[0],(-.18,-.34,1.34),(.18,.12,1.70),.0020,8500),bind=(bind,(-.18,-.34,1.40),(.18,.12,1.70),.0018,2100))

DENS=dict(body=1.,gear=1.15,head=1.75,bind=1.5); WBLEND=dict(body=.014,gear=.010,head=.007,bind=.01); WSMOOTH=dict(body=10,gear=2,head=4); WFROM=dict(gear='body')
EYE=L_(.0515,-.1235,.0680); from scipy.spatial import cKDTree; TEAL=(.10,1.,.62); _K={}
def near(name,p): return _K.setdefault(name,cKDTree(np.concatenate(shared()[2]) if name=='rope' else None)).query(p,distance_upper_bound=.06)[0].clip(0,.06)
def height(pc,p,w):
    if pc.name in ('body','head'):
        h,m=flesh.relief(pc,p,w,DS,k=2.2 if pc.name=='head' else 1.,veins=1.3,crease=.55,rough=.85)
        if pc.name=='body': b=ss(.30,.10,np.linalg.norm((p-V(.01,-.16,.95).astype(F))*np.array([1,.8,1],F),axis=1)); st=np.abs(noise(p*np.array([1,1,.22],F),30*DS,4.1,2)-.5); m['belly']=b; m['stretch']=(1-ss(.0,.030,st))*b; h=h-.0011*m['stretch']*w[:,0]
        return h,m
    lump=noise(p,26*DS,5.5,4)-.5; fib=(lic(p,pc.vol,150*DS,9.2,.0022/DS,9)-.5)/.105; W1,W2=worley(p,42*DS,3.3); pit=1-ss(.10,.42,W1); gr=noise(p,210*DS,1.7,2)-.5
    return w[:,0]*(.0030*lump-.0009*pit+.0005*gr)+w[:,1]*(.00050*fib+.0010*gr*.5),dict(fib=fib,lump=lump,pit=pit,gr=gr)
def paint(pc,p,m,w,gn,av):
    e=np.zeros((len(p),3),F); n1=noise(p,9,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,19,2.4,4)[:,None]; cav=ss(.20,.80,av)[:,None]; T=col(*TEAL)
    if pc.name in ('gear','bind'):
        st=mix(col(.125,.146,.164),col(.300,.338,.356),ss(.28,.72,n1))*(.70+.6*n2); st=mix(st,col(.050,.086,.046),ss(.54,.68,n3)*.62); st=mix(st,col(.23,.25,.24),ss(.66,.74,noise(p,34,7.7,3))[:,None]*.6); st=mix(st,st*.45,m['pit'][:,None]*.6); st=st*(.8+.6*m['lump'][:,None]); fb=np.clip(m['fib']*.5+.5,0,1)[:,None]
        ro=mix(col(.016,.014,.011),col(.105,.086,.058),fb*.7+.3*n1)*(.6+.8*n2); ro=mix(ro,col(.016,.034,.018),ss(.50,.68,n3)*.8); a=w[:,:1]*st+w[:,1:2]*ro+w[:,4:5]*col(.012,.014,.015); r=w[:,4]*.8+w[:,0]*(.62-.18*ss(.5,.66,n3)[:,0])+w[:,1]*.72; return a*(.28+.72*cav),r,e
    z=p[:,2]; ax=np.abs(p[:,0]); hd=pc.name=='head'; mud=ss(.36,.04,z+.22*(n1[:,0]-.5)); hnd=ss(.50,.62,ax+.10*(n1[:,0]-.5))*.55; dirt=np.maximum(mud*.9,hnd)
    a,r=flesh.dead(p,m,w,av,pale=(.158,.252,.232),deep=(.034,.060,.066),bruise=(.082,.036,.074),mould=(.044,.082,.062),dirt=dirt,raw=((.030,.007,.014),(.135,.030,.046)),bone=((.36,.29,.19),(.64,.55,.38)),wet=.55,blot=.55); sk=w[:,:1]; ve=m['vein'][:,None]
    back=ss(-.03,.09,p[:,1]+.10*(n1[:,0]-.5))*(z>.8) if not hd else ss(-.09,.0,p[:,1]+.06*(n1[:,0]-.5)); lm=np.maximum(ss(.20,.42,ax),ss(.78,.50,z)) if not hd else 0*z; a=a*(1-sk*(np.maximum(back*.62,lm*.52)*(.75+.5*n3[:,0]))[:,None].clip(0,.8)); a=mix(a,col(.016,.017,.015)*(.6+n2),(mud[:,None]*(.6+.6*n3)).clip(0,.92)*sk)      # dark where a toad is dark, pale under
    a=mix(a,col(.020,.032,.042),ve*sk*.60)                                                        # blood gone black in the veins: the marbling of the drowned
    a=mix(a,a*col(.80,1.02,.97),sk)
    if not hd:
        b=m['belly'][:,None]*sk; a=mix(a,col(.250,.360,.300)*(.75+.5*n1)*(.35+.65*cav),b*.38); a=mix(a,col(.062,.026,.050)*(.6+.8*n2),b*ss(.46,.62,n3)*.60); a=mix(a,col(.040,.058,.040),b*ss(.52,.64,n1)*.5); a=mix(a,col(.150,.040,.065),m['stretch'][:,None]*sk*.55); r=r-.10*b[:,0]
        d=near('rope',p)[:,None]; a=mix(a,col(.120,.030,.048)*(.6+.8*n2),ss(.034,.010,d+.016*(n3-.5))*sk*.75)                                                                                    # galled raw beside the ropes
        for q,n,rr,kind,ph in shared()[4]:
            v=p-q.astype(F); dd=np.linalg.norm(v,axis=1); i=np.where(dd<rr*3.2)[0]
            if not len(i): continue
            d_=dd[i,None]/rr; a[i]=mix(a[i],a[i]*col(.42,.34,.44),ss(2.1,1.0,d_+.5*(n3[i]-.5))*.75); 
            if kind!=1: e[i]+=T*(.05*np.exp(-(d_/.6)**2) if kind==2 else 0.); continue
            t=np.cross(n,V(.1,.2,1.)); t/=np.linalg.norm(t); bb=np.cross(n,t); u,y=v[i]@t.astype(F)/rr,v[i]@bb.astype(F)/rr; ro=np.hypot(u,y); an=(np.arctan2(y,u)-ph)%(2*np.pi); wd=.20*np.clip(np.sin(np.clip(an/4.6,0,1)*np.pi),0,1)**.6*(an<4.6); curl=ss(wd+.06,wd-.03,np.abs(ro-.38)); hx,hy=.40*np.cos(ph+3.9),.40*np.sin(ph+3.9); curl=np.maximum(curl,ss(.29,.20,np.hypot(u-hx,y-hy)))                                  # what is curled up in it
            web=1-ss(.0,.10,np.abs(noise(p[i],95.,ph,2)-.5)); k=(ss(1.0,.55,ro)*.55+.45)*(1-.86*curl)*(1-.55*web); e[i]+=T*(1.15*k*w[i,3])[:,None]; e[i]+=T*(.16*np.exp(-(np.maximum(d_-.85,0)/.42)**2)*(1-w[i,3:4])*(.5+n2[i])); a[i]=mix(a[i],col(.02,.07,.05),w[i,3:4])
        s_=np.linalg.norm(p-SACC.astype(F),axis=1)[:,None]; e+=T*(.17*np.exp(-(np.maximum(s_-.075,0)/.026)**2)*(w[:,1:2]+.35*sk))*(.4+1.2*n2)
    else:
        O=L_(0,-.060,-.010).astype(F); dm=np.linalg.norm((p-O)*np.array([.8,1,1.3],F),axis=1)[:,None]; e+=T*(.34*np.exp(-(dm/.040)**2)*w[:,1:2])*(.3+1.4*n2)                                    # the light of the sac, up the gullet
        v=p-EYE.astype(F); fr=V(.36,-.92,.10); fr/=np.linalg.norm(fr); t=np.cross(fr,V(0,0,1)); t/=np.linalg.norm(t); b=np.cross(t,fr); x,y=v@t.astype(F)/HS,v@b.astype(F)/HS; ro=np.hypot(x,y); pu=ss(1.15,.75,np.hypot(x/.0088,y/.0021)); ir=ss(.0150,.0118,ro); sp=noise(np.stack([np.arctan2(y,x)*1.6,ro*30,ro*0],1),2.2,3.3,2); near_=(np.linalg.norm(v,axis=1)<.03)*w[:,3]
        e+=T*((ir*(.55+.75*sp)*(1-pu)+.04)*near_)[:,None]; a=mix(a,mix(col(.30,.30,.25),col(.02,.05,.04),ir[:,None]),near_[:,None]); r=np.where(near_>.5,.34,r)
        lp=ss(.030,.006,np.abs(p[:,2]-L_(0,0,-.008)[2]))[:,None]*ss(-.11,-.17,p[:,1]-H_[1]+0.*z)[:,None]*sk; a=mix(a,col(.085,.030,.045),lp*.6)
    return a,r,e
def clear(P,f,eps=.006,n=3):
    s=P.shape; q=P.reshape(-1,3).astype(F)
    for _ in range(n): d=f.pts(q); g=f.grad(q); q=(q+g*np.clip(eps-d,0,.05)[:,None]*(d<eps)[:,None]).astype(F)
    return q.reshape(s).astype(float)
# ------------------------------------------------ grave linen under the belly; fen weed on everything that would hold it
CELL=.0365; U0=.415
def cloth():
    rng=np.random.default_rng(15); p0,f,R,S,PT=shared(); full=Field(p0,(-.75,-.38,-.02),(.75,.36,1.62),cs=.02); hf=hshared()[1]; BT=np.r_[R[2],R[2][:1]]; AT=np.linspace(0,1,len(BT)); at=lambda P,u:np.stack([np.interp(u%1,AT[:len(P)] if len(P)==len(AT) else np.linspace(0,1,len(P)),P[:,i]) for i in range(3)],-1); ex=lambda P:np.r_[P,P[:1]]
    for u0,u1,L0,L1,fl,ph,rows in ((.004,.235,.250,.150,.036,.7,9),(.240,.405,.150,.090,.050,3.1,7)):
        U,T=grid(rows,65); P=at(BT,U); a=U*2*np.pi; o=np.stack([np.cos(a),np.sin(a),0*a],-1); fo=folds(a,ph)*T**.7; ln=L0+L1*np.sin(a*1.+ph)+.045*np.sin(3*a+ph); P=P+o*(.006+fl*T**.7+.016*fo)[...,None]; P[...,2]+=.010-ln*T; L=ss(-.35,.35,np.cos(a)); s=np.clip(T*1.2-.05,0,1)*.82; sheet(clear(P,full,.007),np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=1-s,LeftUpperLeg=s*L,RightUpperLeg=s*(1-L)))
    def strand(o,n,l,wd,bones,fld=None,dn=(0,0,-1.),out=.016,rows=8):
        U,T=grid(rows,3); n=n/(np.linalg.norm(n)+1e-9); dn=V(*dn); s=np.cross(dn,n); s/=np.linalg.norm(s)+1e-9; w0=rng.uniform(0,6); P=o+n*(.003+out*np.sin(np.minimum(T*2.2,1)*np.pi/2))[...,None]+dn*(T*l)[...,None]+s*((U-.5)*2*wd*(1-.25*T)+.010*np.sin(5*T+w0)*T)[...,None]+n*(.006*np.sin(7*T+w0)*T+.004*np.cos((U-.5)*np.pi))[...,None]
        if fld is not None: P=clear(P,fld,.010,5)
        c=rng.integers(0,15); sheet(P,np.stack([U0+(c+.04+.92*U)*CELL,1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,**bones(T)))
    for k,(P,m,lo,hi) in enumerate(((R[0],17,.12,.32),(R[1],20,.10,.28),(R[2],14,.14,.36))):
        P=ex(P); us=(np.arange(m)+rng.uniform(-.38,.38,m))/m
        for u in us:
            q=at(P,np.array([u]))[0]; n=full.grad(np.array([q],F))[0].astype(float); n[2]*=.3; bz=zbone(q[2])
            if (k==0 and q[1]<-.05 and abs(q[0]-S[0])<.09) or (k>0 and q[1]<-.09): continue
            strand(q+n*.006,n,rng.uniform(lo,hi)*(1.25 if q[1]>-.02 else .60),rng.uniform(.018,.034),(lambda T,b=bz:{b:1-.55*T,'Hips':.02+.55*T}) if k<2 else (lambda T,x=q[0]:{'Hips':1-.6*T,('Left' if x>0 else 'Right')+'UpperLeg':.02+.6*T}),full)
    for x,y in ((-.10,.10),(-.05,.13),(.02,.13),(.08,.11),(.10,.08),(-.12,.07)):                    # over the hump and the shoulders
        q=march(f,[V(x*.8,y*.6,1.33)],[V(x,y,.10)])[0]; n=f.grad(np.array([q],F))[0].astype(float); strand(q-n*.002,n,rng.uniform(.16,.36),rng.uniform(.018,.032),lambda T:dict(UpperChest=1-.4*T,Spine=.4*T+.01),full)
    for sd,x in (('Left',1),('Right',-1)):
        A_,B_=J[sd+'LowerArm'],J[sd+'Hand']; d=(B_-A_)/np.linalg.norm(B_-A_)
        for t in rng.uniform(-.30,.45,3 if x<0 else 2): q=lerp(A_,B_,t) if t>0 else lerp(A_,J[sd+'UpperArm'],-t); n=V(rng.uniform(-.5,.5),rng.uniform(-1,1),-.8); n-=d*np.dot(n,d); n/=np.linalg.norm(n); strand(q+n*.018,n,rng.uniform(.05,.11),rng.uniform(.015,.024),lambda T,b=sd+('LowerArm' if t>0 else 'UpperArm'):{b:1+0*T},None,d*.86+V(0,0,-.5),.004)
    for i in range(26):                                         # and hung from the cord round the head, for hair
        a=rng.uniform(-.10,1.16)*np.pi if i<22 else rng.uniform(-.68,-.52)*np.pi; o=L_(0,-.010,.092); dv=V(np.cos(a),np.sin(a),0); q=march(hf,[o],[dv],.24)[0]; l=rng.uniform(.12,.34) if i<22 else rng.uniform(.03,.085); strand(q+dv*.004+V(0,0,rng.uniform(-.006,.012)),dv,l,rng.uniform(.015,.026),(lambda T:dict(Head=1-.75*np.clip(T*1.3-.3,0,1),UpperChest=.75*np.clip(T*1.3-.3,0,1)+.001)) if i<22 else (lambda T:dict(Head=1+0*T)),hf,(0,0,-1.),.010)
def paint_cloth(X,Y,N_n):
    a,ro,al,Hm=flesh.linen_strip(X,Y,N_n,lo=(.045,.040,.032),hi=(.125,.110,.084),stain=(.040,.055,.030),hem=.66,tear=.66,holes=.67,soil=.72,stained=.70); ro=ro-.34*ss(.2,.9,Y)
    wd=X>.410; c=(X-U0)/CELL; k=np.floor(c); q=c-k; n1=N_n(190,1.4,3.,3); n2=N_n(420,8.,7.,2); al2=np.zeros_like(X); sh=np.zeros_like(X); hsh=lambda s:np.modf(np.abs(np.sin(k*12.99+s*78.23)*43758.5))[0]
    for j in range(3): cx=.24+.26*j+.08*(hsh(j)-.5)+.09*np.sin(Y*(4+4*hsh(j+9))+6*hsh(j+3)); en=.60+.40*hsh(j+5); hw=(.135+.065*hsh(j+7))*np.sqrt(np.clip(1-(Y/en)**3,0,1))*(.75+.5*n1); m=np.abs(q-cx)<hw; al2=np.maximum(al2,m); sh=np.where(m,1-np.abs(q-cx)/np.maximum(hw,1e-4)+.6*hsh(j+2),sh)
    br=ss(.45,.75,n1)[...,None]; W_c=mix(mix(np.array([.010,.022,.013],F),np.array([.052,.092,.040],F),np.clip(sh*.55,0,1)[...,None]),np.array([.046,.034,.018],F),br*.5)*(.65+.7*n2[...,None]); a[wd]=W_c[wd]; al[wd]=al2[wd]; ro[wd]=.40; Hm[wd]=(sh*1.6+n2*.8)[wd]
    return a.astype(F),ro.astype(F),al.astype(F),Hm.astype(F)
