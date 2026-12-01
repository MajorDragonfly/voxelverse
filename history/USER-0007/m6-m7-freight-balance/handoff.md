# Freight balance UI: M6 prerequisite, M7 trade remains open

Final branch agent/roadmap-freight-balance-20261201 in freight-balance-work.
Base d35eda21a3304d5b1eb0ea568f792e1ee6317150 (flint model source published unchanged in PR296).
Commits f4812249e1d6ba876abe918aecee1aab8cca8c0d and ed2817cab8362ac6b6520036b5887ae436fb19ea.
Final tree 6a521027ac6a51bf1226c68226ae5260faf99b53. Clean worktree.

Player-facing change: existing settlements freight panel reports selected resource spendable stock here, actual stored stock at the destination, free destination capacity, and actual held/imports/booked exports for both endpoints. Resource selection refreshes immediately. Read-only getters; no fabricated goods, no new trade simulation, no phase advancement. German/English explanations distinguish reserved capacity from goods and booked dispatch from arrived imports.

Files: ui/tribe/site_transport_panel.gd, localization/catalog.json, localization/de.po, localization/en.po, core/diagnostics/site_transport_probe.gd. No new validation registration or timeout change. Existing Style.label WORD_SMART wrapping retained.

## Exact final source validation

Command: python3 tools/validate_godot.py --godot /workspace/scratch/2f8386eb9e8b/godot_engine/Godot_v4.6.3-stable_linux.x86_64 --tests site_transport_runtime_test --skip-import --skip-main --output /workspace/scratch/c2e0ac7bb64f/freight-balance-checks-restored-pause

Results: freight-balance-checks-restored-pause/results.json; source contracts 0.166s passed; existing real sphere/runtime/controller scenario 168.105s passed; source stable SHA256 deca6de1c35774e134c971efbb177a03e49dfcb82658f37014c306e8b1ffae84. Validator records parent f481224 dirty before final commit; its stable source contents were then committed unchanged as ed2817c. Runtime log SHA256 0d678e068a4b1ecb2817808d7d1e66261792cbe10d14e92a4aed7af887c91c70.

Existing actual scenario gathers finite wood, founds real second site, walks two deliveries, checks original save-failure rollback, pause and site ownership. Added actual panel/controller assertions: live reserved2 and capacity46; arrived stock3/import3 and bookedsourceexports3; resource OptionButton item_selected signal changes display to emptyflint0/capacity48; DE/EN; unchanged full body across all reads; common save after reads. No new model mutation.

## Preserved earlier evidence

freight-balance-checks: original redundant-test default120 timeout; test/registry entry was subsequently removed, not timeout-expanded.
freight-balance-checks-final: prior complete UI source runtime155.953s passed (SHAac54e6f127c2bd30004237628d004aaeb7717d0d5394f3896e46760c463b71cb).
freight-balance-checks-owned-pause: interrupted130 before correcting optional capture pause restoration; no passing claim.
freight-balance-native: first actual native replay failed DE/EN viewport bounds because direct tree.pause hid real TribePanel. Original PNGs/log/result retained unchanged. Normal save load and saved3wood/import3/body-invariance passed; these images are NOT visual acceptance.

Actual completed test profile preserved in freight-balance-replay/Voxelverse, capture-source.json. Body body_a41daa4544e99f6437b4cf57a0ad94e2, real primary save SHA2562508d7a6a38c218e9058a064cd1bea921a283a42655950bb342bbf0ce5ad62d5, matching existing runtime scenario after two real shipments. No synthetic state.

## Native retry prepared

freight-balance-native-owned-pause/run_native.py + replay.gd load preserved real test save through normal SessionFlow in a fresh isolated profile, verify actual wood3/import3, invoke optional capture hook on actual SiteTransportPanel at1280x720 DE/EN, check unchanged campaign body. Optional capture now uses public TribePanel.toggle_game_pause only when originally running and restores only its acquired pause. Other-owner pause is never taken over.

Helper takes BOTH nonblocking heavy locks, refuses active Godot, monitors host, runs existing cookie-authenticated loopback-only Xvfb/Mesa launcher, and records head/tree/sourcebefore+after/harnesshash/PNGhashes/log. Awaiting parent's exclusive HOST-START after neighbor test. Native evidence will be appended after actual completion/inspection. Lars target-PC acceptance remains open.

## Actual native retry outcome (ed2817c)

freight-balance-native-owned-pause/result.json + native.log + host.jsonl retain exact command, clean source before/after, final commit/tree and external harness SHA256344b96a542bdccfeb9a0cdeabc9d5913e379ff8bff9af046529edc6023eb81a1. Cookie-authenticated loopback-only Xvfb/Mesa llvmpipe OpenGL4.5, dual locks; no Godot at start/end and no foreign Godot observed. Processes ended/locks released.

Normal fresh-process real save load54974ms, no save error. Actual receiver stock3/import3 verified. Both DE/EN actual panel bounds passed. Last balance rectangle P(28,537) S(632,60). Both screenshots inspected: actual wood3available here, destination0stored/48capacity, hereimports3/bookedexports0, thereimports0/bookedexports3, legible and visible at1280x720. Surrounding settlement tab is scrollable as existing design. No target-PC/FPS acceptance.

PNG hashes: DE fb4d7fafb3941326aedc976da3de6c2cd16c4155b5b5846edc72e72517ed007d; EN ea1fe47127d13bd09d67abb73bcfc9a977edac2233dee7a5884e1429988ff705.

Overall native helper exit1 because external full-body comparison surrounding the whole capture/navigation over multiple frames reports changed campaign data. This is distinct from final headless real-controller refresh+selection read-only assertions, which pass. Exact cause is not established yet; do not claim full native acceptance/invariance. Both actual render/bounds checks and the failure are retained. No source was changed by rendering. Any further native run requires parent to coordinate a new exclusive slot.

Third diagnostic native run (freight-balance-native-diagnostics) preserves exact before/after JSONs and body-differences.json. It establishes that the external15000ms controller-readiness wait returned before the software-rendered controller was active. Public pause therefore did not acquire ownership: paused=false/owns=false before navigation, reads and capture. All pure DE/EN+resource+panel refresh reads had exactly ZERO body differences. During actual unpaused capture12 differences appeared: two simulation cursors, resident hunger/hydration and tiny loaded position numeric normalization. Stock/held/import/export counters unchanged. Controller became active during frames, so end toggle acquired pause late. Overall diagnostic exit1 is retained, no false pass. Proposed next diagnostic external-only harness now has bounded120000ms readiness and hardassert/abort if not ready, preserving all production deadlines/source. Awaiting parent exclusive slot.

## Final native acceptance of scoped UI (same source ed2817c)

freight-balance-native-ready/result.json: EXIT0 in112.1s, within original existing runtime contract420s, external wrapper enforces that total wall cap and processgroup cleanup. No production/CI deadline changed. External harness SHA256a670264a515a3d9caaf477da2b403f3d2e4594209830c39fbd33c9628187dbe0. Hard readiness assertion now confirms actual controller active/navigation finished before requesting real UI-owned pause; aborts if not established, with remaining original contract budget preserved.

Native real save load55416ms, no error. Actual3wood/import3 verified. Public owned pause established. All full-body JSON hashes equal396c0def4cbb96b175634aabee17f859f6025bffa0aed80bf7967e8b2de345f4 across pure DE/EN/resource signal/refresh and full rendered frames; preexisting own pause remains owned and paused after capture. body-differences.json records equal true for both. Full snapshots preserved. Failures array empty; Godot normal exit0. Clean exact source before/after, no foreign Godot, both locks released and0Godot at end.

Final actual native DE/EN1280x720 PNGs were both inspected after capture: stock/capacity and all three ledger rows visible, legible and not clipped. Both settlement scroll and viewport bounds assertions pass. Final DE PNG SHA2563edb241a6ed0b390bb72e0d225f4ccade1167c2b41867f868b749aa1603b6313; EN674b8d70f5e9407ab1d5b61b3b578e723a471287f63875ecae46cc0924fe5430. Images demonstrate actual real controller’s finite delivered goods, not synthetic inventory. Original failed attempts remain retained with their cause/evidence.

This scoped UI delivery is ready for parent review/publishing. Official PR gates/integration remain parent responsibility. M7 actual trade, larger campaign and Lars target-PC acceptance are still open.
