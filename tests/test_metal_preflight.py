"""Test the GitHub probe's control flow without claiming native Metal coverage."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class MetalPreflight(unittest.TestCase):
    def probe(self, scenario, should_pass, downloads):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            mock = root / 'tools.sh'
            mock.write_text(r'''
xcodebuild() {
    [[ "$*" == "-downloadComponent metalToolchain" ]] || return 2
    echo download >> "$LOG"
    [[ "$SCENARIO" != denied ]] || return 1
    touch installed
}
xcrun() {
    echo "$2 $3" >> "$LOG"
    if [[ "$SCENARIO" == missing || "$SCENARIO" == denied ]]; then
        [[ -e installed ]] || return 1
    fi
    if [[ "$2 $3" == "iphoneos metallib" ]]; then
        [[ "$SCENARIO" != broken ]] || return 1
        if [[ "$SCENARIO" == empty ]]; then
            : > "${!#}"
            return 0
        fi
    fi
    echo result > "${!#}"
}
''')
            log = root / 'calls'
            env = dict(os.environ, TMPDIR=folder, BASH_ENV=str(mock),
                       SCENARIO=scenario, LOG=str(log))
            run = subprocess.run(['bash', 'scripts/metal-preflight.sh'], env=env,
                                 capture_output=True, text=True, timeout=10)
            self.assertEqual(run.returncode == 0, should_pass, run.stderr)
            calls = log.read_text().splitlines()
            self.assertEqual(calls.count('download'), downloads)
            if should_pass:
                self.assertEqual(calls[-4:], ['macosx metal', 'macosx metallib',
                                              'iphoneos metal', 'iphoneos metallib'])
            self.assertFalse(list(root.glob('studio-metal.*')))

    def test_already_installed(self):
        self.probe('installed', True, 0)

    def test_install_and_recheck(self):
        self.probe('missing', True, 1)

    def test_refuse_failed_apple_download(self):
        self.probe('denied', False, 1)

    def test_refuse_failed_or_empty_iphone_library(self):
        for case in ('broken', 'empty'):
            with self.subTest(case=case):
                self.probe(case, False, 1)
