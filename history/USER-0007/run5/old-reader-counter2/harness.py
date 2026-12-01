"""Use an exact frozen old-source/cache copy and real retained new/old save bytes."""
import argparse, hashlib, json, os, signal, subprocess, sys, time
from pathlib import Path

def digest(path): return hashlib.sha256(path.read_bytes()).hexdigest()

def cache_files(project):
    return {str(p.relative_to(project)): digest(p) for p in sorted((project / '.godot').rglob('*')) if p.is_file()}

def userdata_files(profile):
    records = []
    for path in sorted(profile.rglob('*')):
        assert not path.is_symlink(), ('Unexpected userdata symlink', str(path))
        if path.is_file():
            records.append({'path': str(path.relative_to(profile)), 'bytes': path.stat().st_size, 'sha256': digest(path)})
    return records

def manifest_text(records):
    return json.dumps(records, sort_keys=True, separators=(',', ':')) + '\n'

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ['old-project', 'native-output', 'godot', 'output']:
        parser.add_argument('--' + name, required=True)
    args = parser.parse_args()
    original, native, out = map(lambda x: Path(x).resolve(), [args.old_project, args.native_output, args.output])
    assert not out.is_relative_to(original)
    sys.path.insert(0, str(original / 'tools'))
    from validation_provenance import SourceRun
    from validation_support import isolated_env, validation_editor
    from validate_godot import ERROR
    source = SourceRun(original)
    assert source.start['commit'] == 'c8559b8cc88c09fc9a9757a978f1350c7e7512b1'
    assert source.start['tree'] == '3211034b8425cd4f5c0feef2475adf10905746a5'
    assert source.start['complete'] and not source.start['tracked_worktree_dirty']
    assert not subprocess.check_output(['/usr/bin/git', 'status', '--porcelain'], cwd=original).strip()
    native_result = json.loads((native / 'manifest.json').read_text())
    assert native_result['passed'] and native_result['source']['reusable']
    profile = native / 'isolated-user'
    primaries = list(profile.rglob('field-old-reader-primary.json'))
    backups = list(profile.rglob('field-old-reader-compatible.json'))
    assert len(primaries) == len(backups) == 1
    out.mkdir(exist_ok=False)
    source.begin_report(out)
    frozen_cache = cache_files(original)
    assert (original / '.godot/global_script_class_cache.cfg').is_file()
    # Copy source and prepared resources. The engine cannot write the frozen
    # checkout or its imported resources; all cache effects stay in this copy.
    copy = out / 'actual-old-project-copy'
    copy.mkdir()
    subprocess.run(['/usr/bin/cp', '-a', '--reflink=auto', str(original) + '/.', str(copy)], check=True)
    git_marker = copy / '.git'
    assert git_marker.is_file()
    git_marker.unlink()
    for record in source.start['files']:
        path = copy / record['path']
        if record['kind'] == 'file': assert path.is_file() and digest(path) == record['sha256'], record['path']
    assert cache_files(copy) == frozen_cache
    (out / 'frozen-cache-before.json').write_text(json.dumps(frozen_cache, indent=2) + '\n')
    retained = out / 'isolated-user'
    # The actual compatible slot refers to immutable RegionStore blobs. Keep
    # its complete authentic profile, not merely the two JSON save envelopes.
    # Copy into a new isolated root; never edit the native acceptance originals.
    source_userdata = userdata_files(profile)
    userdata_manifest = manifest_text(source_userdata)
    (out / 'native-userdata-before.json').write_text(userdata_manifest)
    retained.mkdir()
    subprocess.run(['/usr/bin/cp', '-a', '--reflink=auto', str(profile) + '/.', str(retained)], check=True)
    assert userdata_files(retained) == source_userdata, 'Userdata copy differs from actual native profile'
    env = isolated_env(retained)
    primary = retained / 'actual-field-primary.json'
    primary.write_bytes(primaries[0].read_bytes())
    backup = Path(str(primary) + '.bak')
    backup.write_bytes(backups[0].read_bytes())
    before = {'primary': digest(primary), 'backup': digest(backup)}
    script = Path(__file__).with_name('old-reader-diagnostic-probe.gd')
    with validation_editor(args.godot) as editor:
        engine_command = [str(editor), '--headless', '--path', str(copy), '--script', str(script), '--', '--protected-primary', str(primary)]
        command = [sys.executable, str(original / 'tools/review_r32_02_host_slot.py'), '--project', str(copy), '--output', str(out / 'old-reader-host.jsonl'), '--label', 'M7-FIELD-01-actual-old-reader-copy', '--', *engine_command]
        started = time.monotonic()
        process = None
        timed_out = False
        try:
            with (out / 'old-reader.log').open('wb') as log:
                process = subprocess.Popen(command, cwd=copy, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
                try: code = process.wait(timeout=120)
                except subprocess.TimeoutExpired:
                    timed_out, code = True, 124
        finally:
            if process is not None:
                try: os.killpg(process.pid, signal.SIGTERM)
                except ProcessLookupError: pass
                try: process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    try: os.killpg(process.pid, signal.SIGKILL)
                    except ProcessLookupError: pass
                    process.wait()
    raw = (out / 'old-reader.log').read_bytes()
    text = raw.decode(errors='replace')
    source.observe('actual old reader load/write refusal', force=True)
    proof = source.write_report(out)
    after = {'primary': digest(primary), 'backup': digest(backup)}
    cache_unchanged = cache_files(original) == frozen_cache
    userdata_after = userdata_files(profile)
    (out / 'native-userdata-after.json').write_text(manifest_text(userdata_after))
    native_userdata_unchanged = userdata_after == source_userdata
    passed = code == 0 and not timed_out and not ERROR.search(text) and 'CULTIVATED_FIELD_ACTUAL_OLD_READER_PASSED' in text and before == after and cache_unchanged and native_userdata_unchanged and proof['reusable']
    result = {'passed': bool(passed), 'command': command, 'exit_code': code, 'timed_out': timed_out,
              'timeout_seconds': 120, 'wall_seconds': round(time.monotonic() - started, 3),
              'log_sha256': hashlib.sha256(raw).hexdigest(), 'source': proof,
              'actual_primary_source': str(primaries[0]), 'actual_compatible_backup_source': str(backups[0]),
              'original_slot_sha256': before, 'after_slot_sha256': after,
              'old_project_copy': str(copy), 'original_cache_unchanged': cache_unchanged,
              'probe_sha256': digest(script), 'profile': str(retained),
              'native_userdata': {'source_profile': str(profile), 'files': len(source_userdata),
                                  'bytes': sum(record['bytes'] for record in source_userdata),
                                  'manifest_before': 'native-userdata-before.json',
                                  'manifest_after': 'native-userdata-after.json',
                                  'manifest_sha256': hashlib.sha256(userdata_manifest.encode()).hexdigest(),
                                  'copy_exact_before_slot_override': True,
                                  'original_profile_unchanged': native_userdata_unchanged},
              'scope': 'Actual unchanged321 source/cache copied from frozen old reader; complete authentic native userdata dependencies, real field7 primary and real6 backup bytes. Old SaveGameService must refuse load/fallback/write, import no state, preserve both byte streams. Frozen checkout/cache are read only.'}
    (out / 'manifest.json').write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result), flush=True)
    return 0 if passed else 1

if __name__ == '__main__':
    def interrupted(signum, _frame): raise SystemExit(128 + signum)
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGINT, interrupted)
    sys.exit(main())
