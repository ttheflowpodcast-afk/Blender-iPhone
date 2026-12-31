"""CPU graph smoke tests for the pinned classifier and segmenter, independent of Apple runtime."""
from pathlib import Path
import argparse, json, hashlib, zipfile
from collections import Counter
import numpy as np
import torch
import torch.nn.functional as F
from PIL import Image, ImageOps
from depth_reference import execute,const,shape,Model_pb2

def batch(photo,size):
    source=ImageOps.exif_transpose(Image.open(photo)).convert('RGB')
    rgb=ImageOps.pad(source,(size,size),color=(0,0,0))
    return torch.from_numpy(np.array(rgb)).permute(2,0,1)[None].float()

def fastvit(archive,photo):
    with zipfile.ZipFile(archive) as z:
        prefix=archive.stem+'/Data/com.apple.CoreML/'
        m=Model_pb2.Model.FromString(z.read(prefix+'model.mlmodel'))
        weights=z.read(prefix+'weights/weight.bin')
    f=m.mlProgram.functions['main']
    env={'image':batch(photo,256)}
    for op in f.block_specializations[f.opset].operations:
        kind=op.type
        if kind=='classify':
            labels=[x.immediateValue.tensor.strings.values[0] for x in
                    op.inputs['classes'].arguments[0].value.immediateValue.list.values]
            probs=env[op.inputs['probabilities'].arguments[0].name].flatten()
            assert len(labels)==len(probs)==1000 and abs(float(probs.sum())-1)<1e-4
            print('FASTVIT_CPU_PASS',labels[int(probs.argmax())],float(probs.max()))
            return
        p={k:env[b.arguments[0].name] for k,b in op.inputs.items()}
        x=p.get('x')
        if kind=='const':result=const(op.attributes['val'],weights)
        elif kind=='linear':result=F.linear(x,p['weight'],p['bias'])
        elif kind=='sigmoid':result=x.sigmoid()
        elif kind=='reduce_mean':result=x.mean(tuple(p['axes']),keepdim=p['keep_dims'])
        elif kind=='avg_pool':
            a,b,c,d=p['pad']
            assert a==b and c==d
            result=F.avg_pool2d(x,p['kernel_sizes'],p['strides'],(a,c),p['ceil_mode'],not p['exclude_padding_from_average'])
        else:result=execute(kind,**p)
        if kind!='const':
            assert tuple(result.shape)==shape(op.outputs[0].type),(kind,result.shape)
        env[op.outputs[0].name]=result
    vector=env['imageFeatures'].flatten()
    assert len(vector)==768 and torch.isfinite(vector).all() and vector.norm()>0
    return F.normalize(vector,dim=0)

def coeff(weight):
    if weight.float16Value:
        return torch.from_numpy(np.frombuffer(weight.float16Value,'<f2').astype('f'))
    return torch.tensor(weight.floatValue)

def segment(source,photo):
    model=Model_pb2.Model.FromString(source.read_bytes())
    env={'image':batch(photo,513)}
    layers=model.neuralNetwork.layers
    remaining=Counter(name for layer in layers for name in layer.input)
    for layer in layers:
        kind=layer.WhichOneof('layer')
        args=[env[n] for n in layer.input]
        x=args[0] if args else None
        for n in layer.input:
            remaining[n]-=1
            if not remaining[n]: del env[n]
        p=getattr(layer,kind)
        if kind=='loadConstant':v=coeff(p.data).reshape(1,*p.shape)
        elif kind=='activation':
            v=x.relu() if p.HasField('ReLU') else x*p.linear.alpha+p.linear.beta
        elif kind=='add':v=sum(args) if len(args)>1 else x+p.alpha
        elif kind=='multiply':v=x*p.alpha
        elif kind=='unary':
            assert p.type==p.THRESHOLD
            v=x.clamp(min=p.alpha)
        elif kind=='padding':
            assert str(p).find('EdgeSize')==-1
            v=x
        elif kind=='convolution':
            weight=coeff(p.weights).reshape(p.outputChannels,p.kernelChannels,*p.kernelSize)
            pad=[(k-1)//2 for k in p.kernelSize] if p.HasField('same') else [
                a.startEdgeSize for a in p.valid.paddingAmounts.borderAmounts]
            v=F.conv2d(x,weight,coeff(p.bias) if p.hasBias else None,stride=tuple(p.stride),
                       padding=tuple(pad),dilation=tuple(p.dilationFactor),groups=p.nGroups)
        elif kind=='batchnorm':
            v=F.batch_norm(x,coeff(p.mean),coeff(p.variance),coeff(p.gamma),coeff(p.beta),eps=p.epsilon)
        elif kind=='pooling':v=F.avg_pool2d(x,tuple(p.kernelSize),tuple(p.stride))
        elif kind=='resizeBilinear':v=F.interpolate(x,tuple(p.targetSize),mode='bilinear',align_corners=True)
        elif kind=='concat':v=torch.cat(args,dim=1)
        elif kind=='reduce':
            assert x.shape==(1,21,513,513) and x.isfinite().all()
            v=x.argmax(dim=1)
        else:raise ValueError(kind)
        env[layer.output[0]]=v
    result=env['semanticPredictions'].squeeze()
    assert result.shape==(513,513)
    print('DEEPLAB_CPU_PASS',result.unique().tolist())

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('cache',type=Path)
    p.add_argument('photo',type=Path)
    p.add_argument('--other',type=Path)
    args=p.parse_args()
    torch.set_num_threads(3)
    for row in json.loads(Path('Madar/Resources/Models.json').read_text()):
        if row['task']=='depth':continue
        path=args.cache/Path(row['sourceURL']).name
        assert hashlib.sha256(path.read_bytes()).hexdigest()==row['sha256']
        with torch.inference_mode():
            if row['task']=='search' and args.other:
                import tempfile
                from PIL import ImageEnhance
                ref=fastvit(path,args.photo)
                second=fastvit(path,args.other)
                photo=Image.open(args.photo).convert('RGB')
                with tempfile.TemporaryDirectory() as root:
                    for variation in [ImageOps.crop(photo,30), ImageEnhance.Brightness(photo).enhance(1.2)]:
                        query=Path(root)/'query.png'
                        variation.save(query)
                        v=fastvit(path,query)
                        assert v@ref > v@second
                        print('SIMILARITY_PASS',float(v@ref),float(v@second))
            (segment if row['task']=='mask' else fastvit)(path,args.photo)
