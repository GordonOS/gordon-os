"""VS Code Testing view adapter for the GordonOS test suite.

The Python extension discovers this file through `.vscode/settings.json`
(unittest discovery rooted at `tests`, pattern `test_*.py`). Every py65 script
becomes a test method in the Testing sidebar: the C tests are grouped under
`TestCPy65`, the remaining py65 tests under `TestPy65`, and the fast source,
documentation and host-tool gates under `TestSourceGates`. `TestBuild` builds
the kernel/tasks and the generated report, and `TestViceSmoke` runs the quick
VICE session when an emulator and display are available.

The same file works without VS Code:

    python -m unittest tests.test_project
    python -m unittest tests.test_project.TestSourceGates
    python -m unittest tests.test_project.TestCPy65.test_c_libmask
"""

import os
import pathlib
import shutil
import subprocess
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
PY65 = ROOT / "tests" / "py65"


def _python():
    for rel in (".venv/bin/python", ".venv/Scripts/python.exe"):
        p = ROOT / rel
        if p.is_file():
            return str(p)
    return sys.executable


def _powershell():
    return shutil.which("pwsh") or shutil.which("powershell") or "pwsh"


def _run(cmd, timeout=1800):
    try:
        return subprocess.run([str(c) for c in cmd], cwd=str(ROOT),
                              text=True, capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired as exc:
        raise AssertionError("timed out after %ss: %s" % (timeout, " ".join(map(str, cmd)))) from exc


def _run_ok(cmd, timeout=1800):
    r = _run(cmd, timeout=timeout)
    if r.returncode != 0:
        tail = "\n".join((r.stdout + "\n" + r.stderr).strip().splitlines()[-40:])
        raise AssertionError("%s failed (exit %d)\n%s"
                             % (" ".join(map(str, cmd)), r.returncode, tail))
    return r


_BUILT = False


def _ensure_build():
    """Build once per interpreter process if the kernel/tasks outputs are absent."""
    global _BUILT
    if _BUILT:
        return
    need = not (ROOT / "build" / "gordon-os.prg").is_file() \
        or not (ROOT / "tasks-out" / "build.stamp").is_file()
    if need:
        ps = _powershell()
        _run_ok([ps, "-NoProfile", "-File", str(ROOT / "tools" / "verify-map.ps1")])
        _run_ok([ps, "-NoProfile", "-File", str(ROOT / "tools" / "build-tasks.ps1")])
    _BUILT = True


_REPORT = False


def _ensure_report():
    _ensure_build()
    global _REPORT
    report = ROOT / "build" / "size-report.json"
    if _REPORT and report.is_file():
        return report
    _run_ok([_python(), str(ROOT / "tools" / "report-sizes.py"),
             "--json", str(report)])
    _REPORT = True
    return report


class TestBuild(unittest.TestCase):
    """Build the kernel, tasks and the size report; then run the fast local gates."""

    def test_build_and_gates(self):
        ps = _powershell()
        _run_ok([ps, "-NoProfile", "-File", str(ROOT / "tools" / "verify-map.ps1"),
                 "-Json", str(ROOT / "build" / "layout-facts.json")])
        _run_ok([ps, "-NoProfile", "-File", str(ROOT / "tools" / "build-tasks.ps1")])
        _run_ok([_python(), str(ROOT / "tools" / "report-sizes.py"),
                 "--kernel-json", str(ROOT / "build" / "layout-facts.json"),
                 "--json", str(ROOT / "build" / "size-report.json")])
        _run_ok([_python(), str(ROOT / "tools" / "check-budgets.py"),
                 "--report", str(ROOT / "build" / "size-report.json")])
        _run_ok([_python(), str(ROOT / "tools" / "gen-doc-facts.py"),
                 "-Check", "--report", str(ROOT / "build" / "size-report.json")])
        _run_ok([_python(), str(ROOT / "tools" / "check-layout-consistency.py"),
                 "--sym", str(ROOT / "build" / "main.sym")])


class TestSourceGates(unittest.TestCase):
    """Fast source-only, documentation and host-tool checks."""

    def test_gordon_facts_unit(self):
        _run_ok([_python(), str(ROOT / "tools" / "test_gordon_facts.py")])

    def test_host_fuzzing(self):
        _run_ok([_python(), str(ROOT / "tools" / "fuzz_host.py"), "--quick"])

    def test_layout_consistency(self):
        _run_ok([_python(), str(ROOT / "tools" / "check-layout-consistency.py")])

    def test_file_tree_current(self):
        _run_ok([_python(), str(ROOT / "tools" / "gen-file-tree.py"), "-Check"])

    def test_document_links(self):
        _run_ok([_python(), str(ROOT / "tools" / "check-links.py")])

    def test_version_string(self):
        _run_ok([_python(), str(ROOT / "tools" / "check-version.py")])

    def test_ascii_only_code(self):
        _run_ok([_python(), str(ROOT / "tools" / "check-ascii.py")])

    def test_smoke_golden_figures(self):
        # The REU images are untracked build outputs: build a scratch image
        # (never overwrite a working reu/REU.bin that may hold session files)
        # and check the goldens against it.
        _ensure_build()
        img = ROOT / "temp" / "REU-test.bin"
        _run_ok([_powershell(), "-NoProfile", "-File",
                 str(ROOT / "tools" / "build-reu.ps1"),
                 "-Out", "temp/REU-test.bin",
                 "-C64UOut", "temp/REU-test-c64u.bin"])
        _run_ok([_python(), str(ROOT / "tools" / "check-smoke-golden.py"),
                 "--image", str(img)])

    def test_smoke_quick_selfcheck(self):
        _run_ok([_python(), str(ROOT / "tests" / "vice" / "smoke-quick.py"),
                 "--selfcheck"])

    def test_gen_clib_current(self):
        _run_ok([_python(), str(ROOT / "tools" / "gen-clib.py"), "-Check"])

    def test_lib_declares(self):
        _run_ok([_python(), str(ROOT / "tools" / "check-lib-declares.py")])

    def test_lib_ids(self):
        _run_ok([_powershell(), "-NoProfile", "-File",
                 str(ROOT / "tools" / "check-lib-ids.ps1")])

    def test_header_offsets(self):
        _run_ok([_powershell(), "-NoProfile", "-File",
                 str(ROOT / "tools" / "check-header-offsets.ps1")])

    def test_jumptable_docs(self):
        _run_ok([_powershell(), "-NoProfile", "-File",
                 str(ROOT / "tools" / "verify-jumptable-docs.ps1")])

    def test_inventory_docs(self):
        _run_ok([_powershell(), "-NoProfile", "-File",
                 str(ROOT / "tools" / "verify-inventory-docs.ps1")])

    def test_call_inventory_current(self):
        _run_ok([_powershell(), "-NoProfile", "-File",
                 str(ROOT / "tools" / "gen-call-inventory.ps1"), "-Check"])

    def test_task_headers(self):
        _ensure_build()
        _run_ok([_python(), str(ROOT / "tools" / "check-task-headers.py"),
                 "--quiet"])

    def test_budget_ratchet(self):
        report = _ensure_report()
        _run_ok([_python(), str(ROOT / "tools" / "check-budgets.py"),
                 "--report", str(report)])

    def test_generated_doc_facts(self):
        report = _ensure_report()
        _run_ok([_python(), str(ROOT / "tools" / "gen-doc-facts.py"),
                 "-Check", "--report", str(report)])


def _py65_runner(script):
    def test(self):
        if script.name == "diff_relocated.py":
            self.skipTest("needs --base pointing at an earlier build")
        _ensure_build()
        r = _run([_python(), str(script), str(ROOT)], timeout=1800)
        if r.returncode != 0:
            tail = "\n".join((r.stdout + "\n" + r.stderr).strip().splitlines()[-50:])
            self.fail("%s failed (exit %d)\n%s" % (script.name, r.returncode, tail))
    test.__name__ = "test_" + script.stem
    return test


def _py65_class(name, scripts, doc):
    attrs = {"__doc__": doc}
    for script in scripts:
        attrs["test_" + script.stem] = _py65_runner(script)
    return type(name, (unittest.TestCase,), attrs)


_PY65_FILES = sorted(PY65.glob("*.py"))
TestCPy65 = _py65_class(
    "TestCPy65",
    [p for p in _PY65_FILES if p.name.startswith("c_")],
    "C task and library tests (tests/py65/c_*.py) against the built tree.")
TestPy65 = _py65_class(
    "TestPy65",
    [p for p in _PY65_FILES if not p.name.startswith("c_")],
    "Kernel, loader, library, Prolog and fault-injection tests (tests/py65/*.py).")


class TestViceSmoke(unittest.TestCase):
    """Optional VICE smoke session in the Testing view."""

    @unittest.skipUnless(shutil.which("x64sc"), "VICE x64sc is not on PATH")
    def test_vice_quick_smoke(self):
        if (os.name != "nt" and not os.environ.get("DISPLAY")
                and not shutil.which("xvfb-run")):
            self.skipTest("no DISPLAY or xvfb-run for VICE")
        _ensure_build()
        ps = _powershell()
        image = ROOT / "temp" / "vscode-REU.bin"
        _run_ok([ps, "-NoProfile", "-File", str(ROOT / "tools" / "build-reu.ps1"),
                 "-Out", str(image), "-C64UOut", str(ROOT / "temp" / "vscode-REU-c64u.bin")])
        cmd = [_python(), str(ROOT / "tests" / "vice" / "smoke-quick.py"),
               "--image", str(image)]
        if os.name != "nt" and not os.environ.get("DISPLAY") and shutil.which("xvfb-run"):
            cmd = ["xvfb-run", "-a"] + cmd
        _run_ok(cmd, timeout=300)


if __name__ == "__main__":
    unittest.main()
