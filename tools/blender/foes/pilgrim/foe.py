"""The Pilgrim: he waited in the ground until the grave grew into him, and when he got up it came too. Cut turves, roots and all, are his cloak; the candles somebody left on it still burn on his back.
Broad felt hat with the lead tokens of the road, a beard of roots, one eye with a root through it, a staff that had begun to grow."""
from anatomy import *
import flesh; from flesh import col,mix
NAME='pilgrim'; FOOT=.28; MATERIALS=('Flesh','Habit'); CLAY=[(.46,.38,.31),(.14,.10,.08),(.62,.53,.40),(1.,.62,.18),(.24,.21,.20)]
H,S0,UC,N,HD=J['Hips'],J['Spine'],J['UpperChest'],J['Neck'],J['Head']; O=HD+V(0,.004,.004); nrm=lambda q:A(q,float)/np.linalg.norm(q)
# ------------------------------------------------ the grave on his back
def back(u,v):                                             # the lie of the back: u -1..1 across, v 0 nape .. 1 seat
    z=lerp(1.435,.84,v); y=np.interp(v,[-.1,0,.10,.28,.52,.75,1,1.2],[.030,.070,.118,.142,.128,.118,.150,.175]); X=np.interp(v,[-.1,0,.10,.28,.6,1,1.2],[.12,.140,.205,.190,.165,.170,.175]); return V(X*u,y-.105*abs(u)**2.1,z)
def bnormal(u,v): e=.03; n=np.cross(back(u,v+e)-back(u,v-e),back(u+e,v)-back(u-e,v)); n=nrm(n); return n if n[1]>0 or n[2]>.8 else -n
def sods():
    rng=np.random.default_rng(17); L=[]
    for u,v,hx,hz,hy,bone,lift in ((.02,.02,.080,.055,.026,'UpperChest',.10),(-.86,.075,.080,.064,.028,'RightShoulder',.05),(.84,.070,.096,.076,.034,'LeftShoulder',.02),(-.55,.235,.082,.070,.028,'UpperChest',.20),(.08,.205,.088,.076,.034,'UpperChest',.16),(.70,.265,.080,.070,.028,'UpperChest',.22),
            (-.26,.40,.092,.072,.030,'UpperChest',.24),(.44,.43,.086,.078,.032,'UpperChest',.26),(-.70,.53,.062,.066,.024,'Spine',.24),(.05,.61,.090,.070,.029,'Spine',.24),(.70,.66,.064,.080,.026,'Spine',.24),(-.36,.76,.088,.066,.026,'Hips',.22),(.42,.86,.082,.072,.027,'Hips',.20),(.30,1.05,.058,.060,.022,'Hips',.10)):
        c=back(u,v); n=bnormal(u,v); n=nrm(n+rng.normal(0,.05,3)); c=c+n*hy*.70; L.append((c,(hx,hy*1.12,hz),-np.arctan2(n[0],n[1]),np.arcsin(np.clip(n[2],-1,1))+lift,rng.normal(0,.13)+u*.18,.020+.030*abs(u),bone,n))
    return L
SODS=sods()
def sod_at(s,x,y,z):                                       # a point of a turf, in its own (-1..1) box
    c,h,yaw,pit,rol,sag,_,_=s; x3,z3=x*h[0],z*h[2]; y2=y*h[1]-sag*x*x; cr,sr=np.cos(rol),np.sin(rol); x1=cr*x3+sr*z3; z2=-sr*x3+cr*z3; cp,sp=np.cos(pit),np.sin(pit); y1=cp*y2-sp*z2; z_=sp*y2+cp*z2; cy,sy=np.cos(yaw),np.sin(yaw); return c+V(cy*x1-sy*y1,sy*x1+cy*y1,z_)
def root(p,rng,a,d,L,r,n=9,wig=.5,down=0.,fork=0,k=.004,tip=.0009,mat=BONE):          # a root feels its way: wanders, thins, forks
    q=[V(*a)]; d=nrm(d); st=L/(n-1)
    for i in range(n-1): d=nrm(d+rng.normal(0,wig,3)*.55+V(0,0,-down)); q.append(q[-1]+d*st)
    p.chain(crv(q,2*n-1),np.interp(np.linspace(0,1,2*n-1),[0,.12,1],[r*1.25,r,tip])*(1+.14*np.sin(np.arange(2*n-1)*2.1+a[0]*90)),k=k,mat=mat)
    for _ in range(fork): j=int(rng.integers(2,n-3)); root(p,rng,q[j],q[j+1]-q[j]+rng.normal(0,st*.9,3),L*(1-j/n)*rng.uniform(.5,.9),r*(1-j/n)*.75,max(5,n-3),wig,down,0,k,tip,mat)
def turf():
    rng=np.random.default_rng(8); p=LP()
    for u,v,r,bone in ((0,.08,(.150,.050,.075),'UpperChest'),(0,.25,(.165,.050,.105),'UpperChest'),(.05,.45,(.150,.044,.10),'UpperChest'),(0,.64,(.140,.038,.10),'Spine'),(.03,.84,(.125,.034,.09),'Hips')): p.cur=bone; p.ell(back(u,v)-V(0,.020,0),r,k=.03,mat=SINEW)      # the earth between
    for x,bone in((1,'LeftShoulder'),(-1,'RightShoulder')): p.cur=bone; p.ell(V(x*.135,.026,1.380),(.078,.060,.034),k=.03,mat=SINEW)
    for s in SODS: p.cur=s[6]; p.rbox(s[0],s[1],ra=.011,rough=.012,roll=s[4],sag=s[5],yaw=s[2],pitch=s[3],k=.0035,mat=SKIN)
    for u,v,h,bone in((-.30,.13,(.036,.018,.030),'UpperChest'),(-.02,.36,(.045,.020,.032),'UpperChest'),(-.52,.38,(.030,.017,.026),'UpperChest'),(.30,.60,(.036,.017,.028),'Spine'),(-.10,.93,(.030,.015,.024),'Hips')):                                                              # the cairn stones that lay on it
        n=bnormal(u,v); c=back(u,v)+n*.066; p.cur=bone; p.rbox(c,h,ra=.011,rough=.007,roll=rng.uniform(-1.2,1.2),yaw=-np.arctan2(n[0],n[1])+rng.normal(0,.3),pitch=np.arcsin(np.clip(n[2],-1,1))+rng.normal(0,.25),k=.003,mat=DARK)
    # roots: two that hold it to him across the breast, and what hangs torn from its edges
    p.cur='UpperChest'
    for q,r in(([(-.150,.050,1.405),(-.118,-.052,1.398),(-.062,-.128,1.330),(.010,-.146,1.245),(.075,-.128,1.165),(.128,-.070,1.110)],.0135),([(-.100,-.080,1.380),(-.088,-.128,1.290),(-.100,-.116,1.200),(-.128,-.066,1.130)],.0085),([(.160,.040,1.410),(.136,-.050,1.392),(.108,-.108,1.318),(.040,-.146,1.262),(-.030,-.146,1.190),(-.080,-.124,1.110)],.0110),([(.112,-.100,1.325),(.128,-.112,1.250),(.132,-.090,1.180)],.0070)):
        c=crv(q,17); c+=rng.normal(0,.0028,c.shape); p.chain(c,r*np.interp(np.linspace(0,1,17),[0,.7,1],[1.25,.85,.25])*(1+.16*np.sin(np.arange(17)*1.9)),k=.007,mat=BONE)
    for s in SODS:
        p.cur=s[6]; lo=s[0][2]<1.10; side=abs(s[0][0])>.09
        for _ in range(4 if lo else 2): x=rng.uniform(-.9,.9); a=sod_at(s,x,-.3,-.95); root(p,rng,a,V(x*.25,.15,-1.),rng.uniform(.06,.13)*(1.5 if lo else .7),rng.uniform(.0028,.0058),8,.42,.30,int(rng.random()<.5),k=.003)
        if side:
            sg=np.sign(s[0][0]); a=sod_at(s,sg*.95,-.4,rng.uniform(-.6,.4)); root(p,rng,a,V(sg*.7,-.1,-.8),rng.uniform(.06,.12),rng.uniform(.0030,.0050),8,.45,.30,1,k=.003)
    for k in range(5): u=rng.uniform(-.9,.9); c=np.stack([back(u+rng.normal(0,.10)+.35*t*(1 if k%2 else -1),.05+.17*k+.30*t)+bnormal(u,.2)*.062 for t in np.linspace(0,1,9)]); p.cur='UpperChest' if k<3 else 'Spine'; p.chain(crv(c,15),np.interp(np.linspace(0,1,15),[0,.3,1],[.004,.0085,.0025]),k=.006,mat=BONE)                     # and those that knit the turves
    return p
CA=nrm(V(.12,.66,.74)); CB=back(.50,.205)+bnormal(.50,.205)*.066; CX=nrm(np.cross(CA,(0,0,1))); CY=np.cross(CA,CX)
CAND=[(V(.000,.000),.112,.0165,1),(V(.034,.012),.072,.0150,1),(V(-.030,.016),.050,.0170,0),(V(.012,-.034),.086,.0125,1),(V(-.022,-.030),.030,.0150,0),(V(.046,-.024),.034,.0120,0)]
WICK=[CB+CX*c[0]+CY*c[1]+CA*(h+.010) for c,h,r,l in CAND if l]
def candle():                                              # grave lights, burnt down together into one cake of wax
    rng=np.random.default_rng(4); p=LP(); p.cur='UpperChest'
    for i in range(9): t=i*2.4; r=.018+.030*(i/9)**.5; p.ell(CB+CX*np.cos(t)*r+CY*np.sin(t)*r-CA*.004,(.024,.024,.0135),k=.012,mat=BONE)
    for c,h,r,l in CAND:
        b=CB+CX*c[0]+CY*c[1]; w=rng.normal(0,.0016,(5,3)); q=np.stack([b+CA*h*t for t in np.linspace(0,1,5)])+w; p.chain(crv(q,9),np.array([1.35,1.12,1.02,1.,.98,.97,.98,1.02,.98])*r,k=.006,mat=BONE); top=q[-1]; p.ell(top+CA*.0085,(r*.72,)*3,k=.004,mat=BONE,op=1)
        for j in range(6): t=rng.uniform(0,6.28); u=CX*np.cos(t)+CY*np.sin(t); l_=h*rng.uniform(.35,1.05); p.chain([top+u*r*.90-CA*.001,top+u*r*1.06-CA*l_*.5,top+u*r*1.12-CA*l_],[.0026,.0032,.0044],k=.003,mat=BONE)                       # runs
        p.chain([top-CA*.004,top+CA*.010+CX*.0012],[.0014,.0011],k=.001,mat=SINEW)
        if l: p.chain(crv([top+CA*.008,top+CA*.017,top+CA*.030+CX*.001,top+CA*.047+CX*.003],9),np.array([.0030,.0062,.0078,.0080,.0070,.0054,.0036,.0020,.0006]),k=.002,mat=EMBER)
    for j in range(8):                                     # and over the edge of the turf
        t=j*.8+rng.uniform(-.2,.2); u=nrm(CX*np.cos(t)+CY*np.sin(t)); L=rng.uniform(.03,.075); a=CB+u*.046; p.chain(crv([CB+u*.030,a-CA*.006,a+u*.012-CA*L*.6,a+u*.014-CA*L],8),np.array([.008,.0072,.006,.005,.0045,.0045,.0052,.0060]),k=.006,mat=BONE)
    return p
# ------------------------------------------------ the man
def sleeve(p,side,end,flare,rng):                          # wide, wet, dragged round the arm; folds run down it from the shoulder and break at the elbow
    a,b,c=J[side+'UpperArm'],J[side+'LowerArm'],J[side+'Hand']; d,f,o,L=frame(a,b); d2,f2,o2,L2=frame(b,c); o*=-1 if o[2]<0 else 1; o2*=-1 if o2[2]<0 else 1; x=1 if side=='Left' else -1; E=L+L2*end; Rr=lambda w_:np.interp(w_/E,[0,.25,L/E*.95,L/E*1.05,.80,1],[.060,.055,.047,.049,flare*.84,flare])
    def at(w_,th,lift=0.):
        on=w_<L; D,F2,O2=(d,f,o) if on else (d2,f2,o2); q=a+d*w_ if on else b+d2*(w_-L); sag=.020*np.clip((w_-L)/(E-L),0,1); u=F2*np.cos(th)+O2*np.sin(th); return q-O2*sag*1.1+u*(Rr(w_)+lift)*(1+.16*np.sin(th-3.3)*np.clip((w_-L)/(E-L),0,1)),('UpperArm' if on else 'LowerArm')
    p.cur=side+'UpperArm'; p.chain(crv([a+V(-x*.035,0,.012),a+d*L*.35,a+d*L*.75,b],8),np.array([.062,.059,.055,.051,.048,.047,.047,.048]),k=.030,mat=DARK)
    p.cur=side+'LowerArm'; t=np.linspace(0,1,8); p.chain(np.stack([b+d2*L2*end*u-o2*.021*u for u in t]),np.linspace(.048,flare,8),k=.014,mat=DARK)
    for i in range(15):                                    # long folds
        th0=i/15*2*np.pi+rng.uniform(-.2,.2); tw=rng.uniform(-.9,.9); w0,w1=sorted((rng.uniform(.02,.45)*E,rng.uniform(.62,1.)*E)); r=rng.uniform(.0060,.0125); prev=None
        for j in range(9):
            u=j/8; q,bn_=at(w0+(w1-w0)*u,th0+tw*u,-.002); rr=r*(.35+.65*np.sin(np.pi*min(u*1.4+.10,1)*.5))*(1 if w1>.9*E else np.sin(np.pi*(1-u*.8)*.5)); p.cur=side+bn_
            if prev is not None: p.cone(prev[0],q,prev[1],rr,k=.009,mat=DARK)
            prev=(q,rr)
    for i in range(7):                                     # and the breaks inside the elbow
        w_=L+rng.uniform(-.050,.045); th0=rng.uniform(-.9,.9); pts=[at(w_+.016*np.sin(2*u+i),th0+u)[0] for u in np.linspace(-1.1,1.1,7)]; p.cur=side+('UpperArm' if w_<L else 'LowerArm'); p.chain(np.array(pts),np.array([.002,.006,.0085,.0095,.0085,.006,.002]),k=.008,mat=DARK)
    p.cur=side+'LowerArm'; p.cone(b+d2*L2*end*.40-o2*.010,b+d2*L2*(end+.30)-o2*.030,flare*.60,flare*1.06,k=.006,mat=DARK,op=1)
    for i in range(3 if side=='Left' else 2): q,_=at(rng.uniform(.25,.62)*E,rng.uniform(0,6.28),.004); p.ell(q,(rng.uniform(.010,.020),.012,rng.uniform(.018,.034)),k=.005,mat=SINEW,op=1,yaw=rng.uniform(0,3),pitch=rng.uniform(-.7,.7))                                      # tears
def binding(p,a,b,t0,t1,r0,r1,rng,w=.0105,mat=DARK):          # linen wound round a limb: flat bands laid edge on edge, a few crossing
    d,f,o,L=frame(a,b); w=w*1.75; turns=(t1-t0)*L/(w*.98); th=np.linspace(0,turns*2*np.pi,int(turns*12)+2); T=np.linspace(t0,t1,len(th)); R=np.interp(T,[t0,t1],[r0,r1])-w*.90; q=a+d*(L*T)[:,None]+(f*np.cos(th)[:,None]+o*np.sin(th)[:,None])*R[:,None]+d*(.40*w*np.sin(th+1.3)+.12*w*np.sin(.37*th))[:,None]; p.chain(q,w*(1+.05*np.sin(th*.31+2)),k=.0020,mat=mat)
    for i in range(3): t=lerp(t0,t1,rng.uniform(.15,.75)); h=rng.uniform(0,6.28); x=np.linspace(0,1,9); R=np.interp(t,[t0,t1],[r0,r1])-w*.62; p.chain(np.stack([a+d*L*(t+.22*u*(t1-t0)*(1 if i%2 else -1))+(f*np.cos(h+u*3.2)+o*np.sin(h+u*3.2))*R for u in x]),w*.80,k=.0022,mat=mat)
def body():
    rng=np.random.default_rng(31); p=LP(); C=V(0,.012,1.235)
    p.cur='UpperChest'; p.ell(C,(.148,.120,.205),k=.03,mat=DARK); p.ell(V(0,.030,1.345),(.150,.080,.075),k=.05,mat=DARK); p.cur='Spine'; p.ell(V(0,.006,1.035),(.130,.108,.150),k=.05,mat=DARK); p.cur='Hips'; p.ell(V(0,-.004,.915),(.150,.118,.115),k=.05,mat=DARK)
    for i in range(30):                                    # the habit hangs from the shoulders and is gathered by the rope
        a0=rng.uniform(-1.25,1.25)+(np.pi if i%5==0 else 0); a1=a0*rng.uniform(.65,.95)+rng.normal(0,.12) if i%5 else a0+rng.normal(0,.15); t=np.linspace(0,1,8); an=a0+(a1-a0)*t; z=lerp(rng.uniform(1.24,1.385),1.000,t); Rz=np.interp(z,[1.0,1.10,1.235,1.33,1.40],[.985,.93,1.,.95,.74]); q=np.stack([np.sin(an)*.148*Rz,.012-np.cos(an)*.120*Rz,z],1); r=rng.uniform(.007,.0125)
        for j in range(7): p.cur='UpperChest' if z[j]>1.12 else 'Spine'; p.cone(q[j],q[j+1],r*[.35,.7,1,1,.95,.9,.85,.8][j],r*[.35,.7,1,1,.95,.9,.85,.8][j+1],k=.013,mat=DARK)
    th=np.linspace(0,2*np.pi,49)
    for ph,dz in((0,0),(np.pi,0),(1.,-.030),(1.+np.pi,-.030)): p.cur='Spine'; tw=th*17+ph; p.chain(np.stack([np.sin(th)*(.142+.0062*np.cos(tw)),.004-np.cos(th)*(.118+.0062*np.cos(tw)),.992+dz+.010*np.sin(th+.6+dz*9)+.0062*np.sin(tw)],1),.0072,k=.0022,mat=BONE)                       # two turns of rope
    for (x,l) in((.046,.30),(.064,.22)):                   # and its ends
        t=np.linspace(0,1,14); q=np.stack([x+.012*np.sin(t*4),-.128-.010*t+.004*np.sin(t*9),.982-l*t],1); p.cur='Hips'; p.chain(q,.0070+.0012*np.sin(np.arange(14)*2.4),k=.003,mat=BONE); p.ell(q[-1],(.0125,.0125,.0150),k=.004,mat=BONE)
    p.cur='Neck'; neck(p,.85,.9)
    for k_,(R,r,z,dy) in enumerate(((.074,.020,1.405,.004),(.066,.018,1.432,.002),(.082,.017,1.380,.006))): th=np.linspace(0,2*np.pi,23); p.cur='UpperChest' if k_==2 else 'Neck'; p.chain(np.stack([np.sin(th)*R*1.06,N[1]+.012+dy-np.cos(th)*R,z+.012*np.cos(th+k_)*-1+.006*np.sin(3*th+k_*2)],1),r*(1+.22*np.sin(2*th+k_*1.7)),k=.008,mat=DARK)          # the cowl, worn down round the neck
    sleeve(p,'Left',.56,.074,rng); sleeve(p,'Right',.72,.066,rng)
    for s,x in(('Left',1),('Right',-1)):                   # roots down the sleeves from the turf on the shoulders
        a,b=J[s+'UpperArm'],J[s+'LowerArm']; d,f,o,L=frame(a,b); o*=-1 if o[2]<0 else 1; p.cur=s+'UpperArm'
        for i in range(3): h=rng.uniform(-1.2,1.0); t=np.linspace(-.12,rng.uniform(.45,.95),11); p.chain(np.stack([a+d*L*u+(o*np.cos(h+.9*u+.25*np.sin(6*u+i))+f*np.sin(h+.9*u+.25*np.sin(6*u+i)))*(np.interp(u,[-.2,0,.3,1],[.060,.063,.060,.051])) for u in t]),np.linspace(rng.uniform(.0075,.0105),.0022,11),k=.004,mat=BONE)
    arm(p,'Left',.80,.80,claws=.013,rng=rng); arm(p,'Right',.80,.80,claws=.005,curl=.1,rng=rng)
    for s,t0 in(('Left',.55),('Right',.78)): p.cur=s+'LowerArm'; binding(p,J[s+'LowerArm'],J[s+'Hand'],t0-.12,1.02,.0262,.0232,rng,.0085)
    c=J['LeftHand']; mid=J['LeftMiddleProximal']; p.cur='LeftHand'; binding(p,c,mid,.05,.62,.030,.037,rng,.0085)
    for s in('Left','Right'):
        leg(p,s,.80,.85,nails=.010,rng=rng); a,b,c=J[s+'UpperLeg'],J[s+'LowerLeg'],J[s+'Foot']; d,f,o,L=frame(a,b); p.cur=s+'UpperLeg'; p.chain(crv([a+V(0,.006,.03),a+d*L*.5,a+d*L*.93],7),np.array([.068,.064,.059,.055,.051,.050,.052]),k=.022,mat=DARK)
        for i in range(8): t=rng.uniform(.25,.95); q=a+d*L*t; R=np.interp(t,[0,1],[.066,.051]); th=np.linspace(-1.3,1.3,7)+rng.uniform(0,6.28); s_=rng.uniform(-.03,.03); p.chain(np.stack([q+(f*np.cos(x_)+o*np.sin(x_))*R+d*s_*np.sin(x_-th[3]) for x_ in th]),np.array([.002,.006,.008,.0085,.008,.006,.002]),k=.011,mat=DARK)
        p.cur=s+'LowerLeg'; binding(p,b,c,.10 if s=='Left' else .30,.90,.0455 if s=='Left' else .0420,.0290,rng,.0150)
    return p
HC=O+V(.004,.016,.118); HP=-.10                             # the hat: where it sits, how far it dips over the eyes
TOK=((-1.25,1.05,1),(.75,1.,0),(1.10,1.2,1),(1.52,.95,0)); tokc=lambda x_:HC+np.sin(x_)*V(.0960,0,0)-np.cos(x_)*V(0,np.cos(HP),np.sin(HP))*.1140+V(0,-np.sin(HP),np.cos(HP))*.030
def skull():
    p=LP(); rng=np.random.default_rng(77); head(p,.88,nose=1.35,mouth=.30,lips=.75,brow=1.45,ears=1.15,eye=.90,jowl=.25,seed=12); p.cur='Head'
    p.chain(crv([O+V(0,-.092,.060),O+V(.0035,-.1105,.042),O+V(.0045,-.1200,.018),O+V(.003,-.1165,.006)],9),np.array([.0072,.0078,.0090,.0084,.0082,.0088,.0098,.0096,.0060]),k=.007,mat=SKIN)               # a road-worn, broken nose
    for x in(1,-1):                                        # crow's feet, the lines of the brow
        for i in range(3): p.chain(crv([O+V(x*.050,-.0735,.046-.006*i),O+V(x*.060,-.060,.048-.012*i),O+V(x*.067,-.045,.046-.017*i)],7),np.array([.001,.0022,.0026,.0026,.0024,.0018,.0008]),k=.004,mat=SKIN)
    q=lambda *c:O+V(*c)                                    # the root that found an eye
    p.chain(crv([q(-.030,-.050,.045),q(-.0315,-.092,.0435),q(-.040,-.108,.034),q(-.0475,-.102,.010),q(-.040,-.104,-.012),q(-.034,-.112,-.042),q(-.041,-.112,-.090),q(-.030,-.122,-.135)],21),np.interp(np.linspace(0,1,21),[0,.12,.5,1],[.0095,.0088,.0062,.0012])*(1+.12*np.sin(np.arange(21)*2.3)),k=.0035,mat=BONE); p.chain(crv([q(-.038,-.106,.037),q(-.058,-.082,.036),q(-.070,-.050,.020),q(-.070,-.030,-.016)],11),np.linspace(.0058,.0014,11),k=.003,mat=BONE); p.chain(crv([q(-.034,-.100,.044),q(-.026,-.103,.060),q(-.030,-.092,.080)],8),np.linspace(.0050,.0016,8),k=.003,mat=BONE)
    # the beard: roots, coarse and fine, out of the jaw and the lip
    for i in range(40):
        s=rng.uniform(-1,1); t=abs(s); x=np.sign(s); p.cur='Jaw'; a=O+(V(x*(.004+.050*t),-.088+.050*t**1.7,-.062+.034*t**1.5) if i%4 else V(x*(.006+.030*t),-.098+.020*t*t,-.036+.004*t)); L=rng.uniform(.10,.215)*(1-.52*t); d=V(x*.18*t+rng.normal(0,.05),-.50+.30*t,-1.); root(p,rng,a+V(0,.008,.006),d,L,rng.uniform(.0046,.0088)*(1-.25*t),9,.30,.16,int(rng.random()<.5),k=.0035,tip=.0020)
    for i in range(11): s=(i/10-.5)*2; p.cur='Head'; x=np.sign(s) if s else 1; root(p,rng,O+V(s*.022,-.100+.012*abs(s),-.0045),V(x*(.55+.4*abs(s)),-.28,-.75),rng.uniform(.045,.085),rng.uniform(.0036,.0052),7,.22,.18,0,k=.003,tip=.0018)
    # the hat
    p.cur='Head'; p.brim(HC,(.150,.232,.205),th=.0088,wave=.019,side=.088,back=-.030,front=-.036,yaw=.16,pitch=HP,k=.006,mat=DARK); up=V(0,-np.sin(HP),np.cos(HP)); bk=V(0,np.cos(HP),np.sin(HP))
    p.ell(HC+up*.030,(.089,.107,.074),k=.012,mat=DARK,yaw=.10,pitch=HP); p.ell(HC+up*.078+bk*.020+V(.014,0,0),(.066,.080,.048),k=.030,mat=DARK); p.ell(HC+up*.128+bk*-.010+V(-.012,0,0),(.030,.062,.026),k=.022,mat=DARK,op=1,yaw=.5)                    # crown, slumped back, creased
    p.ell(HC+V(-.225,.040,-.050),(.070,.016,.080),k=.006,mat=DARK,op=1,yaw=.35); p.ell(HC+V(.215,.085,-.050),(.038,.026,.07),k=.006,mat=DARK,op=1,yaw=.5); p.ell(HC+V(.165,-.035,-.035),(.013,.010,.050),k=.004,mat=DARK,op=1)                                 # torn, bitten, holed
    th=np.linspace(0,2*np.pi,45); tw=th*13
    for ph in(0,np.pi): p.chain(np.stack([HC+np.sin(x_)*V(.0905+.004*np.cos(w_+ph),0,0)-np.cos(x_)*bk*(.1085+.004*np.cos(w_+ph))+up*(.017+.004*np.sin(w_+ph)+.004*np.sin(x_*2)) for x_,w_ in zip(th,tw)]),.0050,k=.002,mat=BONE)                                         # a cord for a band
    for x_,s_,k_ in TOK:                                # lead tokens, one for every shrine: a ring, a rayed disc
        c=tokc(x_); n=nrm(np.sin(x_)*V(1,0,0)*1.1-np.cos(x_)*bk+up*.35); e1=nrm(np.cross(up,n)); e2=np.cross(n,e1); R=.0135*s_; p.tor(c,n,R,.0026,k=.0012,mat=BONE); p.ell(c,(R*.95,R*.95,R*.95),k=.001,mat=BONE) if False else None
        for j in range(3 if k_ else 2): a_=j*np.pi/(3 if k_ else 2)+.3; u=e1*np.cos(a_)+e2*np.sin(a_); p.cone(c-u*R,c+u*R,.0020,.0020,k=.0012,mat=BONE)
        p.ell(c,(.0048,.0048,.0048),k=.0015,mat=BONE)
    for i in range(7): a=rng.uniform(1.2,5.1); root(p,rng,HC+up*rng.uniform(.02,.09)+bk*.085*-np.cos(a)+V(np.sin(a)*.075,0,0),np.cos(a)*-bk+V(np.sin(a),0,0)*1.0-up*.35,rng.uniform(.09,.17),rng.uniform(.0036,.0060),9,.34,.25,1,k=.003,tip=.0018)      # and roots over the crown
    return p
PS=J['Prop_staff']
def staff():
    rng=np.random.default_rng(6); p=LP(); p.cur='Prop_staff'; z=np.linspace(.085,1.70,30); q=np.stack([PS[0]+.010*np.sin(z*5.1+.6)*ss(.0,.25,abs(z-PS[2])),PS[1]+.011*np.sin(z*3.9+2.)*ss(.0,.25,abs(z-PS[2])),z],1); r=np.interp(z,[.085,.14,.9,1.5,1.70],[.0065,.0105,.0128,.0145,.0190])*(1+.10*np.sin(z*41)); p.chain(q,r,k=.006,mat=BONE); top=q[-1]
    for i in range(9): j=int(rng.integers(3,27)); a=rng.uniform(0,6.28); u=V(np.cos(a),np.sin(a),.5); p.ell(q[j]+u*r[j]*.7,(.0085,.0085,.0100),k=.008,mat=BONE) if abs(z[j]-PS[2])>.13 else None                # knots
    p.ell(top+V(0,0,.012),(.030,.027,.034),k=.018,mat=BONE)
    for i in range(8): a=i*2.4; u=V(np.cos(a),np.sin(a),rng.uniform(.2,1.3)); root(p,rng,top+V(0,0,.010)+nrm(u)*.016,u,rng.uniform(.10,.21),rng.uniform(.0085,.0125),9,.36,.05 if i%3 else -.08,1,k=.009,tip=.0024)              # cut from a living tree, and it went back to growing
    for i in range(4): a=i*1.7+.4; j=[22,18,8,5][i]; root(p,rng,q[j],V(np.cos(a),np.sin(a),-.4),rng.uniform(.05,.10),.0042,7,.5,.25,1,k=.004)
    a=V(PS[0],PS[1],PS[2]+.115); b=V(PS[0],PS[1],PS[2]-.105); binding(p,a,b,.0,1.,.0172,.0172,rng,.0075)
    return p
PARTS=dict(body=(body,(-.76,-.36,-.02),(.80,.30,1.56),.0040,17300),head=(skull,(-.30,-.32,1.20),(.32,.30,1.86),.0025,9800),turf=(turf,(-.36,-.26,.52),(.38,.36,1.56),.0033,8200),candle=(candle,(-.10,-.06,1.20),(.26,.36,1.66),.0018,2000),staff=(staff,(-.86,-.30,.04),(-.28,.28,2.02),.0026,2300))
DENS=dict(body=.92,head=1.65,turf=1.05,candle=1.7,staff=.9); WBLEND=dict(body=.013,head=.006,turf=.030,candle=.02,staff=.01); WSMOOTH=dict(body=10,head=4,turf=14,candle=0,staff=0)
def grain(pc,p,f1,f2,s=3.1): return (lic(p,pc.vol,f1,s,.012*46/f1*.45,11)-.5)/.105,(lic(p,pc.vol,f2,s+5,.006*120/f2*.8,9)-.5)/.105
def height(pc,p,w):
    if pc.name=='turf':
        n=noise(p,60,2.2,4)-.5; c1,c2=worley(p,85,4.4); crumb=1-ss(.0,.34,c1); fib,_=grain(pc,p,210,300); st=noise(p,34,8.8,3)-.5; m=dict(n=n,crumb=crumb,fib=fib,st=st,crack=1-ss(.0,.10,c2-c1)); return w[:,0]*(.0050*n+.0016*crumb+.0012*np.clip(fib,-1.5,1.5))+w[:,1]*(.0050*n+.0026*crumb)+w[:,2]*(.0006*fib+.0012*n)+w[:,4]*(.0030*st+.0010*n),m
    if pc.name in('candle','staff'):
        n=noise(p,60 if pc.name=='candle' else 34,2.2,3)-.5; fib,f2=grain(pc,p,170,330); ck=np.abs(noise(p*A((1,1,.16),F) if pc.name=='staff' else p,95,1.8,3)-.5); m=dict(n=n,fib=fib,crack=1-ss(.002,.030,ck)); return (w[:,2]*(.0009*n) if pc.name=='candle' else w[:,2]*(.0009*fib+.0016*n-.0016*m['crack'])+w[:,4]*(.0012*n+.0004*f2)),m
    hh,m=flesh.relief(pc,p,w*A((1,1,0,1,0),F),DS,1.9 if pc.name=='head' else 1.,veins=.7,crease=1.2,rough=.9); f1=noise(p,26,2.7,3)-.5; pi_=noise(p,300,6.6,2)-.5; we=0; fib,f2=grain(pc,p,190,330); m['f1']=f1; m['pile']=pi_; m['rfib']=fib; wo=.0040*f1+.00045*pi_+.0004*f2*ss(-.1,.3,f1); return hh+w[:,4]*wo+w[:,2]*(.0006*fib+.0010*(noise(p,70,3.3,2)-.5)),m
FL=col(1.,.62,.20); EYE=O+V(.0312,-.0740,.0425)
def paint(pc,p,m,w,gn,av):
    W_=[w[:,i:i+1] for i in range(5)]; n1=noise(p,8,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,17,2.4,4)[:,None]; cav=ss(.18,.80,av)[:,None]; e=np.zeros((len(p),3),F); earth=mix(col(.022,.016,.012),col(.085,.058,.038),ss(.28,.72,n2))*(.75+.5*n1); fd=np.min([np.linalg.norm(p-(q+CA*.020).astype(F),axis=1) for q in WICK],0)[:,None]; lit=np.exp(-fd/.040)
    if pc.name in('turf',):
        out=np.stack([p[:,0]*.9,p[:,1]+.06,(p[:,2]-1.22)*.25+.02],1); out/=np.linalg.norm(out,axis=1,keepdims=True); up=ss(.12,.62,(gn*out).sum(1)+.35*(n2[:,0]-.5))[:,None]; blade=ss(-.6,1.6,m['fib'])[:,None]; gr=mix(col(.060,.056,.028),col(.250,.205,.105),blade*.7+.3*n2); gr=mix(gr,mix(col(.030,.040,.018),col(.085,.105,.045),n2),ss(.50,.66,n3)*.8); gr=mix(gr,col(.30,.27,.18),ss(.60,.74,noise(p,23,5.,3))[:,None]*.45)
        t=mix(earth,gr,up*(1-.40*ss(.6,1.,m['crumb'][:,None]))); rt=mix(col(.155,.105,.066),col(.42,.325,.215),ss(.25,.75,n1*.5+.5*n2))*(.80+.16*np.clip(m['fib'][:,None],-1.5,1.5)); rt=mix(rt,earth,ss(.48,.70,n3)*.65); st=mix(col(.105,.100,.108),col(.235,.225,.225),ss(.3,.7,n2)); st=mix(st,col(.33,.33,.27),ss(.56,.64,noise(p,60,7.,3))[:,None]*.6); a=W_[0]*t+W_[1]*earth+W_[2]*rt+W_[4]*st; a=a*(.28+.72*cav); r=.95*w[:,0]+.97*w[:,1]+.80*w[:,2]+.82*w[:,4]; e+=FL*lit*lit*.10*a*8
        return a,r,e
    if pc.name=='candle':
        wx=mix(col(.42,.34,.215),col(.66,.575,.42),ss(.25,.7,n2)); wx=mix(wx,col(.16,.11,.07),ss(.52,.72,n3)*.55); a=W_[2]*wx+W_[1]*col(.02,.015,.012)+W_[3]*col(.05,.03,.01); a=a*(.45+.55*cav); tip=np.min([np.linalg.norm(p-(q+CA*.024).astype(F),axis=1) for q in WICK],0)[:,None]; e+=W_[3]*(mix(col(1.,.50,.10),col(1.,.86,.52),ss(.020,.006,tip))*1.0)+W_[2]*col(1.,.46,.12)*(np.exp(-fd/.017)*.80); return a,(.42*w[:,2]+.8*w[:,1]+.5*w[:,3]+.1*n2[:,0]),e
    wood=mix(col(.150,.103,.066),col(.40,.31,.205),ss(.22,.78,n1*.45+.55*n2)); lin=mix(col(.115,.090,.062),col(.40,.335,.235),ss(.2,.8,n2*.6+.4*n1)); lin=mix(lin,earth*1.4,ss(.42,.66,n3)*.7)
    if pc.name=='staff':
        t=ss(1.55,1.78,p[:,2:3]); wd=mix(wood*.52,wood,t)*(.82+.16*np.clip(m['fib'][:,None],-1.5,1.5)); wd=mix(wd,wd*.30,m['crack'][:,None]*.8*(1-t)); wd=mix(wd,earth,ss(.35,.10,p[:,2:3])*.8); a=(W_[2]*wd+W_[4]*lin)*(.30+.70*cav); return a,.74*w[:,2]+.93*w[:,4]+0*n1[:,0],e
    a,r=flesh.dead(p,m,w*A((1,1,0,1,0),F),av,pale=(.385,.315,.235),deep=(.170,.130,.105),bruise=(.150,.070,.075),mould=(.150,.140,.095),dirt=np.maximum(ss(.50,.70,np.abs(p[:,0])+.1*(n1[:,0]-.5))*.75,ss(.35,.02,p[:,2]+.12*(n1[:,0]-.5))*.9) if pc.name=='body' else ss(.50,.72,n3[:,0])*.45,blot=.40)
    wool=mix(col(.026,.024,.028),col(.098,.085,.084),ss(.25,.75,n1*.5+.5*(m['f1'][:,None]+.5)))*(.72+.60*(m['pile'][:,None]+.5)); wool=mix(wool,earth*1.2,ss(.50,.68,n3)*.7); s2=.9+.03*n2[:,0]
    if pc.name=='body':
        limb=np.maximum(ss(.385,.395,np.abs(p[:,0]))*0,0)[:,None]; isl=np.zeros(len(p),F)
        for s,t0 in(('Left',.50),('Right',.755)): b,c=J[s+'LowerArm'],J[s+'Hand']; d,_,_,L=frame(b,c); t=((p-b)@d)/L; rr=np.linalg.norm(p-b-np.outer((p-b)@d,d),axis=1); isl=np.maximum(isl,((t>t0)&(rr<.047)).astype(F)); b,c=J[s+'LowerLeg'],J[s+'Foot']; d,_,_,L=frame(b,c); t=((p-b)@d)/L; isl=np.maximum(isl,(t>.05).astype(F)*(np.sign(p[:,0])==np.sign(b[0])))
        lm=isl[:,None]; low_=ss(.45,.05,p[:,2:3]); cl=mix(wool,mix(lin,earth*1.3,low_*.75),lm); rp=mix(col(.090,.064,.040),col(.260,.190,.115),n2)*(.8+.2*np.clip(m['rfib'][:,None],-1,1)); a=a+W_[4]*cl*(.28+.72*cav)+W_[2]*np.where((np.abs(p[:,0:1])>.13)&(np.abs(p[:,0:1])<.40)&(p[:,2:3]>1.06),wood*(.80+.16*np.clip(m['rfib'][:,None],-1.5,1.5)),np.where(np.abs(p[:,0:1])>.45,mix(col(.10,.075,.05),col(.30,.24,.165),n2),np.where(p[:,2:3]<.25,mix(col(.06,.045,.032),col(.22,.17,.12),n2),rp)))*(.3+.7*cav); r=r+s2*w[:,4]+.85*w[:,2]; return a,r,e
    hat=ss(O[2]+.085,O[2]+.112,p[:,2:3]-(p[:,1:2]-HC[1])*.14); felt=mix(col(.022,.020,.023),col(.082,.070,.068),ss(.25,.75,n1*.55+.45*n2))*(.75+.5*(m['pile'][:,None]+.5)); felt=mix(felt,earth*1.5,ss(.46,.64,n3)*.75); felt=mix(felt,col(.17,.155,.125),ss(.60,.72,noise(p,9,9.,4))[:,None]*.5)
    lead=mix(col(.13,.135,.155),col(.40,.41,.45),ss(.35,.8,n2*.5+.5*cav)); band=(np.abs((p-HC.astype(F))@V(0,-np.sin(HP),np.cos(HP)).astype(F)-.017)<.0135)[:,None]&(m['rfib'][:,None]>-99); dt=np.min([np.linalg.norm(p-tokc(x_[0]).astype(F),axis=1) for x_ in TOK],0)[:,None]; tok=ss(.0195,.0165,dt)*hat; cord=mix(col(.07,.05,.034),col(.21,.155,.10),n2)
    rt=mix(wood*1.05,mix(cord,lead,tok),hat*np.maximum(band.astype(F),tok)); teeth=(np.linalg.norm(p-(O+V(0,-.078,-.022)).astype(F),axis=1)<.026)[:,None]; rt=np.where(teeth&(np.abs(p[:,1:2]-(O[1]-.078))<.018)&(np.abs(p[:,2:3]-(O[2]-.030))<.022),mix(col(.22,.165,.10),col(.42,.34,.23),n2),rt); rt=rt*(.80+.16*np.clip(m['rfib'][:,None],-1.5,1.5))
    tf=mix(earth,mix(col(.060,.056,.028),col(.23,.19,.10),n2),ss(.0,.5,gn[:,2:3])); a=a*(1-hat)+hat*W_[0]*tf*(.3+.7*cav)+W_[4]*felt*(.26+.74*cav)+W_[2]*rt*(.26+.74*cav); r=np.where(hat[:,0]>.5,w[:,0]*.95+w[:,3]*.5+w[:,1]*.8,r)+w[:,4]*.92+w[:,2]*(.74-.30*tok[:,0])
    iris=np.linalg.norm(p-(EYE+V(0,-.0112,0)).astype(F),axis=1); k=(ss(.0070,.0040,iris)*1.0+.22*ss(.0130,.008,iris))*w[:,3]*(np.linalg.norm(p-EYE.astype(F),axis=1)<.02); e+=mix(col(1.,.52,.14),col(1.,.80,.40),ss(.5,1.,k)[:,None])*k[:,None]; return a,r,e
# ------------------------------------------------ cloth: the habit's skirt with real folds, and the dead grass of the turves
def plait(f,T,ph):                                         # hanging wool: round ridges, sharp valleys, few and unequal; two run into one toward the hem
    w=f+.17*np.sin(1.7*f+ph)+.08*np.sin(4.3*f+2.3*ph)+.10*T*np.sin(1.1*f+1.9*ph); a=2*np.abs(np.sin(6.5*w+ph))**.75-1; b=2*np.abs(np.sin(3.9*w+1.3*ph))**.80-1; return (a*(1-.60*T)+b*.75*T)*(.66+.34*np.sin(2.1*f+3*ph))
HB=(.12,2*np.pi-.50,.004,.500,.7)
def cloth():
    rng=np.random.default_rng(2)
    def skirt(z0,l,rx,ry,fx,fy,p0,p1,u0,u1,rows,cols,ph,amp,ragged=.10):
        U,T=grid(rows,cols); f=p0+U*(p1-p0); fo=plait(f,T,ph); q=T**.75; k=amp*(.18+.82*q); bu=ss(0,.24,T); X=np.sin(f)*(rx+.052*bu+fx*q+k*fo); Y=H[1]+.008-np.cos(f)*(ry+.030*bu+fy*q+k*fo); Z=z0-l*T*(1+ragged*np.sin(f*1.0+.9)+.05*np.sin(3*f+ph))+.010*np.sin(f+.6)*(1-T)-.010*fo*T
        L=ss(-.42,.42,np.sin(f)); a=ss(.02,.50,T); lo=ss(.50,1.,T)*.62; sheet(np.stack([X,Y,Z],-1),np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=1-a*.92,LeftUpperLeg=a*.92*L*(1-lo),RightUpperLeg=a*.92*(1-L)*(1-lo),LeftLowerLeg=a*.92*L*lo,RightLowerLeg=a*.92*(1-L)*lo))
    skirt(.985,.70,.142,.116,.045,.080,.12,2*np.pi-.50,.004,.500,15,105,.7,.029)
    skirt(.982,.52,.133,.108,.050,.055,-.95,1.05,.504,.640,9,33,2.2,.016,.0)                                   # the shirt under it, where the habit falls open
    def tuft(a,d,l,wd,cell,bend,bone):                    # a blade card, bent over
        d=nrm(d); s=nrm(np.cross(d,rng.normal(0,1,3))); g=nrm(V(*rng.normal(0,.6,2),-.9)); U,T=grid(4,2); P=a+(U-.5)[...,None]*2*wd*s*(1+.35*T)[...,None]+d*(l*T)[...,None]+g*(l*bend*T**2)[...,None]; u0=.646+(cell%7)*.050; sheet(P,np.stack([u0+.001+U*.048,1-.004-T*(FOOT-.012)],-1),W_(U.shape,**{bone:np.ones_like(U)}))
    for i,s in enumerate(SODS):
        for j in range(8 if s[0][2]>1.12 else 5): x,z=rng.uniform(-.92,.92,2); a=sod_at(s,x,.80,z); out=nrm(sod_at(s,x,2.,z)-a); tuft(a-out*.006,out*.75+V(0,.35,.55)+rng.normal(0,.22,3),rng.uniform(.045,.105),rng.uniform(.022,.034),int(rng.integers(0,7)),rng.uniform(.15,.55),s[6])
        for x in np.linspace(-.85,.85,4): a=sod_at(s,x+rng.uniform(-.1,.1),.45,-.90); out=nrm(sod_at(s,x,2.,-1.)-sod_at(s,x,0,-1.)); tuft(a,out*.55+V(0,.1,-.9)+rng.normal(0,.15,3),rng.uniform(.05,.10),rng.uniform(.024,.034),int(rng.integers(0,7)),.3,s[6])          # and it hangs over the edges
def paint_cloth(X,Y,N_n):
    H_,S_=X.shape; iso=lambda k,z,o=3:N_n(2.6*k,.72*k,z,o); f0=iso(3.2,2.,4); f1=iso(11,5.,3); f2=iso(42,7.,3); f3=iso(150,3.,2); th=.5+.5*np.sin(X*S_*np.pi/3+2*f2)*np.sin(Y*H_*np.pi/3+2*f1); mx=lambda a,b,t:a*(1-t[...,None])+b*t[...,None]; C3=lambda *c:np.array(c,F)
    a=mx(C3(.026,.024,.028),C3(.092,.080,.080),ss(.25,.75,f0*.45+.35*f1+.2*f2))*(.80+.10*th+.40*(f3-.5))[...,None]; a=mx(a,C3(.13,.115,.105),ss(.60,.70,f1)*ss(.45,.6,f3)*.35); mud=ss(.42,.98,Y+.55*(f0-.5)+.25*(f1-.5)); a=mx(a,C3(.060,.043,.030)*1.0,mud*(.55+.45*ss(.3,.7,f2))); a=mx(a,C3(.115,.088,.062),mud*ss(.58,.72,f2)*.6)      # wool, worn pale on the ridges, dried mud to the knee
    pf=plait(HB[0]+(X-HB[2])/(HB[3]-HB[2])*(HB[1]-HB[0]),Y,HB[4]); a=a*(.36+.64*ss(-.75,.55,pf))[...,None]; a=mx(a,a*1.55,ss(.45,.95,pf)*ss(.35,.65,f1)*.6)      # dark in the valleys, rubbed on the ridges
    for sx in(.112,.243,.371): d=np.abs(X-sx-.004*np.sin(Y*9+sx*70)); a=mx(a,C3(.018,.016,.018),np.exp(-(d/.0010)**2)*.9)                                             # seams
    pt=(np.abs(X-.205-.004*np.sin(Y*30))<.026)&(np.abs(Y-.50-.02*np.sin(X*140))<.13); pe=pt&((np.abs(np.abs(X-.205)-.0235)<.0022)|(np.abs(np.abs(Y-.50)-.112)<.010))&(np.sin(X*1500)*np.sin(Y*230)>-.15); a[pt]=(a*C3(1.75,1.45,1.15))[pt]; a[pe]=C3(.24,.20,.14)       # a patch somebody put on for the road
    ro=.95+0*X; edge=.93+.30*np.minimum(N_n(17,0.,5.,2)-.42,.10)+.10*(N_n(60,0.,6.,2)-.5)+.05*(N_n(330,2.,3.,2)-.5); al=(Y<edge).astype(F); al[(N_n(26,5.,7.,3)>.715)&(Y>.30)]=0; h=(f1*1.6+f2*1.3+f3*.65+th*.07+pt*.5+pe*.6).astype(F)
    sh=(X>.502)&(X<.643); c0=mx(C3(.060,.050,.038),C3(.185,.155,.112),ss(.25,.75,f0*.4+.35*f1+.25*f2))*(.80+.40*(f3-.5)+.06*th)[...,None]; c0=mx(c0,C3(.045,.032,.023),ss(.40,1.,Y+.5*(f1-.5))*.8); ps=plait(-.95+(X-.504)/.136*2.,Y,2.2); a[sh]=(c0*(.42+.58*ss(-.75,.55,ps))[...,None])[sh]; h[sh]=(f1*1.4+f2+f3*.6)[sh]
    g=X>.6445; V_=1-Y; al[g]=0; rng=np.random.default_rng(9); c=np.zeros_like(a); hh=np.zeros_like(h); n=N_n(400,14,3.,2)      # grass: blades drawn into seven cells, roots at the foot of the map
    for k in range(7):
        x=(X-.646-k*.050)/.050
        for b_ in range(17):
            x0=rng.uniform(.16,.84); L=rng.uniform(.45,.98); bd=rng.uniform(-.30,.30); wd=rng.uniform(.016,.036); t=V_/L; cx=x0+bd*t*t+.02*np.sin(7*t+b_); m=(np.abs(x-cx)<wd*np.clip(1-t,0,1)**.6)&(t<1)&(x>.01)&(x<.99); cc=mix(np.array([.055,.046,.026],F),np.array([.36,.30,.165],F)*rng.uniform(.55,1.1),np.clip(t*1.2,0,1)[...,None])*(.75+.5*n[...,None]); cc=cc if b_%5 else cc*np.array([.55,.72,.45],F); c[m]=cc[m]; al[m]=1; hh[m]=(1-np.abs(x-cx)/wd)[m]
    a[g]=c[g]; h[g]=hh[g]*1.2; ro[g]=.85; return a,ro,al,h
