"""Four-legged foes on the QuadRig skeleton (core/enemy/quad_rig.gd poses it, there are no clips): bones body, front, head, tail, leg_{fl,fr,bl,br}_{hip,knee,foot}.
x across (fl and bl are at x<0), +y FORWARD (a humanoid faces -y), z up. J[bone] = rest position. `from beast import *` in foe.py; EXTERNAL=True: the maps are art/textures/grunt_<kind>_*.png.
Slots as in anatomy.py: SKIN, SINEW, BONE, EMBER, DARK."""
from anatomy import *
LEGS=('fl','fr','bl','br')
class BP(LP):
    def __init__(s): super().__init__(); s.cur='body'
def leg_j(t): return tuple(J[f'leg_{t}_{n}'] for n in('hip','knee','foot'))
def side(t): return -1. if t[1]=='l' else 1.
def digits(p,t,c,dirs,L,r=.0105,arch=.030,claw=.030,mat=SKIN,flat=.007):       # toes or fingers from the middle of a paw c, out along ground directions; the last joint is a claw
    p.cur=f'leg_{t}_foot'
    for (dx,dy),l in zip(dirs,L if np.ndim(L) else [L]*len(dirs)):
        u=V(dx,dy,0)/np.hypot(dx,dy); a=c+u*l*.12; q=crv([a,c+u*l*.45+V(0,0,arch),V(*(c+u*l*.86)[:2],flat+r*.6)],8); p.chain(q,r*np.array([1.15,1.,.92,1.08,.92,.86,.98,.80]),k=.007,mat=mat); e=q[-1]; p.chain(crv([e+V(0,0,.002),e+u*claw*.55+V(0,0,.006),e+u*claw+V(0,0,-.004)],5),[r*.74,r*.70,r*.52,r*.30,r*.08],k=.003,mat=BONE)
def spine(p,pts,n,r,spike=.03,up=(0,0,1),mat=BONE,k=.006):                     # vertebrae along a curve with their spikes
    q=crv(pts,n)
    for i,c in enumerate(q): s=np.interp(i/(n-1),[0,.5,1],r) if np.ndim(r) else r; T=q[min(i+1,n-1)]-q[max(i-1,0)]; T/=np.linalg.norm(T)+1e-9; p.ell(c,(s,s*.62,s*.86),k=k,mat=mat,dir=T); u=V(*up)-T*np.dot(up,T); u/=np.linalg.norm(u)+1e-9; p.cone(c,c+u*(s+spike*s/.02)-T*s*.6,s*.55,s*.12,k=k,mat=mat)
# The shipped mesh node is called 'body' like the bone: Godot then renames the bone body_2 on import, grunt_skin.gd finds no socket of that name and the trunk stays behind while head and legs move. A name of its own for the mesh gives the bone its name back.
for _n in js['nodes']:
    if 'mesh' in _n and _n.get('name') in names: _n['name']='flesh'
