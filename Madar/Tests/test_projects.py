import tempfile,zipfile,unittest,stat
from pathlib import Path
from unittest.mock import patch
from Madar.Engine import projects

class ImportTests(unittest.TestCase):
    def setUp(self):
        files=tempfile.TemporaryDirectory()
        self.addCleanup(files.cleanup)
        self.root=Path(files.name)
        self.library=self.root/'data'
        self.archive=self.root/'import.zip'

    def write(self,*entries,compress=zipfile.ZIP_STORED):
        with zipfile.ZipFile(self.archive,'w',compression=compress) as z:
            for key,data in entries:
                z.writestr(key,data)

    def reject(self,**options):
        with self.assertRaises((ValueError,zipfile.BadZipFile,OSError)):
            projects.intake(self.archive,self.library,**options)
        self.assertFalse(list(self.library.iterdir()))

    def test_names(self):
        for path in ('../scene.blend','/scene.blend','x/../p','C:/test','a\\b','x//scene'):
            self.write((path,b'BLENDER'))
            self.reject()
        for n,m in [('A','a'),('é','e\u0301')]:
            self.write((n+'.blend',b'BLENDER'),(m+'.blend',b'BLENDER'))
            self.reject()

    def test_link_and_code(self):
        link=zipfile.ZipInfo('link.blend')
        link.external_attr=(stat.S_IFLNK|0o777)<<16
        for name,data in [(link,b'BLENDER'),('script.py',b'print(1)'),('second.bin',b'PK\x03\x04')]:
            self.write(('scene.blend',b'BLENDER'),(name,data))
            self.reject()

    def test_limits(self):
        self.write(('scene.blend',b'BLENDER'+bytes(200000)),compress=zipfile.ZIP_DEFLATED)
        self.reject()
        self.write(('scene.blend',b'BLENDER'))
        with patch.object(projects,'MAX_FILES',0):
            self.reject()
        with patch.object(projects.shutil,'disk_usage') as space:
            space.return_value.free=0
            self.reject()

    def test_interrupted(self):
        self.write(('scene.blend',b'BLENDER'+bytes(512000)))
        received=[]
        self.reject(cancel=lambda:len(received)>0,progress=lambda d,t:received.append(d))
        self.assertEqual(received,[projects.CHUNK])

    def test_corrupt(self):
        self.write(('scene.blend',b'BLENDER-content'))
        self.archive.write_bytes(self.archive.read_bytes().replace(b'BLENDER-content',b'BLENDER-INVALID'))
        self.reject()
        self.write(('scene.blend',b'FAIL'))
        self.reject()

    def test_export(self):
        self.write(('مشروع/لقطة.blend',b'BLENDER'),('أ/a.png',b'one'),('ب/a.png',b'two'))
        p=projects.intake(self.archive,self.library)[0]
        projects.export_tree(p.parents[1],self.root/'move.zip')
        q=projects.intake(self.root/'move.zip',self.library)[0]
        self.assertNotEqual(p,q)
        self.assertEqual((q.parents[1]/'أ/a.png').read_bytes(),b'one')
        self.assertEqual((q.parents[1]/'ب/a.png').read_bytes(),b'two')
