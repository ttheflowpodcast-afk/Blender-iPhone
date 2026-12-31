"""Only operate a local, opt-in test ComfyUI. No cloud or project data."""
import json, sys, io, time, uuid, os
from pathlib import Path
import httpx
from PIL import Image,ImageChops
from websockets.sync.client import connect
out=Path(sys.argv[1])
out.mkdir(parents=True,exist_ok=True)
client=httpx.Client(base_url='http://127.0.0.1:18888',timeout=25,trust_env=False)
print('ComfyUI',client.get('/system_stats').json()['system'].get('comfyui_version'),flush=True)
info=client.get('/object_info').json()
def run(template,**fields):
    graph=json.load(open('Madar/Workflows/'+template+'.api.json'))
    for key,val in fields.items():
        i,k=key.split('.'); graph[i]['inputs'][k]=val
    for node in graph.values():
        assert node['class_type'] in info,node['class_type']
    session=uuid.uuid4().hex
    with connect('ws://127.0.0.1:18888/ws?clientId='+session,open_timeout=10) as ws:
        r=client.post('/prompt',json=dict(client_id=session,prompt=graph))
        if r.status_code!=200:raise ValueError(r.text[:500])
        pid=r.json()['prompt_id']
        if template=='sequence':ws.close() # drop socket intentionally, poll by id
        while template!='sequence':
            item=ws.recv(timeout=400)
            if isinstance(item,bytes):continue
            event=json.loads(item)
            if event['data'].get('prompt_id')!=pid:continue
            if event['type'] in ('execution_interrupted','execution_error'):
                raise RuntimeError(event['data'].get('exception_message','interrupted'))
            if event['type']=='execution_success':break
        for i in range(40):
            history=client.get('/history/'+pid).json().get(pid)
            if history:break
            time.sleep(.1)
        assert history['status']['completed']
        rec=history['outputs']['10']['images'][0]
        png=client.get('/view',params={k:rec[k] for k in ('filename','type','subfolder')})
        png.raise_for_status()
        im=Image.open(io.BytesIO(png.content)).convert('RGB')
        im.save(out/(template+'.png'))
        print('COMFY_PASS',template,im.size,flush=True)
        return im
im=Image.open('Madar/Resources/Kora.png').convert('RGB')
data=io.BytesIO()
im.save(data,format='PNG')
upload=client.post('/upload/image',files={'image':(uuid.uuid4().hex+'.png',data.getvalue(),'image/png')}).json()
result=run('pass',**{'1.image':upload['name']})
assert ImageChops.difference(im,result).getbbox() is None
if '--generate' in sys.argv:
    result=run('zellige',**{'7.width':384,'7.height':384,'8.steps':12})
    assert len(result.getcolors(1000000))>256
    # Tile a mirrored unit to test identical boundary pixels in both directions.
    from PIL import ImageOps
    flip=ImageOps.mirror(result)
    tile=Image.new('RGB',(768,768))
    for i,pic in enumerate((result,flip,ImageOps.flip(result),ImageOps.flip(flip))):
        tile.paste(pic,(384*(i%2),384*(i//2)))
    tile.save(out/'Tile.png')
    grid=Image.new('RGB',(2304,2304))
    for i in range(9):grid.paste(tile,(768*(i%3),768*(i//3)))
    grid.resize((900,900)).save(out/'Grid.png')

def send_image(image):
    data=io.BytesIO()
    image.save(data,format="PNG")
    upload=client.post('/upload/image',files={'image':(uuid.uuid4().hex+'.png',data.getvalue(),'image/png')})
    upload.raise_for_status()
    return upload.json()['name']
if '--sky' in sys.argv:
    # The top 32 pixels are sky above all roofs in this fixture. Red 255 means replace.
    original=Image.open(out/'shot-001.png').convert('RGB')
    assert original.size==(320,180)
    mask=Image.new("RGB",original.size)
    mask.paste((255,255,255),(0,0,320,32))
    mask.save(out/'sky-mask.png')
    result=run('inpaint',**{'1.image':send_image(original),'2.image':send_image(mask),
                           '5.text':'luminous peach sunset sky with wispy clouds, sunset sky only','8.steps':10})
    diff=ImageChops.difference(original,result)
    assert diff.getbbox() and not diff.crop((0,32,320,180)).getbbox(),diff.getbbox()
    assert diff.crop((0,0,320,32)).getbbox()
    print('SKY_OUTSIDE_MASK_EXACT_PASS',diff.getbbox(),flush=True)
if '--sequence' in sys.argv:
    import hashlib
    directory=out/'sequence'
    directory.mkdir(exist_ok=True)
    log=directory/'manifest.json'
    def batch():
        done=json.loads(log.read_text()) if log.exists() else {}
        count=0
        for frame in range(1,13):
            source=out/f'shot-{frame:03d}.png'
            target=directory/source.name
            digest=hashlib.sha256(source.read_bytes()).hexdigest()
            key=str(frame)
            if key in done and done[key]['input']==digest and target.exists() and hashlib.sha256(target.read_bytes()).hexdigest()==done[key]['output']:continue
            data=run('sequence',**{'1.image':send_image(Image.open(source).convert('RGB'))})
            assert data.size==(512,288)
            data.save(target)
            done[key]=dict(frame=frame,fps=24,shot='Coast',input=digest,output=hashlib.sha256(target.read_bytes()).hexdigest())
            part=log.with_suffix('.tmp')
            part.write_text(json.dumps(done,indent=2))
            part.replace(log)
            count+=1
        return count
    assert not log.exists(),'Use a fresh test folder'
    assert batch()==12
    (directory/'shot-006.png').unlink()
    assert batch()==1 and batch()==0
    print('SEQUENCE_12_RESUME_1_PASS')
