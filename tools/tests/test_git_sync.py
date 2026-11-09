"""Exercise the real Git workflow with two clones and an isolated bare remote."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[2]
FILES = ['.gitattributes', 'tools/git-sync.sh', 'tools/git-setup.sh', '.githooks/post-commit', '.githooks/pre-push']


class GitSyncTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='apex-git-test-')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.remote = self.root / 'remote.git'
        self.a, self.b = self.root / 'Developer A', self.root / 'Developer B'
        self.run_git(self.root, 'init', '--bare', '--initial-branch=main', str(self.remote))
        self.run_git(self.root, '-c', 'core.autocrlf=false', 'clone', str(self.remote), str(self.a))
        self.identity(self.a)
        for name in FILES:
            target = self.a / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(SOURCE / name, target)
            target.chmod(0o755)
        for game, suffix in [('apex-grand-prix', 'mjs'), ('apex-motorsport-manager', 'js')]:
            target = self.a / 'games' / game / 'tests' / ('smoke.test.' + suffix)
            target.parent.mkdir(parents=True)
            target.write_text('console.log("fixture passes");\n', newline='\n')
        (self.a / 'shared.txt').write_text('base\n', newline='\n')
        self.run_git(self.a, 'add', '.')
        self.run_git(self.a, 'commit', '-m', 'Initial fixture')
        self.run_git(self.a, 'push', '-u', 'origin', 'main')
        self.run_git(self.root, '-c', 'core.autocrlf=false', 'clone', str(self.remote), str(self.b))
        self.identity(self.b)
        for path in [self.a, self.b]:
            setup = self.git_setup(path)
            self.assertEqual(setup.returncode, 0, setup.stdout + setup.stderr)
            self.assertEqual(self.run_git(path, 'status', '--porcelain').stdout.strip(), '')

    def run_git(self, cwd, *args, ok=True):
        result = subprocess.run(['git', *args], cwd=cwd, capture_output=True, text=True,
                                env={**os.environ, 'GIT_TERMINAL_PROMPT': '0', 'GCM_INTERACTIVE': 'never'})
        if ok:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def git_setup(self, cwd, ok=True):
        # Use Git's own POSIX-shell alias runner. This works with Git for Windows
        # and packaged Git distributions that do not expose sh.exe on PATH.
        return self.run_git(cwd, '-c', 'alias.apex-test-setup=!sh tools/git-setup.sh',
                            'apex-test-setup', ok=ok)

    def identity(self, path):
        self.run_git(path, 'config', 'user.name', 'APEX Test')
        self.run_git(path, 'config', 'user.email', 'test@example.invalid')
        self.run_git(path, 'config', 'core.autocrlf', 'false')

    def head(self, path):
        return self.run_git(path, 'rev-parse', 'HEAD').stdout.strip()

    def commit_file(self, path, name, value):
        (path / name).write_text(value, newline='\n')
        self.run_git(path, 'add', name)
        return self.run_git(path, 'commit', '-m', 'Change ' + name)

    def test_two_developers_receive_each_others_commits(self):
        commit = self.commit_file(self.a, 'alice.txt', 'A update\n')
        self.assertEqual(self.head(self.a), self.run_git(self.remote, 'rev-parse', 'main').stdout.strip(), commit.stderr)
        self.run_git(self.b / 'games', 'sync')
        self.assertEqual((self.b / 'alice.txt').read_text(), 'A update\n')
        self.commit_file(self.b, 'bob.txt', 'B update\n')
        self.run_git(self.a, 'sync', '--receive-only')
        self.assertEqual((self.a / 'bob.txt').read_text(), 'B update\n')
        self.assertEqual(self.head(self.a), self.head(self.b))

    def test_dirty_and_untracked_work_is_preserved(self):
        self.commit_file(self.b, 'shared.txt', 'remote change\n')
        old_head = self.head(self.a)
        (self.a / 'shared.txt').write_text('unfinished local work\n')
        (self.a / 'untracked.txt').write_text('keep this too\n')
        self.assertNotEqual(self.run_git(self.a, 'sync', ok=False).returncode, 0)
        self.assertEqual(self.head(self.a), old_head)
        self.assertEqual((self.a / 'shared.txt').read_text(), 'unfinished local work\n')
        self.assertEqual((self.a / 'untracked.txt').read_text(), 'keep this too\n')

    def test_independent_concurrent_changes_are_merged_and_shared(self):
        self.run_git(self.a, 'config', 'apex.autoPush', 'false')
        self.commit_file(self.a, 'alice.txt', 'A\n')
        self.commit_file(self.b, 'bob.txt', 'B\n')
        self.run_git(self.a, 'config', 'apex.autoPush', 'true')
        self.assertNotEqual(self.run_git(self.a, 'sync', '--receive-only', ok=False).returncode, 0)
        self.run_git(self.a, 'sync')
        self.run_git(self.b, 'sync')
        for path in [self.a, self.b]:
            self.assertEqual((path / 'alice.txt').read_text(), 'A\n')
            self.assertEqual((path / 'bob.txt').read_text(), 'B\n')
        self.assertEqual(self.head(self.a), self.head(self.b))

    def test_same_line_conflict_preserves_both_versions(self):
        self.run_git(self.a, 'config', 'apex.autoPush', 'false')
        self.commit_file(self.a, 'shared.txt', 'Alice version\n')
        alice = self.head(self.a)
        self.commit_file(self.b, 'shared.txt', 'Bob version\n')
        bob = self.head(self.b)
        self.assertNotEqual(self.run_git(self.a, 'sync', ok=False).returncode, 0)
        self.assertEqual(self.head(self.a), alice)
        self.assertEqual(self.run_git(self.remote, 'rev-parse', 'main').stdout.strip(), bob)
        conflict = (self.a / 'shared.txt').read_text()
        self.assertIn('Alice version', conflict)
        self.assertIn('Bob version', conflict)
        self.assertTrue(self.run_git(self.a, 'diff', '--name-only', '--diff-filter=U').stdout.strip())

    def test_failing_tests_keep_commit_local(self):
        original = self.head(self.a)
        result = self.commit_file(self.a, 'games/apex-grand-prix/tests/smoke.test.mjs', 'process.exit(1);\n')
        self.assertNotEqual(self.head(self.a), original)
        self.assertEqual(self.run_git(self.remote, 'rev-parse', 'main').stdout.strip(), original)
        self.assertIn('APEX', result.stderr)
        self.commit_file(self.a, 'games/apex-grand-prix/tests/smoke.test.mjs', 'console.log("fixed");\n')
        self.assertEqual(self.run_git(self.remote, 'rev-parse', 'main').stdout.strip(), self.head(self.a))

    def test_offline_remote_keeps_local_commit(self):
        self.run_git(self.a, 'remote', 'set-url', 'origin', str(self.root / 'unavailable.git'))
        original = self.head(self.a)
        result = self.commit_file(self.a, 'offline.txt', 'saved offline\n')
        self.assertNotEqual(self.head(self.a), original)
        self.assertIn('APEX', result.stderr)
        self.assertNotEqual(self.run_git(self.a, 'sync', ok=False).returncode, 0)
        self.assertEqual((self.a / 'offline.txt').read_text(), 'saved offline\n')

    def test_setup_preserves_existing_hooks(self):
        self.run_git(self.a, 'config', 'core.hooksPath', 'custom-hooks')
        result = self.git_setup(self.a, ok=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.run_git(self.a, 'config', 'core.hooksPath').stdout.strip(), 'custom-hooks')


if __name__ == '__main__':
    unittest.main(verbosity=2)
