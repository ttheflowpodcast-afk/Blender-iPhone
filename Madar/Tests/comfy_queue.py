"""Isolated test server only. Never send global interrupts. Reuse a small fixture."""
import httpx,uuid,time,json
from pathlib import Path
http=httpx.Client(base_url='http://127.0.0.1:18888',trust_env=False,timeout=20)
def job(name):
    return json.loads(Path('Madar/Workflows/'+name+'.api.json').read_text())
def submit(g):
    return http.post('/prompt',json=dict(prompt=g,client_id=uuid.uuid4().hex))
assert all(not rows for rows in http.get('/queue').json().values())
bad=job('pass')
bad['1']['class_type']='MADAR_UNKNOWN_NODE'
assert submit(bad).status_code==400
bad=job('text')
bad['4']['inputs']['ckpt_name']='MADAR_MISSING.safetensors'
assert submit(bad).status_code==400
bad=job('text')
bad['10']['inputs']['images']=['4',0]
assert submit(bad).status_code==400
print('MISSING_NODE_MODEL_WRONG_LINK_PASS',flush=True)
def tiny(seed):
    a=job('text')
    a['7']['inputs'].update(width=256,height=256)
    a['8']['inputs'].update(seed=seed,steps=4)
    return submit(a).raise_for_status().json()['prompt_id']
keep=tiny(31122026); drop=tiny(31122027)
assert keep!=drop
q=http.get('/queue').json()
assert any(row[1]==drop for row in q['queue_pending'])
http.post('/queue',json={'delete':[drop]}).raise_for_status()
for _ in range(300):
    row=http.get('/history/'+keep).json().get(keep)
    if row:break
    time.sleep(.5)
assert row['status']['completed'] and not http.get('/history/'+drop).json()
assert not any(row[1]==drop for rows in http.get('/queue').json().values() for row in rows)
print('TARGETED_QUEUED_DELETE_SECOND_JOB_UNAFFECTED_PASS')
