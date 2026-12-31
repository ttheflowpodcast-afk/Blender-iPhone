"""Re-audit published Apple assets. Run in a developer environment with coremltools.
No weights, user inputs or credentials are copied to the checkout.
"""
import argparse, hashlib, json, os, stat, struct, tempfile, urllib.request, zipfile
from pathlib import Path, PurePosixPath
try:
    from proto import Model_pb2
except ImportError:
    from coremltools.proto import Model_pb2
from google.protobuf.json_format import MessageToDict

BASE='https://ml-assets.apple.com/coreml/models/Image/'
ENTRIES=[
 ('depth','DepthEstimation/DepthAnything/DepthAnythingV2SmallF16.mlpackage.zip',
  'Apache-2.0','https://huggingface.co/apple/coreml-depth-anything-v2-small',
  '8e875979ec82fa46f292468a7567a520b2aa07c41008c32141f3396da05a4067',518,392,'depth'),
 ('tags','ImageClassification/FastViT/FastViTT8F16.mlpackage.zip',
  'Apple ML-FastViT','https://github.com/apple/ml-fastvit/blob/8af5928238cab99c45f64fc3e4e7b1516b8224ba/LICENSE',
  '156df7e15dd384af30727f1eee4982602924b7e8ae37a65cefa1cfb325261508',256,256,'classLabel'),
 ('search','ImageClassification/FastViT/FastViTT8F16Headless.mlpackage.zip',
  'Apple ML-FastViT','https://github.com/apple/ml-fastvit/blob/8af5928238cab99c45f64fc3e4e7b1516b8224ba/LICENSE',
  'cd669710c737dab9749a7eecdd0567abd0fef5f4f37f3dccd30c718b5bc0bb87',256,256,'imageFeatures'),
 ('mask','ImageSegmentation/DeepLabV3/DeepLabV3FP16.mlmodel',
  'TensorFlow · Apache-2.0','https://github.com/tensorflow/tensorflow/blob/master/LICENSE',
  '6c2c8cbe1c2d765f231408458b8c273976039ae04a05b112d748fc21cb3bfe95',513,513,'semanticPredictions')]
OUTPUT=Path('Madar/Resources/Models.json')
def sha(data):
    return hashlib.sha256(data).hexdigest()

def inspect(cache,entry):
    task,path,license,terms,digest,w,h,out=entry
    source=BASE+path
    file=cache/Path(path).name
    if not file.exists():
        class Direct(urllib.request.HTTPRedirectHandler):
            def redirect_request(self,*args): raise ValueError('redirect')
        with urllib.request.build_opener(Direct).open(source,timeout=90) as r:
            assert r.status==200 and r.url==source
            data=r.read(64<<20)
            assert sha(data)==digest
            file.write_bytes(data)
    raw=file.read_bytes()
    if sha(raw)!=digest: raise ValueError('Asset changed, review manually')
    parts=[]
    if file.suffix=='.zip':
        prefix=file.stem+'/'
        with zipfile.ZipFile(file) as z:
            assert len(z.filelist)<32
            expected={'Manifest.json','Data/com.apple.CoreML/model.mlmodel','Data/com.apple.CoreML/weights/weight.bin'}
            for item in z.infolist():
                n=item.orig_filename
                assert not stat.S_ISLNK(item.external_attr>>16) and not n.startswith('/') and '..' not in PurePosixPath(n).parts
                if n.startswith('__MACOSX/') or item.is_dir(): continue
                assert n.startswith(prefix) and item.compress_type in (0,8) and item.file_size<=64<<20
                rel=n[len(prefix):]
                expected.remove(rel)
                a,b=struct.unpack_from('<HH',raw,item.header_offset+26)
                start=item.header_offset+30+a+b
                blob=z.read(item)
                parts.append(dict(name=rel,offset=start,length=item.compress_size,expanded=len(blob),
                                  method=item.compress_type,sha256=sha(blob)))
                if rel.endswith('mlmodel'): spec=blob
                if rel=='Manifest.json':
                    manifest=json.loads(blob)
                    assert manifest['itemInfoEntries'][manifest['rootModelIdentifier']]['path']=='com.apple.CoreML/model.mlmodel'
            assert not expected
    else:
        spec=raw
    m=Model_pb2.Model.FromString(spec)
    d=m.description
    assert len(d.input)==1 and d.input[0].name=='image'
    image=d.input[0].type.imageType
    assert (image.width,image.height,image.colorSpace)==(w,h,20)
    results={v.name:v.type for v in d.output}
    typ=results[out]
    labels=[]
    if task=='depth':
        assert typ.imageType.colorSpace==40 and (typ.imageType.width,typ.imageType.height)==(w,h)
    if task=='tags':
        assert d.predictedFeatureName==out and d.predictedProbabilitiesName=='classLabel_probs'
    if task=='search':
        assert list(typ.multiArrayType.shape)==[768] and typ.multiArrayType.dataType==65568
    if task=='mask':
        assert list(typ.multiArrayType.shape)==[513,513] and typ.multiArrayType.dataType==131104
        labels=json.loads(d.metadata.userDefined['com.apple.coreml.model.preview.params'])['labels']
        assert len(labels)==21
    return dict(id=Path(file.stem).stem,version=d.metadata.userDefined['com.apple.developer.machine-learning.models.version'],
        task=task,sourceURL=source,license=license,licenseURL=terms,notice=d.metadata.license,byteCount=len(raw),
        sha256=digest,format='mlpackage.zip' if parts else 'mlmodel',minOS=17 if parts else 12,
        adapterVersion=1,inputSpec=MessageToDict(d.input[0]),outputSpec=[MessageToDict(v) for v in d.output],
        width=w,height=h,output=out,parts=parts,labels=labels)

if __name__=='__main__':
    if not __debug__: raise SystemExit('enable validation')
    p=argparse.ArgumentParser()
    p.add_argument('--cache',type=Path,required=True)
    p.add_argument('--check',action='store_true')
    opts=p.parse_args()
    opts.cache.mkdir(exist_ok=True,parents=True)
    data=[inspect(opts.cache,e) for e in ENTRIES]
    text=json.dumps(data,indent=2,sort_keys=True,ensure_ascii=False)+'\n'
    if opts.check: assert OUTPUT.read_text()==text
    else: OUTPUT.write_text(text)
    for row in data: print('PIN_PASS',row['id'],row['version'],row['byteCount'],row['sha256'])
