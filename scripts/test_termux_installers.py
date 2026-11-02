#!/usr/bin/env python3
"""Tests for the Termux-only installers in scripts/termux/.

Downloads are replaced by a fake `curl` that copies local fixture archives,
so the tests run offline on any Linux host.
"""

import hashlib
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tarfile
import tempfile
import unittest
import zipfile


REPO_ROOT = Path(__file__).resolve().parents[1]
TERMUX_DIR = REPO_ROOT / "scripts" / "termux"
SCRIPTS = ["lib.sh", "install-ghq.sh", "install-todo-sh.sh"]

FAKE_CURL = """#!/usr/bin/env bash
# Fake curl: copy fixtures/<basename of URL> to the -o destination.
out=""; url=""
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        --retry) shift 2 ;;
        -*) shift ;;
        *) url="$1"; shift ;;
    esac
done
echo "$url" >> "$FIXTURES/curl.log"
cp "$FIXTURES/$(basename "$url")" "$out"
"""


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class InstallerTestCase(unittest.TestCase):
    def setUp(self):
        self.temp_dir = tempfile.TemporaryDirectory()
        root = Path(self.temp_dir.name)
        self.home = root / "home"
        self.prefix = root / "prefix"
        self.fixtures = root / "fixtures"
        self.fakebin = root / "fakebin"
        for d in (self.home, self.prefix, self.fixtures, self.fakebin):
            d.mkdir()
        curl = self.fakebin / "curl"
        curl.write_text(FAKE_CURL, encoding="utf-8")
        curl.chmod(0o755)
        self.bin_dir = self.home / ".local" / "bin"

    def tearDown(self):
        self.temp_dir.cleanup()

    def env(self, termux=True, **extra):
        env = {
            "HOME": str(self.home),
            "PATH": f"{self.fakebin}:{os.environ['PATH']}",
            "FIXTURES": str(self.fixtures),
            "SHELL": "/bin/bash",
            "TMPDIR": self.temp_dir.name,
        }
        if termux:
            env["TERMUX_VERSION"] = "0.118.0"
            env["PREFIX"] = str(self.prefix)
        else:
            env["PREFIX"] = "/usr"
        env.update(extra)
        return env

    def run_script(self, name, env):
        return subprocess.run(
            ["bash", str(TERMUX_DIR / name)],
            env=env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
        )

    def curl_calls(self):
        log = self.fixtures / "curl.log"
        return log.read_text(encoding="utf-8").splitlines() if log.exists() else []


class SyntaxTests(unittest.TestCase):
    def test_bash_syntax(self):
        for name in SCRIPTS:
            with self.subTest(script=name):
                subprocess.run(["bash", "-n", str(TERMUX_DIR / name)], check=True)

    @unittest.skipUnless(shutil.which("shellcheck"), "shellcheck not installed")
    def test_shellcheck(self):
        subprocess.run(
            ["shellcheck", "-x", *[str(TERMUX_DIR / n) for n in SCRIPTS]],
            cwd=REPO_ROOT,
            check=True,
        )


class TermuxGuardTests(InstallerTestCase):
    def test_installers_refuse_outside_termux(self):
        for name in ("install-ghq.sh", "install-todo-sh.sh"):
            with self.subTest(script=name):
                result = self.run_script(name, self.env(termux=False))
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertIn("Termux only", result.stderr)
                self.assertEqual(self.curl_calls(), [])
                self.assertFalse(self.bin_dir.exists())


@unittest.skipUnless(platform.machine() in ("x86_64", "aarch64"), "unsupported test arch")
class GhqInstallTests(InstallerTestCase):
    def make_zip(self, version="1.11.2"):
        arch = "amd64" if platform.machine() == "x86_64" else "arm64"
        zip_path = self.fixtures / f"ghq_linux_{arch}.zip"
        with zipfile.ZipFile(zip_path, "w") as zf:
            info = zipfile.ZipInfo(f"ghq_linux_{arch}/ghq")
            info.external_attr = 0o755 << 16
            zf.writestr(info, f"#!/bin/sh\necho 'ghq version {version} (rev:test)'\n")
        return zip_path

    def test_installs_binary_and_sets_ghq_root(self):
        zip_path = self.make_zip()
        result = self.run_script("install-ghq.sh", self.env(GHQ_SHA256=sha256(zip_path)))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(os.access(self.bin_dir / "ghq", os.X_OK))
        root = subprocess.run(
            ["git", "config", "--global", "ghq.root"],
            env={"HOME": str(self.home)}, capture_output=True, text=True,
        ).stdout.strip()
        self.assertEqual(root, str(self.home / "ghq"))
        self.assertIn("is not on PATH", result.stdout)

        # Second run is a no-op: no new download.
        again = self.run_script("install-ghq.sh", self.env(GHQ_SHA256=sha256(zip_path)))
        self.assertEqual(again.returncode, 0, again.stderr)
        self.assertIn("already installed", again.stdout)
        self.assertEqual(len(self.curl_calls()), 1)

    def test_checksum_mismatch_aborts(self):
        self.make_zip()
        result = self.run_script("install-ghq.sh", self.env(GHQ_SHA256="0" * 64))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("checksum mismatch", result.stderr)
        self.assertFalse((self.bin_dir / "ghq").exists())


class TodoShInstallTests(InstallerTestCase):
    def make_tarball(self, version="2.14.0"):
        src = self.fixtures / f"todo.txt_cli-{version}"
        src.mkdir()
        (src / "todo.sh").write_text(
            f'#!/usr/bin/env bash\nVERSION="{version}"\necho todo\n', encoding="utf-8"
        )
        (src / "todo_completion").write_text("# completion\n", encoding="utf-8")
        tar_path = self.fixtures / f"todo.txt_cli-{version}.tar.gz"
        with tarfile.open(tar_path, "w:gz") as tf:
            tf.add(src, arcname=src.name)
        return tar_path

    def test_installs_script_and_completion_without_touching_todo_dir(self):
        tar_path = self.make_tarball()
        todo_dir = self.home / ".todo"
        todo_dir.mkdir()
        (todo_dir / "config").write_text("export TODO_DIR=x\n", encoding="utf-8")

        result = self.run_script("install-todo-sh.sh", self.env(TODO_TXT_SHA256=sha256(tar_path)))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(os.access(self.bin_dir / "todo.sh", os.X_OK))
        self.assertTrue(
            (self.prefix / "share/bash-completion/completions/todo.sh").exists()
        )
        self.assertEqual((todo_dir / "config").read_text(encoding="utf-8"), "export TODO_DIR=x\n")
        self.assertEqual(sorted(p.name for p in todo_dir.iterdir()), ["config"])
        self.assertNotIn("stow", result.stdout)

        again = self.run_script("install-todo-sh.sh", self.env(TODO_TXT_SHA256=sha256(tar_path)))
        self.assertIn("already installed", again.stdout)
        self.assertEqual(len(self.curl_calls()), 1)

    def test_reminds_to_stow_config(self):
        tar_path = self.make_tarball()
        result = self.run_script("install-todo-sh.sh", self.env(TODO_TXT_SHA256=sha256(tar_path)))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("stow -t ~ todo.txt-cli", result.stdout)
        self.assertFalse((self.home / ".todo").exists())


if __name__ == "__main__":
    unittest.main()
