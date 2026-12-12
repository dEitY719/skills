#!/usr/bin/env python3
"""Exercise the actual decision executable with fake external skill actions."""
import copy
import json
from pathlib import Path
import subprocess
import unittest

PROGRAM = Path(__file__).resolve().parents[1] / 'skills/worktree-audit/lib/decide.py'


def baseline(**changes):
    state = dict(audit_only=False, local_ok=True, target_ok=True,
                 dependencies_ok=True, scope_ok=True, snapshot_current=True,
                 sensitive=False, uncertain=False, protected_branch=False,
                 switch_safe=True, unmerged_commits=False, needs_push=False,
                 remove_requested=False, linked_worktree=True,
                 merge_in_base=False, checkout_clean=True,
                 commit_paths=[], cleanup=[], pr_state='none')
    state.update(changes)
    return state


def decide(state):
    result = subprocess.run(['python3', str(PROGRAM)], input=json.dumps(state),
                            text=True, capture_output=True, check=False)
    action = json.loads(result.stdout)
    if (result.returncode == 0) != (action['action'] != 'stop'):
        raise AssertionError((result.returncode, action))
    return action


class FakeSkills:
    """Test double: record each dispatch and return observed external state."""
    def __init__(self, state):
        self.state = copy.deepcopy(state)
        self.calls = []
        self.fail = set()

    def step(self):
        action = decide(self.state)['action']
        if action in ('stop', 'report'):
            return action
        self.calls.append(action)
        if action in self.fail:
            return 'failed'
        if action == 'create_branch':
            self.state['protected_branch'] = False
        elif action == 'commit':
            self.state['commit_paths'] = []
            self.state['unmerged_commits'] = True
        elif action == 'create_pr':
            self.state['pr_state'] = 'open'
            self.state['needs_push'] = False
        elif action == 'push':
            self.state['needs_push'] = False
        elif action in ('discard', 'revert'):
            self.state['cleanup'].pop(0)
        return action


class DecisionTests(unittest.TestCase):
    def test_audit_only_never_dispatches(self):
        fake = FakeSkills(baseline(audit_only=True, commit_paths=['private'],
                                   cleanup=[{'path': 'cache'}]))
        self.assertEqual(fake.step(), 'report')
        self.assertEqual(fake.calls, [])

    def test_guard_failures_stop_before_writes(self):
        for field, value in [('local_ok', False), ('target_ok', False),
                             ('dependencies_ok', False), ('scope_ok', False),
                             ('snapshot_current', False), ('sensitive', True),
                             ('uncertain', True)]:
            with self.subTest(field=field):
                fake = FakeSkills(baseline(**{field: value}, commit_paths=['x']))
                self.assertEqual(fake.step(), 'stop')
                self.assertEqual(fake.calls, [])

    def test_missing_invalid_and_unsafe_evidence_fails_closed(self):
        for change in ({'target_ok': None}, {'scope_ok': 'true'},
                       {'commit_paths': ['../outside']}, {'commit_paths': [':(glob)*']}, {'commit_paths': ['--all']},
                       {'cleanup': [{'path': '/outside', 'kind': 'symlink',
                                     'verified': True, 'unchanged': True, 'target_exists': True}]}):
            self.assertEqual(decide(baseline(**change))['action'], 'stop')

    def test_protected_branch_commit_and_create_pr(self):
        fake = FakeSkills(baseline(protected_branch=True, commit_paths=['source.py']))
        self.assertEqual([fake.step() for _ in range(4)],
                         ['create_branch', 'commit', 'create_pr', 'report'])
        self.assertEqual(fake.calls, ['create_branch', 'commit', 'create_pr'])
        fake = FakeSkills(baseline(protected_branch=True, switch_safe=False,
                                   commit_paths=['source.py']))
        self.assertEqual(fake.step(), 'stop')

    def test_existing_pr_pushed_after_new_commit_and_reused(self):
        fake = FakeSkills(baseline(commit_paths=['file'], pr_state='open', needs_push=True, unmerged_commits=True))
        self.assertEqual([fake.step() for _ in range(3)], ['commit', 'push', 'report'])
        self.assertNotIn('create_pr', fake.calls)

    def test_create_failure_retry_no_duplicate_commit(self):
        fake = FakeSkills(baseline(commit_paths=['file']))
        self.assertEqual(fake.step(), 'commit')
        fake.fail.add('create_pr')
        self.assertEqual(fake.step(), 'failed')
        fake.fail.clear()
        self.assertEqual(fake.step(), 'create_pr')
        self.assertEqual(fake.step(), 'report')
        self.assertEqual(fake.calls.count('commit'), 1)

    def test_failed_external_actions_do_not_dispatch_next_action(self):
        for action, state in (
            ('create_branch', baseline(protected_branch=True, commit_paths=['file'])),
            ('commit', baseline(commit_paths=['file'])),
            ('push', baseline(pr_state='open', needs_push=True, unmerged_commits=True)),
            ('create_pr', baseline(unmerged_commits=True)),
        ):
            with self.subTest(action=action):
                fake = FakeSkills(state)
                fake.fail.add(action)
                self.assertEqual(fake.step(), 'failed')
                self.assertEqual(fake.calls, [action])

    def test_pushed_open_branch_is_reused_without_duplicate_pr(self):
        fake = FakeSkills(baseline(pr_state='open', unmerged_commits=True))
        self.assertEqual(fake.step(), 'report')
        self.assertEqual(fake.calls, [])

    def test_unpushed_existing_commits_with_no_upstream_create_pr(self):
        self.assertEqual(decide(baseline(unmerged_commits=True))['action'], 'create_pr')
        self.assertEqual(decide(baseline(unmerged_commits=True, protected_branch=True))['action'], 'create_branch')
        self.assertEqual(decide(baseline(unmerged_commits=True, scope_ok=False))['action'], 'stop')

    def test_symlink_needs_target_and_revert_needs_backup(self):
        item = {'path': 'link', 'kind': 'symlink', 'verified': True,
                'unchanged': True, 'target_exists': False}
        self.assertEqual(decide(baseline(cleanup=[item]))['action'], 'stop')
        item['target_exists'] = True
        self.assertEqual(decide(baseline(cleanup=[item]))['action'], 'discard')
        item = {'path': 'generated', 'kind': 'tracked-revert', 'verified': True,
                'unchanged': True, 'revert_authorized': True, 'backup_verified': False}
        self.assertEqual(decide(baseline(cleanup=[item]))['action'], 'stop')
        item['backup_verified'] = True
        self.assertEqual(decide(baseline(cleanup=[item], protected_branch=True))['action'], 'create_branch')
        self.assertEqual(decide(baseline(cleanup=[item]))['action'], 'revert')

    def test_inconsistent_push_and_closed_pr_stop(self):
        for state in ('open', 'none'):
            self.assertEqual(decide(baseline(pr_state=state, needs_push=True))['action'], 'stop')
        self.assertEqual(decide(baseline(pr_state='closed'))['action'], 'stop')

    def test_incomplete_cleanup_and_directory_identity_stop(self):
        item = {'path': 'cache', 'kind': 'untracked-dir', 'verified': True,
                'unchanged': True, 'not_symlink': True}
        for key in ('verified', 'unchanged', 'not_symlink'):
            candidate = dict(item, **{key: False})
            self.assertEqual(decide(baseline(cleanup=[candidate]))['action'], 'stop')
        self.assertEqual(decide(baseline(cleanup=[item]))['action'], 'discard')
        file_item = {'path': 'cache-file', 'kind': 'untracked-file',
                     'verified': True, 'unchanged': True}
        self.assertEqual(decide(baseline(cleanup=[file_item]))['action'], 'discard')
        revert = {'path': 'generated', 'kind': 'tracked-revert', 'verified': True,
                  'unchanged': True, 'revert_authorized': False, 'backup_verified': True}
        self.assertEqual(decide(baseline(cleanup=[revert]))['action'], 'stop')

    def test_only_merged_clean_linked_requested_may_teardown(self):
        self.assertEqual(decide(baseline(pr_state='open', remove_requested=True))['action'], 'report')
        self.assertEqual(decide(baseline(pr_state='merged', remove_requested=True,
                                         merge_in_base=True, linked_worktree=False))['action'], 'stop')
        self.assertEqual(decide(baseline(pr_state='merged', remove_requested=True,
                                         merge_in_base=True, checkout_clean=False))['action'], 'stop')
        self.assertEqual(decide(baseline(pr_state='merged', remove_requested=True,
                                         merge_in_base=True, unmerged_commits=True))['action'], 'stop')
        self.assertEqual(decide(baseline(pr_state='merged', remove_requested=True,
                                         merge_in_base=True))['action'], 'teardown')


if __name__ == '__main__':
    unittest.main()
