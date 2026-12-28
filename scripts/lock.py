"""Create machine-readable inventory from the two audited checkouts."""
import json,re,subprocess,sys
from pathlib import Path
def inspect(folder):
    root=Path(folder)
    git=lambda *args:subprocess.check_output(['git','-C',folder,*args], text=True).strip()
    versions=(root/'build_files/build_environment/cmake/versions.cmake').read_text()
    libs={}
    for dep in ['OPENCOLORIO','OPENIMAGEIO','OPENEXR','TBB','OPENSUBDIV','OPENVDB','FFMPEG','PYTHON','NUMPY']:
        libs[dep]=dict(re.findall(r'(?m)^set\('+dep+r'_(VERSION|URI|HASH|HASH_TYPE|LICENSE) ([^\n)]*)\)',versions))
    return dict(sha=git('rev-parse','HEAD'),commit_date=git('show','-s','--format=%cI','HEAD'),dependencies=libs,
      submodules={p:v for v,p in re.findall(r'160000 commit (\w+)\t(.+)',git('ls-tree','-r','HEAD'))},
      editors=sorted(set(re.findall('source/blender/editors/(space_\\w+)/',git('ls-files')))))
data=dict(url='https://projects.blender.org/blender/blender.git',stable=inspect(sys.argv[1]),experimental=inspect(sys.argv[2]))
data['stable'].update(tag='v5.3.1',binary_date='2026-12-08',linux_x64_sha256='32949925325bb85ee4273ea4c05841aa7abad81c5549c1543409f6824bc182fe')
data['experimental'].update(branch='ios',version='5.1.2')
print(json.dumps(data,indent=2))
