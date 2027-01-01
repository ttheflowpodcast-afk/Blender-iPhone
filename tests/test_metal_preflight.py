"""Exercise the Metal preflight control flow, not the actual Apple SDK."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class MetalPreflight(unittest.TestCase):
    def probe(self, scenario, should_pass, downloads, imports=0):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            mock = root / 'tools.sh'
            mock.write_text(r'''
sleep() { :; }
xcodebuild() {
    if [[ "$*" == "-downloadComponent metalToolchain" ]]; then
        echo download >> "$LOG"
        [[ "$SCENARIO" != denied ]] || return 1
        touch downloaded
    elif [[ "${1:-}" == -downloadComponent && "${2:-}" == metalToolchain && "${3:-}" == -exportPath ]]; then
        echo export >> "$LOG"
        [[ "$SCENARIO" != export_denied ]] || return 1
        echo dmg > "$4/metalToolchain.dmg"
    elif [[ "${1:-}" == -importComponent && "${2:-}" == metalToolchain ]]; then
        echo import >> "$LOG"
        [[ "$SCENARIO" != import_denied ]] || return 1
        test -s "$3" || return 2
        touch imported
    else
        return 2
    fi
}
xcrun() {
    if [[ "${1:-}" == --kill-cache ]]; then
        echo refresh >> "$LOG"
        touch refreshed
        return 0
    fi
    [[ "$#" -ge 3 && "$1" == --sdk ]] || return 2
    echo "$2 $3" >> "$LOG"
    case "$SCENARIO" in
        missing|denied) [[ -e downloaded && -e refreshed ]] || return 1 ;;
        delayed)
            [[ -e downloaded && -e refreshed ]] || return 1
            if [[ ! -e first_probe ]]; then touch first_probe; return 1; fi
            ;;
        import|import_denied|export_denied)
            [[ -e imported && -e refreshed ]] || return 1 ;;
    esac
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
            self.assertEqual(run.returncode == 0, should_pass, run.stdout + run.stderr)
            calls = log.read_text().splitlines()
            self.assertEqual(calls.count('download'), downloads)
            self.assertEqual(calls.count('import'), imports)
            self.assertEqual('Metal compilation and linking passed' in run.stdout, should_pass)
            if should_pass:
                self.assertEqual(calls[-4:], ['macosx metal', 'macosx metallib',
                                              'iphoneos metal', 'iphoneos metallib'])
            self.assertFalse(list(root.glob('studio-metal.*')))

    def test_already_installed(self):
        self.probe('installed', True, 0)

    def test_install_and_recheck(self):
        self.probe('missing', True, 1)

    def test_registration_delay(self):
        self.probe('delayed', True, 1)

    def test_export_and_import(self):
        self.probe('import', True, 1, 1)

    def test_refuse_failed_apple_download(self):
        self.probe('denied', False, 1)

    def test_refuse_failed_export_or_import(self):
        self.probe('export_denied', False, 1)
        self.probe('import_denied', False, 1, 1)

    def test_refuse_failed_or_empty_iphone_library(self):
        for case in ('broken', 'empty'):
            with self.subTest(case=case):
                self.probe(case, False, 1, 1)
