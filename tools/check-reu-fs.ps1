# check-reu-fs.ps1 - decode the REU filesystem directory from reu/REU.bin.
#
# Verifies what tools/build-reu.ps1 actually seeded: every directory entry's
# name, size and offset, and that the file data ends exactly at the allocator's
# nextFreeOffset. Useful after touching the manifest (tools/tasks.json) or the
# FS layout, since a wrong fsName or a stale image is otherwise only visible at
# runtime as "? no fs or not found".
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools/check-reu-fs.ps1
#
# This is the LAYOUT half of the question (is the image internally consistent?).
# The other half - "does the image contain the binaries tasks-out just built?" -
# is tools/check-reu-current.ps1. Neither is a duplicate: a fresh, correctly
# packed image can still be stale, and a current image can still be malformed.
#
# Layout mirrored from src/kernel/reu-fs.inc:
#   bank 5, offset $9000 -> 512 x 32-byte directory entries
#   bank 5, offset $D000 -> file data
#   entry: byte 0 flags (bit 7 = deleted, bit 6 = read-only, bit 5 = hidden), 1-16 name
#          (screen codes, space padded), 17-19 data offset (24-bit), 20-21 size
#
# -Extract <fsName> -Out <path> writes one file's bytes out of the image, so a
# file a task SAVED can be hashed against the source it came from (the round trip
# tools/check-reu-current.ps1 cannot answer: that one only compares the binaries
# the build produced). It takes the name as the FS stores it, extension included:
# `musedit.tsk`, not `musedit`. -Out may be absolute or relative to the project
# root. It prints one line and exits; it does not run -- or depend on -- the
# layout checks below, so it also works on an image the gate would reject.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools/check-reu-fs.ps1 `
#       -Extract commodo.mus -Out temp/x.mus
#
# -Strict additionally requires the data area to be TIGHTLY packed, failing on
# any gap. The default tolerates gaps, because tools/build-reu.ps1 deliberately
# reserves one: fscross.bin is placed at the next $10000 bank boundary + $1FF8
# so the fstest window spans the wrap, leaving ~39 KB unused before it.
# Overlap and a wrong nextFreeOffset are hard errors in both modes.

param(
    [switch]$Strict = $false,
    [string]$Extract = "",
    [string]$Out = ""
)

$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)   # project root (tools/..)

$image = "reu/REU.bin"
if (-not (Test-Path $image)) { throw "missing $image - run tools/build-reu.ps1" }

$img = [IO.File]::ReadAllBytes((Join-Path (Get-Location) $image))
$DirBase = 5 * 65536 + 0x9000
$DataBase = 5 * 65536 + 0xD000   # file offsets are RELATIVE to this
$entrySize = 32

# PowerShell notes: cast to [int] before shifting (a [byte] -shl 8 wraps to
# 8 bits), and a byte of 0 or $20 terminates the space-padded name.
function Decode-Name([int]$e) {
    $s = ""
    for ($i = 0; $i -lt 16; $i++) {
        $c = [int]$img[$e + 1 + $i]
        if ($c -eq 0 -or $c -eq 0x20) { continue }
        if ($c -ge 1 -and $c -le 26) { $s += [char](96 + $c) }   # a-z -> $01-$1A
        elseif ($c -ge 0x41 -and $c -le 0x5A) { $s += [char]$c }
        else { $s += [char]$c }
    }
    return $s
}

# --- -Extract: one file out of the image, on its own -------------------------
#  This runs BEFORE the layout report and independently of it: the main use is
#  forensic (pulling a file out of a wedged run, or out of an image the gate
#  would reject), so it must neither print the report nor depend on its verdict.
#  -Out may be absolute or relative to the project root.
if ($Extract) {
    if (-not $Out) { throw "-Extract needs -Out <path>" }
    $dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
    for ($slot = 1; $slot -lt 512; $slot++) {
        $e = $DirBase + $slot * $entrySize
        if ($img[$e] -band 0x80) { continue }              # deleted
        if ((Decode-Name $e) -ne $Extract) { continue }
        $off = [int]$img[$e + 17] + ([int]$img[$e + 18] -shl 8) + ([int]$img[$e + 19] -shl 16)
        $size = [int]$img[$e + 20] + ([int]$img[$e + 21] -shl 8)
        if ($DataBase + $off + $size -gt $img.Length) {
            throw "$Extract says $size bytes at $off, which runs past the end of $image"
        }
        $bytes = New-Object byte[] $size
        [Array]::Copy($img, $DataBase + $off, $bytes, 0, $size)
        $dir = Split-Path -Parent $dest
        if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
        [IO.File]::WriteAllBytes($dest, $bytes)
        "extracted $Extract ($size bytes) to $dest"
        exit 0
    }
    Write-Error "no such file in the image: $Extract"
    exit 1
}

$sig = $img[$DirBase + 1]
$next = [int]$img[$DirBase + 17] + ([int]$img[$DirBase + 18] -shl 8) + ([int]$img[$DirBase + 19] -shl 16)
$cap = [int]$img[$DirBase + 20] + ([int]$img[$DirBase + 21] -shl 8) + ([int]$img[$DirBase + 22] -shl 16)
"slot0: signature=$('{0:x2}' -f $sig) nextFreeOffset=$next capacity=$cap"

$count = 0
$lastEnd = 0
$extentEnd = 0
$bad = 0
$badBanks = 0
$gaps = 0
$gapBytes = 0
$ro = 0
$hid = 0
for ($slot = 1; $slot -lt 512; $slot++) {
    $e = $DirBase + $slot * $entrySize
    # A tombstone still owns its extent until `compact` repacks it, and delete
    # keeps the entry's offset and size for exactly that reason. nextFreeOffset
    # is the append point, so it must equal the highest end over ALL entries --
    # comparing it with the live ones alone rejects the image `del` leaves when
    # the file deleted was the newest.
    $off = [int]$img[$e + 17] + ([int]$img[$e + 18] -shl 8) + ([int]$img[$e + 19] -shl 16)
    $size = [int]$img[$e + 20] + ([int]$img[$e + 21] -shl 8)
    if ($size -ne 0 -and ($off + $size) -gt $extentEnd) { $extentEnd = $off + $size }
    $flags = [int]$img[$e]
    if ($flags -band 0x80) { continue }              # deleted
    $name = Decode-Name $e
    if ($name.Length -eq 0) { continue }
    # A live entry's flags hold only the read-only (0x40) and hidden (0x20) bits:
    # anything else is a corrupt byte, and the kernel's kReuDirEntry would hand it
    # to a task.
    if ($flags -band 0x1F) {
        $bad++
        "  ! FLAGS: $name carries unknown flag bits ($('{0:x2}' -f $flags))"
    }
    if ($name -like '*.fnt') {
        $bankPos = ($DataBase + $off) % 65536
        if ($bankPos + $size -gt 65536) {
            $badBanks++
            "  ! BANK: $name spans a REU bank boundary (starts $('{0:x6}' -f ($DataBase + $off)), $size bytes)"
        }
    }
    $isRo = ($flags -band 0x40) -ne 0
    if ($isRo) { $ro++ }
    if ($flags -band 0x20) { $hid++ }
    $count++
    if ($off -lt $lastEnd) {
        $bad++
        "  ! OVERLAP: $name starts at $off, previous entry ended at $lastEnd"
    } elseif ($off -gt $lastEnd) {
        $gaps++
        $gapBytes += ($off - $lastEnd)
        "  . gap of $($off - $lastEnd) bytes before $name ($lastEnd -> $off)"
    }
    $lastEnd = $off + $size
    "{0,-14} size={1,-7} end={2}{3}" -f $name, $size, $lastEnd, $(if ($isRo) { "  ro" } else { "" })
}

"total entries: $count ($ro read-only, $hid hidden)"
if ($gaps -gt 0) {
    # A gap is not proof of a bug: fscross.bin is placed at the next $10000 bank
    # boundary + $1FF8 on purpose (tools/build-reu.ps1, "bank-crossing test
    # asset"), because its whole job is to make an 8 KB transfer span the wrap.
    # Overlap and a wrong nextFreeOffset stay hard errors; tightness is opt-in.
    $note = "$gaps gap(s) totalling $gapBytes bytes - legitimate only if something is deliberately reserved"
    if ($Strict) { Write-Error $note; exit 1 }
    Write-Host "note: $note"
}
if ($extentEnd -ne $next) {
    Write-Error "the highest entry ends at $extentEnd but nextFreeOffset says $next"
    exit 1
}
if ($badBanks -gt 0) {
    Write-Error "$badBanks font(s) straddle a REU bank boundary"
    exit 1
}
if ($bad -gt 0) {
    Write-Error "$bad overlapping entr(y/ies)"
    exit 1
}
"layout OK: $count entries, highest extent ends at $extentEnd (== nextFreeOffset)"
exit 0
