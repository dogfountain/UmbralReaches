"""The Gaunt: buried alive in its shroud, and it ran. The linen is still drawn over the face, sucked into the open mouth; the elbows have split into blades of bone. Long, pale, light on its feet."""
from anatomy import *
import flesh
NAME='gaunt'; FOOT=.24; MATERIALS=('Flesh','Shroud'); CLAY=[(.50,.44,.40),(.24,.07,.06),(.66,.58,.45),(1.,.55,.12),(.46,.42,.36)]
O=J['Head']+V(0,.004,.004)
def blade(p,side,L):                                       # the elbow drawn out into a scythe
    a,b,c=J[side+'UpperArm'],J[side+'LowerArm'],J[side+'Hand']; d,f,o,_=frame(b,c); u=frame(a,b)[0]; p.cur=side+'LowerArm'; back=(u*.55-d*.35-f*.75); back/=np.linalg.norm(back); q=crv([b-d*(-.03)-f*.014,b+back*L*.42,b+back*L*.80+u*L*.10,b+back*L+u*L*.28],10); p.chain(q,np.interp(np.linspace(0,1,10),[0,.2,.7,1],[.0125,.0118,.0075,.0012]),k=.006,mat=BONE)
    p.chain(q[:7]+d*.006+f*.004,np.interp(np.linspace(0,1,7),[0,.5,1],[.0095,.0085,.0040]),k=.006,mat=BONE); [p.ell(b-f*.012+o*s*.012,(.0150,.0140,.0180),k=.010,mat=SKIN) for s in(1,-1)]
def body():
    rng=np.random.default_rng(21); p=LP(); torso(p,1.0,.62,ribs=10,rng=rng); neck(p,1.,.8); [arm(p,s,1.,.66,claws=.052,curl=.35,fingers=1.25,rng=rng) for s in('Left','Right')]; [leg(p,s,1.,.72,nails=.010,rng=rng) for s in('Left','Right')]; blade(p,'Left',.150); blade(p,'Right',.205)
    p.cur='UpperChest'; C=V(.052,-.085,J['UpperChest'][2]+.105); p.ell(C,(.030,.030,.046),k=.012,mat=SINEW,op=1); [p.chain(crv([C+V(-.034,-.010,.030-.024*i),C+V(.0,-.016,.022-.024*i),C+V(.036,.004,.018-.024*i)],7),np.array([.0058,.0064,.0062,.0058,.0060,.0062,.0056])*(1 if i!=1 else .8),k=.004,mat=BONE) for i in range(3)]       # the ribs show bare where the hide tore
    return p
def hood():                                                # the shroud, wet on the skull: brow, sockets, nose and an open mouth read through it
    p=LP(); p.cur='Head'; k=dict(mat=DARK); e=lambda c,r,kk=.02,op=0,mat=DARK:p.ell(O+V(*c),r,k=kk,op=op,mat=mat)
    e((0,.018,.110),(.0830,.1030,.0880)); e((0,-.046,.090),(.0690,.0560,.0640),.035); e((0,-.054,.020),(.0580,.0470,.0620),.035); e((0,-.072,.012),(.0125,.0420,.0260),.018)
    for x in(1,-1): p.chain(crv([O+V(x*.064,-.052,.066),O+V(x*.040,-.0920,.078),O+V(0,-.0990,.072)],7),np.array([.009,.0115,.012,.012,.0115,.011,.010]),k=.016,**k); p.ell(O+V(x*.050,-.066,.026),(.0180,.0230,.0150),k=.022,**k); e((x*.0325,-.1080,.044),(.0205,.0230,.0165),.014,1); p.ell(O+V(x*.0325,-.0740,.043),(.0110,.0100,.0085),k=.006,mat=EMBER)
    p.cur='Jaw'; e((0,-.060,-.062),(.0480,.0480,.0320),.030); [p.chain(crv([O+V(x*.066,-.004,.010),O+V(x*.056,-.040,-.045),O+V(x*.022,-.086,-.070)],7),np.full(7,.0135),k=.020,**k) for x in(1,-1)]; p.cur='Head'; e((0,-.1130,-.020),(.0240,.0330,.0270),.012,1); p.ell(O+V(0,-.062,-.022),(.0200,.0140,.0220),k=.006,mat=EMBER)
    rng=np.random.default_rng(3)
    for i in range(9):                                     # the cloth pulls into the mouth
        t=i/9*2*np.pi+rng.uniform(-.2,.2); u=V(np.cos(t),0,np.sin(t)); p.chain(crv([O+V(0,-.0860,-.020)+u*V(.021,1,.024)[0]*1.0,O+V(0,-.1010,-.020)+u*.034,O+V(0,-.0860,-.018)+u*.066+V(0,.018*abs(np.cos(t))*2,0)],7),np.array([.0030,.0046,.0050,.0046,.0038,.0028,.0016]),k=.008,**k)
    N=J['Neck']                                            # and hangs from it like a veil: folds from the crown to the collarbones, open only at the face
    for i in range(23):
        t=(i/22-.5)*2*2.62+np.pi/2+rng.uniform(-.05,.05); u=V(np.cos(t),np.sin(t),0); fr_=max(0,-u[1]); r1=(.150+.020*rng.random())*(1-.22*abs(u[1])); q=[O+V(u[0]*.066,.018+u[1]*.082,.130),O+V(u[0]*.086,.022+u[1]*.098,.050),V(u[0]*.092,N[1]+.026+u[1]*.090,N[2]+.040),V(u[0]*r1,N[1]+.020+u[1]*r1*.80,N[2]-.030-.055*fr_-.020*rng.random())]; c_=crv(q,11)
        for j in range(10): p.cur='Head' if j<4 else 'Neck' if j<7 else 'UpperChest'; p.cone(c_[j],c_[j+1],*(np.interp([j/10,(j+1)/10],[0,.3,.75,1],[.0100,.0125,.0140,.0085])*(1.18 if i%2 else .80)),k=.0125,**k)
    a=np.linspace(0,2*np.pi,30); p.cur='Neck'; p.chain(np.stack([np.cos(a)*.079,N[1]+.016+np.sin(a)*.071,N[2]+.034+.016*np.sin(a+.6)],1),.0075+.0025*np.sin(a*5),k=.006,mat=SINEW)       # the cord that shut it
    return p
PARTS=dict(body=(body,(-.95,-.40,-.02),(.95,.42,1.87),.0042,30000),hood=(hood,(-.18,-.22,J['Neck'][2]-.10),(.18,.18,O[2]+.24),.0024,8000))
DENS=dict(body=1.,hood=1.7); WBLEND=dict(body=.013,hood=.012); WSMOOTH=dict(body=10,hood=8)
def height(pc,p,w): return flesh.relief(pc,p,w,DS,2.2 if pc.name=='hood' else 1.,veins=.8,crease=.5,linen=True)
def paint(pc,p,m,w,gn,av):
    z=p[:,2]; ax=np.abs(p[:,0]); n=noise(p,8,1.1,4); dirt=np.maximum(ss(.62,.80,ax+.10*(n-.5))*.9,ss(.30,.0,z+.14*(n-.5))*.8); a,r=flesh.dead(p,m,w,av,pale=(.430,.395,.350),deep=(.205,.180,.165),bruise=(.150,.085,.105),mould=(.20,.19,.15),dirt=dirt,blot=.42,linen=((.270,.240,.195),(.610,.560,.465)))
    e=np.zeros((len(p),3),F); EM=col(1.,.42,.09)
    if pc.name=='hood': mo=np.linalg.norm(p-(O+V(0,-.070,-.020)).astype(F),axis=1); ey=np.min([np.linalg.norm(p-(O+V(x*.0325,-.082,.043)).astype(F),axis=1) for x in(1,-1)],0); k=w[:,3]*(.35+.65*ss(.4,.8,noise(p,80,2.,3)*1.3)); g=(.42*np.exp(-(mo/.026)**2)+.62*np.exp(-(ey/.0125)**2))*(1-w[:,3]); e+=EM*k[:,None]+col(1.,.36,.10)*(g*(.55+.6*m['fold']))[:,None]*.75      # the coals shine through the weave
    return a,r,e
def cloth():
    G=globals(); H=J['Hips']; N=J['Neck']; zt=H[2]+.085; flesh.wrap(G,zt,H[2]-.33,.120,.092,.020,.030,.004,.250,.4,cy=H[1]+.012,drop=.45,skew=2.); flesh.wrap(G,zt+.006,H[2]-.12,.127,.099,.030,.036,.256,.390,2.4,rows=6,cols=45,cy=H[1]+.012)
    def tail(x0,y0,z0,l,wd,u0,u1,seed,side,bone='UpperChest',b2='Spine'):                  # the winding sheet's loose ends stream behind it
        U,T=grid(13,9); s_=np.sin(5*T+seed)*.030*T; P=np.stack([x0+(U-.5)*wd*(1-.25*T)+side*.085*T**1.4+s_,y0+.105*T**.7+.030*np.sin(7*T+3*U+seed)*T,z0-l*T],-1); w=np.clip(T*1.1,0,1)*.75; sheet(P,np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,**{bone:1-w,b2:w}))
    tail(.045,N[1]+.082,N[2]+.005,.62,.150,.396,.520,1.2,.6); tail(-.050,N[1]+.086,N[2]-.010,.84,.125,.526,.630,2.9,-.5); tail(.000,O[1]+.110,O[2]+.120,.52,.110,.636,.730,.3,.15,'Head','Neck'); tail(-.105,N[1]-.030,N[2]-.045,.40,.085,.736,.806,4.,-.5)
    U,T=grid(10,57); a=U*2*np.pi*.90+np.pi*.60+np.pi; fo=folds(a*1.4,5.1)*T**.6; ca,sa=np.cos(a),np.sin(a); P=np.stack([ca*(.088+.150*T**.75+.016*fo),N[1]+.020+sa*(.078+.075*T**.7+.016*fo),N[2]+.050-.020*T-(.215+.10*np.maximum(sa,0))*T**1.5-.020*fo*T],-1); L=ss(.05,.9,ca)*T; R_=ss(.05,.9,-ca)*T; sheet(P,np.stack([.396+U*.410,1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Neck=(1-T)*.8,UpperChest=.25+T*(1-.45*(L+R_)),LeftUpperArm=.42*L,RightUpperArm=.42*R_))        # the mantle it tore free of
    for sd,x in(('Left',1),('Right',-1)):                  # wrists and shins still bound
        for a_,b_,t0,t1,r0,r1,u0,u1 in((sd+'LowerArm',sd+'Hand',.52,.98,.030,.027,.812,.870),(sd+'LowerLeg',sd+'Foot',.34,.86,.046,.030,.876,.990)):
            A0,B0=J[a_],J[b_]; d,f_,o_,L=frame(A0,B0); U,T=grid(9,17); a=U*2*np.pi; r=lerp(r0,r1,T)+.0035*np.sin(T*26+a)+.0016*np.sin(5*a+9*T); c=A0+d*(L*lerp(t0,t1,T))[...,None]; P=c+f_*(np.cos(a)*r)[...,None]+o_*(np.sin(a)*r)[...,None]; sheet(P,np.stack([u0+U*(u1-u0),1-FOOT+.006+T*.55*(FOOT-.012)],-1),W_(U.shape,**{a_:np.ones_like(U)}))
def paint_cloth(X,Y,N_n): a,r,al,h=flesh.linen_strip(X,Y,N_n,(.230,.205,.165),(.560,.510,.420),hem=.80,tear=.75,soil=.70,stained=.40); return a,r,al,h
