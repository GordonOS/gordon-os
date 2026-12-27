// ==========================================
//  gen-fixups.asm - stage 2 of fixup generation
// ==========================================
//  GENERATED FILE - do not edit by hand.
//  Source of truth: tools/tasks.json
//  Regenerate:     tools/gen-task-asm.ps1
//
//  Reads the base/shift/check temp assemblies produced by
//  assemble-tasks.asm and emits the final task binaries:
//
//    header + zero-pad to 256 + code body + fixup words + $FFFF
//
//  Fixup rule: every code byte where shift[i] == base[i] + 1 is an
//  absolute high byte, i.e. a relocation site. Offsets are
//  code-body-relative; the loader adds the page delta to each.
//
//    java -cp KickAss.jar kickass.KickAssembler -afo tools/gen-fixups.asm
//
//  Run from the project root, AFTER all three assemble-tasks runs.
// ==========================================

// --- basic - program storage is the REU working file (no pool RAM block); footprint 105/115 -- code 62 + eager gfx/FP + startup-lazy filesys.lib, see tools/check-pool-budget.ps1 ---
.var basicBase     = LoadBinary("../tasks-out/temp/basic.base.bin")
.var basicShift    = LoadBinary("../tasks-out/temp/basic.shift.bin")
.var basicCheck    = LoadBinary("../tasks-out/temp/basic.check.bin")
.var basicNameLen  = basicBase.get(13)
.var basicCodeSize = basicBase.getSize() - 256
.var basicFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < basicBase.getSize(); i++) {
    .if (((basicShift.get(i) & $FF) - (basicBase.get(i) & $FF)) == 1) {
        .eval basicFixups.add(i - 256)
    }
}
.print "basic: " + basicCodeSize + " bytes of code, " + basicFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < basicFixups.size(); f++) {
    .var idx = 256 + basicFixups.get(f)
    .if ((((basicBase.get(idx) & $FF) + 2) & $FF) != (basicCheck.get(idx) & $FF)) {
        .error "basic: fixup verify failed at code offset " + basicFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var basicFi = 0
.for (var i = 256; i < basicBase.getSize(); i++) {
    .if ((basicFi < basicFixups.size()) && (i - 256 == basicFixups.get(basicFi))) {
        .eval basicFi++
    } else {
        .if ((basicBase.get(i) & $FF) != (basicCheck.get(i) & $FF)) {
            .error "basic: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "basic: relocation verification OK"

.segmentdef basicFinal [outBin="../tasks-out/basic.bin"]
.segment basicFinal

// magic byte 1 (+0) is shared.
.fill 2, basicBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + basicNameLen, basicBase.get(2 + i)      // flags..libMask hi..name
    .word basicFixups.size()                          // fixup count (16-bit)
    .word 256 + basicCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + basicNameLen > 255) {
        .error "basic: header overflow"
    }
    .fill 255 - (18 + basicNameLen), 0                // pad up to the version byte
    .byte basicBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill basicCodeSize, basicBase.get(256 + i)         // code body
    .for (var f = 0; f < basicFixups.size(); f++) {
        .word basicFixups.get(f)
    }
    .word $FFFF

// --- maze - re-runnable ---
.var mazeBase     = LoadBinary("../tasks-out/temp/maze.base.bin")
.var mazeShift    = LoadBinary("../tasks-out/temp/maze.shift.bin")
.var mazeCheck    = LoadBinary("../tasks-out/temp/maze.check.bin")
.var mazeNameLen  = mazeBase.get(13)
.var mazeCodeSize = mazeBase.getSize() - 256
.var mazeFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < mazeBase.getSize(); i++) {
    .if (((mazeShift.get(i) & $FF) - (mazeBase.get(i) & $FF)) == 1) {
        .eval mazeFixups.add(i - 256)
    }
}
.print "maze: " + mazeCodeSize + " bytes of code, " + mazeFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < mazeFixups.size(); f++) {
    .var idx = 256 + mazeFixups.get(f)
    .if ((((mazeBase.get(idx) & $FF) + 2) & $FF) != (mazeCheck.get(idx) & $FF)) {
        .error "maze: fixup verify failed at code offset " + mazeFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var mazeFi = 0
.for (var i = 256; i < mazeBase.getSize(); i++) {
    .if ((mazeFi < mazeFixups.size()) && (i - 256 == mazeFixups.get(mazeFi))) {
        .eval mazeFi++
    } else {
        .if ((mazeBase.get(i) & $FF) != (mazeCheck.get(i) & $FF)) {
            .error "maze: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "maze: relocation verification OK"

.segmentdef mazeFinal [outBin="../tasks-out/maze.bin"]
.segment mazeFinal

// magic byte 1 (+0) is shared.
.fill 2, mazeBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + mazeNameLen, mazeBase.get(2 + i)      // flags..libMask hi..name
    .word mazeFixups.size()                          // fixup count (16-bit)
    .word 256 + mazeCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + mazeNameLen > 255) {
        .error "maze: header overflow"
    }
    .fill 255 - (18 + mazeNameLen), 0                // pad up to the version byte
    .byte mazeBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill mazeCodeSize, mazeBase.get(256 + i)         // code body
    .for (var f = 0; f < mazeFixups.size(); f++) {
        .word mazeFixups.get(f)
    }
    .word $FFFF

// --- clock ---
.var clockBase     = LoadBinary("../tasks-out/temp/clock.base.bin")
.var clockShift    = LoadBinary("../tasks-out/temp/clock.shift.bin")
.var clockCheck    = LoadBinary("../tasks-out/temp/clock.check.bin")
.var clockNameLen  = clockBase.get(13)
.var clockCodeSize = clockBase.getSize() - 256
.var clockFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < clockBase.getSize(); i++) {
    .if (((clockShift.get(i) & $FF) - (clockBase.get(i) & $FF)) == 1) {
        .eval clockFixups.add(i - 256)
    }
}
.print "clock: " + clockCodeSize + " bytes of code, " + clockFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < clockFixups.size(); f++) {
    .var idx = 256 + clockFixups.get(f)
    .if ((((clockBase.get(idx) & $FF) + 2) & $FF) != (clockCheck.get(idx) & $FF)) {
        .error "clock: fixup verify failed at code offset " + clockFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var clockFi = 0
.for (var i = 256; i < clockBase.getSize(); i++) {
    .if ((clockFi < clockFixups.size()) && (i - 256 == clockFixups.get(clockFi))) {
        .eval clockFi++
    } else {
        .if ((clockBase.get(i) & $FF) != (clockCheck.get(i) & $FF)) {
            .error "clock: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "clock: relocation verification OK"

.segmentdef clockFinal [outBin="../tasks-out/clock.bin"]
.segment clockFinal

// magic byte 1 (+0) is shared.
.fill 2, clockBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + clockNameLen, clockBase.get(2 + i)      // flags..libMask hi..name
    .word clockFixups.size()                          // fixup count (16-bit)
    .word 256 + clockCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + clockNameLen > 255) {
        .error "clock: header overflow"
    }
    .fill 255 - (18 + clockNameLen), 0                // pad up to the version byte
    .byte clockBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill clockCodeSize, clockBase.get(256 + i)         // code body
    .for (var f = 0; f < clockFixups.size(); f++) {
        .word clockFixups.get(f)
    }
    .word $FFFF

// --- gfxdemo - declares gfx.lib ---
.var gfxdemoBase     = LoadBinary("../tasks-out/temp/gfxdemo.base.bin")
.var gfxdemoShift    = LoadBinary("../tasks-out/temp/gfxdemo.shift.bin")
.var gfxdemoCheck    = LoadBinary("../tasks-out/temp/gfxdemo.check.bin")
.var gfxdemoNameLen  = gfxdemoBase.get(13)
.var gfxdemoCodeSize = gfxdemoBase.getSize() - 256
.var gfxdemoFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < gfxdemoBase.getSize(); i++) {
    .if (((gfxdemoShift.get(i) & $FF) - (gfxdemoBase.get(i) & $FF)) == 1) {
        .eval gfxdemoFixups.add(i - 256)
    }
}
.print "gfxdemo: " + gfxdemoCodeSize + " bytes of code, " + gfxdemoFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < gfxdemoFixups.size(); f++) {
    .var idx = 256 + gfxdemoFixups.get(f)
    .if ((((gfxdemoBase.get(idx) & $FF) + 2) & $FF) != (gfxdemoCheck.get(idx) & $FF)) {
        .error "gfxdemo: fixup verify failed at code offset " + gfxdemoFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var gfxdemoFi = 0
.for (var i = 256; i < gfxdemoBase.getSize(); i++) {
    .if ((gfxdemoFi < gfxdemoFixups.size()) && (i - 256 == gfxdemoFixups.get(gfxdemoFi))) {
        .eval gfxdemoFi++
    } else {
        .if ((gfxdemoBase.get(i) & $FF) != (gfxdemoCheck.get(i) & $FF)) {
            .error "gfxdemo: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "gfxdemo: relocation verification OK"

.segmentdef gfxdemoFinal [outBin="../tasks-out/gfxdemo.bin"]
.segment gfxdemoFinal

// magic byte 1 (+0) is shared.
.fill 2, gfxdemoBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + gfxdemoNameLen, gfxdemoBase.get(2 + i)      // flags..libMask hi..name
    .word gfxdemoFixups.size()                          // fixup count (16-bit)
    .word 256 + gfxdemoCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + gfxdemoNameLen > 255) {
        .error "gfxdemo: header overflow"
    }
    .fill 255 - (18 + gfxdemoNameLen), 0                // pad up to the version byte
    .byte gfxdemoBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill gfxdemoCodeSize, gfxdemoBase.get(256 + i)         // code body
    .for (var f = 0; f < gfxdemoFixups.size(); f++) {
        .word gfxdemoFixups.get(f)
    }
    .word $FFFF

// --- hnydemo - multicolour holiday tree; declares gfx.lib ---
.var hnydemoBase     = LoadBinary("../tasks-out/temp/hnydemo.base.bin")
.var hnydemoShift    = LoadBinary("../tasks-out/temp/hnydemo.shift.bin")
.var hnydemoCheck    = LoadBinary("../tasks-out/temp/hnydemo.check.bin")
.var hnydemoNameLen  = hnydemoBase.get(13)
.var hnydemoCodeSize = hnydemoBase.getSize() - 256
.var hnydemoFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < hnydemoBase.getSize(); i++) {
    .if (((hnydemoShift.get(i) & $FF) - (hnydemoBase.get(i) & $FF)) == 1) {
        .eval hnydemoFixups.add(i - 256)
    }
}
.print "hnydemo: " + hnydemoCodeSize + " bytes of code, " + hnydemoFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < hnydemoFixups.size(); f++) {
    .var idx = 256 + hnydemoFixups.get(f)
    .if ((((hnydemoBase.get(idx) & $FF) + 2) & $FF) != (hnydemoCheck.get(idx) & $FF)) {
        .error "hnydemo: fixup verify failed at code offset " + hnydemoFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var hnydemoFi = 0
.for (var i = 256; i < hnydemoBase.getSize(); i++) {
    .if ((hnydemoFi < hnydemoFixups.size()) && (i - 256 == hnydemoFixups.get(hnydemoFi))) {
        .eval hnydemoFi++
    } else {
        .if ((hnydemoBase.get(i) & $FF) != (hnydemoCheck.get(i) & $FF)) {
            .error "hnydemo: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "hnydemo: relocation verification OK"

.segmentdef hnydemoFinal [outBin="../tasks-out/hnydemo.bin"]
.segment hnydemoFinal

// magic byte 1 (+0) is shared.
.fill 2, hnydemoBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + hnydemoNameLen, hnydemoBase.get(2 + i)      // flags..libMask hi..name
    .word hnydemoFixups.size()                          // fixup count (16-bit)
    .word 256 + hnydemoCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + hnydemoNameLen > 255) {
        .error "hnydemo: header overflow"
    }
    .fill 255 - (18 + hnydemoNameLen), 0                // pad up to the version byte
    .byte hnydemoBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill hnydemoCodeSize, hnydemoBase.get(256 + i)         // code body
    .for (var f = 0; f < hnydemoFixups.size(); f++) {
        .word hnydemoFixups.get(f)
    }
    .word $FFFF

// --- bchdemo - the published playhead drawn: cpcts04's four voices as a 5-bar roll (one column an eighth from SID_POS_TICK) with the bar from sidMeasure; gfx.lib + sid.lib ---
.var bchdemoBase     = LoadBinary("../tasks-out/temp/bchdemo.base.bin")
.var bchdemoShift    = LoadBinary("../tasks-out/temp/bchdemo.shift.bin")
.var bchdemoCheck    = LoadBinary("../tasks-out/temp/bchdemo.check.bin")
.var bchdemoNameLen  = bchdemoBase.get(13)
.var bchdemoCodeSize = bchdemoBase.getSize() - 256
.var bchdemoFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < bchdemoBase.getSize(); i++) {
    .if (((bchdemoShift.get(i) & $FF) - (bchdemoBase.get(i) & $FF)) == 1) {
        .eval bchdemoFixups.add(i - 256)
    }
}
.print "bchdemo: " + bchdemoCodeSize + " bytes of code, " + bchdemoFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < bchdemoFixups.size(); f++) {
    .var idx = 256 + bchdemoFixups.get(f)
    .if ((((bchdemoBase.get(idx) & $FF) + 2) & $FF) != (bchdemoCheck.get(idx) & $FF)) {
        .error "bchdemo: fixup verify failed at code offset " + bchdemoFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var bchdemoFi = 0
.for (var i = 256; i < bchdemoBase.getSize(); i++) {
    .if ((bchdemoFi < bchdemoFixups.size()) && (i - 256 == bchdemoFixups.get(bchdemoFi))) {
        .eval bchdemoFi++
    } else {
        .if ((bchdemoBase.get(i) & $FF) != (bchdemoCheck.get(i) & $FF)) {
            .error "bchdemo: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "bchdemo: relocation verification OK"

.segmentdef bchdemoFinal [outBin="../tasks-out/bchdemo.bin"]
.segment bchdemoFinal

// magic byte 1 (+0) is shared.
.fill 2, bchdemoBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + bchdemoNameLen, bchdemoBase.get(2 + i)      // flags..libMask hi..name
    .word bchdemoFixups.size()                          // fixup count (16-bit)
    .word 256 + bchdemoCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + bchdemoNameLen > 255) {
        .error "bchdemo: header overflow"
    }
    .fill 255 - (18 + bchdemoNameLen), 0                // pad up to the version byte
    .byte bchdemoBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill bchdemoCodeSize, bchdemoBase.get(256 + i)         // code body
    .for (var f = 0; f < bchdemoFixups.size(); f++) {
        .word bchdemoFixups.get(f)
    }
    .word $FFFF

// --- fpdemo - declares fp.lib ---
.var fpdemoBase     = LoadBinary("../tasks-out/temp/fpdemo.base.bin")
.var fpdemoShift    = LoadBinary("../tasks-out/temp/fpdemo.shift.bin")
.var fpdemoCheck    = LoadBinary("../tasks-out/temp/fpdemo.check.bin")
.var fpdemoNameLen  = fpdemoBase.get(13)
.var fpdemoCodeSize = fpdemoBase.getSize() - 256
.var fpdemoFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < fpdemoBase.getSize(); i++) {
    .if (((fpdemoShift.get(i) & $FF) - (fpdemoBase.get(i) & $FF)) == 1) {
        .eval fpdemoFixups.add(i - 256)
    }
}
.print "fpdemo: " + fpdemoCodeSize + " bytes of code, " + fpdemoFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < fpdemoFixups.size(); f++) {
    .var idx = 256 + fpdemoFixups.get(f)
    .if ((((fpdemoBase.get(idx) & $FF) + 2) & $FF) != (fpdemoCheck.get(idx) & $FF)) {
        .error "fpdemo: fixup verify failed at code offset " + fpdemoFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var fpdemoFi = 0
.for (var i = 256; i < fpdemoBase.getSize(); i++) {
    .if ((fpdemoFi < fpdemoFixups.size()) && (i - 256 == fpdemoFixups.get(fpdemoFi))) {
        .eval fpdemoFi++
    } else {
        .if ((fpdemoBase.get(i) & $FF) != (fpdemoCheck.get(i) & $FF)) {
            .error "fpdemo: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "fpdemo: relocation verification OK"

.segmentdef fpdemoFinal [outBin="../tasks-out/fpdemo.bin"]
.segment fpdemoFinal

// magic byte 1 (+0) is shared.
.fill 2, fpdemoBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + fpdemoNameLen, fpdemoBase.get(2 + i)      // flags..libMask hi..name
    .word fpdemoFixups.size()                          // fixup count (16-bit)
    .word 256 + fpdemoCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + fpdemoNameLen > 255) {
        .error "fpdemo: header overflow"
    }
    .fill 255 - (18 + fpdemoNameLen), 0                // pad up to the version byte
    .byte fpdemoBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill fpdemoCodeSize, fpdemoBase.get(256 + i)         // code body
    .for (var f = 0; f < fpdemoFixups.size(); f++) {
        .word fpdemoFixups.get(f)
    }
    .word $FFFF

// --- spirog - integer spirograph; takes args R r d col ---
.var spirogBase     = LoadBinary("../tasks-out/temp/spirog.base.bin")
.var spirogShift    = LoadBinary("../tasks-out/temp/spirog.shift.bin")
.var spirogCheck    = LoadBinary("../tasks-out/temp/spirog.check.bin")
.var spirogNameLen  = spirogBase.get(13)
.var spirogCodeSize = spirogBase.getSize() - 256
.var spirogFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < spirogBase.getSize(); i++) {
    .if (((spirogShift.get(i) & $FF) - (spirogBase.get(i) & $FF)) == 1) {
        .eval spirogFixups.add(i - 256)
    }
}
.print "spirog: " + spirogCodeSize + " bytes of code, " + spirogFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < spirogFixups.size(); f++) {
    .var idx = 256 + spirogFixups.get(f)
    .if ((((spirogBase.get(idx) & $FF) + 2) & $FF) != (spirogCheck.get(idx) & $FF)) {
        .error "spirog: fixup verify failed at code offset " + spirogFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var spirogFi = 0
.for (var i = 256; i < spirogBase.getSize(); i++) {
    .if ((spirogFi < spirogFixups.size()) && (i - 256 == spirogFixups.get(spirogFi))) {
        .eval spirogFi++
    } else {
        .if ((spirogBase.get(i) & $FF) != (spirogCheck.get(i) & $FF)) {
            .error "spirog: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "spirog: relocation verification OK"

.segmentdef spirogFinal [outBin="../tasks-out/spirog.bin"]
.segment spirogFinal

// magic byte 1 (+0) is shared.
.fill 2, spirogBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + spirogNameLen, spirogBase.get(2 + i)      // flags..libMask hi..name
    .word spirogFixups.size()                          // fixup count (16-bit)
    .word 256 + spirogCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + spirogNameLen > 255) {
        .error "spirog: header overflow"
    }
    .fill 255 - (18 + spirogNameLen), 0                // pad up to the version byte
    .byte spirogBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill spirogCodeSize, spirogBase.get(256 + i)         // code body
    .for (var f = 0; f < spirogFixups.size(); f++) {
        .word spirogFixups.get(f)
    }
    .word $FFFF

// --- ticker - B2 demo: a text ticker in the fine X scroll ---
.var tickerBase     = LoadBinary("../tasks-out/temp/ticker.base.bin")
.var tickerShift    = LoadBinary("../tasks-out/temp/ticker.shift.bin")
.var tickerCheck    = LoadBinary("../tasks-out/temp/ticker.check.bin")
.var tickerNameLen  = tickerBase.get(13)
.var tickerCodeSize = tickerBase.getSize() - 256
.var tickerFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < tickerBase.getSize(); i++) {
    .if (((tickerShift.get(i) & $FF) - (tickerBase.get(i) & $FF)) == 1) {
        .eval tickerFixups.add(i - 256)
    }
}
.print "ticker: " + tickerCodeSize + " bytes of code, " + tickerFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < tickerFixups.size(); f++) {
    .var idx = 256 + tickerFixups.get(f)
    .if ((((tickerBase.get(idx) & $FF) + 2) & $FF) != (tickerCheck.get(idx) & $FF)) {
        .error "ticker: fixup verify failed at code offset " + tickerFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var tickerFi = 0
.for (var i = 256; i < tickerBase.getSize(); i++) {
    .if ((tickerFi < tickerFixups.size()) && (i - 256 == tickerFixups.get(tickerFi))) {
        .eval tickerFi++
    } else {
        .if ((tickerBase.get(i) & $FF) != (tickerCheck.get(i) & $FF)) {
            .error "ticker: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "ticker: relocation verification OK"

.segmentdef tickerFinal [outBin="../tasks-out/ticker.bin"]
.segment tickerFinal

// magic byte 1 (+0) is shared.
.fill 2, tickerBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + tickerNameLen, tickerBase.get(2 + i)      // flags..libMask hi..name
    .word tickerFixups.size()                          // fixup count (16-bit)
    .word 256 + tickerCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + tickerNameLen > 255) {
        .error "ticker: header overflow"
    }
    .fill 255 - (18 + tickerNameLen), 0                // pad up to the version byte
    .byte tickerBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill tickerCodeSize, tickerBase.get(256 + i)         // code body
    .for (var f = 0; f < tickerFixups.size(); f++) {
        .word tickerFixups.get(f)
    }
    .word $FFFF

// --- pan - B2 demo: pans the 640-wide pan.wid; declares filesys.lib ---
.var panBase     = LoadBinary("../tasks-out/temp/pan.base.bin")
.var panShift    = LoadBinary("../tasks-out/temp/pan.shift.bin")
.var panCheck    = LoadBinary("../tasks-out/temp/pan.check.bin")
.var panNameLen  = panBase.get(13)
.var panCodeSize = panBase.getSize() - 256
.var panFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < panBase.getSize(); i++) {
    .if (((panShift.get(i) & $FF) - (panBase.get(i) & $FF)) == 1) {
        .eval panFixups.add(i - 256)
    }
}
.print "pan: " + panCodeSize + " bytes of code, " + panFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < panFixups.size(); f++) {
    .var idx = 256 + panFixups.get(f)
    .if ((((panBase.get(idx) & $FF) + 2) & $FF) != (panCheck.get(idx) & $FF)) {
        .error "pan: fixup verify failed at code offset " + panFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var panFi = 0
.for (var i = 256; i < panBase.getSize(); i++) {
    .if ((panFi < panFixups.size()) && (i - 256 == panFixups.get(panFi))) {
        .eval panFi++
    } else {
        .if ((panBase.get(i) & $FF) != (panCheck.get(i) & $FF)) {
            .error "pan: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "pan: relocation verification OK"

.segmentdef panFinal [outBin="../tasks-out/pan.bin"]
.segment panFinal

// magic byte 1 (+0) is shared.
.fill 2, panBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + panNameLen, panBase.get(2 + i)      // flags..libMask hi..name
    .word panFixups.size()                          // fixup count (16-bit)
    .word 256 + panCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + panNameLen > 255) {
        .error "pan: header overflow"
    }
    .fill 255 - (18 + panNameLen), 0                // pad up to the version byte
    .byte panBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill panCodeSize, panBase.get(256 + i)         // code body
    .for (var f = 0; f < panFixups.size(); f++) {
        .word panFixups.get(f)
    }
    .word $FFFF

// --- bars - V2 demo: colour bars from raster splits ---
.var barsBase     = LoadBinary("../tasks-out/temp/bars.base.bin")
.var barsShift    = LoadBinary("../tasks-out/temp/bars.shift.bin")
.var barsCheck    = LoadBinary("../tasks-out/temp/bars.check.bin")
.var barsNameLen  = barsBase.get(13)
.var barsCodeSize = barsBase.getSize() - 256
.var barsFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < barsBase.getSize(); i++) {
    .if (((barsShift.get(i) & $FF) - (barsBase.get(i) & $FF)) == 1) {
        .eval barsFixups.add(i - 256)
    }
}
.print "bars: " + barsCodeSize + " bytes of code, " + barsFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < barsFixups.size(); f++) {
    .var idx = 256 + barsFixups.get(f)
    .if ((((barsBase.get(idx) & $FF) + 2) & $FF) != (barsCheck.get(idx) & $FF)) {
        .error "bars: fixup verify failed at code offset " + barsFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var barsFi = 0
.for (var i = 256; i < barsBase.getSize(); i++) {
    .if ((barsFi < barsFixups.size()) && (i - 256 == barsFixups.get(barsFi))) {
        .eval barsFi++
    } else {
        .if ((barsBase.get(i) & $FF) != (barsCheck.get(i) & $FF)) {
            .error "bars: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "bars: relocation verification OK"

.segmentdef barsFinal [outBin="../tasks-out/bars.bin"]
.segment barsFinal

// magic byte 1 (+0) is shared.
.fill 2, barsBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + barsNameLen, barsBase.get(2 + i)      // flags..libMask hi..name
    .word barsFixups.size()                          // fixup count (16-bit)
    .word 256 + barsCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + barsNameLen > 255) {
        .error "bars: header overflow"
    }
    .fill 255 - (18 + barsNameLen), 0                // pad up to the version byte
    .byte barsBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill barsCodeSize, barsBase.get(256 + i)         // code body
    .for (var f = 0; f < barsFixups.size(); f++) {
        .word barsFixups.get(f)
    }
    .word $FFFF

// --- shell - reentrant; boot loads this first ---
.var shellBase     = LoadBinary("../tasks-out/temp/shell.base.bin")
.var shellShift    = LoadBinary("../tasks-out/temp/shell.shift.bin")
.var shellCheck    = LoadBinary("../tasks-out/temp/shell.check.bin")
.var shellNameLen  = shellBase.get(13)
.var shellCodeSize = shellBase.getSize() - 256
.var shellFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < shellBase.getSize(); i++) {
    .if (((shellShift.get(i) & $FF) - (shellBase.get(i) & $FF)) == 1) {
        .eval shellFixups.add(i - 256)
    }
}
.print "shell: " + shellCodeSize + " bytes of code, " + shellFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < shellFixups.size(); f++) {
    .var idx = 256 + shellFixups.get(f)
    .if ((((shellBase.get(idx) & $FF) + 2) & $FF) != (shellCheck.get(idx) & $FF)) {
        .error "shell: fixup verify failed at code offset " + shellFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var shellFi = 0
.for (var i = 256; i < shellBase.getSize(); i++) {
    .if ((shellFi < shellFixups.size()) && (i - 256 == shellFixups.get(shellFi))) {
        .eval shellFi++
    } else {
        .if ((shellBase.get(i) & $FF) != (shellCheck.get(i) & $FF)) {
            .error "shell: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "shell: relocation verification OK"

.segmentdef shellFinal [outBin="../tasks-out/shell.bin"]
.segment shellFinal

// magic byte 1 (+0) is shared.
.fill 2, shellBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + shellNameLen, shellBase.get(2 + i)      // flags..libMask hi..name
    .word shellFixups.size()                          // fixup count (16-bit)
    .word 256 + shellCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + shellNameLen > 255) {
        .error "shell: header overflow"
    }
    .fill 255 - (18 + shellNameLen), 0                // pad up to the version byte
    .byte shellBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill shellCodeSize, shellBase.get(256 + i)         // code body
    .for (var f = 0; f < shellFixups.size(); f++) {
        .word shellFixups.get(f)
    }
    .word $FFFF

// --- ps - declares string.lib ---
.var psBase     = LoadBinary("../tasks-out/temp/ps.base.bin")
.var psShift    = LoadBinary("../tasks-out/temp/ps.shift.bin")
.var psCheck    = LoadBinary("../tasks-out/temp/ps.check.bin")
.var psNameLen  = psBase.get(13)
.var psCodeSize = psBase.getSize() - 256
.var psFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < psBase.getSize(); i++) {
    .if (((psShift.get(i) & $FF) - (psBase.get(i) & $FF)) == 1) {
        .eval psFixups.add(i - 256)
    }
}
.print "ps: " + psCodeSize + " bytes of code, " + psFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < psFixups.size(); f++) {
    .var idx = 256 + psFixups.get(f)
    .if ((((psBase.get(idx) & $FF) + 2) & $FF) != (psCheck.get(idx) & $FF)) {
        .error "ps: fixup verify failed at code offset " + psFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var psFi = 0
.for (var i = 256; i < psBase.getSize(); i++) {
    .if ((psFi < psFixups.size()) && (i - 256 == psFixups.get(psFi))) {
        .eval psFi++
    } else {
        .if ((psBase.get(i) & $FF) != (psCheck.get(i) & $FF)) {
            .error "ps: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "ps: relocation verification OK"

.segmentdef psFinal [outBin="../tasks-out/ps.bin"]
.segment psFinal

// magic byte 1 (+0) is shared.
.fill 2, psBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + psNameLen, psBase.get(2 + i)      // flags..libMask hi..name
    .word psFixups.size()                          // fixup count (16-bit)
    .word 256 + psCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + psNameLen > 255) {
        .error "ps: header overflow"
    }
    .fill 255 - (18 + psNameLen), 0                // pad up to the version byte
    .byte psBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill psCodeSize, psBase.get(256 + i)         // code body
    .for (var f = 0; f < psFixups.size(); f++) {
        .word psFixups.get(f)
    }
    .word $FFFF

// --- fsinfo - filesystem summary (moved out of the shell) ---
.var fsinfoBase     = LoadBinary("../tasks-out/temp/fsinfo.base.bin")
.var fsinfoShift    = LoadBinary("../tasks-out/temp/fsinfo.shift.bin")
.var fsinfoCheck    = LoadBinary("../tasks-out/temp/fsinfo.check.bin")
.var fsinfoNameLen  = fsinfoBase.get(13)
.var fsinfoCodeSize = fsinfoBase.getSize() - 256
.var fsinfoFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < fsinfoBase.getSize(); i++) {
    .if (((fsinfoShift.get(i) & $FF) - (fsinfoBase.get(i) & $FF)) == 1) {
        .eval fsinfoFixups.add(i - 256)
    }
}
.print "fsinfo: " + fsinfoCodeSize + " bytes of code, " + fsinfoFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < fsinfoFixups.size(); f++) {
    .var idx = 256 + fsinfoFixups.get(f)
    .if ((((fsinfoBase.get(idx) & $FF) + 2) & $FF) != (fsinfoCheck.get(idx) & $FF)) {
        .error "fsinfo: fixup verify failed at code offset " + fsinfoFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var fsinfoFi = 0
.for (var i = 256; i < fsinfoBase.getSize(); i++) {
    .if ((fsinfoFi < fsinfoFixups.size()) && (i - 256 == fsinfoFixups.get(fsinfoFi))) {
        .eval fsinfoFi++
    } else {
        .if ((fsinfoBase.get(i) & $FF) != (fsinfoCheck.get(i) & $FF)) {
            .error "fsinfo: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "fsinfo: relocation verification OK"

.segmentdef fsinfoFinal [outBin="../tasks-out/fsinfo.bin"]
.segment fsinfoFinal

// magic byte 1 (+0) is shared.
.fill 2, fsinfoBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + fsinfoNameLen, fsinfoBase.get(2 + i)      // flags..libMask hi..name
    .word fsinfoFixups.size()                          // fixup count (16-bit)
    .word 256 + fsinfoCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + fsinfoNameLen > 255) {
        .error "fsinfo: header overflow"
    }
    .fill 255 - (18 + fsinfoNameLen), 0                // pad up to the version byte
    .byte fsinfoBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill fsinfoCodeSize, fsinfoBase.get(256 + i)         // code body
    .for (var f = 0; f < fsinfoFixups.size(); f++) {
        .word fsinfoFixups.get(f)
    }
    .word $FFFF

// --- pool - pool map listing (moved out of the shell) ---
.var poolBase     = LoadBinary("../tasks-out/temp/pool.base.bin")
.var poolShift    = LoadBinary("../tasks-out/temp/pool.shift.bin")
.var poolCheck    = LoadBinary("../tasks-out/temp/pool.check.bin")
.var poolNameLen  = poolBase.get(13)
.var poolCodeSize = poolBase.getSize() - 256
.var poolFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < poolBase.getSize(); i++) {
    .if (((poolShift.get(i) & $FF) - (poolBase.get(i) & $FF)) == 1) {
        .eval poolFixups.add(i - 256)
    }
}
.print "pool: " + poolCodeSize + " bytes of code, " + poolFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < poolFixups.size(); f++) {
    .var idx = 256 + poolFixups.get(f)
    .if ((((poolBase.get(idx) & $FF) + 2) & $FF) != (poolCheck.get(idx) & $FF)) {
        .error "pool: fixup verify failed at code offset " + poolFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var poolFi = 0
.for (var i = 256; i < poolBase.getSize(); i++) {
    .if ((poolFi < poolFixups.size()) && (i - 256 == poolFixups.get(poolFi))) {
        .eval poolFi++
    } else {
        .if ((poolBase.get(i) & $FF) != (poolCheck.get(i) & $FF)) {
            .error "pool: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "pool: relocation verification OK"

.segmentdef poolFinal [outBin="../tasks-out/pool.bin"]
.segment poolFinal

// magic byte 1 (+0) is shared.
.fill 2, poolBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + poolNameLen, poolBase.get(2 + i)      // flags..libMask hi..name
    .word poolFixups.size()                          // fixup count (16-bit)
    .word 256 + poolCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + poolNameLen > 255) {
        .error "pool: header overflow"
    }
    .fill 255 - (18 + poolNameLen), 0                // pad up to the version byte
    .byte poolBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill poolCodeSize, poolBase.get(256 + i)         // code body
    .for (var f = 0; f < poolFixups.size(); f++) {
        .word poolFixups.get(f)
    }
    .word $FFFF

// --- dir ---
.var dirBase     = LoadBinary("../tasks-out/temp/dir.base.bin")
.var dirShift    = LoadBinary("../tasks-out/temp/dir.shift.bin")
.var dirCheck    = LoadBinary("../tasks-out/temp/dir.check.bin")
.var dirNameLen  = dirBase.get(13)
.var dirCodeSize = dirBase.getSize() - 256
.var dirFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < dirBase.getSize(); i++) {
    .if (((dirShift.get(i) & $FF) - (dirBase.get(i) & $FF)) == 1) {
        .eval dirFixups.add(i - 256)
    }
}
.print "dir: " + dirCodeSize + " bytes of code, " + dirFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < dirFixups.size(); f++) {
    .var idx = 256 + dirFixups.get(f)
    .if ((((dirBase.get(idx) & $FF) + 2) & $FF) != (dirCheck.get(idx) & $FF)) {
        .error "dir: fixup verify failed at code offset " + dirFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var dirFi = 0
.for (var i = 256; i < dirBase.getSize(); i++) {
    .if ((dirFi < dirFixups.size()) && (i - 256 == dirFixups.get(dirFi))) {
        .eval dirFi++
    } else {
        .if ((dirBase.get(i) & $FF) != (dirCheck.get(i) & $FF)) {
            .error "dir: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "dir: relocation verification OK"

.segmentdef dirFinal [outBin="../tasks-out/dir.bin"]
.segment dirFinal

// magic byte 1 (+0) is shared.
.fill 2, dirBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + dirNameLen, dirBase.get(2 + i)      // flags..libMask hi..name
    .word dirFixups.size()                          // fixup count (16-bit)
    .word 256 + dirCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + dirNameLen > 255) {
        .error "dir: header overflow"
    }
    .fill 255 - (18 + dirNameLen), 0                // pad up to the version byte
    .byte dirBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill dirCodeSize, dirBase.get(256 + i)         // code body
    .for (var f = 0; f < dirFixups.size(); f++) {
        .word dirFixups.get(f)
    }
    .word $FFFF

// --- time ---
.var timeBase     = LoadBinary("../tasks-out/temp/time.base.bin")
.var timeShift    = LoadBinary("../tasks-out/temp/time.shift.bin")
.var timeCheck    = LoadBinary("../tasks-out/temp/time.check.bin")
.var timeNameLen  = timeBase.get(13)
.var timeCodeSize = timeBase.getSize() - 256
.var timeFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < timeBase.getSize(); i++) {
    .if (((timeShift.get(i) & $FF) - (timeBase.get(i) & $FF)) == 1) {
        .eval timeFixups.add(i - 256)
    }
}
.print "time: " + timeCodeSize + " bytes of code, " + timeFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < timeFixups.size(); f++) {
    .var idx = 256 + timeFixups.get(f)
    .if ((((timeBase.get(idx) & $FF) + 2) & $FF) != (timeCheck.get(idx) & $FF)) {
        .error "time: fixup verify failed at code offset " + timeFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var timeFi = 0
.for (var i = 256; i < timeBase.getSize(); i++) {
    .if ((timeFi < timeFixups.size()) && (i - 256 == timeFixups.get(timeFi))) {
        .eval timeFi++
    } else {
        .if ((timeBase.get(i) & $FF) != (timeCheck.get(i) & $FF)) {
            .error "time: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "time: relocation verification OK"

.segmentdef timeFinal [outBin="../tasks-out/time.bin"]
.segment timeFinal

// magic byte 1 (+0) is shared.
.fill 2, timeBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + timeNameLen, timeBase.get(2 + i)      // flags..libMask hi..name
    .word timeFixups.size()                          // fixup count (16-bit)
    .word 256 + timeCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + timeNameLen > 255) {
        .error "time: header overflow"
    }
    .fill 255 - (18 + timeNameLen), 0                // pad up to the version byte
    .byte timeBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill timeCodeSize, timeBase.get(256 + i)         // code body
    .for (var f = 0; f < timeFixups.size(); f++) {
        .word timeFixups.get(f)
    }
    .word $FFFF

// --- kill ---
.var killBase     = LoadBinary("../tasks-out/temp/kill.base.bin")
.var killShift    = LoadBinary("../tasks-out/temp/kill.shift.bin")
.var killCheck    = LoadBinary("../tasks-out/temp/kill.check.bin")
.var killNameLen  = killBase.get(13)
.var killCodeSize = killBase.getSize() - 256
.var killFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < killBase.getSize(); i++) {
    .if (((killShift.get(i) & $FF) - (killBase.get(i) & $FF)) == 1) {
        .eval killFixups.add(i - 256)
    }
}
.print "kill: " + killCodeSize + " bytes of code, " + killFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < killFixups.size(); f++) {
    .var idx = 256 + killFixups.get(f)
    .if ((((killBase.get(idx) & $FF) + 2) & $FF) != (killCheck.get(idx) & $FF)) {
        .error "kill: fixup verify failed at code offset " + killFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var killFi = 0
.for (var i = 256; i < killBase.getSize(); i++) {
    .if ((killFi < killFixups.size()) && (i - 256 == killFixups.get(killFi))) {
        .eval killFi++
    } else {
        .if ((killBase.get(i) & $FF) != (killCheck.get(i) & $FF)) {
            .error "kill: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "kill: relocation verification OK"

.segmentdef killFinal [outBin="../tasks-out/kill.bin"]
.segment killFinal

// magic byte 1 (+0) is shared.
.fill 2, killBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + killNameLen, killBase.get(2 + i)      // flags..libMask hi..name
    .word killFixups.size()                          // fixup count (16-bit)
    .word 256 + killCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + killNameLen > 255) {
        .error "kill: header overflow"
    }
    .fill 255 - (18 + killNameLen), 0                // pad up to the version byte
    .byte killBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill killCodeSize, killBase.get(256 + i)         // code body
    .for (var f = 0; f < killFixups.size(); f++) {
        .word killFixups.get(f)
    }
    .word $FFFF

// --- pause ---
.var pauseBase     = LoadBinary("../tasks-out/temp/pause.base.bin")
.var pauseShift    = LoadBinary("../tasks-out/temp/pause.shift.bin")
.var pauseCheck    = LoadBinary("../tasks-out/temp/pause.check.bin")
.var pauseNameLen  = pauseBase.get(13)
.var pauseCodeSize = pauseBase.getSize() - 256
.var pauseFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < pauseBase.getSize(); i++) {
    .if (((pauseShift.get(i) & $FF) - (pauseBase.get(i) & $FF)) == 1) {
        .eval pauseFixups.add(i - 256)
    }
}
.print "pause: " + pauseCodeSize + " bytes of code, " + pauseFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < pauseFixups.size(); f++) {
    .var idx = 256 + pauseFixups.get(f)
    .if ((((pauseBase.get(idx) & $FF) + 2) & $FF) != (pauseCheck.get(idx) & $FF)) {
        .error "pause: fixup verify failed at code offset " + pauseFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var pauseFi = 0
.for (var i = 256; i < pauseBase.getSize(); i++) {
    .if ((pauseFi < pauseFixups.size()) && (i - 256 == pauseFixups.get(pauseFi))) {
        .eval pauseFi++
    } else {
        .if ((pauseBase.get(i) & $FF) != (pauseCheck.get(i) & $FF)) {
            .error "pause: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "pause: relocation verification OK"

.segmentdef pauseFinal [outBin="../tasks-out/pause.bin"]
.segment pauseFinal

// magic byte 1 (+0) is shared.
.fill 2, pauseBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + pauseNameLen, pauseBase.get(2 + i)      // flags..libMask hi..name
    .word pauseFixups.size()                          // fixup count (16-bit)
    .word 256 + pauseCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + pauseNameLen > 255) {
        .error "pause: header overflow"
    }
    .fill 255 - (18 + pauseNameLen), 0                // pad up to the version byte
    .byte pauseBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill pauseCodeSize, pauseBase.get(256 + i)         // code body
    .for (var f = 0; f < pauseFixups.size(); f++) {
        .word pauseFixups.get(f)
    }
    .word $FFFF

// --- resume ---
.var resumeBase     = LoadBinary("../tasks-out/temp/resume.base.bin")
.var resumeShift    = LoadBinary("../tasks-out/temp/resume.shift.bin")
.var resumeCheck    = LoadBinary("../tasks-out/temp/resume.check.bin")
.var resumeNameLen  = resumeBase.get(13)
.var resumeCodeSize = resumeBase.getSize() - 256
.var resumeFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < resumeBase.getSize(); i++) {
    .if (((resumeShift.get(i) & $FF) - (resumeBase.get(i) & $FF)) == 1) {
        .eval resumeFixups.add(i - 256)
    }
}
.print "resume: " + resumeCodeSize + " bytes of code, " + resumeFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < resumeFixups.size(); f++) {
    .var idx = 256 + resumeFixups.get(f)
    .if ((((resumeBase.get(idx) & $FF) + 2) & $FF) != (resumeCheck.get(idx) & $FF)) {
        .error "resume: fixup verify failed at code offset " + resumeFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var resumeFi = 0
.for (var i = 256; i < resumeBase.getSize(); i++) {
    .if ((resumeFi < resumeFixups.size()) && (i - 256 == resumeFixups.get(resumeFi))) {
        .eval resumeFi++
    } else {
        .if ((resumeBase.get(i) & $FF) != (resumeCheck.get(i) & $FF)) {
            .error "resume: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "resume: relocation verification OK"

.segmentdef resumeFinal [outBin="../tasks-out/resume.bin"]
.segment resumeFinal

// magic byte 1 (+0) is shared.
.fill 2, resumeBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + resumeNameLen, resumeBase.get(2 + i)      // flags..libMask hi..name
    .word resumeFixups.size()                          // fixup count (16-bit)
    .word 256 + resumeCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + resumeNameLen > 255) {
        .error "resume: header overflow"
    }
    .fill 255 - (18 + resumeNameLen), 0                // pad up to the version byte
    .byte resumeBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill resumeCodeSize, resumeBase.get(256 + i)         // code body
    .for (var f = 0; f < resumeFixups.size(); f++) {
        .word resumeFixups.get(f)
    }
    .word $FFFF

// --- prio ---
.var prioBase     = LoadBinary("../tasks-out/temp/prio.base.bin")
.var prioShift    = LoadBinary("../tasks-out/temp/prio.shift.bin")
.var prioCheck    = LoadBinary("../tasks-out/temp/prio.check.bin")
.var prioNameLen  = prioBase.get(13)
.var prioCodeSize = prioBase.getSize() - 256
.var prioFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < prioBase.getSize(); i++) {
    .if (((prioShift.get(i) & $FF) - (prioBase.get(i) & $FF)) == 1) {
        .eval prioFixups.add(i - 256)
    }
}
.print "prio: " + prioCodeSize + " bytes of code, " + prioFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < prioFixups.size(); f++) {
    .var idx = 256 + prioFixups.get(f)
    .if ((((prioBase.get(idx) & $FF) + 2) & $FF) != (prioCheck.get(idx) & $FF)) {
        .error "prio: fixup verify failed at code offset " + prioFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var prioFi = 0
.for (var i = 256; i < prioBase.getSize(); i++) {
    .if ((prioFi < prioFixups.size()) && (i - 256 == prioFixups.get(prioFi))) {
        .eval prioFi++
    } else {
        .if ((prioBase.get(i) & $FF) != (prioCheck.get(i) & $FF)) {
            .error "prio: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "prio: relocation verification OK"

.segmentdef prioFinal [outBin="../tasks-out/prio.bin"]
.segment prioFinal

// magic byte 1 (+0) is shared.
.fill 2, prioBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + prioNameLen, prioBase.get(2 + i)      // flags..libMask hi..name
    .word prioFixups.size()                          // fixup count (16-bit)
    .word 256 + prioCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + prioNameLen > 255) {
        .error "prio: header overflow"
    }
    .fill 255 - (18 + prioNameLen), 0                // pad up to the version byte
    .byte prioBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill prioCodeSize, prioBase.get(256 + i)         // code body
    .for (var f = 0; f < prioFixups.size(); f++) {
        .word prioFixups.get(f)
    }
    .word $FFFF

// --- format ---
.var formatBase     = LoadBinary("../tasks-out/temp/format.base.bin")
.var formatShift    = LoadBinary("../tasks-out/temp/format.shift.bin")
.var formatCheck    = LoadBinary("../tasks-out/temp/format.check.bin")
.var formatNameLen  = formatBase.get(13)
.var formatCodeSize = formatBase.getSize() - 256
.var formatFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < formatBase.getSize(); i++) {
    .if (((formatShift.get(i) & $FF) - (formatBase.get(i) & $FF)) == 1) {
        .eval formatFixups.add(i - 256)
    }
}
.print "format: " + formatCodeSize + " bytes of code, " + formatFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < formatFixups.size(); f++) {
    .var idx = 256 + formatFixups.get(f)
    .if ((((formatBase.get(idx) & $FF) + 2) & $FF) != (formatCheck.get(idx) & $FF)) {
        .error "format: fixup verify failed at code offset " + formatFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var formatFi = 0
.for (var i = 256; i < formatBase.getSize(); i++) {
    .if ((formatFi < formatFixups.size()) && (i - 256 == formatFixups.get(formatFi))) {
        .eval formatFi++
    } else {
        .if ((formatBase.get(i) & $FF) != (formatCheck.get(i) & $FF)) {
            .error "format: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "format: relocation verification OK"

.segmentdef formatFinal [outBin="../tasks-out/format.bin"]
.segment formatFinal

// magic byte 1 (+0) is shared.
.fill 2, formatBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + formatNameLen, formatBase.get(2 + i)      // flags..libMask hi..name
    .word formatFixups.size()                          // fixup count (16-bit)
    .word 256 + formatCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + formatNameLen > 255) {
        .error "format: header overflow"
    }
    .fill 255 - (18 + formatNameLen), 0                // pad up to the version byte
    .byte formatBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill formatCodeSize, formatBase.get(256 + i)         // code body
    .for (var f = 0; f < formatFixups.size(); f++) {
        .word formatFixups.get(f)
    }
    .word $FFFF

// --- type ---
.var typeBase     = LoadBinary("../tasks-out/temp/type.base.bin")
.var typeShift    = LoadBinary("../tasks-out/temp/type.shift.bin")
.var typeCheck    = LoadBinary("../tasks-out/temp/type.check.bin")
.var typeNameLen  = typeBase.get(13)
.var typeCodeSize = typeBase.getSize() - 256
.var typeFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < typeBase.getSize(); i++) {
    .if (((typeShift.get(i) & $FF) - (typeBase.get(i) & $FF)) == 1) {
        .eval typeFixups.add(i - 256)
    }
}
.print "type: " + typeCodeSize + " bytes of code, " + typeFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < typeFixups.size(); f++) {
    .var idx = 256 + typeFixups.get(f)
    .if ((((typeBase.get(idx) & $FF) + 2) & $FF) != (typeCheck.get(idx) & $FF)) {
        .error "type: fixup verify failed at code offset " + typeFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var typeFi = 0
.for (var i = 256; i < typeBase.getSize(); i++) {
    .if ((typeFi < typeFixups.size()) && (i - 256 == typeFixups.get(typeFi))) {
        .eval typeFi++
    } else {
        .if ((typeBase.get(i) & $FF) != (typeCheck.get(i) & $FF)) {
            .error "type: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "type: relocation verification OK"

.segmentdef typeFinal [outBin="../tasks-out/type.bin"]
.segment typeFinal

// magic byte 1 (+0) is shared.
.fill 2, typeBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + typeNameLen, typeBase.get(2 + i)      // flags..libMask hi..name
    .word typeFixups.size()                          // fixup count (16-bit)
    .word 256 + typeCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + typeNameLen > 255) {
        .error "type: header overflow"
    }
    .fill 255 - (18 + typeNameLen), 0                // pad up to the version byte
    .byte typeBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill typeCodeSize, typeBase.get(256 + i)         // code body
    .for (var f = 0; f < typeFixups.size(); f++) {
        .word typeFixups.get(f)
    }
    .word $FFFF

// --- setfont ---
.var setfontBase     = LoadBinary("../tasks-out/temp/setfont.base.bin")
.var setfontShift    = LoadBinary("../tasks-out/temp/setfont.shift.bin")
.var setfontCheck    = LoadBinary("../tasks-out/temp/setfont.check.bin")
.var setfontNameLen  = setfontBase.get(13)
.var setfontCodeSize = setfontBase.getSize() - 256
.var setfontFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < setfontBase.getSize(); i++) {
    .if (((setfontShift.get(i) & $FF) - (setfontBase.get(i) & $FF)) == 1) {
        .eval setfontFixups.add(i - 256)
    }
}
.print "setfont: " + setfontCodeSize + " bytes of code, " + setfontFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < setfontFixups.size(); f++) {
    .var idx = 256 + setfontFixups.get(f)
    .if ((((setfontBase.get(idx) & $FF) + 2) & $FF) != (setfontCheck.get(idx) & $FF)) {
        .error "setfont: fixup verify failed at code offset " + setfontFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var setfontFi = 0
.for (var i = 256; i < setfontBase.getSize(); i++) {
    .if ((setfontFi < setfontFixups.size()) && (i - 256 == setfontFixups.get(setfontFi))) {
        .eval setfontFi++
    } else {
        .if ((setfontBase.get(i) & $FF) != (setfontCheck.get(i) & $FF)) {
            .error "setfont: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "setfont: relocation verification OK"

.segmentdef setfontFinal [outBin="../tasks-out/setfont.bin"]
.segment setfontFinal

// magic byte 1 (+0) is shared.
.fill 2, setfontBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + setfontNameLen, setfontBase.get(2 + i)      // flags..libMask hi..name
    .word setfontFixups.size()                          // fixup count (16-bit)
    .word 256 + setfontCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + setfontNameLen > 255) {
        .error "setfont: header overflow"
    }
    .fill 255 - (18 + setfontNameLen), 0                // pad up to the version byte
    .byte setfontBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill setfontCodeSize, setfontBase.get(256 + i)         // code body
    .for (var f = 0; f < setfontFixups.size(); f++) {
        .word setfontFixups.get(f)
    }
    .word $FFFF

// --- rename ---
.var renameBase     = LoadBinary("../tasks-out/temp/rename.base.bin")
.var renameShift    = LoadBinary("../tasks-out/temp/rename.shift.bin")
.var renameCheck    = LoadBinary("../tasks-out/temp/rename.check.bin")
.var renameNameLen  = renameBase.get(13)
.var renameCodeSize = renameBase.getSize() - 256
.var renameFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < renameBase.getSize(); i++) {
    .if (((renameShift.get(i) & $FF) - (renameBase.get(i) & $FF)) == 1) {
        .eval renameFixups.add(i - 256)
    }
}
.print "rename: " + renameCodeSize + " bytes of code, " + renameFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < renameFixups.size(); f++) {
    .var idx = 256 + renameFixups.get(f)
    .if ((((renameBase.get(idx) & $FF) + 2) & $FF) != (renameCheck.get(idx) & $FF)) {
        .error "rename: fixup verify failed at code offset " + renameFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var renameFi = 0
.for (var i = 256; i < renameBase.getSize(); i++) {
    .if ((renameFi < renameFixups.size()) && (i - 256 == renameFixups.get(renameFi))) {
        .eval renameFi++
    } else {
        .if ((renameBase.get(i) & $FF) != (renameCheck.get(i) & $FF)) {
            .error "rename: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "rename: relocation verification OK"

.segmentdef renameFinal [outBin="../tasks-out/rename.bin"]
.segment renameFinal

// magic byte 1 (+0) is shared.
.fill 2, renameBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + renameNameLen, renameBase.get(2 + i)      // flags..libMask hi..name
    .word renameFixups.size()                          // fixup count (16-bit)
    .word 256 + renameCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + renameNameLen > 255) {
        .error "rename: header overflow"
    }
    .fill 255 - (18 + renameNameLen), 0                // pad up to the version byte
    .byte renameBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill renameCodeSize, renameBase.get(256 + i)         // code body
    .for (var f = 0; f < renameFixups.size(); f++) {
        .word renameFixups.get(f)
    }
    .word $FFFF

// --- copy - runtime kMalloc buffer, freed on exit ---
.var copyBase     = LoadBinary("../tasks-out/temp/copy.base.bin")
.var copyShift    = LoadBinary("../tasks-out/temp/copy.shift.bin")
.var copyCheck    = LoadBinary("../tasks-out/temp/copy.check.bin")
.var copyNameLen  = copyBase.get(13)
.var copyCodeSize = copyBase.getSize() - 256
.var copyFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < copyBase.getSize(); i++) {
    .if (((copyShift.get(i) & $FF) - (copyBase.get(i) & $FF)) == 1) {
        .eval copyFixups.add(i - 256)
    }
}
.print "copy: " + copyCodeSize + " bytes of code, " + copyFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < copyFixups.size(); f++) {
    .var idx = 256 + copyFixups.get(f)
    .if ((((copyBase.get(idx) & $FF) + 2) & $FF) != (copyCheck.get(idx) & $FF)) {
        .error "copy: fixup verify failed at code offset " + copyFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var copyFi = 0
.for (var i = 256; i < copyBase.getSize(); i++) {
    .if ((copyFi < copyFixups.size()) && (i - 256 == copyFixups.get(copyFi))) {
        .eval copyFi++
    } else {
        .if ((copyBase.get(i) & $FF) != (copyCheck.get(i) & $FF)) {
            .error "copy: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "copy: relocation verification OK"

.segmentdef copyFinal [outBin="../tasks-out/copy.bin"]
.segment copyFinal

// magic byte 1 (+0) is shared.
.fill 2, copyBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + copyNameLen, copyBase.get(2 + i)      // flags..libMask hi..name
    .word copyFixups.size()                          // fixup count (16-bit)
    .word 256 + copyCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + copyNameLen > 255) {
        .error "copy: header overflow"
    }
    .fill 255 - (18 + copyNameLen), 0                // pad up to the version byte
    .byte copyBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill copyCodeSize, copyBase.get(256 + i)         // code body
    .for (var f = 0; f < copyFixups.size(); f++) {
        .word copyFixups.get(f)
    }
    .word $FFFF

// --- del ---
.var delBase     = LoadBinary("../tasks-out/temp/del.base.bin")
.var delShift    = LoadBinary("../tasks-out/temp/del.shift.bin")
.var delCheck    = LoadBinary("../tasks-out/temp/del.check.bin")
.var delNameLen  = delBase.get(13)
.var delCodeSize = delBase.getSize() - 256
.var delFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < delBase.getSize(); i++) {
    .if (((delShift.get(i) & $FF) - (delBase.get(i) & $FF)) == 1) {
        .eval delFixups.add(i - 256)
    }
}
.print "del: " + delCodeSize + " bytes of code, " + delFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < delFixups.size(); f++) {
    .var idx = 256 + delFixups.get(f)
    .if ((((delBase.get(idx) & $FF) + 2) & $FF) != (delCheck.get(idx) & $FF)) {
        .error "del: fixup verify failed at code offset " + delFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var delFi = 0
.for (var i = 256; i < delBase.getSize(); i++) {
    .if ((delFi < delFixups.size()) && (i - 256 == delFixups.get(delFi))) {
        .eval delFi++
    } else {
        .if ((delBase.get(i) & $FF) != (delCheck.get(i) & $FF)) {
            .error "del: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "del: relocation verification OK"

.segmentdef delFinal [outBin="../tasks-out/del.bin"]
.segment delFinal

// magic byte 1 (+0) is shared.
.fill 2, delBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + delNameLen, delBase.get(2 + i)      // flags..libMask hi..name
    .word delFixups.size()                          // fixup count (16-bit)
    .word 256 + delCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + delNameLen > 255) {
        .error "del: header overflow"
    }
    .fill 255 - (18 + delNameLen), 0                // pad up to the version byte
    .byte delBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill delCodeSize, delBase.get(256 + i)         // code body
    .for (var f = 0; f < delFixups.size(); f++) {
        .word delFixups.get(f)
    }
    .word $FFFF

// --- compact ---
.var compactBase     = LoadBinary("../tasks-out/temp/compact.base.bin")
.var compactShift    = LoadBinary("../tasks-out/temp/compact.shift.bin")
.var compactCheck    = LoadBinary("../tasks-out/temp/compact.check.bin")
.var compactNameLen  = compactBase.get(13)
.var compactCodeSize = compactBase.getSize() - 256
.var compactFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < compactBase.getSize(); i++) {
    .if (((compactShift.get(i) & $FF) - (compactBase.get(i) & $FF)) == 1) {
        .eval compactFixups.add(i - 256)
    }
}
.print "compact: " + compactCodeSize + " bytes of code, " + compactFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < compactFixups.size(); f++) {
    .var idx = 256 + compactFixups.get(f)
    .if ((((compactBase.get(idx) & $FF) + 2) & $FF) != (compactCheck.get(idx) & $FF)) {
        .error "compact: fixup verify failed at code offset " + compactFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var compactFi = 0
.for (var i = 256; i < compactBase.getSize(); i++) {
    .if ((compactFi < compactFixups.size()) && (i - 256 == compactFixups.get(compactFi))) {
        .eval compactFi++
    } else {
        .if ((compactBase.get(i) & $FF) != (compactCheck.get(i) & $FF)) {
            .error "compact: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "compact: relocation verification OK"

.segmentdef compactFinal [outBin="../tasks-out/compact.bin"]
.segment compactFinal

// magic byte 1 (+0) is shared.
.fill 2, compactBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + compactNameLen, compactBase.get(2 + i)      // flags..libMask hi..name
    .word compactFixups.size()                          // fixup count (16-bit)
    .word 256 + compactCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + compactNameLen > 255) {
        .error "compact: header overflow"
    }
    .fill 255 - (18 + compactNameLen), 0                // pad up to the version byte
    .byte compactBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill compactCodeSize, compactBase.get(256 + i)         // code body
    .for (var f = 0; f < compactFixups.size(); f++) {
        .word compactFixups.get(f)
    }
    .word $FFFF

// --- attrib - lists and sets the FS read-only attribute: attrib +r|-r <pattern> ---
.var attribBase     = LoadBinary("../tasks-out/temp/attrib.base.bin")
.var attribShift    = LoadBinary("../tasks-out/temp/attrib.shift.bin")
.var attribCheck    = LoadBinary("../tasks-out/temp/attrib.check.bin")
.var attribNameLen  = attribBase.get(13)
.var attribCodeSize = attribBase.getSize() - 256
.var attribFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < attribBase.getSize(); i++) {
    .if (((attribShift.get(i) & $FF) - (attribBase.get(i) & $FF)) == 1) {
        .eval attribFixups.add(i - 256)
    }
}
.print "attrib: " + attribCodeSize + " bytes of code, " + attribFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < attribFixups.size(); f++) {
    .var idx = 256 + attribFixups.get(f)
    .if ((((attribBase.get(idx) & $FF) + 2) & $FF) != (attribCheck.get(idx) & $FF)) {
        .error "attrib: fixup verify failed at code offset " + attribFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var attribFi = 0
.for (var i = 256; i < attribBase.getSize(); i++) {
    .if ((attribFi < attribFixups.size()) && (i - 256 == attribFixups.get(attribFi))) {
        .eval attribFi++
    } else {
        .if ((attribBase.get(i) & $FF) != (attribCheck.get(i) & $FF)) {
            .error "attrib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "attrib: relocation verification OK"

.segmentdef attribFinal [outBin="../tasks-out/attrib.bin"]
.segment attribFinal

// magic byte 1 (+0) is shared.
.fill 2, attribBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + attribNameLen, attribBase.get(2 + i)      // flags..libMask hi..name
    .word attribFixups.size()                          // fixup count (16-bit)
    .word 256 + attribCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + attribNameLen > 255) {
        .error "attrib: header overflow"
    }
    .fill 255 - (18 + attribNameLen), 0                // pad up to the version byte
    .byte attribBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill attribCodeSize, attribBase.get(256 + i)         // code body
    .for (var f = 0; f < attribFixups.size(); f++) {
        .word attribFixups.get(f)
    }
    .word $FFFF

// --- ws - checks the per-task REU workspace (REU_WS_BASE): zeros at spawn, a write/read round trip, and the window's last byte ---
.var wsBase     = LoadBinary("../tasks-out/temp/ws.base.bin")
.var wsShift    = LoadBinary("../tasks-out/temp/ws.shift.bin")
.var wsCheck    = LoadBinary("../tasks-out/temp/ws.check.bin")
.var wsNameLen  = wsBase.get(13)
.var wsCodeSize = wsBase.getSize() - 256
.var wsFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < wsBase.getSize(); i++) {
    .if (((wsShift.get(i) & $FF) - (wsBase.get(i) & $FF)) == 1) {
        .eval wsFixups.add(i - 256)
    }
}
.print "ws: " + wsCodeSize + " bytes of code, " + wsFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < wsFixups.size(); f++) {
    .var idx = 256 + wsFixups.get(f)
    .if ((((wsBase.get(idx) & $FF) + 2) & $FF) != (wsCheck.get(idx) & $FF)) {
        .error "ws: fixup verify failed at code offset " + wsFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var wsFi = 0
.for (var i = 256; i < wsBase.getSize(); i++) {
    .if ((wsFi < wsFixups.size()) && (i - 256 == wsFixups.get(wsFi))) {
        .eval wsFi++
    } else {
        .if ((wsBase.get(i) & $FF) != (wsCheck.get(i) & $FF)) {
            .error "ws: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "ws: relocation verification OK"

.segmentdef wsFinal [outBin="../tasks-out/ws.bin"]
.segment wsFinal

// magic byte 1 (+0) is shared.
.fill 2, wsBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + wsNameLen, wsBase.get(2 + i)      // flags..libMask hi..name
    .word wsFixups.size()                          // fixup count (16-bit)
    .word 256 + wsCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + wsNameLen > 255) {
        .error "ws: header overflow"
    }
    .fill 255 - (18 + wsNameLen), 0                // pad up to the version byte
    .byte wsBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill wsCodeSize, wsBase.get(256 + i)         // code body
    .for (var f = 0; f < wsFixups.size(); f++) {
        .word wsFixups.get(f)
    }
    .word $FFFF

// --- poolchk - recomputes the pool bitmap from task/RAM/malloc/library tables and compares it with poolBitmap; reports mismatches and free-run fragmentation ---
.var poolchkBase     = LoadBinary("../tasks-out/temp/poolchk.base.bin")
.var poolchkShift    = LoadBinary("../tasks-out/temp/poolchk.shift.bin")
.var poolchkCheck    = LoadBinary("../tasks-out/temp/poolchk.check.bin")
.var poolchkNameLen  = poolchkBase.get(13)
.var poolchkCodeSize = poolchkBase.getSize() - 256
.var poolchkFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < poolchkBase.getSize(); i++) {
    .if (((poolchkShift.get(i) & $FF) - (poolchkBase.get(i) & $FF)) == 1) {
        .eval poolchkFixups.add(i - 256)
    }
}
.print "poolchk: " + poolchkCodeSize + " bytes of code, " + poolchkFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < poolchkFixups.size(); f++) {
    .var idx = 256 + poolchkFixups.get(f)
    .if ((((poolchkBase.get(idx) & $FF) + 2) & $FF) != (poolchkCheck.get(idx) & $FF)) {
        .error "poolchk: fixup verify failed at code offset " + poolchkFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var poolchkFi = 0
.for (var i = 256; i < poolchkBase.getSize(); i++) {
    .if ((poolchkFi < poolchkFixups.size()) && (i - 256 == poolchkFixups.get(poolchkFi))) {
        .eval poolchkFi++
    } else {
        .if ((poolchkBase.get(i) & $FF) != (poolchkCheck.get(i) & $FF)) {
            .error "poolchk: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "poolchk: relocation verification OK"

.segmentdef poolchkFinal [outBin="../tasks-out/poolchk.bin"]
.segment poolchkFinal

// magic byte 1 (+0) is shared.
.fill 2, poolchkBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + poolchkNameLen, poolchkBase.get(2 + i)      // flags..libMask hi..name
    .word poolchkFixups.size()                          // fixup count (16-bit)
    .word 256 + poolchkCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + poolchkNameLen > 255) {
        .error "poolchk: header overflow"
    }
    .fill 255 - (18 + poolchkNameLen), 0                // pad up to the version byte
    .byte poolchkBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill poolchkCodeSize, poolchkBase.get(256 + i)         // code body
    .for (var f = 0; f < poolchkFixups.size(); f++) {
        .word poolchkFixups.get(f)
    }
    .word $FFFF

// --- crash - shows and clears the pending BRK crash record: slot, PC and task name ---
.var crashBase     = LoadBinary("../tasks-out/temp/crash.base.bin")
.var crashShift    = LoadBinary("../tasks-out/temp/crash.shift.bin")
.var crashCheck    = LoadBinary("../tasks-out/temp/crash.check.bin")
.var crashNameLen  = crashBase.get(13)
.var crashCodeSize = crashBase.getSize() - 256
.var crashFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < crashBase.getSize(); i++) {
    .if (((crashShift.get(i) & $FF) - (crashBase.get(i) & $FF)) == 1) {
        .eval crashFixups.add(i - 256)
    }
}
.print "crash: " + crashCodeSize + " bytes of code, " + crashFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < crashFixups.size(); f++) {
    .var idx = 256 + crashFixups.get(f)
    .if ((((crashBase.get(idx) & $FF) + 2) & $FF) != (crashCheck.get(idx) & $FF)) {
        .error "crash: fixup verify failed at code offset " + crashFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var crashFi = 0
.for (var i = 256; i < crashBase.getSize(); i++) {
    .if ((crashFi < crashFixups.size()) && (i - 256 == crashFixups.get(crashFi))) {
        .eval crashFi++
    } else {
        .if ((crashBase.get(i) & $FF) != (crashCheck.get(i) & $FF)) {
            .error "crash: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "crash: relocation verification OK"

.segmentdef crashFinal [outBin="../tasks-out/crash.bin"]
.segment crashFinal

// magic byte 1 (+0) is shared.
.fill 2, crashBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + crashNameLen, crashBase.get(2 + i)      // flags..libMask hi..name
    .word crashFixups.size()                          // fixup count (16-bit)
    .word 256 + crashCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + crashNameLen > 255) {
        .error "crash: header overflow"
    }
    .fill 255 - (18 + crashNameLen), 0                // pad up to the version byte
    .byte crashBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill crashCodeSize, crashBase.get(256 + i)         // code body
    .for (var f = 0; f < crashFixups.size(); f++) {
        .word crashFixups.get(f)
    }
    .word $FFFF

// --- banner - 2-page runtime kMalloc row buffer, freed on exit ---
.var bannerBase     = LoadBinary("../tasks-out/temp/banner.base.bin")
.var bannerShift    = LoadBinary("../tasks-out/temp/banner.shift.bin")
.var bannerCheck    = LoadBinary("../tasks-out/temp/banner.check.bin")
.var bannerNameLen  = bannerBase.get(13)
.var bannerCodeSize = bannerBase.getSize() - 256
.var bannerFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < bannerBase.getSize(); i++) {
    .if (((bannerShift.get(i) & $FF) - (bannerBase.get(i) & $FF)) == 1) {
        .eval bannerFixups.add(i - 256)
    }
}
.print "banner: " + bannerCodeSize + " bytes of code, " + bannerFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < bannerFixups.size(); f++) {
    .var idx = 256 + bannerFixups.get(f)
    .if ((((bannerBase.get(idx) & $FF) + 2) & $FF) != (bannerCheck.get(idx) & $FF)) {
        .error "banner: fixup verify failed at code offset " + bannerFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var bannerFi = 0
.for (var i = 256; i < bannerBase.getSize(); i++) {
    .if ((bannerFi < bannerFixups.size()) && (i - 256 == bannerFixups.get(bannerFi))) {
        .eval bannerFi++
    } else {
        .if ((bannerBase.get(i) & $FF) != (bannerCheck.get(i) & $FF)) {
            .error "banner: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "banner: relocation verification OK"

.segmentdef bannerFinal [outBin="../tasks-out/banner.bin"]
.segment bannerFinal

// magic byte 1 (+0) is shared.
.fill 2, bannerBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + bannerNameLen, bannerBase.get(2 + i)      // flags..libMask hi..name
    .word bannerFixups.size()                          // fixup count (16-bit)
    .word 256 + bannerCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + bannerNameLen > 255) {
        .error "banner: header overflow"
    }
    .fill 255 - (18 + bannerNameLen), 0                // pad up to the version byte
    .byte bannerBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill bannerCodeSize, bannerBase.get(256 + i)         // code body
    .for (var f = 0; f < bannerFixups.size(); f++) {
        .word bannerFixups.get(f)
    }
    .word $FFFF

// --- edit - KF_NOT_EVICTABLE + KF_RE_RUNNABLE + KF_TAKES_ARGS ($69); ZP $02-$05; the document, its line index, the clipboard and the undo history are hidden REU working files (edit-store.inc), cached through one 9-page kMalloc block ---
.var editBase     = LoadBinary("../tasks-out/temp/edit.base.bin")
.var editShift    = LoadBinary("../tasks-out/temp/edit.shift.bin")
.var editCheck    = LoadBinary("../tasks-out/temp/edit.check.bin")
.var editNameLen  = editBase.get(13)
.var editCodeSize = editBase.getSize() - 256
.var editFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < editBase.getSize(); i++) {
    .if (((editShift.get(i) & $FF) - (editBase.get(i) & $FF)) == 1) {
        .eval editFixups.add(i - 256)
    }
}
.print "edit: " + editCodeSize + " bytes of code, " + editFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < editFixups.size(); f++) {
    .var idx = 256 + editFixups.get(f)
    .if ((((editBase.get(idx) & $FF) + 2) & $FF) != (editCheck.get(idx) & $FF)) {
        .error "edit: fixup verify failed at code offset " + editFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var editFi = 0
.for (var i = 256; i < editBase.getSize(); i++) {
    .if ((editFi < editFixups.size()) && (i - 256 == editFixups.get(editFi))) {
        .eval editFi++
    } else {
        .if ((editBase.get(i) & $FF) != (editCheck.get(i) & $FF)) {
            .error "edit: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "edit: relocation verification OK"

.segmentdef editFinal [outBin="../tasks-out/edit.bin"]
.segment editFinal

// magic byte 1 (+0) is shared.
.fill 2, editBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + editNameLen, editBase.get(2 + i)      // flags..libMask hi..name
    .word editFixups.size()                          // fixup count (16-bit)
    .word 256 + editCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + editNameLen > 255) {
        .error "edit: header overflow"
    }
    .fill 255 - (18 + editNameLen), 0                // pad up to the version byte
    .byte editBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill editCodeSize, editBase.get(256 + i)         // code body
    .for (var f = 0; f < editFixups.size(); f++) {
        .word editFixups.get(f)
    }
    .word $FFFF

// --- sidplay - thin wrapper over sid.lib: finds/loads the .mus via filesys.lib + kMalloc, calls kSidPlay(kPtr=tune, kArg=delay, kArg+1=repeats), frees, exits; on failure reports on a temporary screen and waits for a key. libMask $0022 (filesys bit 1 + sid bit 5), ZP $02 len 9 ---
.var sidplayBase     = LoadBinary("../tasks-out/temp/sidplay.base.bin")
.var sidplayShift    = LoadBinary("../tasks-out/temp/sidplay.shift.bin")
.var sidplayCheck    = LoadBinary("../tasks-out/temp/sidplay.check.bin")
.var sidplayNameLen  = sidplayBase.get(13)
.var sidplayCodeSize = sidplayBase.getSize() - 256
.var sidplayFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < sidplayBase.getSize(); i++) {
    .if (((sidplayShift.get(i) & $FF) - (sidplayBase.get(i) & $FF)) == 1) {
        .eval sidplayFixups.add(i - 256)
    }
}
.print "sidplay: " + sidplayCodeSize + " bytes of code, " + sidplayFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < sidplayFixups.size(); f++) {
    .var idx = 256 + sidplayFixups.get(f)
    .if ((((sidplayBase.get(idx) & $FF) + 2) & $FF) != (sidplayCheck.get(idx) & $FF)) {
        .error "sidplay: fixup verify failed at code offset " + sidplayFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var sidplayFi = 0
.for (var i = 256; i < sidplayBase.getSize(); i++) {
    .if ((sidplayFi < sidplayFixups.size()) && (i - 256 == sidplayFixups.get(sidplayFi))) {
        .eval sidplayFi++
    } else {
        .if ((sidplayBase.get(i) & $FF) != (sidplayCheck.get(i) & $FF)) {
            .error "sidplay: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "sidplay: relocation verification OK"

.segmentdef sidplayFinal [outBin="../tasks-out/sidplay.bin"]
.segment sidplayFinal

// magic byte 1 (+0) is shared.
.fill 2, sidplayBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + sidplayNameLen, sidplayBase.get(2 + i)      // flags..libMask hi..name
    .word sidplayFixups.size()                          // fixup count (16-bit)
    .word 256 + sidplayCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + sidplayNameLen > 255) {
        .error "sidplay: header overflow"
    }
    .fill 255 - (18 + sidplayNameLen), 0                // pad up to the version byte
    .byte sidplayBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill sidplayCodeSize, sidplayBase.get(256 + i)         // code body
    .for (var f = 0; f < sidplayFixups.size(); f++) {
        .word sidplayFixups.get(f)
    }
    .word $FFFF

// --- sidrst - zero fixups ---
.var sidrstBase     = LoadBinary("../tasks-out/temp/sidrst.base.bin")
.var sidrstShift    = LoadBinary("../tasks-out/temp/sidrst.shift.bin")
.var sidrstCheck    = LoadBinary("../tasks-out/temp/sidrst.check.bin")
.var sidrstNameLen  = sidrstBase.get(13)
.var sidrstCodeSize = sidrstBase.getSize() - 256
.var sidrstFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < sidrstBase.getSize(); i++) {
    .if (((sidrstShift.get(i) & $FF) - (sidrstBase.get(i) & $FF)) == 1) {
        .eval sidrstFixups.add(i - 256)
    }
}
.print "sidrst: " + sidrstCodeSize + " bytes of code, " + sidrstFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < sidrstFixups.size(); f++) {
    .var idx = 256 + sidrstFixups.get(f)
    .if ((((sidrstBase.get(idx) & $FF) + 2) & $FF) != (sidrstCheck.get(idx) & $FF)) {
        .error "sidrst: fixup verify failed at code offset " + sidrstFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var sidrstFi = 0
.for (var i = 256; i < sidrstBase.getSize(); i++) {
    .if ((sidrstFi < sidrstFixups.size()) && (i - 256 == sidrstFixups.get(sidrstFi))) {
        .eval sidrstFi++
    } else {
        .if ((sidrstBase.get(i) & $FF) != (sidrstCheck.get(i) & $FF)) {
            .error "sidrst: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "sidrst: relocation verification OK"

.segmentdef sidrstFinal [outBin="../tasks-out/sidrst.bin"]
.segment sidrstFinal

// magic byte 1 (+0) is shared.
.fill 2, sidrstBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + sidrstNameLen, sidrstBase.get(2 + i)      // flags..libMask hi..name
    .word sidrstFixups.size()                          // fixup count (16-bit)
    .word 256 + sidrstCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + sidrstNameLen > 255) {
        .error "sidrst: header overflow"
    }
    .fill 255 - (18 + sidrstNameLen), 0                // pad up to the version byte
    .byte sidrstBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill sidrstCodeSize, sidrstBase.get(256 + i)         // code body
    .for (var f = 0; f < sidrstFixups.size(); f++) {
        .word sidrstFixups.get(f)
    }
    .word $FFFF

// --- blink ---
.var blinkBase     = LoadBinary("../tasks-out/temp/blink.base.bin")
.var blinkShift    = LoadBinary("../tasks-out/temp/blink.shift.bin")
.var blinkCheck    = LoadBinary("../tasks-out/temp/blink.check.bin")
.var blinkNameLen  = blinkBase.get(13)
.var blinkCodeSize = blinkBase.getSize() - 256
.var blinkFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < blinkBase.getSize(); i++) {
    .if (((blinkShift.get(i) & $FF) - (blinkBase.get(i) & $FF)) == 1) {
        .eval blinkFixups.add(i - 256)
    }
}
.print "blink: " + blinkCodeSize + " bytes of code, " + blinkFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < blinkFixups.size(); f++) {
    .var idx = 256 + blinkFixups.get(f)
    .if ((((blinkBase.get(idx) & $FF) + 2) & $FF) != (blinkCheck.get(idx) & $FF)) {
        .error "blink: fixup verify failed at code offset " + blinkFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var blinkFi = 0
.for (var i = 256; i < blinkBase.getSize(); i++) {
    .if ((blinkFi < blinkFixups.size()) && (i - 256 == blinkFixups.get(blinkFi))) {
        .eval blinkFi++
    } else {
        .if ((blinkBase.get(i) & $FF) != (blinkCheck.get(i) & $FF)) {
            .error "blink: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "blink: relocation verification OK"

.segmentdef blinkFinal [outBin="../tasks-out/blink.bin"]
.segment blinkFinal

// magic byte 1 (+0) is shared.
.fill 2, blinkBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + blinkNameLen, blinkBase.get(2 + i)      // flags..libMask hi..name
    .word blinkFixups.size()                          // fixup count (16-bit)
    .word 256 + blinkCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + blinkNameLen > 255) {
        .error "blink: header overflow"
    }
    .fill 255 - (18 + blinkNameLen), 0                // pad up to the version byte
    .byte blinkBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill blinkCodeSize, blinkBase.get(256 + i)         // code body
    .for (var f = 0; f < blinkFixups.size(); f++) {
        .word blinkFixups.get(f)
    }
    .word $FFFF

// --- keyrpt ---
.var keyrptBase     = LoadBinary("../tasks-out/temp/keyrpt.base.bin")
.var keyrptShift    = LoadBinary("../tasks-out/temp/keyrpt.shift.bin")
.var keyrptCheck    = LoadBinary("../tasks-out/temp/keyrpt.check.bin")
.var keyrptNameLen  = keyrptBase.get(13)
.var keyrptCodeSize = keyrptBase.getSize() - 256
.var keyrptFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < keyrptBase.getSize(); i++) {
    .if (((keyrptShift.get(i) & $FF) - (keyrptBase.get(i) & $FF)) == 1) {
        .eval keyrptFixups.add(i - 256)
    }
}
.print "keyrpt: " + keyrptCodeSize + " bytes of code, " + keyrptFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < keyrptFixups.size(); f++) {
    .var idx = 256 + keyrptFixups.get(f)
    .if ((((keyrptBase.get(idx) & $FF) + 2) & $FF) != (keyrptCheck.get(idx) & $FF)) {
        .error "keyrpt: fixup verify failed at code offset " + keyrptFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var keyrptFi = 0
.for (var i = 256; i < keyrptBase.getSize(); i++) {
    .if ((keyrptFi < keyrptFixups.size()) && (i - 256 == keyrptFixups.get(keyrptFi))) {
        .eval keyrptFi++
    } else {
        .if ((keyrptBase.get(i) & $FF) != (keyrptCheck.get(i) & $FF)) {
            .error "keyrpt: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "keyrpt: relocation verification OK"

.segmentdef keyrptFinal [outBin="../tasks-out/keyrpt.bin"]
.segment keyrptFinal

// magic byte 1 (+0) is shared.
.fill 2, keyrptBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + keyrptNameLen, keyrptBase.get(2 + i)      // flags..libMask hi..name
    .word keyrptFixups.size()                          // fixup count (16-bit)
    .word 256 + keyrptCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + keyrptNameLen > 255) {
        .error "keyrpt: header overflow"
    }
    .fill 255 - (18 + keyrptNameLen), 0                // pad up to the version byte
    .byte keyrptBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill keyrptCodeSize, keyrptBase.get(256 + i)         // code body
    .for (var f = 0; f < keyrptFixups.size(); f++) {
        .word keyrptFixups.get(f)
    }
    .word $FFFF

// --- speed - declares the machine's speed; scales blink/keyrpt and feeds sysSpeedShift ---
.var speedBase     = LoadBinary("../tasks-out/temp/speed.base.bin")
.var speedShift    = LoadBinary("../tasks-out/temp/speed.shift.bin")
.var speedCheck    = LoadBinary("../tasks-out/temp/speed.check.bin")
.var speedNameLen  = speedBase.get(13)
.var speedCodeSize = speedBase.getSize() - 256
.var speedFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < speedBase.getSize(); i++) {
    .if (((speedShift.get(i) & $FF) - (speedBase.get(i) & $FF)) == 1) {
        .eval speedFixups.add(i - 256)
    }
}
.print "speed: " + speedCodeSize + " bytes of code, " + speedFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < speedFixups.size(); f++) {
    .var idx = 256 + speedFixups.get(f)
    .if ((((speedBase.get(idx) & $FF) + 2) & $FF) != (speedCheck.get(idx) & $FF)) {
        .error "speed: fixup verify failed at code offset " + speedFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var speedFi = 0
.for (var i = 256; i < speedBase.getSize(); i++) {
    .if ((speedFi < speedFixups.size()) && (i - 256 == speedFixups.get(speedFi))) {
        .eval speedFi++
    } else {
        .if ((speedBase.get(i) & $FF) != (speedCheck.get(i) & $FF)) {
            .error "speed: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "speed: relocation verification OK"

.segmentdef speedFinal [outBin="../tasks-out/speed.bin"]
.segment speedFinal

// magic byte 1 (+0) is shared.
.fill 2, speedBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + speedNameLen, speedBase.get(2 + i)      // flags..libMask hi..name
    .word speedFixups.size()                          // fixup count (16-bit)
    .word 256 + speedCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + speedNameLen > 255) {
        .error "speed: header overflow"
    }
    .fill 255 - (18 + speedNameLen), 0                // pad up to the version byte
    .byte speedBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill speedCodeSize, speedBase.get(256 + i)         // code body
    .for (var f = 0; f < speedFixups.size(); f++) {
        .word speedFixups.get(f)
    }
    .word $FFFF

// --- fstest - declares filesys.lib; runtime self-test for the FS bank boundary - type fstest ---
.var fstestBase     = LoadBinary("../tasks-out/temp/fstest.base.bin")
.var fstestShift    = LoadBinary("../tasks-out/temp/fstest.shift.bin")
.var fstestCheck    = LoadBinary("../tasks-out/temp/fstest.check.bin")
.var fstestNameLen  = fstestBase.get(13)
.var fstestCodeSize = fstestBase.getSize() - 256
.var fstestFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < fstestBase.getSize(); i++) {
    .if (((fstestShift.get(i) & $FF) - (fstestBase.get(i) & $FF)) == 1) {
        .eval fstestFixups.add(i - 256)
    }
}
.print "fstest: " + fstestCodeSize + " bytes of code, " + fstestFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < fstestFixups.size(); f++) {
    .var idx = 256 + fstestFixups.get(f)
    .if ((((fstestBase.get(idx) & $FF) + 2) & $FF) != (fstestCheck.get(idx) & $FF)) {
        .error "fstest: fixup verify failed at code offset " + fstestFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var fstestFi = 0
.for (var i = 256; i < fstestBase.getSize(); i++) {
    .if ((fstestFi < fstestFixups.size()) && (i - 256 == fstestFixups.get(fstestFi))) {
        .eval fstestFi++
    } else {
        .if ((fstestBase.get(i) & $FF) != (fstestCheck.get(i) & $FF)) {
            .error "fstest: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "fstest: relocation verification OK"

.segmentdef fstestFinal [outBin="../tasks-out/fstest.bin"]
.segment fstestFinal

// magic byte 1 (+0) is shared.
.fill 2, fstestBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + fstestNameLen, fstestBase.get(2 + i)      // flags..libMask hi..name
    .word fstestFixups.size()                          // fixup count (16-bit)
    .word 256 + fstestCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + fstestNameLen > 255) {
        .error "fstest: header overflow"
    }
    .fill 255 - (18 + fstestNameLen), 0                // pad up to the version byte
    .byte fstestBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill fstestCodeSize, fstestBase.get(256 + i)         // code body
    .for (var f = 0; f < fstestFixups.size(); f++) {
        .word fstestFixups.get(f)
    }
    .word $FFFF

// --- ipctest - declares ipc.lib; the ipc.lib runtime self-test (keep - the counterpart of fstest) - byte half: spawns two thread producers (channels 1 and 3) and consumes both interleaved, so the backpressure wait and the channel recovery after SYS_SLEEP are both exercised; block half: refuses X = $84, then a third thread sends the whole 64-frame ring on block channel $82 (length 1+n on frame n, payload XORed with frameCount so a repeat run cannot pass on stale frames) while the parent drains and verifies it; expect `ipc PASS` ---
.var ipctestBase     = LoadBinary("../tasks-out/temp/ipctest.base.bin")
.var ipctestShift    = LoadBinary("../tasks-out/temp/ipctest.shift.bin")
.var ipctestCheck    = LoadBinary("../tasks-out/temp/ipctest.check.bin")
.var ipctestNameLen  = ipctestBase.get(13)
.var ipctestCodeSize = ipctestBase.getSize() - 256
.var ipctestFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < ipctestBase.getSize(); i++) {
    .if (((ipctestShift.get(i) & $FF) - (ipctestBase.get(i) & $FF)) == 1) {
        .eval ipctestFixups.add(i - 256)
    }
}
.print "ipctest: " + ipctestCodeSize + " bytes of code, " + ipctestFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < ipctestFixups.size(); f++) {
    .var idx = 256 + ipctestFixups.get(f)
    .if ((((ipctestBase.get(idx) & $FF) + 2) & $FF) != (ipctestCheck.get(idx) & $FF)) {
        .error "ipctest: fixup verify failed at code offset " + ipctestFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var ipctestFi = 0
.for (var i = 256; i < ipctestBase.getSize(); i++) {
    .if ((ipctestFi < ipctestFixups.size()) && (i - 256 == ipctestFixups.get(ipctestFi))) {
        .eval ipctestFi++
    } else {
        .if ((ipctestBase.get(i) & $FF) != (ipctestCheck.get(i) & $FF)) {
            .error "ipctest: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "ipctest: relocation verification OK"

.segmentdef ipctestFinal [outBin="../tasks-out/ipctest.bin"]
.segment ipctestFinal

// magic byte 1 (+0) is shared.
.fill 2, ipctestBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + ipctestNameLen, ipctestBase.get(2 + i)      // flags..libMask hi..name
    .word ipctestFixups.size()                          // fixup count (16-bit)
    .word 256 + ipctestCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + ipctestNameLen > 255) {
        .error "ipctest: header overflow"
    }
    .fill 255 - (18 + ipctestNameLen), 0                // pad up to the version byte
    .byte ipctestBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill ipctestCodeSize, ipctestBase.get(256 + i)         // code body
    .for (var f = 0; f < ipctestFixups.size(); f++) {
        .word ipctestFixups.get(f)
    }
    .word $FFFF

// --- sprdemo - no libs - eight bouncing balls: all 8 sprite slots, REU sheet art (ball.spr), wall + ball-ball collisions, one update per displayed frame ---
.var sprdemoBase     = LoadBinary("../tasks-out/temp/sprdemo.base.bin")
.var sprdemoShift    = LoadBinary("../tasks-out/temp/sprdemo.shift.bin")
.var sprdemoCheck    = LoadBinary("../tasks-out/temp/sprdemo.check.bin")
.var sprdemoNameLen  = sprdemoBase.get(13)
.var sprdemoCodeSize = sprdemoBase.getSize() - 256
.var sprdemoFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < sprdemoBase.getSize(); i++) {
    .if (((sprdemoShift.get(i) & $FF) - (sprdemoBase.get(i) & $FF)) == 1) {
        .eval sprdemoFixups.add(i - 256)
    }
}
.print "sprdemo: " + sprdemoCodeSize + " bytes of code, " + sprdemoFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < sprdemoFixups.size(); f++) {
    .var idx = 256 + sprdemoFixups.get(f)
    .if ((((sprdemoBase.get(idx) & $FF) + 2) & $FF) != (sprdemoCheck.get(idx) & $FF)) {
        .error "sprdemo: fixup verify failed at code offset " + sprdemoFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var sprdemoFi = 0
.for (var i = 256; i < sprdemoBase.getSize(); i++) {
    .if ((sprdemoFi < sprdemoFixups.size()) && (i - 256 == sprdemoFixups.get(sprdemoFi))) {
        .eval sprdemoFi++
    } else {
        .if ((sprdemoBase.get(i) & $FF) != (sprdemoCheck.get(i) & $FF)) {
            .error "sprdemo: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "sprdemo: relocation verification OK"

.segmentdef sprdemoFinal [outBin="../tasks-out/sprdemo.bin"]
.segment sprdemoFinal

// magic byte 1 (+0) is shared.
.fill 2, sprdemoBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + sprdemoNameLen, sprdemoBase.get(2 + i)      // flags..libMask hi..name
    .word sprdemoFixups.size()                          // fixup count (16-bit)
    .word 256 + sprdemoCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + sprdemoNameLen > 255) {
        .error "sprdemo: header overflow"
    }
    .fill 255 - (18 + sprdemoNameLen), 0                // pad up to the version byte
    .byte sprdemoBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill sprdemoCodeSize, sprdemoBase.get(256 + i)         // code body
    .for (var f = 0; f < sprdemoFixups.size(); f++) {
        .word sprdemoFixups.get(f)
    }
    .word $FFFF

// --- sprmult - libMask $1080 (sprite.lib + sprmult.lib): 16 VIRTUAL sprites on the 8 hardware slots -- the multiplexer demo and bench. Deterministic lattice of 16 coloured balls (index-derived positions and velocities, not kRandom), fixed-point bounce in the display window, one kSpriteVUpdate per displayed frame with a chained task hook that steps the border per event. q exits. docs/lib-sprmult.md ---
.var sprmultBase     = LoadBinary("../tasks-out/temp/sprmult.base.bin")
.var sprmultShift    = LoadBinary("../tasks-out/temp/sprmult.shift.bin")
.var sprmultCheck    = LoadBinary("../tasks-out/temp/sprmult.check.bin")
.var sprmultNameLen  = sprmultBase.get(13)
.var sprmultCodeSize = sprmultBase.getSize() - 256
.var sprmultFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < sprmultBase.getSize(); i++) {
    .if (((sprmultShift.get(i) & $FF) - (sprmultBase.get(i) & $FF)) == 1) {
        .eval sprmultFixups.add(i - 256)
    }
}
.print "sprmult: " + sprmultCodeSize + " bytes of code, " + sprmultFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < sprmultFixups.size(); f++) {
    .var idx = 256 + sprmultFixups.get(f)
    .if ((((sprmultBase.get(idx) & $FF) + 2) & $FF) != (sprmultCheck.get(idx) & $FF)) {
        .error "sprmult: fixup verify failed at code offset " + sprmultFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var sprmultFi = 0
.for (var i = 256; i < sprmultBase.getSize(); i++) {
    .if ((sprmultFi < sprmultFixups.size()) && (i - 256 == sprmultFixups.get(sprmultFi))) {
        .eval sprmultFi++
    } else {
        .if ((sprmultBase.get(i) & $FF) != (sprmultCheck.get(i) & $FF)) {
            .error "sprmult: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "sprmult: relocation verification OK"

.segmentdef sprmultFinal [outBin="../tasks-out/sprmult.bin"]
.segment sprmultFinal

// magic byte 1 (+0) is shared.
.fill 2, sprmultBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + sprmultNameLen, sprmultBase.get(2 + i)      // flags..libMask hi..name
    .word sprmultFixups.size()                          // fixup count (16-bit)
    .word 256 + sprmultCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + sprmultNameLen > 255) {
        .error "sprmult: header overflow"
    }
    .fill 255 - (18 + sprmultNameLen), 0                // pad up to the version byte
    .byte sprmultBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill sprmultCodeSize, sprmultBase.get(256 + i)         // code body
    .for (var f = 0; f < sprmultFixups.size(); f++) {
        .word sprmultFixups.get(f)
    }
    .word $FFFF

// --- godzi - no libs, KF_TAKES_ARGS, single-instance (owns the SID, so a second run is refused) - port of reference/godzi.asm + reference/main.asm: boat walker crosses x=256 (two overlapping layers, black rigging over a light-blue hull), Godzilla flaps between two poses (four slots, REU art boat.spr/godzi.spr, one update per displayed frame); spawns + restarts sidplay for music (commodo 2 in mode 1, fsonata 2 in mode 2), and on q kills it + spawns sidrst (killing a SID player leaves the chip holding its note) ---
.var godziBase     = LoadBinary("../tasks-out/temp/godzi.base.bin")
.var godziShift    = LoadBinary("../tasks-out/temp/godzi.shift.bin")
.var godziCheck    = LoadBinary("../tasks-out/temp/godzi.check.bin")
.var godziNameLen  = godziBase.get(13)
.var godziCodeSize = godziBase.getSize() - 256
.var godziFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < godziBase.getSize(); i++) {
    .if (((godziShift.get(i) & $FF) - (godziBase.get(i) & $FF)) == 1) {
        .eval godziFixups.add(i - 256)
    }
}
.print "godzi: " + godziCodeSize + " bytes of code, " + godziFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < godziFixups.size(); f++) {
    .var idx = 256 + godziFixups.get(f)
    .if ((((godziBase.get(idx) & $FF) + 2) & $FF) != (godziCheck.get(idx) & $FF)) {
        .error "godzi: fixup verify failed at code offset " + godziFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var godziFi = 0
.for (var i = 256; i < godziBase.getSize(); i++) {
    .if ((godziFi < godziFixups.size()) && (i - 256 == godziFixups.get(godziFi))) {
        .eval godziFi++
    } else {
        .if ((godziBase.get(i) & $FF) != (godziCheck.get(i) & $FF)) {
            .error "godzi: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "godzi: relocation verification OK"

.segmentdef godziFinal [outBin="../tasks-out/godzi.bin"]
.segment godziFinal

// magic byte 1 (+0) is shared.
.fill 2, godziBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + godziNameLen, godziBase.get(2 + i)      // flags..libMask hi..name
    .word godziFixups.size()                          // fixup count (16-bit)
    .word 256 + godziCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + godziNameLen > 255) {
        .error "godzi: header overflow"
    }
    .fill 255 - (18 + godziNameLen), 0                // pad up to the version byte
    .byte godziBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill godziCodeSize, godziBase.get(256 + i)         // code body
    .for (var f = 0; f < godziFixups.size(); f++) {
        .word godziFixups.get(f)
    }
    .word $FFFF

// --- gortris - KF_NOT_EVICTABLE ($41), libMask $0422 (filesys + sid + joy); port of wiebow/tetris.c64 (MIT) - a 10x20 board in the task image, the reference's own 4x4 piece frames and its Select/Animate/Block*/CheckLines/FlashLines/RemoveLines logic, rendered as 8-byte block glyphs; attract loop (4 screens on its 254-frame delay) -> level select (its 0-9 grid, flashing digit) -> play -> game over -> attract (the game over runs the reference's animation: the well fills with blocks a row a frame, is held full ~3 s, empties, and then the text is printed inside the well); hi scores = the reference's 3-entry table (7-char name + 3 BCD score bytes) kept in the REU FS as gortris.hi, shown on the select screen, checked at game over (a tie does not displace), with its own yielding name editor (kReadString spins) that types into the 7-cell field under the kernel's blinking block cursor (kEnableCursor/kBlinkReset; a key from kReadKey is a SCREEN CODE, so the letters are $01-$1A and a 'printable = >= $20' test discards all of them); this is why the task HOLDS filesys.lib for the session instead of handing it back like sidplay); level rule = its 10 lines/level, fall delay -4 per level floored at 4, line score x(level+1); music is sid.lib called DIRECTLY by a thread child it spawns (ZP $02-$0A declared by that child): the tune is kMalloc'd from the REU FS at startup (tetris.mus -- our own three-voice SID arrangement of the Tetris theme Korobeiniki: the melody and bass line were read from a MIDI made from a fan piano sheet (NinSheetMusic sheet 574, 'Tetris - A Theme (Korobeiniki)', piano arrangement by Olimar12345, credited there to Hirokazu Tanaka's game arrangement, Nintendo (C) 1989 -- see NOTICE), the chords fitted from the notes sounding, and the SID voicing, form and mix ours, by tools/gen-mus.py; because a `.sid` is a program, not a score, so no converter exists) -- that file plays ONCE (no HED/TAL loop in it) and the child passes kSidPlay repeats = 0 so the PLAYER repeats it, which is why `run sidplay tetris` stops after one pass; `m` toggles the music from any screen (the play panel shows 'music off', and the mute survives focus and mode changes because gtMusicStart refuses while gtMusOff is set), filesys.lib NOT handed back (kLibHold is one-way and the hi-score table has to be written), hushed on focus loss and the child reaped + buffer freed on exit; attract screens show for 1016 displayed frames (~20 s) each; owns the display + kbFocus; keys: , . move, a s turn, ENTER step down (1 a row), SPACE hard drop to the floor + settle (2 a row, this port's own move), p pause, q quit; also reads the reference's joystick (port 2 through joy.lib: UP rotate-CCW, DOWN soft drop, LEFT/RIGHT move, FIRE rotate-CW/start) and ports its INPUT repeat tuning -- INPUTDELAY 10 frames between repeats, halved for the drop keys, adjustable on the select screen with '-'/'+' ---
.var gortrisBase     = LoadBinary("../tasks-out/temp/gortris.base.bin")
.var gortrisShift    = LoadBinary("../tasks-out/temp/gortris.shift.bin")
.var gortrisCheck    = LoadBinary("../tasks-out/temp/gortris.check.bin")
.var gortrisNameLen  = gortrisBase.get(13)
.var gortrisCodeSize = gortrisBase.getSize() - 256
.var gortrisFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < gortrisBase.getSize(); i++) {
    .if (((gortrisShift.get(i) & $FF) - (gortrisBase.get(i) & $FF)) == 1) {
        .eval gortrisFixups.add(i - 256)
    }
}
.print "gortris: " + gortrisCodeSize + " bytes of code, " + gortrisFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < gortrisFixups.size(); f++) {
    .var idx = 256 + gortrisFixups.get(f)
    .if ((((gortrisBase.get(idx) & $FF) + 2) & $FF) != (gortrisCheck.get(idx) & $FF)) {
        .error "gortris: fixup verify failed at code offset " + gortrisFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var gortrisFi = 0
.for (var i = 256; i < gortrisBase.getSize(); i++) {
    .if ((gortrisFi < gortrisFixups.size()) && (i - 256 == gortrisFixups.get(gortrisFi))) {
        .eval gortrisFi++
    } else {
        .if ((gortrisBase.get(i) & $FF) != (gortrisCheck.get(i) & $FF)) {
            .error "gortris: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "gortris: relocation verification OK"

.segmentdef gortrisFinal [outBin="../tasks-out/gortris.bin"]
.segment gortrisFinal

// magic byte 1 (+0) is shared.
.fill 2, gortrisBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + gortrisNameLen, gortrisBase.get(2 + i)      // flags..libMask hi..name
    .word gortrisFixups.size()                          // fixup count (16-bit)
    .word 256 + gortrisCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + gortrisNameLen > 255) {
        .error "gortris: header overflow"
    }
    .fill 255 - (18 + gortrisNameLen), 0                // pad up to the version byte
    .byte gortrisBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill gortrisCodeSize, gortrisBase.get(256 + i)         // code body
    .for (var f = 0; f < gortrisFixups.size(); f++) {
        .word gortrisFixups.get(f)
    }
    .word $FFFF

// --- grknoid - KF_NOT_EVICTABLE ($41), libMask $04A2 (sprite.lib + filesys.lib + sid.lib + joy.lib) - gorkanoid, an Arkanoid/Breakout game: a paddle sprite (gkpad.spr, x-expanded 24->48px) under a wall of glyph bricks on the task's own hires-text surface; the wall is a 48-entry byte array in the task image (0 = a gap, 1-3 = the hits to break the brick) and is the AUTHORITY -- the drawn cells are presentation and nothing reads the surface back; the paddle follows the HELD key (kernel data keybHeld, a LEVEL) one step per DISPLAYED frame, with the step ACCELERATING 1 -> 3 px while the same direction is held (16 displayed frames a gear, reset by a release or a reversal), with 'j' 'k' SPACE and the port-2 joystick (read through joy.lib, bits tested individually) feeding one input byte, and the buttons taken from its newly-down bits; the paddle's x is stored as an offset from its left stop so the whole run fits one byte and kSpritePos's ninth bit is the carry out of the same add; the ball is sprite 1 (gkball.spr, an 8x8 disc in the sheet's TOP-LEFT corner so the sprite position IS the box -- 8 because a 6px box can only be a rounded square) flown in 8.8 fixed point -- x three bytes because 24..344 does not fit one, y two, velocities signed with the sign carried above the fraction, integration an adc chain and a bounce a two's-complement negation; the paddle's angle comes from the hit offset scaled by 8, floored at $0060 so the ball can never climb straight up, plus THE ENGLISH: half the paddle's speed added when it is moving into the ball, using the direction it ACTUALLY travelled (a paddle held against a wall contributes nothing); the bricks are 8 to a row, 4 cells each, so a row is exactly 32px and a level table row is exactly FOUR nibble-packed bytes (two bricks a byte, the left one low -- $11 is two one-hit bricks, and the five levels are six source lines each that ARE the wall); a brick's colour carries BOTH its damage and its position -- the table is indexed by hit points*2 + the column parity, so each hit-point group owns a PAIR of alternating hues (red/orange 3 hits, light green/green 2, yellow/cyan 1); the ball's brick test takes the 2x2 cell block at the ball's own cell, first hit wins, and reverses vx when the hit cell's COLUMN differs from the ball's CENTRE cell and vy when its ROW does (a corner does both) -- the reference this is ported from reversed only vy and so could never break a brick with the ball's side; a hit pays 5 when it only cracks a brick and 10 x the level when it breaks one, kept in 16-bit BINARY and printed by repeated subtraction, never in decimal mode (the timer IRQ does arithmetic, and a keyboard scan landing inside a `sed` window computes a wrong key index -- one of the wrong keys is q, which quits); the frame wall and the HUD are drawn once and no rule ever writes the last row; the game is a MODE MACHINE (attract, play, over) and the attract loop is the only place the controls are shown -- four screens on a 1016-frame delay inside a closed box that covers the whole surface, any key starting a game (and the closed box's bottom edge has to go through kBlitChar, because a print into the last cell of the last row wraps and scrolls the whole surface); five lives, a drawn DEATH LINE across the field's floor (the last pixel line of the cell row GK_BALL_DEADY names, one pixel line per cell through gkGlyphDead), and a game over that is a SHELL screen -- the field cleared, the same box up -- which checks the run's score against gortris's own three-row BCD table (grknoid.hi in the REU FS, the name typed into the row under the kernel's block cursor, saved find-delete-save because the FS delete is a tombstone); the kernel's key queue is consumed only by a LATCH that waits for the keys to be released first (a per-frame idle test drains the very press it is waiting for), and the game-over screen drops back to the attract loop on its own after GK_RETURN_DELAY of an idle keyboard and a displayed surface, while the NAME ENTRY never times out at all (it is a data-entry step: RETURN is what commits the typed name, and the save runs only after it, so the screen waits for the player rather than storing something they never finished); the ball's colour PULSES through the palette's greys (white, light, medium, dark, and back) one shade every 8 displayed frames, stepped from the ball's own frame tail so it freezes with the game and costs one kSpriteReg per shade rather than per frame; the SERVE'S SPEED RAMPS WITH THE LEVEL -- gkLaunch takes vx from gkVxTab (level 1 is the GK_VXMIN floor, +$18 a level, so level 5 is exactly twice level 1) and DERIVES vy as -2 * vx, which holds the launch angle at 26.6 degrees from the vertical on every level, capped by GK_VYMAX ($0180 = 1.5 px/frame, the number gkBallPaddle's y-band proof already assumes) with four asserts pinning the shape so a steeper ramp fails the build instead of the play test, and the level is on the HUD as lv at column 34 with its digit at 37 because a ramped speed a player cannot see is indistinguishable from a bounce going well; and the music is THREE CGSC tunes (katmand/immig/firstdt -- the Compute's Gazette Sid Collection, the archive written for the Sidplayer sid.lib ports) played one per mode by a thread child the task spawns and reaps: katmand in the attract loop, immig in a game, and firstdt ONCE at game over, after which the child hands the attract tune back by itself; the task kMallocs ONE 18-page tune buffer at startup and keeps it for the whole session, sized for the largest tune (katmand); the child loads each mode's tune INTO that buffer, so nothing is allocated or freed on a mode change (a per-tune malloc/free cycle fragments the pool, and an 18-page request then cannot be satisfied), and filesys.lib stays held for the whole session because the score table is written and the child reads a tune file on every switch; a SID the child is REFUSED (another task owns the chip) is not a failure -- the tune is KEPT and the play is retried about once a second, so the music returns by itself, while a tune that will not LOAD -- missing, unreadable, or longer than the buffer -- falls back to the attract tune and then goes quiet WITHOUT a retry, because a kMalloc retry can evict another task; the game-over screen's tune is its CLOCK: it waits for the one-shot to finish (the child sets gkMusDone) and leaves then, or at once on a key, and GK_RETURN_DELAY is only the fallback for a screen with no tune to wait for; losing the display freezes the game (no mode step, keybHeld kept in step, q focused-only) but does NOT hush the music, deliberately unlike gortris ---
.var grknoidBase     = LoadBinary("../tasks-out/temp/grknoid.base.bin")
.var grknoidShift    = LoadBinary("../tasks-out/temp/grknoid.shift.bin")
.var grknoidCheck    = LoadBinary("../tasks-out/temp/grknoid.check.bin")
.var grknoidNameLen  = grknoidBase.get(13)
.var grknoidCodeSize = grknoidBase.getSize() - 256
.var grknoidFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < grknoidBase.getSize(); i++) {
    .if (((grknoidShift.get(i) & $FF) - (grknoidBase.get(i) & $FF)) == 1) {
        .eval grknoidFixups.add(i - 256)
    }
}
.print "grknoid: " + grknoidCodeSize + " bytes of code, " + grknoidFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < grknoidFixups.size(); f++) {
    .var idx = 256 + grknoidFixups.get(f)
    .if ((((grknoidBase.get(idx) & $FF) + 2) & $FF) != (grknoidCheck.get(idx) & $FF)) {
        .error "grknoid: fixup verify failed at code offset " + grknoidFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var grknoidFi = 0
.for (var i = 256; i < grknoidBase.getSize(); i++) {
    .if ((grknoidFi < grknoidFixups.size()) && (i - 256 == grknoidFixups.get(grknoidFi))) {
        .eval grknoidFi++
    } else {
        .if ((grknoidBase.get(i) & $FF) != (grknoidCheck.get(i) & $FF)) {
            .error "grknoid: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "grknoid: relocation verification OK"

.segmentdef grknoidFinal [outBin="../tasks-out/grknoid.bin"]
.segment grknoidFinal

// magic byte 1 (+0) is shared.
.fill 2, grknoidBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + grknoidNameLen, grknoidBase.get(2 + i)      // flags..libMask hi..name
    .word grknoidFixups.size()                          // fixup count (16-bit)
    .word 256 + grknoidCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + grknoidNameLen > 255) {
        .error "grknoid: header overflow"
    }
    .fill 255 - (18 + grknoidNameLen), 0                // pad up to the version byte
    .byte grknoidBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill grknoidCodeSize, grknoidBase.get(256 + i)         // code body
    .for (var f = 0; f < grknoidFixups.size(); f++) {
        .word grknoidFixups.get(f)
    }
    .word $FFFF

// --- grview - KF_TAKES_ARGS - the .pic viewer: `run grview hires` opens hires.pic (the suffix is appended, as sidplay appends .mus, so the base name is <= 7); 'm' reinterprets the same bytes in the other mode and any other key exits; a failure takes a screen of its own and waits for a key, sidplay-style; declares gfx.lib + filesys.lib ---
.var grviewBase     = LoadBinary("../tasks-out/temp/grview.base.bin")
.var grviewShift    = LoadBinary("../tasks-out/temp/grview.shift.bin")
.var grviewCheck    = LoadBinary("../tasks-out/temp/grview.check.bin")
.var grviewNameLen  = grviewBase.get(13)
.var grviewCodeSize = grviewBase.getSize() - 256
.var grviewFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < grviewBase.getSize(); i++) {
    .if (((grviewShift.get(i) & $FF) - (grviewBase.get(i) & $FF)) == 1) {
        .eval grviewFixups.add(i - 256)
    }
}
.print "grview: " + grviewCodeSize + " bytes of code, " + grviewFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < grviewFixups.size(); f++) {
    .var idx = 256 + grviewFixups.get(f)
    .if ((((grviewBase.get(idx) & $FF) + 2) & $FF) != (grviewCheck.get(idx) & $FF)) {
        .error "grview: fixup verify failed at code offset " + grviewFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var grviewFi = 0
.for (var i = 256; i < grviewBase.getSize(); i++) {
    .if ((grviewFi < grviewFixups.size()) && (i - 256 == grviewFixups.get(grviewFi))) {
        .eval grviewFi++
    } else {
        .if ((grviewBase.get(i) & $FF) != (grviewCheck.get(i) & $FF)) {
            .error "grview: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "grview: relocation verification OK"

.segmentdef grviewFinal [outBin="../tasks-out/grview.bin"]
.segment grviewFinal

// magic byte 1 (+0) is shared.
.fill 2, grviewBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + grviewNameLen, grviewBase.get(2 + i)      // flags..libMask hi..name
    .word grviewFixups.size()                          // fixup count (16-bit)
    .word 256 + grviewCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + grviewNameLen > 255) {
        .error "grview: header overflow"
    }
    .fill 255 - (18 + grviewNameLen), 0                // pad up to the version byte
    .byte grviewBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill grviewCodeSize, grviewBase.get(256 + i)         // code body
    .for (var f = 0; f < grviewFixups.size(); f++) {
        .word grviewFixups.get(f)
    }
    .word $FFFF

// --- grpaint - KF_TAKES_ARGS, SINGLE-INSTANCE (NOT KF_RE_RUNNABLE: its 69-page live footprint means two copies plus the shell are the whole pool, so a second run would evict the copy that is running) - the 1351 paint program. The mouseKind gate comes first (off -> a screen of its OWN with a dark grey border, '? mouse off - run mouse 1351', held until a key -- the sidplay pattern, never a shared-shell print), then kAllocScreen takes a bitmap canvas in the MODE AND PALETTE the run resolved (the colour arguments for a new picture, the file's own header for a load, both settled BEFORE the alloc so the surface is never re-coloured afterwards) and the alloc hands it back already cleared, kDisableCursor + the SEI-wrapped kBlinkReset/kSwitchView hand-over shows it without baking the shell's blink block. The pointer is TWO SPRITES stamping ONE shape: pointer.spr carries two hires frames of the classic arrow-pointer silhouette, frame 0 the interior taking the ink (and, while the palette is up, the colour of the swatch under the pointer) and frame 1 the ring taking a FIXED colour, each bound once via kSpriteSheet (a sheet record is per sprite, so the one file needs two calls); it is positioned once per DISPLAYED frame off frameCount at sprite (canvas x + 24, canvas y + 50) -- the window's left edge and its first raster line -- moved by mouse.lib's SIGNED deltas (MOUSE_READ -> kArg+MOUSE_DELTA_*, the y one negated because the 1351's y runs opposite to the screen's), clamped to 0..319 by 0..199. The per-frame reading is not trusted on its own: the pot noise makes a sample read one count high, so the frame is followed as offsets from its first sample and moved by the change in their MINIMUM, which is the reading with no noise on it. Painting: the left button (PA4 of $DC00, the fire line, ACTIVE LOW) draws the segment from where the previous frame's stroke ended to where this frame moved the pointer, one kPlot per pixel -- kPlot is the call that commits a cell's matrix high nibble, so in hires the stroke shows the ink. The walk is the task's own Bresenham with the error held below the major span, which draws a line steeper than 45 degrees as the run of pixels it is rather than a dotted diagonal; a press is an EVENT, so a click marks exactly one pixel, and a pointer moved with the button up writes nothing. Both endpoints are clamped, and the walk only steps towards the destination, so no clip is needed anywhere. 'q' ASKS BEFORE IT LOSES WORK: with the canvas as the file holds it, 'q' drains the key queue, clears the sprite enable and SYS_EXITs (no kFreeScreen) at once; with something drawn since the last save, the first 'q' only raises the band if it is down and starts the SAVE tile FLASHING (gpFlash: once a frame, phase from one bit of frameCount -- 32 frames each way, 0.8 Hz -- re-reading the band's matrix from its file and re-marking on a change), and it is the SAVE tile's own press -- which saves and stays, clearing both GP_WARN and the flash -- or 'q' again WHILE THE BAND IS UP (gpQuitAsk, GP_WARN: a dismissed band is a question nobody can see, so the next 'q' raises it again) that ends it. The palette (step 4.6) is the right button HELD: the canvas's BOTTOM TWO cell rows become a full-width UI band, with the sixteen 8x8-cell swatches filling its left 8 cells across BOTH rows -- colours 0-7 along the top, 8-15 along the bottom, in the order of the C64 palette (the swatch IS its colour). The band is two CELL rows -- a bitmap's cells are its memory, so a cell row of the screen is a contiguous 320-byte run and the band's two are one run of 640 -- and WHAT GOES IN IS A FILE: gpui.bin holds the band's own 640 pixel bytes then its 80 matrix bytes, built by tools/gen-ui.py from assets/ui/gpui.txt, so the task holds no picture and composes nothing. The right button keeps the band with two REU DMAs (gpDma: 640 pixel bytes at $3CC0 and 80 matrix bytes at $0798 into bank 0 $D000/$D280, free there so the filesystem loses no capacity), reads the file's two halves straight into those same addresses (kReuOpen at spawn for BOTH modes -- gpui.bin and gpuimc.bin, a record each, selected by GP_MODE through gpUiRecOfs, so no press ever scans the directory, because a scan inside a press is a frame the pointer is not sampled over and a click can vanish in it -- then kReuReadAt), and the release puts the saved two runs back. Nothing in the band is ever written while the pointer moves over it: a swatch's colour IS its cell's matrix nibble, so a highlight drawn there would draw over the colour it marks -- the feedback is the pointer's INTERIOR, which takes the colour of the swatch under it (and the current ink off the palette). The release takes that colour as the ink, colours the interior with it and puts the band back; released off the palette it takes nothing. A press ON THE BAND but not on anything DRAWN is a press off the UI and puts the band away: in HIRES the four slot-chip columns are empty band, so the hit test offers no entry there rather than an entry whose press takes nothing. The pointer's ring is a FIXED colour, so the pointer stays visible even at ink 0. The tool tiles sit at the palette's right, each a 2x2-cell square: the PENCIL first -- it is what a fresh canvas starts with, so the default is the leftmost tile -- then the line, the box and the filled box. A tile's entry number (16 and up, counted on from the swatches) minus 16 IS its tool number, which is what makes the picker's arithmetic a subtraction and the mark's the same addition back. Each tile's picture carries its own 1px border with the tool's shape inside it, clear of the border, and the tool in use is told apart by COLOUR -- its four cells go white where the image holds them grey. The shape tools work click to click: the first click anchors and marks its pixel, the second draws from it. What the drawing click leaves behind is the tool's own business -- the LINE keeps the end it drew to, so EVERY click after the first draws from where the last line ended and a run of lines is one click each, while the BOX and the FILLED BOX CONSUME their anchor, so a rectangle is two clicks, every time. The line is drawn with the SAME Bresenham the pencil uses (the anchor becomes GP_LAST and gpSeg commits it, so one walk serves both tools). The box and the filled box hand kBox/kFillBox the two corners sorted into kArg (X1, Y1, width, height; the x pair a signed 16-bit difference, the y pair an unsigned compare of the two rows), and then colour their cells themselves: kLine, kBox and kFillBox all go through gxPix, which writes the PIXEL only, so the matrix nibble that decides what colour the shape shows is written by a walk of the CELL grid, one kPlot per cell -- the outline's two edge columns and two edge rows, every row for the fill. The walk's state (GP_WK_*: the two edges, the two rows, the cell counts and the live counters) cannot live in kArg, because kPlot clobbers it between two cells. A held button cannot commit twice, which is why the LEFT button keeps a previous-frame byte (GP_PREV) while the right button deliberately does not need one. Only the display owner may open the palette (it reads the framebuffer directly), a stroke in progress blocks it for the PENCIL only (a shape tool draws nothing until its second click), and a left press closes the palette before it draws. The canvas's matrix is filled from the palette at alloc -- (ink << 4) | paper in hires, where a cell's colour IS its matrix nibbles. Every mark is then CLAIMED (gpClaim, step 4.15): in MC kPlot writes the pixel's 2-bit VALUE only and the colour it shows is the cell's own byte, so the mark gives the cell the pen's colour for that value (the high nibble for value 1, the low one for 2, the colour RAM for 3, nothing for 0 -- $D021 is one register) and keeps the cell's other colour, exactly as the hires mark keeps the paper. That is what makes a stroke come out in the pen's colour on a loaded picture, whose cells carry their own two colours; kPlot running first, the shape walks claiming through gpCellMark, and a whole-canvas fill (gpCells) writing the same byte are what keep the two in step. The flood fill claims no cell: kFloodFill reports no list of the cells it filled. The command line is 'run grpaint <base> [border paper ink | border bg c1 c2 c3]': the COUNT of the values is the mode (three hires, five MC, none for the black-and-white defaults, anything else refused), a picture that already exists is a load whose own mode and colours win and which therefore refuses a colour argument, and the base name is at most 7 characters with no dot. UNDO AND REDO (steps 4.9/4.10): a ring of six canvas states in the REU's top full bank, $FB0000-$FBFFFF (bank 251), which reuFsCapacity stops one bank short of the top to reserve, so the filesystem can never grow into it -- a machine with fewer than 252 banks has no such bank and gets no history at all (gpUndoCap refuses and nothing is written). A state is a .pic PAYLOAD (gpPicTab's three regions at a file's own offsets, so a snapshot is three DMAs of the canvas's addresses) plus the mode and the four palette colours; six states are five steps each way and the seventh push drops the oldest. The ring holds the states EITHER SIDE of the one on screen, which is what makes redo the same walk as undo. GP_U_HEAD is the state the canvas IS: every action that changes it ends in gpUndoPush (a stroke's release, the line's SECOND click, a shape's commit, the fill, a text entry put away with the caret off the canvas, and the CLEAR tile, an MC palette press and the MODE tile through gpUndoPushBand, which takes the band down for the snapshot because its own rows are the canvas's bottom two). The push stores the canvas after the state on screen, so a new action after an undo DISCARDS the redo tail, and a mark that is on the canvas but not in a state (the line's anchor click, a stroke still under the button) is taken off first by gpDropMark -- it is not a step, so it never enters the ring, and the press that took it off stops there (C=1), so a step never takes off the unfinished mark and the action before it together. A step restores the pixels, the cells, the mode and the palette, and sets GP_DIRTY -- and never the pen: the tool, the ink, the slot and the value are the user's, not the picture's. Every entry point is display-guarded, since a snapshot READS the framebuffer, the matrix and the colour RAM, which are the canvas only while it is the surface on screen. The gestures are u and r on the keyboard (the text pen has the keys while it is down) and the band's two arrows: undo across its TOP cell row and redo across the bottom one, in the last two columns -- 16x8 each and STACKED, because a full 16x16 icon would want four columns and only two are free after the tiles and the four slot chips, so the picker reads the band's ROW there rather than its column, and either arrow is MARKED WHITE while the ring has a step that way (HEAD against GP_U_OLD and GP_U_NEW, folded into gpMark so every path that re-reads the band's matrix marks them). A mark that no state holds -- the line's anchor click, a stroke still under the button -- is NOT a step: it colours no arrow, it never enters the ring, and it is taken off by gpDropMark, which shows HEAD again (HEAD does not contain it) with GP_DRAW cleared and C=1 so a step press stops there (one press one thing; the next press is the step). The band's own opening drops a LINE's waiting anchor before it reads the band, so the arrows always describe the ring, while the band comes back at the step's shared tail. Declares sprite.lib + mouse.lib + gfx.lib + filesys.lib ---
.var grpaintBase     = LoadBinary("../tasks-out/temp/grpaint.base.bin")
.var grpaintShift    = LoadBinary("../tasks-out/temp/grpaint.shift.bin")
.var grpaintCheck    = LoadBinary("../tasks-out/temp/grpaint.check.bin")
.var grpaintNameLen  = grpaintBase.get(13)
.var grpaintCodeSize = grpaintBase.getSize() - 256
.var grpaintFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < grpaintBase.getSize(); i++) {
    .if (((grpaintShift.get(i) & $FF) - (grpaintBase.get(i) & $FF)) == 1) {
        .eval grpaintFixups.add(i - 256)
    }
}
.print "grpaint: " + grpaintCodeSize + " bytes of code, " + grpaintFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < grpaintFixups.size(); f++) {
    .var idx = 256 + grpaintFixups.get(f)
    .if ((((grpaintBase.get(idx) & $FF) + 2) & $FF) != (grpaintCheck.get(idx) & $FF)) {
        .error "grpaint: fixup verify failed at code offset " + grpaintFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var grpaintFi = 0
.for (var i = 256; i < grpaintBase.getSize(); i++) {
    .if ((grpaintFi < grpaintFixups.size()) && (i - 256 == grpaintFixups.get(grpaintFi))) {
        .eval grpaintFi++
    } else {
        .if ((grpaintBase.get(i) & $FF) != (grpaintCheck.get(i) & $FF)) {
            .error "grpaint: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "grpaint: relocation verification OK"

.segmentdef grpaintFinal [outBin="../tasks-out/grpaint.bin"]
.segment grpaintFinal

// magic byte 1 (+0) is shared.
.fill 2, grpaintBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + grpaintNameLen, grpaintBase.get(2 + i)      // flags..libMask hi..name
    .word grpaintFixups.size()                          // fixup count (16-bit)
    .word 256 + grpaintCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + grpaintNameLen > 255) {
        .error "grpaint: header overflow"
    }
    .fill 255 - (18 + grpaintNameLen), 0                // pad up to the version byte
    .byte grpaintBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill grpaintCodeSize, grpaintBase.get(256 + i)         // code body
    .for (var f = 0; f < grpaintFixups.size(); f++) {
        .word grpaintFixups.get(f)
    }
    .word $FFFF

// --- granim - KF_TAKES_ARGS - the REU animation film player: `run granim llama` opens llama.inf (the suffix appended in place, like grview's, so the base name is <= 7) and plays the chunks it names. The manifest carries the rate, the palette, the frame count, the chunk shape and the first chunk's name, so the task knows no particular film; the chunk number is bumped IN PLACE in that name, so no number is ever formatted on the machine. A chunk is a run of whole .pic records and a frame goes straight to $0400/$D800/$2000 in six kReuReadAt calls of at most 2000 bytes, and THE ORDER IS MATRIX, COLOUR RAM, THEN PIXELS TOP ROW DOWN -- that order is what makes a whole-screen rewrite tear-free, because the beam reads a line's matrix and colour before that line's pixels, so every write lands ahead of the beam instead of behind it (the frame does not fit the border window and does not need to: 10,000 cycles of DMA against a 12,600-cycle visible period, the beam consuming 40 bytes a line where this writes 63). The clock is frameCount, the display's own 50.1 Hz, never the scheduler tick, with a fractional accumulator whose step is the film's own rate -- so 24 fps alternates two and three display frames a film frame instead of drifting into a stutter. Losing the display to an F-key switch PAUSES the film rather than writing a frame into another task's surface, and it resumes from the next frame because the one on show is the one that was saved. 'q' exits, SPACE holds it, '+'/'-' change speed (the accumulator's step is the rate shifted); a failure takes a screen of its own and waits for a key, sidplay-style; declares gfx.lib + filesys.lib ---
.var granimBase     = LoadBinary("../tasks-out/temp/granim.base.bin")
.var granimShift    = LoadBinary("../tasks-out/temp/granim.shift.bin")
.var granimCheck    = LoadBinary("../tasks-out/temp/granim.check.bin")
.var granimNameLen  = granimBase.get(13)
.var granimCodeSize = granimBase.getSize() - 256
.var granimFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < granimBase.getSize(); i++) {
    .if (((granimShift.get(i) & $FF) - (granimBase.get(i) & $FF)) == 1) {
        .eval granimFixups.add(i - 256)
    }
}
.print "granim: " + granimCodeSize + " bytes of code, " + granimFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < granimFixups.size(); f++) {
    .var idx = 256 + granimFixups.get(f)
    .if ((((granimBase.get(idx) & $FF) + 2) & $FF) != (granimCheck.get(idx) & $FF)) {
        .error "granim: fixup verify failed at code offset " + granimFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var granimFi = 0
.for (var i = 256; i < granimBase.getSize(); i++) {
    .if ((granimFi < granimFixups.size()) && (i - 256 == granimFixups.get(granimFi))) {
        .eval granimFi++
    } else {
        .if ((granimBase.get(i) & $FF) != (granimCheck.get(i) & $FF)) {
            .error "granim: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "granim: relocation verification OK"

.segmentdef granimFinal [outBin="../tasks-out/granim.bin"]
.segment granimFinal

// magic byte 1 (+0) is shared.
.fill 2, granimBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + granimNameLen, granimBase.get(2 + i)      // flags..libMask hi..name
    .word granimFixups.size()                          // fixup count (16-bit)
    .word 256 + granimCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + granimNameLen > 255) {
        .error "granim: header overflow"
    }
    .fill 255 - (18 + granimNameLen), 0                // pad up to the version byte
    .byte granimBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill granimCodeSize, granimBase.get(256 + i)         // code body
    .for (var f = 0; f < granimFixups.size(); f++) {
        .word granimFixups.get(f)
    }
    .word $FFFF

// --- musedit - KF_TAKES_ARGS + KF_NOT_EVICTABLE ($49) - the tracker-style .mus editor; declares ZP $0B-$EA (224 bytes: the state the walk, the draw and the key loop touch most, which is what keeps its code image inside the pool) and leaves $02-$0A to sid.lib's scratch; libMask $23A2 (filesys + sid + overlay lazy, sprite + mouse eager); the screen, the layout and the eight-octave piano are drawn with the routed fixed-cell writers; five overlays in one 2304-byte window (the note edits, the row deletes and armed duration, the command picker/bar prompt/link, startup and the tune file, playback and the dots) ---
.var museditBase     = LoadBinary("../tasks-out/temp/musedit.base.bin")
.var museditShift    = LoadBinary("../tasks-out/temp/musedit.shift.bin")
.var museditCheck    = LoadBinary("../tasks-out/temp/musedit.check.bin")
.var museditNameLen  = museditBase.get(13)
.var museditCodeSize = museditBase.getSize() - 256
.var museditFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < museditBase.getSize(); i++) {
    .if (((museditShift.get(i) & $FF) - (museditBase.get(i) & $FF)) == 1) {
        .eval museditFixups.add(i - 256)
    }
}
.print "musedit: " + museditCodeSize + " bytes of code, " + museditFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < museditFixups.size(); f++) {
    .var idx = 256 + museditFixups.get(f)
    .if ((((museditBase.get(idx) & $FF) + 2) & $FF) != (museditCheck.get(idx) & $FF)) {
        .error "musedit: fixup verify failed at code offset " + museditFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var museditFi = 0
.for (var i = 256; i < museditBase.getSize(); i++) {
    .if ((museditFi < museditFixups.size()) && (i - 256 == museditFixups.get(museditFi))) {
        .eval museditFi++
    } else {
        .if ((museditBase.get(i) & $FF) != (museditCheck.get(i) & $FF)) {
            .error "musedit: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "musedit: relocation verification OK"

// --- overlays (writing-relocatable-tasks.md section 16) ---
.var museditMeta     = LoadBinary("../tasks-out/temp/musedit.ovmeta.base.bin")
.var museditWinOff   = (museditMeta.get(0) & $FF) | ((museditMeta.get(1) & $FF) << 8)
.var museditStampOff = (museditMeta.get(2) & $FF) | ((museditMeta.get(3) & $FF) << 8)
.var museditWinSize  = (museditMeta.get(4) & $FF) | ((museditMeta.get(5) & $FF) << 8)
.var museditWinEnd   = (museditMeta.get(20) & $FF) | ((museditMeta.get(21) & $FF) << 8)
.if (museditWinEnd - museditWinOff != museditWinSize) { .error "musedit: the window reserves " + (museditWinEnd - museditWinOff) + " bytes, not the manifest's " + museditWinSize }
.if (museditWinOff + museditWinSize > museditCodeSize) { .error "musedit: the window runs past the code" }
.if (museditStampOff + 2 > museditCodeSize) { .error "musedit: the stamp word is not in the code" }
.if ((museditStampOff + 2 > museditWinOff) && (museditStampOff < museditWinOff + museditWinSize)) { .error "musedit: the stamp word is inside the window" }
.var museditOvBodies = List()
.var museditOvFix    = List()
.var museditOv0Base  = LoadBinary("../tasks-out/temp/musedit.ov0.base.bin")
.var museditOv0Shift = LoadBinary("../tasks-out/temp/musedit.ov0.shift.bin")
.var museditOv0Check = LoadBinary("../tasks-out/temp/musedit.ov0.check.bin")
.var museditOv0Fix   = List()
.if (museditOv0Base.getSize() > museditWinSize) { .error "musedit: overlay 0 is longer than the window" }
.for (var i = 0; i < museditOv0Base.getSize(); i++) {
    .if (((museditOv0Shift.get(i) & $FF) - (museditOv0Base.get(i) & $FF)) == 1) { .eval museditOv0Fix.add(i) }
}
.var museditOv0Fi = 0
.for (var i = 0; i < museditOv0Base.getSize(); i++) {
    .if ((museditOv0Fi < museditOv0Fix.size()) && (i == museditOv0Fix.get(museditOv0Fi))) {
        .if ((((museditOv0Base.get(i) & $FF) + 2) & $FF) != (museditOv0Check.get(i) & $FF)) { .error "musedit: overlay 0 fixup verify failed at offset " + i }
        .eval museditOv0Fi++
    } else {
        .if ((museditOv0Base.get(i) & $FF) != (museditOv0Check.get(i) & $FF)) { .error "musedit: overlay 0 non-fixup byte changed at offset " + i }
    }
}
.eval museditOvBodies.add(museditOv0Base)
.eval museditOvFix.add(museditOv0Fix)
.print "musedit: overlay 0: " + museditOv0Base.getSize() + " bytes, " + museditOv0Fix.size() + " fixups, relocation verification OK"
.var museditOv1Base  = LoadBinary("../tasks-out/temp/musedit.ov1.base.bin")
.var museditOv1Shift = LoadBinary("../tasks-out/temp/musedit.ov1.shift.bin")
.var museditOv1Check = LoadBinary("../tasks-out/temp/musedit.ov1.check.bin")
.var museditOv1Fix   = List()
.if (museditOv1Base.getSize() > museditWinSize) { .error "musedit: overlay 1 is longer than the window" }
.for (var i = 0; i < museditOv1Base.getSize(); i++) {
    .if (((museditOv1Shift.get(i) & $FF) - (museditOv1Base.get(i) & $FF)) == 1) { .eval museditOv1Fix.add(i) }
}
.var museditOv1Fi = 0
.for (var i = 0; i < museditOv1Base.getSize(); i++) {
    .if ((museditOv1Fi < museditOv1Fix.size()) && (i == museditOv1Fix.get(museditOv1Fi))) {
        .if ((((museditOv1Base.get(i) & $FF) + 2) & $FF) != (museditOv1Check.get(i) & $FF)) { .error "musedit: overlay 1 fixup verify failed at offset " + i }
        .eval museditOv1Fi++
    } else {
        .if ((museditOv1Base.get(i) & $FF) != (museditOv1Check.get(i) & $FF)) { .error "musedit: overlay 1 non-fixup byte changed at offset " + i }
    }
}
.eval museditOvBodies.add(museditOv1Base)
.eval museditOvFix.add(museditOv1Fix)
.print "musedit: overlay 1: " + museditOv1Base.getSize() + " bytes, " + museditOv1Fix.size() + " fixups, relocation verification OK"
.var museditOv2Base  = LoadBinary("../tasks-out/temp/musedit.ov2.base.bin")
.var museditOv2Shift = LoadBinary("../tasks-out/temp/musedit.ov2.shift.bin")
.var museditOv2Check = LoadBinary("../tasks-out/temp/musedit.ov2.check.bin")
.var museditOv2Fix   = List()
.if (museditOv2Base.getSize() > museditWinSize) { .error "musedit: overlay 2 is longer than the window" }
.for (var i = 0; i < museditOv2Base.getSize(); i++) {
    .if (((museditOv2Shift.get(i) & $FF) - (museditOv2Base.get(i) & $FF)) == 1) { .eval museditOv2Fix.add(i) }
}
.var museditOv2Fi = 0
.for (var i = 0; i < museditOv2Base.getSize(); i++) {
    .if ((museditOv2Fi < museditOv2Fix.size()) && (i == museditOv2Fix.get(museditOv2Fi))) {
        .if ((((museditOv2Base.get(i) & $FF) + 2) & $FF) != (museditOv2Check.get(i) & $FF)) { .error "musedit: overlay 2 fixup verify failed at offset " + i }
        .eval museditOv2Fi++
    } else {
        .if ((museditOv2Base.get(i) & $FF) != (museditOv2Check.get(i) & $FF)) { .error "musedit: overlay 2 non-fixup byte changed at offset " + i }
    }
}
.eval museditOvBodies.add(museditOv2Base)
.eval museditOvFix.add(museditOv2Fix)
.print "musedit: overlay 2: " + museditOv2Base.getSize() + " bytes, " + museditOv2Fix.size() + " fixups, relocation verification OK"
.var museditOv3Base  = LoadBinary("../tasks-out/temp/musedit.ov3.base.bin")
.var museditOv3Shift = LoadBinary("../tasks-out/temp/musedit.ov3.shift.bin")
.var museditOv3Check = LoadBinary("../tasks-out/temp/musedit.ov3.check.bin")
.var museditOv3Fix   = List()
.if (museditOv3Base.getSize() > museditWinSize) { .error "musedit: overlay 3 is longer than the window" }
.for (var i = 0; i < museditOv3Base.getSize(); i++) {
    .if (((museditOv3Shift.get(i) & $FF) - (museditOv3Base.get(i) & $FF)) == 1) { .eval museditOv3Fix.add(i) }
}
.var museditOv3Fi = 0
.for (var i = 0; i < museditOv3Base.getSize(); i++) {
    .if ((museditOv3Fi < museditOv3Fix.size()) && (i == museditOv3Fix.get(museditOv3Fi))) {
        .if ((((museditOv3Base.get(i) & $FF) + 2) & $FF) != (museditOv3Check.get(i) & $FF)) { .error "musedit: overlay 3 fixup verify failed at offset " + i }
        .eval museditOv3Fi++
    } else {
        .if ((museditOv3Base.get(i) & $FF) != (museditOv3Check.get(i) & $FF)) { .error "musedit: overlay 3 non-fixup byte changed at offset " + i }
    }
}
.eval museditOvBodies.add(museditOv3Base)
.eval museditOvFix.add(museditOv3Fix)
.print "musedit: overlay 3: " + museditOv3Base.getSize() + " bytes, " + museditOv3Fix.size() + " fixups, relocation verification OK"
.var museditOv4Base  = LoadBinary("../tasks-out/temp/musedit.ov4.base.bin")
.var museditOv4Shift = LoadBinary("../tasks-out/temp/musedit.ov4.shift.bin")
.var museditOv4Check = LoadBinary("../tasks-out/temp/musedit.ov4.check.bin")
.var museditOv4Fix   = List()
.if (museditOv4Base.getSize() > museditWinSize) { .error "musedit: overlay 4 is longer than the window" }
.for (var i = 0; i < museditOv4Base.getSize(); i++) {
    .if (((museditOv4Shift.get(i) & $FF) - (museditOv4Base.get(i) & $FF)) == 1) { .eval museditOv4Fix.add(i) }
}
.var museditOv4Fi = 0
.for (var i = 0; i < museditOv4Base.getSize(); i++) {
    .if ((museditOv4Fi < museditOv4Fix.size()) && (i == museditOv4Fix.get(museditOv4Fi))) {
        .if ((((museditOv4Base.get(i) & $FF) + 2) & $FF) != (museditOv4Check.get(i) & $FF)) { .error "musedit: overlay 4 fixup verify failed at offset " + i }
        .eval museditOv4Fi++
    } else {
        .if ((museditOv4Base.get(i) & $FF) != (museditOv4Check.get(i) & $FF)) { .error "musedit: overlay 4 non-fixup byte changed at offset " + i }
    }
}
.eval museditOvBodies.add(museditOv4Base)
.eval museditOvFix.add(museditOv4Fix)
.print "musedit: overlay 4: " + museditOv4Base.getSize() + " bytes, " + museditOv4Fix.size() + " fixups, relocation verification OK"
// the build stamp: a 16-bit rotate-and-add over the code (stamp word zero) and
// every overlay body; the task compares its copy with the directory's
.var museditStamp = 0
.for (var i = 0; i < museditCodeSize; i++) { .eval museditStamp = (((museditStamp << 1) | (museditStamp >> 15)) + (museditBase.get(256 + i) & $FF)) & $FFFF }
.for (var k = 0; k < museditOvBodies.size(); k++) {
    .var b = museditOvBodies.get(k)
    .for (var i = 0; i < b.getSize(); i++) { .eval museditStamp = (((museditStamp << 1) | (museditStamp >> 15)) + (b.get(i) & $FF)) & $FFFF }
}
.if (museditStamp == 0) { .eval museditStamp = 1 }
.print "musedit: 5 overlays, window " + museditWinSize + " bytes at code offset " + museditWinOff + ", stamp $" + toHexString(museditStamp)

.segmentdef museditFinal [outBin="../tasks-out/musedit.bin"]
.segment museditFinal

// magic byte 1 (+0) is shared.
.fill 2, museditBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + museditNameLen, museditBase.get(2 + i)      // flags..libMask hi..name
    .word museditFixups.size()                          // fixup count (16-bit)
    .word 256 + museditCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + museditNameLen > 255) {
        .error "musedit: header overflow"
    }
    .fill 255 - (18 + museditNameLen), 0                // pad up to the version byte
    .byte museditBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    // code body, with the build stamp in the task's stamp word
    .fill museditCodeSize, (i == museditStampOff) ? <museditStamp : ((i == museditStampOff + 1) ? >museditStamp : museditBase.get(256 + i))
    .for (var f = 0; f < museditFixups.size(); f++) {
        .word museditFixups.get(f)
    }
    .word $FFFF

// --- the overlay files ---
.var museditOvFileOf = List().add(0, 0, 0, 0, 0)
.var museditOvPos = List()
.var museditFilePos = List().add(8 + 9 * museditOvBodies.size())
.for (var k = 0; k < museditOvBodies.size(); k++) {
    .var f = museditOvFileOf.get(k)
    .eval museditOvPos.add(museditFilePos.get(f))
    .eval museditFilePos.set(f, museditFilePos.get(f) + museditOvBodies.get(k).getSize() + 2 * museditOvFix.get(k).size() + 2)
}
.for (var f = 0; f < museditFilePos.size(); f++) {
    .if (museditFilePos.get(f) > $FFFF) { .error "musedit: overlay file " + f + " is over 64 KB (an REU FS file's size is 16-bit)" }
}
.segmentdef museditOvl0 [outBin="../tasks-out/musedit.ovl"]
.segment museditOvl0
    .byte $4F, $56                                  // O, V
    .word museditStamp
    .byte museditOvBodies.size()
    .word museditWinSize
    .byte 1
    .for (var k = 0; k < museditOvBodies.size(); k++) {
        .var len = museditOvBodies.get(k).getSize()
        .byte museditOvFileOf.get(k)
        .word museditOvPos.get(k), len, museditOvPos.get(k) + len, museditOvFix.get(k).size()
    }
    .for (var k = 0; k < museditOvBodies.size(); k++) {
        .if (museditOvFileOf.get(k) == 0) {
            .var b = museditOvBodies.get(k)
            .fill b.getSize(), b.get(i)
            .var fx = museditOvFix.get(k)
            .for (var x = 0; x < fx.size(); x++) { .word fx.get(x) }
            .word $FFFF
        }
    }

// --- timelib - lib 0 (eager), relocatable ---
.var timelibBase     = LoadBinary("../tasks-out/temp/timelib.base.bin")
.var timelibShift    = LoadBinary("../tasks-out/temp/timelib.shift.bin")
.var timelibCheck    = LoadBinary("../tasks-out/temp/timelib.check.bin")
.var timelibNameLen  = timelibBase.get(13)
.var timelibCodeSize = timelibBase.getSize() - 256
.var timelibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < timelibBase.getSize(); i++) {
    .if (((timelibShift.get(i) & $FF) - (timelibBase.get(i) & $FF)) == 1) {
        .eval timelibFixups.add(i - 256)
    }
}
.print "timelib: " + timelibCodeSize + " bytes of code, " + timelibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < timelibFixups.size(); f++) {
    .var idx = 256 + timelibFixups.get(f)
    .if ((((timelibBase.get(idx) & $FF) + 2) & $FF) != (timelibCheck.get(idx) & $FF)) {
        .error "timelib: fixup verify failed at code offset " + timelibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var timelibFi = 0
.for (var i = 256; i < timelibBase.getSize(); i++) {
    .if ((timelibFi < timelibFixups.size()) && (i - 256 == timelibFixups.get(timelibFi))) {
        .eval timelibFi++
    } else {
        .if ((timelibBase.get(i) & $FF) != (timelibCheck.get(i) & $FF)) {
            .error "timelib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "timelib: relocation verification OK"

.segmentdef timelibFinal [outBin="../tasks-out/timelib.bin"]
.segment timelibFinal

// magic byte 1 (+0) is shared.
.fill 2, timelibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + timelibNameLen, timelibBase.get(2 + i)      // flags..libMask hi..name
    .word timelibFixups.size()                          // fixup count (16-bit)
    .word 256 + timelibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + timelibNameLen > 255) {
        .error "timelib: header overflow"
    }
    .fill 255 - (18 + timelibNameLen), 0                // pad up to the version byte
    .byte timelibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill timelibCodeSize, timelibBase.get(256 + i)         // code body
    .for (var f = 0; f < timelibFixups.size(); f++) {
        .word timelibFixups.get(f)
    }
    .word $FFFF

// --- fswritelib - lib 1 (lazy), relocatable; the WRITE half of the REU filesystem (format/save/delete/rename/create/writeAt) - split from fsread.lib so a read-only task does not hold write code ---
.var fswritelibBase     = LoadBinary("../tasks-out/temp/fswritelib.base.bin")
.var fswritelibShift    = LoadBinary("../tasks-out/temp/fswritelib.shift.bin")
.var fswritelibCheck    = LoadBinary("../tasks-out/temp/fswritelib.check.bin")
.var fswritelibNameLen  = fswritelibBase.get(13)
.var fswritelibCodeSize = fswritelibBase.getSize() - 256
.var fswritelibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < fswritelibBase.getSize(); i++) {
    .if (((fswritelibShift.get(i) & $FF) - (fswritelibBase.get(i) & $FF)) == 1) {
        .eval fswritelibFixups.add(i - 256)
    }
}
.print "fswritelib: " + fswritelibCodeSize + " bytes of code, " + fswritelibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < fswritelibFixups.size(); f++) {
    .var idx = 256 + fswritelibFixups.get(f)
    .if ((((fswritelibBase.get(idx) & $FF) + 2) & $FF) != (fswritelibCheck.get(idx) & $FF)) {
        .error "fswritelib: fixup verify failed at code offset " + fswritelibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var fswritelibFi = 0
.for (var i = 256; i < fswritelibBase.getSize(); i++) {
    .if ((fswritelibFi < fswritelibFixups.size()) && (i - 256 == fswritelibFixups.get(fswritelibFi))) {
        .eval fswritelibFi++
    } else {
        .if ((fswritelibBase.get(i) & $FF) != (fswritelibCheck.get(i) & $FF)) {
            .error "fswritelib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "fswritelib: relocation verification OK"

.segmentdef fswritelibFinal [outBin="../tasks-out/fswritelib.bin"]
.segment fswritelibFinal

// magic byte 1 (+0) is shared.
.fill 2, fswritelibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + fswritelibNameLen, fswritelibBase.get(2 + i)      // flags..libMask hi..name
    .word fswritelibFixups.size()                          // fixup count (16-bit)
    .word 256 + fswritelibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + fswritelibNameLen > 255) {
        .error "fswritelib: header overflow"
    }
    .fill 255 - (18 + fswritelibNameLen), 0                // pad up to the version byte
    .byte fswritelibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill fswritelibCodeSize, fswritelibBase.get(256 + i)         // code body
    .for (var f = 0; f < fswritelibFixups.size(); f++) {
        .word fswritelibFixups.get(f)
    }
    .word $FFFF

// --- fsreadlib - lib 9 (lazy), relocatable; the READ half (open/readAt/dirEntry) - what the shell and the read-only commands hold ---
.var fsreadlibBase     = LoadBinary("../tasks-out/temp/fsreadlib.base.bin")
.var fsreadlibShift    = LoadBinary("../tasks-out/temp/fsreadlib.shift.bin")
.var fsreadlibCheck    = LoadBinary("../tasks-out/temp/fsreadlib.check.bin")
.var fsreadlibNameLen  = fsreadlibBase.get(13)
.var fsreadlibCodeSize = fsreadlibBase.getSize() - 256
.var fsreadlibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < fsreadlibBase.getSize(); i++) {
    .if (((fsreadlibShift.get(i) & $FF) - (fsreadlibBase.get(i) & $FF)) == 1) {
        .eval fsreadlibFixups.add(i - 256)
    }
}
.print "fsreadlib: " + fsreadlibCodeSize + " bytes of code, " + fsreadlibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < fsreadlibFixups.size(); f++) {
    .var idx = 256 + fsreadlibFixups.get(f)
    .if ((((fsreadlibBase.get(idx) & $FF) + 2) & $FF) != (fsreadlibCheck.get(idx) & $FF)) {
        .error "fsreadlib: fixup verify failed at code offset " + fsreadlibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var fsreadlibFi = 0
.for (var i = 256; i < fsreadlibBase.getSize(); i++) {
    .if ((fsreadlibFi < fsreadlibFixups.size()) && (i - 256 == fsreadlibFixups.get(fsreadlibFi))) {
        .eval fsreadlibFi++
    } else {
        .if ((fsreadlibBase.get(i) & $FF) != (fsreadlibCheck.get(i) & $FF)) {
            .error "fsreadlib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "fsreadlib: relocation verification OK"

.segmentdef fsreadlibFinal [outBin="../tasks-out/fsreadlib.bin"]
.segment fsreadlibFinal

// magic byte 1 (+0) is shared.
.fill 2, fsreadlibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + fsreadlibNameLen, fsreadlibBase.get(2 + i)      // flags..libMask hi..name
    .word fsreadlibFixups.size()                          // fixup count (16-bit)
    .word 256 + fsreadlibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + fsreadlibNameLen > 255) {
        .error "fsreadlib: header overflow"
    }
    .fill 255 - (18 + fsreadlibNameLen), 0                // pad up to the version byte
    .byte fsreadlibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill fsreadlibCodeSize, fsreadlibBase.get(256 + i)         // code body
    .for (var f = 0; f < fsreadlibFixups.size(); f++) {
        .word fsreadlibFixups.get(f)
    }
    .word $FFFF

// --- gfxlib - lib 2 (lazy), relocatable ---
.var gfxlibBase     = LoadBinary("../tasks-out/temp/gfxlib.base.bin")
.var gfxlibShift    = LoadBinary("../tasks-out/temp/gfxlib.shift.bin")
.var gfxlibCheck    = LoadBinary("../tasks-out/temp/gfxlib.check.bin")
.var gfxlibNameLen  = gfxlibBase.get(13)
.var gfxlibCodeSize = gfxlibBase.getSize() - 256
.var gfxlibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < gfxlibBase.getSize(); i++) {
    .if (((gfxlibShift.get(i) & $FF) - (gfxlibBase.get(i) & $FF)) == 1) {
        .eval gfxlibFixups.add(i - 256)
    }
}
.print "gfxlib: " + gfxlibCodeSize + " bytes of code, " + gfxlibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < gfxlibFixups.size(); f++) {
    .var idx = 256 + gfxlibFixups.get(f)
    .if ((((gfxlibBase.get(idx) & $FF) + 2) & $FF) != (gfxlibCheck.get(idx) & $FF)) {
        .error "gfxlib: fixup verify failed at code offset " + gfxlibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var gfxlibFi = 0
.for (var i = 256; i < gfxlibBase.getSize(); i++) {
    .if ((gfxlibFi < gfxlibFixups.size()) && (i - 256 == gfxlibFixups.get(gfxlibFi))) {
        .eval gfxlibFi++
    } else {
        .if ((gfxlibBase.get(i) & $FF) != (gfxlibCheck.get(i) & $FF)) {
            .error "gfxlib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "gfxlib: relocation verification OK"

.segmentdef gfxlibFinal [outBin="../tasks-out/gfxlib.bin"]
.segment gfxlibFinal

// magic byte 1 (+0) is shared.
.fill 2, gfxlibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + gfxlibNameLen, gfxlibBase.get(2 + i)      // flags..libMask hi..name
    .word gfxlibFixups.size()                          // fixup count (16-bit)
    .word 256 + gfxlibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + gfxlibNameLen > 255) {
        .error "gfxlib: header overflow"
    }
    .fill 255 - (18 + gfxlibNameLen), 0                // pad up to the version byte
    .byte gfxlibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill gfxlibCodeSize, gfxlibBase.get(256 + i)         // code body
    .for (var f = 0; f < gfxlibFixups.size(); f++) {
        .word gfxlibFixups.get(f)
    }
    .word $FFFF

// --- fplib - lib 3 (eager), relocatable; note the out name is fp.bin, not fplib.bin ---
.var fplibBase     = LoadBinary("../tasks-out/temp/fplib.base.bin")
.var fplibShift    = LoadBinary("../tasks-out/temp/fplib.shift.bin")
.var fplibCheck    = LoadBinary("../tasks-out/temp/fplib.check.bin")
.var fplibNameLen  = fplibBase.get(13)
.var fplibCodeSize = fplibBase.getSize() - 256
.var fplibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < fplibBase.getSize(); i++) {
    .if (((fplibShift.get(i) & $FF) - (fplibBase.get(i) & $FF)) == 1) {
        .eval fplibFixups.add(i - 256)
    }
}
.print "fplib: " + fplibCodeSize + " bytes of code, " + fplibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < fplibFixups.size(); f++) {
    .var idx = 256 + fplibFixups.get(f)
    .if ((((fplibBase.get(idx) & $FF) + 2) & $FF) != (fplibCheck.get(idx) & $FF)) {
        .error "fplib: fixup verify failed at code offset " + fplibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var fplibFi = 0
.for (var i = 256; i < fplibBase.getSize(); i++) {
    .if ((fplibFi < fplibFixups.size()) && (i - 256 == fplibFixups.get(fplibFi))) {
        .eval fplibFi++
    } else {
        .if ((fplibBase.get(i) & $FF) != (fplibCheck.get(i) & $FF)) {
            .error "fplib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "fplib: relocation verification OK"

.segmentdef fplibFinal [outBin="../tasks-out/fp.bin"]
.segment fplibFinal

// magic byte 1 (+0) is shared.
.fill 2, fplibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + fplibNameLen, fplibBase.get(2 + i)      // flags..libMask hi..name
    .word fplibFixups.size()                          // fixup count (16-bit)
    .word 256 + fplibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + fplibNameLen > 255) {
        .error "fplib: header overflow"
    }
    .fill 255 - (18 + fplibNameLen), 0                // pad up to the version byte
    .byte fplibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill fplibCodeSize, fplibBase.get(256 + i)         // code body
    .for (var f = 0; f < fplibFixups.size(); f++) {
        .word fplibFixups.get(f)
    }
    .word $FFFF

// --- stringlib - lib 4 (lazy), relocatable; strlen/strcpy/strcmp/skipSpaces/byteToHex/hexDigit/nibbleToHex and kReadString, the line editor (call 30) -- the per-task state stays in the kernel switch block (docs/lib-string.md) ---
.var stringlibBase     = LoadBinary("../tasks-out/temp/stringlib.base.bin")
.var stringlibShift    = LoadBinary("../tasks-out/temp/stringlib.shift.bin")
.var stringlibCheck    = LoadBinary("../tasks-out/temp/stringlib.check.bin")
.var stringlibNameLen  = stringlibBase.get(13)
.var stringlibCodeSize = stringlibBase.getSize() - 256
.var stringlibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < stringlibBase.getSize(); i++) {
    .if (((stringlibShift.get(i) & $FF) - (stringlibBase.get(i) & $FF)) == 1) {
        .eval stringlibFixups.add(i - 256)
    }
}
.print "stringlib: " + stringlibCodeSize + " bytes of code, " + stringlibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < stringlibFixups.size(); f++) {
    .var idx = 256 + stringlibFixups.get(f)
    .if ((((stringlibBase.get(idx) & $FF) + 2) & $FF) != (stringlibCheck.get(idx) & $FF)) {
        .error "stringlib: fixup verify failed at code offset " + stringlibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var stringlibFi = 0
.for (var i = 256; i < stringlibBase.getSize(); i++) {
    .if ((stringlibFi < stringlibFixups.size()) && (i - 256 == stringlibFixups.get(stringlibFi))) {
        .eval stringlibFi++
    } else {
        .if ((stringlibBase.get(i) & $FF) != (stringlibCheck.get(i) & $FF)) {
            .error "stringlib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "stringlib: relocation verification OK"

.segmentdef stringlibFinal [outBin="../tasks-out/stringlib.bin"]
.segment stringlibFinal

// magic byte 1 (+0) is shared.
.fill 2, stringlibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + stringlibNameLen, stringlibBase.get(2 + i)      // flags..libMask hi..name
    .word stringlibFixups.size()                          // fixup count (16-bit)
    .word 256 + stringlibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + stringlibNameLen > 255) {
        .error "stringlib: header overflow"
    }
    .fill 255 - (18 + stringlibNameLen), 0                // pad up to the version byte
    .byte stringlibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill stringlibCodeSize, stringlibBase.get(256 + i)         // code body
    .for (var f = 0; f < stringlibFixups.size(); f++) {
        .word stringlibFixups.get(f)
    }
    .word $FFFF

// --- sidlib - lib 5 (lazy), relocatable; the Sidplayer (sidplay.inc) behind kSidPlay/kSidHush; callers must declare ZP $02-$0A ---
.var sidlibBase     = LoadBinary("../tasks-out/temp/sidlib.base.bin")
.var sidlibShift    = LoadBinary("../tasks-out/temp/sidlib.shift.bin")
.var sidlibCheck    = LoadBinary("../tasks-out/temp/sidlib.check.bin")
.var sidlibNameLen  = sidlibBase.get(13)
.var sidlibCodeSize = sidlibBase.getSize() - 256
.var sidlibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < sidlibBase.getSize(); i++) {
    .if (((sidlibShift.get(i) & $FF) - (sidlibBase.get(i) & $FF)) == 1) {
        .eval sidlibFixups.add(i - 256)
    }
}
.print "sidlib: " + sidlibCodeSize + " bytes of code, " + sidlibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < sidlibFixups.size(); f++) {
    .var idx = 256 + sidlibFixups.get(f)
    .if ((((sidlibBase.get(idx) & $FF) + 2) & $FF) != (sidlibCheck.get(idx) & $FF)) {
        .error "sidlib: fixup verify failed at code offset " + sidlibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var sidlibFi = 0
.for (var i = 256; i < sidlibBase.getSize(); i++) {
    .if ((sidlibFi < sidlibFixups.size()) && (i - 256 == sidlibFixups.get(sidlibFi))) {
        .eval sidlibFi++
    } else {
        .if ((sidlibBase.get(i) & $FF) != (sidlibCheck.get(i) & $FF)) {
            .error "sidlib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "sidlib: relocation verification OK"

.segmentdef sidlibFinal [outBin="../tasks-out/sidlib.bin"]
.segment sidlibFinal

// magic byte 1 (+0) is shared.
.fill 2, sidlibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + sidlibNameLen, sidlibBase.get(2 + i)      // flags..libMask hi..name
    .word sidlibFixups.size()                          // fixup count (16-bit)
    .word 256 + sidlibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + sidlibNameLen > 255) {
        .error "sidlib: header overflow"
    }
    .fill 255 - (18 + sidlibNameLen), 0                // pad up to the version byte
    .byte sidlibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill sidlibCodeSize, sidlibBase.get(256 + i)         // code body
    .for (var f = 0; f < sidlibFixups.size(); f++) {
        .word sidlibFixups.get(f)
    }
    .word $FFFF

// --- ipclib - lib 6 (lazy), relocatable; two halves behind the same two entries - byte channels (X = 0-3, a 128-byte ring in the library's own shared data, lock-free SPSC) and block channels (X = $80-83, whole 256-byte frames of REU bank 250, 64 frames per channel, length per frame in ipcBlkLen); no caller ZP, and no third call index because LIB_CALLS is at its ceiling ---
.var ipclibBase     = LoadBinary("../tasks-out/temp/ipclib.base.bin")
.var ipclibShift    = LoadBinary("../tasks-out/temp/ipclib.shift.bin")
.var ipclibCheck    = LoadBinary("../tasks-out/temp/ipclib.check.bin")
.var ipclibNameLen  = ipclibBase.get(13)
.var ipclibCodeSize = ipclibBase.getSize() - 256
.var ipclibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < ipclibBase.getSize(); i++) {
    .if (((ipclibShift.get(i) & $FF) - (ipclibBase.get(i) & $FF)) == 1) {
        .eval ipclibFixups.add(i - 256)
    }
}
.print "ipclib: " + ipclibCodeSize + " bytes of code, " + ipclibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < ipclibFixups.size(); f++) {
    .var idx = 256 + ipclibFixups.get(f)
    .if ((((ipclibBase.get(idx) & $FF) + 2) & $FF) != (ipclibCheck.get(idx) & $FF)) {
        .error "ipclib: fixup verify failed at code offset " + ipclibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var ipclibFi = 0
.for (var i = 256; i < ipclibBase.getSize(); i++) {
    .if ((ipclibFi < ipclibFixups.size()) && (i - 256 == ipclibFixups.get(ipclibFi))) {
        .eval ipclibFi++
    } else {
        .if ((ipclibBase.get(i) & $FF) != (ipclibCheck.get(i) & $FF)) {
            .error "ipclib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "ipclib: relocation verification OK"

.segmentdef ipclibFinal [outBin="../tasks-out/ipclib.bin"]
.segment ipclibFinal

// magic byte 1 (+0) is shared.
.fill 2, ipclibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + ipclibNameLen, ipclibBase.get(2 + i)      // flags..libMask hi..name
    .word ipclibFixups.size()                          // fixup count (16-bit)
    .word 256 + ipclibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + ipclibNameLen > 255) {
        .error "ipclib: header overflow"
    }
    .fill 255 - (18 + ipclibNameLen), 0                // pad up to the version byte
    .byte ipclibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill ipclibCodeSize, ipclibBase.get(256 + i)         // code body
    .for (var f = 0; f < ipclibFixups.size(); f++) {
        .word ipclibFixups.get(f)
    }
    .word $FFFF

// --- spritelib - lib 7 (eager), relocatable; the sprite API behind four call entries (sheet/frame/pos/reg) -- per-task sprite state, handed over with the display (docs/lib-sprite.md) ---
.var spritelibBase     = LoadBinary("../tasks-out/temp/spritelib.base.bin")
.var spritelibShift    = LoadBinary("../tasks-out/temp/spritelib.shift.bin")
.var spritelibCheck    = LoadBinary("../tasks-out/temp/spritelib.check.bin")
.var spritelibNameLen  = spritelibBase.get(13)
.var spritelibCodeSize = spritelibBase.getSize() - 256
.var spritelibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < spritelibBase.getSize(); i++) {
    .if (((spritelibShift.get(i) & $FF) - (spritelibBase.get(i) & $FF)) == 1) {
        .eval spritelibFixups.add(i - 256)
    }
}
.print "spritelib: " + spritelibCodeSize + " bytes of code, " + spritelibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < spritelibFixups.size(); f++) {
    .var idx = 256 + spritelibFixups.get(f)
    .if ((((spritelibBase.get(idx) & $FF) + 2) & $FF) != (spritelibCheck.get(idx) & $FF)) {
        .error "spritelib: fixup verify failed at code offset " + spritelibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var spritelibFi = 0
.for (var i = 256; i < spritelibBase.getSize(); i++) {
    .if ((spritelibFi < spritelibFixups.size()) && (i - 256 == spritelibFixups.get(spritelibFi))) {
        .eval spritelibFi++
    } else {
        .if ((spritelibBase.get(i) & $FF) != (spritelibCheck.get(i) & $FF)) {
            .error "spritelib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "spritelib: relocation verification OK"

.segmentdef spritelibFinal [outBin="../tasks-out/spritelib.bin"]
.segment spritelibFinal

// magic byte 1 (+0) is shared.
.fill 2, spritelibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + spritelibNameLen, spritelibBase.get(2 + i)      // flags..libMask hi..name
    .word spritelibFixups.size()                          // fixup count (16-bit)
    .word 256 + spritelibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + spritelibNameLen > 255) {
        .error "spritelib: header overflow"
    }
    .fill 255 - (18 + spritelibNameLen), 0                // pad up to the version byte
    .byte spritelibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill spritelibCodeSize, spritelibBase.get(256 + i)         // code body
    .for (var f = 0; f < spritelibFixups.size(); f++) {
        .word spritelibFixups.get(f)
    }
    .word $FFFF

// --- mouselib - lib 8 (eager), relocatable; the 1351 reader behind one dispatching entry (kMouseCall, call 39): MOUSE_READ publishes raw x/y and signed deltas in kArg+0..3 with the buttons in A, MOUSE_ENABLE primes, MOUSE_DISABLE refuses. Reads $D419/$D41A with the PRA $DC00 select and DDRA per bit under SEI, and never consults mouseKind (docs/lib-mouse.md) ---
.var mouselibBase     = LoadBinary("../tasks-out/temp/mouselib.base.bin")
.var mouselibShift    = LoadBinary("../tasks-out/temp/mouselib.shift.bin")
.var mouselibCheck    = LoadBinary("../tasks-out/temp/mouselib.check.bin")
.var mouselibNameLen  = mouselibBase.get(13)
.var mouselibCodeSize = mouselibBase.getSize() - 256
.var mouselibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < mouselibBase.getSize(); i++) {
    .if (((mouselibShift.get(i) & $FF) - (mouselibBase.get(i) & $FF)) == 1) {
        .eval mouselibFixups.add(i - 256)
    }
}
.print "mouselib: " + mouselibCodeSize + " bytes of code, " + mouselibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < mouselibFixups.size(); f++) {
    .var idx = 256 + mouselibFixups.get(f)
    .if ((((mouselibBase.get(idx) & $FF) + 2) & $FF) != (mouselibCheck.get(idx) & $FF)) {
        .error "mouselib: fixup verify failed at code offset " + mouselibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var mouselibFi = 0
.for (var i = 256; i < mouselibBase.getSize(); i++) {
    .if ((mouselibFi < mouselibFixups.size()) && (i - 256 == mouselibFixups.get(mouselibFi))) {
        .eval mouselibFi++
    } else {
        .if ((mouselibBase.get(i) & $FF) != (mouselibCheck.get(i) & $FF)) {
            .error "mouselib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "mouselib: relocation verification OK"

.segmentdef mouselibFinal [outBin="../tasks-out/mouselib.bin"]
.segment mouselibFinal

// magic byte 1 (+0) is shared.
.fill 2, mouselibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + mouselibNameLen, mouselibBase.get(2 + i)      // flags..libMask hi..name
    .word mouselibFixups.size()                          // fixup count (16-bit)
    .word 256 + mouselibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + mouselibNameLen > 255) {
        .error "mouselib: header overflow"
    }
    .fill 255 - (18 + mouselibNameLen), 0                // pad up to the version byte
    .byte mouselibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill mouselibCodeSize, mouselibBase.get(256 + i)         // code body
    .for (var f = 0; f < mouselibFixups.size(); f++) {
        .word mouselibFixups.get(f)
    }
    .word $FFFF

// --- joylib - lib 10 (lazy), relocatable; the joystick in either control port behind one dispatching entry (kJoyCall, call 43): JOY_READ with X = port returns the held directions and fire active-high in A (JOY_UP/DOWN/LEFT/RIGHT/FIRE), 0 when the caller does not hold the keyboard focus. Port 1 is read with the keyboard rows deselected, both under SEI with $DC00/$DC02 restored (docs/lib-joy.md) ---
.var joylibBase     = LoadBinary("../tasks-out/temp/joylib.base.bin")
.var joylibShift    = LoadBinary("../tasks-out/temp/joylib.shift.bin")
.var joylibCheck    = LoadBinary("../tasks-out/temp/joylib.check.bin")
.var joylibNameLen  = joylibBase.get(13)
.var joylibCodeSize = joylibBase.getSize() - 256
.var joylibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < joylibBase.getSize(); i++) {
    .if (((joylibShift.get(i) & $FF) - (joylibBase.get(i) & $FF)) == 1) {
        .eval joylibFixups.add(i - 256)
    }
}
.print "joylib: " + joylibCodeSize + " bytes of code, " + joylibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < joylibFixups.size(); f++) {
    .var idx = 256 + joylibFixups.get(f)
    .if ((((joylibBase.get(idx) & $FF) + 2) & $FF) != (joylibCheck.get(idx) & $FF)) {
        .error "joylib: fixup verify failed at code offset " + joylibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var joylibFi = 0
.for (var i = 256; i < joylibBase.getSize(); i++) {
    .if ((joylibFi < joylibFixups.size()) && (i - 256 == joylibFixups.get(joylibFi))) {
        .eval joylibFi++
    } else {
        .if ((joylibBase.get(i) & $FF) != (joylibCheck.get(i) & $FF)) {
            .error "joylib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "joylib: relocation verification OK"

.segmentdef joylibFinal [outBin="../tasks-out/joylib.bin"]
.segment joylibFinal

// magic byte 1 (+0) is shared.
.fill 2, joylibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + joylibNameLen, joylibBase.get(2 + i)      // flags..libMask hi..name
    .word joylibFixups.size()                          // fixup count (16-bit)
    .word 256 + joylibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + joylibNameLen > 255) {
        .error "joylib: header overflow"
    }
    .fill 255 - (18 + joylibNameLen), 0                // pad up to the version byte
    .byte joylibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill joylibCodeSize, joylibBase.get(256 + i)         // code body
    .for (var f = 0; f < joylibFixups.size(); f++) {
        .word joylibFixups.get(f)
    }
    .word $FFFF

// --- screenlib - lib 11 (lazy), relocatable; kShareScreen (the call every command makes at start-up to attach to the shell's surface), kTakeScreenOwnership, kViewScreen, kGetScrollRegion, kSetCursorColor -- calls 44-48, moved out of the resident kernel (docs/dynamic-libraries.md) ---
.var screenlibBase     = LoadBinary("../tasks-out/temp/screenlib.base.bin")
.var screenlibShift    = LoadBinary("../tasks-out/temp/screenlib.shift.bin")
.var screenlibCheck    = LoadBinary("../tasks-out/temp/screenlib.check.bin")
.var screenlibNameLen  = screenlibBase.get(13)
.var screenlibCodeSize = screenlibBase.getSize() - 256
.var screenlibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < screenlibBase.getSize(); i++) {
    .if (((screenlibShift.get(i) & $FF) - (screenlibBase.get(i) & $FF)) == 1) {
        .eval screenlibFixups.add(i - 256)
    }
}
.print "screenlib: " + screenlibCodeSize + " bytes of code, " + screenlibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < screenlibFixups.size(); f++) {
    .var idx = 256 + screenlibFixups.get(f)
    .if ((((screenlibBase.get(idx) & $FF) + 2) & $FF) != (screenlibCheck.get(idx) & $FF)) {
        .error "screenlib: fixup verify failed at code offset " + screenlibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var screenlibFi = 0
.for (var i = 256; i < screenlibBase.getSize(); i++) {
    .if ((screenlibFi < screenlibFixups.size()) && (i - 256 == screenlibFixups.get(screenlibFi))) {
        .eval screenlibFi++
    } else {
        .if ((screenlibBase.get(i) & $FF) != (screenlibCheck.get(i) & $FF)) {
            .error "screenlib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "screenlib: relocation verification OK"

.segmentdef screenlibFinal [outBin="../tasks-out/screenlib.bin"]
.segment screenlibFinal

// magic byte 1 (+0) is shared.
.fill 2, screenlibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + screenlibNameLen, screenlibBase.get(2 + i)      // flags..libMask hi..name
    .word screenlibFixups.size()                          // fixup count (16-bit)
    .word 256 + screenlibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + screenlibNameLen > 255) {
        .error "screenlib: header overflow"
    }
    .fill 255 - (18 + screenlibNameLen), 0                // pad up to the version byte
    .byte screenlibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill screenlibCodeSize, screenlibBase.get(256 + i)         // code body
    .for (var f = 0; f < screenlibFixups.size(); f++) {
        .word screenlibFixups.get(f)
    }
    .word $FFFF

// --- sprmultlib - lib 12 (EAGER), relocatable; the virtual-sprite multiplexer behind five call entries (pos/look/hide/update/off, calls 49-53) -- up to 16 virtual sprites on the eight hardware slots, scheduled once a frame and published by the task frame hook at raster splits. Eager because its hook is an absolute address: a lazy library can be reloaded at a different pool address. docs/lib-sprmult.md ---
.var sprmultlibBase     = LoadBinary("../tasks-out/temp/sprmultlib.base.bin")
.var sprmultlibShift    = LoadBinary("../tasks-out/temp/sprmultlib.shift.bin")
.var sprmultlibCheck    = LoadBinary("../tasks-out/temp/sprmultlib.check.bin")
.var sprmultlibNameLen  = sprmultlibBase.get(13)
.var sprmultlibCodeSize = sprmultlibBase.getSize() - 256
.var sprmultlibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < sprmultlibBase.getSize(); i++) {
    .if (((sprmultlibShift.get(i) & $FF) - (sprmultlibBase.get(i) & $FF)) == 1) {
        .eval sprmultlibFixups.add(i - 256)
    }
}
.print "sprmultlib: " + sprmultlibCodeSize + " bytes of code, " + sprmultlibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < sprmultlibFixups.size(); f++) {
    .var idx = 256 + sprmultlibFixups.get(f)
    .if ((((sprmultlibBase.get(idx) & $FF) + 2) & $FF) != (sprmultlibCheck.get(idx) & $FF)) {
        .error "sprmultlib: fixup verify failed at code offset " + sprmultlibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var sprmultlibFi = 0
.for (var i = 256; i < sprmultlibBase.getSize(); i++) {
    .if ((sprmultlibFi < sprmultlibFixups.size()) && (i - 256 == sprmultlibFixups.get(sprmultlibFi))) {
        .eval sprmultlibFi++
    } else {
        .if ((sprmultlibBase.get(i) & $FF) != (sprmultlibCheck.get(i) & $FF)) {
            .error "sprmultlib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "sprmultlib: relocation verification OK"

.segmentdef sprmultlibFinal [outBin="../tasks-out/sprmultlib.bin"]
.segment sprmultlibFinal

// magic byte 1 (+0) is shared.
.fill 2, sprmultlibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + sprmultlibNameLen, sprmultlibBase.get(2 + i)      // flags..libMask hi..name
    .word sprmultlibFixups.size()                          // fixup count (16-bit)
    .word 256 + sprmultlibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + sprmultlibNameLen > 255) {
        .error "sprmultlib: header overflow"
    }
    .fill 255 - (18 + sprmultlibNameLen), 0                // pad up to the version byte
    .byte sprmultlibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill sprmultlibCodeSize, sprmultlibBase.get(256 + i)         // code body
    .for (var f = 0; f < sprmultlibFixups.size(); f++) {
        .word sprmultlibFixups.get(f)
    }
    .word $FFFF

// --- mousetest - declares LIB_MOUSE - the 1351 protocol readout (docs/lib-mouse.md): reads $D419/$D41A directly, with the PRA $DC00 multiplexer select and DDRA per bit under SEI, and prints the raw POT byte, the position mod 64, the delta since the last sample, the running total and PA5..PA0 of $DC00 on the shell's SHARED screen, refreshed once every 4 displayed frames. 'l' takes the same sample through mouse.lib instead, 'p' switches control port and 'h' cycles the hold; any other key exits. It takes the keyboard focus with kSwitchView (the format pattern) so the key read works, and does not consult mouseKind, so it diagnoses a machine the OS believes has no mouse. fsName is 9 chars: the REU FS caps a filename at 11, and the typed command is the FS name, not `name` ---
.var mousetestBase     = LoadBinary("../tasks-out/temp/mousetest.base.bin")
.var mousetestShift    = LoadBinary("../tasks-out/temp/mousetest.shift.bin")
.var mousetestCheck    = LoadBinary("../tasks-out/temp/mousetest.check.bin")
.var mousetestNameLen  = mousetestBase.get(13)
.var mousetestCodeSize = mousetestBase.getSize() - 256
.var mousetestFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < mousetestBase.getSize(); i++) {
    .if (((mousetestShift.get(i) & $FF) - (mousetestBase.get(i) & $FF)) == 1) {
        .eval mousetestFixups.add(i - 256)
    }
}
.print "mousetest: " + mousetestCodeSize + " bytes of code, " + mousetestFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < mousetestFixups.size(); f++) {
    .var idx = 256 + mousetestFixups.get(f)
    .if ((((mousetestBase.get(idx) & $FF) + 2) & $FF) != (mousetestCheck.get(idx) & $FF)) {
        .error "mousetest: fixup verify failed at code offset " + mousetestFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var mousetestFi = 0
.for (var i = 256; i < mousetestBase.getSize(); i++) {
    .if ((mousetestFi < mousetestFixups.size()) && (i - 256 == mousetestFixups.get(mousetestFi))) {
        .eval mousetestFi++
    } else {
        .if ((mousetestBase.get(i) & $FF) != (mousetestCheck.get(i) & $FF)) {
            .error "mousetest: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "mousetest: relocation verification OK"

.segmentdef mousetestFinal [outBin="../tasks-out/mousetest.bin"]
.segment mousetestFinal

// magic byte 1 (+0) is shared.
.fill 2, mousetestBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + mousetestNameLen, mousetestBase.get(2 + i)      // flags..libMask hi..name
    .word mousetestFixups.size()                          // fixup count (16-bit)
    .word 256 + mousetestCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + mousetestNameLen > 255) {
        .error "mousetest: header overflow"
    }
    .fill 255 - (18 + mousetestNameLen), 0                // pad up to the version byte
    .byte mousetestBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill mousetestCodeSize, mousetestBase.get(256 + i)         // code body
    .for (var f = 0; f < mousetestFixups.size(); f++) {
        .word mousetestFixups.get(f)
    }
    .word $FFFF

// --- mouse - declares the pointer device: 'mouse 1351' / 'mouse off' write the kernel's mouseKind byte ($E530, 0 = off, 1 = 1351), and bare 'mouse' prints the current setting ('? mouse 1351 off' for an unrecognised argument, with the byte untouched). Policy only -- no libraries, no hardware, silent on success; a machine that has a 1351 declares it with a line in boot.bat, which the shipped image carries (docs/lib-mouse.md) ---
.var mouseBase     = LoadBinary("../tasks-out/temp/mouse.base.bin")
.var mouseShift    = LoadBinary("../tasks-out/temp/mouse.shift.bin")
.var mouseCheck    = LoadBinary("../tasks-out/temp/mouse.check.bin")
.var mouseNameLen  = mouseBase.get(13)
.var mouseCodeSize = mouseBase.getSize() - 256
.var mouseFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < mouseBase.getSize(); i++) {
    .if (((mouseShift.get(i) & $FF) - (mouseBase.get(i) & $FF)) == 1) {
        .eval mouseFixups.add(i - 256)
    }
}
.print "mouse: " + mouseCodeSize + " bytes of code, " + mouseFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < mouseFixups.size(); f++) {
    .var idx = 256 + mouseFixups.get(f)
    .if ((((mouseBase.get(idx) & $FF) + 2) & $FF) != (mouseCheck.get(idx) & $FF)) {
        .error "mouse: fixup verify failed at code offset " + mouseFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var mouseFi = 0
.for (var i = 256; i < mouseBase.getSize(); i++) {
    .if ((mouseFi < mouseFixups.size()) && (i - 256 == mouseFixups.get(mouseFi))) {
        .eval mouseFi++
    } else {
        .if ((mouseBase.get(i) & $FF) != (mouseCheck.get(i) & $FF)) {
            .error "mouse: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "mouse: relocation verification OK"

.segmentdef mouseFinal [outBin="../tasks-out/mouse.bin"]
.segment mouseFinal

// magic byte 1 (+0) is shared.
.fill 2, mouseBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + mouseNameLen, mouseBase.get(2 + i)      // flags..libMask hi..name
    .word mouseFixups.size()                          // fixup count (16-bit)
    .word 256 + mouseCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + mouseNameLen > 255) {
        .error "mouse: header overflow"
    }
    .fill 255 - (18 + mouseNameLen), 0                // pad up to the version byte
    .byte mouseBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill mouseCodeSize, mouseBase.get(256 + i)         // code body
    .for (var f = 0; f < mouseFixups.size(); f++) {
        .word mouseFixups.get(f)
    }
    .word $FFFF

// --- ovltest - the overlay facility's self-test (writing-relocatable-tasks.md section 16): three overlays in two overlay files (ovltest.ovl: 0 and 1, ovltest.ov1: 2) behind a 512-byte window, loaded by overlay.lib; prints one line per check and how many passed ---
.var ovltestBase     = LoadBinary("../tasks-out/temp/ovltest.base.bin")
.var ovltestShift    = LoadBinary("../tasks-out/temp/ovltest.shift.bin")
.var ovltestCheck    = LoadBinary("../tasks-out/temp/ovltest.check.bin")
.var ovltestNameLen  = ovltestBase.get(13)
.var ovltestCodeSize = ovltestBase.getSize() - 256
.var ovltestFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < ovltestBase.getSize(); i++) {
    .if (((ovltestShift.get(i) & $FF) - (ovltestBase.get(i) & $FF)) == 1) {
        .eval ovltestFixups.add(i - 256)
    }
}
.print "ovltest: " + ovltestCodeSize + " bytes of code, " + ovltestFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < ovltestFixups.size(); f++) {
    .var idx = 256 + ovltestFixups.get(f)
    .if ((((ovltestBase.get(idx) & $FF) + 2) & $FF) != (ovltestCheck.get(idx) & $FF)) {
        .error "ovltest: fixup verify failed at code offset " + ovltestFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var ovltestFi = 0
.for (var i = 256; i < ovltestBase.getSize(); i++) {
    .if ((ovltestFi < ovltestFixups.size()) && (i - 256 == ovltestFixups.get(ovltestFi))) {
        .eval ovltestFi++
    } else {
        .if ((ovltestBase.get(i) & $FF) != (ovltestCheck.get(i) & $FF)) {
            .error "ovltest: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "ovltest: relocation verification OK"

// --- overlays (writing-relocatable-tasks.md section 16) ---
.var ovltestMeta     = LoadBinary("../tasks-out/temp/ovltest.ovmeta.base.bin")
.var ovltestWinOff   = (ovltestMeta.get(0) & $FF) | ((ovltestMeta.get(1) & $FF) << 8)
.var ovltestStampOff = (ovltestMeta.get(2) & $FF) | ((ovltestMeta.get(3) & $FF) << 8)
.var ovltestWinSize  = (ovltestMeta.get(4) & $FF) | ((ovltestMeta.get(5) & $FF) << 8)
.var ovltestWinEnd   = (ovltestMeta.get(20) & $FF) | ((ovltestMeta.get(21) & $FF) << 8)
.if (ovltestWinEnd - ovltestWinOff != ovltestWinSize) { .error "ovltest: the window reserves " + (ovltestWinEnd - ovltestWinOff) + " bytes, not the manifest's " + ovltestWinSize }
.if (ovltestWinOff + ovltestWinSize > ovltestCodeSize) { .error "ovltest: the window runs past the code" }
.if (ovltestStampOff + 2 > ovltestCodeSize) { .error "ovltest: the stamp word is not in the code" }
.if ((ovltestStampOff + 2 > ovltestWinOff) && (ovltestStampOff < ovltestWinOff + ovltestWinSize)) { .error "ovltest: the stamp word is inside the window" }
.var ovltestOvBodies = List()
.var ovltestOvFix    = List()
.var ovltestOv0Base  = LoadBinary("../tasks-out/temp/ovltest.ov0.base.bin")
.var ovltestOv0Shift = LoadBinary("../tasks-out/temp/ovltest.ov0.shift.bin")
.var ovltestOv0Check = LoadBinary("../tasks-out/temp/ovltest.ov0.check.bin")
.var ovltestOv0Fix   = List()
.if (ovltestOv0Base.getSize() > ovltestWinSize) { .error "ovltest: overlay 0 is longer than the window" }
.for (var i = 0; i < ovltestOv0Base.getSize(); i++) {
    .if (((ovltestOv0Shift.get(i) & $FF) - (ovltestOv0Base.get(i) & $FF)) == 1) { .eval ovltestOv0Fix.add(i) }
}
.var ovltestOv0Fi = 0
.for (var i = 0; i < ovltestOv0Base.getSize(); i++) {
    .if ((ovltestOv0Fi < ovltestOv0Fix.size()) && (i == ovltestOv0Fix.get(ovltestOv0Fi))) {
        .if ((((ovltestOv0Base.get(i) & $FF) + 2) & $FF) != (ovltestOv0Check.get(i) & $FF)) { .error "ovltest: overlay 0 fixup verify failed at offset " + i }
        .eval ovltestOv0Fi++
    } else {
        .if ((ovltestOv0Base.get(i) & $FF) != (ovltestOv0Check.get(i) & $FF)) { .error "ovltest: overlay 0 non-fixup byte changed at offset " + i }
    }
}
.eval ovltestOvBodies.add(ovltestOv0Base)
.eval ovltestOvFix.add(ovltestOv0Fix)
.print "ovltest: overlay 0: " + ovltestOv0Base.getSize() + " bytes, " + ovltestOv0Fix.size() + " fixups, relocation verification OK"
.var ovltestOv1Base  = LoadBinary("../tasks-out/temp/ovltest.ov1.base.bin")
.var ovltestOv1Shift = LoadBinary("../tasks-out/temp/ovltest.ov1.shift.bin")
.var ovltestOv1Check = LoadBinary("../tasks-out/temp/ovltest.ov1.check.bin")
.var ovltestOv1Fix   = List()
.if (ovltestOv1Base.getSize() > ovltestWinSize) { .error "ovltest: overlay 1 is longer than the window" }
.for (var i = 0; i < ovltestOv1Base.getSize(); i++) {
    .if (((ovltestOv1Shift.get(i) & $FF) - (ovltestOv1Base.get(i) & $FF)) == 1) { .eval ovltestOv1Fix.add(i) }
}
.var ovltestOv1Fi = 0
.for (var i = 0; i < ovltestOv1Base.getSize(); i++) {
    .if ((ovltestOv1Fi < ovltestOv1Fix.size()) && (i == ovltestOv1Fix.get(ovltestOv1Fi))) {
        .if ((((ovltestOv1Base.get(i) & $FF) + 2) & $FF) != (ovltestOv1Check.get(i) & $FF)) { .error "ovltest: overlay 1 fixup verify failed at offset " + i }
        .eval ovltestOv1Fi++
    } else {
        .if ((ovltestOv1Base.get(i) & $FF) != (ovltestOv1Check.get(i) & $FF)) { .error "ovltest: overlay 1 non-fixup byte changed at offset " + i }
    }
}
.eval ovltestOvBodies.add(ovltestOv1Base)
.eval ovltestOvFix.add(ovltestOv1Fix)
.print "ovltest: overlay 1: " + ovltestOv1Base.getSize() + " bytes, " + ovltestOv1Fix.size() + " fixups, relocation verification OK"
.var ovltestOv2Base  = LoadBinary("../tasks-out/temp/ovltest.ov2.base.bin")
.var ovltestOv2Shift = LoadBinary("../tasks-out/temp/ovltest.ov2.shift.bin")
.var ovltestOv2Check = LoadBinary("../tasks-out/temp/ovltest.ov2.check.bin")
.var ovltestOv2Fix   = List()
.if (ovltestOv2Base.getSize() > ovltestWinSize) { .error "ovltest: overlay 2 is longer than the window" }
.for (var i = 0; i < ovltestOv2Base.getSize(); i++) {
    .if (((ovltestOv2Shift.get(i) & $FF) - (ovltestOv2Base.get(i) & $FF)) == 1) { .eval ovltestOv2Fix.add(i) }
}
.var ovltestOv2Fi = 0
.for (var i = 0; i < ovltestOv2Base.getSize(); i++) {
    .if ((ovltestOv2Fi < ovltestOv2Fix.size()) && (i == ovltestOv2Fix.get(ovltestOv2Fi))) {
        .if ((((ovltestOv2Base.get(i) & $FF) + 2) & $FF) != (ovltestOv2Check.get(i) & $FF)) { .error "ovltest: overlay 2 fixup verify failed at offset " + i }
        .eval ovltestOv2Fi++
    } else {
        .if ((ovltestOv2Base.get(i) & $FF) != (ovltestOv2Check.get(i) & $FF)) { .error "ovltest: overlay 2 non-fixup byte changed at offset " + i }
    }
}
.eval ovltestOvBodies.add(ovltestOv2Base)
.eval ovltestOvFix.add(ovltestOv2Fix)
.print "ovltest: overlay 2: " + ovltestOv2Base.getSize() + " bytes, " + ovltestOv2Fix.size() + " fixups, relocation verification OK"
// the build stamp: a 16-bit rotate-and-add over the code (stamp word zero) and
// every overlay body; the task compares its copy with the directory's
.var ovltestStamp = 0
.for (var i = 0; i < ovltestCodeSize; i++) { .eval ovltestStamp = (((ovltestStamp << 1) | (ovltestStamp >> 15)) + (ovltestBase.get(256 + i) & $FF)) & $FFFF }
.for (var k = 0; k < ovltestOvBodies.size(); k++) {
    .var b = ovltestOvBodies.get(k)
    .for (var i = 0; i < b.getSize(); i++) { .eval ovltestStamp = (((ovltestStamp << 1) | (ovltestStamp >> 15)) + (b.get(i) & $FF)) & $FFFF }
}
.if (ovltestStamp == 0) { .eval ovltestStamp = 1 }
.print "ovltest: 3 overlays, window " + ovltestWinSize + " bytes at code offset " + ovltestWinOff + ", stamp $" + toHexString(ovltestStamp)

.segmentdef ovltestFinal [outBin="../tasks-out/ovltest.bin"]
.segment ovltestFinal

// magic byte 1 (+0) is shared.
.fill 2, ovltestBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + ovltestNameLen, ovltestBase.get(2 + i)      // flags..libMask hi..name
    .word ovltestFixups.size()                          // fixup count (16-bit)
    .word 256 + ovltestCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + ovltestNameLen > 255) {
        .error "ovltest: header overflow"
    }
    .fill 255 - (18 + ovltestNameLen), 0                // pad up to the version byte
    .byte ovltestBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    // code body, with the build stamp in the task's stamp word
    .fill ovltestCodeSize, (i == ovltestStampOff) ? <ovltestStamp : ((i == ovltestStampOff + 1) ? >ovltestStamp : ovltestBase.get(256 + i))
    .for (var f = 0; f < ovltestFixups.size(); f++) {
        .word ovltestFixups.get(f)
    }
    .word $FFFF

// --- the overlay files ---
.var ovltestOvFileOf = List().add(0, 0, 1)
.var ovltestOvPos = List()
.var ovltestFilePos = List().add(8 + 9 * ovltestOvBodies.size(), 4)
.for (var k = 0; k < ovltestOvBodies.size(); k++) {
    .var f = ovltestOvFileOf.get(k)
    .eval ovltestOvPos.add(ovltestFilePos.get(f))
    .eval ovltestFilePos.set(f, ovltestFilePos.get(f) + ovltestOvBodies.get(k).getSize() + 2 * ovltestOvFix.get(k).size() + 2)
}
.for (var f = 0; f < ovltestFilePos.size(); f++) {
    .if (ovltestFilePos.get(f) > $FFFF) { .error "ovltest: overlay file " + f + " is over 64 KB (an REU FS file's size is 16-bit)" }
}
.segmentdef ovltestOvl0 [outBin="../tasks-out/ovltest.ovl"]
.segment ovltestOvl0
    .byte $4F, $56                                  // O, V
    .word ovltestStamp
    .byte ovltestOvBodies.size()
    .word ovltestWinSize
    .byte 2
    .for (var k = 0; k < ovltestOvBodies.size(); k++) {
        .var len = ovltestOvBodies.get(k).getSize()
        .byte ovltestOvFileOf.get(k)
        .word ovltestOvPos.get(k), len, ovltestOvPos.get(k) + len, ovltestOvFix.get(k).size()
    }
    .for (var k = 0; k < ovltestOvBodies.size(); k++) {
        .if (ovltestOvFileOf.get(k) == 0) {
            .var b = ovltestOvBodies.get(k)
            .fill b.getSize(), b.get(i)
            .var fx = ovltestOvFix.get(k)
            .for (var x = 0; x < fx.size(); x++) { .word fx.get(x) }
            .word $FFFF
        }
    }
.segmentdef ovltestOvl1 [outBin="../tasks-out/ovltest.ov1"]
.segment ovltestOvl1
    .byte $4F, $56                                  // O, V
    .word ovltestStamp
    .for (var k = 0; k < ovltestOvBodies.size(); k++) {
        .if (ovltestOvFileOf.get(k) == 1) {
            .var b = ovltestOvBodies.get(k)
            .fill b.getSize(), b.get(i)
            .var fx = ovltestOvFix.get(k)
            .for (var x = 0; x < fx.size(); x++) { .word fx.get(x) }
            .word $FFFF
        }
    }

// --- overlaylib - lib 13 (lazy), relocatable; a task's overlays behind two call entries (kOvInit/kOvChange, calls 54-55) -- finds the task's own file with the resident kReuFindFile and reads it with its own REU transfers (split at a bank's end), relocating each overlay by the task's page delta; reentrant: what a change carries lives in the task's control block, kArg and kPtr/srcPtr, and the library's buffer is used only with interrupts off (docs/lib-overlay.md) ---
.var overlaylibBase     = LoadBinary("../tasks-out/temp/overlaylib.base.bin")
.var overlaylibShift    = LoadBinary("../tasks-out/temp/overlaylib.shift.bin")
.var overlaylibCheck    = LoadBinary("../tasks-out/temp/overlaylib.check.bin")
.var overlaylibNameLen  = overlaylibBase.get(13)
.var overlaylibCodeSize = overlaylibBase.getSize() - 256
.var overlaylibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < overlaylibBase.getSize(); i++) {
    .if (((overlaylibShift.get(i) & $FF) - (overlaylibBase.get(i) & $FF)) == 1) {
        .eval overlaylibFixups.add(i - 256)
    }
}
.print "overlaylib: " + overlaylibCodeSize + " bytes of code, " + overlaylibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < overlaylibFixups.size(); f++) {
    .var idx = 256 + overlaylibFixups.get(f)
    .if ((((overlaylibBase.get(idx) & $FF) + 2) & $FF) != (overlaylibCheck.get(idx) & $FF)) {
        .error "overlaylib: fixup verify failed at code offset " + overlaylibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var overlaylibFi = 0
.for (var i = 256; i < overlaylibBase.getSize(); i++) {
    .if ((overlaylibFi < overlaylibFixups.size()) && (i - 256 == overlaylibFixups.get(overlaylibFi))) {
        .eval overlaylibFi++
    } else {
        .if ((overlaylibBase.get(i) & $FF) != (overlaylibCheck.get(i) & $FF)) {
            .error "overlaylib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "overlaylib: relocation verification OK"

.segmentdef overlaylibFinal [outBin="../tasks-out/overlaylib.bin"]
.segment overlaylibFinal

// magic byte 1 (+0) is shared.
.fill 2, overlaylibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + overlaylibNameLen, overlaylibBase.get(2 + i)      // flags..libMask hi..name
    .word overlaylibFixups.size()                          // fixup count (16-bit)
    .word 256 + overlaylibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + overlaylibNameLen > 255) {
        .error "overlaylib: header overflow"
    }
    .fill 255 - (18 + overlaylibNameLen), 0                // pad up to the version byte
    .byte overlaylibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill overlaylibCodeSize, overlaylibBase.get(256 + i)         // code body
    .for (var f = 0; f < overlaylibFixups.size(); f++) {
        .word overlaylibFixups.get(f)
    }
    .word $FFFF

// --- prolog - the Prolog interpreter (docs/prolog.md): own hires-text surface, banner, ?- prompt, prolog.fnt; a typed line is a query: the solver, the clause database and the built-ins, with a Prolog prelude ---
.var prologBase     = LoadBinary("../tasks-out/temp/prolog.base.bin")
.var prologShift    = LoadBinary("../tasks-out/temp/prolog.shift.bin")
.var prologCheck    = LoadBinary("../tasks-out/temp/prolog.check.bin")
.var prologNameLen  = prologBase.get(13)
.var prologCodeSize = prologBase.getSize() - 256
.var prologFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < prologBase.getSize(); i++) {
    .if (((prologShift.get(i) & $FF) - (prologBase.get(i) & $FF)) == 1) {
        .eval prologFixups.add(i - 256)
    }
}
.print "prolog: " + prologCodeSize + " bytes of code, " + prologFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < prologFixups.size(); f++) {
    .var idx = 256 + prologFixups.get(f)
    .if ((((prologBase.get(idx) & $FF) + 2) & $FF) != (prologCheck.get(idx) & $FF)) {
        .error "prolog: fixup verify failed at code offset " + prologFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var prologFi = 0
.for (var i = 256; i < prologBase.getSize(); i++) {
    .if ((prologFi < prologFixups.size()) && (i - 256 == prologFixups.get(prologFi))) {
        .eval prologFi++
    } else {
        .if ((prologBase.get(i) & $FF) != (prologCheck.get(i) & $FF)) {
            .error "prolog: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "prolog: relocation verification OK"

// --- overlays (writing-relocatable-tasks.md section 16) ---
.var prologMeta     = LoadBinary("../tasks-out/temp/prolog.ovmeta.base.bin")
.var prologWinOff   = (prologMeta.get(0) & $FF) | ((prologMeta.get(1) & $FF) << 8)
.var prologStampOff = (prologMeta.get(2) & $FF) | ((prologMeta.get(3) & $FF) << 8)
.var prologWinSize  = (prologMeta.get(4) & $FF) | ((prologMeta.get(5) & $FF) << 8)
.var prologWinEnd   = (prologMeta.get(20) & $FF) | ((prologMeta.get(21) & $FF) << 8)
.if (prologWinEnd - prologWinOff != prologWinSize) { .error "prolog: the window reserves " + (prologWinEnd - prologWinOff) + " bytes, not the manifest's " + prologWinSize }
.if (prologWinOff + prologWinSize > prologCodeSize) { .error "prolog: the window runs past the code" }
.if (prologStampOff + 2 > prologCodeSize) { .error "prolog: the stamp word is not in the code" }
.if ((prologStampOff + 2 > prologWinOff) && (prologStampOff < prologWinOff + prologWinSize)) { .error "prolog: the stamp word is inside the window" }
.var prologOvBodies = List()
.var prologOvFix    = List()
.var prologOv0Base  = LoadBinary("../tasks-out/temp/prolog.ov0.base.bin")
.var prologOv0Shift = LoadBinary("../tasks-out/temp/prolog.ov0.shift.bin")
.var prologOv0Check = LoadBinary("../tasks-out/temp/prolog.ov0.check.bin")
.var prologOv0Fix   = List()
.if (prologOv0Base.getSize() > prologWinSize) { .error "prolog: overlay 0 is longer than the window" }
.for (var i = 0; i < prologOv0Base.getSize(); i++) {
    .if (((prologOv0Shift.get(i) & $FF) - (prologOv0Base.get(i) & $FF)) == 1) { .eval prologOv0Fix.add(i) }
}
.var prologOv0Fi = 0
.for (var i = 0; i < prologOv0Base.getSize(); i++) {
    .if ((prologOv0Fi < prologOv0Fix.size()) && (i == prologOv0Fix.get(prologOv0Fi))) {
        .if ((((prologOv0Base.get(i) & $FF) + 2) & $FF) != (prologOv0Check.get(i) & $FF)) { .error "prolog: overlay 0 fixup verify failed at offset " + i }
        .eval prologOv0Fi++
    } else {
        .if ((prologOv0Base.get(i) & $FF) != (prologOv0Check.get(i) & $FF)) { .error "prolog: overlay 0 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv0Base)
.eval prologOvFix.add(prologOv0Fix)
.print "prolog: overlay 0: " + prologOv0Base.getSize() + " bytes, " + prologOv0Fix.size() + " fixups, relocation verification OK"
.var prologOv1Base  = LoadBinary("../tasks-out/temp/prolog.ov1.base.bin")
.var prologOv1Shift = LoadBinary("../tasks-out/temp/prolog.ov1.shift.bin")
.var prologOv1Check = LoadBinary("../tasks-out/temp/prolog.ov1.check.bin")
.var prologOv1Fix   = List()
.if (prologOv1Base.getSize() > prologWinSize) { .error "prolog: overlay 1 is longer than the window" }
.for (var i = 0; i < prologOv1Base.getSize(); i++) {
    .if (((prologOv1Shift.get(i) & $FF) - (prologOv1Base.get(i) & $FF)) == 1) { .eval prologOv1Fix.add(i) }
}
.var prologOv1Fi = 0
.for (var i = 0; i < prologOv1Base.getSize(); i++) {
    .if ((prologOv1Fi < prologOv1Fix.size()) && (i == prologOv1Fix.get(prologOv1Fi))) {
        .if ((((prologOv1Base.get(i) & $FF) + 2) & $FF) != (prologOv1Check.get(i) & $FF)) { .error "prolog: overlay 1 fixup verify failed at offset " + i }
        .eval prologOv1Fi++
    } else {
        .if ((prologOv1Base.get(i) & $FF) != (prologOv1Check.get(i) & $FF)) { .error "prolog: overlay 1 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv1Base)
.eval prologOvFix.add(prologOv1Fix)
.print "prolog: overlay 1: " + prologOv1Base.getSize() + " bytes, " + prologOv1Fix.size() + " fixups, relocation verification OK"
.var prologOv2Base  = LoadBinary("../tasks-out/temp/prolog.ov2.base.bin")
.var prologOv2Shift = LoadBinary("../tasks-out/temp/prolog.ov2.shift.bin")
.var prologOv2Check = LoadBinary("../tasks-out/temp/prolog.ov2.check.bin")
.var prologOv2Fix   = List()
.if (prologOv2Base.getSize() > prologWinSize) { .error "prolog: overlay 2 is longer than the window" }
.for (var i = 0; i < prologOv2Base.getSize(); i++) {
    .if (((prologOv2Shift.get(i) & $FF) - (prologOv2Base.get(i) & $FF)) == 1) { .eval prologOv2Fix.add(i) }
}
.var prologOv2Fi = 0
.for (var i = 0; i < prologOv2Base.getSize(); i++) {
    .if ((prologOv2Fi < prologOv2Fix.size()) && (i == prologOv2Fix.get(prologOv2Fi))) {
        .if ((((prologOv2Base.get(i) & $FF) + 2) & $FF) != (prologOv2Check.get(i) & $FF)) { .error "prolog: overlay 2 fixup verify failed at offset " + i }
        .eval prologOv2Fi++
    } else {
        .if ((prologOv2Base.get(i) & $FF) != (prologOv2Check.get(i) & $FF)) { .error "prolog: overlay 2 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv2Base)
.eval prologOvFix.add(prologOv2Fix)
.print "prolog: overlay 2: " + prologOv2Base.getSize() + " bytes, " + prologOv2Fix.size() + " fixups, relocation verification OK"
.var prologOv3Base  = LoadBinary("../tasks-out/temp/prolog.ov3.base.bin")
.var prologOv3Shift = LoadBinary("../tasks-out/temp/prolog.ov3.shift.bin")
.var prologOv3Check = LoadBinary("../tasks-out/temp/prolog.ov3.check.bin")
.var prologOv3Fix   = List()
.if (prologOv3Base.getSize() > prologWinSize) { .error "prolog: overlay 3 is longer than the window" }
.for (var i = 0; i < prologOv3Base.getSize(); i++) {
    .if (((prologOv3Shift.get(i) & $FF) - (prologOv3Base.get(i) & $FF)) == 1) { .eval prologOv3Fix.add(i) }
}
.var prologOv3Fi = 0
.for (var i = 0; i < prologOv3Base.getSize(); i++) {
    .if ((prologOv3Fi < prologOv3Fix.size()) && (i == prologOv3Fix.get(prologOv3Fi))) {
        .if ((((prologOv3Base.get(i) & $FF) + 2) & $FF) != (prologOv3Check.get(i) & $FF)) { .error "prolog: overlay 3 fixup verify failed at offset " + i }
        .eval prologOv3Fi++
    } else {
        .if ((prologOv3Base.get(i) & $FF) != (prologOv3Check.get(i) & $FF)) { .error "prolog: overlay 3 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv3Base)
.eval prologOvFix.add(prologOv3Fix)
.print "prolog: overlay 3: " + prologOv3Base.getSize() + " bytes, " + prologOv3Fix.size() + " fixups, relocation verification OK"
.var prologOv4Base  = LoadBinary("../tasks-out/temp/prolog.ov4.base.bin")
.var prologOv4Shift = LoadBinary("../tasks-out/temp/prolog.ov4.shift.bin")
.var prologOv4Check = LoadBinary("../tasks-out/temp/prolog.ov4.check.bin")
.var prologOv4Fix   = List()
.if (prologOv4Base.getSize() > prologWinSize) { .error "prolog: overlay 4 is longer than the window" }
.for (var i = 0; i < prologOv4Base.getSize(); i++) {
    .if (((prologOv4Shift.get(i) & $FF) - (prologOv4Base.get(i) & $FF)) == 1) { .eval prologOv4Fix.add(i) }
}
.var prologOv4Fi = 0
.for (var i = 0; i < prologOv4Base.getSize(); i++) {
    .if ((prologOv4Fi < prologOv4Fix.size()) && (i == prologOv4Fix.get(prologOv4Fi))) {
        .if ((((prologOv4Base.get(i) & $FF) + 2) & $FF) != (prologOv4Check.get(i) & $FF)) { .error "prolog: overlay 4 fixup verify failed at offset " + i }
        .eval prologOv4Fi++
    } else {
        .if ((prologOv4Base.get(i) & $FF) != (prologOv4Check.get(i) & $FF)) { .error "prolog: overlay 4 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv4Base)
.eval prologOvFix.add(prologOv4Fix)
.print "prolog: overlay 4: " + prologOv4Base.getSize() + " bytes, " + prologOv4Fix.size() + " fixups, relocation verification OK"
.var prologOv5Base  = LoadBinary("../tasks-out/temp/prolog.ov5.base.bin")
.var prologOv5Shift = LoadBinary("../tasks-out/temp/prolog.ov5.shift.bin")
.var prologOv5Check = LoadBinary("../tasks-out/temp/prolog.ov5.check.bin")
.var prologOv5Fix   = List()
.if (prologOv5Base.getSize() > prologWinSize) { .error "prolog: overlay 5 is longer than the window" }
.for (var i = 0; i < prologOv5Base.getSize(); i++) {
    .if (((prologOv5Shift.get(i) & $FF) - (prologOv5Base.get(i) & $FF)) == 1) { .eval prologOv5Fix.add(i) }
}
.var prologOv5Fi = 0
.for (var i = 0; i < prologOv5Base.getSize(); i++) {
    .if ((prologOv5Fi < prologOv5Fix.size()) && (i == prologOv5Fix.get(prologOv5Fi))) {
        .if ((((prologOv5Base.get(i) & $FF) + 2) & $FF) != (prologOv5Check.get(i) & $FF)) { .error "prolog: overlay 5 fixup verify failed at offset " + i }
        .eval prologOv5Fi++
    } else {
        .if ((prologOv5Base.get(i) & $FF) != (prologOv5Check.get(i) & $FF)) { .error "prolog: overlay 5 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv5Base)
.eval prologOvFix.add(prologOv5Fix)
.print "prolog: overlay 5: " + prologOv5Base.getSize() + " bytes, " + prologOv5Fix.size() + " fixups, relocation verification OK"
.var prologOv6Base  = LoadBinary("../tasks-out/temp/prolog.ov6.base.bin")
.var prologOv6Shift = LoadBinary("../tasks-out/temp/prolog.ov6.shift.bin")
.var prologOv6Check = LoadBinary("../tasks-out/temp/prolog.ov6.check.bin")
.var prologOv6Fix   = List()
.if (prologOv6Base.getSize() > prologWinSize) { .error "prolog: overlay 6 is longer than the window" }
.for (var i = 0; i < prologOv6Base.getSize(); i++) {
    .if (((prologOv6Shift.get(i) & $FF) - (prologOv6Base.get(i) & $FF)) == 1) { .eval prologOv6Fix.add(i) }
}
.var prologOv6Fi = 0
.for (var i = 0; i < prologOv6Base.getSize(); i++) {
    .if ((prologOv6Fi < prologOv6Fix.size()) && (i == prologOv6Fix.get(prologOv6Fi))) {
        .if ((((prologOv6Base.get(i) & $FF) + 2) & $FF) != (prologOv6Check.get(i) & $FF)) { .error "prolog: overlay 6 fixup verify failed at offset " + i }
        .eval prologOv6Fi++
    } else {
        .if ((prologOv6Base.get(i) & $FF) != (prologOv6Check.get(i) & $FF)) { .error "prolog: overlay 6 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv6Base)
.eval prologOvFix.add(prologOv6Fix)
.print "prolog: overlay 6: " + prologOv6Base.getSize() + " bytes, " + prologOv6Fix.size() + " fixups, relocation verification OK"
.var prologOv7Base  = LoadBinary("../tasks-out/temp/prolog.ov7.base.bin")
.var prologOv7Shift = LoadBinary("../tasks-out/temp/prolog.ov7.shift.bin")
.var prologOv7Check = LoadBinary("../tasks-out/temp/prolog.ov7.check.bin")
.var prologOv7Fix   = List()
.if (prologOv7Base.getSize() > prologWinSize) { .error "prolog: overlay 7 is longer than the window" }
.for (var i = 0; i < prologOv7Base.getSize(); i++) {
    .if (((prologOv7Shift.get(i) & $FF) - (prologOv7Base.get(i) & $FF)) == 1) { .eval prologOv7Fix.add(i) }
}
.var prologOv7Fi = 0
.for (var i = 0; i < prologOv7Base.getSize(); i++) {
    .if ((prologOv7Fi < prologOv7Fix.size()) && (i == prologOv7Fix.get(prologOv7Fi))) {
        .if ((((prologOv7Base.get(i) & $FF) + 2) & $FF) != (prologOv7Check.get(i) & $FF)) { .error "prolog: overlay 7 fixup verify failed at offset " + i }
        .eval prologOv7Fi++
    } else {
        .if ((prologOv7Base.get(i) & $FF) != (prologOv7Check.get(i) & $FF)) { .error "prolog: overlay 7 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv7Base)
.eval prologOvFix.add(prologOv7Fix)
.print "prolog: overlay 7: " + prologOv7Base.getSize() + " bytes, " + prologOv7Fix.size() + " fixups, relocation verification OK"
.var prologOv8Base  = LoadBinary("../tasks-out/temp/prolog.ov8.base.bin")
.var prologOv8Shift = LoadBinary("../tasks-out/temp/prolog.ov8.shift.bin")
.var prologOv8Check = LoadBinary("../tasks-out/temp/prolog.ov8.check.bin")
.var prologOv8Fix   = List()
.if (prologOv8Base.getSize() > prologWinSize) { .error "prolog: overlay 8 is longer than the window" }
.for (var i = 0; i < prologOv8Base.getSize(); i++) {
    .if (((prologOv8Shift.get(i) & $FF) - (prologOv8Base.get(i) & $FF)) == 1) { .eval prologOv8Fix.add(i) }
}
.var prologOv8Fi = 0
.for (var i = 0; i < prologOv8Base.getSize(); i++) {
    .if ((prologOv8Fi < prologOv8Fix.size()) && (i == prologOv8Fix.get(prologOv8Fi))) {
        .if ((((prologOv8Base.get(i) & $FF) + 2) & $FF) != (prologOv8Check.get(i) & $FF)) { .error "prolog: overlay 8 fixup verify failed at offset " + i }
        .eval prologOv8Fi++
    } else {
        .if ((prologOv8Base.get(i) & $FF) != (prologOv8Check.get(i) & $FF)) { .error "prolog: overlay 8 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv8Base)
.eval prologOvFix.add(prologOv8Fix)
.print "prolog: overlay 8: " + prologOv8Base.getSize() + " bytes, " + prologOv8Fix.size() + " fixups, relocation verification OK"
.var prologOv9Base  = LoadBinary("../tasks-out/temp/prolog.ov9.base.bin")
.var prologOv9Shift = LoadBinary("../tasks-out/temp/prolog.ov9.shift.bin")
.var prologOv9Check = LoadBinary("../tasks-out/temp/prolog.ov9.check.bin")
.var prologOv9Fix   = List()
.if (prologOv9Base.getSize() > prologWinSize) { .error "prolog: overlay 9 is longer than the window" }
.for (var i = 0; i < prologOv9Base.getSize(); i++) {
    .if (((prologOv9Shift.get(i) & $FF) - (prologOv9Base.get(i) & $FF)) == 1) { .eval prologOv9Fix.add(i) }
}
.var prologOv9Fi = 0
.for (var i = 0; i < prologOv9Base.getSize(); i++) {
    .if ((prologOv9Fi < prologOv9Fix.size()) && (i == prologOv9Fix.get(prologOv9Fi))) {
        .if ((((prologOv9Base.get(i) & $FF) + 2) & $FF) != (prologOv9Check.get(i) & $FF)) { .error "prolog: overlay 9 fixup verify failed at offset " + i }
        .eval prologOv9Fi++
    } else {
        .if ((prologOv9Base.get(i) & $FF) != (prologOv9Check.get(i) & $FF)) { .error "prolog: overlay 9 non-fixup byte changed at offset " + i }
    }
}
.eval prologOvBodies.add(prologOv9Base)
.eval prologOvFix.add(prologOv9Fix)
.print "prolog: overlay 9: " + prologOv9Base.getSize() + " bytes, " + prologOv9Fix.size() + " fixups, relocation verification OK"
// the build stamp: a 16-bit rotate-and-add over the code (stamp word zero) and
// every overlay body; the task compares its copy with the directory's
.var prologStamp = 0
.for (var i = 0; i < prologCodeSize; i++) { .eval prologStamp = (((prologStamp << 1) | (prologStamp >> 15)) + (prologBase.get(256 + i) & $FF)) & $FFFF }
.for (var k = 0; k < prologOvBodies.size(); k++) {
    .var b = prologOvBodies.get(k)
    .for (var i = 0; i < b.getSize(); i++) { .eval prologStamp = (((prologStamp << 1) | (prologStamp >> 15)) + (b.get(i) & $FF)) & $FFFF }
}
.if (prologStamp == 0) { .eval prologStamp = 1 }
.print "prolog: 10 overlays, window " + prologWinSize + " bytes at code offset " + prologWinOff + ", stamp $" + toHexString(prologStamp)

.segmentdef prologFinal [outBin="../tasks-out/prolog.bin"]
.segment prologFinal

// magic byte 1 (+0) is shared.
.fill 2, prologBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + prologNameLen, prologBase.get(2 + i)      // flags..libMask hi..name
    .word prologFixups.size()                          // fixup count (16-bit)
    .word 256 + prologCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + prologNameLen > 255) {
        .error "prolog: header overflow"
    }
    .fill 255 - (18 + prologNameLen), 0                // pad up to the version byte
    .byte prologBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    // code body, with the build stamp in the task's stamp word
    .fill prologCodeSize, (i == prologStampOff) ? <prologStamp : ((i == prologStampOff + 1) ? >prologStamp : prologBase.get(256 + i))
    .for (var f = 0; f < prologFixups.size(); f++) {
        .word prologFixups.get(f)
    }
    .word $FFFF

// --- the overlay files ---
.var prologOvFileOf = List().add(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
.var prologOvPos = List()
.var prologFilePos = List().add(8 + 9 * prologOvBodies.size())
.for (var k = 0; k < prologOvBodies.size(); k++) {
    .var f = prologOvFileOf.get(k)
    .eval prologOvPos.add(prologFilePos.get(f))
    .eval prologFilePos.set(f, prologFilePos.get(f) + prologOvBodies.get(k).getSize() + 2 * prologOvFix.get(k).size() + 2)
}
.for (var f = 0; f < prologFilePos.size(); f++) {
    .if (prologFilePos.get(f) > $FFFF) { .error "prolog: overlay file " + f + " is over 64 KB (an REU FS file's size is 16-bit)" }
}
.segmentdef prologOvl0 [outBin="../tasks-out/prolog.ovl"]
.segment prologOvl0
    .byte $4F, $56                                  // O, V
    .word prologStamp
    .byte prologOvBodies.size()
    .word prologWinSize
    .byte 1
    .for (var k = 0; k < prologOvBodies.size(); k++) {
        .var len = prologOvBodies.get(k).getSize()
        .byte prologOvFileOf.get(k)
        .word prologOvPos.get(k), len, prologOvPos.get(k) + len, prologOvFix.get(k).size()
    }
    .for (var k = 0; k < prologOvBodies.size(); k++) {
        .if (prologOvFileOf.get(k) == 0) {
            .var b = prologOvBodies.get(k)
            .fill b.getSize(), b.get(i)
            .var fx = prologOvFix.get(k)
            .for (var x = 0; x < fx.size(); x++) { .word fx.get(x) }
            .word $FFFF
        }
    }

// --- dirlib - lib 15 (lazy), relocatable; directory/path helpers behind nine entries (resolve/mkdir/rmdir/getCwd/setCwd/split/openPath/createPath/renamePath, calls 64-72); per-task cwd stored in taskCwdLo/Hi ---
.var dirlibBase     = LoadBinary("../tasks-out/temp/dirlib.base.bin")
.var dirlibShift    = LoadBinary("../tasks-out/temp/dirlib.shift.bin")
.var dirlibCheck    = LoadBinary("../tasks-out/temp/dirlib.check.bin")
.var dirlibNameLen  = dirlibBase.get(13)
.var dirlibCodeSize = dirlibBase.getSize() - 256
.var dirlibFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < dirlibBase.getSize(); i++) {
    .if (((dirlibShift.get(i) & $FF) - (dirlibBase.get(i) & $FF)) == 1) {
        .eval dirlibFixups.add(i - 256)
    }
}
.print "dirlib: " + dirlibCodeSize + " bytes of code, " + dirlibFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < dirlibFixups.size(); f++) {
    .var idx = 256 + dirlibFixups.get(f)
    .if ((((dirlibBase.get(idx) & $FF) + 2) & $FF) != (dirlibCheck.get(idx) & $FF)) {
        .error "dirlib: fixup verify failed at code offset " + dirlibFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var dirlibFi = 0
.for (var i = 256; i < dirlibBase.getSize(); i++) {
    .if ((dirlibFi < dirlibFixups.size()) && (i - 256 == dirlibFixups.get(dirlibFi))) {
        .eval dirlibFi++
    } else {
        .if ((dirlibBase.get(i) & $FF) != (dirlibCheck.get(i) & $FF)) {
            .error "dirlib: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "dirlib: relocation verification OK"

.segmentdef dirlibFinal [outBin="../tasks-out/dirlib.bin"]
.segment dirlibFinal

// magic byte 1 (+0) is shared.
.fill 2, dirlibBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + dirlibNameLen, dirlibBase.get(2 + i)      // flags..libMask hi..name
    .word dirlibFixups.size()                          // fixup count (16-bit)
    .word 256 + dirlibCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + dirlibNameLen > 255) {
        .error "dirlib: header overflow"
    }
    .fill 255 - (18 + dirlibNameLen), 0                // pad up to the version byte
    .byte dirlibBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill dirlibCodeSize, dirlibBase.get(256 + i)         // code body
    .for (var f = 0; f < dirlibFixups.size(); f++) {
        .word dirlibFixups.get(f)
    }
    .word $FFFF

// --- mkdir - create a directory path (dir.lib) ---
.var mkdirBase     = LoadBinary("../tasks-out/temp/mkdir.base.bin")
.var mkdirShift    = LoadBinary("../tasks-out/temp/mkdir.shift.bin")
.var mkdirCheck    = LoadBinary("../tasks-out/temp/mkdir.check.bin")
.var mkdirNameLen  = mkdirBase.get(13)
.var mkdirCodeSize = mkdirBase.getSize() - 256
.var mkdirFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < mkdirBase.getSize(); i++) {
    .if (((mkdirShift.get(i) & $FF) - (mkdirBase.get(i) & $FF)) == 1) {
        .eval mkdirFixups.add(i - 256)
    }
}
.print "mkdir: " + mkdirCodeSize + " bytes of code, " + mkdirFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < mkdirFixups.size(); f++) {
    .var idx = 256 + mkdirFixups.get(f)
    .if ((((mkdirBase.get(idx) & $FF) + 2) & $FF) != (mkdirCheck.get(idx) & $FF)) {
        .error "mkdir: fixup verify failed at code offset " + mkdirFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var mkdirFi = 0
.for (var i = 256; i < mkdirBase.getSize(); i++) {
    .if ((mkdirFi < mkdirFixups.size()) && (i - 256 == mkdirFixups.get(mkdirFi))) {
        .eval mkdirFi++
    } else {
        .if ((mkdirBase.get(i) & $FF) != (mkdirCheck.get(i) & $FF)) {
            .error "mkdir: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "mkdir: relocation verification OK"

.segmentdef mkdirFinal [outBin="../tasks-out/mkdir.bin"]
.segment mkdirFinal

// magic byte 1 (+0) is shared.
.fill 2, mkdirBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + mkdirNameLen, mkdirBase.get(2 + i)      // flags..libMask hi..name
    .word mkdirFixups.size()                          // fixup count (16-bit)
    .word 256 + mkdirCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + mkdirNameLen > 255) {
        .error "mkdir: header overflow"
    }
    .fill 255 - (18 + mkdirNameLen), 0                // pad up to the version byte
    .byte mkdirBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill mkdirCodeSize, mkdirBase.get(256 + i)         // code body
    .for (var f = 0; f < mkdirFixups.size(); f++) {
        .word mkdirFixups.get(f)
    }
    .word $FFFF

// --- rmdir - remove an empty directory path (dir.lib) ---
.var rmdirBase     = LoadBinary("../tasks-out/temp/rmdir.base.bin")
.var rmdirShift    = LoadBinary("../tasks-out/temp/rmdir.shift.bin")
.var rmdirCheck    = LoadBinary("../tasks-out/temp/rmdir.check.bin")
.var rmdirNameLen  = rmdirBase.get(13)
.var rmdirCodeSize = rmdirBase.getSize() - 256
.var rmdirFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < rmdirBase.getSize(); i++) {
    .if (((rmdirShift.get(i) & $FF) - (rmdirBase.get(i) & $FF)) == 1) {
        .eval rmdirFixups.add(i - 256)
    }
}
.print "rmdir: " + rmdirCodeSize + " bytes of code, " + rmdirFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < rmdirFixups.size(); f++) {
    .var idx = 256 + rmdirFixups.get(f)
    .if ((((rmdirBase.get(idx) & $FF) + 2) & $FF) != (rmdirCheck.get(idx) & $FF)) {
        .error "rmdir: fixup verify failed at code offset " + rmdirFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var rmdirFi = 0
.for (var i = 256; i < rmdirBase.getSize(); i++) {
    .if ((rmdirFi < rmdirFixups.size()) && (i - 256 == rmdirFixups.get(rmdirFi))) {
        .eval rmdirFi++
    } else {
        .if ((rmdirBase.get(i) & $FF) != (rmdirCheck.get(i) & $FF)) {
            .error "rmdir: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "rmdir: relocation verification OK"

.segmentdef rmdirFinal [outBin="../tasks-out/rmdir.bin"]
.segment rmdirFinal

// magic byte 1 (+0) is shared.
.fill 2, rmdirBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + rmdirNameLen, rmdirBase.get(2 + i)      // flags..libMask hi..name
    .word rmdirFixups.size()                          // fixup count (16-bit)
    .word 256 + rmdirCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + rmdirNameLen > 255) {
        .error "rmdir: header overflow"
    }
    .fill 255 - (18 + rmdirNameLen), 0                // pad up to the version byte
    .byte rmdirBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill rmdirCodeSize, rmdirBase.get(256 + i)         // code body
    .for (var f = 0; f < rmdirFixups.size(); f++) {
        .word rmdirFixups.get(f)
    }
    .word $FFFF

// --- cd - change current directory (dir.lib) ---
.var cdBase     = LoadBinary("../tasks-out/temp/cd.base.bin")
.var cdShift    = LoadBinary("../tasks-out/temp/cd.shift.bin")
.var cdCheck    = LoadBinary("../tasks-out/temp/cd.check.bin")
.var cdNameLen  = cdBase.get(13)
.var cdCodeSize = cdBase.getSize() - 256
.var cdFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < cdBase.getSize(); i++) {
    .if (((cdShift.get(i) & $FF) - (cdBase.get(i) & $FF)) == 1) {
        .eval cdFixups.add(i - 256)
    }
}
.print "cd: " + cdCodeSize + " bytes of code, " + cdFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < cdFixups.size(); f++) {
    .var idx = 256 + cdFixups.get(f)
    .if ((((cdBase.get(idx) & $FF) + 2) & $FF) != (cdCheck.get(idx) & $FF)) {
        .error "cd: fixup verify failed at code offset " + cdFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var cdFi = 0
.for (var i = 256; i < cdBase.getSize(); i++) {
    .if ((cdFi < cdFixups.size()) && (i - 256 == cdFixups.get(cdFi))) {
        .eval cdFi++
    } else {
        .if ((cdBase.get(i) & $FF) != (cdCheck.get(i) & $FF)) {
            .error "cd: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "cd: relocation verification OK"

.segmentdef cdFinal [outBin="../tasks-out/cd.bin"]
.segment cdFinal

// magic byte 1 (+0) is shared.
.fill 2, cdBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + cdNameLen, cdBase.get(2 + i)      // flags..libMask hi..name
    .word cdFixups.size()                          // fixup count (16-bit)
    .word 256 + cdCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + cdNameLen > 255) {
        .error "cd: header overflow"
    }
    .fill 255 - (18 + cdNameLen), 0                // pad up to the version byte
    .byte cdBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill cdCodeSize, cdBase.get(256 + i)         // code body
    .for (var f = 0; f < cdFixups.size(); f++) {
        .word cdFixups.get(f)
    }
    .word $FFFF

// --- pwd - print current directory path (dir.lib) ---
.var pwdBase     = LoadBinary("../tasks-out/temp/pwd.base.bin")
.var pwdShift    = LoadBinary("../tasks-out/temp/pwd.shift.bin")
.var pwdCheck    = LoadBinary("../tasks-out/temp/pwd.check.bin")
.var pwdNameLen  = pwdBase.get(13)
.var pwdCodeSize = pwdBase.getSize() - 256
.var pwdFixups   = List()

// scan: a code byte that advanced by exactly one page is a high byte.
// Mask both operands to 0..255 - LoadBinary returns signed bytes, and
// an unmasked difference is only correct while no byte crosses $80.
.for (var i = 256; i < pwdBase.getSize(); i++) {
    .if (((pwdShift.get(i) & $FF) - (pwdBase.get(i) & $FF)) == 1) {
        .eval pwdFixups.add(i - 256)
    }
}
.print "pwd: " + pwdCodeSize + " bytes of code, " + pwdFixups.size() + " fixups"

// verify fixups: base + 2 pages must equal check.
.for (var f = 0; f < pwdFixups.size(); f++) {
    .var idx = 256 + pwdFixups.get(f)
    .if ((((pwdBase.get(idx) & $FF) + 2) & $FF) != (pwdCheck.get(idx) & $FF)) {
        .error "pwd: fixup verify failed at code offset " + pwdFixups.get(f)
    }
}

// verify position independence: every NON-fixup byte must be equal.
.var pwdFi = 0
.for (var i = 256; i < pwdBase.getSize(); i++) {
    .if ((pwdFi < pwdFixups.size()) && (i - 256 == pwdFixups.get(pwdFi))) {
        .eval pwdFi++
    } else {
        .if ((pwdBase.get(i) & $FF) != (pwdCheck.get(i) & $FF)) {
            .error "pwd: non-fixup byte changed at code offset " + (i - 256)
        }
    }
}
.print "pwd: relocation verification OK"

.segmentdef pwdFinal [outBin="../tasks-out/pwd.bin"]
.segment pwdFinal

// magic byte 1 (+0) is shared.
.fill 2, pwdBase.get(i)

// Header: flags..name, then the fixup trailer (16-bit count + the
// table offset), then zero padding up to byte 255, which carries the
// interface version (TASK_ABI) exactly as the source header wrote it.
    .fill 12 + pwdNameLen, pwdBase.get(2 + i)      // flags..libMask hi..name
    .word pwdFixups.size()                          // fixup count (16-bit)
    .word 256 + pwdCodeSize                         // fixup_offset (file offset of the table)
    .if (18 + pwdNameLen > 255) {
        .error "pwd: header overflow"
    }
    .fill 255 - (18 + pwdNameLen), 0                // pad up to the version byte
    .byte pwdBase.get(255) & $ff                     // +255: TASK_ABI (HeaderTail)
    .fill pwdCodeSize, pwdBase.get(256 + i)         // code body
    .for (var f = 0; f < pwdFixups.size(); f++) {
        .word pwdFixups.get(f)
    }
    .word $FFFF
