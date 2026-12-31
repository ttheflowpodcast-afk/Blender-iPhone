#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "$TMPDIR/services.XXXXXXXX")
c++ -std=c++17 -c native/Queue.cc -o "$work/Queue.o"
swiftc -D MADAR_SERVICE_FIXTURE -D MADAR_LINUX_CHECK -import-objc-header Madar/Tests/ModelHost.h \
 Madar/App/{Scene,ModelFiles,RuntimeModels,Workflow,Protocol,Services}.swift Madar/Tests/ServicesTest.swift "$work/Queue.o" \
 -lstdc++ -lcrypto -lz -module-cache-path "$TMPDIR/madar-swift" -o "$work/test"
python3 Madar/Tests/service_fixture.py "$work/test"
