# verify-map.ps1 -- parse the kernel build map and check the pocket claims.
# The standing static gate for the memory map: it runs the kernel build, parses
# the `Memory Map` block, recomputes the free runs (after carving out what the
# map cannot show -- the fixed sprite slots above all) and checks the totals that
# docs/memory-map.md publishes. Run it with no arguments after any layout change:
#   pwsh -File tools/verify-map.ps1                          (Linux/macOS)
#   powershell -File tools/verify-map.ps1                    (Windows)
# Override the expected figures with -ExpectTotal / -ExpectPockets if a change is
# meant to move them (then update docs/memory-map.md in the same commit).

param(
    [Parameter(Mandatory = $false)][string]$ExpectTotal = '295',
    [Parameter(Mandatory = $false)][string]$ExpectPockets = '30'
)

$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
Push-Location $root

. "$PSScriptRoot/host.ps1"                        # $PowerShellExe

# --- run the build, capture stdout ---
$out = & $PowerShellExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'build-kernel.ps1') 2>&1 | Out-String

# --- asserts ---
$madeLine = ($out -split "`n" | Where-Object { $_ -match 'Made\s+(\d+)\s+asserts\s*,\s*(\d+)\s+failed' } | Select-Object -First 1)
if ($madeLine) { Write-Host ("build: {0}" -f $madeLine.Trim()) }
else { Write-Host 'build: ASSERTS LINE NOT FOUND'; }
$assertsMade = 0; $assertsFailed = -1
if ($madeLine -match 'Made\s+(\d+)\s+asserts\s*,\s*(\d+)\s+failed') {
    $assertsMade = [int]$Matches[1]; $assertsFailed = [int]$Matches[2]
}

# --- parse the Memory Map block ---
$occ = @()
$inMap = $false
foreach ($line in ($out -split "`n")) {
    if ($line -match '^Memory Map') { $inMap = $true; continue }
    if ($inMap -and $line -match '^\s*\$([0-9a-fA-F]{4})-\$([0-9a-fA-F]{4})') {
        $occ += , @([Convert]::ToInt32($Matches[1], 16), [Convert]::ToInt32($Matches[2], 16))
    }
}
if ($occ.Count -eq 0) { Write-Host 'FAIL: could not parse the Memory Map'; Pop-Location; exit 1 }

# --- regions the map cannot show (runtime / functional, not kernel pockets) ---
$occ += , @(0x0400, 0x07ff)   # bitmap video matrix
$occ += , @(0x0800, 0x0800)   # byte below the BASIC stub
$occ += , @(0x0200, 0x03ff)   # the eight sprite slots (fixed VIC blocks, pages 2-3)
$occ += , @(0x1d40, 0x1fff)   # data heap
$occ += , @(0x2000, 0x3fff)   # framebuffer
$occ += , @(0x5300, 0xc3ff)   # task pool (POOL_BASE $5300, 113 pages)
$occ += , @(0xd000, 0xdfff)   # I/O
$occ += , @(0xfffa, 0xffff)   # hardware vectors
$occ = $occ | Sort-Object { $_[0] }

# --- free runs ---
$runs = @(); $total = 0; $cur = 0x0200
foreach ($b in $occ) {
    if ($b[0] -gt $cur) {
        $size = $b[0] - $cur
        $runs += [pscustomobject]@{ Range = ('{0:X4}-{1:X4}' -f $cur, ($b[0] - 1)); Size = $size }
        $total += $size
    }
    if (($b[1] + 1) -gt $cur) { $cur = $b[1] + 1 }
}

Write-Host ''
Write-Host 'Free runs (largest first):'
$runs | Sort-Object Size -Descending | Format-Table -AutoSize
Write-Host ('free total: {0} bytes across {1} pockets' -f $total, $runs.Count)

# --- checks ---
$bad = $false
function Check($name, $cond, $detail) {
    if ($cond) { Write-Host ('  OK   {0} {1}' -f $name, $detail) }
    else { Write-Host ('  FAIL {0} {1}' -f $name, $detail); $script:bad = $true }
}
function FreeRun($a, $b) { @($runs | Where-Object { $_.Range -eq $wantRange }) }
function Occupied($a, $b) {
    $hit = $false
    foreach ($x in $occ) { if ($x[0] -le $a -and $x[1] -ge $b) { $hit = $true } }
    $hit
}

Write-Host ''
Write-Host 'Checks:'
Check 'build green        :' ($assertsFailed -eq 0 -and $assertsMade -gt 0) ("{0} asserts, {1} failed" -f $assertsMade, $assertsFailed)

# PRG first two bytes
$prg = [System.IO.File]::ReadAllBytes((Join-Path $root 'build/gordon-os.prg'))[0..1]
Check 'PRG starts 01 08   :' ($prg[0] -eq 1 -and $prg[1] -eq 8) ('{0:X2} {1:X2}' -f $prg[0], $prg[1])

# Range lookups are done inline: a helper resolving $runs from the parent scope
# silently returns nothing, which is worse than verbose. Every check below is a
# permanent layout invariant.
Check 'scratch FC3F-FF7D:' (Occupied 0xfc3f 0xff7d) 'one contiguous gfx.lib scratch block (831B)'
#  The library-entry block: sid.lib's and ipc.lib's call entries (12B) and the
#  three name strings that do not fit in lib.inc's block -- sid, ipc and fsread
#  (27B) -- so $FF7E-$FFA4. Every call entry is a 3-byte `jsr libLazy`, so there
#  is no per-call cold stub to keep here. It must stay the LAST thing assembled
#  in main.asm.
Check 'lib entries FF7E  :' (Occupied 0xff7e 0xffa4) 'sid.lib + ipc.lib call entries (12B) + sid/ipc/fsread name strings (27B)'
#  kLibHold is pinned at $FFE6 (its own `.pc` anchor): it is library-system
#  machinery, not a call entry, and jumptable.inc names its address. The entries
#  and names sit at the bottom of the band; frame-state.inc's hook tables follow them
#  at $FFA5 (taskHookLo/Hi, published, and frameScroll's vector: 50B), and the band is
#  free from there up to this entry.
Check 'kLibHold FFE6    :' (Occupied 0xffe6 0xffe8) 'kLibHold entry stub (3B, jmp libHold) at its pinned address'
Check 'hook tables FFA5 :' (Occupied 0xffa5 0xffd6) 'frame-state.inc (50B): taskHookLo/taskHookHi (published, 24B each) + fscVec'
$hit = @($runs | Where-Object { $_.Range -eq 'FFD7-FFE5' })
Check 'pocket FFD7      :' ($hit.Count -eq 1 -and $hit[0].Size -eq 15) ('{0} bytes between the hook tables and kLibHold' -f ($hit | ForEach-Object { $_.Size }))
#  sprite.lib has no entry here and no cold stub: it is eager, and its four
#  call entries are the first four stubs in the $CDDE block (sprite.inc).
#  kScrollRegionDown's 3-byte stub takes $FFF6-$FFF8 -- the $E000 table and the
#  $E107 vector headroom are both full, so the last free bytes of the $FFxx band
#  are where a new entry goes, above gfxSurfPrep's tail and below the vectors.
Check 'entry FFF6      :' (Occupied 0xfff6 0xfff8) 'kScrollRegionDown stub (3B, jmp scrollRegionDown)'
$hit = @($runs | Where-Object { $_.Range -eq 'FFF9-FFF9' })
Check 'pocket FFF9     :' ($hit.Count -eq 1 -and $hit[0].Size -eq 1) ('{0} byte free above the kScrollRegionDown stub, below the vectors' -f ($hit | ForEach-Object { $_.Size }))
$hit = @($runs | Where-Object { $_.Range -eq 'FFEC-FFF9' })
Check 'probe 52CD      :' (Occupied 0x52cd 0x52db) ('dlProbeFit is 15B in the loader band')
Check 'sprite name 1839 :' (Occupied 0x1839 0x1843) 'sprite.lib name string (11B); the library is eager, so it needs no cold stub'
Check 'sprite warm reset   :' (Occupied 0x529e 0x52bf) 'warmSpriteReset is 34B in the pocket below dlProbeFit ($52CD) -- a reboot must forget every task''s sprite state'
#  warmBootReset (kernel/warm-boot-reset.inc) lives in its own run at
#  $181D-$183F, NOT in the core's growth headroom: code parked at the bottom of
#  that pocket leaves the whole core band without room, and the next core change
#  fails the build with a block overlap. The two checks below pin both ends of
#  that trade -- the routine's own pocket, and the headroom it leaves free.
#  printGlyphAt is ONE routine in TWO runs: its prologue is bigger than either
#  pocket, so the tail is a `jmp` away -- the same "a routine reached by a jmp is
#  an ideal tenant for a free run" trade warmBootReset uses. main.asm asserts
#  both ends. The tail sits above the sprite API and below dlEvMaybeSelf.
$hit = @($runs | Where-Object { $_.Range -eq '186B-186E' })
Check 'pocket 186B-186E :' ($hit.Count -eq 1 -and $hit[0].Size -eq 4) ('{0} bytes (printGlyphAt fills $1844 up to here, below taskLo at $186F)' -f ($hit | ForEach-Object { $_.Size }))
$hit = @($runs | Where-Object { $_.Range -eq 'CA8B-CA8B' })
Check 'printGlyphAt tail :' ($hit.Count -eq 1 -and $hit[0].Size -eq 1) ('{0} byte left after printGlyphAt''s tail ($CA6B-$CA8A), before dlEvMaybeSelf' -f ($hit | ForEach-Object { $_.Size }))
#  The core headroom run (pinned below) is the kernel core's only spare space: it
#  is the run the next core change takes, and a change larger than it needs a
#  relocation. main.asm's `kernelCoreEnd <= $13D4` assert fires when it runs out.
#  The loader band's own headroom is the region above `dynload.inc` (ends
#  $529A) and below the pool ($5300): warmSpriteReset, kbScreenGate and
#  dlProbeFit ($529E-$52DB) live there, leaving the free run pinned below.
#  A loader change bigger than that free run needs a relocation.
#  The code chain's growth room is the run at the top of the chain, below the
#  `.pc = $FC3F` anchor; growing past `$FC3E` trips it.
#  The band under gfx.inc's `$ECDC` anchor: scroll-region.inc, then
#  scroll-slot.inc, spr-install.inc and pool-top.inc, leaving 5 bytes.
$hit = @($runs | Where-Object { $_.Range -eq 'ECDA-ECDB' })
Check 'band tail ECDA   :' ($hit.Count -eq 1 -and $hit[0].Size -eq 2) ('{0} bytes free after pool-top.inc, under gfx.inc ($ECDC)' -f ($hit | ForEach-Object { $_.Size }))
Check 'band tail code   :' (Occupied 0xEA4C 0xECD6) 'scrollScreenSlot + sprInstall + the pool-top helpers fill the band tail'
Check 'glyph blit CDF5 :' (Occupied 0xCDF5 0xCDFD) 'blitGlyphFb is 9B in the $CDF5 pocket'
$hit = @($runs | Where-Object { $_.Range -eq 'FC0B-FC3E' })
#  The code-chain growth run below the $FC3F gfx scratch pin, after the chain tail
#  (sprite-commit.inc, font-help.inc, cursor-helpers.inc, slot-shadow.inc).
Check 'chain tail        :' ($hit.Count -eq 1 -and $hit[0].Size -eq 52) ('{0} bytes of code-chain growth room below the $FC3F gfx scratch pin' -f ($hit | ForEach-Object { $_.Size }))
Check 'chain tail code   :' (Occupied 0xFAC8 0xFC0A) 'spriteCommit + the font, cursor and slot-shadow helpers'
#  The `$E000` band's own slack: jump table group 2 ends at `$E0F2` and the band
#  holds two more entries there -- kPrintGlyphAt took `$E0F3` and kMouseCall the
#  last one, `$E0F6`, before the filesys stubs at `$E0F9`. The band now has no
#  spare entry.
Check 'kMouseCall E0F6  :' (Occupied 0xE0F6 0xE0F8) 'kMouseCall fills the band''s last slack entry ($E0F6-$E0F8)'
#  The mouse.lib name string spends 10 of the 12 bytes that were the sprite
#  band's relocation slack.
Check 'mouse name 0FC0  :' (Occupied 0x0FC0 0x0FC9) 'libNameMouse is 10B in the $0FC0 pocket'
#  The kernel core's own growth run: core part 2 (after osName) ends at $0EBF, and
#  clearKArgShadow sits at the top of the run, below libNameMouse, so the run stays
#  whole. The sprite slots are pages 2-3 ($0200-$03FF), below the kernel.
Check 'frame timer 0EBC   :' (Occupied 0x0EBC 0x0F1E) 'frmTimerInit + its tables (99B), the NMI frame timer''s boot set-up at the end of core part 1'
Check 'reuRun 0F1F        :' (Occupied 0x0F1F 0x0F6B) 'reu-run.inc (77B): the REU primitives'' piecewise trigger, after frmTimerInit'
$hit = @($runs | Where-Object { $_.Range -eq '0F6C-0F89' })
Check 'core run 0F6C     :' ($hit.Count -eq 1 -and $hit[0].Size -eq 30) ('{0} bytes free after core part 1, below fineResetEv' -f ($hit | ForEach-Object { $_.Size }))
Check 'clearKArgShadow   :' (Occupied 0x0F8A 0x0FBF) 'fineResetEv/fineReset (19B) + clearKArgShadow (35B) at the top of the core run, below libNameMouse'
#  libStubsEnd's own margin: the block ends at $1BC3 and screen.lib's pinned name
#  starts at $1C58, then joy.lib's entry + name block at $1C63 (just below sysExit's
#  at $1C6E); main.asm asserts `libStubsEnd <= $1C58`. ONE cold stub plus the failure path is all
#  the lazy system has, so this run is the space a new stub-like helper has to
#  live in -- and the whole point of it being this large is that the per-call
#  stubs are gone.
Check 'NMI 1BC3          :' (Occupied 0x1BC3 0x1C56) 'nmi.inc (148B): nmiHandler, RUN/STOP+RESTORE and frameService, right after the lazy-call stubs'
$hit = @($runs | Where-Object { $_.Range -eq '1C57-1C57' })
Check 'stub tail 1C57   :' ($hit.Count -eq 1 -and $hit[0].Size -eq 1) ('{0} byte free between nmi.inc and screen.lib''s name ($1C58)' -f ($hit | ForEach-Object { $_.Size }))
Check 'screen name 1C58 :' (Occupied 0x1C58 0x1C62) 'libNameScreen (11B), pinned below kJoyCall'
Check 'joy entry 1C63   :' (Occupied 0x1C63 0x1C6D) 'kJoyCall (3B, jsr libLazy) + the joy.lib name string (8B), pinned below sysExit'
#  The loader block's own tail: dynload.inc ends exactly at warmSpriteReset's pinned
#  $529E -- dlEvSwapOrKill's frame-owner forget took its last 3 bytes.
Check 'loader tail 529B  :' (Occupied 0x529B 0x529D) 'dynload.inc fills the loader block up to warmSpriteReset ($529E): no free byte'
$hit = @($runs | Where-Object { $_.Range -eq '13CD-13D3' })
Check 'core headroom     :' ($hit.Count -eq 1 -and $hit[0].Size -eq 7) ('{0} bytes free after kernelCoreEnd ($13CD), before reuDirBuf' -f ($hit | ForEach-Object { $_.Size }))
#  reu-fs.inc's tail: the FS code ends at $176E and syscall.inc places
#  spawnCore's relocated front half at $1796, so this run is free.
$hit = @($runs | Where-Object { $_.Range -eq '1775-1795' })
Check 'reu-fs tail 1775  :' ($hit.Count -eq 1 -and $hit[0].Size -eq 33) ('{0} bytes between clearSlotWorkspace and spawnCore ($1796) -- the REU size probe polls no status' -f ($hit | ForEach-Object { $_.Size }))
$hit = @($runs | Where-Object { $_.Range -eq '52DC-52FF' })
Check 'loader headroom   :' ($hit.Count -eq 1 -and $hit[0].Size -eq 36) ('{0} bytes free after dlProbeFit ($52CD-$52DB), below the pool ($5300)' -f ($hit | ForEach-Object { $_.Size }))
#  Runs held in place by published addresses. The kernel data area keeps its size up to
#  taskState at $4050 (published to tasks): the switch block ($4000-$400F), the crash record
#  ($4010-$4012), breakReq, fnaWaiter, the SID player's block and tickCount ($4015-$401D)
#  and savedSP ($4020-$4037) leave $401E-$401F and $4038-$404F. $0AAA-$0ACF
#  is the end of init,
#  below osName/osVersion, which the shell reads at $0AD0/$0AD9. $CCC3-$CD0B is the run
#  after the boot task and readstr-resume.inc, below libNameLo/libEager, which
#  kernel-data.inc publishes at $CD0C.
Check 'SID block 4015     :' (Occupied 0x4015 0x401D) 'SID_POS_BLOCK (8B, sid.lib writes it) + tickCount (1B)'
$hit = @($runs | Where-Object { $_.Range -eq '401E-401F' })
Check 'data gap 401E     :' ($hit.Count -eq 1 -and $hit[0].Size -eq 2) ('{0} bytes free after tickCount, below savedSP ($4020)' -f ($hit | ForEach-Object { $_.Size }))
Check 'taskKeyWait 4038  :' (Occupied 0x4038 0x404F) 'taskKeyWait fills the 24B gap between savedSP and taskState ($4050)'
Check 'frame scroll CCC3 :' (Occupied 0xCCC3 0xCD09) 'frame-scroll.inc (72B): frameScroll, the displayed task''s fine scroll and frame hook, after readstr-resume.inc'
$hit = @($runs | Where-Object { $_.Range -eq 'CD0A-CD0B' })
Check 'boot tail CD0A    :' ($hit.Count -eq 1 -and $hit[0].Size -eq 2) ('{0} bytes free after frame-scroll.inc, below the pinned libNameLo ($CD0C)' -f ($hit | ForEach-Object { $_.Size }))
$hit = @($runs | Where-Object { $_.Range -eq '0A88-0A9F' })
Check 'init tail 0A88    :' ($hit.Count -eq 1 -and $hit[0].Size -eq 24) ('{0} bytes free after initTCB_ptr, below the fine-scroll tables ($0AA0)' -f ($hit | ForEach-Object { $_.Size }))
Check 'fine tables 0AA0  :' (Occupied 0x0AA0 0x0ACF) 'taskFineD011/taskFineD016 (published, 24B each), pinned below osName ($0AD0)'
Check 'sprite helpers CD9F:' (Occupied 0xcd9f 0xcdce) 'sprBlkAddr + sprRestoreFrames are 48B in the $CD9F pocket'
Check 'sprite state CFA4 :' (Occupied 0xcfa4 0xcffd) 'the per-task sprite state (24B sheet records + 39B shadow + 8B frame indices) then the kernel-only bytes, to sprBusy -- 90B'
Check 'frameCount CFFF   :' (Occupied 0xcfff 0xcfff) 'frameCount (sprFrameCount), pinned; $CFFE is free'
#  The tune flag byte takes the TOP of the free run below the sprite state, so the
#  rest of the run stays one piece and a task has a published byte to read.
Check 'tune flag CFA3   :' (Occupied 0xcfa3 0xcfa3) 'sidFlag -- the FLG command writes it, tasks read it'
Check 'pocket CF82      :' (($hit = @($runs | Where-Object { $_.Range -eq 'CF82-CFA2' })).Count -eq 1 -and $hit[0].Size -eq 33) ('{0} bytes below the tune flag ($CFA3) and the sprite state ($CFA4)' -f ($hit | ForEach-Object { $_.Size }))
Check 'sprite API CA2F    :' (Occupied 0xca2f 0xca61) 'kSpriteCollide + clearSlotSprite are 51B above the pinned dyn tables'
$hit = @($runs | Where-Object { $_.Range -eq 'CA62-CA6A' })
Check 'pocket CA62       :' ($hit.Count -eq 1 -and $hit[0].Size -eq 9) ('{0} bytes free after clearSlotSprite, below printGlyphAt''s tail ($CA6B)' -f ($hit | ForEach-Object { $_.Size }))
Check 'dlEvMaybeSelf     :' (Occupied 0xCA8C 0xCA98) 'dlEvMaybeSelf is 13B at the top of the free run after sprite.inc, not in the core growth headroom'
#  The REU DMA band's own tail: the routines end at $CA1A and the sprite API
#  starts at $CA2F, so this run belongs to neither and stays free.
$hit = @($runs | Where-Object { $_.Range -eq 'CA08-CA1A' })
Check 'reu tail CA08     :' ($hit.Count -eq 1 -and $hit[0].Size -eq 19) ('{0} bytes after reu.inc + math.inc, below warmClearBufRecs ($CA1B)' -f ($hit | ForEach-Object { $_.Size }))
$hit = @($runs | Where-Object { $_.Range -eq 'CA2C-CA2E' })
Check 'pocket CA2C-CA2E :' ($hit.Count -eq 1 -and $hit[0].Size -eq 3) ('{0} bytes (warmClearBufRecs 17B at $CA1B)' -f ($hit | ForEach-Object { $_.Size }))
#  `gfxSurfPrep` fills the `$CD5C` run (free RAM between `dynTaskLibMask` and
#  the scroll-region data) up to `$CD6B`, leaving one byte. Its tail sits in
#  the `$FFE9` run above `kLibHold`. Both are reached by jump -- see the
#  `printGlyphAt` blocks in `kernel.asm` for the same shape.
#  The library failure path (`libLoadFail` + `libFailExit`) lives inside
#  the `$1A1B` stub block instead, whose growth limit `main.asm` asserts at
#  `$1C6E` -- the start of syscall.inc's sysExit block.
$hit = @($runs | Where-Object { $_.Range -eq 'CD6C-CD6C' })
Check 'pocket CD6C      :' ($hit.Count -eq 1 -and $hit[0].Size -eq 1) ('{0} byte (gfxSurfPrep 16B at $CD5C, before the scroll-region data)' -f ($hit | ForEach-Object { $_.Size }))

if ($ExpectTotal -ne '') { Check 'free total         :' ($total -eq [int]$ExpectTotal) ("{0} (expected {1})" -f $total, $ExpectTotal) }
if ($ExpectPockets -ne '') { Check 'pocket count       :' ($runs.Count -eq [int]$ExpectPockets) ("{0} (expected {1})" -f $runs.Count, $ExpectPockets) }

Pop-Location
if ($bad) { exit 1 }
Write-Host ''
Write-Host 'All checks passed.'
