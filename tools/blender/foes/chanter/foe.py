"""The Chanter: a cantor of the Stair whose jaw was stayed open with iron so the hymn would never stop for breath. It has stretched to the breastbone, and the light it
sings to is held at the end of its staff by the dead hands of whoever sang before. The office is still written down the linen it wears."""
from anatomy import *
import flesh as FL
NAME='chanter'; FOOT=.30; MATERIALS=('Flesh','Habit'); F=np.float32
WOOL,ROPE,INNER=SKIN,SINEW,DARK; Z=(0,0,1); nrm=lambda v:np.asarray(v,float)/np.linalg.norm(v)
def CLAYFN(k,v,m,c):
    T=dict(flesh=[(.36,.32,.28),(.16,.05,.05),(.60,.52,.40),(.45,1.,.3),(.10,.10,.10)],head=[(.36,.32,.28),(.10,.03,.035),(.60,.52,.40),(.45,1.,.3),(.12,.11,.11)],robe=[(.10,.095,.075),(.34,.27,.17),(.60,.52,.40),(.30,.09,.08),(.035,.03,.028)],staff=[(.30,.24,.15),(.16,.07,.05),(.62,.55,.43),(.45,1.,.3),(.12,.11,.11)])[k]; return m@np.array(T,np.float32)
CLAYCLOTH=(.15,.14,.11)
O=J['Head']+V(0,.004,.004); PS=J['Prop_staff']; SX,SZ=PS[0],PS[2]                                  # the staff lies along y through the fist; its light is where Prop_staff rests
T=lambda x,y,z:O+V(x,y,z)
def body():
    rng=np.random.default_rng(21); p=LP(); neck(p,1.,.85); arm(p,'Left',1.,.72,claws=.016,curl=.16,fingers=1.14,rng=rng); arm(p,'Right',1.,.80,claws=.012,curl=.35,rng=rng)
    for s in('Left','Right'): leg(p,s,1.,.80,nails=.011,rng=rng)
    q=[(r,l) for r,l in zip(p.p,p.lab) if not (l=='LeftUpperArm' or ('UpperLeg' in l or l=='Hips') and max(r[6],r[9] if r[0]==0 else r[6])>.70)]; p.p=[r for r,_ in q]; p.lab=[l for _,l in q]        # the habit hides the rest: nothing there to come through it
    p.cur='UpperChest'; p.ell(V(0,.0,1.45),(.115,.080,.085),k=.03,mat=SKIN)
    for x in(1,-1): p.cur=('Left' if x>0 else 'Right')+'Shoulder'; p.chain(crv([V(x*.016,-.078,1.492),V(x*.075,-.062,1.505),V(x*.150,-.020,1.482)],7),np.full(7,.0095),k=.012,mat=SKIN)
    # the staff arm has gone to cord and root: tendons standing off the bone, the fist grown round the staff
    a,b,c=J['RightUpperArm'],J['RightLowerArm'],J['RightHand']; d,f,o,L=frame(b,c); p.cur='RightLowerArm'
    for i in range(7): t=i/7*2*np.pi+.3; e=f*np.cos(t)+o*np.sin(t); p.chain(crv([b+d*.02+e*.021,b+d*L*.45+e*(.0225+.004*(i%2)),c-d*.004+e*.0165],8),rng.uniform(.0030,.0046)*np.array([.6,1,1.15,1.1,1,.95,.9,.7]),k=.006,mat=SKIN)
    d,f,o,L=frame(a,b); p.cur='RightUpperArm'
    for i in range(5): t=i/5*2*np.pi+.9; e=f*np.cos(t)+o*np.sin(t); p.chain(crv([a+d*.10+e*.027,a+d*L*.6+e*.025,b+e*.021],7),rng.uniform(.0032,.0048)*np.array([.6,1,1.15,1.1,1,.9,.7]),k=.007,mat=SKIN)
    return p
def face():
    p=LP(); head(p,1.,nose=.50,mouth=0.,lips=0.,brow=1.25,ears=0.,eye=0.,seed=3); rng=np.random.default_rng(7)
    q=[(r,l) for r,l in zip(p.p,p.lab) if l!='Jaw'][1:]; p.p=[r for r,_ in q]; p.lab=[l for _,l in q]                          # its own jaw goes: this one has been pulled down for years
    M=dict(mat=SINEW); p.cur='Head'; p.ell(T(0,-.004,-.020),(.0500,.0360,.0500),k=.012,**M); p.cur='Jaw'; p.ell(T(0,-.010,-.098),(.0440,.0340,.0720),k=.014,**M)
    p.cur='Head'; p.ell(T(0,-.0360,-.066),(.0235,.0150,.0430),k=.006,mat=EMBER)                                                                                            # the light has got in, far down the throat
    J_=[(.0640,-.004,.020),(.0610,-.010,-.045),(.0550,-.030,-.100),(.0410,-.074,-.152),(.0185,-.108,-.175),(0,-.116,-.178)]; p.cur='Jaw'
    for x in(1,-1): p.chain(crv([T(x*a*(1.03 if x>0 else .97),b,c) for a,b,c in J_],13),np.interp(np.linspace(0,1,13),[0,.3,.6,1],[.0085,.0098,.0105,.0125]),k=.010,mat=SKIN)
    p.ell(T(.002,-.1140,-.186),(.0180,.0120,.0125),k=.012,mat=SKIN); p.ell(T(0,-.0600,-.166),(.0350,.0460,.0110),k=.014,**M)
    for i in range(12):
        th=(i-5.5)/5.5*1.20; u=V(.0265*np.sin(th),-.0830-.0265*np.cos(th),-.1700); l=rng.uniform(.010,.0145)
        if i in(3,8): continue
        p.cone(T(*u),T(*(u+V(rng.normal(0,.0012),-.002,l))),.0041,.0030,k=.0010,mat=BONE)
    p.chain([T(*c) for c in((0,-.040,-.142),(.004,-.066,-.148),(.007,-.088,-.146),(.010,-.098,-.138))],[.0150,.0145,.0115,.0060],k=.008,**M)                                     # the tongue, dried in the middle of a note
    # cheeks: skin drawn into curtains between the skull and the jaw, torn through
    for x in(1,-1):
        for j in range(8):
            v=j/7; a=T(x*(.0650-.0230*v),-.028-.056*v,.010-.022*v); b=T(x*(.0580-.0200*v),-.030-.054*v,-.106-.046*v); m1=lerp(a,b,.36)+V(-x*(.0075+.005*v),.012*v,0); m2=lerp(a,b,.70)+V(-x*(.0085+.004*v),.010*v,0); r=(.0062-.0022*v)*rng.uniform(.8,1.15)
            if (x,j) in((1,4),(-1,2),(-1,5)): p.cur='Head'; p.chain(crv([a,lerp(a,m1,.6),m1+V(0,.004,.006)],5),r*np.array([1.2,.9,.7,.6,.35]),k=.008,mat=SKIN); p.cur='Jaw'; p.chain(crv([lerp(m2,b,.45),b],4),r*np.array([.35,.6,.9,1.2]),k=.008,mat=SKIN); continue       # parted
            k=.010 if v<.6 else .005; p.cur='Head'; p.chain([a,lerp(a,m1,.5),m1],[r*1.4,r*.85,r*.62],k=k,mat=SKIN); p.cur='Jaw'; p.chain([m1,m2,lerp(m2,b,.5),b],[r*.62,r*.60,r*.85,r*1.4],k=k,mat=SKIN)
    # the stay: two iron posts from the upper teeth to the lower, a plate behind each row, straps back under the cowl
    I=dict(mat=DARK); p.cur='Head'; t=np.linspace(-1.15,1.15,9); p.chain(np.stack([O[0]+.0305*np.sin(t),O[1]-.0735-.0290*np.cos(t),np.full(9,O[2]-.0190)],1),np.full(9,.0036),k=.002,**I)
    for x in(1,-1): p.chain(crv([T(x*.0285,-.0850,-.0190),T(x*.0560,-.0640,-.0040),T(x*.0745,-.0180,.0120),T(x*.0800,.030,.020)],9),np.full(9,.0036),k=.002,**I)
    p.cur='Jaw'; p.chain(np.stack([O[0]+.0315*np.sin(t),O[1]-.0850-.0305*np.cos(t),np.full(9,O[2]-.1745)],1),np.full(9,.0038),k=.002,**I)
    for x,b_ in((1,.0045),(-1,.0085)):
        a,b=T(x*.0265,-.0900,-.0200),T(x*.0275,-.1020,-.1735); m=lerp(a,b,.5)+V(x*b_,-.006,0); q=crv([a,m,b],11); p.cur='Head'; p.chain(q[:5],np.full(5,.0031),k=.0015,**I); p.cur='Jaw'; p.chain(q[4:],np.full(7,.0031),k=.0015,**I); [p.tor(q[5]+V(0,0,h),(0,0,1.),.0040,.0019,k=.001,**I) for h in(-.006,-.002,.002,.006)]
        p.ell(b+V(0,-.001,-.002),(.0056,.0050,.0056),k=.001,**I); p.cur='Head'; p.ell(a,(.0052,.0048,.0052),k=.001,**I)
    # eyes: sewn down, the sockets sunk behind the thread
    p.cur='Head'
    for x in(1,-1):
        E=T(x*.0312,-.0755,.0415); p.ell(E,(.0190,.0105,.0150),k=.004,mat=SKIN); p.chain(crv([E+V(-x*.0165,-.0070,-.0025),E+V(0,-.0112,-.0055),E+V(x*.0160,-.0050,-.0015)],7),np.full(7,.0016),k=.002,mat=SINEW,op=1)
        for i in range(5): s=(i-2)*.0068; e=E+V(x*s,-.0108+.0040*(s/.0136)**2,-.0050+.0030*(s/.0136)**2); p.chain([e+V(rng.normal(0,.001),.0004,.0058),e+V(0,-.0016,0),e+V(rng.normal(0,.0012),.0004,-.0056)],[.0012,.0014,.0012],k=.0008,mat=DARK)
    return p
prof=lambda z:(np.interp(z,[.90,1.02,1.12,1.25,1.40,1.48],[.158,.146,.128,.140,.158,.130]),np.interp(z,[.90,1.02,1.12,1.25,1.40,1.48],[.124,.116,.098,.106,.114,.095]))
def twist(p,pts,R,turns=1.,n=None,cur=None,mat=ROPE,tail=False):                  # a rope: two strands laid round each other
    q=crv(pts,n or 40); L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))]; D=np.gradient(q,axis=0); D/=np.linalg.norm(D,axis=1,keepdims=True); ref=np.where(np.abs(D[:,2:3])>.8,V(0,1.,0)[None],V(0,0,1.)[None]); s=np.cross(D,ref); s/=np.linalg.norm(s,axis=1,keepdims=True); u=np.cross(D,s); ph=L/(R*7.5)*2*np.pi*turns
    for k in(0,np.pi):
        c=q+(s*np.cos(ph+k)[:,None]+u*np.sin(ph+k)[:,None])*R*.55
        for i in range(len(c)-1):
            if cur: p.cur=cur(c[i])
            p.cone(c[i],c[i+1],R*.62,R*.62,k=.0015,mat=mat)
def robe():
    rng=np.random.default_rng(14); p=LP(); W=dict(mat=WOOL)
    p.cur='UpperChest'; p.ell(V(0,.002,1.385),(.156,.112,.165),k=.05,dir=Z,**W); p.cur='Spine'; p.ell(V(0,.002,1.17),(.127,.097,.150),k=.06,dir=Z,**W); p.cur='Hips'; p.ell(V(0,-.002,.985),(.156,.122,.105),k=.06,dir=Z,**W)
    for x,s in((1,'Left'),(-1,'Right')):
        a,b=J[s+'UpperArm'],J[s+'LowerArm']; d=nrm(b-a); p.cur=s+'Shoulder'; p.chain([V(x*.06,.012,1.505),V(x*.125,.002,1.488),a+V(0,.002,.006)],[.060,.062,.060],k=.05,**W); p.cur=s+'UpperArm'
        if x>0: p.chain(crv([a,a+d*.12,a+d*.22],6),[.061,.057,.054,.053,.053,.054],k=.030,**W); p.cur='LeftLowerArm'; dd=nrm(J['LeftHand']-b); p.chain([b,b+dd*.06,b+dd*.10],[.053,.054,.055],k=.020,**W)
        else: p.chain(crv([a,a+d*.07,a+d*.115],5),[.060,.056,.052,.051,.052],k=.030,**W); p.ell(a+d*.150,(.044,.044,.030),k=.010,mat=INNER,op=1,yaw=0,pitch=0)
        for i in range(8 if x>0 else 5): t=rng.uniform(0,2*np.pi); f=V(0,1.,0); g=np.cross(d,f); L_=.27 if x>0 else .11; tt=np.linspace(0,1,7); wv=rng.uniform(-.9,.9); q=np.stack([a+d*(L_*v)+(f*np.cos(t+wv*v)+g*np.sin(t+wv*v))*.055 for v in tt]); p.chain(q,.0085*np.array([.4,.9,1.1,1.,1.1,.9,.5]),k=.014,**W)
    for i in range(26):                                                            # the wool gathers to the rope
        a=i/26*2*np.pi+rng.uniform(-.09,.09); zt,zb=rng.uniform(1.24,1.40),rng.uniform(1.055,1.075); zz=np.linspace(zt,zb,8); rx,ry=prof(zz); sw=rng.uniform(-.12,.12)*np.linspace(1,0,8); p.cur='UpperChest' if zt>1.33 else 'Spine'; q=np.stack([np.cos(a+sw)*rx,np.sin(a+sw)*ry,zz],1); p.chain(q,rng.uniform(.007,.0125)*np.array([.3,.7,1.,1.1,1.1,1.05,1.,.9]),k=.016,**W)
    for i in range(24):
        a=i/24*2*np.pi+rng.uniform(-.09,.09); zz=np.linspace(1.045,.925,6); rx,ry=prof(zz); p.cur='Hips'; p.chain(np.stack([np.cos(a)*rx,np.sin(a)*ry,zz],1),rng.uniform(.008,.014)*np.array([.6,.9,1.,1.,.9,.6]),k=.016,**W)
    # the cowl: deep, its peak gone soft and fallen back, cut away in front down to the breast to let the jaw hang
    p.cur='Head'; p.ell(V(0,.004,1.760),(.1090,.1420,.1230),k=.03,dir=Z,**W); p.ell(V(0,-.070,1.782),(.0900,.1080,.0640),k=.05,dir=Z,**W); p.chain(crv([V(0,.010,1.830),V(.006,.036,1.893),V(.014,.092,1.922),V(.022,.150,1.893)],9),[.0920,.0800,.0700,.0630,.0570,.0520,.0480,.0450,.0430],k=.045,**W)
    TL=crv([V(.022,.146,1.888),V(.028,.166,1.800),V(.030,.164,1.690),V(.034,.176,1.560),V(.030,.196,1.440),V(.022,.200,1.330),V(.030,.196,1.235)],25); rt=np.interp(np.linspace(0,1,25),[0,.2,.5,.8,1],[.0430,.0370,.0290,.0215,.0150]); tc=lambda z:'Head' if z>1.69 else 'Neck' if z>1.55 else 'UpperChest'
    for i in range(24): p.cur=tc(TL[i][2]); [p.cone(TL[i]+V(o*rt[i],0,0),TL[i+1]+V(o*rt[i+1],0,0),rt[i]*.72,rt[i+1]*.72,k=.020,**W) for o in(-.5,.5)]
    p.cur='Neck'; p.chain(crv([V(0,.045,1.700),V(0,.052,1.600),V(0,.034,1.515)],7),[.1060,.1020,.0970,.0940,.0960,.1020,.1100],k=.050,**W); p.cur='Head'
    for x in(1,-1): p.cur='Head'; p.chain(crv([V(x*.070,-.070,1.760),V(x*.078,-.062,1.660),V(x*.074,-.052,1.580)],6),[.034,.034,.033,.032,.032,.032],k=.040,**W); p.cur='Neck'; p.chain(crv([V(x*.074,-.052,1.580),V(x*.076,-.046,1.500)],4),[.032,.034,.036,.038],k=.040,**W)
    for i in range(17):                                                            # folds pulled from the brow over the crown into the peak, and down the nape
        a=rng.uniform(-1.35,1.35); s0=V(np.sin(a)*.095,-.100+.05*abs(a),1.780+.075*np.cos(a)); e=V(np.sin(a)*.052,.060,1.905+.035*np.cos(a)); p.cur='Head'; p.chain(crv([s0,V(np.sin(a)*.112,.0+.02*abs(a),1.770+.098*np.cos(a)),e],8),rng.uniform(.006,.011)*np.array([.4,.8,1.1,1.1,1.,.9,.7,.4]),k=.018,**W)
    for i in range(13):
        a=rng.uniform(.1,np.pi-.1); p.cur='Neck'; p.chain(crv([V(np.cos(a)*.108,.030+np.sin(a)*.108,1.770),V(np.cos(a+.1)*.106,.046+np.sin(a+.1)*.100,1.640),V(np.cos(a)*.112,.030+np.sin(a)*.108,1.520)],8),rng.uniform(.007,.013)*np.array([.3,.8,1.,1.1,1.,1.1,1.,.6]),k=.018,**W)
    for i in range(9): j_=1+int(i*2.4); p.cur=tc(TL[j_][2]); a=rng.uniform(-.5,.5); q=TL[j_]; p.chain([q+V(-rt[j_]*1.25,-.004,a*.020),q+V(0,rt[j_]*.80,0),q+V(rt[j_]*1.25,-.004,-a*.020)],[.0050,.0075,.0050],k=.012,**W)                    # it creases where it hangs
    for a_ in(-.7,-.1,.55): p.cur='Head'; p.chain(crv([V(a_*.09,-.040,1.868),V(.006+a_*.075,.050,1.945),V(.022+a_*.050,.150,1.925),V(.026+a_*.040,.192,1.850)],8),.0085*np.array([.3,.8,1.1,1.1,1.1,1.,.8,.5]),k=.016,**W)
    p.cur='UpperChest'; p.ell(TL[-1]+V(0,0,-.006),(.0190,.0180,.0190),k=.006,mat=ROPE); [p.chain([TL[-1]+V(0,0,-.015),TL[-1]+V(rng.uniform(-.018,.018),rng.uniform(-.008,.010),-.075)],[.0075,.0030],k=.006,mat=ROPE) for _ in range(5)]
    C=dict(mat=INNER,op=1); p.ell(V(0,-.040,1.715),(.0850,.1180,.1020),k=.010,**C); p.chain(crv([V(0,-.110,1.722),V(0,-.135,1.640),V(0,-.150,1.560),V(0,-.155,1.500)],8),[.0790,.0800,.0790,.0770,.0740,.0700,.0650,.0600],k=.010,**C); p.chain([V(0,-.050,1.690),V(0,-.060,1.560)],[.0760,.0700],k=.012,**C); p.chain([V(0,-.030,1.600),V(0,-.050,1.500)],[.0600,.0480],k=.012,**C)
    R=crv([V(-.066,-.092,1.500),V(-.084,-.092,1.580),V(-.089,-.098,1.670),V(-.086,-.122,1.745),V(-.061,-.156,1.798),V(-.010,-.176,1.816),V(.050,-.160,1.806),V(.083,-.126,1.752),V(.090,-.100,1.676),V(.083,-.094,1.585),V(.066,-.092,1.500)],44); cu=lambda q:'Head' if q[2]>1.60 else 'Neck'
    for i in range(43): p.cur=cu(R[i]); r=.0098+.0024*np.sin(i*.9)+.0015*np.sin(i*2.3); p.cone(R[i],R[i+1],r,r,k=.010,**W)                              # its hem, rolled and sewn
    for h,r in((.0,.0265),(.026,.0200)):                                          # the collar it is sewn to, slumped on the shoulders
        a=np.linspace(-np.pi/2+.62,1.5*np.pi-.62,26); p.cur='UpperChest'; p.chain(np.stack([np.cos(a)*(.118+.4*h),.012+np.sin(a)*(.102+.3*h),1.520-h*1.15+.010*np.sin(a*3+h*60)],1),r*(1+.16*np.sin(a*5+h*90)+.10*np.sin(a*9)),k=.016,**W)
    # the rope: twice round, knotted right of the middle, its ends to the knee; and what hangs from it
    for h,s in((.012,.7),(-.012,2.4)): a=np.linspace(0,2*np.pi,60); p.cur='Hips'; twist(p,np.stack([np.cos(a)*.157,np.sin(a)*(.127+.012*(np.sin(a)<0))-.002,1.062+h+.008*np.sin(a+s)],1),.0112,n=90)
    K=V(-.052,-.146,1.058); p.ell(K,(.0220,.0170,.0200),k=.004,mat=ROPE); p.tor(K+V(0,-.004,0),nrm((.5,-1.,.4)),.0150,.0080,k=.003,mat=ROPE); p.tor(K+V(.003,-.004,0),nrm((-.7,-1.,.2)),.0150,.0075,k=.003,mat=ROPE)
    for q in([K,K+V(-.010,-.020,-.10),K+V(-.018,-.030,-.22),K+V(-.012,-.040,-.33)],[K,K+V(.016,-.018,-.07),K+V(.020,-.026,-.16),K+V(.018,-.032,-.235)]):
        twist(p,q,.0098,n=44); e=V(*q[-1]); p.ell(e,(.0150,.0150,.0170),k=.003,mat=ROPE); [p.chain([e,e+V(rng.uniform(-.012,.012),rng.uniform(-.012,.012),-.035)],[.0050,.0022],k=.004,mat=ROPE) for _ in range(4)]
    for i,a in enumerate((-1.10,-.86,-.55,-.36,-.02)):                            # tongues, dried like hide and strung: the ones who stopped
        q=V(np.cos(a)*.168,np.sin(a)*.150-.006,1.034); n=nrm(V(np.cos(a),np.sin(a),0)); t_=V(-n[1],n[0],0); l=(.062,.046,.070,.052,.060)[i]; y_=np.arctan2(n[0],-n[1]); sw=t_*(.10,-.16,.06,.22,-.10)[i]; p.chain([q+V(0,0,.016),q-V(0,0,.004)],[.0026,.0026],k=.002,mat=ROPE); top=q-V(0,0,.006)
        for v,w_,h_ in((.10,.0115,.0085),(.38,.0165,.0070),(.66,.0185,.0058),(.90,.0150,.0048)): c=top+(sw-V(0,0,1.))*l*v+n*.006*np.sin(v*3+i); p.ell(c,(w_,h_,l*.26),k=.008,mat=EMBER,yaw=y_)
        p.chain([top+(sw-V(0,0,1.))*l*.15+n*.0105,top+(sw-V(0,0,1.))*l*.85+n*.0085],[.0022,.0014],k=.004,mat=EMBER,op=1)
    return p
def staff():
    rng=np.random.default_rng(33); p=LP(); p.cur='Prop_staff'; S=lambda y,x=0.,z=0.:V(SX+x,y,SZ+z); B_=dict(mat=BONE); LC=PS.copy()
    p.bone(S(.300,.004,-.004),S(.045,.001,0),.0118,1.55,1.30,k=.008,bow=(.004,0,-.006)); p.bone(S(.052,-.003,.001),S(-.345,.0,.002),.0126,1.25,1.60,k=.008,bow=(0,0,.007))                                         # a shin and a thigh, end to end
    p.ell(S(.306,.010,-.006),(.0150,.0120,.0140),k=.008,**B_); p.ell(S(.304,-.010,.002),(.0130,.0110,.0130),k=.008,**B_); p.ell(S(-.348,.013,.002),(.0170,.0190,.0160),k=.010,**B_); p.ell(S(-.348,-.013,.004),(.0160,.0180,.0160),k=.010,**B_)
    def bind(y0,y1,r0,r1,n,mat=SKIN):
        for i in range(n): y=lerp(y0,y1,i/(n-1)); r=lerp(r0,r1,i/(n-1)); p.tor(S(y,rng.normal(0,.0006),rng.normal(0,.0006)),nrm((rng.uniform(-.22,.22),1.,rng.uniform(-.22,.22))),r,.0032,k=.0015,mat=mat)
    bind(.105,.012,.0145,.0140,14); bind(.262,.232,.0135,.0135,4); bind(-.300,-.392,.0170,.0225,14)
    twist(p,[S(-.372,.022,-.006),S(-.366,.034,-.050),S(-.350,.030,-.115),S(-.352,.036,-.165)],.0052,n=30,mat=SKIN); [p.ell(S(-.352+.002*i,.036,-.172-.018*i),(.0062,.0062,.0085),k=.002,**B_) for i in range(3)]        # knuckle bones on a cord
    # two dead hands closed on the light: wrists bound to the staff, fingers meeting past it
    up=V(0,-1.,0); ax,az=V(1.,0,0),V(0,0,1.)
    for h,(ph0,sg) in enumerate(((.25,1),(np.pi+.45,-1))):
        e0=ax*np.cos(ph0)+az*np.sin(ph0); w0=S(-.352)+e0*.0150;
        for x in(-1,1): e=ax*np.cos(ph0+x*.55)+az*np.sin(ph0+x*.55); p.bone(S(-.300)+e*.0150,S(-.415)+e*.0260,.0058,1.2,1.5,k=.005)                                 # forearm ends under the cord
        for i in range(8): e=ax*np.cos(ph0+rng.uniform(-.7,.7))+az*np.sin(ph0+rng.uniform(-.7,.7)); p.ell(S(-.424-.012*(i%2))+e*.0300,(.0078,.0080,.0072),k=.004,**B_)      # the wrist's pebbles
        R0=.0640
        def at(th,ph,r=R0): e=ax*np.cos(ph)+az*np.sin(ph); return LC+(-up*np.cos(th)+e*np.sin(th))*r*V(1.,1.20,1.)
        for i,(dp,L,th1) in enumerate(((-.80,.92,2.42),(-.28,1.,2.72),(.26,.97,2.60),(.76,.84,2.30))):
            ph=ph0+dp; b=.0066*(1.05-.06*i); knock=(h==1 and i==3); th0=.78+.05*abs(dp); K=at(th0,ph0+dp*.92,R0*1.02); p.bone(S(-.430)+(ax*np.cos(ph0+dp*.45)+az*np.sin(ph0+dp*.45))*.0320,K,b*.90,1.15,1.45,k=.004)
            q=[at(lerp(th0,th1,u)+rng.normal(0,.02),ph+rng.normal(0,.03)+.10*sg*u,R0*(1.+.10*np.sin(u*np.pi)-.16*u)) for u in(0.,.44,.76,1.)]
            for s_ in range(1 if knock else 3): p.bone(lerp(q[s_],q[s_+1],.04),lerp(q[s_],q[s_+1],.96),b*(.92-.10*s_),1.40,1.22,k=.003,bow=nrm(lerp(q[s_],q[s_+1],.5)-LC)*.0030)
            if not knock: tp=q[3]+nrm(q[3]-q[2])*.012; p.chain([q[3],tp],[b*.62,.0014],k=.002,**B_)
        ph=ph0+sg*1.62; q=[S(-.430)+(ax*np.cos(ph)+az*np.sin(ph))*.0280,at(.98,ph,R0*1.04),at(1.62,ph+.05,R0*1.02),at(2.12,ph+.10,R0*.98)]; [p.bone(lerp(q[s_],q[s_+1],.03),lerp(q[s_],q[s_+1],.97),.0070-.0006*s_,1.40,1.25,k=.003) for s_ in range(3)]                # thumb
        for i in range(5): dp=rng.uniform(-.8,.8); q=[S(-.400)+(ax*np.cos(ph0+dp*.4)+az*np.sin(ph0+dp*.4))*.0290,at(.70,ph0+dp,R0*1.06),at(1.5,ph0+dp*1.05,R0*1.13)]; p.chain(crv(q,7),np.array([.0030,.0026,.0022,.0020,.0020,.0018,.0016]),k=.003,mat=SINEW)                    # what sinew is left
    p.ell(LC,(.0360,.0420,.0360),k=.012,mat=EMBER)                                                                                                                 # the corpse-light: a clot with tongues, not a lamp
    for i in range(9): v=nrm(rng.normal(size=3)); w_=nrm(np.cross(v,V(.3,.2,1.))); p.chain(crv([LC+v*.024,LC+v*.040+w_*.008,LC+v*.049+w_*.022],6),[.0125,.0110,.0090,.0065,.0042,.0018],k=.010,mat=EMBER)
    return p
PARTS=dict(flesh=(body,(-.84,-.32,-.02),(.90,.22,1.68),.0038,13200),head=(face,(-.13,-.24,1.42),(.13,.13,1.86),.0018,8200),robe=(robe,(-.32,-.24,.66),(.52,.32,2.10),.0036,10900),staff=(staff,(-.75,-.66,.70),(-.52,.34,1.02),.0018,7200))
DENS=dict(flesh=.95,head=1.9,robe=1.05,staff=1.45); WBLEND=dict(flesh=.012,head=.010,robe=.030); WSMOOTH=dict(flesh=9,head=6,robe=14)
# ------------------------------------------------ the habit: skirt, shoulder cape, one long sleeve, and the linen with the office on it, before and behind
UV=dict(skirt=(.004,.430),cape=(.436,.712),sleeve=(.718,.832),front=(.838,.916),back=(.922,.996))
def uvs(U,T_,k): a,b=UV[k]; return np.stack([a+U*(b-a),1-FOOT+.006+T_*(FOOT-.012)],-1)
def legs(X,T_,hip=1.,lo=.55):                                                     # the skirt goes with the legs, and its foot with the shins
    L=ss(-.13,.13,X); s=ss(.0,.24,T_)*.94*hip; k=ss(lo-.09,lo+.16,T_)*.86; return dict(Hips=1-s,LeftUpperLeg=s*L*(1-k),RightUpperLeg=s*(1-L)*(1-k),LeftLowerLeg=s*L*k,RightLowerLeg=s*(1-L)*k)
def pleat(a,T_): return (.50*np.sin(11*a+.6+.5*np.sin(3*a))+.30*np.sin(19*a+2.1)+.32*np.sin(6*a-1.1)+.14*np.sin(31*a+.3))*(.30+.70*T_)
def skirt_xy(a,T_,off=0.):
    c,s=np.cos(a),np.sin(a); bk=np.clip(s,0,1); fl=T_**.85; R=(.152+.100*fl)+off; Ry=(.124+.078*fl+.070*bk*fl)+off; f=1+pleat(a,T_)*(.055+.095*T_); return c*R*f,s*Ry*f+.002
def cloth():
    U,T_=grid(15,105); a=U*2*np.pi+np.pi/2; X,Y=skirt_xy(a,T_); z1=.150-.075*np.clip(np.sin(a),0,1)+.045*np.sin(2*a+.8)+.020*np.sin(5*a); Zz=1.066+(z1-1.066)*T_; sheet(np.stack([X,Y,Zz],-1),uvs(U,T_,'skirt'),W_(U.shape,**legs(X,T_)))
    # the linen: a hand's breadth and a half, over the breast to the shin and down the back
    for k,sg in(('front',-1),('back',1)):
        U,T_=grid(20,11); zt=1.455 if sg<0 else 1.485; zb=.300 if sg<0 else .215; Zz=zt+(zb-zt)*T_; hw=np.interp(Zz,[.2,.9,1.06,1.30,1.50],[.140,.112,.094,.108,.094]); s=(U-.5)*2; x=s*hw+(.012*np.sin(Zz*5.1+sg))*np.clip((1.0-Zz)/.5,0,1)
        rx,ry=prof(np.clip(Zz,1.05,1.48)); up=ry+.016; ta=np.clip((1.066-Zz)/(1.066-.12),0,1); aa=np.arctan2(sg*np.sqrt(np.clip(1-(x/(.152+.10*ta))**2,.05,1)),x/(.152+.10*ta)); Xs,Ys=skirt_xy(aa,ta,.013); yb=np.abs(Ys)+.008+.010*np.sin(7*s+Zz*9)*ta; ytop=up*np.sqrt(np.clip(1-(x/(rx+.05))**2,.1,1))+.006*np.sin(s*5+1)*np.clip((1.3-Zz)/.2,0,1); m=ss(1.10,1.02,Zz); y=ytop*(1-m)+yb*m
        if sg>0: y=y+.022*ss(1.36,1.46,Zz)
        lw=legs(x,ta,1.,.55); u_=ss(1.22,1.34,Zz); sp=ss(1.03,1.13,Zz)*(1-u_); h_=1-u_-sp; w={k2:v*h_ for k2,v in lw.items()}; w.update(UpperChest=u_,Spine=sp); P=np.stack([x,sg*y,Zz],-1); P=P if sg<0 else P[:,::-1]; w=w if sg<0 else {k2:v[:,::-1] for k2,v in w.items()}; sheet(P,uvs(U,T_,k),W_(U.shape,**w))
    # the shoulder cape, open under the jaw
    U,T_=grid(9,73); gap=.20; a=-np.pi/2+gap+U*(2*np.pi-2*gap); c,s=np.cos(a),np.sin(a); q=[0,.34,.68,1.]; I=lambda v:np.interp(T_,q,v); wl=np.abs(c)**1.5; fr=(s<0); rl,zl=I([.112,.200,.280,.350]),I([1.528,1.522,1.446,1.350]); rf=np.where(fr,I([.100,.146,.162,.176]),I([.128,.168,.184,.202])); zf=np.where(fr,I([1.488,1.420,1.325,1.225]),I([1.508,1.425,1.310,1.170])); f=1+.045*T_*(np.sin(9*a+.4)+.6*np.sin(17*a+1.9)); X=c*(rl*wl+(rf*1.02+.03)*(1-wl))*f; Y=np.sign(s)*np.abs(s)**.52*rf*f; Zz=zl*wl+zf*(1-wl)+.016*np.sin(4*a+.7)*T_
    ar=ss(.13,.27,np.abs(X))*.86; Lf=(X>0).astype(F); sheet(np.stack([X,Y,Zz],-1),uvs(U,T_,'cape'),W_(U.shape,UpperChest=1-ar,LeftUpperArm=ar*Lf,RightUpperArm=ar*(1-Lf)))
    # the sleeve they left it: wide as a bell, down past the hand on its hanging side
    b,h=J['LeftLowerArm'],J['LeftHand']; d=nrm(h-b); un=nrm(V(-.707,0,-.707)*.72+V(0,1.,0)*.70); un=nrm(un-d*np.dot(un,d)); e2=np.cross(d,un); U,T_=grid(9,37); a=U*2*np.pi+np.pi; lo=np.clip(np.cos(a),0,1)**1.4; r=.0585+.034*T_+.115*lo*T_**1.6; f=1+.07*T_*(np.sin(7*a+1)+.6*np.sin(13*a)); al=.055+.215*T_+.070*lo*T_**2; P=b+d*al[...,None]+un*(np.cos(a)*r*f)[...,None]+e2*(np.sin(a)*(.0585+.056*T_)*f)[...,None]
    k=.35*np.clip(1-T_*4,0,1); sheet(P,uvs(U,T_,'sleeve'),W_(U.shape,LeftLowerArm=1-k,LeftUpperArm=k))
# ------------------------------------------------ surface
def height(pc,p,w):
    k={'head':2.0,'staff':2.0}.get(pc.name,1.)
    if pc.name=='robe':
        h,m=FL.relief(pc,p,w,DS=2.3,linen=True); big=(lic(p,pc.vol,46,6.6,.0070,13)-.5)/.105; f1=noise(p,25,2.7,3)-.5; f2=noise(p,9,1.3,2)-.5; nap=noise(p,300,3.3,2)-.5; cru=noise(p*A((1.,1.,.45)).astype(F),70,5.2,3)-.5; pill=1-ss(.06,.30,worley(p,190,7.)[0]); pill*=ss(.52,.70,noise(p,14,2.,2)); m['wf']=ss(-1.4,1.6,big); m['pill']=pill; hw=.0030*f1+.0014*np.clip(big,-2,2)+.0010*f2+.0012*nap+.0032*cru+.0007*pill
        st=np.sin((p[:,0]+p[:,1]*.7)*900+p[:,2]*700); h=w[:,0]*hw+w[:,1]*(.0006*st+.0008*m['lump']+.0004*m['fib'])+w[:,2]*(.0004*m['fib'])+w[:,3]*(.0010*m['lump']+.0005*m['fib'])+w[:,4]*hw*.7; return h,m
    h,m=FL.relief(pc,p,w,DS=2.3,k=k,veins=1.5 if pc.name=='flesh' else .8,crease=1.35)
    if pc.name=='staff':
        cr=np.abs(noise(p*A((1.,.22,1.)).astype(F),60,4.8,3)-.5); cr=(1-ss(.004,.030,cr))*ss(.45,.62,noise(p,22,3.1,2)); m['split']=cr; fl=noise(p,130,8.8,3)-.5; h=w[:,2]*(.0009*fl-.0013*cr+.0003*m['fib'])+w[:,0]*.0006*m['fib']+w[:,1]*(.0006*m['fib']+.0006*fl)+w[:,3]*.0022*fl+w[:,4]*.0004*fl
    elif pc.name=='head': grit=noise(p,260,5.5,2)-.5; h=h*(w[:,4]<.5)+w[:,4]*.0006*grit
    return h,m
EM,HOT=np.array([[.30,1.,.17]],np.float32),np.array([[.70,1.,.46]],np.float32); THR=O+V(0,-.046,-.068); RH=J['RightHand']; EL=J['RightLowerArm']
def paint(pc,p,m,w,gn,av):
    n1=noise(p,8,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,17,2.4,4)[:,None]; W_c=[w[:,i:i+1] for i in range(5)]; e=np.zeros((len(p),3),F); cav=ss(.20,.80,av)[:,None]; fib=np.clip(m['fib']*.5+.5,0,1)[:,None]
    iron=mix(col(.034,.032,.034),col(.085,.080,.080),n2); iron=mix(iron,col(.135,.055,.026)*(.6+.8*n2),ss(.46,.62,noise(p,30,4.8,4))[:,None]*.85); cord=mix(col(.075,.055,.035),col(.215,.165,.105),n2*.5+.5*n1)*(.75+.45*fib); cord=mix(cord,col(.030,.022,.017),ss(.52,.72,n3)*.6)
    bone=mix(col(.33,.27,.185),col(.60,.52,.39),ss(.30,.66,n1)); bone=mix(bone,col(.145,.085,.048),ss(.48,.66,n3)*.62); bone=mix(bone,col(.050,.052,.036),(1-cav)*.75)*(.86+.24*fib)
    if pc.name in('flesh','head'):
        z=p[:,2]; dirt=ss(.30,.02,z+.10*(n1[:,0]-.5))*.80 if pc.name=='flesh' else 0*z; dirt=np.maximum(dirt,.55*ss(.66,.78,p[:,0]+.03*(n2[:,0]-.5))) if pc.name=='flesh' else dirt
        a,r=FL.dead(p,m,w,av,pale=(.345,.318,.272),deep=(.150,.128,.118),bruise=(.118,.050,.066),mould=(.088,.105,.070),dirt=dirt,raw=((.020,.006,.007),(.085,.020,.020)),dark=((.034,.032,.034),(.085,.078,.076)),blot=.58)
        a=a*(1-W_c[4])+iron*W_c[4]*(.35+.65*cav)
        if pc.name=='flesh':                                                         # the hand on the staff: the light has gone up its veins
            d=nrm(RH-EL).astype(F); s=(p-EL.astype(F))@d/.29; near=(p[:,0]<-.33)*(np.linalg.norm(p-EL.astype(F)-np.outer(np.clip(s,0,1.6)*.29,d),axis=1)<.12); fade=ss(.10,1.05,s)*near; q=p-np.outer((p-RH.astype(F))@d,d)*.70; v=np.abs(noise(q.astype(F),30,41.,3)-.5); core=(1-ss(.0,.016,v))*fade*w[:,0]; halo=(1-ss(.0,.075,v))*fade*w[:,0]; a=mix(a,col(.030,.050,.026),(halo*.72)[:,None]); e+=mix(EM,HOT,ss(.7,1.,core)[:,None])*(core*.80+halo*.035)[:,None]
            th=np.linalg.norm((p-V(0,-.085,1.545).astype(F))*A((1.,1.,.55)).astype(F),axis=1); e+=EM*a*(np.exp(-(th/.040)**2)*.55*w[:,0])[:,None]
        else:
            q=p-THR.astype(F); de=np.linalg.norm(q*A((1.35,1.,.62)).astype(F),axis=1); wis=.45+.9*ss(.35,.70,noise(p,95,2.2,3)); k=w[:,3]*(.35+.65*np.exp(-(de/.024)**2))*wis; e+=mix(EM,HOT,ss(.70,1.1,k)[:,None])*np.clip(k,0,1)[:,None]*.85                       # and out through the mouth, on teeth, tongue and the torn cheeks
            face=np.clip(-(gn*q).sum(1)/(np.linalg.norm(q,axis=1)+1e-6),0,1); g=np.exp(-(de/.046)**2)*(.30+.90*face)*(1-w[:,3]); e+=EM*(a*2.1+.012)*(g*.85)[:,None]; seam=ss(.012,.004,np.min([np.linalg.norm((p-(T(x*.0312,-.0870,.0365)).astype(F))*A((.62,1.,1.)).astype(F),axis=1) for x in(1,-1)],0))*(w[:,1]); e+=EM*(seam*.30)[:,None]; a=mix(a,col(.055,.020,.022),(ss(.020,.007,np.min([np.linalg.norm((p-(T(x*.0312,-.0860,.0340)).astype(F))*A((.75,1.,.8)).astype(F),axis=1) for x in(1,-1)],0))*w[:,0]*.55)[:,None])
        return a,r.astype(F),e
    if pc.name=='robe':
        wl=wool(n1,n2,n3,m['wf'][:,None],m['pill'][:,None])*col(.84,1.,.98)*(.72+.56*noise(p,240,9.1,2))[:,None]; wl=mix(wl,col(.135,.124,.098),(ss(.80,.98,av)*.30+ss(.62,.78,noise(p,20,31.,4))*.28)[:,None]); inn=mix(col(.010,.009,.008),col(.026,.023,.019),n2); ton=mix(col(.032,.016,.014),col(.120,.062,.046),n2)*(.6+.6*fib); a=W_c[0]*wl+W_c[1]*cord+W_c[2]*bone+W_c[3]*ton+W_c[4]*inn; r=w[:,0]*.93+w[:,1]*.86+w[:,2]*.5+w[:,3]*.52+w[:,4]*.95
        q=p-(O+V(0,-.09,-.07)).astype(F); dq=np.linalg.norm(q,axis=1); e+=EM*(a*2.4+.006)*(np.exp(-(dq/.075)**2)*np.clip(-(gn*q).sum(1)/(dq+1e-6)+.15,0,1)*.75)[:,None]
        return a*(.26+.74*cav),r.astype(F),e
    q=p-PS.astype(F); dl=np.linalg.norm(q,axis=1); curl=np.stack([noise(p,46,2.+7*i,2)-.5 for i in range(3)],1)*.030; rid=1-np.abs(noise((p+curl).astype(F),58,5.5,3)-.5)*5.; rid=np.clip(rid,0,1); lt=mix(EM,HOT,ss(.45,1.,rid)[:,None])*(.30+.70*rid)[:,None]*ss(.058,.030,dl)[:,None].clip(.45,1)
    b2=mix(bone,bone*.35,m['split'][:,None]*.8); b2=mix(b2,col(.052,.040,.030),(np.exp(-((p[:,1]+.030)/.060)**2)*.55*(.6+.6*n2[:,0]))[:,None]); sin=mix(col(.045,.018,.014),col(.150,.062,.042),n2)*(.7+.5*fib); a=W_c[0]*cord+W_c[1]*sin+W_c[2]*b2+W_c[3]*col(.05,.12,.04)+W_c[4]*iron; r=w[:,0]*.86+w[:,1]*.46+w[:,2]*(.46+.22*n2[:,0])+w[:,3]*.6+w[:,4]*.55; a=a*(.28+.72*cav)
    face=np.clip(-(gn*q).sum(1)/(dl+1e-6),0,1); e+=lt*W_c[3]+EM*(a*1.5+.006)*(np.exp(-(np.maximum(dl-.040,0)/.036)**2)*(.05+.95*face)*(1-w[:,3]))[:,None]; return a,r.astype(F),e
def metal(pc,p,m,w): return w[:,4]*(.60 if pc.name in('head','staff') else 0.)*(1-ss(.46,.62,noise(p,30,4.8,4)))
def wool(n1,n2,n3,f,pill):                                                            # habit wool: black once, gone the colour of ditch water, mould in it
    c=lambda *q:np.array(q,np.float32); s=mix(c(.020,.019,.015),c(.066,.060,.044),np.clip(ss(.28,.72,n1)*.45+.30*n2+.35*f,0,1)); s=mix(s,c(.046,.058,.036),ss(.54,.70,n3)*.55); s=mix(s,c(.105,.094,.070),pill*.40); return mix(s,c(.016,.014,.012),ss(.60,.76,1-n1)*.5)
OFFICE=None
def office(H,S):                                                                     # four-line staves and square notes, by hand: no two the same
    global OFFICE
    if OFFICE is None or OFFICE[0].shape!=(H,S):
        import cv2; ink=np.zeros((H,S),np.uint8); red=np.zeros((H,S),np.uint8); r=np.random.default_rng(9); s=S/2048
        for k in('front','back'):
            x0,x1=[int(v*S) for v in UV[k]]; m=int(13*s); x0+=m; x1-=m; y=H*(.085 if k=='front' else .15); st=6.4*s; adv=st*6.6
            while y<H*.90:
                sl=r.uniform(-.010,.010); ln=lambda x,j:y+j*st+(x-x0)*sl
                for j in range(4): cv2.line(red,(x0,int(ln(x0,j)*16)//16),(x1,int(ln(x1,j))),190,max(1,int(round(1.1*s))),cv2.LINE_AA)
                x=x0+int((r.uniform(22,30) if r.random()<.35 else 5)*s);
                if x>x0+15*s: cv2.rectangle(red,(x0,int(ln(x0,-.9))),(x0+int(15*s),int(ln(x0,3.8))),255,-1); cv2.circle(red,(x0+int(8*s),int(ln(x0,1.4))),int(4*s),40,max(1,int(2*s)),cv2.LINE_AA)
                pos=r.integers(1,6)
                while x<x1-6*s:
                    n=r.choice([1,1,2,3]); w_=5.4*s
                    for q in range(n):
                        pos=int(np.clip(pos+r.integers(-2,3),0,6)); yy=ln(x,pos*.5); cv2.rectangle(ink,(int(x),int(yy-w_*.42)),(int(x+w_),int(yy+w_*.46)),255,-1);
                        if q and n>1: cv2.line(ink,(int(x),int(yy)),(int(x),int(yl)),255,max(1,int(1.3*s)))
                        yl=yy; x+=w_*(.98 if r.random()<.7 else .55)
                    if r.random()<.3: cv2.line(ink,(int(x),int(yl)),(int(x),int(yl+st*1.8)),255,max(1,int(1.2*s)))
                    x+=r.uniform(3,9)*s
                    if r.random()<.10: x+=18*s
                y+=adv*(1. if r.random()<.86 else 1.6)
        OFFICE=[cv2.GaussianBlur(q,(0,0),.55*s).astype(np.float32)/255 for q in(ink,red)]
    return OFFICE
def paint_cloth(X,Y,N_n):
    H,S=X.shape; cp=(X>UV['cape'][0]-.003)&(X<UV['cape'][1]+.003); sv=(X>UV['sleeve'][0]-.003)&(X<UV['sleeve'][1]+.003); Xw=(X*np.where(cp,1.75,np.where(sv,1.35,1.))).astype(F); Yw=(Y*np.where(cp,.34,np.where(sv,.27,1.))).astype(F); N_n=lambda a,b,z,o:noise(np.stack([Xw*a,Yw*b,X*0+z],-1).reshape(-1,3).astype(F),1.,z,o).reshape(H,S)      # the cape and the sleeve lie wide and short in the map: same wool, same grain
    mx=lambda a,b,t:a*(1-t[...,None])+b*t[...,None]; c=lambda *q:np.array(q,F); big=N_n(16,5,3.,4); mot=N_n(60,20,4.,3); fine=N_n(340,110,2.,3); fo=N_n(75,1.6,1.,2); n3=N_n(30,10,8.,4); pill=ss(.70,.80,N_n(300,100,12.,2))
    a=wool(big[...,None],(mot*.5+fine*.5)[...,None],n3[...,None],ss(.25,.8,fo)[...,None],pill[...,None]).astype(F); a=a*(.80+.40*fine)[...,None]; sk=X<UV['skirt'][1]+.003; mud=ss(.50,1.,Y+.40*(mot-.5))*sk; a=mx(a,c(.062,.050,.036)*(.6+.8*mot[...,None]),mud*.80); a=mx(a,c(.014,.012,.010),ss(.80,1.05,Y+.35*(big-.5))*sk*.7); a=mx(a,c(.050,.066,.036),ss(.56,.68,n3)*ss(.3,.7,Y)*.5)
    ro=.95+0*fo; Hm=(fo*2.2+big*1.0+mot*.6+fine*.7+pill*.5).astype(F); edge=.945+.085*(N_n(22,0.,5.,3)-.5)+.11*(N_n(90,.6,6.,2)-.5)-.05*ss(.55,.75,N_n(9,0.,7.,2)); d=edge-Y; hole=N_n(26,9,7.,3)+.10*(N_n(120,40,3.,2)-.5); d=np.minimum(d,(.735-hole)*.8+ss(.45,.15,Y)*.3)
    # the linen
    li=X>UV['front'][0]-.003; ink,red=office(H,S); l=mx(c(.150,.118,.078),c(.430,.365,.262),np.clip(ss(.25,.75,big)*.55+.45*mot,0,1)); wv=.5+.5*np.sin(X*S*1.35)*np.sin(Y*H*1.35); l=l*(.80+.22*fine+.10*wv)[...,None]; fade=ss(.30,.52,N_n(26,9,21.,3)+.10)*(.60+.40*fine); l=mx(l,c(.200,.045,.030),red*fade*.85); l=mx(l,c(.022,.015,.012),ink*np.clip(fade*1.25,0,1)*.95)
    run=ss(.50,.64,N_n(80,2.2,15.,3))*ss(.0,.10,Y)*ss(.42,.20,Y+.25*(big-.5)); l=mx(l,c(.052,.020,.016),run*.80*(X<UV['front'][1])); l=mx(l,c(.078,.074,.042),ss(.52,.68,n3)*.55); l=mx(l,c(.050,.039,.028),ss(.52,1.,Y+.45*(mot-.5))*.88)            # what ran out of the mouth for years; mud
    e2=.90+.16*(N_n(60,0.,31.,3)-.5)+.10*(N_n(240,1.,6.,2)-.5); u0=np.where(X<UV['front'][1]+.002,UV['front'][0],UV['back'][0]); uu=(X-u0)/.078; side=np.minimum(uu,1-uu); d2=np.minimum(e2-Y,(side-.030*ss(.45,.60,N_n(4,30,9.,3)))*.6+.004); d2=np.minimum(d2,(.750-hole)*.8+ss(.5,.2,Y)*.3); hemst=ss(.030,.045,side)*ss(.070,.055,side)
    a=np.where(li[...,None],l,a); d=np.where(li,d2,d); Hm=np.where(li,(big*1.1+mot*.5+fine*.6+wv*.25+hemst*.6-ink*.15).astype(F),Hm); al=(d>0).astype(F); a=mx(a,a*.45,ss(.020,.0,d)*.8); return a.astype(F),ro.astype(F),al,Hm
