"""Sculpts the 3D body the Progress screen turns, from the outlines of the flat one (BodyMap.swift).

Each outline is blown up like a balloon, each muscle area is raised on it, and the result is cut into
triangles that know which muscle they belong to. Run after changing an outline:

    python3 Tools/luma_body/build.py      (needs numpy, scipy, opencv, scikit-image)
"""
import re,numpy as np,cv2,struct
from scipy import ndimage as ni
from scipy.sparse import lil_matrix,csr_matrix,coo_matrix
from scipy.sparse.linalg import spsolve
from skimage import measure
import os
ROOT=os.path.abspath(os.path.join(os.path.dirname(__file__),'..','..'))
src=open(ROOT+'/Packages/LumaCore/Sources/LumaCore/BodyMap.swift').read()
num=lambda s:[float(x) for x in re.findall(r'-?\d+\.?\d*',s)]
def pts(s): a=num(s); return np.array(a).reshape(-1,2)
mir=lambda p:np.c_[200-p[:,0],p[:,1]]
def data(n): return pts(re.search(r'let '+n+r': \[Double\] = \[(.*?)\]',src,re.S).group(1))
def whole(h): return np.vstack([h,mir(h[1:-1])[::-1]])
def regs(n):
    b=src[src.index('let '+n+': [BodyRegion]'):]; b=b[:b.index('\n    ]\n')]
    return [(m,pts(p)) for m,p in re.findall(r'region\(\.(\w+), \[(.*?)\]\)',b,re.S)]
MUS='chest shoulders biceps triceps forearms traps upperBack lats abs obliques lowerBack glutes quads hamstrings adductors calves'.split()
S=2 # samples a unit for masks
W,H,P=200,434,10
def smooth(p):
    # closed Catmull-Rom, as the figure draws it
    n=len(p);o=[]
    for i in range(n):
        a,b,c,d=p[i-1],p[i],p[(i+1)%n],p[(i+2)%n]
        for t in np.linspace(0,1,9)[:-1]: o.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3))
    return np.array(o)
def mask(p):
    m=np.zeros(((H+2*P)*S,(W+2*P)*S),np.uint8); cv2.fillPoly(m,[np.round((smooth(p)+P)*S*16).astype(np.int32)],1,shift=4); return m>0
def puff(m):
    idx=-np.ones(m.shape,int);ys,xs=np.where(m);idx[ys,xs]=np.arange(len(ys));n=len(ys)
    r=[np.arange(n)];c=[np.arange(n)];v=[np.full(n,4.)]
    for dy,dx in((1,0),(-1,0),(0,1),(0,-1)):
        j=idx[ys+dy,xs+dx];k=j>=0;r.append(np.where(k)[0]);c.append(j[k]);v.append(-np.ones(k.sum()))
    A=coo_matrix((np.concatenate(v),(np.concatenate(r),np.concatenate(c))),shape=(n,n)).tocsc()
    u=np.zeros(m.shape);u[ys,xs]=spsolve(A,np.full(n,2./S/S));return u
Y=np.arange((H+2*P)*S)[:,None]/S-P; X=np.arange((W+2*P)*S)[None]/S-P
def bell(a,b,w): return 1/(1+np.exp(-(Y-a)/w))/(1+np.exp((Y-b)/w))
arm,leg=data('armData'),data('legData')
parts=[('head',whole(data('headData')),1.12,1.22),('trunk',whole(data('trunkData')),.60,.60)]
for q in(arm,mir(arm)): parts.append(('arm',q,1.0,1.0))
for q in(leg,mir(leg)): parts.append(('leg',q,1.04,1.04))
bf=np.zeros_like(Y+X);bb=bf*0; lab={'f':bf.astype(int),'b':bf.astype(int)}
wt={'f':bf.copy(),'b':bf.copy()}
for side,n,B,h in(('f','front',bf,1),('b','back',bb,1)):
    for mname,p in regs(n):
        amp={'glutes':1.25,'chest':1.05,'quads':1.0,'calves':1.15,'abs':.75,'shoulders':1.0,'obliques':.55,'traps':.8,'forearms':.8,'lats':.8,'upperBack':.8,'lowerBack':.7}.get(mname,1)
        for q in(p,mir(p)) if True else ():
            m=mask(q); u=puff(m); t=np.sqrt(np.maximum(u,0)); 
            b=amp*3.0*np.tanh(t/4.5); B[:]=np.maximum(B,b)
            lab[side][m]=MUS.index(mname)+1
            wt[side]=np.maximum(wt[side],np.clip(t/1.6,0,1))
for s in 'fb':
    # carry each label a little past its edge so that a corner just outside still knows its muscle
    d,i=ni.distance_transform_edt(lab[s]==0,return_indices=True); l=lab[s][i[0],i[1]]; lab[s]=np.where(d<6,l,0)
bf=ni.gaussian_filter(bf,1.1);bb=ni.gaussian_filter(bb,1.1)
st=1.75; zs=np.arange(-46,46+st,st)
fields=[]
for name,q,kf,kb in parts:
    m=mask(q);u=puff(m);t=np.sqrt(np.maximum(u,0)); out=ni.distance_transform_edt(~m)/S
    f=np.zeros_like(t);b=np.zeros_like(t)
    if name=='trunk':
        f+=4.0*bell(70,122,7)+1.0*bell(180,225,10); b+=3.0*bell(66,125,10)+6.0*bell(192,236,8)
    if name=='leg':
        f+=1.5*bell(225,300,14)+9.0*bell(411,440,3.0); b+=4.0*bell(205,245,10)+2.5*bell(328,378,10)+1.0*bell(408,430,3)
    if name=='head': f+=1.5*bell(20,48,5)
    s=np.clip(t/6,0,1)
    tf=t*kf+(f+bf*(name!='head'))*s; tb=t*kb+(b+bb*(name!='head'))*s
    fields.append((np.where(m,tf**2,-out*5),np.where(m,tb**2,-out*5)))
gy=np.arange(-6,H+6,st);gx=np.arange(-2,W+2,st)
def samp(a): return ni.map_coordinates(ni.gaussian_filter(a,.8),[((gy+P)*S)[:,None]+0*gx,((gx+P)*S)[None]+0*gy[:,None]],order=1)
vol=None
for a,b in fields:
    a,b=samp(a),samp(b); v=np.where(zs[None,None]>=0,a[...,None],b[...,None])-zs**2
    k=14.
    vol=v if vol is None else np.logaddexp(vol/k,v/k)*k
vol=ni.gaussian_filter(vol,.7)
V,F,N,_=measure.marching_cubes(vol,0,spacing=(st,st,st))
V=V+np.array([gy[0],gx[0],zs[0]])
p=np.c_[V[:,1]-100,217-V[:,0],V[:,2]]  # x right, y up, z to the front
F=F.copy(); a,b,c=p[F[:,0]],p[F[:,1]],p[F[:,2]]; vol6=np.einsum('ij,ij->i',a,np.cross(b,c)).sum()
if vol6<0: F=F[:,::-1]
a,b,c=p[F[:,0]],p[F[:,1]],p[F[:,2]];fn=np.cross(b-a,c-a);vn=np.zeros_like(p)
for i in range(3): np.add.at(vn,F[:,i],fn)
vn/=np.linalg.norm(vn,axis=1,keepdims=True)+1e-9
iy=np.clip(((V[:,0]+P)*S).round().astype(int),0,Y.shape[0]-1);ix=np.clip(((V[:,1]+P)*S).round().astype(int),0,X.shape[1]-1)
front=V[:,2]>=0
L=np.where(front,lab['f'][iy,ix],lab['b'][iy,ix]); 
q=[(V[:,0]+P)*S,(V[:,1]+P)*S]
sm={k:ni.map_coordinates(ni.gaussian_filter(wt[k],1.3),q,order=1) for k in 'fb'}
Wt=np.where(front,sm['f'],sm['b'])
nz=np.abs(vn[:,2]); e=np.clip((nz-.10)/.26,0,1); Wt=np.clip((Wt-.15)/.7,0,1)*e*e*(3-2*e)
# round the side, where the flat outline sees nothing, the nearer edge's muscle fades out
print(len(p),len(F),np.bincount(L,minlength=17))
assert len(p)<65536
with open(ROOT+'/Packages/LumaUI/Sources/LumaUI/Solids/body.lmesh','wb') as o:
    o.write(b'LMB1'+struct.pack('<II',len(p),len(F)))
    o.write((p*64).round().astype('<i2').tobytes()); o.write((vn*127).round().astype('i1').tobytes())
    o.write(L.astype('u1').tobytes()); o.write((Wt*255).round().astype('u1').tobytes()); o.write(F.astype('<u2').tobytes())
