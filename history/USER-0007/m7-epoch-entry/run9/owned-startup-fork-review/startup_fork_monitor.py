"""Future-only, bounded evidence classifier. No retrospective result rewriting."""
import errno
import hashlib
import os
import time
from pathlib import Path

STARTUP_SECONDS = 5.0
RESOLUTION_SECONDS = 1.0


def _stat(path):
    fields = path.read_text().rsplit(')', 1)[1].split()
    return {'state': fields[0], 'ppid': int(fields[1]), 'pgid': int(fields[2]),
            'session': int(fields[3]), 'start_ticks': int(fields[19])}


def read_proc(pid, verified_non_godot=None):
    """Fresh double-stat read. An arbitrary differently named exe is NOT proof.

    verified_non_godot optionally maps an externally verified NON-engine
    executable's absolute path to its immutable SHA256. Default accepts exit
    only. Never populate it from observed process names or filenames alone.
    """
    root = Path('/proc') / str(pid)
    try:
        before = _stat(root / 'stat')
    except (OSError, ValueError, IndexError) as exc:
        if not isinstance(exc, OSError) or exc.errno != errno.ENOENT:
            return {'kind': 'unknown', 'pid': pid, 'error': repr(exc)}
        try:
            _stat(root / 'stat')
        except OSError as second:
            if second.errno == errno.ENOENT:
                return {'kind': 'gone', 'pid': pid, 'double_enoent': True}
        return {'kind': 'unknown', 'pid': pid, 'error': 'PID appeared/reused during disappearance read'}
    try:
        status = dict(line.split(':', 1) for line in (root / 'status').read_text().splitlines() if ':' in line)
        exe = os.readlink(root / 'exe')
        cmdline = (root / 'cmdline').read_bytes().decode(errors='strict').rstrip('\0').split('\0')
        after = _stat(root / 'stat')
        record = {'kind': 'alive', 'pid': pid, 'stat_before': before, 'stat_after': after,
                  'status': {key: status.get(key, '').strip() for key in ['Pid', 'PPid', 'NSpid', 'Name']},
                  'exe': exe, 'cmdline': cmdline, 'verified_non_godot': False}
        expected = (verified_non_godot or {}).get(exe)
        if expected:
            with open(exe, 'rb') as handle:
                record['verified_non_godot'] = hashlib.file_digest(handle, 'sha256').hexdigest() == expected
        return record
    except (OSError, ValueError, IndexError, UnicodeError) as exc:
        return {'kind': 'unknown', 'pid': pid, 'error': repr(exc)}


class StartupForkMonitor:
    """Raw nonparent observations stay visible; exemptions are provisional.

    elapsed is monotonic time since THIS Popen start, supplied by caller.
    owner is the actually started process identity, not a PID/project guess.
    poll() must continue every existing <=.25s host sample and finish() must
    run before acceptance. Pending/unknown candidates never count as clean.
    """
    def __init__(self, owner_pid, owner_project, owner_exe, owner_cmdline):
        self.owner_pid = owner_pid
        self.project = owner_project
        self.exe = owner_exe
        self.cmdline = list(owner_cmdline)
        self.pending = {}
        self.resolved = {}
        self.rejected_pids = set()
        self.events = []
        self.raw_nonparent_observed = False
        self.foreign_observed = False

    def _reject(self, pid, reason, elapsed, metadata=None):
        self.foreign_observed = True
        self.rejected_pids.add(pid)
        self.pending.pop(pid, None)
        self.events.append({'pid': pid, 'elapsed': elapsed, 'classification': 'foreign',
                            'reason': reason, 'metadata': metadata})

    def _stable(self, data, pid):
        if data.get('kind') != 'alive' or data.get('pid') != pid:
            return False
        first, last = data.get('stat_before', {}), data.get('stat_after', {})
        return bool(isinstance(first, dict) and isinstance(last, dict) and first and last and not data.get('errors')
                    and type(first.get('start_ticks')) is int and first['start_ticks'] > 0
                    and first.get('start_ticks') == last.get('start_ticks')
                    and first.get('state') not in ['Z', 'X'] and last.get('state') not in ['Z', 'X'])

    def _direct_identity(self, data, pid):
        if not self._stable(data, pid): return False
        for stat in [data['stat_before'], data['stat_after']]:
            if any(stat.get(k) != self.owner_pid for k in ['ppid', 'pgid', 'session']): return False
        status = data.get('status', {})
        try:
            if int(status['Pid']) != pid or int(status['PPid']) != self.owner_pid: return False
            if not status['NSpid'].split() or int(status['NSpid'].split()[0]) != pid or any(int(v) <= 0 for v in status['NSpid'].split()): return False
        except (KeyError, TypeError, ValueError): return False
        return True

    def _candidate(self, data, pid):
        return self._direct_identity(data, pid) and data.get('exe') == self.exe and data.get('cmdline') == self.cmdline

    def sample(self, godot_rows, elapsed, fresh_reader=read_proc):
        """Read every nonparent row and pending PID; do NOT erase raw rows."""
        sample_started = time.monotonic()
        def measured_read(pid):
            data = fresh_reader(pid)
            return data, elapsed + max(0.0, time.monotonic() - sample_started)
        rows = {}
        for row in godot_rows:
            pid = row.get('pid')
            if type(pid) is not int or pid <= 0:
                self.raw_nonparent_observed = True
                self._reject(str(pid), 'Invalid observed PID', elapsed, dict(row))
            elif pid != self.owner_pid:
                rows[pid] = dict(row)
        if rows: self.raw_nonparent_observed = True
        for pid, row in rows.items():
            if row.get('project') != self.project:
                self._reject(pid, 'Different/unknown project', elapsed, fresh_reader(pid))
        # Previously exempted PID becoming Godot again is never exempted anew.
        for pid in rows.keys() & self.resolved.keys():
            self._reject(pid, 'Resolved PID reappeared as Godot or was reused', elapsed, fresh_reader(pid))
        for pid in rows.keys() - self.pending.keys() - self.resolved.keys() - self.rejected_pids:
            data = fresh_reader(pid)
            if rows[pid].get('project') != self.project:
                self._reject(pid, 'Different/unknown project', elapsed, data)
            elif not 0 <= elapsed < STARTUP_SECONDS:
                self._reject(pid, 'Not within original startup window', elapsed, data)
            elif not self._candidate(data, pid):
                self._reject(pid, 'Incomplete or mismatched direct-owned-fork evidence', elapsed, data)
            else:
                self.pending[pid] = {'first': elapsed, 'start_ticks': data['stat_before']['start_ticks'], 'initial': data}
                self.events.append({'pid': pid, 'elapsed': elapsed, 'classification': 'pending_owned_startup_fork', 'metadata': data})
        for pid, entry in list(self.pending.items()):
            data, resolved_at = measured_read(pid)
            age = resolved_at - entry['first']
            if age < 0 or age > RESOLUTION_SECONDS:
                self._reject(pid, 'No proved resolution within original one-second bound', elapsed, data)
            elif data.get('kind') == 'gone' and data.get('pid') == pid and data.get('double_enoent') is True:
                self.pending.pop(pid)
                self.resolved[pid] = {'elapsed': resolved_at, 'kind': 'gone', 'initial': entry['initial'], 'resolution': data}
                self.events.append({'pid': pid, 'elapsed': elapsed, 'classification': 'proved_direct_owned_startup_fork', 'resolution': data})
            elif not self._stable(data, pid) or data['stat_before']['start_ticks'] != entry['start_ticks']:
                self._reject(pid, 'Unknown/partial metadata or reused PID', elapsed, data)
            elif not self._direct_identity(data, pid):
                self._reject(pid, 'Parent/process-group/session changed', resolved_at, data)
            elif data.get('exe') != self.exe or data.get('cmdline') != self.cmdline:
                # Never trust comm/name alone as proof of a non-engine image.
                if data.get('verified_non_godot') is True and data.get('exe') != self.exe:
                    self.pending.pop(pid)
                    self.resolved[pid] = {'elapsed': resolved_at, 'kind': 'verified_non_godot_exec', 'initial': entry['initial'], 'resolution': data}
                    self.events.append({'pid': pid, 'elapsed': elapsed, 'classification': 'proved_direct_owned_startup_fork', 'resolution': data})
                else: self._reject(pid, 'Changed image not independently verified NON-Godot', elapsed, data)
            elif age >= RESOLUTION_SECONDS:
                self._reject(pid, 'Godot-image candidate remained alive for one second', elapsed, data)
        return self.receipt()

    def finish(self, elapsed, fresh_reader=read_proc):
        self.sample([], elapsed, fresh_reader)
        for pid in list(self.pending): self._reject(pid, 'Unresolved at monitor boundary', elapsed)
        return self.receipt()

    def receipt(self):
        return {'raw_nonparent_observed': self.raw_nonparent_observed,
                'foreign_observed': self.foreign_observed,
                'classification_complete': not self.pending,
                'pending_pids': sorted(self.pending), 'resolved': dict(self.resolved),
                'events': list(self.events)}
