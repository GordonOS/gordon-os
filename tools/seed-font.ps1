# seed-font.ps1 - build the GordonOS .fnt files from the source chargen
# ROMs (charsets/pet80col-901640-01.bin + charsets/chargen-901225-01.bin):
#   gordon.fnt  -- OS font (hybrid: PET letterforms + C64 graphics)
#   c64uppr.fnt -- stock C64 uppercase/graphics set (chargen offset $0000)
#   c64low.fnt  -- stock C64 lowercase/uppercase set (chargen offset $0800)
#
# gordon.fnt is the lowercase/uppercase set: lowercase at screencode
# $01-$1A, uppercase at $41-$5A. PET letterforms for text, C64 glyphs
# for graphics so PETSCII graphics chars (e.g. maze CHR$(205/206)) render
# exactly as they did with the C64 chargen.
#
#   lowercase $01-$1A <- PET half 2 $61-$7A
#   uppercase $41-$5A <- PET half 2 $41-$5A
#   $00 <- PET half 2 $40 ('@')
#   $1B-$1F <- PET half 2 $5B-$5F ([ ] etc.)
#   $20-$3F <- PET half 2 (digits/punct)
#   everything else from C64 set 2 (graphics)

$ErrorActionPreference = "Stop"

Set-Location (Split-Path -Parent $PSScriptRoot)

# [IO.File] is not provider-aware, so it is given absolute paths built from the
# script's own location rather than from the current directory.
$root = Split-Path -Parent $PSScriptRoot

$pet = [System.IO.File]::ReadAllBytes((Join-Path $root 'charsets/pet80col-901640-01.bin'))
if ($pet.Length -lt 4096) { Write-Error "PET 80-col ROM too small" }
$c64 = [System.IO.File]::ReadAllBytes((Join-Path $root 'charsets/chargen-901225-01.bin'))
if ($c64.Length -lt 4096) { Write-Error "C64 chargen too small" }

function Copy-Glyph([byte[]]$srcRom, [int]$srcOff, [byte[]]$dst, [int]$dstOff) {
    for ($i = 0; $i -lt 8; $i++) {
        $dst[$dstOff + $i] = $srcRom[$srcOff + $i]
    }
}

$out = New-Object byte[] 2048

# lowercase/uppercase set: PET letters, C64 graphics
# PET ROM half 2 starts at offset 2048.
for ($s = 0; $s -lt 256; $s++) {
    $dst = $s * 8
    if ($s -eq 0x00)                         { Copy-Glyph $pet (2048 + 0x40 * 8) $out $dst }
    elseif ($s -ge 0x01 -and $s -le 0x1A)    { Copy-Glyph $pet (2048 + ($s + 0x60) * 8) $out $dst }
    elseif ($s -ge 0x1B -and $s -le 0x1F)    { Copy-Glyph $pet (2048 + ($s + 0x40) * 8) $out $dst }
    elseif ($s -ge 0x20 -and $s -le 0x3F)    { Copy-Glyph $pet (2048 + $s * 8) $out $dst }
    elseif ($s -ge 0x41 -and $s -le 0x5A)    { Copy-Glyph $pet (2048 + $s * 8) $out $dst }
    else                                     { Copy-Glyph $c64 (2048 + $s * 8) $out $dst }
}

[System.IO.File]::WriteAllBytes((Join-Path $root 'charsets/gordon.fnt'), $out)
Write-Host "Wrote charsets/gordon.fnt (lowercase/uppercase, 2KB)"

# --- stock C64 chargen sets (2KB each, screencode order) ---
#   c64uppr.fnt = uppercase/graphics set (chargen offset $0000)
#   c64low.fnt  = lowercase/uppercase set (chargen offset $0800)
$c64uppr = New-Object byte[] 2048
[Array]::Copy($c64, 0, $c64uppr, 0, 2048)
[System.IO.File]::WriteAllBytes((Join-Path $root 'charsets/c64uppr.fnt'), $c64uppr)

$c64low = New-Object byte[] 2048
[Array]::Copy($c64, 2048, $c64low, 0, 2048)
[System.IO.File]::WriteAllBytes((Join-Path $root 'charsets/c64low.fnt'), $c64low)
Write-Host "Wrote charsets/c64uppr.fnt + c64low.fnt (stock C64 chargen, 2KB each)"

# --- prolog.fnt -- gordon.fnt with the characters the C64 lacks ---------------
# The GordonProlog task installs this font while it runs (it copies the three-byte
# font record, never a file). It differs from gordon.fnt at five codes, each one
# whose gordon.fnt glyph is a duplicate of another code's, so nothing is lost:
#   $60 -- '_' : a bar one row above the bottom (row 6); gordon.fnt has it blank
#   $A0 -- '\' : the mirror of gordon.fnt's '/' at $2F; gordon.fnt has a solid block
#   $74 -- '{' : in the strokes of gordon.fnt's '('; gordon.fnt has $65's glyph
#   $6A -- '}' : in the strokes of gordon.fnt's ')'; gordon.fnt has $67's glyph
#   $DE -- '@' : gordon.fnt's '@' at $00 (the code a string ends at); gordon.fnt has $66's glyph
$prolog = New-Object byte[] 2048
[Array]::Copy($out, 0, $prolog, 0, 2048)

for ($i = 0; $i -lt 8; $i++) {
    $prolog[0x60 * 8 + $i] = 0
    $prolog[0xA0 * 8 + $i] = 0
}
$prolog[0x60 * 8 + 6] = 0xFF                       # the underscore: a bar one row up
for ($i = 0; $i -lt 8; $i++) {                     # the backslash: gordon.fnt's '/',
    #                                                mirrored left to right
    $b = $out[0x2F * 8 + $i]
    $r = 0
    for ($k = 0; $k -lt 8; $k++) {
        if ($b -band (1 -shl $k)) { $r = $r -bor (1 -shl (7 - $k)) }
    }
    $prolog[0xA0 * 8 + $i] = $r                    # the backslash
}
$braceOpen  = 0x0C, 0x10, 0x10, 0x20, 0x10, 0x10, 0x0C, 0x00
$braceClose = 0x30, 0x08, 0x08, 0x04, 0x08, 0x08, 0x30, 0x00
for ($i = 0; $i -lt 8; $i++) {
    $prolog[0x74 * 8 + $i] = $braceOpen[$i]
    $prolog[0x6A * 8 + $i] = $braceClose[$i]
    $prolog[0xDE * 8 + $i] = $out[0x00 * 8 + $i]   # the at sign
}
[System.IO.File]::WriteAllBytes((Join-Path $root 'charsets/prolog.fnt'), $prolog)
Write-Host "Wrote charsets/prolog.fnt (gordon.fnt with _ at `$60, \ at `$A0, { at `$74, } at `$6A and @ at `$DE, 2KB)"
