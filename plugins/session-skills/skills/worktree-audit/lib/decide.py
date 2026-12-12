#!/usr/bin/env python3
"""Choose one audit action from freshly observed, agent-verified evidence.

Input is one JSON object on stdin. Output is a single JSON action. No side
 effects. The caller must collect and verify evidence and invoke the real skills.
Missing, ill-typed or ambiguous evidence fails closed.
"""
import json
import sys
from pathlib import PurePosixPath


def decision(s):
    def flag(key):
        value = s.get(key)
        if type(value) is not bool:
            raise ValueError(f'missing or invalid {key}')
        return value

    def result(action, reason='', **kwargs):
        return {'action': action, 'reason': reason, **kwargs}

    if flag('audit_only'):
        return result('report', 'audit-only')
    for key in ('local_ok', 'target_ok', 'dependencies_ok', 'scope_ok',
                'snapshot_current', 'sensitive', 'uncertain', 'protected_branch',
                'switch_safe', 'unmerged_commits', 'needs_push',
                'remove_requested', 'linked_worktree', 'merge_in_base',
                'checkout_clean'):
        flag(key)
    for key, reason in (
        ('local_ok', 'local preflight failed'),
        ('target_ok', 'remote, base or PR lookup ambiguous'),
        ('dependencies_ok', 'required skill unavailable'),
        ('scope_ok', 'branch scope is unknown or unrelated'),
        ('snapshot_current', 'checkout changed since inspection'),
    ):
        if not flag(key):
            return result('stop', reason)
    for key, reason in (('sensitive', 'sensitive content'), ('uncertain', 'unresolved ownership or content')):
        if flag(key):
            return result('stop', reason)
    state = s.get('pr_state')
    if state not in ('none', 'open', 'merged', 'closed'):
        raise ValueError('missing or invalid pr_state')
    if state == 'closed':
        return result('stop', 'existing PR closed without merge')
    items = s.get('cleanup')
    if not isinstance(items, list):
        raise ValueError('missing or invalid cleanup')
    if items:
        item = items[0]
        if not isinstance(item, dict) or not isinstance(item.get('path'), str) or not item['path']:
            raise ValueError('invalid cleanup item')
        path = item['path']
        if '\x00' in path or path.endswith('/') or PurePosixPath(path).is_absolute() or any(p in ('.', '..') for p in path.split('/')):
            return result('stop', 'unsafe cleanup path')
        if item.get('kind') not in ('untracked-file', 'untracked-dir', 'symlink', 'tracked-revert'):
            return result('stop', 'unknown cleanup type')
        if item.get('verified') is not True or item.get('unchanged') is not True:
            return result('stop', 'cleanup evidence or snapshot incomplete')
        if item['kind'] == 'symlink' and item.get('target_exists') is not True:
            return result('stop', 'symlink target missing')
        if item['kind'] == 'untracked-dir' and item.get('not_symlink') is not True:
            return result('stop', 'directory identity unverified')
        if item['kind'] == 'tracked-revert':
            if item.get('revert_authorized') is not True or item.get('backup_verified') is not True:
                return result('stop', 'revert authorization or backup missing')
            if flag('protected_branch'):
                if not flag('switch_safe'):
                    return result('stop', 'cannot safely create feature branch')
                return result('create_branch')
        return result('revert' if item['kind'] == 'tracked-revert' else 'discard', path=item['path'], kind=item['kind'])
    paths = s.get('commit_paths')
    if not isinstance(paths, list) or any(not isinstance(p, str) or not p for p in paths):
        raise ValueError('missing or invalid commit_paths')
    if any('\x00' in p or p.startswith(('-', ':')) or p.endswith('/') or PurePosixPath(p).is_absolute() or any(part in ('.', '..') for part in p.split('/')) for p in paths):
        return result('stop', 'unsafe commit path')
    if state == 'merged' and (paths or flag('unmerged_commits') or flag('needs_push')):
        return result('stop', 'merged PR does not cover current branch')
    if paths or flag('unmerged_commits'):
        if flag('protected_branch'):
            if not flag('switch_safe'):
                return result('stop', 'cannot safely create feature branch')
            return result('create_branch')
        if paths:
            return result('commit', paths=paths)
    unmerged = flag('unmerged_commits')
    if flag('needs_push') and not unmerged:
        return result('stop', 'inconsistent branch and push state')
    if state == 'open' and flag('needs_push'):
        return result('push')
    if state == 'none' and unmerged:
        return result('create_pr')
    if flag('remove_requested'):
        if not flag('linked_worktree'):
            return result('stop', 'main checkout cannot be removed')
        if state != 'merged' or not flag('merge_in_base'):
            return result('report', 'removal pending confirmed merge')
        if not flag('checkout_clean'):
            return result('stop', 'checkout not clean')
        return result('teardown')
    return result('report', 'open PR reused' if state == 'open' else 'no remaining action')


def main():
    try:
        state = json.load(sys.stdin)
        if not isinstance(state, dict):
            raise ValueError('input is not an object')
        output = decision(state)
    except (ValueError, TypeError, json.JSONDecodeError) as exc:
        output = {'action': 'stop', 'reason': str(exc)}
    print(json.dumps(output, ensure_ascii=False))
    return 0 if output['action'] != 'stop' else 1


if __name__ == '__main__':
    sys.exit(main())
