"""Actual frozen Field1 reader vs retained Field2 primary. CALLER owns all three heavy locks; no lock acquisition inside this harness."""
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
    for name in ['old-project', 'native-output', 'godot', 'output', 'native-head', 'native-tree', 'native-source-sha256']:
        parser.add_argument('--' + name, required=True)
    args = parser.parse_args()
    original, native, out = map(lambda x: Path(x).resolve(), [args.old_project, args.native_output, args.output])
    assert not out.is_relative_to(original)
    sys.path.insert(0, str(original / 'tools'))
    from validation_provenance import SourceRun
    from validation_support import isolated_env, validation_editor
    from validate_godot import ERROR
    source = SourceRun(original)
    assert source.start['commit'] == 'f6886d19eb5f24d77b62bd206bc1f80bdb10f311'
    assert source.start['tree'] == 'b2559cb7d7bdc5eac37224ca39e87a1a13747fc8'
    assert source.start['source_sha256'] == '9c9f25e40eeb54f209a9b9ff38c3e610e44823d90b932a35d3ab6c399087afe8'
    assert source.start['complete'] and not source.start['tracked_worktree_dirty']
    assert len(source.start['files']) == 10049 and all((original / item['path']).is_file() for item in source.start['files'])
    recovered = Path(__file__).parent.parent / 'run8-old-field1-recovered-positive'
    recovered_before = userdata_files(recovered)
    assert not subprocess.check_output(['/usr/bin/git', 'status', '--porcelain'], cwd=original).strip()
    native_result = json.loads((native / 'manifest.json').read_text())
    assert native_result['passed'] and native_result['source']['reusable']
    assert native_result['exit_code'] == 0 and not native_result['timed_out'] and native_result['timeout_seconds'] == 420
    end = native_result['source']['end']
    assert end['commit'] == args.native_head and end['tree'] == args.native_tree and end['source_sha256'] == args.native_source_sha256
    native_manifest_before = digest(native / 'manifest.json')
    assert digest(native / 'native.log') == native_result['log_sha256']
    log_text = (native / 'native.log').read_text()
    assert 'FIELD_PLOW_WORLD_PASSED' in log_text and 'FIELD_PLOW_WORLD_COLD_PASSED' in log_text
    native_entry = native_result['source']['manifests']['end']
    assert digest(native / native_entry['path']) == native_entry['sha256']
    profile = native / 'isolated-user'
    primaries = list(profile.rglob('plow-old-field-reader-primary.json'))
    backups = list(profile.rglob('plow-old-field-reader-compatible.json'))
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
    primary = retained / 'actual-field2-primary.json'
    primary.write_bytes(primaries[0].read_bytes())
    backup = Path(str(primary) + '.bak')
    backup.write_bytes(backups[0].read_bytes())
    before = {'primary': digest(primary), 'backup': digest(backup)}
    script = Path(__file__).with_name('field1-reader-probe.gd')
    with validation_editor(args.godot) as editor:
        engine_command = [str(editor), '--headless', '--path', str(copy), '--script', str(script), '--', '--protected-primary', str(primary)]
        command = engine_command
        from review_r32_02_host_slot import snapshot
        host_records = [dict(event='start', **snapshot(copy))]
        assert not host_records[0]['godot'], 'Another engine is active; caller must own the host'
        foreign_load = False
        started = time.monotonic()
        process = None
        timed_out = False
        try:
            with (out / 'old-reader.log').open('wb') as log:
                process = subprocess.Popen(command, cwd=copy, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
                deadline = time.monotonic() + 120
                while True:
                    observed = snapshot(copy)
                    foreign_load |= bool(observed['foreign_godot'])
                    host_records.append(observed)
                    try:
                        code = process.wait(timeout=min(0.25, max(0.001, deadline - time.monotonic())))
                        break
                    except subprocess.TimeoutExpired:
                        if time.monotonic() >= deadline:
                            timed_out, code = True, 124
                            break
        finally:
            if process is not None:
                try: os.killpg(process.pid, signal.SIGTERM)
                except ProcessLookupError: pass
                try: process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    try: os.killpg(process.pid, signal.SIGKILL)
                    except ProcessLookupError: pass
                    process.wait()
    host_records.append(dict(event='end', exit_code=code, foreign_godot_observed=foreign_load, **snapshot(copy)))
    (out / 'old-reader-host.jsonl').write_text(''.join(json.dumps(item) + '\n' for item in host_records))
    copy_unchanged = all((copy / item['path']).is_file() and digest(copy / item['path']) == item['sha256'] for item in source.start['files'] if item['kind'] == 'file')
    recovered_unchanged = userdata_files(recovered) == recovered_before
    native_manifest_unchanged = digest(native / 'manifest.json') == native_manifest_before
    raw = (out / 'old-reader.log').read_bytes()
    text = raw.decode(errors='replace')
    source.observe('actual old reader load/write refusal', force=True)
    proof = source.write_report(out)
    after = {'primary': digest(primary), 'backup': digest(backup)}
    cache_unchanged = cache_files(original) == frozen_cache
    userdata_after = userdata_files(profile)
    (out / 'native-userdata-after.json').write_text(manifest_text(userdata_after))
    native_userdata_unchanged = userdata_after == source_userdata
    passed = code == 0 and not timed_out and not ERROR.search(text) and 'FIELD2_ACTUAL_FIELD1_READER_PASSED' in text and before == after and cache_unchanged and native_userdata_unchanged and proof['reusable'] and copy_unchanged and recovered_unchanged and native_manifest_unchanged and not foreign_load
    result = {'passed': bool(passed), 'command': command, 'exit_code': code, 'timed_out': timed_out,
              'timeout_seconds': 120, 'wall_seconds': round(time.monotonic() - started, 3),
              'log_sha256': hashlib.sha256(raw).hexdigest(), 'source': proof,
              'actual_primary_source': str(primaries[0]), 'actual_compatible_backup_source': str(backups[0]),
              'original_slot_sha256': before, 'after_slot_sha256': after,
              'old_project_copy': str(copy), 'original_cache_unchanged': cache_unchanged, 'copied_source_unchanged': copy_unchanged, 'recovered_originals_unchanged': recovered_unchanged, 'native_manifest_unchanged': native_manifest_unchanged, 'foreign_godot_observed': foreign_load, 'native_manifest_sha256': native_manifest_before, 'harness_sha256': digest(Path(__file__)),
              'probe_sha256': digest(script), 'profile': str(retained),
              'native_userdata': {'source_profile': str(profile), 'files': len(source_userdata),
                                  'bytes': sum(record['bytes'] for record in source_userdata),
                                  'manifest_before': 'native-userdata-before.json',
                                  'manifest_after': 'native-userdata-after.json',
                                  'manifest_sha256': hashlib.sha256(userdata_manifest.encode()).hexdigest(),
                                  'copy_exact_before_slot_override': True,
                                  'original_profile_unchanged': native_userdata_unchanged},
              'scope': 'Actual unchangedf688/b255 Field1 source/cache copied from frozen reader; complete authentic passed Native6 userdata dependencies, real Field2 primary and actual compatible pre-plow backup bytes. Old SaveGameService must refuse load/fallback/write, import no state, preserve both byte streams. Frozen checkout/cache are read only.'}
    (out / 'manifest.json').write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result), flush=True)
    return 0 if passed else 1

if __name__ == '__main__':
    def interrupted(signum, _frame): raise SystemExit(128 + signum)
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGINT, interrupted)
    sys.exit(main())
