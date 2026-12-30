"""Bundle real, allowlisted Madar modules in Blender's built-in startup directory."""
from pathlib import Path
import sys

def files():
    for source in sorted(Path('Madar/Engine').glob('*.py')):
        data=source.read_bytes()
        if source.name=='runtime.py':
            assert data.count(b'import _phone_studio as bridge')==1
            data=data.replace(b'import _phone_studio as bridge',b'from . import exchange as bridge')
            marker=b'        with ctx.temp_override(window=window,area=area,region=region):'
            assert data.count(marker)==1
            data=data.replace(marker,b'        if not bridge.attach():\n            return .1\n'+marker)
        yield source.name,data
    yield 'exchange.py',Path('Madar/Kit/exchange.py').read_bytes()

if __name__=='__main__':
    output=Path(sys.argv[1])
    output.mkdir(parents=True,exist_ok=True)
    for name,data in files():
        (output/name).write_bytes(data)
