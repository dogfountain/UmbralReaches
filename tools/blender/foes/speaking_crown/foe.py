"""The Speaking Crown: the cantor has put on what is left of the colossus he spoke for. Its broken stone face hangs on his chest, its crown lies on his shoulders with the organ's pipes stood up in it,
and where a head should be the bronze horn has grown up out of the crown, burning in the throat. Something small still holds on to the stone lip from inside.
PARTS follow the body (labels), LIB are stone and bronze that never bend (placed by INST; pipes, tines, petals and chimes many times), SHEETS are the robe and the two sides of the horn. CUT breaks the stone."""
from anatomy import *
NAME='speaking_crown'; MATERIALS=('speaking_crown_gear',); FOOT=.36; GOLD=DARK; F=np.float32
def nrm(v): v=A(v,float); return v/(np.linalg.norm(v)+1e-12)
def rot(face,up): f=nrm(face); z=A(up,float); z=nrm(z-f*np.dot(z,f)); y=-f; return np.stack([np.cross(y,z),y,z],1)          # library space (face -y, up z) -> world
def turn(x=0,y=0,z=0): x,y,z=np.radians([x,y,z]); c,s=np.cos,np.sin; return A([[c(z),-s(z),0],[s(z),c(z),0],[0,0,1]])@A([[c(y),0,s(y)],[0,1,0],[-s(y),0,c(y)]])@A([[1,0,0],[0,c(x),-s(x)],[0,s(x),c(x)]])
WT={}
def lab(**w): k='|'.join('%s=%.3f'%q for q in sorted(w.items()) if q[1]>.004); WT[k]={n:v for n,v in w.items() if v>.004}; return k
INST=[]; XF={}
def put(lib,at,M,w,s=1.,l=1.): INST.append((lib,np.asarray(M,float)@np.diag([s,s,s*l]),A(at,float),w))
def about(lib,c,R,t,w): c=A(c,float); put(lib,c-R@c+A(t,float),R,w)                                  # turned about its own middle, then moved
def lin(n): return np.linspace(0,1,n)
def ip(t,a,b): return np.interp(t,a,b)
ST=dict(mat=BONE); BZ=dict(mat=GOLD)
FW=dict(UpperChest=.55,Chest=.45); JW=dict(Hips=.55,Spine=.45); UC=dict(UpperChest=1.)
# ------------------------------------------------------------------------------------------- the colossus's face
def faceprims():
    p=LP(); e=lambda c,r,k=.02,op=0,mat=BONE,**q:p.ell(c,r,k=k,op=op,mat=mat,**q); c=lambda pts,r,n=9,k=.012,op=0,mat=BONE:p.chain(crv(pts,n),ip(lin(n),lin(len(r)),r),k=k,op=op,mat=mat)
    e((0,-.055,1.33),(.218,.200,.255)); e((0,-.080,1.445),(.190,.172,.130),.04); e((0,-.120,1.215),(.150,.150,.090),.04)
    for x in (1,-1):
        e((x*.133,-.176,1.262),(.066,.062,.052),.045); c([(x*.014,-.274,1.358),(x*.066,-.300,1.388),(x*.140,-.266,1.402),(x*.202,-.170,1.362)],[.021,.0265,.0215,.009],11,.012); e((x*.118,-.268,1.212),(.040,.034,.050),.030,1)
        e((x*.094,-.300,1.332),(.070,.066,.038),.012,1); e((x*.094,-.200,1.322),(.056,.052,.043),.006)
        c([(x*.036,-.236,1.322),(x*.066,-.258,1.344),(x*.104,-.257,1.349),(x*.150,-.214,1.324)],[.004,.0062,.0062,.004],9,.005); c([(x*.040,-.237,1.312),(x*.074,-.254,1.300),(x*.110,-.248,1.300),(x*.148,-.214,1.318)],[.0035,.0055,.0055,.0035],9,.005)
        c([(x*.046,-.250,1.311),(x*.094,-.259,1.304),(x*.142,-.224,1.314)],[.0025,.0040,.0025],9,.002,1)                                        # shut, and carved shut
        c([(x*.040,-.246,1.285),(x*.090,-.243,1.268),(x*.140,-.212,1.282)],[.004,.007,.004],9,.012); e((x*.031,-.290,1.216),(.020,.028,.018),.010); c([(x*.040,-.300,1.224),(x*.078,-.262,1.195),(x*.098,-.232,1.160)],[.006,.008,.005],7,.010,1)
        c([(x*.030,-.262,1.462),(x*.090,-.250,1.470),(x*.150,-.205,1.450)],[.0045,.006,.004],9,.010,1); c([(x*.020,-.266,1.440),(x*.090,-.257,1.446),(x*.160,-.200,1.425)],[.004,.005,.003],9,.010,1)      # the brow it frowned with
        for i in range(5):                                                   # moustache: four carved locks a side
            u=i/4; c([(x*(.012+.012*i),-.322+.010*i,1.196+.004*i),(x*(.050+.014*i),-.306+.010*i,1.168+.013*i),(x*(.098+.014*i),-.262+.012*i,1.122+.020*i),(x*(.138+.010*i),-.214+.010*i,1.112+.026*i),(x*(.150+.010*i),-.206+.01*i,1.132+.026*i)],[.0135,.0160,.0145,.0100,.0050],15,.0035)
        c([(x*.0,-.286,1.146),(x*.036,-.290,1.152),(x*.082,-.254,1.136)],[.0125,.0140,.0070],9,.006)
    c([(0,-.262,1.392),(0,-.290,1.330),(0,-.318,1.262),(0,-.334,1.232)],[.0175,.0180,.0225,.0275],11,.014); e((0,-.010,1.30),(.168,.178,.36),.02,1)
    c([(.168,-.215,1.50),(.128,-.262,1.440),(.150,-.262,1.392),(.118,-.262,1.335),(.140,-.240,1.255)],[.0035,.0062,.0045,.0060,.0035],19,.002,1); c([(.128,-.262,1.440),(.070,-.275,1.462),(.045,-.27,1.50)],[.0045,.0035,.002],9,.002,1); return p
XZ=A([(1.60,-.060),(1.50,-.082),(1.455,-.052),(1.405,-.080),(1.355,-.026),(1.300,-.040),(1.250,-.072),(1.205,-.062),(1.150,-.112),(1.05,-.130)])[::-1]
def xc(z): return ip(z,XZ[:,0],XZ[:,1])
def jag(p,a=.014,s=0.): return (a*2*(noise(p*A((1,.45,1),F),13,2.+s,2)-.5)+a*.7*(noise(p,46,5.+s,2)-.5)).astype(F)
def zm(x): return 1.139-.34*np.maximum(np.abs(x)-.088,0)
def cut_fl(p): x,y,z=p.T; j=jag(p); k=(p-A((0,-.337,1.232),F))@nrm((.30,-.80,-.52)).astype(F)+.006+.30*j; return np.max([xc(z)+.005+j-x,zm(x)-z+.25*j,x-.207+1.3*j-.20*(z-1.30),y+.030+j,np.where((z<1.29)&(np.abs(x)<.05),k,-1.),np.minimum(np.minimum(x-.108-.6*j,1.262+.8*j-z),z-1.182+.6*j)],0)*.85       # and one block of the cheek has fallen out
def cut_fr(p): x,y,z=p.T; j=jag(p); return np.max([x-xc(z)+.005-j,1.150+.85*np.maximum(-x-.085,0)-z+j,-x-.200+1.4*j,y+.035+j,z-1.475-.25*x+j],0)*.80
def jaw():
    p=LP(); rng=np.random.default_rng(3); e=lambda c,r,k=.02,op=0,mat=BONE:p.ell(c,r,k=k,op=op,mat=mat); c=lambda pts,r,n=9,k=.012,op=0,mat=BONE:p.chain(crv(pts,n),ip(lin(n),lin(len(r)),r),k=k,op=op,mat=mat)
    e((0,-.080,1.055),(.200,.182,.110)); e((0,-.170,.930),(.140,.078,.170),.05); e((0,-.240,1.030),(.062,.046,.040),.030); c([(-.082,-.246,1.092),(-.040,-.284,1.076),(0,-.290,1.073),(.040,-.284,1.076),(.082,-.246,1.092)],[.010,.0185,.0170,.0185,.010],13,.008); c([(-.05,-.262,1.050),(0,-.276,1.046),(.05,-.262,1.050)],[.004,.008,.004],7,.012,1)
    for l,(n,z0,z1,r0,o) in enumerate(((13,1.050,.800,.0190,.0),(10,1.005,.745,.0200,.012),(5,.975,.715,.0190,.022))):       # the beard: three tiers of carved locks, each a wave with a curl at its end
        for i in range(n):
            a=((i+.5)/n*2-1); s=1 if (i+l)%2 else -1; b=np.sqrt(max(1-(a*.86)**2,.05)); X=a*(.182-.028*l); Y=-.090-.158*b-o; zz=z0+(.075*abs(a)**1.5 if l==0 else .02*abs(a)); L=(zz-z1)*(1-.30*abs(a))*rng.uniform(.88,1.06); w=.013*s
            q=[(X,Y,zz),(X*.97+w,Y-.012,zz-.27*L),(X*.90-w,Y-.010,zz-.55*L),(X*.80+w,Y+.004,zz-.80*L),(X*.74+w*1.2,Y+.012,zz-.95*L),(X*.74-w*.6,Y+.008,zz-L),(X*.76-w*.8,Y+.004,zz-.93*L)]; c(q,r0*A([.70,1.05,1.05,.86,.62,.46,.30]),21,.0035)
    e((0,.0,1.07),(.158,.200,.135),.02,1); e((0,-.215,1.152),(.088,.130,.056),.008,1)
    for x in (1,-1):                                                         # what is still inside: a small pair of hands on the lip
        W=A((x*.040+.006,-.232,1.108+.002*x)); d=nrm((x*-.06,-.97,.18)); pal=A((0,-.16,-1.)); handprims(p,W,d,pal,.72,.92 if x>0 else .80,rng,x,mat=SKIN); p.cone(tuple(W),(x*.052,-.140,1.080),.0100,.0125,k=.006,mat=SKIN)
    return p
def cut_jaw(p): x,y,z=p.T; j=jag(p,s=3.); hands=(y<-.13)&(np.abs(x)<.072)&(z>1.083); g=.046*np.clip(1-(x/.10)**2,0,1)+.010; t=np.max([z-(zm(x)-g)+.25*j,-1+0*z],0); return np.where(hands,-1.,np.max([t,(.742+.62*np.maximum(x-.035,0)+1.3*j)-z,x-.190+j,-x-.196+j,y+.045+j],0)*.80).astype(F)
def handprims(p,W,d,pal,s,curl,rng,x=1,mat=BONE):
    d=nrm(d); pal=nrm(pal-d*np.dot(pal,d)); sd=np.cross(d,pal)*x; p.ell(W+d*.010*s,(.015*s,.015*s,.011*s),k=.006*s,mat=mat)
    for i in range(4):
        o=(i-1.5)*.0155*s; q=W+d*.018*s+sd*o*.62; k0=W+d*(.062-.005*abs(i-1.2))*s+sd*o*1.15-pal*.004*s; p.bone(q,k0,.0056*s,1.3,1.5,k=.005*s,mat=mat); a=.0; b=k0
        for L,r,c in ((.036,.0056,.55),(.026,.0050,.85),(.022,.0044,.70)): a+=c*curl*rng.uniform(.8,1.2); e=b+(d*np.cos(a)+pal*np.sin(a))*L*s; p.bone(b,e,r*s,1.35,1.25,k=.003*s,mat=mat); b=e
        p.chain([b,b+(d*np.cos(a+.3)+pal*np.sin(a+.3))*.012*s],[.0040*s,.0010*s],k=.002*s,mat=mat)
    b=W+d*.012*s-sd*.016*s; a=.5
    for L,r in ((.030,.0058),(.026,.0052),(.020,.0044)): e=b+(d*np.cos(a)-sd*np.sin(a)*.8+pal*.45*curl)*L*s; p.bone(b,e,r*s,1.35,1.3,k=.003*s,mat=mat); b=e; a-=.25
def cramps():                                                               # somebody tried to put the face together again: iron dogs over the crack
    p=LP(); f=Field(faceprims(),(-.28,-.42,1.05),(.28,.02,1.60),cs=.02)
    def ys(x,z): y=np.linspace(-.40,-.10,400); d=f.pts(np.stack([0*y+x,y,0*y+z],1).astype(F)); i=np.where(d<0)[0]; return y[i[0]] if len(i) else -.2
    for z,h,t in ((1.462,.052,.012),(1.386,.050,-.016),(1.236,.046,.018)):
        q=[]
        for u in (-1,-1,-.5,0,.5,1,1): x=xc(z)+u*h; q.append((x,ys(x,z+t*u)-(.012 if u>-.6 else .020),z+t*u))
        q[0]=(q[0][0],q[0][1]+.040,q[0][2]); q[-1]=(q[-1][0],q[-1][1]+.034,q[-1][2]); p.chain(A(q),[.0085,.0105,.0090,.0085,.0090,.0105,.0085],k=.003,**BZ)
    return p
# --------------------------------------------------------------------------------------- its crown, and the pipes in it
CC_=A((0,.010,1.560)); CR=turn(-9,3.5,0); RX_,RY_=.300,.258
def cr(phi,g=0.,z=0.): a=np.radians(phi); return CC_+CR@A((np.sin(a)*(RX_+g),-np.cos(a)*(RY_+g),z))
def crown():
    p=LP(); a=np.linspace(0,2*np.pi,57); L=lambda g,z:np.stack([np.sin(a)*(RX_+g),-np.cos(a)*(RY_+g),0*a+z],1)
    for z in (-.034,-.012,.012,.034): p.chain(L(0,z),np.full(57,.0235),k=.012,**ST)
    p.chain(L(.012,-.054),np.full(57,.0190),k=.005,**ST); p.chain(L(.006,.056),np.full(57,.0165),k=.005,**ST); p.chain(L(.020,-.030),np.full(57,.0060),k=.003,**ST)
    for i in range(12):
        f=np.radians(i*30+15); c=A((np.sin(f)*(RX_+.020),-np.cos(f)*(RY_+.020),.004)); n=A((np.sin(f)/RX_,-np.cos(f)/RY_,0)); n=n/np.linalg.norm(n); p.tor(tuple(c),n,.0235,.0058,k=.003,**ST)
        if i%3: p.ell(tuple(c),(.0170,.0170,.0170),k=.003,op=1,mat=EMBER)
        else: p.ell(tuple(c-n*.006),(.0180,.0180,.0180),k=.002,**BZ)
    return p
def cut_crown(p): f=np.degrees(np.arctan2(p[:,0]/RX_,-p[:,1]/RY_)); j=jag(p,.016,7.); return np.minimum((f-24)*.0048+j,(60-f)*.0048+1.2*j).astype(F)*.8     # a piece of it is gone over his left eye
def tine():                                                                  # a stone ray: a tall lancet with a blind arch cut in it, worn at the edges
    p=LP(); H=.42; t=lin(16); w=ip(t,[0,.10,.50,.74,.90,1],[.040,.036,.034,.026,.012,.0015])
    for q in (-1,-.6,-.2,.2,.6,1): p.chain(np.stack([q*w,0*t,t*H],1),ip(t,[0,.8,1],[.0165,.0130,.0030])*(1-.25*abs(q)),k=.006,**ST)
    for y in (1,-1): p.chain(crv([(0,y*.019,.075),(0,y*.0185,.20),(0,y*.016,.305)],7),ip(lin(7),[0,.7,1],[.0165,.0150,.0040]),k=.004,op=1,mat=BONE)
    for x in (1,-1): p.chain(crv([(x*.030,0,.270),(x*.050,0,.288),(x*.052,0,.318)],7),ip(lin(7),[0,.6,1],[.0120,.0100,.0040]),k=.006,**ST)
    p.ell((0,0,0),(.052,.032,.018),k=.008,**ST); p.ell((0,0,.026),(.046,.027,.008),k=.004,**ST); return p
def cut_tine1(p): return ((p[:,2]-.165-.9*p[:,0]+jag(p,.018,9.))*.8).astype(F)
def pipe(kind):
    def f():
        p=LP(); L=.80; r=.041; bend=lambda t:A((0,0,t)) if kind==0 else A(((max(t-.46,0)*.62),max(t-.46,0)*.20,t-max(t-.46,0)*.22)); z=np.r_[.165,np.linspace(.23,L,16)]
        p.chain(A([(0,0,-.01),(0,0,.02),(0,0,.150),(0,0,.168)]),[.0135,.0145,.0400,.0410],k=.004,**BZ); fl=np.ones(len(z)) if kind==0 else 1-.42*np.exp(-((z-.48)/.045)**2); p.chain(A([bend(t) for t in z]),r*fl,k=.004,**BZ)
        c=bend(.158); p.tor(tuple(c),(0,0,1.),r,.0055,k=.002,**BZ); z1=L-.10; p.chain(A([bend(z1),bend(L)]),[r+.0045]*2,k=.001,**BZ)
        p.box((0,-.048,.270),(.034,.0145,.060),.002,k=.003,op=1,mat=GOLD); p.box((0,-.044,.192),(.029,.022,.0170),.002,k=.003,op=1,mat=EMBER); p.chain(A([(-.029,-.034,.213),(0,-.036,.2135),(.029,-.034,.213)]),[.0040,.0045,.0040],k=.002,**BZ)      # flattened lip, and the slot the wind comes out of
        p.chain(crv([(-.031,-.033,.215),(-.024,-.035,.285),(0,-.036,.330),(.024,-.035,.285),(.031,-.033,.215)],13),np.full(13,.0034),k=.002,**BZ)
        for x in (1,-1): p.box((x*.034,-.040,.192),(.0030,.016,.030),.0012,k=.002,**BZ)
        e,d=bend(L),nrm(bend(L)-bend(L-.02)); p.cone(tuple(e-d*.09),tuple(e+d*.06),.0345,.0360,k=.002,op=1,mat=EMBER)
        return p
    return f
def cut_pipe(p): return ((p[:,2]-.795)*1.).astype(F)
def cut_pipe1(p): return ((p[:,2]+.6*p[:,0]-.80+1.6*jag(p,.012,4.))*.75).astype(F)
def chime():                                                                 # pipes that fell, hung at his belt
    p=LP(); p.chain(A([(0,0,z) for z in np.linspace(0,-.5,9)]),np.full(9,.0290),k=.002,**BZ); p.tor((0,0,-.012),(0,0,1.),.0290,.0060,k=.002,**BZ); p.tor((0,0,-.480),(0,0,1.),.0290,.0055,k=.002,**BZ)
    p.cone((0,0,-.40),(0,0,-.58),.0195,.0205,k=.002,op=1,mat=EMBER); p.box((0,-.030,-.33),(.018,.014,.010),.002,k=.002,op=1,mat=EMBER); p.tor((0,0,.030),(0,1.,0),.0140,.0048,k=.002,**BZ); p.chain(A([(0,0,.040),(.003,0,.075),(0,0,.12)]),[.0060,.0055,.0060],k=.002,mat=SINEW); return p
def cut_chime(p): return (-.500-p[:,2]).astype(F)
# ---------------------------------------------------------------------------------------------------------- the horn
MO=A((0,-.387,1.994)); F0=nrm((0,-.923,.385)); HP=[(0,.035,1.520),(0,.066,1.610),(0,.056,1.720),(0,-.012,1.822),(0,-.128,1.892),(0,-.276,1.948),tuple(MO)]
def bell(th,v,off=0.,ribs=1.):                                               # th radians from the top, + his left; v root..rim
    th,v=np.broadcast_arrays(np.asarray(th,float),np.asarray(v,float)); P=crv(HP,200); T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True); g=ss(.72,.98,lin(200))[:,None]; T=T*(1-g)+F0*g; T/=np.linalg.norm(T,axis=1,keepdims=True); N=np.stack([0*T[:,0],T[:,2],-T[:,1]],1)
    at=lambda X:np.stack([np.interp(v,lin(200),X[:,i]) for i in range(3)],-1); r=ip(v,[0,.10,.22,.36,.50,.62,.73,.83,.91,.965,1],[.090,.079,.070,.066,.072,.088,.116,.160,.215,.268,.322]); c6=np.cos(6*th); r=r*(1+.050*c6*v**5)+ribs*.0085*ss(.35,.7,v)*np.clip(c6,0,1)**14+.0055*np.sin(th*2+v*7)*v+.004*np.sin(th*5-v*13+1)*v+off
    return at(P)+at(N)*(np.cos(th)*r)[...,None]+A((1.,0,0))*(np.sin(th)*r)[...,None]-at(T)*(.026*(1-c6)*v**6)[...,None]
def tear(th):                                                                # how much of the lip is gone
    d=lambda a,w:np.clip(1-np.abs(np.angle(np.exp(1j*(th-np.radians(a)))))/np.radians(w),0,1); return .230*d(92,15)**.75+.060*d(80,7)+.055*d(-152,8)+.030*d(-28,5)+.012*(1+np.sin(th*23))*.5
THR=crv(HP,200)[108]; THT=nrm(crv(HP,200)[112]-crv(HP,200)[104]); THN=A((0,THT[2],-THT[1]))
def throat():                                                                # the voice: two burning folds and the slit between them
    p=LP(); p.cur='Head'; T=lambda x,n,t:tuple(THR+(A((x,0,0))+THN*n+THT*t)*.80); g=dict(mat=EMBER)
    p.ell(T(0,0,-.045),(.062,.040,.054),k=.01,**g)
    for x in (1,-1): p.chain(crv([T(x*.012,.070,-.01),T(x*.034,.038,.012),T(x*.029,0,.026),T(x*.036,-.036,.012),T(x*.012,-.070,-.01)],11),ip(lin(11),[0,.3,.5,.7,1],[.010,.0175,.0205,.0175,.010]),k=.007,**g); p.chain(crv([T(x*.030,.078,-.02),T(x*.064,.040,.0),T(x*.070,0,.006),T(x*.062,-.042,.0),T(x*.030,-.078,-.02)],11),np.full(11,.0105),k=.007,**g)
    p.chain(crv([T(0,.050,.03),T(0,0,.045),T(0,-.050,.03)],7),[.005,.008,.009,.0095,.009,.008,.005],k=.005,op=1,mat=EMBER); return p
def rim():                                                                   # the rolled lip, its torn edge, the bands on the horn
    p=LP(); p.cur='Head'; th=np.linspace(0,2*np.pi,121); p.chain(bell(th,1-tear(th),-.004),np.full(121,.0080)+.0012*np.sin(th*31),k=.003,**BZ)
    for v,r in ((.045,.0135),(.075,.0095),(.30,.0085),(.325,.0060),(.56,.0070)): q=np.linspace(0,2*np.pi,33); p.chain(bell(q,v,.002,0.),np.full(33,r),k=.003,**BZ)
    return p
LF=((.330,.150),(.215,.150),(.200,.170)); LW=([0,.16,.36,.60,.80,.93,1],[1.,.99,.86,.56,.29,.11,.02]); LJ=([0,.30,.62,.85,1],[1.,1.02,.86,.50,.12])
def leaf(kind):                                                              # where the bell burst: a strip of it, peeled back. hinge at the origin, z out along it, -y its inside
    def f():
        p=LP(); L,Wd=LF[kind]; hw=lambda u:Wd*ip(u,*(LJ if kind==2 else LW)); Y=lambda u,x:(.115 if kind!=2 else .030)*u**2.6-.9*x*x*(1-.4*u); Z=lambda u,x:-.010+u*L-1.35*x*x*(1-u)
        for x in np.linspace(-1,1,33): u=lin(19); X=x*Wd*1.03; p.chain(np.stack([X+0*u,Y(u,X)+.0040*np.sin(X*150)*(1-u),Z(u,X)],1),np.full(19,.0070),k=.007,**BZ)
        for x,r in ((0,.0125),(-.52,.0085),(.52,.0085)): u=np.linspace(0,.97 if x==0 else .70,15); X=x*hw(u); p.chain(np.stack([X,Y(u,X)+.004,Z(u,X)],1),ip(lin(15),[0,.6,1],[r,r*.8,r*.3]),k=.006,**BZ)
        return p
    return f
def cut_leaf(L,Wd,tab,s,a=.016):
    def f(p): u=np.clip((p[:,2]+.010+1.35*p[:,0]**2*.6)/L,0,1); return (np.maximum(np.abs(p[:,0])-Wd*np.interp(u,*tab)+1.0*jag(p*A((1.,2.,1.),F),a,s),(p[:,2]-L*1.03) if L!=.215 else (p[:,2]-.165-.45*p[:,0]+1.5*jag(p,.016,2.)))*.72).astype(F)
    return f
cut_leaf0=cut_leaf(*LF[0],LW,1.); cut_leaf1=cut_leaf(*LF[1],([0,.5,1],[1.,.95,.80]),2.); cut_lip=cut_leaf(*LF[2],LJ,3.,.010)
# ------------------------------------------------------------------------------------------------------- its hands, on his
def fist(x,left=(1,1,1,1)):
    """clenched stone hand: wrist at the origin, -z along the hand, -y the palm side; x + = thumb towards +x"""
    def f():
        p=LP(); T=lambda s,q,d:(x*s,-q,-d); c=lambda pts,r,n=9,k=.010,**o:p.chain(crv([T(*q) for q in pts],n),ip(lin(n),lin(len(r)),r),k=k,**{**ST,**o})
        c([(0,0,-.055),(0,0,-.01),(0,.004,.045)],[.070,.064,.058]); c([(0,0,-.058),(0,0,-.050)],[.078,.078],3,.006)
        for s,d1,r in ((.062,.110,.043),(.022,.118,.045),(-.022,.114,.043),(-.062,.104,.038)): c([(s*.55,.004,.030),(s,.006,.085),(s*1.02,.008,d1)],[r,r,r*.95],5,.020)
        p.ell(T(0,.045,.080),(.070,.040,.050),k=.02,**ST)
        for i,(s,r,d) in enumerate(((.069,.0310,.128),(.023,.0325,.136),(-.023,.0315,.131),(-.066,.0275,.118))):
            K=(s,.012,d); 
            if not left[i]: c([K,(s*1.02,.040,d+.008)],[r,r*.98],5,.006); continue
            c([K,(s*1.02,.060,d+.010),(s*1.02,.096,d+.002)],[r*1.06,r*.97,r*1.04],7,.005); c([(s*1.02,.098,d),(s*1.0,.106,d-.036),(s*.98,.098,d-.068)],[r*1.02,r*.93,r*.95],7,.004); c([(s*.98,.096,d-.068),(s*.97,.070,d-.078)],[r*.93,r*.80],5,.004); p.ell(T(s,.0,d-.004),(r*1.02,r*.95,r*1.02),k=.008,**ST)
        c([(.058,.016,.020),(.098,.040,.050),(.104,.086,.074),(.074,.132,.078),(.022,.140,.076)],[.034,.036,.034,.0310,.0250],15,.006); return p
    return f
def cut_fist_r(p): j=jag(p,.013,6.); return (np.max([-p[:,2]-.150+.75*np.maximum(p[:,0]-.02,0)*1.6+j,np.where(p[:,0]>.040,-p[:,1]-.046+j,-1.),p[:,2]-.060+j],0)*.8).astype(F)     # two fingers and a corner of it are gone
def cut_fist_l(p): return ((p[:,2]-.066+.35*p[:,0]+jag(p,.013,8.))*.85).astype(F)
def ear():                                                                   # the side of its head, on his left shoulder
    p=LP(); c=lambda pts,r,n=13,k=.006,**o:p.chain(crv(pts,n),ip(lin(n),lin(len(r)),r),k=k,**{**ST,**o}); p.ell((.232,.004,1.420),(.092,.140,.108),k=.02,**ST); E=lambda a,b,o=0.:(.318+o,-.022+a,1.408+b)
    p.ell(E(.0,.0,-.004),(.018,.046,.066),k=.012,**ST); c([E(-.030,.006,.012),E(-.036,.044,.020),E(-.004,.070,.026),E(.036,.052,.026),E(.044,.006,.022),E(.022,-.038,.014),E(-.006,-.066,.010),E(-.022,-.052,.006)],[.007,.0110,.0125,.0125,.0115,.0110,.0135,.009],25); c([E(-.012,.030,.012),E(.010,.040,.014),E(.026,.016,.014),E(.012,-.018,.010)],[.005,.008,.0085,.006],11); p.ell(E(-.008,.004,.018),(.014,.013,.020),k=.008,op=1,**ST)
    for i in range(9):                                                       # carved hair, waves combed back over the ear
        u=i/8; a=.35+u*2.5; y0=-.115+.02*np.sin(u*9); c([(.225+.052*np.sin(a)*.8,y0,1.420+.100*np.sin(.35+u*1.2)-.02),(.262+.040*np.cos(u*1.6),-.050+.01*u,1.505-.048*u*u),(.268+.045*np.cos(u*1.5)-.01,.045,1.500-.100*u*u-.01*np.sin(i)),(.235+.05*np.cos(u*1.4),.118,1.462-.140*u*u),(.222,.142,1.440-.150*u)],[.010,.0155,.0160,.0140,.007],19,.0035)
    p.ell((.165,-.005,1.395),(.090,.095,.105),k=.02,op=1,**ST); return p
def cut_ear(p): x,y,z=p.T; j=jag(p,.016,11.); return (np.max([.158-x+j,1.330+.35*np.maximum(y,0)-z+1.2*j,-y-.118+j,y-.120+j],0)*.8).astype(F)
def slab():                                                                  # on the right only a fold of its carved mantle is left
    p=LP(); p.ell((-.222,.010,1.420),(.082,.120,.092),k=.02,**ST)
    for i in range(5): a=-.6+.42*i; p.chain(crv([(-.150,-.02+.05*a,1.512),(-.250,-.02+.105*a,1.500-.02*abs(a)),(-.305,-.012+.135*a,1.430),(-.300,-.010+.135*a,1.340)],11),ip(lin(11),[0,.5,1],[.010,.0170,.0135]),k=.010,**ST)
    p.ell((-.165,.0,1.385),(.092,.092,.105),k=.02,op=1,**ST); return p
def cut_slab(p): x,y,z=p.T; j=jag(p,.016,15.); return (np.max([x+.158+j,1.365-.55*np.maximum(-y,0)-z+1.3*j,-y-.095+j,y-.100+j],0)*.8).astype(F)
LIB={'face_l':(faceprims,(-.18,-.40,1.06),(.27,.02,1.62),.0036,5600),'face_r':(faceprims,(-.27,-.40,1.10),(.02,.02,1.56),.0036,3400),'jaw':(jaw,(-.24,-.36,.66),(.24,.02,1.17),.0034,8200),'cramps':(cramps,(-.20,-.40,1.18),(.06,-.15,1.52),.0026,500),'crown':(crown,(-.36,-.32,-.09),(.36,.32,.09),.0036,4200),
  'tine0':(tine,(-.08,-.06,-.03),(.08,.06,.45),.0028,420),'tine1':(tine,(-.08,-.06,-.03),(.08,.06,.26),.0028,260),'pipe0':(pipe(0),(-.06,-.08,-.03),(.06,.06,.82),.0028,600),'pipe1':(pipe(1),(-.06,-.08,-.03),(.34,.16,.86),.0028,640),'chime':(chime,(-.05,-.05,-.52),(.05,.05,.13),.0026,380),
  'leaf0':(leaf(0),(-.18,-.09,-.06),(.18,.16,.36),.0030,620),'leaf1':(leaf(1),(-.18,-.09,-.06),(.18,.16,.26),.0030,520),'lip':(leaf(2),(-.20,-.09,-.07),(.20,.12,.23),.0030,760),'fist_l':(fist(1),(-.13,-.20,-.20),(.17,.10,.16),.0032,3300),'fist_r':(fist(-1,(1,1,0,0)),(-.17,-.20,-.20),(.13,.10,.16),.0032,2900),'ear':(ear,(.12,-.17,1.27),(.38,.18,1.56),.0032,2900),'slab':(slab,(-.33,-.15,1.28),(-.12,.16,1.55),.0034,1400)}
CUT=dict(fist_l=cut_fist_l,leaf0=cut_leaf0,lip=cut_lip,chime=cut_chime,face_l=cut_fl,face_r=cut_fr,jaw=cut_jaw,crown=cut_crown,tine1=cut_tine1,pipe0=cut_pipe,pipe1=cut_pipe1,leaf1=cut_leaf1,fist_r=cut_fist_r,ear=cut_ear,slab=cut_slab)
# ------------------------------------------------------------------------------------------------------- the cantor
RT=[1.02,.93,.80,.55,.28,.06,.0]; RXs=[.172,.196,.214,.252,.300,.350,.366]; RYs=[.140,.160,.178,.214,.262,.310,.326]
RK={k:float(np.degrees(np.arctan2(J['Cloth_robe_%d_0'%k][0],-(J['Cloth_robe_%d_0'%k][1]+.02)))) for k in range(14)}
def pipes(phi,t,seed,n,amp,top=(.0,.45),w=(.10,.20)):
    r=np.random.default_rng(seed); a=np.radians(phi); o=np.zeros(np.broadcast(phi,t).shape)
    for i in range(n): c=(i+r.uniform(-.32,.32))/n*2*np.pi; q=np.angle(np.exp(1j*(a-c-.16*r.normal()*(t-.5)))); o=o+amp*r.uniform(.55,1.25)*np.exp(-np.abs(q/(r.uniform(*w)*(1+.35*t)))**2.2)*ss(r.uniform(*top)-.12,1.,t+.10)
    return o
def robe_f(phi,z): u=1-np.asarray(z)/1.02; return pipes(phi,u,83,12,.084,w=(.09,.18))-.012*ss(0,1,u)+.005*np.sin(np.asarray(phi)*.17+z*9)
def robe_at(phi,z,out=0.):
    a=np.radians(phi); f=lambda q:np.interp(-np.asarray(z),-A(RT),q); g=robe_f(np.asarray(phi,float),z)+out; return np.stack([np.sin(a)*(f(RXs)+g),-.02-np.cos(a)*(f(RYs)+g),0*g+z],-1)
def between(phi,table):
    ks=sorted(table,key=lambda k:table[k]); ang=A([table[k] for k in ks],float); out={k:0. for k in ks}; p=(np.asarray(phi,float)-ang[0])%360+ang[0]
    for i in range(len(ks)): a0=ang[i]; a1=ang[(i+1)%len(ks)]+(360 if i==len(ks)-1 else 0); m=(p>=a0)&(p<a1); u=(p-a0)/(a1-a0); out[ks[i]]=out[ks[i]]+np.where(m,1-u,0); n_=ks[(i+1)%len(ks)]; out[n_]=out[n_]+np.where(m,u,0)
    return out
def robe_w(phi,z):
    W={}; g=ss(.98,.84,z); W['Hips']=1-g
    for k,q in between(phi,RK).items(): x=np.clip((.507-np.asarray(z))/.30+.5,0,1); W['Cloth_robe_%d_0'%k]=g*q*(1-x); W['Cloth_robe_%d_1'%k]=g*q*x
    return W
def trunk():
    rng=np.random.default_rng(2); p=LP(); d=dict(mat=SINEW); p.cur='UpperChest'; p.ell((0,.012,1.395),(.182,.120,.135),k=.03,**d); p.ell((0,.004,1.475),(.232,.196,.062),k=.03,**d); p.cur='Chest'; p.ell((0,.016,1.245),(.166,.112,.120),k=.05,**d); p.cur='Spine'; p.ell((0,.010,1.115),(.160,.112,.110),k=.05,**d); p.cur='Hips'; p.ell((0,-.006,.990),(.170,.128,.090),k=.05,**d)
    a=np.linspace(0,2*np.pi,33)                                               # rope round and round him; it holds the face on
    for z,t,r in ((1.345,.030,.0105),(1.322,.024,.0095),(1.205,-.034,.0110),(1.180,-.026,.0095),(1.105,.012,.0100)): p.cur=lab(UpperChest=ss(1.24,1.34,z),Chest=ss(1.12,1.22,z)*(1-ss(1.24,1.34,z)),Spine=(1-ss(1.12,1.22,z))); p.chain(np.stack([np.sin(a)*(.184-.10*max(1.25-z,0)),.014-np.cos(a)*.128,z+t*np.sin(a)],1),np.full(33,r),k=.003,**d)
    p.cur='Chest'; p.chain(crv([(0,-.105,1.110),(-.030,-.118,1.21),(-.062,-.128,1.33),(-.066,-.120,1.45)],9),[.036,.040,.034,.030,.034,.032,.028,.030,.024],k=.012,mat=EMBER); p.ell((.0,-.110,1.120),(.075,.030,.040),k=.02,mat=EMBER); p.ell((.120,-.080,1.215),(.050,.034,.042),k=.02,mat=EMBER); return p
def bellows():
    p=LP(); W=lambda z:lab(UpperChest=ss(1.18,1.42,z),Chest=(1-ss(1.18,1.42,z))*ss(1.02,1.20,z),Spine=(1-ss(1.18,1.42,z))*(1-ss(1.02,1.20,z))); n=6; yc=lambda u:.196+.070*np.sin(np.pi*min(u*1.05,1)); L=dict(mat=SINEW)
    for i in range(n+1):
        u=i/n; z=lerp(1.085,1.455,u); s=lerp(.80,1.05,u)+.16*np.sin(np.pi*u); p.cur=W(z); p.box((0,yc(u),z),(.114*s,.072*s,.034),.014,k=.014,**L)
        if i<n:
            zz=z+.5*(1.455-1.085)/n; s=s*(1+.04*np.sin(i*2.3)); p.box((0,yc(u+.06)+.004*np.sin(i*1.9),zz),(.146*s,.098*s,.0100),.009,k=.030,roll=.03*np.sin(i*1.4),**L)
    p.cur='UpperChest'; p.box((0,.206,1.485),(.176,.112,.0150),.006,k=.002,mat=SKIN); p.box((0,.206,1.507),(.150,.092,.0100),.005,k=.002,mat=SKIN); p.cur=W(1.07); p.box((0,.190,1.064),(.118,.082,.0140),.006,k=.002,mat=SKIN)
    for x in (1,-1):
        for u in (-.7,0,.7): p.cur='UpperChest'; p.ell((x*.176,.206+u*.10,1.485),(.009,.009,.009),k=.001,**BZ); p.ell((x*.105,.318,1.485),(.009,.009,.009),k=.001,**BZ)
        p.cur='UpperChest'; q=[(x*.095,.235,1.505),(x*.120,.262,1.575),(x*.215,.262,1.590),(x*.300,.185,1.585),(x*.345,.060,1.578)]; q=crv(q,15); p.chain(q,np.full(15,.0235),k=.006,**BZ); [p.tor(tuple(q[i]),q[i+1]-q[i-1],.0245,.0055,k=.002,**BZ) for i in (2,6,10,13)]
        p.chain(crv([(x*.150,.300,1.478),(x*.166,.310,1.33),(x*.150,.296,1.18),(x*.110,.262,1.062)],11),np.full(11,.0062),k=.002,**L)                         # the cords that pull it
    return p
def collar():
    p=LP(); a=np.linspace(0,2*np.pi,25); L=dict(mat=SINEW); HD='Head'
    for z,y,r,b in ((1.468,.012,.150,'UpperChest'),(1.500,.022,.118,lab(UpperChest=.6,Neck=.4)),(1.526,.030,.108,lab(Neck=.8,Head=.2)),(1.552,.040,.098,lab(Neck=.4,Head=.6)),(1.578,.050,.094,'Head')): p.cur=b; p.ell((0,y,z),(r,r*.96,.024),k=.020,**L)
    for z,y,r,b in ((1.487,.020,.128,'UpperChest'),(1.513,.028,.114,lab(UpperChest=.2,Neck=.8)),(1.541,.036,.104,lab(Neck=.6,Head=.4))): p.cur=b; p.chain(np.stack([np.sin(a)*r,y-np.cos(a)*r*.96,z+.006*np.sin(a*3+z*90)],1),np.full(25,.0085),k=.003,**L)
    return p
def arm_(side):
    def f():
        x=1 if side=='Left' else -1; q=LP(); arm(q,side,.30,1.75 if x>0 else 1.55,rng=np.random.default_rng(7+x)); p=LP(); [(p.p.append(r),p.lab.append(l)) for r,l in zip(q.p,q.lab) if l in (side+'UpperArm',side+'LowerArm')]; a,b,c=[J[side+n] for n in ('UpperArm','LowerArm','Hand')]; p.cur=side+'Hand'; p.cone(tuple(lerp(b,c,.90)),tuple(c+nrm(c-b)*.02),.024,.026,k=.014,mat=SKIN)
        d=c-b; p.cur=side+'LowerArm'
        for t,r in ((.30,.050),(.36,.049)) if x>0 else ((.52,.043),): p.tor(tuple(lerp(b,c,t)),d,r+.003,.0095,k=.002,**BZ)
        p.cur=side+'UpperArm'; d=nrm(b-a); u=nrm(np.cross(d,(0,1.,0))); v=np.cross(d,u); t=lin(60); t0,t1,n=(.42,.84,5) if x<0 else (.60,.86,3); p.chain(a+(b-a)*(t0+(t1-t0)*t)[:,None]+(u*np.cos(t*n*2*np.pi)[:,None]+v*np.sin(t*n*2*np.pi)[:,None])*.0530,np.full(60,.0080),k=.003,mat=SINEW); return p
    return f
def feet():
    p=LP()
    for sd in ('Left','Right'):
        q=LP(); leg(q,sd,.55,1.1,nails=.010); [(p.p.append(r),p.lab.append(l)) for r,l in zip(q.p,q.lab) if l.endswith(('Foot','Toes'))]; c=J[sd+'Foot']; k=J[sd+'LowerLeg']; d=nrm(k-c); p.cur=sd+'LowerLeg'; p.chain(A([c+d*t for t in (-.01,.05,.12,.20,.26)]),[.034,.032,.036,.042,.030],k=.012,mat=SKIN)
        for i in range(7): p.tor(tuple(c+d*(.030+.024*i)+A((0,.0,.0))),d+A((.12*np.sin(i*2.1),.14*np.cos(i*1.7),0)),.0345+.0012*i,.0085,k=.005,mat=SINEW)
    return p
def girdle():
    p=LP(); p.cur='Hips'; a=np.linspace(0,2*np.pi,45); ring=lambda g,z:np.stack([np.sin(a)*(.186+g),-.016-np.cos(a)*(.152+g),1.0+z+.010*np.sin(a*2+1)],1); p.chain(ring(0,.022),np.full(45,.0165),k=.003,mat=SINEW); p.chain(ring(.004,-.008),np.full(45,.0150),k=.003,mat=SINEW); p.chain(ring(.012,-.034),np.full(45,.0095),k=.002,**BZ)
    for f in CH: b=np.radians(f[0]); p.tor((np.sin(b)*.205,-.016-np.cos(b)*.171,.955+.010*np.sin(b*2+1)),(np.cos(b),np.sin(b),0),.0150,.0042,k=.002,**BZ)
    return p
CH=[(44,.96),(55,1.24),(66,1.08),(121,.90),(134,1.18),(-47,.80),(-112,1.06),(-125,1.30),(-138,.96),(-151,1.16),(172,.72)]     # chimes: where round him, how long
PARTS=dict(trunk=(trunk,(-.27,-.22,.88),(.27,.24,1.56),.0040,2400),bellows=(bellows,(-.40,.02,1.02),(.40,.40,1.64),.0036,3900),collar=(collar,(-.19,-.18,1.42),(.19,.22,1.62),.0032,1300),arm_l=(arm_('Left'),(.08,-.32,1.02),(.56,.12,1.54),.0028,2100),arm_r=(arm_('Right'),(-.56,-.32,1.02),(-.08,.12,1.54),.0028,2100),feet=(feet,(-.28,-.26,-.01),(.28,.12,.36),.0030,1500),girdle=(girdle,(-.25,-.23,.92),(.25,.20,1.06),.0030,1600),
  throat=(throat,(-.12,-.24,1.76),(.12,.04,1.98),.0026,1300),rim=(rim,(-.37,-.56,1.50),(.37,.20,2.36),.0036,2500))
WBLEND=dict(trunk=.020,arm_l=.010,arm_r=.010,collar=.012,bellows=.010); WSMOOTH=dict(trunk=6,arm_l=4,arm_r=4,feet=3,collar=5,bellows=4)
def place():
    INST.clear(); FM=turn(-13)*1.12; FC=A((0,-.10,1.29)); FT=A((0,-.012,-.012)); about('face_l',FC,FM,FT,FW); c=A((-.12,-.20,1.33)); R=turn(-3,-6,7); INST.append(('face_r',FM@R,FC+FM@(c-R@c+A((-.016,-.010,-.020))-FC)+FT,FW)); about('jaw',(0,-.12,1.10),turn(-6)*1.10,(0,-.014,-.020),JW); about('cramps',FC,FM,FT+A((-.004,-.004,-.004)),FW); put('crown',CC_,CR,UC)
    for f,l,s in ((-14,'tine1',.86),(-44,'tine1',1.02),(76,'tine0',.92),(-76,'tine0',1.05),(150,'tine0',1.18),(-150,'tine1',1.10),(180,'tine0',1.32),(-165,'tine0',.84),(165,'tine1',.80)):
        a=np.radians(f); o=A((np.sin(a),-np.cos(a),0)); put(l,cr(f,.0,.058),CR@rot(o*1.+A((0,0,-.22)),o*.24+A((.03*np.sin(f),0,1.))),UC,s)
    for f,l,s,L,tl in ((90,'pipe0',.90,.86,.34),(104,'pipe0',1.05,1.02,.32),(119,'pipe0',1.22,1.02,.30),(135,'pipe0',1.05,.92,.30),(-90,'pipe0',.86,.62,.34),(-103,'pipe1',1.08,.88,.30),(-119,'pipe0',1.15,.74,.32),(-134,'pipe0',.96,1.08,.28)):
        a=np.radians(f); o=A((np.sin(a),-np.cos(a),0)); o2=nrm(o+A((0,.10,0))); put(l,cr(f,.036,.018),CR@rot(o*1.+A((0,0,-tl)),o2*tl+A((0,0,1.))),UC,s,L)
    c=MO
    for k in range(6):
        h=J['Prop_petal_%d'%k]; rd=nrm(h-c); t=np.radians((34,-16,4,48,-10,-24)[k]); put(('leaf0','leaf0','leaf1','lip','leaf0','leaf0')[k],c+rd*.312+F0*.002,rot(F0*np.cos(t)-rd*np.sin(t),rd*np.cos(t)+F0*np.sin(t)),{'Prop_petal_%d'%k:1.},(1.10,.82,1.02,1.,.78,.98)[k])
    for (sd,l,x) in (('Left','fist_l',1),('Right','fist_r',-1)):
        W=J[sd+'Hand']; m=J[sd+'MiddleProximal']; d=nrm(m-W); pal=np.cross(d,J[sd+'IndexProximal']-J[sd+'LittleProximal']); pal=nrm(pal)*(-1 if np.dot(pal,(-x,0,-1))<0 else 1); th=nrm(J[sd+'IndexProximal']-J[sd+'LittleProximal']); R=rot(pal,-d); R=R if np.dot(R[:,0]*x,th)>0 else R; put(l,W+d*.012,R,{sd+'Hand':1.},1.06 if x>0 else 1.)
    put('ear',(0,0,0),np.eye(3),dict(LeftShoulder=.5,LeftUpperArm=.5)); put('slab',(0,0,0),np.eye(3),dict(RightShoulder=.5,RightUpperArm=.5)); rng=np.random.default_rng(5)
    for f,L in CH:
        b=np.radians(f); bk=abs(f)>75; o=A((np.sin(b),-np.cos(b),0)); top=A((np.sin(b)*(.224+.030*bk),-.016-np.cos(b)*(.190+.030*bk),.850)); z1=.85-.50*L; q=robe_at(f,max(z1,.05),.075+.045*bk); d=nrm(top-q); k=min(RK,key=lambda k:abs((RK[k]-f+180)%360-180)); put('chime',top,rot(o+rng.normal(0,.25,3),d),{'Cloth_robe_%d_0'%k:1.},rng.uniform(.92,1.12),L)
# ------------------------------------------------------------------------------------------------------- robe, horn
SHEETS=[]
def hem(u,seed,deep=.14,fine=.035):
    r=np.random.default_rng(seed); x=np.linspace(0,1,2049); y=np.zeros(2049)
    for f,a in ((9,.5),(23,.35),(61,.22)): y+=a*np.interp(x*f,np.arange(f+2),r.uniform(0,1,f+2))
    for _ in range(9): c,w,d=r.uniform(0,1),r.uniform(.004,.020),r.uniform(.4,1.1); y+=d*np.clip(1-np.abs(x-c)/w,0,1)
    return np.interp(u,x,y*deep/1.4)+fine*np.interp(u*173,np.arange(400),r.uniform(0,1,400))
def sheet2(name,P,W,uv,th=.006,seam=False,inner=0,flip=False): SHEETS.append(dict(name=name,P=P,W=W,uv=uv,th=th,seam=seam,inner=inner,flip=flip))
def cloth():
    SHEETS.clear(); U,T=np.meshgrid(lin(109),lin(14)); phi=U*360-180; e=hem(U,14,.15,.012)+.16*np.exp(-((phi-28)/16)**2)+.20*np.exp(-np.abs((phi+74)/5.))+.16*np.exp(-np.abs((phi-131)/4.))+.12*np.exp(-np.abs((phi+150)/6.)); t=T*(1-e*ss(.3,1.,T)); z=np.interp(t,[0,1],[1.015,.012]); sheet2('robe',robe_at(phi,z),robe_w(phi,z),(.004,.396,.31,1.),th=.008,seam=True,inner=9)
    U,T=np.meshgrid(lin(57),lin(9)); phi=62+U*(300-62); e=hem(U,33,.34,.06)+.22*np.exp(-((phi-200)/14)**2); z=1.012-.50*T*(1-e*ss(.2,1.,T)); n=robe_f(phi,z); P=robe_at(phi,z,.020+.030*T+.35*(.05-n)*ss(0,.5,T)); sheet2('skirt',P,robe_w(phi,z),(.004,.396,.0,.30),th=.009,inner=0)
    U,T=np.meshgrid(lin(73),lin(17)**.85); th=U*2*np.pi-np.pi; v=T*(1-tear(th)*ss(.45,1.,T)); P=bell(th,v); hd=dict(Head=1.+0*v); sheet2('horn',P,hd,(.404,.664),seam=True,inner=-1)
    Pi=bell(th,.40+.60*v,-.011); g=ss(.8,1,v)[...,None]; vv=lerp(.40,1-tear(th),T); Pi=bell(th,vv,-.011*(1-ss(.85,1.,vv)))+F0*(.013*ss(.62,.92,vv))[...,None]; sheet2('bell',Pi,hd,(.672,.996),seam=True,inner=-1,flip=True)
place(); cloth(); HAIR=[]

# ----------------------------------------------------------------------------------------------------- the surfaces
DS=2.3
DENS=dict(face_l=1.25,face_r=1.25,jaw=1.15,crown=1.0,cramps=.9,tine0=1.0,tine1=.8,pipe0=.95,pipe1=.8,chime=.9,leaf0=.95,leaf1=.85,lip=.95,fist_l=1.05,fist_r=1.05,ear=1.,slab=.8,trunk=.45,bellows=.75,collar=.6,arm_l=.85,arm_r=.85,feet=.6,girdle=.7,throat=1.6,rim=.7)
col=lambda *c:np.array(c,F)[None]; mix=lambda a,b,t:a*(1-t)+b*t
def hsh(a,b,s=0.): q=np.sin(a*127.1+b*311.7+s*74.7)*43758.5453; return q-np.floor(q)
def glyph(x,fy,seed=0.):
    """a line of the edicts: x in letters, fy 0..1 up the line -> 0..1"""
    i=np.floor(x); fx=x-i; H=lambda k:hsh(i,k*1.7,seed); o=np.zeros_like(fx); st=lambda d,w:ss(w,w*.45,np.abs(d)); o=np.maximum(st(fx-.24,.085)*(H(1)<.85),st(fx-.72,.085)*(H(2)<.75))
    for k,c in ((3,.20),(4,.50),(5,.80)): o=np.maximum(o,st(fy-c-.08*(H(k+9)-.5),.070)*(H(k)<.52)*(fx>.18)*(fx<.80))
    o=np.maximum(o,st((fy-.5)-(fx-.48)*(1.5 if seed%2 else -1.5),.10)*(H(6)<.34)*(fx>.16)*(fx<.80)); return (o*ss(.08,.13,fy)*ss(.92,.87,fy)*(H(7)<.88)).astype(F)
def letters(name,p):                                                      # where the words are cut
    if name!='crown': return np.zeros(len(p),F)
    f=np.degrees(np.arctan2(p[:,0]/RX_,-p[:,1]/RY_)); r=np.hypot(p[:,0]/RX_,p[:,1]/RY_); s=(f+360)%30; return glyph(f/6.3+100.,(p[:,2]+.024)/.056,3.)*(r>1.045)*(np.abs(s-15)>6.5)
def blocks(name,p):                                                       # -> joint 0..1, a number per block
    if name[:4]=='tine' or name in('cramps','chime') or name not in('face_l','face_r','jaw','crown','ear','slab'): return np.zeros(len(p),F),np.full(len(p),.5,F)
    x,y,z=p.T; wob=(noise(p,38,4.,2)-.5)*.006; g=lambda d:ss(.0030,.0009,np.abs(d))*(.30+.70*ss(.38,.56,noise(p,13,9.,3)))
    if name=='crown': f=(np.degrees(np.arctan2(x/RX_,-y/RY_))+360)/30.; i=np.round(f); return g((f-i)*.147+wob).astype(F),hsh(np.floor(f),3.,1.).astype(F)
    H=.092; Lx=.150; q=(z+.031+wob)/H; r=np.floor(q); s=np.where(np.abs(gn_x(p,name))>.5,y,x); u=(s+wob)/Lx+hsh(r,1.,2.)*1.; c=np.floor(u); d1=np.abs(q-np.round(q))*H; d2=np.abs(u-np.round(u))*Lx; k=ss(1.015,1.045,z) if name=='jaw' else 1.; return (np.maximum(g(d1),g(d2))*k).astype(F),(.5+(hsh(r,c,5.)-.5)*k).astype(F)        # the beard is one stone
def gn_x(p,name): x,y=p[:,0],p[:,1]; return np.where(y>-.12,1.,0.) if name in('face_l','face_r','jaw') else 0*x
def height(name,pc,p,w,gn):
    """relief in metres and the masks the paint reads. slots: 0 hide or wood, 1 leather and rope, 2 stone, 3 ember, 4 bronze"""
    a=(lic(p,pc.vol,60*DS,3.1,.0060/DS,11)-.5)/.105; fib=(lic(p,pc.vol,150*DS,9.2,.0024/DS,9)-.5)/.105; lump=noise(p,30*DS,5.5,3)-.5; big=noise(p,16,1.7,3)-.5; fur=ss(.02,.5,np.abs(a))
    ck=np.abs(noise(p,7*DS,8.8,4)-.5); ck=(1-ss(.002,.012,ck))*ss(.48,.58,noise(p,4*DS,3.9,2)); pit=(1-ss(.10,.40,worley(p,62*DS,2.2)[0]))*ss(.44,.60,noise(p,10*DS,4.4,2)); wr=1-ss(.0,.07,np.abs(noise(p,26*DS,2.7,3)-.5)); tool=np.sin((p[:,0]*.55+p[:,2]*.8+p[:,1]*.3)*1050+7*noise(p,17,3.,2))*ss(.46,.60,noise(p,11,6.,2))
    dent=ss(.0,.55,worley(p,34,7.1)[0]); ct=ss(.007,.002,np.abs(pc.f.cut(p))) if pc.f.cut else 0*a; fr=noise(p,75,8.,3)-.5; tl=letters(name,p); jo,bn_=blocks(name,p); jo=jo*(1-ct); chip=jo*ss(.45,.65,noise(p,52,1.9,2))
    hs=.0010*lump+.00045*fib-.0008*wr*ss(.40,.60,noise(p,5*DS,4.4,3)); hr=.0007*fib+.0018*lump+.0010*(fur-1); hb=-.0021*ck-.0013*pit+.0018*lump+.0032*big+.00016*tool*(1-ct)+.0055*fr*ct-.0024*tl-.0034*jo-.0030*chip+.0022*(bn_-.5); hg=.0012*dent+.0006*lump-.0005*pit+.00012*fib
    return w[:,0]*hs+w[:,1]*hr+w[:,2]*hb+w[:,3]*.0018*lump+w[:,4]*hg,dict(fur=fur,fib=fib,lump=lump,crack=ck,pit=pit,wrinkle=wr,tl=tl,big=big,tool=tool,dent=dent,joint=jo,block=bn_)
EM,HOT=col(1.,.40,.065),col(1.,.70,.26)
VOICE=crv([(0,-.115,1.105),(-.030,-.125,1.21),(-.062,-.130,1.33),(-.070,-.125,1.46)],24); VOICE=np.r_[VOICE,crv([(.10,-.09,1.20),(.125,-.085,1.23)],5)]                          # the wind on its way up to the horn: seen in the mouth and through the crack
def from_inside(P,N,r,k):
    d=VOICE[None].astype(F)-P[:,None]; l=np.linalg.norm(d,axis=2); i=l.argmin(1); q=d[np.arange(len(P)),i]; l=l[np.arange(len(P)),i]; f=np.clip((q/(l[:,None]+1e-6)*N).sum(1)*.8+.2,0,1); return k*np.exp(-(np.maximum(l-.06,0)/r)**1.4)*f
def bronze(p,n1,n2,n3,cav,edge,streak,polish=1.):
    b=mix(col(.075,.042,.022),col(.33,.185,.080),ss(.28,.70,n1*.55+n2*.45)); b=mix(b,col(.74,.48,.21),(edge*polish).clip(0,1)); v=(ss(.50,.66,n3+.22*(n2-.5))*.70+(1-cav)*.75+streak*.45).clip(0,1)*(1-.85*edge); v=v*ss(.30,.52,n1*.6+n3*.4); b=mix(b,mix(col(.045,.115,.098),col(.165,.335,.275),n2),v*.86); return b,(.34+.26*n2+.34*v-.10*edge),(.88*(1-.80*v))
def paint(name,p,m,w,gn,av):
    M,t_=XF.get(name,(np.eye(3),np.zeros(3))); P=(p@M.T+t_).astype(F); Rm=M/np.cbrt(np.linalg.det(M)); N=(gn@Rm.T).astype(F); N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9; W_=[w[:,i:i+1] for i in range(5)]; e=np.zeros((len(p),3),F)
    fib=np.clip(m['fib']*.5+.5,0,1)[:,None]; n1=noise(p,8,1.1,4)[:,None]; n2=noise(p,55,6.1,3)[:,None]; n3=noise(p,15,2.4,4)[:,None]; ck,pt,ct=m['crack'][:,None],m['pit'][:,None],m['cut'][:,None]; edge=(ss(.12,.55,m['edge'])*ss(.30,.62,n2[:,0]*.6+n3[:,0]*.4))[:,None]; cav=ss(.20,.80,av)[:,None]; up=np.clip(N[:,2:3],0,1); streak=(ss(.50,.70,noise(P*A((1,1,.09),F),30,3.,3))*(1-up[:,0]))[:,None]
    st=mix(col(.060,.060,.074),col(.245,.248,.262),ss(.30,.70,n1*.55+n2*.20+.25*n3))*(.86+.28*n2)*(.72+.56*m['block'][:,None]); st=mix(st,col(.33,.33,.33),up*.35); st=mix(st,col(.026,.024,.032),streak*.80); st=mix(st,col(.37,.345,.315)*(.80+.4*n2),ct*.60); st=mix(st,col(.46,.445,.42),edge*.45); st=mix(st,col(.020,.018,.024),m['joint'][:,None]*.88)
    li=(ss(.60,.70,noise(p,12,8.4,4))*ss(.35,.55,noise(p,70,3.3,2)))[:,None]; st=mix(st,mix(col(.215,.150,.045),col(.135,.155,.105),ss(.4,.6,n1)),li*.60*(1-ct)); st=mix(st,col(.030,.022,.028),(ck*.85+pt*.45).clip(0,1)); st=mix(st,col(.022,.019,.026),(1-cav)*.88); rs=.78+.14*n2-.10*edge; ms=0*n1
    # gold leaf, where hands did not reach
    g=np.zeros(len(p),F); x,y,z=p.T
    if name in('face_l','face_r'): g=np.maximum((((np.abs(x)-.094)/.064)**2+((z-1.324)/.034)**2<1)*(y<-.19),(np.abs(x)<.088)*(z<1.162)*(z>1.128-.1*np.abs(x))*(y<-.235)*1.)
    if name=='jaw': g=((np.abs(x)<.086)*(z<1.105)*(z>1.052+.25*np.abs(x))*(y<-.236)).astype(F)
    if name=='crown': g=np.maximum(np.maximum((z>.044),(z<-.044))*1.,m['tl'])
    if name[:4]=='tine': g=((np.abs(y)<.0145)*(np.abs(x)<.0175)*(z>.06)*(z<.32)).astype(F)
    fl=ss(.47,.56,noise(p,24,4.2,3)*.6+noise(p,95,2.2,2)*.4); g=(g*fl*(1-.8*ct[:,0]))[:,None]; st=mix(st,mix(col(.46,.25,.060),col(.86,.57,.185),n2),g*.92); rs=mix(rs,.36+.2*n2,g); ms=g*.85
    bz,rb,mb=bronze(p,n1,n2,n3,cav,edge,streak,.95 if name in('rim','cramps') else .75)
    if name=='cramps': bz=mix(bz*.35,col(.13,.052,.022),ss(.40,.62,n3)*.8); rb=.62+.2*n2; mb=mb*.6
    hide=mix(col(.034,.020,.015),col(.150,.090,.058),ss(.15,1.,fib)*.55+.45*n2)*(.7+.6*n1)*(.45+.55*m['fur'][:,None]); hide=mix(hide,col(.26,.185,.125),edge*.55)
    if name=='trunk': hide=hide*.62
    if name=='bellows': hide=mix(hide,col(.20,.135,.090)*(.7+.6*n2),edge*.6)
    sk=mix(col(.090,.070,.064),col(.315,.255,.215),ss(.30,.68,n1))*(.80+.36*n2); sk=mix(sk,col(.120,.052,.048),ss(.50,.68,n3)*.55); sk=mix(sk,col(.040,.026,.024),m['wrinkle'][:,None]*.45); r0=.70+.14*n2
    if name=='bellows': sk=mix(col(.050,.028,.017),col(.185,.110,.062),ss(.0,1.,fib)*.6+.4*n1); sk=mix(sk,col(.30,.20,.125),edge*.5); r0=.62+.2*n2            # its boards
    if name=='jaw': sk=mix(col(.20,.155,.135),col(.50,.42,.365),n1*.6+n2*.4)
    if name=='feet': sk=mix(sk*.6,col(.085,.066,.050),ss(.12,.02,P[:,2])[:,None]*.6)
    hole=col(.010,.008,.009)*np.ones((len(p),1),F); a=W_[0]*sk+W_[1]*hide+W_[2]*st+W_[3]*hole+W_[4]*bz; r=W_[0]*r0+W_[1]*(.80-.12*fib)+W_[2]*rs+W_[3]*.8+W_[4]*rb; me=W_[2]*ms+W_[4]*mb
    a=a*(.30+.70*cav); a=mix(a,a*col(.80,.62,.66),(1-cav)*.5)
    if name=='throat':
        d=P-THR.astype(F); X=d[:,0]; Yn=d@THN.astype(F); T=d@THT.astype(F); v=noise(p*A((1,1,1),F),60,2.,3); slit=np.exp(-(np.abs(X)/.0100)**1.6)*ss(.068,.036,np.abs(Yn)); k=.10+.95*slit+.42*np.exp(-(np.abs(X)/.024)**2)*ss(.35,.65,v)+.22*ss(.52,.66,v); k=k*ss(-.07,-.01,T); a=mix(col(.10,.030,.012),col(.36,.13,.045),n2)*.8; e+=mix(EM,HOT,ss(.55,1.05,k)[:,None])*k[:,None].clip(0,1); r=0*r+.42; me=me*0
    if name=='trunk': k=W_[3][:,0]*(.12+.62*ss(.46,.80,noise(p,30,2.,3)*1.2)); e+=mix(EM,HOT,ss(.5,1.,k)[:,None])*k[:,None]
    if name in('face_l','face_r','jaw','cramps','trunk'): g=from_inside(P,N,.040,.62)*(1-W_[3][:,0]); e+=EM*(a*1.5+.015)*g[:,None]*2.
    if name[:4]=='pipe': k=W_[3][:,0]*(p[:,2]<.25)*(.42+.3*n2[:,0]); e+=EM*k[:,None]
    return a,r.ravel(),me.ravel(),e
# ---- robe and horn: painted at their place on it; U across the piece, V down it (the horn: root to rim)
RB=(.795,.865)
def cloth_h(name,p,U,V):
    if name in('horn','bell'):
        d=ss(.0,.55,worley(p,24,7.1)[0]); f1=noise(p,14,1.6,3)-.5; fine=noise(p,230,5.,2)-.5; pit=(1-ss(.10,.40,worley(p,130,2.2)[0]))*ss(.45,.60,noise(p,20,4.4,2)); tl=np.zeros(len(p),F)
        for i,(v0,v1,n) in enumerate(((.46,.56,30),(.62,.70,44),(.77,.835,60)) if name=='bell' else ((.70,.755,40),)): tl=np.maximum(tl,glyph(U*n,(v1-V)/(v1-v0),i+1.)); tl=np.maximum(tl,.8*(np.minimum(np.abs(V-v0+.010),np.abs(V-v1-.010))<.0022))
        return .0024*d+.0040*f1+.00025*fine-.0006*pit-.0016*tl,dict(f1=f1,fine=fine,tl=tl.astype(F),pit=pit)
    f1=noise(p*A((1,1,.30),F),13,1.6,3)-.5; f2=1-ss(0,.05,np.abs(noise(p*A((1,1,.55),F),9,6.6,3)-.5)); fine=noise(p,330,5.,2)-.5; pil=noise(p,120,2.,3)-.5; we=np.sin(p[:,2]*2500)*np.sin((p[:,0]+p[:,1])*2500); k=1.1 if name=='skirt' else 1.
    tl=glyph(U*46,(RB[1]-V)/(RB[1]-RB[0]),2.)*ss(.58,.46,noise(p,8,4.,3)+.10*(noise(p,60,1.,2)-.5)) if name=='robe' else np.zeros(len(p),F)
    if name=='skirt': f1=f1+.5*(noise(p,40,8.,3)-.5)
    return .0050*k*f1+.0024*k*f2+.0006*pil+.0005*fine+.0002*we+.0009*tl,dict(f1=f1,fine=fine,crease=f2,pil=pil,we=we,tl=tl)
def cloth_paint(name,p,U,V,m,gn,av):
    n1=noise(p,5.5,1.1,4)[:,None]; n2=noise(p,48,6.1,3)[:,None]; n3=noise(p,11,2.4,4)[:,None]; V_,U_=V[:,None],U[:,None]; cav=ss(.12,.85,av)[:,None]; e=np.zeros((len(p),3),F); tl=m['tl'][:,None]
    if name in('horn','bell'):
        th=U*2*np.pi-np.pi; rib=(np.clip(np.cos(6*th),0,1)**10*ss(.35,.7,V))[:,None]; streak=ss(.50,.70,noise(np.stack([th*3.,V*.9,0*V],-1).astype(F),3.4,3.,3))[:,None]; ed=np.maximum(ss(.965,1.,V_)*.8,rib*.75)*ss(.30,.6,n2); b,r,me=bronze(p,n1,n2,n3,cav,ed*(name=='horn')+.35*ed*(name=='bell'),streak*(name=='horn'),.85); b=mix(b,col(.030,.022,.018),tl*.75)
        if name=='bell':
            b=mix(b,mix(col(.060,.030,.016),col(.30,.155,.060),n2),.55); soot=ss(.75,.05,V_+.35*(n3-.5)); b=mix(b,col(.020,.012,.010),soot*.70); r=mix(r,.62,soot*.6); k=.36*np.exp(-(np.clip(V,0,1)/.24)**1.25)*(.75+.5*n2[:,0])+tl[:,0]*.62*np.exp(-(V/.62)**2.)*ss(.30,.60,n3[:,0]+.15); e+=EM*k[:,None]
        a=b*(.34+.66*cav); return a,r.ravel(),me.ravel(),e
    th=(1.+.14*m['we']+.40*m['fine']+.30*m['pil'])[:,None]; cr=m['crease'][:,None]; ph=(62+U*238) if name=='skirt' else U*360-180; fo=ss(-.012,.085,robe_f(ph,np.clip(1.015*(1-V) if name=='robe' else 1.012-.5*V,0,1.015)))[:,None]; r=.93+0*n1; met=0*n1
    if name=='robe':
        a=mix(col(.012,.014,.021),col(.070,.077,.102),ss(.25,.75,n1)*.45+fo*.55); a=mix(a,col(.115,.110,.112),ss(.55,.95,fo)*ss(.42,.65,n3)*.38); a=mix(a,col(.33,.215,.085),tl*.72); a=mix(a,col(.140,.108,.078)*(.7+.6*n2),ss(.82,1.02,V_+.20*(n1-.5))*.72); a=mix(a,col(.040,.055,.048),ss(.60,.74,n3)*ss(.5,.9,V_)*.45)
    else: a=mix(col(.030,.019,.015),col(.150,.092,.058),ss(.25,.75,n1)*.5+fo*.5); a=mix(a,col(.055,.110,.092),ss(.60,.72,noise(p*A((1,1,.25),F),16,7.,3))[:,None]*.45); a=mix(a,col(.24,.165,.110),ss(.80,1.,V_)*ss(.4,.6,n2)*.6); r=.82+0*n1       # green has run down it from the bronze
    a=a*th*(1-.22*cr*(1-fo)); a=a*(.26+.74*cav); return a,r.ravel(),met.ravel(),e
