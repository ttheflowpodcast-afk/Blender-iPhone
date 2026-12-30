from pathlib import Path
from unittest.mock import patch
import sys,tempfile,unittest,zipfile,shutil
sys.path.insert(0,str(Path.cwd()/'Madar'))
from Engine import projects
from Tools.apple_platform import verify

class Storage(unittest.TestCase):
    def setUp(self):
        folder=tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.tmp=Path(folder.name)
        self.lib=self.tmp/'projects'
        self.zip=self.tmp/'input.zip'

    def test_wrong_platform(self):
        path=Path('build/madar-test/probe.o')
        self.assertEqual(verify(path,2),1)
        with self.assertRaises(ValueError):
            verify(path,7)

    def test_archive_failures(self):
        for names in [['../a.blend'],['a.blend','A.blend'],['a.blend','nested.zip'],
                      ['a.blend','lib.py'],['/abs/a.blend'],['bad.blend']]:
            with zipfile.ZipFile(self.zip,'w') as z:
                for n in names:z.writestr(n,b'BLENDER' if n!='bad.blend' else b'bad')
            with self.assertRaises(ValueError):
                projects.intake(self.zip,self.lib)
            self.assertFalse(list(self.lib.iterdir()))

    def test_cancel_and_pressure(self):
        source=Path('Madar/Resources/Kora.blend')
        with self.assertRaises(InterruptedError):
            projects.intake(source,self.lib,lambda:True)
        with patch.object(shutil,'disk_usage') as space:
            space.return_value.free=0
            with self.assertRaises(OSError):
                projects.intake(source,self.lib)
        self.assertFalse(list(self.lib.iterdir()))

    def test_ten_cycles(self):
        for _ in range(10):
            path,=projects.intake(Path('Madar/Resources/Kora.blend'),self.lib)
            self.assertTrue(path.exists())
            shutil.rmtree(path.parent)
        self.assertEqual(list(self.lib.iterdir()),[])

if __name__=='__main__':
    unittest.main()
