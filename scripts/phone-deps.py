"""Avoid building OpenUSD in jobs whose target and generated tools disable USD."""
from pathlib import Path
import sys

tree = Path(sys.argv[1]) / "build_files"
platform = (tree / "cmake/platform/platform_apple.cmake").read_text()
graph = tree / "build_environment/CMakeLists.txt"
text = graph.read_text()
line = "include(cmake/usd.cmake)\n"
if 'set(WITH_USD OFF CACHE BOOL' not in platform or text.count(line) != 1:
    raise SystemExit("Unexpected USD configuration in pinned Apple build")
graph.write_text(text.replace(line, "# WITH_USD is OFF for iOS and its generated tools.\n"))
print("iOS dependency graph excludes disabled OpenUSD")
