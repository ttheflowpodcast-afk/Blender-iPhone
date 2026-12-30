import sys
from pathlib import Path
import tempfile
import subprocess
import unittest
import xml.etree.ElementTree as ET


class SchemeTests(unittest.TestCase):
    def test_target_and_ui_tests(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            folder=root/'xcshareddata/xcschemes'
            folder.mkdir(parents=True)
            pbx=root/'project.pbxproj'
            pbx.write_text('  ABC /* blender */ = {\n    isa = PBXNativeTarget;\n    name = blender;\n    productName = Blender;\n  };\n')
            for name,identifier in [('blender','ABC'),('MadarUITests','DEF')]:
                scheme=folder/(name+'.xcscheme')
                scheme.write_text(f'''<Scheme><BuildAction><BuildActionEntries><BuildActionEntry>
<BuildableReference BlueprintIdentifier="{identifier}" BlueprintName="{name}"/>
</BuildActionEntry></BuildActionEntries></BuildAction><TestAction/></Scheme>''')
            subprocess.run([sys.executable,'Madar/Tools/scheme.py',tmp,'--ui'],check=True)
            self.assertIn('name = Madar;',pbx.read_text())
            self.assertIn('productName = Blender;',pbx.read_text())
            scheme=ET.parse(folder/'Madar.xcscheme')
            ref=scheme.find('TestAction/Testables/TestableReference/BuildableReference')
            self.assertEqual(ref.get('BlueprintIdentifier'),'DEF')
            self.assertEqual(scheme.find('.//BuildableReference').get('BlueprintName'),'Madar')
