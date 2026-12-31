"""Compare the converted model's real tensor contract with the app, before repinning."""
from pathlib import Path
import sys
try:
    from proto import Model_pb2
except ImportError:
    from coremltools.proto import Model_pb2
model=Model_pb2.Model.FromString((Path(sys.argv[1])/'Data/com.apple.CoreML/model.mlmodel').read_bytes())
code=Path("Madar/App/RuntimeModels.swift").read_text()
for row,name,w,kind in [(model.description.input,'rgb',128,'FLOAT16'),(model.description.output,'upscaled',256,'FLOAT32')]:
    assert len(row)==1 and row[0].name==name
    arr=row[0].type.multiArrayType
    assert list(arr.shape)==[1,3,w,w] and arr.dataType==getattr(arr,kind)
    assert '"'+name+'"' in code
assert code.count('shape: [1, 3, 128, 128], dataType: .float16')==2
assert 'assumingMemoryBound(to: Float16.self)' in code and 'v.dataType == .float32' in code
print('X2_TENSOR_SIGNATURE_PASS RGB_FLOAT16_128 UPSCALED_FLOAT32_256')
