"""The Ascended Warden: Hierarch Aurel never went through the door of the sky; he wears it. Its two leaves are torn open behind him like wings, the frame stands on his back on chains, the light of it fills the arch
behind his head with the faces and hands of those who went through pressed against it, and the gap runs on down through him: the mask is cracked, the breast stands ajar behind a keyhole, the robe is parted, and his dead
feet hang over the light. His left leaf still shows the Stair with the faithful climbing it; the right one is broken off.
PARTS one-off sculpts (SDF), LIB sculpts placed by INST (the leaves, the bells), SHEETS cloth."""
from anatomy import *
from rig import pose
NAME='ascended_warden'; FOOT=.27; GOLD=DARK; LIGHT=EMBER; CLOTH=SINEW
def nrm(v): v=A(v,float); return v/(np.linalg.norm(v)+1e-12)
def rot(face,up): f=nrm(face); z=A(up,float); z=nrm(z-f*np.dot(z,f)); y=-f; return np.stack([np.cross(y,z),y,z],1)
WT={}; INST=[]; HAIR=[]; ix_={n:i for i,n in enumerate(names)}; IDLE=pose('idle',.3)
def lab(**w): k='|'.join('%s=%.3f'%q for q in sorted(w.items()) if q[1]>.004); WT[k]={n:v for n,v in w.items() if v>.004}; return k
def put(lib,at,R,s,w): INST.append((lib,np.asarray(R,float)*s,A(at,float),w))
def rest(P,W):                                                          # a point designed in the idle pose -> the rest pose, for these weights
    sh=P.shape[:-1]; q=P.reshape(-1,3); M=np.zeros((len(q),4,4)); s=np.zeros(len(q))
    for k,x in W.items(): x=np.broadcast_to(x,sh).ravel(); M+=x[:,None,None]*IDLE[ix_[k]]; s+=x
    M/=s[:,None,None]; return np.einsum('nij,nj->ni',np.linalg.inv(M),np.c_[q,np.ones(len(q))])[:,:3].reshape(P.shape)
def posed(n,o=(0,0,0)): return (IDLE[ix_[n]]@np.r_[J[n]+A(o,float),1])[:3]
G_=dict(mat=GOLD); C_=dict(mat=CLOTH); L_=dict(mat=LIGHT); B0=dict(mat=BONE)
HO=J['Head']+A((0,.004,.004)); SUN=J['Prop_halo'].copy()
# ------------------------------------------------------------------------------------------------- the head
MS=1.13; MO=HO+A((0,-.010,.004)); MT=lambda *q:MO+A(q,float)*MS; EYEV=MT(-.0330,-.0600,.0430)
def mask():
    """a calm gold face, longer than a man's; the right eye is broken out of it"""
    p=LP(); p.cur='Head'; e=lambda c,r,k=.014,op=0,mat=GOLD,**q:p.ell(MT(*c),tuple(MS*x for x in r),k=k*MS,op=op,mat=mat,**q); c=lambda pts,r,k=.010,mat=GOLD,n=11,op=0:p.chain(crv([MT(*q) for q in pts],n),MS*np.interp(np.linspace(0,1,n),np.linspace(0,1,len(r)),r),k=k*MS,mat=mat,op=op)
    e((0,-.036,.078),(.0610,.0560,.0640),.02); e((0,-.034,.024),(.0540,.0540,.0600),.03); e((0,-.050,-.034),(.0330,.0380,.0400),.028); e((0,-.0800,-.0560),(.0135,.0110,.0120),.018)         # brow, cheeks, jaw, chin
    for x in (1,-1):
        e((x*.0310,-.0820,.0400),(.0215,.0130,.0150),.014,1); e((x*.0400,-.0700,.0060),(.0190,.0170,.0170),.022)                                                               # socket, cheekbone
        c([(x*.0580,-.0560,.0580),(x*.0420,-.0790,.0665),(x*.0200,-.0895,.0610),(x*.0080,-.0940,.0480)],[.0035,.0050,.0052,.0048],.006)                                      # brow line running into the nose
        e((x*.0312,-.0735,.0385),(.0185,.0130,.0125),.004); c([(x*.0140,-.0835,.0345),(x*.0230,-.0868,.0305),(x*.0330,-.0862,.0290),(x*.0480,-.0745,.0335)],[.0010,.0021,.0021,.0010],.0012,LIGHT,11,1)   # the lid shut, light under it
        c([(x*.0150,-.0800,.0510),(x*.0310,-.0860,.0535),(x*.0490,-.0720,.0470)],[.0014,.0022,.0014],.004)
        c([(x*.0150,-.0880,.0060),(x*.0270,-.0840,-.0130),(x*.0270,-.0760,-.0330)],[.0022,.0030,.0020],.012)
        e((x*.0085,-.0960,.0040),(.0070,.0085,.0060),.007); e((x*.0055,-.1010,-.0010),(.0032,.0050,.0030),.002,1,BONE)
    c([(0,-.0905,.0520),(0,-.0985,.0300),(0,-.1080,.0080)],[.0062,.0058,.0072],.009)
    c([(.0180,-.0830,-.0265),(.0080,-.0925,-.0225),(0,-.0935,-.0240),(-.0080,-.0925,-.0225),(-.0180,-.0830,-.0265)],[.0016,.0038,.0036,.0038,.0016],.005); c([(.0150,-.0835,-.0315),(0,-.0935,-.0345),(-.0150,-.0835,-.0315)],[.0020,.0050,.0020],.005); c([(.0190,-.0850,-.0275),(0,-.0985,-.0280),(-.0190,-.0850,-.0275)],[.0010,.0014,.0010],.002,BONE,11,1)
    # broken: the eye and cheek of the right side are gone, the crack runs from crown to chin
    for (q,r) in (((-.0340,-.0850,.0440),(.0220,.0330,.0190)),((-.0460,-.0700,.0290),(.0190,.0330,.0190)),((-.0350,-.0800,.0170),(.0110,.0300,.0170)),((-.0540,-.0600,.0550),(.0170,.0300,.0160))): e(q,r,.0025,1,BONE)
    p.ell(tuple(EYEV),(.0098,)*3,k=.001,mat=LIGHT)
    crk=[(.0030,-.0700,.138),(-.0060,-.0900,.112),(.0040,-.0960,.092),(-.0110,-.0940,.072),(-.0170,-.0880,.060)]; c(crk,[.0044,.0038,.0032,.0040,.0050],.0014,LIGHT,15,1)
    crk=[(-.0270,-.0860,.0060),(-.0170,-.0900,-.0080),(-.0210,-.0900,-.0200),(-.0100,-.0960,-.0360),(-.0130,-.0900,-.0560),(-.0060,-.0800,-.0720)]; c(crk,[.0046,.0036,.0032,.0036,.0030,.0036],.0014,LIGHT,17,1)
    c([(-.0170,-.0900,-.0080),(-.0020,-.1040,-.0130),(.0110,-.0940,-.0100)],[.0014,.0010,.0006],.001,LIGHT,7,1); c([(-.0060,-.0900,.112),(.0190,-.0860,.106),(.0340,-.0720,.116)],[.0014,.0010,.0005],.001,LIGHT,7,1)
    for (x,z,l) in ((-.0560,.0140,.050),(-.0440,.0060,.062),(-.0330,.0000,.036)): c([(x,-.0640-.010*(x>-.05),z),(x+.0010,-.0650-.012*(x>-.05),z-l*.5),(x+.004,-.0580-.012*(x>-.05),z-l)],[.0022,.0018,.0032],.003,GOLD,7)         # the gold has run
    return p
HC=lambda *q:HO+A(q,float)
def hood():
    """ivory cloth over the head and down on the shoulders, deep, the inside black"""
    rng=np.random.default_rng(21); p=LP(); p.cur='Head'; e=lambda c,r,k=.03,op=0,mat=CLOTH,**q:p.ell(tuple(HC(*c)),r,k=k,op=op,mat=mat,**q)
    e((0,.020,.100),(.110,.128,.142)); e((0,.062,.205),(.050,.070,.062),.07); e((0,.040,-.020),(.112,.104,.110),.06); p.cur='Neck'; e((0,.034,-.110),(.128,.108,.070),.05); p.cur='UpperChest'; e((0,.030,-.160),(.150,.112,.042),.05)
    p.cur='Head'; O=lambda f:HC(.082*np.sin(f)*(1-.10*np.cos(f)),-.098-.052*max(np.cos(f),0)**1.4+.030*max(-np.cos(f),0)-.004*np.sin(3*f),.044+.138*np.cos(f))
    for i in range(26):                                                    # falls of cloth from the crown back and down
        x=1 if i%2 else -1; a=(.35+.095*i)*x; s,c=np.sin(a),np.cos(a); w=rng.uniform(.85,1.1); q=[HC(.030*s,.045-.030*c,.246),HC(.092*s*w,.024-.112*c,.170),HC(.112*s,.026-.112*c+.010,.060),HC(.116*s,.036-.100*c+.012,-.050),HC(.138*s,.036-.100*c,-.140)]
        if c>.35: continue
        p.cur='Head'; p.chain(crv(q,14)[:9],np.interp(np.linspace(0,1,9),[0,.4,1],[.003,.0095,.0115])*rng.uniform(.75,1.25),k=.016,mat=CLOTH); p.cur='Neck'; p.chain(crv(q,14)[8:],np.linspace(.0115,.0150,6)*rng.uniform(.8,1.2),k=.018,mat=CLOTH)
    p.cur='Head'; e((0,-.070,.046),(.079,.110,.132),.016,1,BONE); e((0,-.150,.040),(.080,.080,.134),.016,1,BONE)                         # the dark in it
    for q in np.linspace(0,2*np.pi,84)[:-1]:
        s,c=np.sin(q),np.cos(q); o=O(q); b=HC(.106*s,.004+.018*max(-c,0),.062+.150*c if c>0 else .062+.128*c); m=lerp(o,b,.5)+A((.010*s,0,.010*c)); p.chain(A([o,m,b]),np.array([.0085,.0095,.0110])*(1+.10*np.sin(q*9)),k=.006,mat=CLOTH)
    f=np.linspace(0,2*np.pi,40); p.chain(A([O(q) for q in f]),np.full(40,.0105),k=.008,mat=CLOTH); p.chain(A([O(q)+A((0,-.0095,0)) for q in f]),np.full(40,.0050),k=.003,mat=GOLD)
    # the circlet: a thin band with a latch standing over the brow
    r=lambda a,z:HC(.112*np.sin(a),.020-.134*np.cos(a),z+.030*np.cos(a)*0+.012*np.sin(a)**2); a=np.linspace(0,2*np.pi,44); p.chain(A([r(q,.176)*A((1,1,1))-A((np.sin(q)*.0165,-np.cos(q)*.0190,0)) for q in a]),np.full(44,.0085),k=.003,mat=GOLD)
    for i,(q,L) in enumerate(((0,.120),(.42,.066),(-.42,.066),(.84,.046),(-.84,.046))): b=r(q,.176)-A((np.sin(q)*.014,-np.cos(q)*.016,0)); o=A((np.sin(q),-np.cos(q),0)); p.chain(A([b,b+o*.008+A((0,0,L*.35)),b-o*.002+A((0,0,L))]),[.0070,.0085,.0008],k=.003,mat=GOLD)
    return p
# ------------------------------------------------------------------------------------------------- the trunk, ajar
TZ=[1.80,1.72,1.60,1.48,1.36,1.27,1.20]; TX=[.100,.128,.122,.108,.106,.126,.140]; TY=[.070,.086,.086,.080,.078,.096,.108]; TC=[.004,.000,-.002,-.002,-.002,-.008,-.010]
def trunk(a,z,o=0.): f=lambda q:np.interp(-z,-A(TZ),q); return A((np.sin(a)*(f(TX)+o),f(TC)-np.cos(a)*(f(TY)+o),z))
SEAL=A((0,-.146,1.585))
def body_bone(z): return 'UpperChest' if z>1.57 else 'Chest' if z>1.42 else 'Spine' if z>1.30 else 'Hips'
def torso_():
    rng=np.random.default_rng(8); p=LP()
    for n,c,r in (('UpperChest',(0,0,1.670),(.124,.084,.125)),('Chest',(0,-.002,1.500),(.106,.078,.120)),('Spine',(0,-.002,1.370),(.102,.075,.110)),('Hips',(0,-.008,1.235),(.128,.097,.080))): p.cur=n; p.ell(c,r,k=.05,mat=CLOTH)
    p.cur='UpperChest'; [p.chain(A([(x*.04,0,1.775),(x*.165,-.010,1.752)]),[.050,.044],k=.04,mat=CLOTH) for x in (1,-1)]; p.cur='Neck'; p.cone(J['Neck']-A((0,0,.06)),J['Head'],.050,.044,k=.03,mat=CLOTH)
    for i in range(30):                                                    # pleats drawn in under the girdle
        a=i/30*2*np.pi+.10+rng.uniform(-.05,.05); zz=np.linspace(1.70,1.225,9); w=rng.normal(0,.035); q=A([trunk(a+w*np.sin(4*(1.7-z)),z,.001) for z in zz]); r=np.array([.004,.007,.009,.0098,.0100,.0098,.0098,.0100,.0110])*rng.uniform(.8,1.2)
        for j in range(8): p.cur=body_bone((zz[j]+zz[j+1])/2); p.cone(q[j],q[j+1],r[j],r[j+1],k=.007,mat=CLOTH)
    zz=np.linspace(1.755,1.200,24); wd=np.interp(-zz,-A([1.755,1.68,1.60,1.50,1.40,1.30,1.20]),[.003,.010,.018,.027,.024,.015,.018]); jag=.0035*np.sin(zz*95)+.002*np.sin(zz*41)
    for j in range(23): p.cur=body_bone(zz[j]); a,b=trunk(0,zz[j]),trunk(0,zz[j+1]); a[0]+=jag[j]; b[0]+=jag[j+1]; [p.cone(a+A((0,y,0)),b+A((0,y,0)),wd[j]*s,wd[j+1]*s,k=.004,mat=LIGHT,op=1) for y,s in ((-.010,1.),(.018,.85),(.040,.6))]
    for x in (1,-1):                                                       # the edges of the gap, bound in gold, lifting
        for j in range(23): p.cur=body_bone(zz[j]); a,b=[trunk(0,zz[k])+A((jag[k]+x*(wd[k]+.0060),-.0045-.05*wd[k],0)) for k in (j,j+1)]; p.cone(a,b,.0066,.0066,k=.004,mat=GOLD)
        for i,(z,op) in enumerate(((1.500,.55),(1.425,.95 if x>0 else .5),(1.345,.10),(1.285,.0))):                                       # strap hinges: two burst, the last hold
            p.cur=body_bone(z); w=float(np.interp(-z,-zz,wd)); o=[trunk(x*.95,z+.004,.007),trunk(x*.62,z,.010),trunk(x*.30,z,.010),A((x*(w+.004),trunk(0,z)[1]-.014-.022*op,z+.010*op))]; p.chain(crv(o,9),np.array([.0030,.0072,.0062,.0062,.0062,.0066,.0072,.0078,.0082]),k=.003,mat=GOLD)
            for s in (1,-1): p.chain(crv([trunk(x*.80,z,.008),trunk(x*.92,z+s*.016,.008),trunk(x*1.02,z+s*.012,.007)],6),np.linspace(.0050,.0024,6),k=.003,mat=GOLD)
            if op<.2: p.chain(A([o[-1],A((0,o[-1][1]-.006,z))]),[.0080,.0070],k=.002,mat=GOLD)
    p.cur='Hips'; a=np.linspace(.13,2*np.pi-.13,46)
    for z,o,r in ((1.262,.012,.0085),(1.232,.016,.0120),(1.202,.016,.0085)): p.chain(A([trunk(q,z,o) for q in a]),np.full(46,r),k=.004,mat=GOLD)
    for i in range(16): q=.24+i/15*(2*np.pi-.48); p.ell(tuple(trunk(q,1.232,.026)),(.0120,.0120,.0170),k=.004,mat=GOLD)
    # the Seal: the latch of the door, a keyhole through it
    p.cur='UpperChest'; S=SEAL; p.cyl(S+A((0,.010,0)),S-A((0,.006,0)),.0470,.0440,k=.004,mat=GOLD); p.tor(tuple(S-A((0,.006,0))),(0,1.,0),.0430,.0060,k=.003,mat=GOLD); p.tor(tuple(S-A((0,.007,0))),(0,1.,0),.0290,.0028,k=.002,mat=GOLD)
    for i in range(12): q=i/12*2*np.pi; d=A((np.sin(q),0,np.cos(q))); p.cone(S+d*.046-A((0,.003,0)),S+d*(.066 if i%2 else .058)-A((0,.002,0)),.0060,.0012,k=.003,mat=GOLD)
    p.chain(A([S+A((0,-.016,.0075)),S+A((0,.004,.0075))]),[.0088,.0088],k=.0015,mat=LIGHT,op=1); p.chain(A([S+A((0,-.012,.003)),S+A((0,-.012,-.017))]),[.0040,.0070],k=.0015,mat=LIGHT,op=1); return p
def chains():
    """the straps he carries the door by: from the head of each jamb over his shoulders to the Seal"""
    p=LP(); p.cur='UpperChest'
    for x in (1,-1):
        q=crv([(x*.315,.285,1.935),(x*.235,.175,1.905),(x*.165,.060,1.872),(x*.130,-.045,1.842),(x*.085,-.118,1.745),(x*.030,-.158,1.625)],200); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))]; n=int(s[-1]/.0250)
        for i in range(n):
            a,b=[A([np.interp((i+k)*s[-1]/n,s,q[:,c]) for c in range(3)]) for k in (-.22,1.22)]; t=nrm(b-a); u=nrm(np.cross(t,(0,0,1.) if abs(t[2])<.8 else (0,1.,0))); v=np.cross(t,u); w=(u+v if i%2 else u-v)/np.sqrt(2)*.0082; h=.007
            L=[a+t*h+w,b-t*h+w,b,b-t*h-w,a+t*h-w,a,a+t*h+w]; p.chain(A(L),np.full(7,.0042),k=.0012,mat=GOLD)
    return p
# ------------------------------------------------------------------------------------------------- the frame, the light, the sun
FY=.300; HW=.345; ZS,ZA,ZB_=1.98,2.50,1.12                               # the arch: springing, apex, threshold
_R=((ZA-ZS)**2+HW**2)/(2*HW)
def arch(t,o=0.):                                                       # 0 left foot .. .5 apex .. 1 right foot, o outward
    L1=ZS-ZB_; th=np.arcsin(min((ZA-ZS)/_R,1.)); L2=_R*th; s=abs(t-.5)*2; x=1 if t<.5 else -1; d=(1-s)*(L1+L2)
    if d<L1: return A((x*(HW+o),FY,ZB_+d)),A((x,0,0.))
    a=(d-L1)/_R; return A((x*(HW-_R+(_R+o)*np.cos(a)),FY,ZS+(_R+o)*np.sin(a))),A((x*np.cos(a),0,np.sin(a)))
def blade(p,b,d,L,w,k=.004,y=-1.):                                         # a flat blade with a ridge
    d=nrm(d); s=nrm(np.cross(d,(0,1.,0))); t=np.linspace(0,1,9); W_=w*np.interp(t,[0,.12,.35,1],[.55,.62,1.,.05])
    for i in range(8):
        for q in (-.55,0,.55): p.cone(b+d*L*t[i]+s*W_[i]*q,b+d*L*t[i+1]+s*W_[i+1]*q,.0062*(1-.65*t[i])*(1.35 if q==0 else .85),.0062*(1-.65*t[i+1])*(1.35 if q==0 else .85),k=k*(1.6-t[i]),mat=GOLD)
def frame_():
    rng=np.random.default_rng(14); p=LP(); p.cur='UpperChest'; T=np.linspace(0,1,64)
    for o,y,r in ((.0,.0,.0215),(-.024,-.010,.0110),(.024,-.008,.0120),(.010,-.022,.0070)): p.chain(A([arch(t,o)[0]+A((0,y,0)) for t in T]),np.full(64,r),k=.006,mat=GOLD)
    p.chain(A([(HW+.03,FY,ZB_),(-HW-.03,FY,ZB_)]),[.0240,.0240],k=.010,mat=GOLD); p.chain(A([(HW,FY-.012,ZB_+.034),(-HW,FY-.012,ZB_+.034)]),[.0110,.0110],k=.006,mat=GOLD)
    for i,t in enumerate(np.linspace(.27,.73,13)):                         # crockets up the arch
        if i==6: continue
        c,n=arch(t,.026); u=nrm(np.cross(n,(0,1.,0)))*(1 if t<.5 else -1); u=u if u[2]>0 else -u; p.chain(crv([c,c+n*.022+u*.004,c+n*.034+u*.022,c+n*.022+u*.032],7),np.array([.0085,.0075,.0068,.0075,.0085,.0070,.0040]),k=.005,mat=GOLD)
    for i,(a,L) in enumerate(((0,.300),(13,.150),(-13,.170),(27,.235),(-27,.110),(41,.120),(-41,.215),(55,.165),(-55,.090))):       # the blades of the old halo, some snapped
        t=.5-a/90*.26; c,n=arch(t,.010); d=nrm(n*.75+A((np.sin(np.radians(a)),0,np.cos(np.radians(a))))*.6); blade(p,c,d,L,.0165+.004*(i==0))
    for x in (1,-1):                                                       # knuckles of the hinges, and the stays that carry it on his back
        for z in (1.27,1.60,1.88): p.cyl(A((x*(HW+.040),FY-.006,z-.045)),A((x*(HW+.040),FY-.006,z+.045)),.0185,.0185,k=.004,mat=GOLD); [p.tor((x*(HW+.040),FY-.006,z+s*.045),(0,0,1.),.0175,.0060,k=.003,mat=GOLD) for s in (1,-1)]
        for z0,z1 in ((1.70,1.76),(1.44,1.36)): p.chain(crv([(x*.075,.070,z0),(x*.16,.170,(z0+z1)/2+.02),(x*(HW-.01),FY,z1)],9),np.full(9,.0120),k=.008,mat=GOLD)
    return p
def halfw(z): return HW if z<ZS else max(HW-_R+np.sqrt(max(_R**2-(z-ZS)**2,0)),0.)
SY=.335
FACES=[(-.215,1.700,.92,.25),(.225,1.780,1.05,-.2),(-.245,2.010,1.10,.15),(.255,2.080,.92,-.35),(-.105,2.290,.95,.10),(.120,2.255,1.08,-.15),(.010,2.390,.78,.0),(.215,1.480,.95,.2),(-.200,1.400,1.02,-.1),(.0,1.300,.9,.1),(-.255,2.170,.66,.3),(.170,2.360,.60,-.3),(.285,1.930,.62,.1),(-.290,1.570,.68,0.)]
HANDS=[(-.185,1.850,.4,1.),(.175,1.930,-.5,1.),(-.170,2.180,.3,1.05),(.200,2.200,-.3,1.),(.050,2.215,.1,.9),(-.040,2.230,-.2,.95),(.275,1.650,-.2,.95),(-.275,1.840,.3,.9),(.130,1.620,.5,1.),(-.120,1.560,-.3,1.),(.290,2.200,-.7,.7),(-.190,2.330,.6,.72),(.085,2.420,-.3,.6),(.100,1.380,.2,1.),(-.290,1.290,.1,.9),(.290,1.330,-.2,.9)]
def sky():
    """the light in the frame, and the ones who went through leaning on it from the far side"""
    rng=np.random.default_rng(17); p=LP(); p.cur='UpperChest'; zz=np.linspace(ZB_+.02,ZA-.03,64); h=(zz[1]-zz[0])/2
    for z in zz: w=halfw(z)-.004; p.box((0,SY,z),(max(w,.01),.0095,h+.004),r=.004,k=.004,mat=SKIN)
    p.ell(tuple(SUN+A((0,SY-SUN[1],0))),(.150,.09,.158),k=.012,op=1,mat=SKIN)
    for i in range(16): a=i/16*2*np.pi+rng.uniform(-.1,.1); r=rng.uniform(.148,.185); p.cone(SUN+A((np.sin(a)*.13,SY-SUN[1],np.cos(a)*.13)),SUN+A((np.sin(a)*r,SY-SUN[1],np.cos(a)*r*1.03)),.016,.004,k=.006,op=1,mat=SKIN)      # torn round the sun
    for sy in (-1,1):
        for (x,z,s,ro) in (FACES if sy<0 else [(-f[0]*.93,f[1]+.03,f[2],f[3]) for f in FACES[::2]]):
            s*=1.0; c,s_=np.cos(ro),np.sin(ro); T=lambda u,v,w:A((x+(u*c+w*s_)*s,SY+sy*v*s,z+(-u*s_+w*c)*s)); K=dict(mat=SKIN)
            p.ell(tuple(T(0,.004,.004)),(.036*s,.034*s,.050*s),k=.030,**K); p.ell(tuple(T(0,.020,-.036)),(.018*s,.018*s,.016*s),k=.020,**K); p.chain(A([T(0,.034,.022),T(0,.044,.002)]),np.array([.0050,.0070])*s,k=.008,**K)
            for u in (1,-1): p.ell(tuple(T(u*.0150,.036,.014)),(.0095*s,.012*s,.0080*s),k=.008,op=1,mat=BONE); p.chain(A([T(u*.026,.026,.026),T(u*.008,.036,.027)]),np.array([.004,.005])*s,k=.006,**K)
            p.ell(tuple(T(0,.036,-.020)),(.0085*s,.016*s,.0120*s),k=.006,op=1,mat=BONE)                                                       # crying out
        for (x,z,ro,s) in (HANDS if sy<0 else [(-h_[0],h_[1]-.05,h_[2],h_[3]) for h_ in HANDS[1::2]]):
            c,s_=np.cos(ro),np.sin(ro); T=lambda u,v,w:A((x+(u*c+w*s_)*s,SY+sy*v*s,z+(-u*s_+w*c)*s)); K=dict(k=.007,mat=SKIN); p.ell(tuple(T(0,.010,0)),(.020*s,.014*s,.024*s),k=.014,mat=SKIN); p.chain(A([T(0,.004,-.070),T(0,.008,-.020)]),np.array([.010,.014])*s,k=.020,mat=SKIN); f=1 if x<0 else -1
            for i in range(4): u=(i-1.5)*.0112; p.chain(A([T(u,.013,.016),T(u*1.35,.020,.038-.003*abs(i-1.3)),T(u*1.6,.015,.060-.006*abs(i-1.3))]),np.array([.0062,.0056,.0048])*s,**K)
            p.chain(A([T(f*.014,.012,-.008),T(f*.030,.016,.008),T(f*.038,.012,.022)]),np.array([.0068,.0060,.0050])*s,**K)
    return p
def sun():
    """turns on its own bone: sixty needles alike, so a clip that starts over does not jump"""
    p=LP(); p.cur='Prop_halo'; C=SUN; Y=(0,1.,0); p.ell(tuple(C),(.098,.034,.098),k=.003,mat=LIGHT); p.tor(tuple(C),Y,.112,.0115,k=.004,mat=GOLD); p.tor(tuple(C),Y,.136,.0060,k=.003,mat=GOLD); p.tor(tuple(C),Y,.190,.0048,k=.002,mat=GOLD)
    for i in range(60): a=i/60*2*np.pi; d=A((np.sin(a),0,np.cos(a))); p.cone(C+d*.116,C+d*.264,.0052,.0012,k=.002,mat=GOLD)
    return p
# ------------------------------------------------------------------------------------------------- the leaves of the door (own space: hinge at x=0, front -y, foot at z=0; x>0 outward)
LW,LS,LH=.400,1.020,1.600; _r=((LH-LS)**2+LW**2)/(2*LW)
def ltop(x): return LS+np.sqrt(max(_r**2-(_r-x)**2,0))
def pilgrim_(p,x,z,s,rng,x_=1,kind=0):                                      # one of the faithful, going up: seen from the side and a little behind
    T=lambda u,v,w:A((x+(u+w*.16)*x_*s,-.022-v*s,z+w*s)); K=dict(mat=GOLD); b=rng.uniform(-.004,.006)
    p.chain(A([T(0,.002,.002),T(-.002,.010,.040),T(.000,.014,.074),T(.002+b,.013,.100)]),np.array([.0205,.0150,.0128,.0105])*s,k=.004*s,**K); p.chain(A([T(-.006,.004,.030),T(-.026,.003,.006),T(-.044,.002,.001)]),np.array([.0110,.0090,.0040])*s,k=.006*s,**K)      # robe and its train
    p.ell(tuple(T(.010+b,.016,.122)),(.0098*s,.0100*s,.0125*s),k=.0030*s,**K); p.chain(A([T(.002+b,.015,.112),T(-.006+b,.016,.132),T(-.018+b,.013,.150)]),np.array([.0110,.0100,.0022])*s,k=.004*s,**K); p.ell(tuple(T(.020+b,.022,.120)),(.0060*s,.0120*s,.0085*s),k=.002*s,op=1,mat=BONE)      # cowl, its peak, the dark in it
    for q in (-.010,.002,.012): p.chain(A([T(q,.026,.006),T(q*.6,.026,.050)]),np.array([.0050,.0022])*s,k=.002*s,**K)                        # folds
    if kind==0: p.chain(crv([T(.004,.022,.090),T(.024,.026,.100),T(.036,.022,.150)],6),np.array([.0072,.0078,.0070,.0050,.0036,.0040])*s,k=.003*s,**K)
    elif kind==1: p.chain(crv([T(.004,.024,.086),T(.022,.028,.072),T(.034,.024,.084)],6),np.linspace(.0070,.0042,6)*s,k=.003*s,**K); p.cone(T(.040,.022,-.002),T(.020,.022,.165),.0028*s,.0028*s,k=.002,**K)
    else: p.chain(crv([T(-.006,.024,.072),T(-.024,.028,.062),T(-.034,.024,.056)],6),np.linspace(.0066,.0038,6)*s,k=.003*s,**K); p.chain(A([T(-.050,.016,0),T(-.046,.020,.034),T(-.042,.018,.052)]),np.array([.0120,.0080,.0058])*s,k=.004*s,**K); p.ell(tuple(T(-.039,.020,.064)),(.0072*s,)*3,k=.002*s,**K)
def leaf(side,broken):
    def f():
        rng=np.random.default_rng(31+broken); p=LP(); p.cur='UpperChest'; X=side; n=20; w=LW/n; brk=lambda x:np.interp(x,[0,.05,.051,.12,.121,.19,.191,.26,.261,.33,.331,.40],[1.30,1.34,1.22,1.27,1.31,1.19,1.10,1.16,.99,1.05,.90,.95])+.022*np.sin(x*190)
        for i in range(n):
            x=(i+.5)*w; t=ltop(x)-.004; t=min(t,brk(x)) if broken else t; pk=int(x/.0667); p.box((X*x,.0012*np.sin(pk*2.3),t/2),(w/2+.002,.0135,t/2),r=.003,k=.002,mat=CLOTH)
        xs=np.linspace(0,LW,18); top=[(x,ltop(x)) for x in xs]; out=[(0,0),(0,LS*.5),(0,LS)]+top[1:]+[(LW,LS),(LW,LS*.5),(LW,0),(0,0)]
        for r,o,y in ((.0205,.0,0.),(.0085,.030,-.014),(.0085,.030,.014)):
            q=A([(X*np.clip(x,o,LW-o),y,np.clip(z,o,None) if z<LS else z-o*1.2) for x,z in out]); 
            if broken: 
                for a,b in zip(q[:-1],q[1:]):
                    m=(a+b)/2
                    if m[2]<brk(abs(m[0]))-.01: b=b if b[2]<brk(abs(b[0])) else a+(b-a)*.5; p.cone(a,b,r,r,k=.005,mat=GOLD)
            else: p.chain(q,np.full(len(q),r),k=.005,mat=GOLD)
        lim=(lambda x,z:z<brk(x)-.05) if broken else (lambda x,z:True)
        for z in (.36,.72,1.06):                                          # rails between the tiers
            for y in (-.017,.017): 
                if lim(.36,z): p.chain(A([(X*.02,y,z),(X*(LW-.02),y,z)]),[.0100,.0100],k=.004,mat=GOLD)
        # the Stair, climbing from tier to tier, and the faithful on it
        for ti,(z0,dr) in enumerate(((.045,1),(.405,-1),(.765,1))):
            m=6; 
            for i in range(m):
                xa=.050+.050*i if dr>0 else LW-.050-.050*i; zt=z0+.014+.027*i
                if not lim(xa,zt+.10): continue
                p.box((X*(xa+(.0 if dr>0 else -.0)),-.018,(z0+zt)/2-.004),(.0265,.013,(zt-z0)/2+.010),r=.003,k=.002,mat=GOLD if i%1 else CLOTH); p.chain(A([(X*(xa-.026),-.032,zt),(X*(xa+.026),-.032,zt)]),[.0042,.0042],k=.002,mat=GOLD)
                if i in ((0,2,4,5),(0,1,3,5),(0,2,3,5))[ti]: pilgrim_(p,X*xa,zt,rng.uniform(1.10,1.30),rng,X*dr,int(rng.choice([0,0,1,2],p=[.4,.2,.25,.15])))
        if not broken:                                                     # over them the sun they climbed to
            C=A((.292,-.018,1.240)); p.ell(tuple(C),(.034,.016,.034),k=.003,mat=GOLD); p.tor(tuple(C),(0,1.,0),.046,.0040,k=.002,mat=GOLD)
            for i in range(20): a=i/20*2*np.pi; d=A((np.sin(a),0,np.cos(a))); L=.150 if i%2 else .105; L=min(L,(LW-.045-C[0])/max(d[0],1e-3)) if d[0]>0 else min(L,.23/max(-d[0],1e-3)); p.cone(C+d*.052,C+d*max(L,.058),.0052,.0014,k=.002,mat=GOLD)
            q=A((LW,0,LH)); p.chain(crv([q,q+A((.004,0,.05)),q+A((-.002,0,.150))],7),np.array([.022,.014,.018,.0165,.0110,.0060,.0010]),k=.006,mat=GOLD)
        for z,L in ((.16,.30),(.50,.33),(.86,.31)):                        # iron on the back: strap hinges
            p.chain(crv([(X*-.030,.012,z),(X*.06,.020,z),(X*L,.020,z)],9),np.linspace(.0170,.0080,9),k=.004,mat=GOLD)
            for s in (1,-1): p.chain(crv([(X*(L-.09),.020,z),(X*(L-.04),.020,z+s*.040),(X*(L-.075),.020,z+s*.062),(X*(L-.095),.020,z+s*.040)],9),np.linspace(.0085,.0050,9),k=.003,mat=GOLD)
            p.chain(A([(X*-.032,.000,z-.040),(X*-.032,.000,z+.040)]),[.0165,.0165],k=.006,mat=GOLD)
        if broken:                                                        # a hole blown through, splinters
            for c,r in (((.255,0,.600),(.050,.05,.075)),((.230,0,.660),(.032,.05,.050)),((.285,0,.545),(.028,.05,.045))): p.ell((X*c[0],c[1],c[2]),r,k=.003,op=1,mat=CLOTH)
            for i in range(9): x=.04+.040*i; t=brk(x); p.cone((X*x,0,t-.10),(X*(x+rng.uniform(-.012,.012)),rng.uniform(-.006,.006),t+rng.uniform(.03,.10)),.0110,.0012,k=.004,mat=CLOTH)
        return p
    return f
def L_bell():
    p=LP(); p.chain(A([(0,0,-.006),(0,0,-.016),(0,0,-.030),(0,0,-.044),(0,0,-.052)]),[.0110,.0165,.0185,.0215,.0275],k=.004,mat=GOLD); p.ell((0,0,-.066),(.0200,.0200,.026),k=.004,op=1,mat=BONE); p.tor((0,0,-.054),(0,0,1.),.0262,.0036,k=.002,mat=GOLD); p.tor((0,0,.004),(0,1.,0),.0070,.0030,k=.002,mat=GOLD); p.cone((0,0,-.040),(0,0,-.062),.0030,.0070,k=.002,mat=GOLD); return p
LIB=dict(leaf0=(leaf(1,False),(-.07,-.10,-.04),(.46,.06,1.80),.0032,7800),leaf1=(leaf(-1,True),(-.46,-.10,-.04),(.07,.06,1.46),.0032,6200),bell=(L_bell,(-.04,-.04,-.08),(.04,.04,.025),.0016,110))
def Rz(a): c,s=np.cos(a),np.sin(a); return A([[c,-s,0],[s,c,0],[0,0,1.]])
def Ry(a): c,s=np.cos(a),np.sin(a); return A([[c,0,s],[0,1.,0],[-s,0,c]])
LEAF={}
def hang():
    for nm,x,sw,tl,dz,piv in (('leaf0',1,.42,.17,.0,.50),('leaf1',-1,.44,.24,-.03,.50)):       # swept back, fallen outward from the lower hinge
        R=Rz(x*sw)@Ry(x*tl); at=A((x*(HW+.072),FY-.004,ZB_+piv+dz))-R@A((0,0,piv)); LEAF[nm]=(R,at); put(nm,at,R,1.,{'UpperChest':.92,('Left' if x>0 else 'Right')+'Shoulder':.08})
# ------------------------------------------------------------------------------------------------- arms, feet, the key
def arm_(side):
    def f():
        rng=np.random.default_rng(41 if side=='Left' else 42); p=LP(); arm(p,side,.92,.62,claws=.020,curl=.05 if side=='Left' else .28,fingers=1.45,rng=rng); b,c=J[side+'LowerArm'],J[side+'Hand']; d=nrm(c-b); p.cur=side+'LowerArm'
        for t,R_,r in ((.80,.0300,.0070),(.86,.0285,.0050),(.68,.0320,.0055)): p.tor(tuple(b+(c-b)*t),d,R_,r,k=.004,mat=GOLD)
        for t in (.70,.725,.75,.775): p.tor(tuple(b+(c-b)*t),d,.0290,.0060,k=.004,mat=GOLD)
        return p
    return f
def feet():
    """hung straight down, one over the other: designed in the idle pose, put back to rest"""
    p=LP()
    for sd,x,dx,dy,dz in (('Left',1,.030,-.185,.0),('Right',-1,-.026,-.130,.035)):
        mf,ml=np.linalg.inv(IDLE[ix_[sd+'Foot']]),np.linalg.inv(IDLE[ix_[sd+'LowerLeg']]); K,An=A((x*.112,-.045,.820)),A((dx,dy,.300+dz)); d=nrm((x*-.05,-.30,-1.)); f=nrm(A((0,-1.,0))-d*(-d[1])); s=np.cross(d,f)*1.; F_=lambda q:(mf@np.r_[q,1])[:3]; L_1=lambda q:(ml@np.r_[q,1])[:3]
        q=crv([K,lerp(K,An,.35)+A((x*.006,.004,0)),An],9); rr=np.array([.020,.029,.031,.0285,.0245,.0215,.0195,.0190,.0215]); mh=np.linalg.inv(IDLE[ix_['Hips']]); p.cur='Hips'; p.chain(A([(mh@np.r_[v,1])[:3] for v in q[:4]]),rr[:4],k=.016,mat=SKIN); p.cur=sd+'LowerLeg'; p.chain(A([L_1(v) for v in q[3:]]),rr[3:],k=.016,mat=SKIN); p.chain(A([L_1(v+A((0,-.020,0))) for v in q[3:8]]),np.full(5,.0085),k=.010,mat=SKIN); p.chain(A([L_1(v+A((0,.016,0))) for v in q[4:]]),np.full(5,.0085),k=.008,mat=SKIN)
        p.cur=sd+'Foot'; b=An+d*.115+f*.012; p.chain(A([F_(An),F_(An-f*.022+d*.012),F_(An-f*.030+d*.020)]),[.0220,.0225,.0190],k=.014,mat=SKIN); p.chain(A([F_(v) for v in crv([An+f*.008,lerp(An,b,.5)+f*.012,b],6)]),np.array([.0220,.0230,.0230,.0225,.0215,.0190]),k=.014,mat=SKIN)
        for u in (1,-1): p.ell(tuple(F_(An+s*u*.021)),(.0110,)*3,k=.010,mat=SKIN)
        for i in range(5):
            o=(i-2)*.0128*x; m0=b+s*o+d*(.004-.004*abs(i-1)); L=(.050,.047,.043,.038,.032)[i]; r=(.0105,.0080,.0076,.0072,.0068)[i]; p.chain(A([F_(An+d*.03+s*o*.5+f*.018),F_(m0+f*.010)]),[.0040,.0052],k=.008,mat=SKIN); p.chain(A([F_(m0),F_(m0+d*L*.5+f*.004),F_(m0+d*L-f*.002)]),[r*1.15,r*1.05,r*.85],k=.006,mat=SKIN); p.cone(F_(m0+d*(L-.006)+f*r*.5),F_(m0+d*(L+.008)),r*.55,r*.2,k=.002,mat=BONE)
    return p
def key():
    p=LP(); t=J['Cloth_lantern_0']+A((.018,-.030,.010)); T=lambda x,z,y=0.:t+A((x,y,-z)); p.cur='Cloth_lantern_0'
    for i in range(8): p.tor(tuple(T(0,.012+i*.0235)),(1.,0,0) if i%2 else (0,1.,0),.0105,.0038,k=.0015,mat=GOLD)
    p.cur='Cloth_lantern_1'; C=T(0,.262); p.tor(tuple(T(0,.206)),(0,1.,0),.0130,.0050,k=.002,mat=GOLD)
    for i in range(3): a=i/3*2*np.pi; p.tor(tuple(C+A((np.sin(a)*.026,0,np.cos(a)*.026))),(0,1.,0),.0250,.0068,k=.004,mat=GOLD)            # the bow: three lights of a window
    p.tor(tuple(C),(0,1.,0),.0560,.0062,k=.003,mat=GOLD); p.chain(A([T(0,.318),T(0,.335),T(0,.350),T(0,.365)]),[.0140,.0190,.0130,.0115],k=.004,mat=GOLD); p.chain(A([T(0,.36),T(0,.600)]),[.0115,.0105],k=.003,mat=GOLD); [p.tor(tuple(T(0,z)),(0,0,1.),.0125,.0045,k=.002,mat=GOLD) for z in (.385,.52,.60)]
    for z,L,h in ((.535,.062,.0070),(.560,.044,.0060),(.585,.066,.0080)): p.box(tuple(T(.010+L/2,z)),(L/2,.0060,h),r=.0015,k=.002,mat=GOLD)
    p.box(tuple(T(.072,.560)),(.0060,.0060,.0330),r=.0015,k=.002,mat=GOLD); return p
PARTS=dict(mask=(mask,(-.10,-.19,1.84),(.10,.06,2.13),.0016,4600),hood=(hood,(-.19,-.21,1.74),(.19,.18,2.34),.0030,4600),torso=(torso_,(-.23,-.24,1.13),(.23,.15,1.96),.0028,6600),chains=(chains,(-.36,-.20,1.56),(.36,.32,1.99),.0018,3800),
  frame=(frame_,(-.62,.05,1.06),(.62,.36,2.86),.0036,7000),sky=(sky,(-.38,.26,1.08),(.38,.42,2.54),.0036,5800),sun=(sun,(-.28,.18,1.69),(.28,.28,2.26),.0022,3400),arm_l=(arm_('Left'),(.10,-.56,1.04),(.76,.10,1.84),.0024,3400),arm_r=(arm_('Right'),(-.76,-.56,1.04),(-.10,.10,1.84),.0024,3400),feet=(feet,(-.30,-.30,.02),(.30,.18,.86),.0026,2600),key=(key,(.12,-.16,.58),(.34,-.02,1.26),.0020,1500))
WBLEND=dict(feet=.030,torso=.020,hood=.025,arm_l=.010,arm_r=.010,key=.02); WSMOOTH=dict(torso=6,hood=8,arm_l=5,arm_r=5,feet=12,key=3)
# ------------------------------------------------------------------------------------------------------- the cloth
SHEETS=[]; ROB=[1.245,1.12,.95,.70,.45,.20,-.02]; ROX=[.150,.176,.198,.232,.286,.372,.470]; ROY=[.116,.142,.172,.216,.280,.380,.500]; OPN=[2.5,3.4,5.0,10.,21.,38.,52.]
def body_w(z): u,c,p=ss(1.53,1.64,z),ss(1.38,1.50,z),ss(1.27,1.36,z); return dict(UpperChest=u,Chest=c*(1-u),Spine=p*(1-c)*(1-u),Hips=(1-p)*(1-c)*(1-u))
RK={k:float(np.degrees(np.arctan2(J['Cloth_robe_%d_2'%k][0],-(J['Cloth_robe_%d_2'%k][1]+.012)))) for k in range(10)}
def chain_w(name,k,n,z,W,g):
    zz=A([J['%s_%d_%d'%(name,k,i)][2] for i in range(n)]); L=zz[0]-zz[1]; x=(zz[0]-z)/L-.5
    for i in range(n):
        q=np.clip(1-np.abs(x-i),0,1); q=np.where((i==0)&(x<0),1,q); q=np.where((i==n-1)&(x>n-1),1,q); W['%s_%d_%d'%(name,k,i)]=W.get('%s_%d_%d'%(name,k,i),0)+g*q
def between(phi,table):
    ks=sorted(table,key=lambda k:table[k]); ang=A([table[k] for k in ks],float); out={k:0. for k in ks}; p=(np.asarray(phi,float)+180)%360-180
    for i in range(len(ks)): a0=ang[i]; a1=ang[(i+1)%len(ks)]+(360 if i==len(ks)-1 else 0); q=(p-a0)%360; sp=(a1-a0); m=q<=sp; u=ss(0,1,q/sp); out[ks[i]]=out[ks[i]]+np.where(m,1-u,0); out[ks[(i+1)%len(ks)]]=out[ks[(i+1)%len(ks)]]+np.where(m,u,0)
    return out
def pipes(phi,t,seed,n,amp,top=(.0,.45),w=(.10,.20)):
    r=np.random.default_rng(seed); a=np.radians(phi); o=np.zeros(np.broadcast(phi,t).shape)
    for i in range(n): c=(i+r.uniform(-.32,.32))/n*2*np.pi; q=np.angle(np.exp(1j*(a-c-.16*r.normal()*(t-.5)))); o=o+amp*r.uniform(.55,1.25)*np.exp(-np.abs(q/(r.uniform(*w)*(1+.35*t)))**2.2)*ss(r.uniform(*top)-.12,1.,t+.10)
    return o
def zt(z): return (1.245-np.asarray(z))/1.265
def robe_f(phi,z): u=zt(z); return pipes(phi,u,63,17,.092,top=(.0,.40),w=(.070,.130))-.014*ss(0,1,u)+.006*np.sin(np.radians(phi)*17+2)*ss(.30,.05,u)
def robe_p(phi,z,out=0.):
    a=np.radians(phi); f=lambda q:np.interp(-np.asarray(z),-A(ROB),q); b=ss(.2,1.,-np.cos(a)); g=robe_f(phi,z)+out; u=ss(.45,1.,zt(z)); return np.stack([np.sin(a)*(f(ROX)+g),-.012-np.cos(a)*(f(ROY)+g)+.16*b*u*u,np.asarray(z)+0*a],-1)
def robe_w(phi,z):
    W={}; g=ss(1.13,.94,z); W['Hips']=1-g
    for k,q in between(phi,RK).items(): chain_w('Cloth_robe',k,3,z,W,g*q)
    return W
def hem(u,seed,deep=.14,fine=.035):
    r=np.random.default_rng(seed); x=np.linspace(0,1,2049); y=np.zeros(2049)
    for f,a in ((9,.5),(23,.35),(61,.22)): k=r.uniform(0,1,f+2); y+=a*np.interp(x*f,np.arange(f+2),k)
    for _ in range(7): c,w,d=r.uniform(0,1),r.uniform(.004,.016),r.uniform(.4,1.0); y+=d*np.clip(1-np.abs(x-c)/w,0,1)
    return np.interp(u,x,y*deep/1.4)+fine*np.interp(u*173,np.arange(400),r.uniform(0,1,400))
def sheet2(name,P,W,uv,th=.006,seam=False,inner=0): SHEETS.append(dict(name=name,P=P,W=W,uv=uv,th=th,seam=seam,inner=inner))
def G2(r,c,u0=0.,u1=1.): return np.meshgrid(np.linspace(u0,u1,c),np.linspace(0,1,r))
def robe_grid(r,c):
    U,T=G2(r,c); e=hem(U,5,.070,.016); z=1.245-1.265*T*(1-e*ss(.4,1.,T)); z=z-.050*ss(.2,1.,-np.cos(np.radians(U*360)))*ss(.6,1.,T); op=np.interp(-z,-A(ROB),OPN); ph=op+(360-2*op)*U; return U,T,ph,z
def cloth():
    SHEETS.clear()
    U,T,ph,z=robe_grid(16,121); P=robe_p(ph,z); lift=ss(.10,.0,np.minimum(U,1-U))*ss(.10,.6,T); P=P+np.stack([np.sin(np.radians(ph)),-np.cos(np.radians(ph)),0*z],-1)*(.030*lift)[...,None]; W=robe_w(ph,z); sheet2('robe',P,W,(.004,.500),inner=-1)
    N_=np.cross(np.gradient(P,axis=1),np.gradient(P,axis=0)); N_/=np.linalg.norm(N_,axis=-1,keepdims=True)+1e-9; N_*=1. if (N_*(P-P.mean(1,keepdims=True))).sum()>0 else -1.      # inward along the cloth's own normal: a fold that overhangs keeps its lining inside
    ins=.0025*(T<.999)+.0075*ss(0,.10,1-T)*ss(0,.02,np.minimum(U,1-U)); P2=P-N_*ins[...,None]; sheet2('lining',P2,W,(.504,.640),inner=-1)
    cols=[i for i in range(3,119) if not i%5]; dn=A((0,0,-1.))
    for i in cols: at=P[-1,i]+A((0,0,.004)); a=np.radians(ph[-1,i]); put('bell',at,rot((np.sin(a),-np.cos(a),0),(0,0,1.)),.95+.3*((i*7)%5)/5,{n:float(x[-1,i]) for n,x in W.items() if float(x[-1,i])>.02})
    # the mantle: over the shoulders to the elbow, open on the breast
    U,T=G2(11,101); MT_=[0,.12,.30,.48,.70,1.]; sr,sz=[.074,.134,.212,.266,.294,.318],[1.868,1.836,1.796,1.735,1.640,1.500]; br,bz=[.074,.100,.128,.146,.160,.182],[1.876,1.855,1.805,1.720,1.590,1.420]; fr=[.074,.104,.128,.142,.152,.160]
    op=np.interp(T,MT_,[16,17,20,26,33,42]); ph=op+(360-2*op)*U; e=hem(U,9,.10,.016); t=T*(1-e*ss(.5,1.,T)); a=np.radians(ph); f=lambda q:np.interp(t,MT_,q); b=np.clip(-np.cos(a),0,1)**1.2; R_=np.where(np.cos(a)<0,f(br),f(fr)); g=pipes(ph,t,81,11,.044,top=(.20,.55),w=(.14,.24))
    P=np.stack([np.sin(a)*(f(sr)+g*(.4+.6*ss(.1,.4,1-np.abs(np.sin(a))))),-.004+.012*b-np.cos(a)*(R_+g),f(sz)*(1-b)+f(bz)*b],-1); s=np.abs(np.sin(a)); sd=s**2*ss(.10,.42,t)*.75; z=P[...,2]; L=np.sin(a)>0; ua=sd*ss(.25,.65,t)*.75
    W={k:x*(1-sd) for k,x in body_w(np.maximum(z,1.50)).items()}; [W.__setitem__(n+'Shoulder',(sd-ua)*m) or W.__setitem__(n+'UpperArm',ua*m) for n,m in (('Left',L),('Right',~L))]; sheet2('mantle',P,W,(.644,.810),th=.007,inner=0)
    # sleeves: to the elbow, then a long tongue of cloth hanging; laid out in the idle pose
    for s,x in (('Left',1),('Right',-1)):
        a_,b,c=posed(s+'UpperArm'),posed(s+'LowerArm'),posed(s+'Hand'); U,T=G2(14,41); e=hem(U,20+x,.10,.02)*ss(.6,1.,T); T_=T*(1-e*.7); path=crv([lerp(a_,b,.24),lerp(a_,b,.60),b+A((0,0,-.004)),lerp(b,c,.34),lerp(b,c,.44)],60); i=T_*59; i0=np.clip(i.astype(int),0,58); q=path[i0]+(path[i0+1]-path[i0])*(i-i0)[...,None]
        D=np.gradient(path,axis=0); D/=np.linalg.norm(D,axis=1,keepdims=True); D=D[i0]; ref=A((x*1.,.25,0)); sdv=ref-D*(D@ref)[...,None]; sdv/=np.linalg.norm(sdv,axis=-1,keepdims=True); up=np.cross(D,sdv); up*=np.sign(up[...,2:3]+1e-6)*np.where(np.abs(up[...,2:3]).max()>0,1,1); up=np.where((up[...,1:2]*0+1)>0,up,up)
        al=U*2*np.pi+np.pi/2; r=np.interp(T_,[0,.3,.55,.75,1],[.040,.050,.064,.084,.092]); dn_=np.clip(-np.sin(al),0,1); ex=np.interp(T_,[0,.40,.58,.78,1],[0,.010,.110,.340,.520])*dn_**1.5; f_=.014*T_*np.sin(al*5+x)+.010*T_*np.sin(al*8+2); sq=1-.35*ss(.1,.5,ex)
        P=q+sdv*(np.cos(al)*(r+f_)*sq)[...,None]+up*(np.sin(al)*(r+f_))[...,None]-A((0,0,1.))*ex[...,None]+A((0,.10,0))*(ex*1.)[...,None]; lo=ss(.44,.66,T_)*(1-ss(.02,.14,ex))*.8; W={s+'UpperArm':1-lo,s+'LowerArm':lo}; sh=np.maximum((1-ss(0,.14,T_))*.3,.20*ss(.05,.34,ex)); W[s+'UpperArm']=W[s+'UpperArm']*(1-sh); W[s+'Shoulder']=sh
        sheet2('sleeve_'+s[0].lower(),rest(P,W),W,(.814,.900) if x>0 else (.904,.990),seam=True,inner=0)
INST.clear(); hang(); cloth()

# ----------------------------------------------------------------------------------------------------- the surfaces
KS={}; DENS=dict(mask=2.0,hood=1.05,torso=.95,chains=.62,frame=.62,sky=.72,sun=.85,arm_l=1.1,arm_r=1.1,feet=.85,key=.85,leaf0=.86,leaf1=.80,bell=.8)
col=lambda *c:np.array(c,F)[None]; mix=lambda a,b,t:a*(1-t)+b*t
LOW,EM,HOT=col(1.,.40,.10),col(1.,.68,.30),col(1.,.90,.66)
def glow(k): return mix(mix(LOW,EM,ss(.02,.16,k)[:,None]),HOT,ss(.24,.52,k)[:,None])*k[:,None]
SKYV=col(.50,.30,1.)
SUNL={k:R.T@(SUN-at) for k,(R,at) in LEAF.items()}
def castlight(p,gn,c,r=.10,k=.30,r0=.10,wrap=.25):                        # the sun's light on what stands round it
    d=c.astype(F)-p; l=np.linalg.norm(d,axis=1); f=np.clip((d/(l[:,None]+1e-6)*gn).sum(1)*(1-wrap)+wrap,0,1); return k*np.exp(-(np.maximum(l-r0,0)/r)**1.2)*f
def swirl(p,n=6,tw=9.): x,z=p[:,0]-SUN[0],p[:,2]-SUN[2]; r=np.hypot(x,z)+1e-4; return .5+.5*np.cos(n*np.arctan2(x,z)+tw*np.log(r/.1)),r
def height(name,pc,p,w,gn):
    """relief in metres and the masks the paint reads. slots: 0 skin, or the light in the frame; 1 cloth, or the planks of the leaves; 2 the dark; 3 light; 4 gold"""
    lump=noise(p,70,5.5,3)-.5; fine=noise(p,330,2.,2)-.5; pit=1-ss(.12,.42,worley(p,190,2.2)[0]); pit=pit*ss(.48,.64,noise(p,30,4.4,2)); fl=noise(p,34,8.1,4); ed=ss(.012,.0,np.abs(fl-.50)); m=dict(lump=lump,pit=pit,flake=fl,edge=ed,fib=0*lump)
    hg=.0009*lump-.0007*pit+.0002*fine
    if name[:4]=='leaf':
        gr=noise(p*np.array([1.,1.,.07],F),120,3.,3)-.5; x=np.abs(p[:,0])/.0667; gv=ss(.055,.02,np.abs(x-np.round(x)))*(np.abs(p[:,0])>.02)*(np.abs(p[:,0])<.385); ck=1-ss(.0,.022,np.abs(noise(p*np.array([1.,1.,.10],F),34,6.,3)-.5)); hc=.0022*gr-.0030*gv-.0014*ck; m.update(fib=gr,groove=gv,crack=ck)
    elif name in('arm_l','arm_r','feet'): a=(lic(p,pc.vol,140,3.1,.0026,11)-.5)/.105; wr=1-ss(.0,.07,np.abs(noise(p,60,2.7,3)-.5)); hc=0*a; m.update(fib=a,wrinkle=wr)
    else: cr=1-ss(0,.13,np.abs(noise(p*np.array([1,1,.4],F),16,6.6,2)-.5)); we=np.sin(p[:,2]*2300)*np.sin((p[:,0]+p[:,1])*2300); hc=.0022*(noise(p*np.array([1,1,.4],F),24,1.6,3)-.5)-.0008*cr; m.update(crease=cr,we=we)
    hs=(.0008*lump+.00035*m['fib']-.0007*m['wrinkle']*.7+.0005*(fl>.5)) if 'wrinkle' in m else .0014*lump
    return w[:,0]*hs+w[:,1]*hc+w[:,4]*hg,m
def ivory(p,fo,av,seed=0.):                                               # old ivory cloth: yellowed, dark in the folds
    n1=noise(p,5.5,1.1+seed,4)[:,None]; n3=noise(p,14,2.4+seed,4)[:,None]; a=mix(col(.120,.108,.080),col(.455,.475,.365),(ss(.22,.72,n1)*.30+fo*.70)); a=mix(a,col(.215,.185,.115),ss(.58,.78,n3)*.35); return a,n1,n3
def paint(name,p,m,w,gn,av):
    n1=noise(p,14,1.1,4)[:,None]; n2=noise(p,80,6.1,3)[:,None]; n3=noise(p,24,2.4,4)[:,None]; W_=[w[:,i:i+1] for i in range(5)]; cav=ss(.18,.82,av)[:,None]; e=np.zeros((len(p),3),F); on=np.ones((len(p),1),F); pt=m['pit'][:,None]
    tn=ss(.54,.70,n3); gold=mix(col(.270,.165,.060),col(.860,.640,.300),ss(.28,.62,n1*.5+n2*.5)); gold=mix(gold,col(.052,.040,.030),(pt*.4+tn*.46).clip(0,1)*(.45 if name=='mask' else 1.)); gold=gold*(.30+.70*cav); rg=.36+.26*n2+.26*tn; mg=.82*(1-.55*tn)
    if name=='mask': gold=mix(gold,col(.92,.70,.36)*(.55+.45*cav),.60); rg=.30+.20*n2; mg=.80*on
    dark=col(.010,.008,.012)*on; lite=col(.55,.42,.24)*on; rs=.8*on; ms=0*on; rc=.92*on
    if name[:4]=='leaf':
        cl=mix(col(.016,.011,.016),col(.090,.062,.060),ss(.25,.75,m['fib'][:,None]+.5)*(.5+.9*n1)); cl=mix(cl,col(.006,.005,.006),(m['groove'][:,None]*.9+m['crack'][:,None]*.55).clip(0,1)); cl=mix(cl,col(.22,.13,.05),ss(.60,.72,noise(p,40,9.,3))[:,None]*.35); rc=.62+.2*n2
        if name=='leaf1': b=ss(.10,.0,np.linalg.norm((p-A((-.245,0,.625)).astype(F))*np.array([1,.3,.8],F),axis=1)-.05)[:,None]; cl=cl*(1-.6*b); gold=gold*(1-.55*b)
    else: cl,_,_=ivory(p,ss(.25,.9,av)[:,None],av); cl=cl*(.9+.2*n2)
    if 'wrinkle' in m:                                                    # gold leaf laid on ash-grey skin, and coming away
        sk=mix(col(.060,.044,.042),col(.250,.190,.160),ss(.30,.68,n1))*(.75+.4*n2); sk=mix(sk,col(.030,.020,.020),m['wrinkle'][:,None]*.5); J_=J['LeftHand' if name=='arm_l' else 'RightHand'] if name!='feet' else A((0,0,.10)); q=np.linalg.norm(p-J_.astype(F),axis=1) if name!='feet' else p[:,2]-.06
        g=ss(.475,.505,m['flake']+(.16*ss(.24,.02,q)-.07 if name!='feet' else -.035))[:,None]; sk=mix(sk,gold,g); rs=mix(.72*on,rg,g); ms=mg*g; sk=mix(sk,sk*.35,m['edge'][:,None]*.7)
    else: sk=mix(col(.022,.013,.012),col(.075,.044,.028),n1)
    a=W_[0]*sk+W_[1]*cl+W_[2]*dark+W_[3]*lite+W_[4]*gold; r=W_[0]*rs+W_[1]*rc+W_[2]*.95+W_[3]*.5+W_[4]*rg; me=W_[0]*ms+W_[4]*mg; a=a*(.34+.66*cav); a=mix(a,a*col(.90,.70,.56),(1-cav)*.5); li=W_[3][:,0]; no=1-li
    if name=='mask':
        d=np.linalg.norm(p-EYEV.astype(F),axis=1); ey=ss(.017,.012,d); k=li*(1-ey)*.92; e+=mix(EM,HOT,.6*on)*k[:,None]; e+=mix(SKYV,col(.86,.78,1.),ss(.0105,.0060,np.abs(p[:,0]-EYEV[0])+np.abs(p[:,2]-EYEV[2]))[:,None])*(li*ey)[:,None]; e+=SKYV*(.075*np.exp(-(np.maximum(d-.009,0)/.013)**2)*no)[:,None]
    if name in('mask','hood'): g=castlight(p,gn,A((0,-.330,1.700)),.30,.40 if name=='mask' else .10,.16,.06)*no*(1-W_[2][:,0]); e+=EM*(a*(1.0 if name=='mask' else .7))*g[:,None]
    if name=='feet': g=castlight(p,gn,A((0,-.02,.98)),.26,.55,.10,.10); e+=EM*(a*.9+.004)*g[:,None]
    if name=='sky':
        s,rr=swirl(p); rise=np.maximum(np.abs(p[:,1]-SY)-.0095,0); b=.006+.56*np.exp(-(np.maximum(rr-.15,0)/.100)**1.0); b=b*(.42+.58*s**2)*(1-.92*ss(.002,.024,rise))*(1-W_[2][:,0]*.95); edge=np.abs(gn[:,1]); b=b*(.45+.55*edge)+.10*(1-edge)*np.exp(-(np.maximum(rr-.15,0)/.2)**1.2); e+=glow(b); a=a*(.55+1.1*ss(.0,.03,rise)[:,None])
    if name=='sun': s,rr=swirl(p,12,5.); k=li*(.62+.36*s); e+=mix(EM,HOT,ss(.5,.9,k)[:,None])*k[:,None]; e+=EM*(.42*np.exp(-np.maximum(rr-.108,0)/.050)*no)[:,None]
    if name=='torso':
        inz=ss(1.17,1.21,p[:,2])*ss(1.79,1.75,p[:,2]); fr=(p[:,1]<-.03); k=li*(.40+.45*ss(-.10,-.02,p[:,1])); e+=mix(EM,HOT,.5*on)*k[:,None]; d=np.linalg.norm(p-SEAL.astype(F),axis=1); g=.30*np.exp(-(np.abs(p[:,0])/.036)**1.6)*inz*fr*no*(1-.8*ss(.085,.055,d)); e+=EM*g[:,None]*(.05+1.3*a); e+=HOT*(li*ss(.055,.035,d)*.5)[:,None]
    if name=='frame': g=castlight(p,gn,SUN+A((0,.05,0)),.16,.50,.20,.10); e+=EM*(a*1.3+.02)*g[:,None]
    if name[:4]=='leaf': g=castlight(p,gn,SUNL[name],.24,.42,.30,.12); e+=EM*(a*1.6+.004)*g[:,None]
    if name in('hood','chains'): g=castlight(p,gn,SUN,.085,.50,.13,.05)*(1-W_[2][:,0]); e+=EM*(a*.9)*g[:,None]
    return a,r.ravel(),me.ravel(),e
# ---- cloth: U across the piece, V down it
def fold_of(name,U,V):
    if name in('robe','lining'): z=1.245-1.265*V; op=np.interp(-z,-A(ROB),OPN); return ss(-.016,.095,robe_f(op+(360-2*op)*U,z))
    if name=='mantle': return ss(.0,.042,pipes(16+(328)*U,V,81,11,.044,top=(.20,.55),w=(.14,.24)))*.75+.25*ss(.5,.0,V)
    return .5+.5*np.sin(U*31+V*3)*ss(.2,.7,V)
def arcade(U,V,v0,v1,n):                                                  # a row of little doors, every other one open and lit
    c=U*n; i=np.floor(c); x=np.abs(c-i-.5)*2; y=(v1-V)/(v1-v0); w=.70*np.sqrt(np.clip(1-(np.clip(y-.48,0,1)/.46)**1.7,0,1)); inb=(y>.03)&(y<.95); ln=ss(.17,.07,np.abs(x-w))*inb; rail=(np.abs(y)<.05)|(np.abs(y-1.03)<.05)
    sun_=ss(.24,.14,np.hypot(x*.9,(y-.40)*1.5))*(i%2==0); return np.maximum(np.maximum(ln,rail),sun_).astype(F),((x<w-.12)&inb&(i%2==1)).astype(F)
def cloth_h(name,p,U,V):
    f1=noise(p*np.array([1,1,.30],F),13,1.6,3)-.5; f2=1-ss(0,.13,np.abs(noise(p*np.array([1,1,.35],F),9,6.6,2)-.5)); fine=noise(p,330,5.,2)-.5; pil=noise(p,120,2.,3)-.5; we=np.sin(p[:,2]*2300)*np.sin((p[:,0]+p[:,1])*2300); tl=np.zeros(len(p),F); op=tl
    if name=='robe': tl,op=arcade(U,V,.835,.925,46); wear=ss(.68,.56,noise(p,9,4.,3)+.10*(noise(p,60,1.,2)-.5)); tl=tl*wear; op=op*wear; tl=np.maximum(tl,((np.abs(V-.79)<.0030)|(np.abs(V-.80)<.0014)).astype(F)*wear)
    if name=='mantle': b=np.maximum(np.maximum(ss(.045,.038,U),ss(.955,.962,U)),ss(.885,.895,V)*ss(.97,.955,V)); di=np.abs(np.sin(U*260+V*60))*np.abs(np.sin(U*260-V*60)); tl=(b*(.45+.55*ss(.25,.6,di))).astype(F)
    if name[:6]=='sleeve': tl=(ss(.905,.915,V)*ss(.965,.955,V)).astype(F)
    return .0056*f1-.0016*f2+.0004*pil+.0010*tl,dict(f1=f1,crease=f2,fine=fine,pil=pil,we=we,gold=tl,open=op,fold=fold_of(name,U,V).astype(F))
def cloth_paint(name,p,U,V,m,gn,av):
    fo=m['fold'][:,None]; V_=V[:,None]; eg=np.minimum(U,1-U); on=np.ones((len(p),1),F); e=np.zeros((len(p),3),F); n2=noise(p,48,6.1,3)[:,None]; tl=m['gold'][:,None]
    a,n1,n3=ivory(p,fo,av); a=a*(1.+.10*m['fine']+.25*m['pil'])[:,None]*(1-.20*m['crease'][:,None]*(1-fo)); r=.93*on; met=0*on
    if name=='lining':
        sh=ss(.30,.75,noise(np.stack([U*46,V*1.3,0*U],1).astype(F),1.,2.,2)); k=(.012+.60*ss(1.04,.0,V)**1.75)*(.22+.78*(1-m['fold'])**1.3)*(.45+.75*sh); e+=glow(k); return mix(col(.040,.022,.016),col(.120,.075,.045),(1-fo)*.8)*on,r.ravel(),met.ravel(),e
    if name=='robe':                                                      # singed by nine winters of it: the edges of the gap and the hem
        n=noise(p,30,3.3,4); s=np.maximum(ss(.050,.006,eg-.045*(n-.5))*ss(.25,.6,V),ss(.952,1.,V+.05*(n-.5)))[:,None]; a=mix(a,mix(col(.150,.078,.034),col(.014,.010,.009),ss(.35,.85,s)),ss(.05,.45,s)); tl=tl*(1-ss(.3,.7,s)); g=ss(.006,.001,eg)*ss(.10,.3,V)*.30; e+=EM*g[:,None]; e+=EM*(.14*ss(.990,1.,V+.02*(n-.5)))[:,None]
        a=mix(a,col(.050,.036,.034),m['open'][:,None]*.75*(1-s))
    g_=mix(col(.27,.165,.055),col(.84,.61,.27),n2); a=mix(a,g_,tl*.92); r=mix(r,.46,tl); met=tl*.72
    if name=='mantle': a=mix(a,col(.100,.066,.044),ss(.94,1.,V_+.06*(n3-.5))*.7); g=castlight(p,gn,SUN,.10,.36,.14,.05); e+=EM*a*g[:,None]
    if name[:6]=='sleeve': a=mix(a,col(.090,.058,.038),ss(.90,1.02,V_+.10*(n3-.5))*.75)
    cav=ss(.10,.85,av)[:,None]; a=a*(.34+.66*cav); a=mix(a,a*col(.94,.80,.68),(1-cav)*.5); return a,r.ravel(),met.ravel(),e
