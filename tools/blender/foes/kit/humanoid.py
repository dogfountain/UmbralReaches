"""Shipped skeleton (J[bone] = rest position, x left, -y forward, z up, metres) and sculpting helpers. Run from a foe's folder; shipped.txt holds the path of the glb being replaced."""
import numpy as np,json,struct,sys
from lib import *
BARK,ROOT,BONE,EMBER,HOOF=range(5); A=np.array; GLB=open('shipped.txt').read().split()[0]
d=open(GLB,'rb').read(); nj=struct.unpack('<I',d[12:16])[0]; js=json.loads(d[20:20+nj]); bn=d[20+nj+8:]
sk=js['skins'][0]; names=[js['nodes'][k]['name'] for k in sk['joints']]; _a=js['accessors'][sk['inverseBindMatrices']]; _v=js['bufferViews'][_a['bufferView']]
_M=np.frombuffer(bn,'<f4',_a['count']*16,_v.get('byteOffset',0)).reshape(-1,4,4).transpose(0,2,1); J={}
for n,m in zip(names,_M): q=np.linalg.inv(m.astype(float))[:3,3]; J[n]=A([q[0],-q[2],q[1]])
class LP(Prims):
    def __init__(s): super().__init__(); s.lab=[]; s.cur='Hips'
    def add(s,*a,**k): super().add(*a,**k); s.lab.append(s.cur)
    def bone(s,a,b,r,h0=1.6,h1=1.6,k=.010,mat=BONE,bow=(0,0,0)):       # a long bone: shaft waisted, ends swollen, a little bowed
        a,b=A(a,float),A(b,float); t=np.array([0,.10,.24,.5,.76,.90,1.]); q=a+(b-a)*t[:,None]+A(bow)*(4*t*(1-t))[:,None]; s.chain(q,r*np.array([h0,h0*.86,1.06,.92,1.06,h1*.86,h1]),k=k,mat=mat)
B=dict(mat=BONE)
def skullprims(p,off,sc=1.,yaw=0.,pitch=0.,eyes=True,jawless=False,teeth=True):
    """a human skull about its own base (0,0,0): x across, -y forward, z up"""
    cy,sy,cp,sp=np.cos(yaw),np.sin(yaw),np.cos(pitch),np.sin(pitch); Rz=A([[cy,-sy,0],[sy,cy,0],[0,0,1]]); Rx=A([[1,0,0],[0,cp,-sp],[0,sp,cp]]); M=Rz@Rx; T=lambda *q:M@(A(q,float)*sc)+off
    e=lambda c,r,k=.02,op=0,mat=BONE:p.ell(T(*c),tuple(sc*x for x in r),k=k*sc,op=op,mat=mat,yaw=yaw,pitch=pitch,dir=M@A((0,-.3,-1.)))
    c=lambda pts,r,k=.012,mat=BONE:p.chain(A([T(*q) for q in pts]),sc*A(r,float),k=k*sc,mat=mat)
    e((0,.012,.100),(.073,.092,.077)); e((0,-.050,.094),(.057,.044,.050),.03); e((0,-.060,.022),(.040,.038,.046),.020); e((0,-.074,-.004),(.0315,.031,.0215),.016)
    for x in (1,-1):
        c([(x*.056,-.056,.056),(x*.046,-.076,.069),(x*.024,-.092,.071),(0,-.089,.064)],[.009,.0125,.0125,.010],.010)                 # brow
        c([(x*.034,-.082,.008),(x*.058,-.062,.018),(x*.0690,-.026,.028),(x*.0520,.012,.036)],[.0125,.0125,.0075,.0100],.014); e((x*.043,.022,.030),(.018,.026,.026),.018)              # cheekbone
    for x in (1,-1):
        e((x*.079,-.012,.070),(.017,.038,.036),.02,1,BONE); e((x*.0305,-.090,.040),(.0220,.040,.0195),.006,1,EMBER); e((x*.048,-.070,-.012),(.014,.022,.016),.014,1,BONE)
        e((x*.0060,-.100,.010),(.0072,.024,.0125),.004,1,EMBER)
        if eyes: e((x*.0300,-.052,.040),(.0072,.0072,.0072),.002,0,EMBER)
    if teeth:
        for i in range(10):
            th=(i-4.5)/4.5*1.20; u=A((.0275*np.sin(th),-.078-.0265*np.cos(th),-.022)); big=.0054 if abs(i-4.5)<1.6 else .0048
            if i in (2,7) and not eyes: continue
            c([tuple(u),tuple(u*A((.97,1,1))+A((0,0,-.0215 if i%5 else -.014)))],[big*.92,big*.78],.0008)
def mirror(x,q): return A((q[0]*x,q[1],q[2]),float)