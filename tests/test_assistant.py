from assistant.stdio import handle,propose,AR
import unittest
class Tools(unittest.TestCase):
    def test_read_only(self):
        for name in ('object.transform','render.preview','project.export','shell','python'):
            self.assertIn('error',handle(dict(id=1,method='tools/call',params={'name':name}),{}))
        self.assertIn('result',handle(dict(id=2,method='tools/call',params={'name':'object.list'}),{'objects':[]}))
    def test_proposal(self):
        self.assertEqual(propose(AR,['Cube'])[1],{'op':'camera','meters':2})
        with self.assertRaises(ValueError):
            propose(AR,[])
