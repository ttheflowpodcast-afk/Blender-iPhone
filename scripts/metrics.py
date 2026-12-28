"""Compare display-referred 8-bit PNG RGB with 8x8 non-overlapping block SSIM."""
import sys,json,time
from pathlib import Path
from PIL import Image
import numpy as np
root=Path(sys.argv[1])
reference=np.array(Image.open(root/'reference.png').convert('RGB'),dtype=np.float64)
def blocks(x):
    h,w,_=x.shape
    return x.reshape(h//8,8,w//8,8,3).transpose(0,2,4,1,3).reshape(-1,64)

def scores(estimate):
    mse=((reference-estimate)**2).mean()
    a,b=blocks(reference),blocks(estimate)
    x,y=a.mean(1),b.mean(1)
    cov=((a-x[:,None])*(b-y[:,None])).mean(1)
    c,d=(.01*255)**2,(.03*255)**2
    ssim=((2*x*y+c)*(2*cov+d))/((x*x+y*y+c)*(a.var(1)+b.var(1)+d))
    return {'psnr_dB':float(10*np.log10(255**2/mse)),'ssim':float(ssim.mean())}
result={}
for name in ('low','clean','half'):
    image=Image.open(root/(name+'.png')).convert('RGB')
    start=time.monotonic()
    if name=='half':
        image=image.resize((reference.shape[1],reference.shape[0]),Image.Resampling.BICUBIC)
    elapsed=time.monotonic()-start
    result[name]=scores(np.array(image,dtype=np.float64))
    if name=='half': result[name]['resize_seconds']=elapsed
print(json.dumps(result,indent=2))
