from model import *
class Piece:
    def __init__(s,name,field,h,tris,floor=None): s.name,s.f,s.h,s.tris,s.floor=name,field,h,tris,floor; s.vol=field.dirvol(.0125)
def height(pc,p,w,fine=True):
    """metres off the smooth form, and the maps the painter reads. w: material weights (bark, root, bone, ember, hoof)"""
    a=(lic(p,pc.vol,52,3.1,.0065,13)-.5)/.105; a2=(noise(p,9,1.7,3)-.5)*3.2
    fur=ss(.02,.62,np.abs(a+a2*.35))                      # bark plates: long furrows along the grain
    a3=(lic(p,pc.vol,96,6.6,.0036,12)-.5)/.105; fur2=ss(.02,.45,np.abs(a3))
    fib=(lic(p,pc.vol,170,9.2,.0022,11)-.5)/.105          # fibres
    lump=noise(p,34,5.5,3)-.5
    crack=np.abs(noise(p,11,8.8,4)-.5); crack=(1-ss(.002,.011,crack))*ss(.50,.62,noise(p,6,3.9,2))          # hairline cracks in the bone
    pit=worley(p,95,2.2)[0]; pit=1-ss(.12,.42,pit)
    hb=.0078*(fur-1)+.0026*(fur2-1)*fur+.0011*fib+.004*lump; hr=.0014*fib+.0045*lump+.0026*(fur2-1)
    ho=-.0016*crack-.0009*pit*ss(.45,.6,noise(p,18,4.4,2))+.0030*lump+.0003*fib; hh=.0010*fib+.0012*lump; he=.003*lump
    h=w[:,0]*hb+w[:,1]*hr+w[:,2]*ho+w[:,3]*he+w[:,4]*hh
    return h,dict(fur=fur,fur2=fur2,fib=fib,lump=lump,crack=crack,pit=pit)
def wts(m): return m/(m.sum(1,keepdims=True)+1e-6)
def pieces(q=1.0):
    B,b=body(); 
    return [Piece('body',B,.0042*q,27500,0.),Piece('skull',skull(),.0026*q,6200),Piece('jaw',jaw(),.0026*q,2600),Piece('antlers',antlers()[0],.0034*q,12500),Piece('heart',heart(),.0024*q,2600),Piece('tail',tail(),.0034*q,2600)],b
def sculpt(pc):
    v,f=pc.f.mesh(pc.h,pc.floor); _,m=pc.f.pts(v,mat=True); h,_=height(pc,v,wts(m)); n=pc.f.grad(v); v2=v+n*h[:,None]
    if pc.floor is not None: v2[:,2]=np.maximum(v2[:,2],0)
    return v2.astype(F),f
