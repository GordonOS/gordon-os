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
    [Parameter(Mandatory = $false)][string]$ExpectTotal = '1587',
    [Parameter(Mandatory = $false)][string]$ExpectPockets = '35'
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
$occ += , @(0x021f, 0x02a0)   # EhBASIC page-2 block (runtime-loaded task)
$occ += , @(0x0400, 0x07ff)   # bitmap video matrix
$occ += , @(0x0800, 0x0800)   # byte below the BASIC stub
$occ += , @(0x02c0, 0x03ff)   # sprite slots 0-4 (fixed VIC blocks)
#  Slots 5-7 are three fixed VIC blocks at $0F00/$0F40/$0F80.
#  $0FC0-$0FCB is the band's relocation slack, 10 bytes of which hold the
#  mouse.lib name string ($0FC0-$0FC9) -- 2 bytes remain free. The core's last
#  block ends at $0EFD, so the gap below the band is the run $0EFE-$0EFF.
$occ += , @(0x0f00, 0x0fbf)   # sprite slots 5-7
$occ += , @(0x1d40, 0x1fff)   # data heap
#  The SID player publishes an 8-byte block at $54A2 (sid.asm's SID_POS_BLOCK):
#  six bytes of per-voice next-command offsets and SID_POS_TICK's two bytes of song
#  jiffies at $54A8-$54A9. Library code writes it, so the kernel map cannot show it.
#  The scheduler's published tickCount follows at $54AA, which leaves nothing free in
#  this run -- the block is contiguous on purpose, so a reader cannot straddle it.
$occ += , @(0x54a2, 0x54a9)   # sid.lib player-position block (SID_POS_BLOCK + SID_POS_TICK)
$occ += , @(0x54aa, 0x54aa)   # the scheduler's tickCount
$occ += , @(0x2000, 0x3fff)   # framebuffer
$occ += , @(0x5700, 0xc3ff)   # task pool
$occ += , @(0xd000, 0xdfff)   # I/O
$occ += , @(0xfffa, 0xffff)   # hardware vectors
$occ = $occ | Sort-Object { $_[0] }

# --- free runs ---
$runs = @(); $total = 0; $cur = 0x020d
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
#  and names sit at the bottom of the band, then nmiHandler (RUN/STOP+RESTORE,
#  $FFA5-$FFE3, 63B), leaving `$FFE4-$FFE5`, 2B, before this entry.
Check 'kLibHold FFE6    :' (Occupied 0xffe6 0xffe8) 'kLibHold entry stub (3B, jmp libHold) at its pinned address'
$hit = @($runs | Where-Object { $_.Range -eq 'FFE4-FFE5' })
Check 'pocket FFE4      :' ($hit.Count -eq 1 -and $hit[0].Size -eq 2) ('{0} bytes between nmiHandler and kLibHold' -f ($hit | ForEach-Object { $_.Size }))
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
Check 'sprite install 52DC :' (Occupied 0x52dc 0x5336) 'sprInstall + the state mover are 91B in the loader band (the per-task hand-over, up from the gate''s 73B)'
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
#  $529D) and below font-help ($5340): `dlProbeFit` ($52CD-$52DB) and
#  sprInstall ($52DC-$5336) live there, leaving the free run pinned below.
#  A loader change bigger than that free run needs a relocation.
#  The pocket under gfx.inc's `$ECDC` anchor holds kPrintCharAt's surface router
#  The code chain's growth room is the run at the top of the chain,
#  `$FBF3-$FC3E` (76B): blitGlyphFb (9B) sits in the `$CDF5` pocket rather than in
#  the chain, and what leaves the chain is what the chain can grow by. Growing
#  past `$FC3E` trips the `.pc = $FC3F` anchor.
#  `$EA4C-$ECDB` (656B): the line editor's old room (kReadString is string.lib's)
#  plus getScrollRegion's (screen.lib's). The band's tail after them --
#  blinkReset and scroll-region.inc's first fragment, which nothing publishes --
#  slid down to close the gaps, so the space collects here as one run under
#  gfx.inc's `$ECDC` anchor.
$hit = @($runs | Where-Object { $_.Range -eq 'EA4C-ECDB' })
Check 'band tail EA4C   :' ($hit.Count -eq 1 -and $hit[0].Size -eq 656) ('{0} bytes free after scroll-region.inc, under gfx.inc ($ECDC) -- the line editor and getScrollRegion moved to libraries' -f ($hit | ForEach-Object { $_.Size }))
Check 'glyph blit CDF5 :' (Occupied 0xCDF5 0xCDFD) 'blitGlyphFb is 9B in the $CDF5 pocket'
$hit = @($runs | Where-Object { $_.Range -eq 'FAD7-FC3E' })
#  The code-chain growth run below the $FC3F gfx scratch pin: 416B (76B until
#  shareScreen, takeScreenOwnership, viewScreen and setCursorColor went to screen.lib). gfxOp ($ED5D) is one
#  byte of it -- the pixel write op sits after gfx.inc's pinned data block so that no
#  address gfx.lib hardcodes moves, which is the one byte of chain room it costs.
Check 'chain tail        :' ($hit.Count -eq 1 -and $hit[0].Size -eq 360) ('{0} bytes of code-chain growth room below the $FC3F gfx scratch pin' -f ($hit | ForEach-Object { $_.Size }))
#  The `$E000` band's own slack: jump table group 2 ends at `$E0F2` and the band
#  holds two more entries there -- kPrintGlyphAt took `$E0F3` and kMouseCall the
#  last one, `$E0F6`, before the filesys stubs at `$E0F9`. The band now has no
#  spare entry.
Check 'kMouseCall E0F6  :' (Occupied 0xE0F6 0xE0F8) 'kMouseCall fills the band''s last slack entry ($E0F6-$E0F8)'
#  The mouse.lib name string spends 10 of the 12 bytes that were the sprite
#  band's relocation slack.
Check 'mouse name 0FC0  :' (Occupied 0x0FC0 0x0FC9) 'libNameMouse is 10B in the $0FC0 slack pocket'
#  libStubsEnd's own margin: the block ends at $1BC3 and screen.lib's pinned name
#  starts at $1C58, then joy.lib's entry + name block at $1C63 (just below sysExit's
#  at $1C6E); main.asm asserts `libStubsEnd <= $1C58`. ONE cold stub plus the failure path is all
#  the lazy system has, so this run is the space a new stub-like helper has to
#  live in -- and the whole point of it being this large is that the per-call
#  stubs are gone.
$hit = @($runs | Where-Object { $_.Range -eq '1BC3-1C57' })
Check 'stub tail 1BC3   :' ($hit.Count -eq 1 -and $hit[0].Size -eq 149) ('{0} bytes free between libStubsEnd ($1BC3) and screen.lib''s name ($1C58)' -f ($hit | ForEach-Object { $_.Size }))
Check 'screen name 1C58 :' (Occupied 0x1C58 0x1C62) 'libNameScreen (11B), pinned below kJoyCall'
Check 'joy entry 1C63   :' (Occupied 0x1C63 0x1C6D) 'kJoyCall (3B, jsr libLazy) + the joy.lib name string (8B), pinned below sysExit'
#  The loader block's own tail: dynload.inc ends 3 bytes short of warmSpriteReset's
#  pinned $529E since dynParseHeader's version check went out of line (dphAbiCheck)
#  and its fixup-trailer error became a jmp to dphBadMagic.
$hit = @($runs | Where-Object { $_.Range -eq '529B-529D' })
Check 'loader tail 529B  :' ($hit.Count -eq 1 -and $hit[0].Size -eq 3) ('{0} bytes free after dynload.inc, below warmSpriteReset ($529E)' -f ($hit | ForEach-Object { $_.Size }))
$hit = @($runs | Where-Object { $_.Range -eq '13CD-13D3' })
Check 'core headroom     :' ($hit.Count -eq 1 -and $hit[0].Size -eq 7) ('{0} bytes free after kernelCoreEnd ($13CD), before reuDirBuf' -f ($hit | ForEach-Object { $_.Size }))
#  The below-pool band's spare run: scrollScreenSlot and the scroll-direction
#  helpers end at $5675 and sprite.inc places rasterCommit at $567D, so this gap
#  belongs to neither of them.
$hit = @($runs | Where-Object { $_.Range -eq '5676-567C' })
Check 'below-pool 5676   :' ($hit.Count -eq 1 -and $hit[0].Size -eq 7) ('{0} bytes between the scroll code ($5675) and rasterCommit ($567D)' -f ($hit | ForEach-Object { $_.Size }))
#  reu-fs.inc's tail: the FS code ends at $176E and syscall.inc places
#  spawnCore's relocated front half at $1796, so this run is free.
$hit = @($runs | Where-Object { $_.Range -eq '1775-1795' })
Check 'reu-fs tail 1775  :' ($hit.Count -eq 1 -and $hit[0].Size -eq 33) ('{0} bytes between clearSlotWorkspace and spawnCore ($1796) -- the REU size probe polls no status' -f ($hit | ForEach-Object { $_.Size }))
$hit = @($runs | Where-Object { $_.Range -eq '5337-533F' })
Check 'loader headroom   :' ($hit.Count -eq 1 -and $hit[0].Size -eq 9) ('{0} bytes free after sprInstall ($52DC-$5336), before the font helpers' -f ($hit | ForEach-Object { $_.Size }))
#  Runs held in place by published addresses. The kernel data area keeps its size up to
#  taskState at $4050 (published to tasks): the switch block ($4000-$400E), the crash record
#  ($400F-$4011) and savedSP ($4020-$4037) leave $4012-$401F and $4038-$404F. $0AAA-$0ACF
#  is the end of init,
#  below osName/osVersion, which the shell reads at $0AD0/$0AD9. $CCF0-$CD0B is the run
#  after the boot task and readstr-resume.inc, below libNameLo/libEager, which
#  kernel-data.inc publishes at $CD0C.
$hit = @($runs | Where-Object { $_.Range -eq '4014-401F' })
Check 'data gap 4014     :' ($hit.Count -eq 1 -and $hit[0].Size -eq 12) ('{0} bytes free after the crash record, breakReq and fnaWaiter, below savedSP ($4020)' -f ($hit | ForEach-Object { $_.Size }))
Check 'taskKeyWait 4038  :' (Occupied 0x4038 0x404F) 'taskKeyWait fills the 24B gap between savedSP and taskState ($4050)'
$hit = @($runs | Where-Object { $_.Range -eq 'CCC2-CD0B' })
Check 'boot tail CCC2    :' ($hit.Count -eq 1 -and $hit[0].Size -eq 74) ('{0} bytes free after readstr-resume.inc, below the pinned libNameLo ($CD0C)' -f ($hit | ForEach-Object { $_.Size }))
$hit = @($runs | Where-Object { $_.Range -eq '0A92-0ACF' })
Check 'init tail 0A92    :' ($hit.Count -eq 1 -and $hit[0].Size -eq 62) ('{0} bytes free after initTCB_ptr, below the pinned osName ($0AD0)' -f ($hit | ForEach-Object { $_.Size }))
Check 'sprite helpers CD9F:' (Occupied 0xcd9f 0xcdce) 'sprBlkAddr + sprRestoreFrames are 48B in the $CD9F pocket'
Check 'sprite state CFA4 :' (Occupied 0xcfa4 0xcfff) 'the per-task sprite state (24B sheet records + 39B shadow + 8B frame indices) then the kernel-only bytes -- 92B'
#  The tune flag byte takes the TOP of the free run below the sprite state, so the
#  rest of the run stays one piece and a task has a published byte to read.
Check 'tune flag CFA3   :' (Occupied 0xcfa3 0xcfa3) 'sidFlag -- the FLG command writes it, tasks read it'
Check 'pocket CF82      :' (($hit = @($runs | Where-Object { $_.Range -eq 'CF82-CFA2' })).Count -eq 1 -and $hit[0].Size -eq 33) ('{0} bytes below the tune flag ($CFA3) and the sprite state ($CFA4)' -f ($hit | ForEach-Object { $_.Size }))
Check 'sprite API CA2F    :' (Occupied 0xca2f 0xca69) 'kSpriteCollide + clearSlotSprite are 59B above the pinned dyn tables'
Check 'dlEvMaybeSelf     :' (Occupied 0xCA8C 0xCA98) 'dlEvMaybeSelf is 13B at the top of the free run after sprite.inc, not in the core growth headroom'
#  The four loader-band helpers share one band: $5340 font-help, $53F2 pool-top,
#  $5457 cursor-helpers, $5482 slot-shadow (32B), ending flush at $54A1. The SID
#  player's 6-byte playhead block ($54A2-$54A7) then leaves a 3-byte pocket.
$hit = @($runs | Where-Object { $_.Range -eq '54A9-54AA' })
#  The loader band's tail is fully spoken for: the player's published block ends
#  at $54A9 and tickCount takes $54AA, so no free run remains there.
Check 'pocket 54AA tickCount :' ($hit.Count -eq 0 -or $hit[0].Range -ne '54AA-54AA') 'occupied by tickCount (SID_POS_BLOCK ends at $54A9)'
#  The REU DMA band's own tail: the routines end at $CA1A and the sprite API
#  starts at $CA2F, so this run belongs to neither and stays free.
$hit = @($runs | Where-Object { $_.Range -eq 'C9FC-CA1A' })
Check 'reu tail C9FC     :' ($hit.Count -eq 1 -and $hit[0].Size -eq 31) ('{0} bytes after reu.inc + math.inc, below warmClearBufRecs ($CA1B)' -f ($hit | ForEach-Object { $_.Size }))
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
