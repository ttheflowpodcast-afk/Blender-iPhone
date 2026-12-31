"""Loopback-only HTTP fault fixture. Real TLS tests are in Tests/MCP/client.py."""
import http.server,os,sys,tempfile,ssl,json,threading,subprocess
from pathlib import Path
class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def reply(self,value,code=200):
        data=json.dumps(value).encode() if not isinstance(value,bytes) else value
        self.send_response(code)
        self.send_header('Content-Type','application/json')
        self.send_header('Content-Length',str(len(data)))
        self.end_headers()
        self.wfile.write(data)
    def do_POST(self):
        assert self.headers.get('Authorization')=='Bearer fixture'
        if self.path=='/redirect':
            self.send_response(307)
            self.send_header('Location','/blocked')
            self.end_headers()
            return
        if self.path!='/mcp':
            self.server.unsafe=True
            return self.reply({},400)
        data=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        name=data['method']
        if name=='notifications/initialized':return self.reply(b'',202)
        if name=='initialize':r=dict(protocolVersion='2025-11-25',capabilities={'tools':{}})
        elif name=='tools/list':r=dict(tools=[dict(name='materials_list')])
        else:
            assert name=='tools/call' and data['params']=={'name':'materials_list','arguments':{}}
            r=dict(structuredContent={'materials':[
                dict(name='Blue',rgb=[0,.1,.8],roughness=.42),
                dict(name='Invalid',rgb=[2,0,0],roughness=.1),
                dict(name='Sand',rgb=[.9,.6,.3],roughness=.7)]})
        self.reply(dict(jsonrpc='2.0',id=data['id'],result=r))
    def do_GET(self):
        assert self.headers.get('Authorization')=='Bearer fixture'
        if self.path=='/system_stats':return self.reply({})
        if self.path=='/object_info':return self.reply(dict(LoadImage=dict(input=dict(required=dict(image=[])))))
        if self.path=='/queue':return self.reply(dict(queue_pending=[[2,'unrelated']]))
        if self.path.startswith('/history/'):
            self.server.poll+=1
            if self.server.poll==1:return self.reply({})
            item=dict(filename='out.png',subfolder='',type='output')
            return self.reply({self.path.split('/')[-1]:dict(status=dict(completed=True),outputs={'10':{'images':[item]}})})
        if self.path.startswith('/view?'):
            if self.server.poll==2:return self.reply({},410)
            return self.reply(b'asset')
        self.server.unsafe=True
        self.reply({},400)
with http.server.ThreadingHTTPServer(('127.0.0.1',0),Handler) as server:
    server.unsafe=False;server.poll=0
    threading.Thread(target=server.serve_forever,daemon=True).start()
    try:
        subprocess.run([sys.argv[1],f'https://127.0.0.1:{server.server_port}'],check=True,timeout=45,
           env=dict(os.environ,NO_PROXY='127.0.0.1'))
        assert not server.unsafe and server.poll==3
    finally:server.shutdown()
