"""The Husk: there was no room left in the Ossuary, so they sank him in the fen under three stones, for the eyes, the mouth and the heart, and tied him down. He came up.
The mouth-stone is still in his jaws, one eye-stone has grown in, the heart-stone went through him; he dragged the big one up by its rope and it is his right hand now. Through the hole you see what is left inside: an ember knotted to the spine."""
from anatomy import *
import flesh; from flesh import col,mix
NAME='husk'; FOOT=.24; MATERIALS=('Flesh','Sacking'); CLAY=[(.40,.31,.27),(.20,.07,.06),(.62,.53,.40),(1.,.55,.12),(.22,.21,.22)]
H,S0,UC,N,HD=J['Hips'],J['Spine'],J['UpperChest'],J['Neck'],J['Head']; O=HD+V(0,-.022,-.012); nrm=lambda q:A(q,float)/np.linalg.norm(q)
KN=UC+V(0,.108,.044); HO=V(.018,-.155,1.225)               # the ember-knot (the fight strikes it from behind, there) and the hole the heart-stone left
CS=V(-.612,-.030,.893); SA=nrm(J['RightMiddleProximal']-J['RightHand'])          # the stone that is his fist
def fist(p,rng):                                           # a hand gone thick with water: sausage fingers, split nails
    G=lambda n:J['Left'+n].copy(); c=G('Hand'); d=nrm(G('MiddleProximal')-c); pal=np.cross(d,G('IndexProximal')-G('LittleProximal')); pal=nrm(pal); pal*=-1 if np.dot(pal,V(-1,0,-1))<0 else 1
    p.cur='LeftHand'; p.ell(c+d*.058-pal*.002,(.050,.046,.050),k=.024,mat=SKIN); p.ell(c+d*.045+pal*.018,(.036,.036,.040),k=.020,mat=SKIN)
    for n,r in(('Index',.0165),('Middle',.0175),('Ring',.0165),('Little',.0145)):
        a,b,e=G(n+'Proximal'),G(n+'Intermediate'),G(n+'Distal'); u=nrm(e-b); t=e+u*.026+pal*.004; p.cur='LeftHand'; p.chain([c+d*.030+(a-c-d*.1)*.3,a-pal*.004],[.017,r*1.16],k=.012,mat=SKIN); p.cur='Left'+n+'Proximal'; p.ell(a-pal*.005,(r*1.20,)*3,k=.007,mat=SKIN); p.chain([a,lerp(a,b,.5)+pal*.004,b],[r*1.05,r*1.06,r*.98],k=.006,mat=SKIN)
        p.cur='Left'+n+'Intermediate'; p.ell(b-pal*.0035,(r*1.06,)*3,k=.004,mat=SKIN); p.chain([b,lerp(b,e,.5)+pal*.003,e],[r*.97,r*.98,r*.90],k=.005,mat=SKIN); p.cur='Left'+n+'Distal'; p.ell(e-pal*.002,(r*.97,)*3,k=.004,mat=SKIN); p.chain([e,lerp(e,t,.6),t],[r*.90,r*.88,r*.66],k=.005,mat=SKIN)
        q=crv([t-u*.018-pal*r*.62,t-pal*r*.50+u*.002,t+u*rng.uniform(.012,.030)-pal*r*.10],6); p.chain(q,np.interp(np.linspace(0,1,6),[0,.6,1],[.0082,.0078,.0022]),k=.0022,mat=BONE)
    a,b,e=G('ThumbMetacarpal'),G('ThumbProximal'),G('ThumbDistal'); p.cur='LeftThumbMetacarpal'; p.chain([c+d*.010,a,b],[.026,.025,.020],k=.014,mat=SKIN); p.cur='LeftThumbProximal'; p.chain([b,e],[.0195,.0180],k=.006,mat=SKIN); p.cur='LeftThumbDistal'; u=nrm(e-b); p.chain([e,e+u*.024],[.0180,.0130],k=.005,mat=SKIN); p.chain([e+u*.010-pal*.010,e+u*.030-pal*.008,e+u*.046],[.0090,.0084,.0024],k=.0025,mat=BONE)
def limb(p,a,b,rr,k=.03,mat=SKIN): p.chain(np.linspace(a,b,len(rr)),A(rr,float),k=k,mat=mat)
def body(cut=True,arms=True):
    rng=np.random.default_rng(41); p=LP(); torso(p,.10,1.9,.85,ribs=8,rng=rng)
    p.cur='UpperChest'; p.ell(V(0,.012,1.245),(.238,.188,.178),k=.050,mat=SKIN); p.ell(V(.030,.130,1.385),(.175,.118,.120),k=.055,mat=SKIN); p.ell(V(-.135,.112,1.405),(.142,.120,.118),k=.050,mat=SKIN); p.ell(V(-.02,.120,1.245),(.215,.082,.150),k=.05,mat=SKIN)          # the back is a hill, higher over the arm that drags
    p.cur='Spine'; p.ell(V(0,-.038,1.035),(.226,.200,.140),k=.055,mat=SKIN); p.cur='Hips'; p.ell(V(.012,-.082,.930),(.205,.168,.100),k=.045,mat=SKIN); p.ell(V(0,.030,.900),(.190,.135,.105),k=.050,mat=SKIN)         # the belly, slack and full of water, hangs over the rope
    for x,s in((1,'Left'),(-1,'Right')):
        a,b,c=J[s+'UpperArm'],J[s+'LowerArm'],J[s+'Hand']; m=1.24 if x>0 else 1.36; d,f,o,L=frame(a,b); d2,f2,o2,L2=frame(b,c); o*=-1 if np.dot(o,V(x,0,.5))<0 else 1
        p.cur='UpperChest'; p.chain([V(x*.02,.030,1.470),V(x*.105,.040,1.430),a+V(0,.012,.050)],[.070,.080,.066],k=.050,mat=SKIN); p.ell(V(x*.128,-.108,1.300),(.104,.070,.072),k=.030,mat=SKIN,yaw=x*.35)          # traps like a yoke, slabs of chest
        p.ell(V(x*.170,.085,1.200),(.060,.080,.120),k=.045,mat=SKIN)
        if not arms: continue
        if x>0: arm(p,s,.10,1.75,claws=0.,rng=rng)
        p.cur=s+'UpperArm'; p.ell(a+V(x*.034,.004,.004),(.074*m,.078*m,.084*m),k=.032,mat=SKIN); limb(p,a+d*.02,b-d*.01,A([.060,.062,.057,.050])*m); mus(p,[a+f*.030+d*.03,a+d*L*.52+f*.040,b+f*.022],.036*m,k=.018,a=.4,b=.35); mus(p,[a-f*.028+d*.03+o*.01,a+d*L*.48-f*.036+o*.016,b-f*.030],.036*m,k=.018,a=.45,b=.4)
        p.cur=s+'LowerArm'; p.ell(b-f2*.030,(.026,.024,.032),k=.020,mat=SKIN); limb(p,b,c,A([.050,.060,.059,.052,.043,.037])*m); mus(p,[b+f2*.010+o2*.018,b+d2*L2*.30+f2*.026+o2*.020,c+f2*.006],.030*m,k=.016,a=.5,b=.3,peak=.36); mus(p,[b-f2*.016-o2*.014,b+d2*L2*.32-f2*.020-o2*.022,c-f2*.010],.028*m,k=.016,a=.5,b=.3,peak=.36)
        for i in range(4): h=rng.uniform(-1.6,1.6); t=np.linspace(.02,.95,8); p.chain(np.stack([b+d2*L2*u+(f2*np.cos(h+u)+o2*np.sin(h+u))*np.interp(u,[0,.3,1],[.050,.056,.036])*m for u in t]),rng.uniform(.0030,.0050)*np.array([.5,1,1.1,1,1.1,1,.9,.5]),k=.007,mat=SKIN)            # veins like roots
    if arms: p.cur='RightHand'; limb(p,J['RightHand'],J['RightHand']+SA*.05,[.046,.050]); fist(p,rng)
    p.cur='Neck'; limb(p,N+V(0,.024,-.05),HD+V(0,.034,.004),[.108,.098,.080],k=.045)
    for i in range(3): p.chain(crv([V(-.075,.052,1.445+.020*i),V(0,.086-.004*i,1.452+.024*i),V(.075,.052,1.445+.020*i)],7),np.array([.010,.015,.017,.018,.017,.015,.010]),k=.014,mat=SKIN)                       # rolls at the nape
    for i in range(6): z=1.115-.028*i; p.cur='Spine' if i<4 else 'Hips'; w_=.190+.013*i; sg=rng.uniform(-.012,.012); th=np.linspace(-1.05,1.05,11); p.chain(np.stack([np.sin(th)*w_*1.07,-.036-np.cos(th)*(.194+.010*np.sin(i)),z-.022*np.cos(th)+sg*np.sin(th*2)],1),np.interp(np.linspace(0,1,11),[0,.3,.7,1],[.003,.009,.010,.003]),k=.012,mat=SKIN)               # slack hide in folds
    for s,x in(('Left',1),('Right',-1)):
        leg(p,s,.10,1.45,nails=.014,rng=rng); a,b,c,t=J[s+'UpperLeg'],J[s+'LowerLeg'],J[s+'Foot'],J[s+'Toes']; d,f,o,L=frame(a,b); d2,f2,o2,L2=frame(b,c); p.cur=s+'UpperLeg'; limb(p,a+V(0,.010,.02),b,[.112,.110,.099,.084,.076],k=.035,mat=DARK)
        for i in range(12): u=rng.uniform(.12,1.0); h=rng.uniform(0,6.28); th=np.linspace(-1.4,1.4,8)+h; R=np.interp(u,[0,1],[.110,.077]); s_=rng.uniform(-.045,.045); p.chain(np.stack([a+d*L*u+(f*np.cos(y)+o*np.sin(y))*R+d*s_*np.sin(y-h) for y in th]),np.array([.003,.007,.010,.012,.012,.010,.007,.003]),k=.012,mat=DARK)               # sodden breeches, wrung round the leg
        p.cur=s+'LowerLeg'; e=.42 if x>0 else .24; limb(p,b,b+d2*L2*e,[.077,.076,.081,.086],k=.020,mat=DARK); p.cone(b+d2*L2*(e-.05),b+d2*L2*(e+.12),.070,.085,k=.006,mat=DARK,op=1); limb(p,b+d2*L2*.10,c-d2*.01,[.060,.071,.068,.057,.048,.046],k=.020); mus(p,[b-f2*.024,b+d2*L2*.30-f2*.052,b+d2*L2*.70-f2*.026],.046,k=.020,a=.5,b=.3,peak=.42)
        p.cur=s+'Foot'; p.ell(V(c[0]+x*.002,c[1]-.052,.036),(.056,.086,.038),k=.026,mat=SKIN); p.ell(V(c[0],c[1]+.022,.036),(.040,.040,.036),k=.024,mat=SKIN)
        for i in range(5): m0=V(t[0]-x*.030+x*i*.0190,t[1]+.010+.0070*max(i-1,0),.0190); p.cur=s+'Toes'; big=1.4 if i==0 else 1.; p.chain([m0,m0+V(x*(i-1.5)*.003,-.044+.004*i,-.004)],[.0135*big**.5,.0118*big**.5],k=.006,mat=SKIN)
    if not cut: return p
    # what the heart-stone did: chest stove in, belly split under it
    p.cur='UpperChest'; p.ell(HO-V(0,.012,.008),(.118,.150,.132),k=.016,mat=SINEW,op=1,yaw=.12); p.ell(V(.004,-.020,1.185),(.100,.105,.118),k=.018,mat=SINEW,op=1); p.cur='Spine'
    q=crv([(.022,-.226,1.125),(.004,-.246,1.060),(.026,-.250,.995),(.012,-.246,.930)],9)
    for i in range(8): p.cone(q[i],q[i+1],*(np.interp([i/8,(i+1)/8],[0,.4,1],[.046,.028,.005])),k=.010,mat=SINEW,op=1)
    p.cur='UpperChest'; p.ell(KN+V(0,.070,.004),(.078,.072,.088),k=.018,mat=SINEW,op=1)                                                            # and out between the shoulder blades
    for i in range(9): u=i/8; z=lerp(1.035,1.335,u); p.cur='Spine' if u<.25 else 'UpperChest'; y=np.interp(z,[1.03,1.12,1.20,1.335],[.050,.062,.066,.050])+rng.uniform(-.004,.004); p.ell(V(rng.uniform(-.005,.005),y,z),(.021,.019,.0155),k=.004,mat=BONE); [p.chain([V(0,y,z),V(x*.034,y+.012,z+.006)],[.010,.006],k=.004,mat=BONE) for x in(1,-1)]             # his spine, from the front
    p.cur='UpperChest'
    p.ell(KN+V(0,-.010,0),(.036,.050,.044),k=.004,mat=EMBER); p.ell(KN+V(.018,.012,.022),(.026,.032,.026),k=.006,mat=EMBER); p.ell(KN+V(-.018,.010,-.020),(.026,.034,.027),k=.006,mat=EMBER)
    for i in range(9):                                     # sinew tied over the coal, and tied again
        h=i*2.4; t=np.linspace(0,2.6,9); u=nrm(V(np.cos(h),.10*np.sin(i*3.),np.sin(h))); w_=nrm(np.cross(u,(0,1,0))+V(0,rng.uniform(-.3,.3),0)); q=np.stack([KN+V(0,-.004,0)+(u*np.cos(y)+V(0,1,0)*np.sin(y))*A((.047,.060,.054))+w_*.022*np.sin(y*2+i) for y in t]); p.chain(q,np.interp(np.linspace(0,1,9),[0,.5,1],[.0095,.0062,.0095])*rng.uniform(.75,1.2),k=.0035,mat=SINEW)
        e=KN+u*A((.095,0,.100))+V(0,.030,0); p.chain([q[0],lerp(q[0],e,.5)+V(0,.010,0),e],[.0095,.0080,.0110],k=.008,mat=SINEW)
    for x in(1,-1):                                        # ribs: stove in on his left, burst outward on his right
        for i in range(5):
            z=1.318-.041*i; a=V(x*(.140+.006*i),-.060,z+.020); l=(1.,.72,.95,.55,.85)[i] if x>0 else (.70,1.,.62,.95,.6)[i]; r=.0125-.0005*i
            q=crv([a+V(x*.022,.050,.012),a,V(x*(.122-.016*l),-.128-.030*(x<0),z),V(x*(.112-.066*l),(-.090+.020*i%.03) if x>0 else -.222-.012*l,z-.018+rng.uniform(-.008,.008))],10); n_=int(10*(.62+.38*l)); p.chain(q[:n_],np.interp(np.linspace(0,1,n_),[0,.3,.85,1],[r,r*1.05,r*.92,r*.45]),k=.0045,mat=BONE); e=q[n_-1]; u=nrm(q[n_-1]-q[n_-2]); p.chain([e-u*.006,e+u*.012+V(0,0,.004)],[r*.70,.0014],k=.002,mat=BONE)
    for i in range(30):                                    # the lips of it, thick and curled, with rags of hide
        h=i/30*2*np.pi+rng.uniform(-.06,.06); h2=h+rng.uniform(.25,.45); R=lambda y,s_:V(HO[0]+np.cos(y)*.116*s_,0,HO[2]-.008+np.sin(y)*.130*s_); f_=lambda y,s_:-.178+.060*np.cos(y)**2*s_-.012*max(-np.sin(y),0); p.cur='UpperChest'; a=R(h,1.02); b=R(h2,1.05); a[1]=f_(h,1.); b[1]=f_(h2,1.); p.chain([a,lerp(a,b,.5)+V(0,-.006,0),b],[.006,rng.uniform(.0095,.0135),.006],k=.010,mat=SKIN)
        if i%3==0: e=R(h,rng.uniform(.52,.74)); e[1]=a[1]+rng.uniform(.0,.035); p.chain([a,lerp(a,e,.5)+V(0,-.004,-.004),e+V(0,0,-.018)],[.0080,.0055,.0016],k=.005,mat=SINEW)
    for i in range(7): z=1.300-.036*i+rng.uniform(-.008,.008); s_=rng.uniform(-.02,.02); p.chain(crv([V(-.080,-.02,z),V(-.030,.020,z-.026+s_),V(.030,.022,z-.020-s_),V(.082,-.02,z+.004)],9),np.array([.007,.005,.0036,.0030,.0028,.0030,.0036,.005,.007])*rng.uniform(.7,1.2),k=.005,mat=SINEW)      # strings across the dark
    return p
def lay(F_,pts,ax,r,out=.42):                              # a rope laid on the body: each point falls from outside onto the hide
    P=[]
    for q,c in zip(pts,ax): u=nrm(A(q,float)-A(c,float)); s_=A(c,float)+u*out; t=np.linspace(0,out,220)[:,None]; l=s_-u*t; dd=F_.pts(l.astype(F)); i=int(np.argmax(dd<r*.35)); P.append(l[i] if dd[i]<r*.35 else l[-1])
    P=np.array(P)
    for _ in range(2): P[1:-1]=.25*P[:-2]+.5*P[1:-1]+.25*P[2:]
    return P
BF=[None]
def rope(p,P,r,bones,k=.0024,mat=BONE,twist=62.):         # two strands turned round each other
    P=crv(P,max(8,int(np.linalg.norm(np.diff(P,axis=0),axis=1).sum()/.0075))); T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]; U=np.cross(T,(.21,.33,.92)); U/=np.linalg.norm(U,axis=1,keepdims=True); W=np.cross(T,U)
    for ph in(0,np.pi):
        q=P+(U*np.cos(s*twist+ph)[:,None]+W*np.sin(s*twist+ph)[:,None])*r*.50
        for i in range(len(q)-1): p.cur=bones(P[i]) if callable(bones) else bones; p.cone(q[i],q[i+1],r*.62,r*.62,k=k,mat=mat)
def knot(p,c,r,rng,mat=BONE):
    for i in range(4): u=nrm(rng.normal(size=3)); p.tor(c+rng.normal(0,r*.25,3),u,r*.95,r*.52,k=.003,mat=mat)
def bind():
    rng=np.random.default_rng(13); p=LP(); tb=lambda q:'UpperChest' if q[2]>1.115 else 'Spine' if q[2]>.985 else 'Hips'
    if BF[0] is None: BF[0]=Field(body(False,False),(-.86,-.45,-.02),(.86,.45,1.62),cs=.02)
    f_=BF[0]; th=np.linspace(0,2*np.pi,49)
    for (z0,tl,ph,r) in((1.105,.050,.4,.0112),(.985,.034,2.2,.0112),(.962,.026,3.6,.0105)): z=z0+tl*np.sin(th+ph); rope(p,lay(f_,np.stack([np.sin(th)*.3,-np.cos(th)*.3+.0,z],1),np.stack([0*th,0*th+.01,z],1),r),r,tb)
    for sg in(1,-1):                                       # over the shoulder, across the hole, under the other arm: they tied him like a bale
        q=[(sg*.150,.10,1.46),(sg*.140,-.02,1.48),(sg*.120,-.14,1.40),(sg*.050,-.22,1.26 if sg>0 else 1.235),(-sg*.060,-.24,1.120),(-sg*.17,-.16,1.040),(-sg*.24,.02,1.01),(-sg*.17,.18,1.050),(-sg*.045,.26,1.075),(sg*.08,.27,1.28),(sg*.140,.20,1.42),(sg*.150,.10,1.46)]; Q=crv(q,56); C=np.stack([Q[:,0]*.35,0*Q[:,1]+.01,np.clip(Q[:,2]-.10*(Q[:,2]>1.36),1.0,1.34)],1); P=lay(f_,Q,C,.0112)
        P=P if sg>0 else np.r_[P[:16],P[23:]] if False else P
        if sg<0: rope(p,P[:15],.0110,tb); a=P[14]; rope(p,crv([a,a+V(.012,-.030,-.040),a+V(.006,-.034,-.105),a+V(.020,-.022,-.165)],12),.0105,'UpperChest')          # one gave way
        else: rope(p,np.r_[P[:13]],.0112,tb); a=P[12]; rope(p,crv([a,a+V(-.010,-.020,-.050),a+V(.004,-.026,-.110)],9),.0100,'UpperChest'); rope(p,P[25:],.0112,tb)
    for k_,z in enumerate((1.476,1.452)): R=.120; Q=np.stack([np.sin(th)*R,N[1]+.014-np.cos(th)*R,z-.028*np.cos(th)+.004*np.sin(2*th+k_)],1); rope(p,lay(f_,Q,np.stack([0*th,0*th+N[1]+.014,Q[:,2]],1),.0110,.26),.0110,'Neck')          # the noose, and its tail
    p.cur='Neck'; knot(p,V(.070,-.110,1.428),.017,rng); rope(p,crv([V(.072,-.116,1.420),V(.096,-.170,1.385),V(.108,-.198,1.330),V(.104,-.210,1.275)],14),.0105,'UpperChest')
    return p
STK=(V(.112,-.255,1.262),V(.150,.118,1.372),V(.232,.560,1.560))          # the stake they pinned him with: its point out of the breast, its broken head over the shoulder
def stone():                                               # the great stone, corded to the arm that dragged it out; the stake
    rng=np.random.default_rng(14); p=LP(); th=np.linspace(0,2*np.pi,49); p.cur='UpperChest'
    q=crv(STK,15); q+=rng.normal(0,.0022,q.shape); p.chain(q,np.interp(np.linspace(0,1,15),[0,.10,.25,.9,1],[.002,.0165,.0250,.0290,.0265]),k=.004,mat=BONE); u=nrm(q[-1]-q[-3]); s1=nrm(np.cross(u,(0,0,1))); s2=np.cross(u,s1)
    for i in range(9): a=i*2.4; w_=s1*np.cos(a)+s2*np.sin(a); L=rng.uniform(.015,.085); p.chain([q[-1]+w_*.014-u*.02,q[-1]+w_*.017+u*L*.6,q[-1]+w_*(.017+rng.uniform(-.004,.008))+u*L],[.0105,.0070,.0010],k=.003,mat=BONE)          # snapped off
    for i in range(4): a=i*1.57+.3; w_=s1*np.cos(a)+s2*np.sin(a); p.chain([q[5]+w_*.034,q[9]+w_*.0365,q[13]+w_*.0350],[.007,.011,.009],k=.010,mat=SINEW,op=1)          # the axe's flats
    c=lerp(q[10],q[11],.4); ax=nrm(q[11]-q[9]); e1=nrm(np.cross(ax,(0,0,1))); e2=np.cross(ax,e1); t=np.linspace(0,3*2*np.pi,58); rope(p,np.stack([c+ax*(-.022+.044*x/t[-1])+(e1*np.cos(x)+e2*np.sin(x))*.0365 for x in t]),.0105,'UpperChest')
    e=c+ax*.022+e1*.0365; rope(p,crv([e,e+V(.022,-.030,-.045),e+V(.036,-.075,-.095),e+V(.034,-.105,-.150)],13),.0100,'UpperChest')          # and the end of the rope that held it
    a,b=J['RightLowerArm'],J['RightHand']; d,f,o,L=frame(a,b); p.cur='RightHand'; yw=0.; p.rbox(CS,(.112,.098,.128),ra=.036,rough=.026,yaw=.30,pitch=.18,roll=.72,k=.006,mat=DARK); p.rbox(CS+V(-.020,.012,-.050),(.088,.080,.080),ra=.030,rough=.024,yaw=-.4,pitch=-.3,roll=.2,k=.022,mat=DARK)
    p.cone(CS+V(-.10,-.13,.02),CS+V(-.02,-.125,-.115),.006,.004,k=.004,mat=DARK,op=1)
    X1=nrm(np.cross(SA,(0,1,0))); Y1=np.cross(SA,X1); SF=Field(p,CS-.30,CS+.30,cs=.02); hb='RightHand'
    for i in range(3): h=i*np.pi/3+.25; u=X1*np.cos(h)+Y1*np.sin(h); t=np.linspace(-2.72,2.72,41); Q=CS+(-SA)[None]*np.cos(t)[:,None]*-.3+u[None]*np.sin(t)[:,None]*.3+0; rope(p,lay(SF,Q,np.repeat(CS[None],41,0),.011,.24),.0110,hb)
    for q_ in(-.020,.045): t=np.linspace(0,2*np.pi,41); Q=CS+SA*q_+(X1*np.cos(t)[:,None]+Y1*np.sin(t)[:,None])*.3; rope(p,lay(SF,Q,np.repeat((CS+SA*q_)[None],41,0),.011,.24),.0110,hb)
    p.cur=hb; knot(p,CS-SA*.118,.024,rng)
    t=np.linspace(0,1,86); h=t*2*np.pi*6.3; rr=np.interp(t,[0,.5,1],[.058,.072,.080])*1.02; Q=b+SA*.030-d[None]*(t*.195)[:,None]+(f*np.cos(h)[:,None]+o*np.sin(h)[:,None])*rr[:,None]; rope(p,Q,.0112,lambda q:'RightHand' if (q-b)@d>-.012 else 'RightLowerArm')
    e=Q[-1]; rope(p,crv([e,e+V(-.012,-.040,-.030),e+V(-.020,-.052,-.105),e+V(-.004,-.050,-.175)],14),.0115,'RightLowerArm')
    # what the fen left on him
    for i in range(9):
        s=1.; f_=None; q=(V(rng.uniform(-.17,.17),.24,rng.uniform(1.30,1.47)) if s<.55 else CS+nrm(rng.normal(size=3))*.2); C=V(q[0]*.5,.02,1.28) if s<.55 else CS; F_=f_ if s<.55 else SF; P=lay(F_,[q],[C],.01,.34)[0]; p.cur='UpperChest' if s<.55 else hb; r=rng.uniform(.012,.028); p.ell(P,(r,r*.8,r*.7),k=.012,mat=SKIN)
    return p
HS=1.0
def skull():
    p=LP(); rng=np.random.default_rng(5); q=lambda *c:O+V(*c)*HS; head(p,.30,nose=.55,ears=.80,eye=0.,sc=HS,lips=0.,brow=1.75,mouth=1.55,jowl=1.5,seed=21); p.cur='Head'
    p.ell(q(0,-.030,.085),(.086,.080,.060),k=.030,mat=SKIN); [p.ell(q(x*.052,-.052,-.010),(.026,.034,.040),k=.022,mat=SKIN) for x in(1,-1)]          # a low brow, jowls
    p.chain(crv([q(-.066,-.058,.060),q(-.040,-.094,.066),q(0,-.098,.056),q(.040,-.094,.070),q(.066,-.058,.064)],11),np.array([.010,.014,.0165,.017,.015,.013,.015,.017,.0165,.014,.010]),k=.012,mat=SKIN)
    p.ell(q(0,.060,.040),(.080,.062,.085),k=.045,mat=SKIN); p.ell(q(0,.010,.236),(.150,.150,.058),k=.045,mat=SKIN,op=1); p.ell(q(.092,-.012,.158),(.046,.066,.046),k=.022,mat=SKIN,op=1);                               # the skull broke under it
    p.ell(q(.0315,-.098,.040),(.0250,.030,.0190),k=.009,mat=SINEW,op=1,pitch=-.15); p.ell(q(.0310,-.0600,.041),(.0085,.0075,.0085),k=.002,mat=EMBER)                                                                                    # one eye: a pit, a spark at the back of it
    p.ell(q(-.0315,-.094,.040),(.0265,.024,.0205),k=.007,mat=SINEW,op=1); p.rbox(q(-.0320,-.080,.041),(.0245,.020,.0180),ra=.0130,rough=.004,yaw=.35,pitch=.1,k=.0015,mat=DARK)                                                                # the other: its stone
    for i in range(7): h=i/7*2*np.pi; h2=h+1.1; p.chain([q(-.032+.0275*np.cos(h),-.092+.010*abs(np.cos(h)),.041+.0215*np.sin(h)),q(-.032+.0275*np.cos(h2),-.094+.010*abs(np.cos(h2)),.041+.0215*np.sin(h2))],[.0052,.0060],k=.006,mat=SKIN)        # flesh closed round it
    p.ell(q(.010,-.106,.026),(.010,.012,.010),k=.008,mat=SKIN,op=1); p.chain(crv([q(-.002,-.092,.052),q(.008,-.108,.034),q(-.006,-.118,.014)],7),np.array([.0095,.0110,.0115,.0110,.0120,.0130,.0110]),k=.008,mat=SKIN)                       # nose broken across
    p.ell(q(0,-.082,-.040),(.040,.046,.038),k=.010,mat=SINEW,op=1); p.rbox(q(.002,-.080,-.040),(.0385,.0400,.0315),ra=.020,rough=.009,yaw=.22,pitch=.12,roll=.14,k=.0018,mat=DARK)                                                         # the mouth-stone
    for i in range(9): th=(i-4)/4*1.15; u=q(.036*np.sin(th),-.078-.031*np.cos(th),-.010); L=.013*rng.uniform(.6,1.2); p.cone(u+V(0,.002,.006),u+V(rng.normal(0,.002),rng.normal(0,.002),-L),.0056,.0040,k=.0012,mat=BONE)                    # teeth, broken on it
    p.cur='Jaw'
    for i in range(8): th=(i-3.5)/3.5*1.10; u=q(.035*np.sin(th),-.072-.030*np.cos(th),-.078); p.cone(u-V(0,0,.004),u+V(rng.normal(0,.003),rng.normal(0,.002),.014*rng.uniform(.5,1.15)),.0054,.0036,k=.0012,mat=BONE)
    for x in(1,-1): p.cur='Head'; p.chain(crv([q(x*.036,-.090,-.004),q(x*.052,-.066,-.030),q(x*.040,-.076,-.066)],9),np.array([.0050,.0062,.0062,.0058,.0056,.0058,.0060,.0058,.0046]),k=.006,mat=SKIN); [p.chain([q(x*(.040+.004*j),-.083+.006*j,-.016-.016*j),q(x*(.047+.003*j),-.066+.006*j,-.034-.014*j)],[.0030,.0018],k=.003,mat=SINEW) for j in range(3)]       # cheeks split at the corners
    return p
PARTS=dict(body=(body,(-.72,-.36,-.02),(.80,.36,1.60),.0043,20500),head=(skull,(-.17,-.24,1.36),(.17,.17,1.80),.0022,8000),rope=(bind,(-.36,-.36,.80),(.36,.36,1.60),.0029,6200),stone=(stone,(-.88,-.36,.62),(.34,.72,1.70),.0030,5600))
DENS=dict(body=.95,head=1.75,rope=1.05,stone=1.1); WBLEND=dict(body=.018,head=.006,rope=.012,stone=.010); WSMOOTH=dict(body=14,head=4,rope=0,stone=0); WFROM=dict(rope='body')
def height(pc,p,w):
    if pc.name in('rope','stone'):
        n=noise(p,40,2.2,4)-.5; n2=noise(p,150,6.2,2)-.5; f=(lic(p,pc.vol,120,3.3,.005,9)-.5)/.105; ck=np.abs(noise(p,22,1.8,4)-.5); m=dict(n=n,n2=n2,fib=f,crack=1-ss(.002,.018,ck)); return w[:,0]*(.0050*n+.0020*n2)+w[:,2]*(.0009*f+.0008*n2)+w[:,4]*(.0050*n+.0012*n2-.0026*m['crack']),m
    k=1.9 if pc.name=='head' else 1.; hh,m=flesh.relief(pc,p,w*A((1,1,1,1,0),F),DS,k,veins=1.1,crease=.55,rough=.80); f1=noise(p,24,2.7,3)-.5; pi_=noise(p,240,6.6,2)-.5; m['f1']=f1; m['pile']=pi_
    fo=np.abs(noise(p*A((1,1,2.2),F),9,4.7,3)-.5); m['fold2']=(1-ss(.0,.05,fo))*ss(.46,.62,noise(p,4,3.3,3)); hh=hh-w[:,0]*.0022*m['fold2']                        # hide that shrank and folded
    hh=hh*(1-.28*w[:,0]); return hh+w[:,4]*((.0044*f1+.0007*pi_) if pc.name=='body' else .0022*f1+.0008*pi_),m
EM=col(1.,.40,.08); HOT=col(1.,.72,.30); EYE=O+V(.0310,-.0600,.041)*HS
def paint(pc,p,m,w,gn,av):
    W_=[w[:,i:i+1] for i in range(5)]; n1=noise(p,8,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,17,2.4,4)[:,None]; cav=ss(.18,.80,av)[:,None]; e=np.zeros((len(p),3),F); peat=mix(col(.016,.012,.010),col(.060,.042,.030),ss(.28,.72,n2)); kd=np.linalg.norm((p-KN.astype(F)),axis=1)[:,None]; stone=mix(col(.075,.074,.082),col(.215,.205,.205),ss(.28,.72,n2*.6+.4*n1)); stone=mix(stone,col(.060,.070,.040),ss(.50,.66,n3)*.75*ss(-.2,.6,gn[:,2:3])); stone=mix(stone,col(.30,.30,.25),ss(.58,.66,noise(p,46,7.,3))[:,None]*.5)
    if pc.name in('rope','stone'):
        rp=mix(col(.085,.060,.038),col(.290,.215,.135),ss(.25,.75,n2))*(.78+.22*np.clip(m['fib'][:,None],-1.5,1.5)); rp=mix(rp,peat*1.3,ss(.44,.68,n3)*.7); st=mix(stone,stone*.3,m['crack'][:,None]*.8); q_=(p-STK[1].astype(F)); d_=nrm(STK[2]-STK[1]).astype(F); on=(np.linalg.norm(q_-np.outer(q_@d_,d_),axis=1)<.0335)&(p[:,1]>.10)&(p[:,0]>.10)|((p[:,1]<-.10)&(p[:,0]>.08)&(p[:,2]>1.2)); on=(on&(pc.name=='stone'))[:,None].astype(F); wd=mix(col(.060,.044,.032),col(.215,.160,.105),ss(.2,.8,n1*.4+.6*n2))*(.74+.26*np.clip(m['fib'][:,None],-1.5,1.5)); wd=mix(wd,col(.080,.018,.014),ss(.30,.10,np.abs(p[:,1:2]+.02))*ss(.22,.12,p[:,1:2])*.7); rp=mix(rp,wd,on); mo=mix(col(.022,.030,.014),col(.090,.105,.045),n2); a=(W_[0]*mo+W_[1]*peat+W_[2]*rp+W_[4]*st)*(.26+.74*cav); wet=ss(.52,.70,n3[:,0]); r=.88*w[:,0]+.9*w[:,1]+(.86-.12*wet)*w[:,2]+(.74-.30*wet)*w[:,4]
        g=np.exp(-kd/.045)*.25; return a,r,e+EM*g*a*6
    wax=ss(.47,.66,n1*.5+.5*noise(p,12,9.4,4)[:,None])*(ss(1.18,1.05,p[:,2:3])*ss(.80,.90,p[:,2:3])*ss(.05,-.06,p[:,1:2]) if pc.name=='body' else .25)              # grave-wax: what water makes of fat
    a,r=flesh.dead(p,m,w*A((1,1,1,0,0),F),av,pale=(.262,.212,.172),deep=(.078,.062,.058),bruise=(.082,.034,.050),mould=(.155,.140,.110),dirt=ss(.44,.66,n3[:,0])*.35 if pc.name=='head' else np.maximum(ss(.40,.10,p[:,2]+.10*(n1[:,0]-.5))*.8,ss(.46,.68,n3[:,0])*.35),blot=.60,bone=((.30,.215,.130),(.56,.46,.32)),raw=((.030,.008,.009),(.130,.030,.026)),wet=.10)
    a=mix(a,mix(col(.30,.235,.185),col(.47,.405,.330),n2)*(.35+.65*cav),wax*W_[0]*.80); top=ss(.35,.95,gn[:,1:2]*.75+gn[:,2:3]*.55)*ss(1.15,1.35,p[:,2:3]); a=mix(a,mix(col(.17,.150,.125),col(.30,.275,.235),n2)*(.4+.6*cav),top*ss(.50,.66,noise(p,27,3.7,4)[:,None])*.55*W_[0])                # silt dried on the hill of the back
    if pc.name=='body':
        sk=mix(col(.034,.028,.026),col(.125,.098,.076),ss(.25,.75,n1*.5+.5*(m['f1'][:,None]+.5)))*(.72+.6*(m['pile'][:,None]+.5)); sk=mix(sk,peat,ss(.80,.40,p[:,2:3]+.12*(n1-.5))*.6); a=a+W_[4]*sk*(.28+.72*cav); r=r+.90*w[:,4]
        k=W_[3]*(.10+.95*ss(.42,.62,noise(p,62,2.,3)[:,None])); front=ss(.12,.0,p[:,1:2]); g=(np.exp(-(kd/.055)**2)*.50+np.exp(-(kd/.115)**2)*.16)*(W_[1]+.35*W_[2]+.05*W_[0]); vn=m['vein'][:,None]*np.exp(-(kd/.21)**2)*W_[0]*.30; e+=mix(EM,HOT,ss(.55,1.,k))*k+EM*(g*(.45+.9*n2)+vn)
    else:
        a=a+W_[4]*.46*mix(stone,stone*.4,ss(.0,.35,cav*-1+.35))*(.28+.72*cav); r=r+.55*w[:,4]; de=np.linalg.norm(p-EYE.astype(F),axis=1)[:,None]; mo=np.linalg.norm(p-(O+V(0,-.045,-.045)).astype(F),axis=1)[:,None]; e+=mix(EM,HOT,.6)*W_[3]*.95+EM*np.exp(-(de/.020)**2)*W_[1]*.55
    return a,r.ravel(),e
def plait(f,T,ph):                                         # wet sacking: heavy, few folds, unequal
    w=f+.20*np.sin(1.6*f+ph)+.09*np.sin(3.9*f+2.3*ph)+.12*T*np.sin(1.1*f+1.9*ph); a=2*np.abs(np.sin(5.*w+ph))**.75-1; b=2*np.abs(np.sin(2.9*w+1.3*ph))**.80-1; return (a*(1-.60*T)+b*.75*T)*(.66+.34*np.sin(2.1*f+3*ph))
AP=((1.05,2*np.pi-.95,.004,.440,.9),(-.62,.34,.446,.570,2.6))
def cloth():                                               # the sack they sank him in: what the rope still holds of it, wet and heavy
    rng=np.random.default_rng(3)
    def apron(p0,p1,z0,l,rx,ry,fx,fy,u0,u1,rows,cols,ph,amp):
        U,T=grid(rows,cols); f=p0+U*(p1-p0); fo=plait(f,T,ph); q=T**.75; k=amp*(.20+.80*q); bu=ss(0,.22,T); X=np.sin(f)*(rx+.030*bu+fx*q+k*fo); Y=H[1]+.010-np.cos(f)*(ry+.020*bu+fy*q+k*fo); Z=z0-l*T*(1+.16*np.sin(f*1.0+ph))-.030*np.cos(f)*(1-T)-.010*fo*T; L=ss(-.42,.42,np.sin(f)); a=ss(.02,.55,T)*.92
        sheet(np.stack([X,Y,Z],-1),np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=1-a,LeftUpperLeg=a*L,RightUpperLeg=a*(1-L)))
    apron(1.05,2*np.pi-.95,.965,.43,.212,.178,.030,.050,.004,.440,13,97,.9,.040); apron(-.62,.34,.900,.36,.205,.222,.030,.020,.446,.570,9,27,2.6,.026)
    # weed and hair
    def strand(a,d,l,wd,u0,u1,bone,b2=None,hang=(0,.0,-1.),n=7):
        d=nrm(d); s=nrm(np.cross(d,V(.2,1,.1))); U,T=grid(n,3); h=A(hang,float); P=a+(U-.5)[...,None]*2*wd*s*(1-.3*T)[...,None]+d*(l*.30*np.sin(np.minimum(T*1.6,1)*np.pi/2))[...,None]+h*(l*T**1.25)[...,None]+s*(.012*np.sin(5*T+a[0]*40)*T)[...,None]; w={bone:np.ones_like(U)} if b2 is None else {bone:1-.6*T,b2:.6*T}; sheet(P,np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,**w))
    f_=BF[0] or Field(body(False,False),(-.86,-.45,-.02),(.86,.45,1.62),cs=.02)
    for i in range(0): x=rng.uniform(.10,.21)*(1 if i%2 else -1); z=rng.uniform(1.20,1.46); a=lay(f_,[V(x,.30,z)],[V(x*.5,.02,1.28)],.006,.40)[0]; k=int(rng.integers(0,5)); sg=np.sign(x); strand(a+V(0,.004,0),V(sg*1.,.02,-.25),rng.uniform(.14,.30),rng.uniform(.018,.028),.576+k*.040,.576+k*.040+.038,'UpperChest',hang=(sg*.45,-.60,-.35))
    for i in range(7): h=rng.uniform(0,6.28); u=nrm(V(np.cos(h),np.sin(h),rng.uniform(.0,.7))); k=int(rng.integers(0,5)); strand(CS+u*.110,u,rng.uniform(.10,.22),.020,.576+k*.040,.576+k*.040+.038,'RightHand',hang=(-.62,0,-.62))
def paint_cloth(X,Y,N_n):
    H_,S_=X.shape; iso=lambda k,z,o=3:N_n(2.4*k,.50*k,z,o); f0=iso(3.2,2.,4); f1=iso(11,5.,3); f2=iso(42,7.,3); f3=iso(150,3.,2); th=.5+.5*np.sin(X*S_*np.pi/3.5+2*f2)*np.sin(Y*H_*np.pi/3.5+2*f1); mx=lambda a,b,t:a*(1-t[...,None])+b*t[...,None]; C3=lambda *c:np.array(c,F)
    a=mx(C3(.030,.023,.017),C3(.118,.088,.060),ss(.25,.75,f0*.45+.35*f1+.2*f2))*(.78+.12*th+.40*(f3-.5))[...,None]; a=mx(a,C3(.022,.017,.014),ss(.35,1.,Y+.5*(f0-.5))*.75); a=mx(a,C3(.055,.062,.035),ss(.56,.70,f1)*.5); pf=np.where(X<.443,plait(AP[0][0]+(X-.004)/.436*(AP[0][1]-AP[0][0]),Y,.9),plait(AP[1][0]+(X-.446)/.124*(AP[1][1]-AP[1][0]),Y,2.6)); a=a*(.34+.66*ss(-.75,.55,pf))[...,None]; ro=.80-.18*ss(.5,.7,f0); edge=.92+.95*np.minimum(N_n(15,0.,5.,2)-.42,.08)+.14*(N_n(60,0.,6.,2)-.5)+.07*(N_n(300,2.,3.,2)-.5); al=(Y<edge).astype(F); al[(N_n(24,4.,7.,3)>.70)&(Y>.25)]=0; h=(f1*1.6+f2*1.2+f3*.7+th*.08).astype(F)
    g=(X>.574)&(X<.777); x=((X-.576)%.040)/.040; al[g]=0; rng=np.random.default_rng(4); n=N_n(300,10,3.,2)       # weed: long wet blades
    for k in range(5):
        c=np.floor((X-.576)/.040)==k
        for b_ in range(9): x0=rng.uniform(.15,.85); L=rng.uniform(.55,1.); wd=rng.uniform(.035,.085); cx=x0+rng.uniform(-.2,.2)*Y*Y+.05*np.sin(9*Y+b_*2.); m=g&c&(np.abs(x-cx)<wd*np.clip(1-Y/L,0,1)**.5)&(Y<L); cc=C3(.030,.042,.022)*rng.uniform(.45,1.15)*(.6+.8*n[...,None]); a[m]=(cc+C3(.022,.012,.003)*Y[...,None])[m]; al[m]=1; ro[m]=.45; h[m]=(1.2-np.abs(x-cx)/wd)[m]
    flesh.hair_region(X,Y,N_n,.7785,a,ro,al,h,(.020,.010,.007),(.190,.078,.034),thin=.26); return a,ro,al,h
