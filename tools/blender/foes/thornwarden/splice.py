"""the new mesh into the shipped glb: skeleton, skin and the 17 clips byte for byte, only the mesh's own accessors replaced"""
import json,struct,pickle,sys,numpy as np
GLB='/home/claude/umbralreaches/art/models/bosses/vb_thornwarden.glb'; OUT=sys.argv[1]
m=pickle.load(open('/home/claude/foes/thornwarden/final.pkl','rb')); d=open(GLB,'rb').read(); nj=struct.unpack('<I',d[12:16])[0]; js=json.loads(d[20:20+nj]); b=d[20+nj+8:]
g=lambda a:np.stack([a[:,0],a[:,2],-a[:,1]],1).astype('<f4'); w=m['w'].copy(); w[w<.012]=0; top=np.argsort(-w,1)[:,:4]; ww=np.take_along_axis(w,top,1); bad=ww.sum(1)<1e-6; print('unweighted',bad.sum()); top[bad]=[m['names'].index('Spine'),0,0,0]; ww[bad]=[1,0,0,0]; ww/=ww.sum(1,keepdims=True); top=np.where(ww>0,top,0)
p=js['meshes'][0]['primitives'][0]; at=p['attributes']; new={at['POSITION']:g(m['v']),at['NORMAL']:g(m['n']),at['TEXCOORD_0']:m['uv'].astype('<f4'),at['TANGENT']:np.c_[g(m['t'][:,:3]),m['t'][:,3]].astype('<f4'),at['JOINTS_0']:top.astype('u1'),at['WEIGHTS_0']:ww.astype('<f4'),p['indices']:m['f'].astype('<u4').reshape(-1,1)}
o=bytearray()
for i,a in enumerate(js['accessors']):
    bv=js['bufferViews'][a['bufferView']]; 
    if i in new:
        x=new[i]; a['count']=len(x); a['componentType']={'<f4':5126,'|u1':5121,'<u4':5125}[x.dtype.str]; a['type']={1:'SCALAR',2:'VEC2',3:'VEC3',4:'VEC4'}[x.shape[1]]; a.pop('normalized',None)
        if 'min' in a: a['min']=x.min(0).astype(float).tolist(); a['max']=x.max(0).astype(float).tolist()
        raw=x.tobytes()
    else: raw=b[bv.get('byteOffset',0):bv.get('byteOffset',0)+bv['byteLength']]
    while len(o)%4:o+=b'\0'
    bv['byteOffset']=len(o); bv['byteLength']=len(raw); o+=raw
while len(o)%4:o+=b'\0'
js['buffers'][0]['byteLength']=len(o); J=json.dumps(js,separators=(',',':')).encode(); J+=b' '*(-len(J)%4)
open(OUT,'wb').write(struct.pack('<III',0x46546C67,2,28+len(J)+len(o))+struct.pack('<II',len(J),0x4E4F534A)+J+struct.pack('<II',len(o),0x004E4942)+o); print('verts',len(m['v']),'tris',len(m['f']),'bytes',len(o))
