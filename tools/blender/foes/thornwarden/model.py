"""The Thornwarden, second sculpt: forms. mats: 0 bark, 1 root, 2 bone, 3 ember, 4 hoof/dark"""
import numpy as np
from lib import *
BARK,ROOT,BONE,EMBER,HOOF=range(5)
X_F,X_H=.2,.19
def J(x):
    return dict(sc=((x*.13,-.36,1.24),(x*X_F,-.52,.94)),fu=((x*X_F,-.52,.94),(x*X_F,-.40,.66)),fl=((x*X_F,-.40,.66),(x*X_F,-.42,.37)),
      fc=((x*X_F,-.42,.37),(x*X_F,-.43,.11)),fh=((x*X_F,-.43,.11),(x*X_F,-.5,0)),ht=((x*X_H,.46,1.02),(x*(X_H+.01),.30,.70)),
      hs=((x*(X_H+.01),.30,.70),(x*X_H,.56,.42)),hc=((x*X_H,.56,.42),(x*X_H,.52,.11)),hh=((x*X_H,.52,.11),(x*X_H,.45,0)))
A=np.array
HEART=A((0,-.655,.985))
def body_base():
    p=Prims(); back=(0,1,-.12)
    # trunk: deep ribcage, tucked waist, a high hump of withers (elk / aurochs)
    p.ell((0,-.27,1.03),(.262,.40,.335),k=.02,pitch=-.10,dir=(0,1,-.25))
    p.ell((0,.10,1.07),(.20,.36,.225),k=.10,pitch=.05,dir=(0,1,-.1))
    p.ell((0,.42,1.10),(.205,.27,.205),k=.09,pitch=.10,dir=(0,1,-.35))
    p.ell((0,-.33,1.36),(.150,.27,.215),k=.09,pitch=.18,dir=(0,1,-.4))            # hump
    p.cone((0,-.52,1.36),(0,.55,1.22),.085,.075,k=.09,dir=back)                     # spine
    p.ell((0,-.47,.93),(.155,.155,.235),k=.07,pitch=.25,dir=(0,.3,-1))
    for x in (1,-1): p.ell((x*.095,-.555,1.03),(.075,.075,.15),k=.05,pitch=.2,yaw=x*.3,dir=(-x*.35,-.2,-1))                          # brisket
    # neck: thick, arched, reaching under the skull
    p.chain(crv([(0,-.40,1.25),(0,-.57,1.40),(0,-.69,1.52),(0,-.77,1.585)],7),[.205,.19,.172,.152,.134,.116,.092],k=.09,dir=None)
    p.chain(crv([(0,-.47,1.02),(0,-.57,1.19),(0,-.66,1.36),(0,-.735,1.48)],6),[.15,.14,.124,.108,.09,.066],k=.06)  # throat
    # rump and tail root
    p.cone((0,.56,1.14),(0,.72,1.05),.10,.05,k=.07)
    for x in (1,-1):
        j={k:(A(a),A(b)) for k,(a,b) in J(x).items()}
        out=A((x,0,0))
        # shoulder blade and its slabs of muscle
        p.cone(j['sc'][0]+out*.05+A((0,.02,.06)),j['sc'][1]+out*.025,.10,.125,k=.07)
        p.ell((x*.225,-.40,1.10),(.085,.15,.21),k=.06,pitch=.35,dir=(0,-.35,-1))
        p.ell((x*.225,-.33,.86),(.075,.105,.15),k=.05,pitch=-.5,dir=(0,.45,-1))     # triceps
        p.cone(j['fu'][0],j['fu'][1],.108,.068,k=.05)
        a,b=j['fl']; p.cone(a,b*.45+a*.55,.075,.066,k=.04); p.cone(b*.45+a*.55,b,.064,.044,k=.03)
        p.ell(a+A((x*.012,-.03,-.08)),(.045,.05,.11),k=.035,dir=(0,0,-1))            # forearm
        p.ell(b+A((0,-.012,.005)),(.052,.056,.055),k=.02,dir=(0,0,-1))               # knee
        a,b=j['fc']; p.cone(a,b,.040,.037,k=.02); p.cone(a+A((0,.028,-.02)),b+A((0,.026,.02)),.017,.017,k=.015)
        p.ell(b+A((0,.006,.012)),(.048,.052,.045),k=.02,dir=(0,0,-1))                # fetlock
        # haunch
        a,b=j['ht']; p.ell((x*.195,.44,.98),(.105,.19,.23),k=.07,pitch=-.45,dir=(0,-.45,-1))
        p.cone(a+A((0,.03,0)),b+A((x*.01,.02,0)),.135,.088,k=.06); p.ell((x*.20,.545,.82),(.07,.085,.17),k=.05,pitch=-.15,dir=(0,.1,-1))
        p.ell(b+A((0,-.02,.0)),(.075,.075,.085),k=.04,dir=(0,.4,-1))                 # stifle
        a,b=j['hs']; p.cone(a,b,.082,.046,k=.04); p.ell(a*.62+b*.38+A((0,.045,.01)),(.055,.075,.12),k=.045,pitch=.75,dir=(0,.8,-1))
        p.cone(b+A((0,.035,.035)),a*.5+b*.5+A((0,.075,.06)),.022,.026,k=.03)         # hock tendon
        p.ell(b+A((0,.018,.0)),(.048,.062,.062),k=.02,dir=(0,.1,-1))
        a,b=j['hc']; p.cone(a,b,.043,.038,k=.02); p.cone(a+A((0,.03,-.02)),b+A((0,.028,.02)),.018,.017,k=.015)
        p.ell(b+A((0,.006,.012)),(.050,.055,.047),k=.02,dir=(0,0,-1))
    return p
def feet(p):
    for x in (1,-1):
        for top,tip in ((A((x*X_F,-.43,.11)),A((x*X_F,-.5,0))),(A((x*X_H,.52,.11)),A((x*X_H,.45,0)))):
            p.cone(top,top+A((0,-.03,-.045)),.042,.044,k=.02,mat=ROOT)
            for c in (1,-1):   # cloven: two broad claws, splayed, flat to the ground
                o=A((c*.034,0,0))
                p.cone(top+o*.7+A((0,-.018,-.045)),top+o*1.15+A((0,-.085,-.092)),.036,.030,k=.007,mat=HOOF)
                p.cone(top+o*1.1+A((0,-.03,-.092)),top+o*1.25+A((c*-.004,-.135,-.106)),.034,.012,k=.012,mat=HOOF)
                p.cone(top+A((c*.03,.05,-.03)),top+A((c*.036,.062,-.065)),.014,.006,k=.01,mat=HOOF)  # dew claw
def ribs(p,rng):
    """The flanks opened between the ribs: slots sunk into the barrel with the ember behind, each rib a bent bough."""
    for x in (1,-1):
        for i,y in enumerate((-.215,-.125,-.035,.055,.14)):
            top=1.21-.012*i; bot=.80+.045*i; w=.262-.010*i-.012*(i>2)
            c=[(x*(w*.80),y-.01,top),(x*(w*1.03),y+.018,top-.13),(x*(w*1.02),y+.05,(top+bot)/2-.02),(x*(w*.62),y+.075,bot)]
            q=crv(c,9); r=.0225*np.sin(np.linspace(.35,np.pi-.35,9))+.002
            p.chain(q,r,k=.012,mat=EMBER,op=1,dw=0)
        for i,y in enumerate((-.262,-.17,-.08,.01,.098,.185)):
            top=1.25-.012*i; bot=.78+.045*i; w=.262-.010*i-.012*(i>2)
            c=[(x*(w*.62),y-.03,top),(x*(w*.99),y+.012,top-.12),(x*(w*1.0),y+.05,(top+bot)/2),(x*(w*.72),y+.08,bot),(x*w*.35,y+.09,bot-.035)]
            q=crv(c,14); q+=rng.normal(0,.0025,q.shape); r=np.interp(np.linspace(0,1,14),[0,.3,.7,1],[.016,.021,.018,.007])
            p.chain(q,r,k=.014,mat=ROOT)
def cords(base,p,rng,specs):
    """Roots laid on the hide: streamlines of the form's own direction, wandering, each a tapering cord."""
    for seeds,ln,rad,wander,mix in specs:
        q=np.array(seeds,F); n=int(ln/.024)
        for _ in range(6): q=q-base.grad(q)*base.pts(q)[:,None]
        paths=[q.copy()]; w=rng.normal(0,1,(len(q),3)); prev=None
        for s in range(n):
            _,d=base.pts(q,dir=True); g=base.grad(q); d=d-g*(d*g).sum(1,keepdims=True); d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-6
            w=.82*w+.57*rng.normal(0,1,w.shape); ww=w-g*(w*g).sum(1,keepdims=True); swirl=np.cross(g,d)*mix
            v=d+wander*ww*.5+swirl; 
            if prev is not None: v=v/(np.linalg.norm(v,axis=1,keepdims=True)+1e-6)*.5+prev*.5
            v/=np.linalg.norm(v,axis=1,keepdims=True)+1e-6; prev=v
            q=q+v*.024
            for _ in range(2): q=q-base.grad(q)*np.clip(base.pts(q),-.02,.02)[:,None]
            q=q.astype(F); paths.append(q.copy())
        paths=np.stack(paths,1); 
        for i,pt in enumerate(paths):
            ok=base.pts(pt)<.012; m=len(pt) if ok.all() else int(np.argmin(ok))
            if m<4: continue
            pt=pt[:m]; r0=rad*rng.uniform(.6,1.25); t=np.linspace(0,1,m); r=r0*np.interp(t,[0,.15,.6,1],[.35,1,.8,.18])
            p.chain(pt+base.grad(pt)*r[:,None]*.35,r,k=.009,mat=ROOT)
def body(seed=5):
    rng=np.random.default_rng(seed); b=body_base(); ribs(b,rng); lo,hi=(-.46,-1.0,-.02),(.46,.82,1.72)
    f=Field(b,lo,hi,marg=.06); p=Prims(); p.p=list(b.p)
    v,fa=f.mesh(.016); ctr=v[rng.integers(0,len(v),9000)]; nn=f.grad(ctr); ctr=ctr[(ctr[:,2]>.18)&(ctr[:,1]>-.80)]
    # spread the seeds evenly: dart throwing, denser on the legs
    keep=[]
    for q in ctr:
        rr=.030 if q[2]<.62 else .050
        if all(np.sum((q-k)**2)>rr*rr for k in keep): keep.append(q)
    keep=A(keep); z=keep[:,2]; leg=z<.66; x=np.sign(keep[:,0]); flank=(np.abs(keep[:,1]+.04)<.24)&(z>.80)&(z<1.20)&(np.abs(keep[:,0])>.12)
    keep_b=keep[~leg&~flank]; S=[]
    pick=lambda a,n:a[rng.permutation(len(a))[:n]]
    top=keep[(z>1.28)&(keep[:,1]>-.62)]; S+=[(top[rng.permutation(len(top))[:60]],.5,.015,.4,.1),(top[rng.permutation(len(top))[:60]],.3,.009,.5,-.2)]
    S+=[(pick(keep_b,150),.50,.0165,.38,.10),(pick(keep_b,150),.36,.011,.45,-.18),(pick(keep_b,110),.24,.007,.55,.3)]
    for sg in (1,-1):
        L_=keep[leg&(x==sg)]; S+=[(pick(L_,40),.42,.0120,.3,.50*sg),(pick(L_,34),.30,.0085,.35,-.55*sg)]
    cords(f,p,rng,S); feet(p)
    p.ell(HEART+A((0,.03,0)),(.112,.12,.128),k=.03,op=1,mat=EMBER)
    # the nest round the heart: roots reaching out of the breast to hold it
    for k in range(15):
        a=k/15*2*np.pi+rng.uniform(-.15,.15); d=A((np.cos(a),0,np.sin(a)))
        s=HEART+d*.175+A((0,.10,0)); m=HEART+d*.128+A((0,-.015,0)); e=HEART+A((np.cos(a+.6),0,np.sin(a+.6)))*.078+A((0,-.088-.02*(k%2),0))
        p.chain(crv([s,m,e],8),np.linspace(.024,.005,8),k=.012,mat=ROOT)
    return Field(p,lo,hi),f
# ------------------------------------------------------------------ the skull: x, s forward, t up in its own frame
H0=A((0,-.80,1.585)); FW=A((0,-.865,-.502)); UP=A((0,-.502,.865))
SC=1.34
def hp(x,s,t): return A((x*SC,0,0))+H0+FW*(s*SC)+UP*(t*SC)
PIT=np.arctan2(.502,.865)
class SP(Prims):
    def cone(s,a,b,ra,rb,**k): k['k']=k.get('k',.02)*SC; super().cone(a,b,ra*SC,rb*SC,**k)
def skull():
    p=SP(); B=dict(mat=BONE); 
    def e(x,s,t,r,k=.03,op=0,mat=BONE,yaw=0): p.ell(hp(x,s,t),tuple(q*SC for q in r),k=k*SC,op=op,mat=mat,pitch=PIT,yaw=yaw,dir=FW)
    e(0,.045,.012,(.088,.115,.078)); e(0,.14,.040,(.088,.085,.040),k=.04)
    p.chain([hp(0,.15,.030),hp(0,.27,.018),hp(0,.40,-.010)],[.052,.038,.026],k=.035,**B)                  # nasal bone
    for x in (1,-1):
        p.chain([hp(x*.040,.14,-.030),hp(x*.036,.27,-.036),hp(x*.026,.40,-.046)],[.056,.042,.029],k=.03,**B)  # cheek and maxilla
        p.chain([hp(x*.026,.38,-.044),hp(x*.031,.445,-.052),hp(x*.017,.495,-.066)],[.021,.018,.012],k=.018,**B)  # premaxilla
        p.chain(crv([hp(x*.078,.205,-.024),hp(x*.112,.135,-.040),hp(x*.108,.06,-.036),hp(x*.082,.0,-.026)],8),[.014,.013,.012,.0115,.011,.011,.012,.014],k=.014,**B)  # cheekbone
        p.cone(hp(x*.05,.06,.062),hp(x*.068,.045,.112),.036,.032,k=.03,**B)                               # pedicle
        p.cone(hp(x*.03,-.06,.03),hp(x*.075,-.045,-.03),.03,.022,k=.03,**B)                                # back of the skull
        p.chain(crv([hp(x*.06,.215,.036),hp(x*.095,.165,.066),hp(x*.108,.105,.052),hp(x*.10,.065,.01)],7),[.012,.017,.019,.018,.016,.013,.011],k=.02,**B)  # brow, heavy
    for x in (1,-1):
        e(x*.112,.145,.008,(.054,.042,.038),k=.010,op=1,mat=EMBER)                                         # socket
        e(x*.118,.03,.022,(.034,.05,.034),k=.02,op=1)                                                      # temple
        e(x*.066,.245,-.006,(.018,.042,.013),k=.012,op=1,yaw=x*.12)                                        # before the eye
        e(x*.060,.325,-.035,(.012,.05,.008),k=.012,op=1)
    e(0,.455,.012,(.021,.085,.034),k=.010,op=1); p.cone(hp(0,.36,-.03),hp(0,.47,-.045),.004,.003,k=.008,**B)
    for x in (1,-1):
        for i in range(7):                                                                                  # teeth
            s=.165+.031*i; X=x*np.interp(s,[.16,.36],[.052,.034]); p.cone(hp(X,s,-.070-.004*(i<4)),hp(X*.98,s+.003,-.098+.0012*i),.0125,.009,k=.004,**B)
        p.cone(hp(x*.030,.42,-.058),hp(x*.034,.432,-.102),.009,.002,k=.005,**B)                            # a tusk
    for x in (1,-1): e(x*.070,.150,.004,(.019,.019,.019),k=.003,mat=EMBER)
    # roots that have climbed the skull from the neck
    rng=np.random.default_rng(3); f=Field(p,(-.25,-1.6,1.05),(.25,-.62,1.95),marg=.05)
    for x in (1,-1):
        for c in ([(.03,-.09,.05),(.045,.02,.10),(.03,.11,.095),(.035,.2,.06),(.02,.29,.04)],[(.09,-.08,.0),(.105,.0,.03),(.12,.07,.055),(.125,.15,.06),(.1,.21,.045)],[(.08,-.09,-.05),(.09,.0,-.055),(.115,.08,-.06),(.10,.18,-.055),(.07,.27,-.055)]):
            q=crv([hp(x*a+rng.normal(0,.006),b,cc) for a,b,cc in c],14).astype(F)
            for _ in range(8): q=q-f.grad(q)*np.clip(f.pts(q),-.02,.02)[:,None]
            q=q.astype(F); r=np.linspace(.0125,.003,14); p.chain(q+f.grad(q)*r[:,None]*.4,r,k=.006,mat=ROOT)
    return Field(p,(-.25,-1.6,1.05),(.25,-.62,1.95),cs=.02)
def jaw():
    p=SP(); B=dict(mat=BONE)
    for x in (1,-1):
        p.chain(crv([hp(x*.086,.035,-.045),hp(x*.082,.055,-.105),hp(x*.066,.15,-.140),hp(x*.040,.30,-.134),hp(x*.017,.43,-.116)],10),[.013,.019,.024,.023,.020,.018,.016,.015,.014,.013],k=.02,**B)
        p.cone(hp(x*.084,.05,-.09),hp(x*.082,.075,-.035),.014,.007,k=.015,**B)
        for i in range(7):
            s=.165+.031*i; X=x*np.interp(s,[.16,.36],[.056,.030]); p.cone(hp(X,s,-.122+.002*i),hp(X,s-.003,-.106),.011,.008,k=.004,**B)
    p.cone(hp(0,.36,-.124),hp(0,.445,-.112),.016,.014,k=.02,**B)
    for i in (-1.5,-.5,.5,1.5): p.cone(hp(i*.010,.445,-.108),hp(i*.0115,.472,-.090),.0065,.004,k=.004,**B)
    return Field(p,(-.22,-1.6,.95),(.22,-.7,1.62),cs=.02)
def antlers():
    rng=np.random.default_rng(11); p=Prims(); tips=[]; under=[]
    def strandbeam(pts,r0,r1,tw=2.2,ns=3,k=.010):
        n=len(pts); t=np.linspace(0,1,n); r=r0+(r1-r0)*t**.8; p.chain(pts,r*.72,k=.018,mat=ROOT)
        T=np.gradient(pts,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True); u=np.cross(T,A((0.3,.5,.8))); u/=np.linalg.norm(u,axis=1,keepdims=True); v=np.cross(T,u)
        ph=rng.uniform(0,6)
        for s in range(ns):
            a=ph+s*2*np.pi/ns+t*tw*2*np.pi; q=pts+(u*np.cos(a)[:,None]+v*np.sin(a)[:,None])*(r*.62)[:,None]; p.chain(q,r*.50*(1-.35*t),k=k,mat=ROOT)
    def thorn(q,d,l,r): e=q+d*l; m=(q+e)/2+rng.normal(0,.12*l,3); p.chain([q,m,e],[r,r*.5,.0018],k=.005,mat=BONE)
    def tine(q,d,l,r,up=.5,depth=0):
        d=d/np.linalg.norm(d); P=[q]; dd=d.copy(); n=9
        for i in range(n-1): dd=dd+A((0,0,up*.11))+rng.normal(0,.07,3); dd/=np.linalg.norm(dd); P.append(P[-1]+dd*l/(n-1))
        P=A(P); R=r*(1-np.linspace(0,1,n)**1.3*.9)
        if r>.013: strandbeam(P,r,r*.18,tw=1.1,ns=2)
        else: p.chain(P,R,k=.012,mat=ROOT)
        tips.append(P[-1]); under.extend(P[2:-1])
        for i in range(2,n-1):
            if rng.random()<.6: s=np.cross(P[i+1]-P[i],rng.normal(0,1,3)); s/=np.linalg.norm(s); thorn(P[i],s+A((0,0,.2)),rng.uniform(.035,.075),R[i]*.6+.003)
        if depth<1 and l>.2:
            for i in ((4,6) if l>.3 else (5,)):
                s=np.cross(P[i+1]-P[i],rng.normal(0,1,3)); s/=np.linalg.norm(s); tine(P[i],dd*.7+s*.8+A((0,0,.3)),l*rng.uniform(.3,.45),R[i]*.7,depth=depth+1)
    for x in (1,-1):
        j=lambda *q:A((x*q[0],q[1],q[2]))+rng.normal(0,.012,3)
        root=hp(x*.070,.045,.105); B=crv([root,j(.135,-.835,1.80),j(.27,-.69,1.90),j(.46,-.60,2.00),j(.62,-.62,2.17),j(.70,-.72,2.36)],26)
        strandbeam(B,.050,.021); under.extend(B[6:22]); p.tor(root,B[1]-B[0],.044,.016,k=.012,mat=BONE)
        D=lambda *q:A((x*q[0],q[1],q[2]))
        tine(B[2],D(.25,-1,.10),.36,.027,up=.9)                      # brow
        tine(B[6],D(.45,-1,.25),.32,.025,up=.8)
        tine(B[11],D(.25,-.75,.75),.40,.026)                          # trez
        tine(B[14],D(.15,.75,.7),.33,.022)                            # back
        tine(B[18],D(.95,-.15,.55),.40,.025)
        tine(B[21],D(-.35,.35,1),.33,.021)
        tine(B[25],D(.5,-.35,1),.30,.019); tine(B[25],D(-.45,-.5,1),.28,.017)
        for i in range(3,25):
            if rng.random()<.6: s=np.cross(B[i+1]-B[i],rng.normal(0,1,3)) if i<25 else D(1,0,0); s/=np.linalg.norm(s); thorn(B[i]+s*.02,s,rng.uniform(.05,.10),.013)
    return Field(p,(-1.15,-1.36,1.5),(1.15,-.2,2.75)),A(tips),A(under)
def heart():
    rng=np.random.default_rng(23); p=Prims(); p.ell(HEART,(.070,.064,.080),k=.01,mat=EMBER)
    for k in range(15):
        ax=rng.normal(0,1,3); ax/=np.linalg.norm(ax); u=np.cross(ax,A((.3,.8,.5))); u/=np.linalg.norm(u); v=np.cross(ax,u); a=rng.uniform(0,6)+np.linspace(0,4.6,18)
        R=.077+.012*np.sin(3*a+k); q=HEART+(u*np.cos(a)[:,None]+v*np.sin(a)[:,None])*R[:,None]*A((1,.95,1.1)); p.chain(q,.0095*np.sin(np.linspace(.3,2.9,18))+.0015,k=.005,mat=ROOT)
    return Field(p,HEART-.15,HEART+.15,cs=.02)

TAIL=[(0,.62,1.115),(0,.80,1.075),(0,.99,.975),(0,1.17,.83),(0,1.33,.67),(0,1.46,.52)]
def tail():
    rng=np.random.default_rng(4); p=Prims(); c=crv(TAIL,34); t=np.linspace(0,1,34); T=np.gradient(c,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True); u=np.tile(A((1.,0,0)),(34,1)); v=np.cross(T,u)
    p.chain(c,.050*(1-t)**.8+.006,k=.02,mat=ROOT)
    for s in range(6):
        a=s*2*np.pi/6+t*(5+s%2)+rng.normal(0,.12,34).cumsum()*.3; e=int(rng.integers(24,35)); r=(.052*(1-t)**.8+.010)*(1+.9*np.clip(t-.75,0,1)*rng.uniform(0,2.4))
        q=c+(u*np.cos(a)[:,None]+v*np.sin(a)[:,None])*r[:,None]; p.chain(q[:e],(.022*(1-t)**.7+.0035)[:e],k=.006,mat=ROOT)
    for s in range(12):
        i=int(rng.integers(8,30)); d=T[i]*.8+rng.normal(0,.4,3)+A((0,0,-.25)); d/=np.linalg.norm(d); q=[c[i]+d*w+A((0,0,-.5*w*w)) for w in np.linspace(0,rng.uniform(.10,.2),6)]; p.chain(q,np.linspace(.010,.0025,6),k=.008,mat=ROOT)
    return Field(p,(-.25,.5,.2),(.25,1.75,1.3))
