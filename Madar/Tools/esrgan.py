"""Pinned RealESRGAN x2plus conversion and tile parity. No runtime Python model loading."""
import argparse,hashlib,json,math,sys,os
from pathlib import Path
import numpy as np
from PIL import Image,ImageOps
import torch
from torch import nn
from torch.nn import functional as F
URL='https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.1/RealESRGAN_x2plus.pth'
SHA='49fafd45f8fd7aa8d31ab2a22d14d91b536c34494a5cfe31eb5d89c2fa266abb'
# RRDBNet shape follows BasicSR, 23 residual-in-residual dense blocks at half resolution.
def conv(i,o):return nn.Conv2d(i,o,3,1,1)
def activate(x):return F.leaky_relu(x,.2)
class Dense(nn.Module):
    def __init__(self):
        super().__init__()
        for i in range(5):setattr(self,'conv'+str(i+1),conv(64+32*i,32 if i<4 else 64))
    def forward(self,x):
        parts=[x]
        for layer in (self.conv1,self.conv2,self.conv3,self.conv4):
            parts.append(activate(layer(torch.cat(parts,dim=1))))
        return x+.2*self.conv5(torch.cat(parts,dim=1))
class Block(nn.Module):
    def __init__(self):
        super().__init__()
        self.rdb1,self.rdb2,self.rdb3=Dense(),Dense(),Dense()
    def forward(self,x):return x+.2*self.rdb3(self.rdb2(self.rdb1(x)))
class Model(nn.Module):
    def __init__(self):
        super().__init__()
        self.conv_first=conv(12,64)
        self.body=nn.Sequential(*(Block() for _ in range(23)))
        self.conv_body,self.conv_up1,self.conv_up2,self.conv_hr,self.conv_last=conv(64,64),conv(64,64),conv(64,64),conv(64,64),conv(64,3)
    def forward(self,x):
        x=self.conv_first(F.pixel_unshuffle(x,2))
        x=x+self.conv_body(self.body(x))
        for up in (self.conv_up1,self.conv_up2):
            x=activate(up(F.interpolate(x,scale_factor=2.,mode='nearest')))
        return self.conv_last(activate(self.conv_hr(x)))
def tensor(im):return torch.from_numpy(np.array(im.convert('RGB'),dtype=np.float32)/255).permute(2,0,1)[None]
def blend(model,img):
    # 128 px tiles, 16 px context, 16 px cross-fade. Alpha never enters the network.
    w,h=img.size
    source=F.pad(tensor(img),(16,128,16,128),mode='replicate')
    result=torch.zeros((3,h*2,w*2)); mass=torch.zeros((h*2,w*2))
    axis=(torch.arange(192)+.5)/32
    weights=torch.minimum(axis,axis.flip(0)).clamp(max=1)
    mask=weights[:,None]*weights[None,:]
    for y in range(0,h,80):
        for x in range(0,w,80):
            tile=model(source[:,:,y:y+128,x:x+128].contiguous())[0,:,32:224,32:224]
            i,j=y*2,x*2
            a,b=min(192,h*2-i),min(192,w*2-j)
            result[:,i:i+a,j:j+b]+=mask[:a,:b]*tile[:,:a,:b]
            mass[i:i+a,j:j+b]+=mask[:a,:b]
    assert mass.min()>0
    rgb=result/mass
    assert torch.isfinite(rgb).all()
    out=Image.fromarray((rgb.clamp(0,1).permute(1,2,0).numpy()*255).round().astype('uint8'))
    if 'A' in img.getbands():out.putalpha(img.getchannel('A').resize(out.size,Image.Resampling.LANCZOS))
    return out
def stabilize_manifest(package):
    # coremltools generates fresh root and weights UUIDs. Replace only equivalent metadata.
    path=package/'Manifest.json'
    expected=Path(__file__).with_name('X2Manifest.json').read_bytes()
    def description(data):
        m=json.loads(data)
        entries=m['itemInfoEntries']
        if set(m)!={'fileFormatVersion','itemInfoEntries','rootModelIdentifier'} or len(entries)!=2:
            raise ValueError('Unknown package layout')
        return m['fileFormatVersion'],entries[m['rootModelIdentifier']],sorted(entries.values(),key=lambda i:i['path'])
    if description(path.read_bytes())!=description(expected):raise ValueError('New manifest requires review')
    path.write_bytes(expected)

def main():
    p=argparse.ArgumentParser()
    p.add_argument('weights',type=Path);p.add_argument('directory',type=Path)
    p.add_argument('--convert',action='store_true')
    p.add_argument('--test',type=Path)
    p.add_argument('--compare',action='store_true')
    a=p.parse_args()
    if hashlib.file_digest(a.weights.open('rb'),'sha256').hexdigest()!=SHA:raise ValueError('unverified weights')
    a.directory.mkdir(parents=True,exist_ok=True)
    model=Model().eval()
    model.load_state_dict(torch.load(a.weights,map_location='cpu',weights_only=True)['params_ema'],strict=True)
    torch.set_num_threads(2)
    tile=tensor(Image.open('Madar/Resources/Kora.png').resize((128,128)))
    package=a.directory/'MadarX2.mlpackage'
    if a.convert or a.compare:
        import coremltools as ct
        if a.convert:
            if package.exists():raise FileExistsError(package)
            script=torch.jit.trace(model,tile,check_trace=False)
            result=ct.convert(script,inputs=[ct.TensorType(name='rgb',shape=tile.shape,dtype=np.float16)],
                        outputs=[ct.TensorType(name='upscaled',dtype=np.float32)],convert_to='mlprogram',
                        minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT16)
            result.save(str(package))
            stabilize_manifest(package)
            print('CONVERSION_PASS',sum(f.stat().st_size for f in package.rglob('*') if f.is_file()))
        if a.compare:
            m=ct.models.MLModel(str(package),compute_units=ct.ComputeUnit.CPU_ONLY)
            actual=m.predict({'rgb':tile.numpy().astype(np.float16)})['upscaled']
            ref=model(tile).numpy()
            mae=float(np.abs(actual-ref).mean())
            assert actual.shape==ref.shape==(1,3,256,256) and mae<.015,mae
            for name,v in [('coreml',actual),('torch',ref)]:
                Image.fromarray((v[0].clip(0,1).transpose(1,2,0)*255).round().astype('uint8')).save(a.directory/(name+'.png'))
            print('MAC_CPU_PASS',mae)
    if a.test:
        img=ImageOps.fit(Image.open(a.test).convert('RGBA'),(960,540))
        img.putalpha(Image.linear_gradient('L').resize(img.size))
        target=blend(model,img)
        assert target.size==(1920,1080)
        assert target.getchannel('A').tobytes()==img.getchannel('A').resize(target.size,Image.Resampling.LANCZOS).tobytes()
        target.save(a.directory/'Enhanced.png')
        print('ESRGAN_TILES_ALPHA_PASS',target.size)
if __name__=='__main__':
    with torch.no_grad():main()
