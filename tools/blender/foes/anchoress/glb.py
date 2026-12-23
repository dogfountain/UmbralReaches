"""final.pkl -> anchoress.glb: the shipped nodes, skin and clips kept byte for byte, one mesh in place of the two"""
import sys,pickle,json,struct; sys.path[:0]=['/home/claude/foes/anchoress','/home/claude/foes/kit']; import humanoid; from humanoid import *; from humanoid import _a as _ACC
D=pickle.load(open('final.pkl','rb')); v,n,uv,f,t,w=[D[k] for k in ('v','n','uv','f','t','w')]; w=w.copy(); w[w<.02]=0; top=np.argsort(-w,1)[:,:4]; ww=np.take_along_axis(w,top,1); assert (ww.sum(1)>1e-6).all(); ww/=ww.sum(1,keepdims=True); top=np.where(ww>0,top,0); g=lambda a:np.stack([a[:,0],a[:,2],-a[:,1]],1).astype('<f4'); o=bytearray(); BV=[]; AC=[]
def put(x,kind,target=None,mm=False):
    raw=x if isinstance(x,bytes) else x.tobytes()
    while len(o)%4: o.extend(b'\0')
    BV.append(dict(buffer=0,byteOffset=len(o),byteLength=len(raw),**({'target':target} if target else {}))); o.extend(raw)
    if kind is None: return len(BV)-1
    a=dict(bufferView=len(BV)-1,componentType={'<f4':5126,'|u1':5121,'<u4':5125}[x.dtype.str],count=len(x),type=kind)
    if mm: a['min']=x.min(0).astype(float).tolist(); a['max']=x.max(0).astype(float).tolist()
    AC.append(a); return len(AC)-1
SZ={5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}; NC=dict(SCALAR=1,VEC2=2,VEC3=3,VEC4=4,MAT4=16); done={}
def keep(i):
    if i in done: return done[i]
    a=dict(js['accessors'][i]); bv=js['bufferViews'][a['bufferView']]; n_=SZ[a['componentType']]*NC[a['type']]; assert not bv.get('byteStride') or bv['byteStride']==n_; o0=bv.get('byteOffset',0)+a.pop('byteOffset',0); a['bufferView']=put(bytes(bn[o0:o0+n_*a['count']]),None); AC.append(a); done[i]=len(AC)-1; return done[i]
at=dict(POSITION=put(g(v),'VEC3',34962,True),NORMAL=put(g(n),'VEC3',34962),TANGENT=put(np.c_[g(t[:,:3]),t[:,3]].astype('<f4'),'VEC4',34962),TEXCOORD_0=put(uv.astype('<f4'),'VEC2',34962),JOINTS_0=put(top.astype('u1'),'VEC4',34962),WEIGHTS_0=put(ww.astype('<f4'),'VEC4',34962)); idx=put(f.astype('<u4').reshape(-1,1),'SCALAR',34963)
drop=[i for i,x in enumerate(js['nodes']) if x.get('name')=='G_Body']; nodes=[]; mp={}
for i,x in enumerate(js['nodes']):
    if i in drop: continue
    x=dict(x); mp[i]=len(nodes); nodes.append(x)
    if x.get('name')=='G_Gear': x['mesh']=0
for x in nodes:
    if 'children' in x: x['children']=[mp[c] for c in x['children'] if c in mp]
sk2=dict(sk,joints=[mp[c] for c in sk['joints']],inverseBindMatrices=keep(sk['inverseBindMatrices']))
if 'skeleton' in sk: sk2['skeleton']=mp[sk['skeleton']]
an=[dict(a,channels=[dict(c,target=dict(c['target'],node=mp[c['target']['node']])) for c in a['channels']],samplers=[dict(q,input=keep(q['input']),output=keep(q['output'])) for q in a['samplers']]) for a in js['animations']]
js2=dict(asset=dict(version='2.0',generator='Umbral Reaches: anchoress sculpt'),scene=0,scenes=[dict(js['scenes'][0],nodes=[mp[c] for c in js['scenes'][0]['nodes'] if c in mp])],nodes=nodes,skins=[sk2],meshes=[dict(name='G_Gear',primitives=[dict(attributes=at,indices=idx,material=0)])],materials=[dict(name='anchoress_gear',pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=1))],animations=an,accessors=AC,bufferViews=BV,buffers=[dict(byteLength=0)])
while len(o)%4: o.extend(b'\0')
js2['buffers'][0]['byteLength']=len(o); Jb=json.dumps(js2,separators=(',',':')).encode(); Jb+=b' '*(-len(Jb)%4); open('anchoress.glb','wb').write(struct.pack('<III',0x46546C67,2,28+len(Jb)+len(o))+struct.pack('<II',len(Jb),0x4E4F534A)+Jb+struct.pack('<II',len(o),0x004E4942)+bytes(o)); print('anchoress.glb verts',len(v),'tris',len(f),'joints',len(names),'clips',len(an),'KB',len(o)//1024)
