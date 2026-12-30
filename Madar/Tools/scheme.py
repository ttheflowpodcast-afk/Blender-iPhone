"""Name the product scheme and app target, keeping upstream binary paths intact."""
import sys, re
from pathlib import Path
import xml.etree.ElementTree as ET
project=Path(sys.argv[1])
folder=project/'xcshareddata/xcschemes'
src=folder/'blender.xcscheme'
tree=ET.parse(src)
ids=set()
for ref in tree.iter('BuildableReference'):
    if ref.get('BlueprintName')=='blender':
        ref.set('BlueprintName','Madar')
        ids.add(ref.get('BlueprintIdentifier'))
if len(ids)!=1:
    raise ValueError("App blueprint unavailable")
pbx=project/'project.pbxproj'
text=pbx.read_text()
target=re.escape(ids.pop())
pattern=r'(?ms)(^\s*'+target+r' (?:/\*.*?\*/ )?= \{\s*isa = PBXNativeTarget;(?:(?!^\s*\};).)*?\n\s*name = )"?blender"?;'
text,count=re.subn(pattern,r'\g<1>Madar;',text)
if count!=1:
    raise ValueError("App target name not unique")
if '--ui' in sys.argv:
    from copy import deepcopy
    test=ET.parse(folder/'MadarUITests.xcscheme')
    ref=deepcopy(next(r for r in test.iter('BuildableReference') if r.get('BlueprintName')=='MadarUITests'))
    ref.set('BuildableName','MadarUITests.xctest')
    build=tree.find('BuildAction/BuildActionEntries')
    entry=ET.SubElement(build,'BuildActionEntry',buildForTesting='YES',buildForRunning='NO',
                        buildForProfiling='NO',buildForArchiving='NO',buildForAnalyzing='NO')
    entry.append(ref)
    action=tree.find('TestAction')
    action.set('buildConfiguration','Release')
    action.set('shouldAutocreateTestPlan','NO')
    cases=action.find('Testables')
    if cases is None:
        cases=ET.SubElement(action,'Testables')
    ET.SubElement(cases,'TestableReference',skipped='NO',parallelizable='NO').append(deepcopy(ref))
pbx.write_text(text)
tree.write(folder/'Madar.xcscheme',encoding='UTF-8',xml_declaration=True)
src.unlink()
