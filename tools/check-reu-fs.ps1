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
    $parts = @($Extract.Trim('/') -split '/' | Where-Object { $_ -ne '' })
    $parent = 0
    $found = -1
    foreach ($part in $parts) {
        $match = -1
        for ($slot = 1; $slot -lt 512; $slot++) {
            $e = $DirBase + $slot * $entrySize
            if ($img[$e] -band 0x80) { continue }
            $p = [int]$img[$e + 22] + ([int]$img[$e + 23] -shl 8)
            if ($p -ne $parent) { continue }
            if ((Decode-Name $e) -eq $part) { $match = $slot; break }
        }
        if ($match -lt 0) { Write-Error "no such path in the image: $Extract"; exit 1 }
        $found = $match
        $parent = $found
    }
    if ($found -lt 0) { Write-Error "no such path in the image: $Extract"; exit 1 }
    $e = $DirBase + $found * $entrySize
    if ($img[$e] -band 0x10) { Write-Error "$Extract is a directory"; exit 1 }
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

$sig = $img[$DirBase + 1]
$version = [int]$img[$DirBase + 0]
if ($version -ne 0 -and $version -ne 2) { Write-Error "unknown filesystem version $version at slot 0 +0"; exit 1 }
$next = [int]$img[$DirBase + 17] + ([int]$img[$DirBase + 18] -shl 8) + ([int]$img[$DirBase + 19] -shl 16)
$cap = [int]$img[$DirBase + 20] + ([int]$img[$DirBase + 21] -shl 8) + ([int]$img[$DirBase + 22] -shl 16)
"slot0: version=$version signature=$('{0:x2}' -f $sig) nextFreeOffset=$next capacity=$cap"

$count = 0
$dirCount = 0
$lastEnd = 0
$extentEnd = 0
$bad = 0
$badBanks = 0
$gaps = 0
$gapBytes = 0
$ro = 0
$hid = 0
$live = @{}
$dirSlots = @{}
for ($slot = 1; $slot -lt 512; $slot++) {
    $e = $DirBase + $slot * $entrySize
    # A tombstone still owns its extent until `compact` repacks it, and delete
    # keeps the entry's offset and size for exactly that reason. nextFreeOffset
    # is the append point, so it must equal the highest end over ALL entries --
    # comparing it with the live ones alone rejects the image `del` leaves when
    # the file deleted was the newest.
    $off = [int]$img[$e + 17] + ([int]$img[$e + 18] -shl 8) + ([int]$img[$e + 19] -shl 16)
    $size = [int]$img[$e + 20] + ([int]$img[$e + 21] -shl 8)
    $flags = [int]$img[$e]
    if ($flags -band 0x80) { continue }              # deleted
    $isDir = ($flags -band 0x10) -ne 0
    if (-not $isDir -and $size -ne 0 -and ($off + $size) -gt $extentEnd) { $extentEnd = $off + $size }
    $name = Decode-Name $e
    if ($name.Length -eq 0) { continue }
    # A live entry's flags hold only the read-only (0x40) and hidden (0x20) bits:
    # anything else is a corrupt byte, and the kernel's kReuDirEntry would hand it
    # to a task.
    if ($flags -band 0x0F) {
        $bad++
        "  ! FLAGS: $name carries unknown flag bits ($('{0:x2}' -f $flags))"
    }
    $parent = [int]$img[$e + 22] + ([int]$img[$e + 23] -shl 8)
    if ($version -eq 0 -and $parent -ne 0) {
        $bad++
        "  ! PARENT: $name has parent $parent in a version 0 image"
    }
    if ($isDir) {
        $dirCount++
        $dirSlots[$slot] = $true
        if ($off -ne 0 -or $size -ne 0) {
            $bad++
            "  ! DIR: $name is a directory with data offset/size $off/$size"
        }
    }
    for ($ri = 24; $ri -lt 32; $ri++) {
        if ($img[$e + $ri] -ne 0) { $bad++; "  ! RESERVED: $name has nonzero byte $ri"; break }
    }
    $live[$slot] = @{ name = $name; parent = $parent; isDir = $isDir }
    if (-not $isDir -and $name -like '*.fnt') {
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
    if (-not $isDir) {
        if ($off -lt $lastEnd) {
            $bad++
            "  ! OVERLAP: $name starts at $off, previous entry ended at $lastEnd"
        } elseif ($off -gt $lastEnd) {
            $gaps++
            $gapBytes += ($off - $lastEnd)
            "  . gap of $($off - $lastEnd) bytes before $name ($lastEnd -> $off)"
        }
        $lastEnd = $off + $size
    }
    "{0,-14} {1,-7} end={2}{3}{4}" -f $name, $(if ($isDir) { "<DIR>" } else { "size=$size" }), $lastEnd, $(if ($isRo) { "  ro" } else { "" }), $(if ($isDir) { "  dir" } else { "" })
}

# parent links: every parent must be root or a live directory; no cycles; names unique per parent
$nameKeys = @{}
foreach ($slot in $live.Keys) {
    $item = $live[$slot]
    $p = $item.parent
    if ($p -ne 0) {
        if (-not $live.ContainsKey($p)) { $bad++; "  ! PARENT: $($item.name) points at missing slot $p" }
        elseif (-not $live[$p].isDir) { $bad++; "  ! PARENT: $($item.name) parent slot $p is not a directory" }
        else {
            $seen = @{}
            $cur = $slot
            while ($cur -ne 0 -and $live.ContainsKey($cur)) {
                if ($seen.ContainsKey($cur)) { $bad++; "  ! CYCLE: parent loop at slot $slot ($($item.name))"; break }
                $seen[$cur] = $true
                $cur = $live[$cur].parent
            }
        }
    }
    $key = "$($item.parent)/$($item.name)"
    if ($nameKeys.ContainsKey($key)) { $bad++; "  ! DUPLICATE: $($item.name) under parent $($item.parent)" }
    $nameKeys[$key] = $slot
}

# path.cfg search-path file: validate syntax and count entries that resolve
$pcSlot = -1
foreach ($slot in $live.Keys) {
    $it = $live[$slot]
    if ($it.parent -eq 0 -and -not $it.isDir -and $it.name -eq 'path.cfg') { $pcSlot = $slot }
}
if ($pcSlot -lt 0) {
    "path.cfg: absent"
} else {
    $pe = $DirBase + $pcSlot * $entrySize
    $pOff = [int]$img[$pe + 17] + ([int]$img[$pe + 18] -shl 8) + ([int]$img[$pe + 19] -shl 16)
    $pSize = [int]$img[$pe + 20] + ([int]$img[$pe + 21] -shl 8)
    $pText = [Text.Encoding]::ASCII.GetString($img, $DataBase + $pOff, $pSize)
    $pcEntries = 0
    $pcResolved = 0
    foreach ($raw in ($pText -split "`r?`n")) {
        $line = $raw.Trim()
        if (-not $line -or $line.StartsWith('#')) { continue }
        $badLine = ($line.Length -gt 31 -or $line.Contains(' ') -or $line.Contains('*') -or $line.Contains('?'))
        $compList = @()
        if (-not $badLine) {
            $body = $line.TrimStart('/')
            if ($body.Length -gt 0) {
                $compList = @($body.Split('/'))
                foreach ($c in $compList) {
                    if ($c.Length -eq 0 -or $c.Length -gt 11 -or $c -eq '.' -or $c -eq '..') { $badLine = $true }
                }
            }
        }
        if ($badLine) {
            $bad++
            "  ! PATHCFG: bad entry '$line'"
            continue
        }
        $pcEntries++
        $parent = 0
        $okRes = $true
        foreach ($c in $compList) {
            $hit = -1
            foreach ($slot in $live.Keys) {
                $it = $live[$slot]
                if ($it.isDir -and $it.parent -eq $parent -and $it.name -eq $c) { $hit = $slot; break }
            }
            if ($hit -lt 0) { $okRes = $false; break }
            $parent = $hit
        }
        if ($okRes) { $pcResolved++ }
    }
    "path.cfg: $pcEntries entries ($pcResolved resolve)"
}

"total entries: $count ($dirCount directories, $ro read-only, $hid hidden)"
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
