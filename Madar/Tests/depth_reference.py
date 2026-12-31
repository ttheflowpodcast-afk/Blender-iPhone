"""Development CPU reference for the pinned Depth Anything ML Program. No Apple runtime.
Runs only on the development host. Uses the published graph and weights, with FP32 accumulation.
"""
import argparse, collections, hashlib, zipfile, struct
from pathlib import Path
import numpy as np
from PIL import Image,ImageOps
import torch
import torch.nn.functional as F
try:
    from proto import Model_pb2
except ImportError:
    from coremltools.proto import Model_pb2

def shape(kind):
    return tuple(d.constant.size for d in kind.tensorType.dimensions)

def const(v, weights):
    dims = shape(v.type)
    if v.HasField('blobFileValue'):
        magic,dtype,size,offset=struct.unpack_from('<IIQQ',weights,v.blobFileValue.offset)
        assert magic==0xdeadbeef and dtype==1 and size==2*np.prod(dims)
        raw=weights[offset:offset+size]
    else:
        t=v.immediateValue.tensor
        key=t.WhichOneof('value')
        if key!='bytes':
            data=list(getattr(t,key).values)
            return data if dims else data[0]
        raw=t.bytes.values
    return torch.from_numpy(np.frombuffer(raw,'<f2').astype('f')).reshape(dims)

def execute(kind, x=None, **p):
    if kind=='cast': return x.float()
    if kind=='sub': return x-p['y']
    if kind=='mul': return x*p['y']
    if kind=='add': return x+p['y']
    if kind=='real_div': return x/p['y']
    if kind=='reduce_max': return x.max()
    if kind=='reshape': return x.reshape(p['shape'])
    if kind=='transpose': return x.permute(p['perm'])
    if kind=='squeeze': return x.squeeze(tuple(p['axes']))
    if kind=='expand_dims':
        for i in p['axes']: x=x.unsqueeze(i)
        return x
    if kind=='slice_by_index':
        return x[tuple(slice(b,None if mask else e) for b,e,mask in
                       zip(p['begin'],p['end'],p['end_mask']))]
    if kind=='concat':
        assert not p['interleave']
        return torch.cat(p['values'],p['axis'])
    if kind=='relu': return x.relu()
    if kind=='gelu':
        assert p['mode'] in ('EXACT','TANH_APPROXIMATION')
        return F.gelu(x,approximate='none' if p['mode']=='EXACT' else 'tanh')
    if kind=='einsum': return torch.einsum(p['equation'],*p['values'])
    if kind=='softmax': return x.softmax(p['axis'])
    if kind=='layer_norm':
        axes=tuple(p['axes'])
        mean=x.mean(axes,keepdim=True)
        norm=(x-mean)/torch.sqrt(x.var(axes,unbiased=False,keepdim=True)+p['epsilon'])
        dims=[1]*x.ndim
        for axis in axes: dims[axis]=x.shape[axis]
        return norm*p['gamma'].reshape(dims)+p['beta'].reshape(dims)
    if kind in ('conv','conv_transpose'):
        a,b,c,d=p['pad']
        assert a==b and c==d and p['pad_type'] in ('valid','custom')
        op=F.conv2d if kind=='conv' else F.conv_transpose2d
        return op(x,p['weight'],p.get('bias'),stride=p['strides'],padding=(a,c),
                  groups=p['groups'],dilation=p['dilations'])
    if kind=='upsample_bilinear':
        return F.interpolate(x,scale_factor=(p['scale_factor_height'],p['scale_factor_width']),
                             mode='bilinear',align_corners=p['align_corners'])
    raise ValueError(kind)

@torch.inference_mode()
def run(archive, photo, dest):
    torch.set_num_threads(3)
    assert hashlib.sha256(archive.read_bytes()).hexdigest()=='8e875979ec82fa46f292468a7567a520b2aa07c41008c32141f3396da05a4067'
    with zipfile.ZipFile(archive) as z:
        base='DepthAnythingV2SmallF16.mlpackage/Data/com.apple.CoreML/'
        model=Model_pb2.Model.FromString(z.read(base+'model.mlmodel'))
        weights=z.read(base+'weights/weight.bin')
    f=model.mlProgram.functions['main']
    ops=f.block_specializations[f.opset].operations
    refs=collections.Counter(arg.name for op in ops for binding in op.inputs.values() for arg in binding.arguments)
    rgb=ImageOps.exif_transpose(Image.open(photo)).convert('RGB')
    im=ImageOps.pad(rgb,(518,392),color=(0,0,0))
    env={'image':torch.from_numpy(np.array(im)).permute(2,0,1)[None].float()}
    for op in ops:
        if op.type=='const':
            result=const(op.attributes['val'],weights)
        else:
            kwargs={}
            for k,b in op.inputs.items():
                args=[env[a.name] for a in b.arguments]
                kwargs[k]=args if k=='values' else args[0]
                for a in b.arguments:
                    refs[a.name]-=1
                    if not refs[a.name]: del env[a.name]
            result=execute(op.type,**kwargs)
            assert tuple(result.shape)==shape(op.outputs[0].type),(op.type,result.shape,shape(op.outputs[0].type))
        env[op.outputs[0].name]=result
    depth=env['depth'].squeeze().numpy()
    assert depth.shape==(392,518) and np.isfinite(depth).all() and np.ptp(depth)>0.01
    scale=min(518/rgb.width,392/rgb.height)
    w,h=round(rgb.width*scale),round(rgb.height*scale)
    x,y=(518-w)//2,(392-h)//2
    values=depth[y:y+h,x:x+w]
    Image.fromarray((values.clip(0,1)*65535).round().astype('uint16')).save(dest)
    print('DEPTH_MIL_CPU_PASS',len(ops),depth.shape, (w,h),float(values.min()),float(values.max()),float(values.mean()))

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    for name in ('archive','photo','dest'): parser.add_argument(name,type=Path)
    args=parser.parse_args()
    run(args.archive,args.photo,args.dest)
