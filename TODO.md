# PDP-10 JavaScript emulator - open work

Current architecture, supported hardware and qualification: pdp10-doc
TOOLS/PDP10-JS.MD. Preserve standalone browser and Node operation.

## 1. Priority 1: DEC diagnostics and CPU correctness

- [ ] Qualify the existing exploratory standalone diagnostic harness in
      daimos-testkit (pdp10-js-diagnostic-tests). It already bounds
      execution and records PC/opcode, but does not load KLDDT or
      establish PASS criteria. Validate load order, initial PC,
      accumulator/register state, switches, monitor startup, completion
      criteria and required hardware for the 27 DBK*.js images.
- [ ] Identify the relevant diagnostic manuals and startup contracts in
      the known KLAD source archive:
      http://pdp-10.trailing-edge.com/klad_sources/index.html
- [ ] Locate the missing DBKCB diagnostic. DBKAA-DBKAG and KLDDT
      have been recovered. TOPS-10 BACKUP restores the historical
      monitor and diagnostics from the KLAD tape; DIAMON reaches its
      command prompt. Automate this restore in daimos-testkit and
      qualify diagnostic execution. Guest writes are volatile.
- [ ] Complete user-mode DBKAA-DBKAG qualification. DBKAA, DBKAB and
      DBKAD-DBKAG returned to DIAMON; DBKAC was missing from the tape.
- [ ] Investigate DBKAH user-mode illegal instruction at PC 030707;
      reproduced even with SUBUSR restored. The traced instruction is
      DATAI APR,1 (700040000001) with USR set and IOT clear; verify the
      documented standalone/user-mode startup contract before changing
      privilege handling. Standalone DBKAH now
      completes three iterations after the APR clock request fix.
- [ ] Run all applicable bundled diagnostics with bounded execution,
      explicit PASS/FAIL/timeout results and first failing PC/opcode.
- [ ] Qualify DBKAI (reached SHIFT-ROTATE banner; standalone execution
      did not establish completion within the exploratory time limit).
- [ ] Continue DBKDA arithmetic reliability diagnostic. FMPL low-word
      exponent handling and FDVL quotient/remainder/divide-check behavior
      corrected and regression-tested. Replay now reaches FADL at 032130:
      the negative low result word differs from DEC and SIMH by one bit.
- [ ] Build focused, source-backed tests for each confirmed CPU bug;
      compare with historical manuals and a known-good KI10 simulator
      (e.g. sims/BIN/pdp10-ki).
- [ ] Qualify remaining arithmetic flag behavior (including overflow),
      floating-point operations beyond the corrected double add/subtract
      cases, byte pointers, indirect and PXCT addressing, paging and
      protection, UUO/trap and PI behavior. ADD/SUB carry corrections,
      double add/subtract cancellation and shift-count decoding are
      completed; retain their existing regressions rather than reopen
      those fixes without new failure evidence.
- [x] Implement terminal panic shutdown with durable writable-media
      session release and focused Node/browser regression coverage.
- [ ] Audit nonexistent-memory behavior and existing panic() call sites;
      return correct architectural error/status for guest-visible faults.
- [x] Correct level-sensitive APR clock request and clock clear/disable.
- [ ] Verify remaining clock timing and APR reset/error semantics.

## 2. Priority 2: original graphical front panel on Node.js

The browser front panel exists in pdp10.html and runs a separate CPU.
The native backend currently exposes CPU/controller state and switch
values, but has no graphical server or remote panel protocol.

- [ ] Retain original KI10 visual layout and browser-only mode.
- [ ] Separate front-panel state/control logic from DOM rendering.
- [ ] Connect the existing front panel to the Node CPU using a small
      WebSocket protocol (proposed design, not yet implemented).
      Browser displays state and sends commands; it must not run a
      second guest CPU in this mode.
- [ ] Expose 36-bit instruction/data lamps, 18-bit PC lamps, PI/pending
      interrupts, CPU modes and operational status; synchronize 18
      address switches, 36 data switches and operating switches.
- [ ] Implement START, STOP, CONTINUE, RESET, XCT, EXAMINE,
      EXAMINE NEXT, DEPOSIT and DEPOSIT NEXT through shared controls.
      Audit precise hardware semantics and address wraparound.
- [ ] Complete READ IN (currently cosmetic), paging-aware examine/
      deposit, address break/stop, instruction stepping and operating
      switch effects. Verify the data lights against hardware semantics.
- [x] Replace undefined browser REBOOT handler with bootstrap reload;
      reject active RP03 transfers and guard pending CPU callbacks.
- [ ] Verify browser REBOOT interactively and qualify full hardware reset.
- [ ] Centralize CPU scheduling: prevent duplicate main() callbacks
      across start/continue/reset, pending DMA and disconnect/reconnect;
      halt at instruction boundaries and handle outstanding I/O safely.
- [ ] Sample panel state at a bounded rate (initial target 20-30 Hz),
      avoid per-instruction network messages; preserve throughput.
- [ ] Forward CTY input/output, reuse VT52 handling in browser, preserve
      CLI operation when browser disconnects. Define input ownership
      if multiple clients or local terminal are connected.
- [ ] Default network listener to loopback; validate requests, restrict
      control access, bound buffers and avoid exposing arbitrary memory
      or host files through a remote interface.
- [ ] Add panel protocol/state-transition and scheduling regressions;
      verify original browser graphics and Node-backed browser mode.

## 3. Priority 3: configurable physical memory and host efficiency

- [ ] Provide configurable installed core size in words/pages, including
      realistic small KI10/DAIMOS configurations; retain default
      compatibility until smaller configurations pass.
- [ ] Centralize installed-memory bounds for CPU, DMA and panel access;
      implement architectural NXM and page-fault handling.
- [ ] Benchmark current Array against Float64Array and other exact
      representations using RSS, CPU throughput and real boot time.
      Do not assume typed arrays reduce memory without measurement.
- [ ] Keep 36-bit precision; avoid JavaScript 32-bit truncation.
- [ ] Bound media cache memory, distinguish clean and dirty blocks,
      avoid unnecessary copies and allocations in instruction hot paths.
- [ ] Measure each optimization with unchanged guest results.

## 4. Priority 4: persistent storage and existing devices

- [x] Add explicit writable disk mode;
      keep original reference images read-only by default.
- [x] Implement synchronous write-through and explicit session close;
      browser BASIC save/restart verified manually.
- [x] Qualify Node writable mode and storage error paths with automated tests.
- [x] Qualify CGI protocol and injected I/O errors on Linux and OpenBSD.
- [ ] Bound image/cache accesses to actual configured disk geometry;
      audit short images, EOF, transfer completion and read/compare.
- [ ] Complete RP03 verify/header operations, controller error flags,
      attention, seek and interrupt timing against hardware references.
- [ ] Test disk read/write, multi-block DMA, NXM, error recovery,
      cache eviction and restart persistence; rerun real TOPS-10.
- [ ] Restore guest LPT dispatcher only after validating controller
      semantics. Current --printer option is only a host callback;
      README/help already distinguish the callback from guest printing.
- [ ] Complete and test TM10B read/compare/positioning, write protection,
      writing and tape marks using real SIMH images.
- [ ] Test browser media access separately; retain existing browser
      compatibility and avoid requiring an HTTP server in native mode.

## 5. Priority 5: additional hardware (after correctness gates)

- [ ] DECtape: high priority for DAIMOS; implement the appropriate
      historical controller and tape format with real guest tests.
- [ ] Type 340 vector display: model hardware commands and interrupts
      before adding a renderer; use historical documentation.
- [ ] KA10 processor variant: separate architectural differences from
      common instruction/device logic; add original KA10 diagnostics.
- [ ] Evaluate paper tape, drum and other devices only when needed for
      a defined target configuration. Avoid speculative feature creep.
- [ ] Evaluate KL10/KS10, Massbus, multiplexed terminals and networking
      separately; no immediate implementation commitment.

## 6. Development and acceptance policy

- Work in DevSpace under $HOME/git; use $TMPDIR (default $HOME/tmp)
  and descriptive, unversioned names for active files.
- Fix confirmed CPU/device bugs rather than bypassing guest behavior.
  Investigate failed experiments before discarding their underlying idea.
- Keep code readable, documented and ASCII. Favor low RAM and speed.
- Keep tests in daimos-testkit, durable technical documentation in
  pdp10-doc and this repository-level TODO/status up to date.
- Commit and push small validated changes; use the established Git
  identity and configured GitHub authentication. Keep private
  credentials and disk images out of repository history.
- Do not modify DAIMOS or unrelated working trees for emulator changes.
- Before declaring a stage complete: run relevant focused tests,
  synthetic host regressions, real TOPS-10 acceptance, and applicable
  historical diagnostics; record remaining limitations explicitly.
  Do not claim a diagnostic pass solely because it executed.
