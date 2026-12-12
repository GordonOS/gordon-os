; C:\Dev\gordon-os\reference\stereo-sid\src\stereo-editor-006.prg
;   load $6000  end $6F80
;   entry $6000, $6003, $6006, $6009, $6352, $6435
;
; Mechanical disassembly from tools/dis6502.py --asm. Instructions are the
; code the walk reached from the entry points and from handlers installed
; through the KERNAL/hardware vectors; every other byte is emitted as .byte,
; so code entered only through an indirect jump appears as data. The address
; and raw bytes are in the comment on each line.
;
; hardware touches (25):
;   $6440  sta $d400,y          SID v1
;   $644B  sta $de00,y          IO
;   $6490  sta $dc04            CIA1 timerA
;   $6496  sta $dc05            IO
;   $6525  lda $dc0d            CIA1 icr
;   $6571  sty $d415            IO
;   $6574  sta $d416            IO
;   $657A  sta $d417            IO
;   $6580  sta $d418            SID vol
;   $6583  lda $d41b            IO
;   $6589  lda $d41c            IO
;   $6598  sty $d404            IO
;   $659B  stx $d40b            IO
;   $659E  sta $d412            IO
;   $65D3  sty $df15            IO
;   $65D6  sta $df16            IO
;   $65DC  sta $df17            IO
;   $65E2  sta $df18            IO
;   $65E5  lda $df1b            IO
;   $65EB  lda $df1c            IO
;   $65FA  sty $df04            IO
;   $65FD  stx $df0b            IO
;   $6600  sta $df12            IO
;   $6609  stx $dc04            CIA1 timerA
;   $660C  sty $dc05            IO

        jmp $6352            // $6000  4C 52 63
        jmp $648a            // $6003  4C 8A 64
        jmp $6525            // $6006  4C 25 65
        jmp $6538            // $6009  4C 38 65
        // data $600C-$6351 (838 bytes)
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$01,$01,$01,$01,$02,$04,$08,$10,$20,$01,$02,$04,$01,$02
        .byte $04,$00,$07,$0E,$00,$07,$0E,$02,$02,$FE,$02,$02,$FE,$FE,$00,$01
        .byte $00,$FF,$00,$02,$04,$05,$07,$09,$0B,$1E,$18,$8B,$7E,$FA,$06,$AC
        .byte $F3,$E6,$8F,$F8,$2E,$86,$8E,$96,$9F,$A8,$B3,$BD,$C8,$D4,$E1,$EE
        .byte $FD,$8C,$78,$64,$50,$3C,$28,$14,$00,$00,$02,$03,$05,$07,$08,$0A
        .byte $0C,$0D,$0F,$11,$12,$00,$E0,$00,$05,$0A,$00,$05,$0A,$05,$0A,$0F
        .byte $05,$0A,$0F,$F9,$00,$F5,$00,$00,$00,$10,$00,$00,$20,$00,$00,$30
        .byte $00,$00,$40,$00,$00,$50,$00,$00,$60,$00,$00,$70,$00,$00,$80,$00
        .byte $00,$90,$00,$00,$A0,$00
        ldx #$d4             // $6352  A2 D4
        ldy $600f            // $6354  AC 0F 60
        lda $60ee            // $6357  AD EE 60
        beq $6361            // $635A  F0 05
        ldy #$d4             // $635C  A0 D4
        ldx $600f            // $635E  AE 0F 60
        sty $600f            // $6361  8C 0F 60
        stx $8f              // $6364  86 8F
        lda #$00             // $6366  A9 00
        sta $600c            // $6368  8D 0C 60
        sta $600e            // $636B  8D 0E 60
        sta $600d            // $636E  8D 0D 60
        tay                  // $6371  A8
        sta $6024,y          // $6372  99 24 60
        sta $6124,y          // $6375  99 24 61
        iny                  // $6378  C8
        bne $6372            // $6379  D0 F7
        sta $6224,y          // $637B  99 24 62
        iny                  // $637E  C8
        cpy #$a7             // $637F  C0 A7
        bne $637b            // $6381  D0 F8
        jsr $6435            // $6383  20 35 64
        ldx #$95             // $6386  A2 95
        ldy #$42             // $6388  A0 42
        lda $02a6            // $638A  AD A6 02
        beq $6393            // $638D  F0 04
        ldx #$25             // $638F  A2 25
        ldy #$40             // $6391  A0 40
        stx $60d8            // $6393  8E D8 60
        sty $60d9            // $6396  8C D9 60
        ldx #$01             // $6399  A2 01
        lda #$08             // $639B  A9 08
        sta $60c8,x          // $639D  9D C8 60
        sta $60d0,x          // $63A0  9D D0 60
        lda #$90             // $63A3  A9 90
        sta $60d2,x          // $63A5  9D D2 60
        lda #$60             // $63A8  A9 60
        sta $60ef,x          // $63AA  9D EF 60
        lda #$0c             // $63AD  A9 0C
        sta $60d4,x          // $63AF  9D D4 60
        lda #$ff             // $63B2  A9 FF
        sta $60ec,x          // $63B4  9D EC 60
        dex                  // $63B7  CA
        bpl $639b            // $63B8  10 E1
        lda $60d8            // $63BA  AD D8 60
        sta $60d6            // $63BD  8D D6 60
        lda $60d9            // $63C0  AD D9 60
        sta $60d7            // $63C3  8D D7 60
        ldx #$05             // $63C6  A2 05
        lda #$ff             // $63C8  A9 FF
        sta $6038,x          // $63CA  9D 38 60
        lda #$01             // $63CD  A9 01
        sta $60f1,x          // $63CF  9D F1 60
        sta $6074,x          // $63D2  9D 74 60
        txa                  // $63D5  8A
        sta $60f7,x          // $63D6  9D F7 60
        sta $618b,x          // $63D9  9D 8B 61
        lda #$04             // $63DC  A9 04
        sta $6068,x          // $63DE  9D 68 60
        lda $6323,x          // $63E1  BD 23 63
        sta $61a3,x          // $63E4  9D A3 61
        lda #$5b             // $63E7  A9 5B
        sta $60b0,x          // $63E9  9D B0 60
        lda #$0e             // $63EC  A9 0E
        sta $60b6,x          // $63EE  9D B6 60
        lda #$08             // $63F1  A9 08
        sta $6181,x          // $63F3  9D 81 61
        sta $6050,x          // $63F6  9D 50 60
        lda #$40             // $63F9  A9 40
        sta $6056,x          // $63FB  9D 56 60
        lda #$20             // $63FE  A9 20
        sta $605c,x          // $6400  9D 5C 60
        lda #$f5             // $6403  A9 F5
        sta $6062,x          // $6405  9D 62 60
        dex                  // $6408  CA
        bpl $63c8            // $6409  10 BD
        txa                  // $640B  8A
        ldx #$17             // $640C  A2 17
        sta $629b,x          // $640E  9D 9B 62
        sta $62b3,x          // $6411  9D B3 62
        dex                  // $6414  CA
        bpl $640e            // $6415  10 F7
        ldx #$05             // $6417  A2 05
        lda $6012,x          // $6419  BD 12 60
        sta $6191,x          // $641C  9D 91 61
        lda $6018,x          // $641F  BD 18 60
        sta $6197,x          // $6422  9D 97 61
        dex                  // $6425  CA
        bpl $6419            // $6426  10 F1
        ldx $6010            // $6428  AE 10 60
        lda $600f            // $642B  AD 0F 60
        bne $6432            // $642E  D0 02
        ldx #$01             // $6430  A2 01
        stx $8e              // $6432  86 8E
        rts                  // $6434  60
        ldy #$18             // $6435  A0 18
        lda #$00             // $6437  A9 00
        ldx $8f              // $6439  A6 8F
        beq $6443            // $643B  F0 06
        stx $6442            // $643D  8E 42 64
        sta $d400,y          // $6440  99 00 D4  SID v1
        ldx $600f            // $6443  AE 0F 60
        beq $644e            // $6446  F0 06
        stx $644d            // $6448  8E 4D 64
        sta $de00,y          // $644B  99 00 DE
        dey                  // $644E  88
        bpl $6439            // $644F  10 E8
        stx $65d5            // $6451  8E D5 65
        stx $65d8            // $6454  8E D8 65
        stx $65de            // $6457  8E DE 65
        stx $65e4            // $645A  8E E4 65
        stx $65e7            // $645D  8E E7 65
        stx $65ed            // $6460  8E ED 65
        stx $65fc            // $6463  8E FC 65
        stx $65ff            // $6466  8E FF 65
        stx $6602            // $6469  8E 02 66
        ldx $8f              // $646C  A6 8F
        stx $6573            // $646E  8E 73 65
        stx $6576            // $6471  8E 76 65
        stx $657c            // $6474  8E 7C 65
        stx $6582            // $6477  8E 82 65
        stx $6585            // $647A  8E 85 65
        stx $658b            // $647D  8E 8B 65
        stx $659a            // $6480  8E 9A 65
        stx $659d            // $6483  8E 9D 65
        stx $65a0            // $6486  8E A0 65
        rts                  // $6489  60
        jsr $6435            // $648A  20 35 64
        lda $60d8            // $648D  AD D8 60
        sta $dc04            // $6490  8D 04 DC  CIA1 timerA
        lda $60d9            // $6493  AD D9 60
        sta $dc05            // $6496  8D 05 DC
        rts                  // $6499  60
        sta $fc              // $649A  85 FC
        ldx #$00             // $649C  A2 00
        lda $600c            // $649E  AD 0C 60
        and $62d1,x          // $64A1  3D D1 62
        beq $6504            // $64A4  F0 5E
        lda $62dd,x          // $64A6  BD DD 62
        sta $fb              // $64A9  85 FB
        lda $601e,x          // $64AB  BD 1E 60
        beq $650a            // $64AE  F0 5A
        lda $603e,x          // $64B0  BD 3E 60
        clc                  // $64B3  18
        adc $6115,x          // $64B4  7D 15 61
        tay                  // $64B7  A8
        lda $6044,x          // $64B8  BD 44 60
        adc $611b,x          // $64BB  7D 1B 61
        pha                  // $64BE  48
        tya                  // $64BF  98
        clc                  // $64C0  18
        adc $61c1,x          // $64C1  7D C1 61
        ldy #$00             // $64C4  A0 00
        sta ($fb),y          // $64C6  91 FB
        pla                  // $64C8  68
        adc $61c7,x          // $64C9  7D C7 61
        iny                  // $64CC  C8
        sta ($fb),y          // $64CD  91 FB
        lda $617b,x          // $64CF  BD 7B 61
        clc                  // $64D2  18
        adc $6139,x          // $64D3  7D 39 61
        sta $ff              // $64D6  85 FF
        lda $6181,x          // $64D8  BD 81 61
        adc $613f,x          // $64DB  7D 3F 61
        pha                  // $64DE  48
        lda $ff              // $64DF  A5 FF
        clc                  // $64E1  18
        adc $61cd,x          // $64E2  7D CD 61
        iny                  // $64E5  C8
        sta ($fb),y          // $64E6  91 FB
        pla                  // $64E8  68
        adc $61d3,x          // $64E9  7D D3 61
        iny                  // $64EC  C8
        sta ($fb),y          // $64ED  91 FB
        ldy #$05             // $64EF  A0 05
        lda $605c,x          // $64F1  BD 5C 60
        sta ($fb),y          // $64F4  91 FB
        lda $6062,x          // $64F6  BD 62 60
        iny                  // $64F9  C8
        sta ($fb),y          // $64FA  91 FB
        lda $6056,x          // $64FC  BD 56 60
        and #$f7             // $64FF  29 F7
        sta $6056,x          // $6501  9D 56 60
        inx                  // $6504  E8
        cpx #$03             // $6505  E0 03
        bcc $649e            // $6507  90 95
        rts                  // $6509  60
        lda $6056,x          // $650A  BD 56 60
        ora #$08             // $650D  09 08
        sta $6056,x          // $650F  9D 56 60
        jmp $6504            // $6512  4C 04 65
        lda #$01             // $6515  A9 01
        sta $600d            // $6517  8D 0D 60
        lda #$00             // $651A  A9 00
        sta $600c            // $651C  8D 0C 60
        lda #$3f             // $651F  A9 3F
        sta $600e            // $6521  8D 0E 60
        rts                  // $6524  60
        lda $dc0d            // $6525  AD 0D DC  CIA1 icr
        lda $600c            // $6528  AD 0C 60
        bmi $6515            // $652B  30 E8
        ora #$80             // $652D  09 80
        tay                  // $652F  A8
        and #$3f             // $6530  29 3F
        beq $6524            // $6532  F0 F0
        sty $600c            // $6534  8C 0C 60
        cli                  // $6537  58
        lda $6011            // $6538  AD 11 60
        beq $6540            // $653B  F0 03
        jmp $660f            // $653D  4C 0F 66
        lda $8f              // $6540  A5 8F
        beq $65a1            // $6542  F0 5D
        ldx #$00             // $6544  A2 00
        stx $649d            // $6546  8E 9D 64
        ldx #$03             // $6549  A2 03
        stx $6506            // $654B  8E 06 65
        jsr $649a            // $654E  20 9A 64
        lda $6187            // $6551  AD 87 61
        clc                  // $6554  18
        adc $61d9            // $6555  6D D9 61
        pha                  // $6558  48
        and #$07             // $6559  29 07
        tay                  // $655B  A8
        lda $61db            // $655C  AD DB 61
        adc #$00             // $655F  69 00
        sta $ff              // $6561  85 FF
        pla                  // $6563  68
        lsr $ff              // $6564  46 FF
        ror a                // $6566  6A
        lsr $ff              // $6567  46 FF
        ror a                // $6569  6A
        lsr $ff              // $656A  46 FF
        ror a                // $656C  6A
        clc                  // $656D  18
        adc $6189            // $656E  6D 89 61
        sty $d415            // $6571  8C 15 D4
        sta $d416            // $6574  8D 16 D4
        lda $60c8            // $6577  AD C8 60
        sta $d417            // $657A  8D 17 D4
        lda $60d0            // $657D  AD D0 60
        sta $d418            // $6580  8D 18 D4  SID vol
        lda $d41b            // $6583  AD 1B D4
        sta $61aa            // $6586  8D AA 61
        lda $d41c            // $6589  AD 1C D4
        sta $61ab            // $658C  8D AB 61
        ldy $6056            // $658F  AC 56 60
        ldx $6057            // $6592  AE 57 60
        lda $6058            // $6595  AD 58 60
        sty $d404            // $6598  8C 04 D4
        stx $d40b            // $659B  8E 0B D4
        sta $d412            // $659E  8D 12 D4
        lda $600f            // $65A1  AD 0F 60
        beq $6603            // $65A4  F0 5D
        ldx #$03             // $65A6  A2 03
        stx $649d            // $65A8  8E 9D 64
        ldx #$06             // $65AB  A2 06
        stx $6506            // $65AD  8E 06 65
        jsr $649a            // $65B0  20 9A 64
        lda $6188            // $65B3  AD 88 61
        clc                  // $65B6  18
        adc $61da            // $65B7  6D DA 61
        pha                  // $65BA  48
        and #$07             // $65BB  29 07
        tay                  // $65BD  A8
        lda $61dc            // $65BE  AD DC 61
        adc #$00             // $65C1  69 00
        sta $ff              // $65C3  85 FF
        pla                  // $65C5  68
        lsr $ff              // $65C6  46 FF
        ror a                // $65C8  6A
        lsr $ff              // $65C9  46 FF
        ror a                // $65CB  6A
        lsr $ff              // $65CC  46 FF
        ror a                // $65CE  6A
        clc                  // $65CF  18
        adc $618a            // $65D0  6D 8A 61
        sty $df15            // $65D3  8C 15 DF
        sta $df16            // $65D6  8D 16 DF
        lda $60c9            // $65D9  AD C9 60
        sta $df17            // $65DC  8D 17 DF
        lda $60d1            // $65DF  AD D1 60
        sta $df18            // $65E2  8D 18 DF
        lda $df1b            // $65E5  AD 1B DF
        sta $61ad            // $65E8  8D AD 61
        lda $df1c            // $65EB  AD 1C DF
        sta $61ae            // $65EE  8D AE 61
        ldy $6059            // $65F1  AC 59 60
        ldx $605a            // $65F4  AE 5A 60
        lda $605b            // $65F7  AD 5B 60
        sty $df04            // $65FA  8C 04 DF
        stx $df0b            // $65FD  8E 0B DF
        sta $df12            // $6600  8D 12 DF
        ldx $60d6            // $6603  AE D6 60
        ldy $60d7            // $6606  AC D7 60
        stx $dc04            // $6609  8E 04 DC  CIA1 timerA
        sty $dc05            // $660C  8C 05 DC
        lda $8f              // $660F  A5 8F
        beq $6635            // $6611  F0 22
        lda $60d2            // $6613  AD D2 60
        sta $8c              // $6616  85 8C
        lda $60ef            // $6618  AD EF 60
        sta $8d              // $661B  85 8D
        ldx #$00             // $661D  A2 00
        lda $600c            // $661F  AD 0C 60
        and $62d1,x          // $6622  3D D1 62
        beq $6630            // $6625  F0 09
        jsr $6767            // $6627  20 67 67
        lda $600d            // $662A  AD 0D 60
        beq $6630            // $662D  F0 01
        rts                  // $662F  60
        inx                  // $6630  E8
        cpx #$03             // $6631  E0 03
        bne $661f            // $6633  D0 EA
        lda $8e              // $6635  A5 8E
        beq $6642            // $6637  F0 09
        lda $600f            // $6639  AD 0F 60
        beq $6664            // $663C  F0 26
        dec $8e              // $663E  C6 8E
        bpl $6664            // $6640  10 22
        lda $60d3            // $6642  AD D3 60
        sta $8c              // $6645  85 8C
        lda $60f0            // $6647  AD F0 60
        sta $8d              // $664A  85 8D
        ldx #$03             // $664C  A2 03
        lda $600c            // $664E  AD 0C 60
        and $62d1,x          // $6651  3D D1 62
        beq $665f            // $6654  F0 09
        jsr $6767            // $6656  20 67 67
        lda $600d            // $6659  AD 0D 60
        beq $665f            // $665C  F0 01
        rts                  // $665E  60
        inx                  // $665F  E8
        cpx #$06             // $6660  E0 06
        bne $664e            // $6662  D0 EA
        lda $6011            // $6664  AD 11 60
        beq $666a            // $6667  F0 01
        rts                  // $6669  60
        ldx #$01             // $666A  A2 01
        ldy #$03             // $666C  A0 03
        lda $60e6,x          // $666E  BD E6 60
        bne $66c5            // $6671  D0 52
        lda $60e8,x          // $6673  BD E8 60
        ora $60ea,x          // $6676  1D EA 60
        beq $66f3            // $6679  F0 78
        lda $61dd,x          // $667B  BD DD 61
        bne $66a8            // $667E  D0 28
        lda $60e8,x          // $6680  BD E8 60
        beq $66ad            // $6683  F0 28
        clc                  // $6685  18
        adc $61a9,y          // $6686  79 A9 61
        bcs $6692            // $6689  B0 07
        cmp $60ec,x          // $668B  DD EC 60
        bcc $66f0            // $668E  90 60
        beq $66f0            // $6690  F0 5E
        lda #$00             // $6692  A9 00
        sta $61dd,x          // $6694  9D DD 61
        lda $60ea,x          // $6697  BD EA 60
        beq $66f0            // $669A  F0 54
        inc $61dd,x          // $669C  FE DD 61
        lda $61a9,y          // $669F  B9 A9 61
        sbc $60ea,x          // $66A2  FD EA 60
        jmp $66f0            // $66A5  4C F0 66
        lda $60ea,x          // $66A8  BD EA 60
        beq $6680            // $66AB  F0 D3
        lda $61a9,y          // $66AD  B9 A9 61
        sec                  // $66B0  38
        sbc $60ea,x          // $66B1  FD EA 60
        bcs $66f0            // $66B4  B0 3A
        lda #$00             // $66B6  A9 00
        sta $61dd,x          // $66B8  9D DD 61
        lda $60e8,x          // $66BB  BD E8 60
        bne $66f0            // $66BE  D0 30
        inc $61dd,x          // $66C0  FE DD 61
        bne $66ed            // $66C3  D0 28
        dec $61df,x          // $66C5  DE DF 61
        bne $66f3            // $66C8  D0 29
        lda $61dd,x          // $66CA  BD DD 61
        bne $66e0            // $66CD  D0 11
        inc $61dd,x          // $66CF  FE DD 61
        lda $60ea,x          // $66D2  BD EA 60
        bne $66d9            // $66D5  D0 02
        lda #$20             // $66D7  A9 20
        sta $61df,x          // $66D9  9D DF 61
        lda #$00             // $66DC  A9 00
        beq $66f0            // $66DE  F0 10
        dec $61dd,x          // $66E0  DE DD 61
        lda $60e8,x          // $66E3  BD E8 60
        bne $66ea            // $66E6  D0 02
        lda #$20             // $66E8  A9 20
        sta $61df,x          // $66EA  9D DF 61
        lda $60ec,x          // $66ED  BD EC 60
        sta $61a9,y          // $66F0  99 A9 61
        ldy #$00             // $66F3  A0 00
        dex                  // $66F5  CA
        bne $66fb            // $66F6  D0 03
        jmp $666e            // $66F8  4C 6E 66
        ldx #$05             // $66FB  A2 05
        lda $61b5,x          // $66FD  BD B5 61
        beq $6750            // $6700  F0 4E
        lda #$00             // $6702  A9 00
        sta $ff              // $6704  85 FF
        ldy $61af,x          // $6706  BC AF 61
        cpx #$03             // $6709  E0 03
        bcc $6710            // $670B  90 03
        iny                  // $670D  C8
        iny                  // $670E  C8
        iny                  // $670F  C8
        lda $61a9,y          // $6710  B9 A9 61
        ldy $61bb,x          // $6713  BC BB 61
        beq $6726            // $6716  F0 0E
        bmi $6722            // $6718  30 08
        asl a                // $671A  0A
        rol $ff              // $671B  26 FF
        dey                  // $671D  88
        bne $671a            // $671E  D0 FA
        beq $6726            // $6720  F0 04
        lsr a                // $6722  4A
        iny                  // $6723  C8
        bne $6722            // $6724  D0 FC
        ldy $61b5,x          // $6726  BC B5 61
        dey                  // $6729  88
        bne $6737            // $672A  D0 0B
        sta $61c1,x          // $672C  9D C1 61
        lda $ff              // $672F  A5 FF
        sta $61c7,x          // $6731  9D C7 61
        jmp $6750            // $6734  4C 50 67
        dey                  // $6737  88
        bne $6745            // $6738  D0 0B
        sta $61cd,x          // $673A  9D CD 61
        lda $ff              // $673D  A5 FF
        sta $61d3,x          // $673F  9D D3 61
        jmp $6750            // $6742  4C 50 67
        ldy $62cb,x          // $6745  BC CB 62
        sta $61d9,y          // $6748  99 D9 61
        lda $ff              // $674B  A5 FF
        sta $61db,y          // $674D  99 DB 61
        dex                  // $6750  CA
        bpl $66fd            // $6751  10 AA
        lda $600c            // $6753  AD 0C 60
        and #$7f             // $6756  29 7F
        sta $600c            // $6758  8D 0C 60
        rts                  // $675B  60
        lda $609e,x          // $675C  BD 9E 60
        bne $6764            // $675F  D0 03
        jmp $68f2            // $6761  4C F2 68
        jmp $67f1            // $6764  4C F1 67
        dec $60f1,x          // $6767  DE F1 60
        bne $676f            // $676A  D0 03
        jmp $68f3            // $676C  4C F3 68
        lda $6011            // $676F  AD 11 60
        beq $6775            // $6772  F0 01
        rts                  // $6774  60
        lda $60fd,x          // $6775  BD FD 60
        bmi $675c            // $6778  30 E2
        bne $6796            // $677A  D0 1A
        lda $6103,x          // $677C  BD 03 61
        beq $6786            // $677F  F0 05
        dec $6103,x          // $6781  DE 03 61
        bne $6796            // $6784  D0 10
        lda $6068,x          // $6786  BD 68 60
        cmp $60f1,x          // $6789  DD F1 60
        bcc $6796            // $678C  90 08
        lda $6056,x          // $678E  BD 56 60
        and #$fe             // $6791  29 FE
        sta $6056,x          // $6793  9D 56 60
        lda $6109,x          // $6796  BD 09 61
        beq $67f1            // $6799  F0 56
        asl a                // $679B  0A
        lda $603e,x          // $679C  BD 3E 60
        bcs $67be            // $679F  B0 1D
        adc $607a,x          // $67A1  7D 7A 60
        sta $603e,x          // $67A4  9D 3E 60
        tay                  // $67A7  A8
        lda $6044,x          // $67A8  BD 44 60
        adc $6080,x          // $67AB  7D 80 60
        sta $6044,x          // $67AE  9D 44 60
        pha                  // $67B1  48
        tya                  // $67B2  98
        cmp $616f,x          // $67B3  DD 6F 61
        pla                  // $67B6  68
        sbc $6175,x          // $67B7  FD 75 61
        bcs $67db            // $67BA  B0 1F
        bcc $67ec            // $67BC  90 2E
        sbc $607a,x          // $67BE  FD 7A 60
        sta $603e,x          // $67C1  9D 3E 60
        lda $6044,x          // $67C4  BD 44 60
        sbc $6080,x          // $67C7  FD 80 60
        sta $6044,x          // $67CA  9D 44 60
        lda $616f,x          // $67CD  BD 6F 61
        cmp $603e,x          // $67D0  DD 3E 60
        lda $6175,x          // $67D3  BD 75 61
        sbc $6044,x          // $67D6  FD 44 60
        bcc $67ec            // $67D9  90 11
        lda $616f,x          // $67DB  BD 6F 61
        sta $603e,x          // $67DE  9D 3E 60
        lda $6175,x          // $67E1  BD 75 61
        sta $6044,x          // $67E4  9D 44 60
        lda #$00             // $67E7  A9 00
        sta $6109,x          // $67E9  9D 09 61
        lda $609e,x          // $67EC  BD 9E 60
        beq $6846            // $67EF  F0 55
        lda $612d,x          // $67F1  BD 2D 61
        beq $6841            // $67F4  F0 4B
        ldy #$00             // $67F6  A0 00
        dec $610f,x          // $67F8  DE 0F 61
        bne $682e            // $67FB  D0 31
        lda $6115,x          // $67FD  BD 15 61
        ora $611b,x          // $6800  1D 1B 61
        bne $6820            // $6803  D0 1B
        lda $608c,x          // $6805  BD 8C 60
        sta $6121,x          // $6808  9D 21 61
        sta $610f,x          // $680B  9D 0F 61
        lda $612d,x          // $680E  BD 2D 61
        asl a                // $6811  0A
        lda $6127,x          // $6812  BD 27 61
        bcc $681b            // $6815  90 04
        eor #$ff             // $6817  49 FF
        adc #$00             // $6819  69 00
        sta $612d,x          // $681B  9D 2D 61
        bne $6830            // $681E  D0 10
        lda $6121,x          // $6820  BD 21 61
        sta $610f,x          // $6823  9D 0F 61
        tya                  // $6826  98
        sec                  // $6827  38
        sbc $612d,x          // $6828  FD 2D 61
        sta $612d,x          // $682B  9D 2D 61
        cmp #$00             // $682E  C9 00
        bpl $6833            // $6830  10 01
        dey                  // $6832  88
        clc                  // $6833  18
        adc $6115,x          // $6834  7D 15 61
        sta $6115,x          // $6837  9D 15 61
        tya                  // $683A  98
        adc $611b,x          // $683B  7D 1B 61
        sta $611b,x          // $683E  9D 1B 61
        lda $60fd,x          // $6841  BD FD 60
        bmi $685b            // $6844  30 15
        lda $60bc,x          // $6846  BD BC 60
        beq $685b            // $6849  F0 10
        clc                  // $684B  18
        adc $617b,x          // $684C  7D 7B 61
        sta $617b,x          // $684F  9D 7B 61
        lda $60c2,x          // $6852  BD C2 60
        adc $6181,x          // $6855  7D 81 61
        sta $6181,x          // $6858  9D 81 61
        lda $6151,x          // $685B  BD 51 61
        beq $68ab            // $685E  F0 4B
        ldy #$00             // $6860  A0 00
        dec $6133,x          // $6862  DE 33 61
        bne $6898            // $6865  D0 31
        lda $6139,x          // $6867  BD 39 61
        ora $613f,x          // $686A  1D 3F 61
        bne $688a            // $686D  D0 1B
        lda $6098,x          // $686F  BD 98 60
        sta $6145,x          // $6872  9D 45 61
        sta $6133,x          // $6875  9D 33 61
        lda $6151,x          // $6878  BD 51 61
        asl a                // $687B  0A
        lda $614b,x          // $687C  BD 4B 61
        bcc $6885            // $687F  90 04
        eor #$ff             // $6881  49 FF
        adc #$00             // $6883  69 00
        sta $6151,x          // $6885  9D 51 61
        bne $689a            // $6888  D0 10
        lda $6145,x          // $688A  BD 45 61
        sta $6133,x          // $688D  9D 33 61
        tya                  // $6890  98
        sec                  // $6891  38
        sbc $6151,x          // $6892  FD 51 61
        sta $6151,x          // $6895  9D 51 61
        cmp #$00             // $6898  C9 00
        bpl $689d            // $689A  10 01
        dey                  // $689C  88
        clc                  // $689D  18
        adc $6139,x          // $689E  7D 39 61
        sta $6139,x          // $68A1  9D 39 61
        tya                  // $68A4  98
        adc $613f,x          // $68A5  7D 3F 61
        sta $613f,x          // $68A8  9D 3F 61
        lda $60fd,x          // $68AB  BD FD 60
        bpl $68b1            // $68AE  10 01
        rts                  // $68B0  60
        ldy #$00             // $68B1  A0 00
        lda $60e0,x          // $68B3  BD E0 60
        beq $68f2            // $68B6  F0 3A
        bpl $68bb            // $68B8  10 01
        iny                  // $68BA  C8
        cpx #$03             // $68BB  E0 03
        bcs $68d9            // $68BD  B0 1A
        clc                  // $68BF  18
        adc $6187            // $68C0  6D 87 61
        pha                  // $68C3  48
        and #$07             // $68C4  29 07
        sta $6187            // $68C6  8D 87 61
        pla                  // $68C9  68
        ror a                // $68CA  6A
        lsr a                // $68CB  4A
        lsr a                // $68CC  4A
        clc                  // $68CD  18
        adc $6321,y          // $68CE  79 21 63
        clc                  // $68D1  18
        adc $6189            // $68D2  6D 89 61
        sta $6189            // $68D5  8D 89 61
        rts                  // $68D8  60
        clc                  // $68D9  18
        adc $6188            // $68DA  6D 88 61
        pha                  // $68DD  48
        and #$07             // $68DE  29 07
        sta $6188            // $68E0  8D 88 61
        pla                  // $68E3  68
        ror a                // $68E4  6A
        lsr a                // $68E5  4A
        lsr a                // $68E6  4A
        clc                  // $68E7  18
        adc $6321,y          // $68E8  79 21 63
        clc                  // $68EB  18
        adc $618a            // $68EC  6D 8A 61
        sta $618a            // $68EF  8D 8A 61
        rts                  // $68F2  60
        lda $6012,x          // $68F3  BD 12 60
        sta $fd              // $68F6  85 FD
        lda $6018,x          // $68F8  BD 18 60
        sta $fe              // $68FB  85 FE
        bne $6903            // $68FD  D0 04
        rts                  // $68FF  60
        jsr $6ae9            // $6900  20 E9 6A
        lda $600c            // $6903  AD 0C 60
        and $62d1,x          // $6906  3D D1 62
        beq $68ff            // $6909  F0 F4
        ldy #$00             // $690B  A0 00
        lda ($fd),y          // $690D  B1 FD
        sta $ff              // $690F  85 FF
        iny                  // $6911  C8
        lda ($fd),y          // $6912  B1 FD
        tay                  // $6914  A8
        lda $fd              // $6915  A5 FD
        clc                  // $6917  18
        adc #$02             // $6918  69 02
        sta $fd              // $691A  85 FD
        sta $6012,x          // $691C  9D 12 60
        lda $fe              // $691F  A5 FE
        adc #$00             // $6921  69 00
        sta $fe              // $6923  85 FE
        sta $6018,x          // $6925  9D 18 60
        lda $ff              // $6928  A5 FF
        and #$03             // $692A  29 03
        bne $6900            // $692C  D0 D2
        lda $616f,x          // $692E  BD 6F 61
        sta $603e,x          // $6931  9D 3E 60
        lda $6175,x          // $6934  BD 75 61
        sta $6044,x          // $6937  9D 44 60
        lda $ff              // $693A  A5 FF
        sta $602c,x          // $693C  9D 2C 60
        tya                  // $693F  98
        sta $6026,x          // $6940  9D 26 60
        and #$07             // $6943  29 07
        tay                  // $6945  A8
        lda $62e2,y          // $6946  B9 E2 62
        sta $62ea            // $6949  8D EA 62
        lda $6026,x          // $694C  BD 26 60
        and #$38             // $694F  29 38
        lsr a                // $6951  4A
        lsr a                // $6952  4A
        lsr a                // $6953  4A
        adc $6163,x          // $6954  7D 63 61
        sta $fd              // $6957  85 FD
        lda $6026,x          // $6959  BD 26 60
        and #$c0             // $695C  29 C0
        asl a                // $695E  0A
        rol a                // $695F  2A
        rol a                // $6960  2A
        tay                  // $6961  A8
        lda $62ea,y          // $6962  B9 EA 62
        sta $fe              // $6965  85 FE
        lda $6026,x          // $6967  BD 26 60
        and #$07             // $696A  29 07
        beq $69d0            // $696C  F0 62
        tay                  // $696E  A8
        lda $62ed,y          // $696F  B9 ED 62
        adc $fe              // $6972  65 FE
        clc                  // $6974  18
        adc $6169,x          // $6975  7D 69 61
        bpl $697f            // $6978  10 05
        clc                  // $697A  18
        adc #$0c             // $697B  69 0C
        inc $fd              // $697D  E6 FD
        cmp #$0c             // $697F  C9 0C
        bcc $6987            // $6981  90 04
        sbc #$0c             // $6983  E9 0C
        dec $fd              // $6985  C6 FD
        sta $fe              // $6987  85 FE
        tay                  // $6989  A8
        lda $6301,y          // $698A  B9 01 63
        sta $ff              // $698D  85 FF
        lda $62f5,y          // $698F  B9 F5 62
        ldy $fd              // $6992  A4 FD
        dey                  // $6994  88
        bmi $699d            // $6995  30 06
        lsr $ff              // $6997  46 FF
        ror a                // $6999  6A
        dey                  // $699A  88
        bpl $6997            // $699B  10 FA
        clc                  // $699D  18
        adc $60a4,x          // $699E  7D A4 60
        sta $616f,x          // $69A1  9D 6F 61
        lda $ff              // $69A4  A5 FF
        adc $60aa,x          // $69A6  7D AA 60
        sta $6175,x          // $69A9  9D 75 61
        lda $602c,x          // $69AC  BD 2C 60
        bne $69b4            // $69AF  D0 03
        jmp $68f3            // $69B1  4C F3 68
        lda $607a,x          // $69B4  BD 7A 60
        ora $6080,x          // $69B7  1D 80 60
        beq $69d2            // $69BA  F0 16
        lda $603e,x          // $69BC  BD 3E 60
        cmp $616f,x          // $69BF  DD 6F 61
        lda $6044,x          // $69C2  BD 44 60
        sbc $6175,x          // $69C5  FD 75 61
        lda #$fe             // $69C8  A9 FE
        ror a                // $69CA  6A
        sta $6109,x          // $69CB  9D 09 61
        bcc $69e1            // $69CE  90 11
        beq $6a1f            // $69D0  F0 4D
        sta $6109,x          // $69D2  9D 09 61
        lda $616f,x          // $69D5  BD 6F 61
        sta $603e,x          // $69D8  9D 3E 60
        lda $6175,x          // $69DB  BD 75 61
        sta $6044,x          // $69DE  9D 44 60
        lda $60fd,x          // $69E1  BD FD 60
        asl a                // $69E4  0A
        bne $6a1f            // $69E5  D0 38
        lda $60bc,x          // $69E7  BD BC 60
        beq $69f8            // $69EA  F0 0C
        lda $604a,x          // $69EC  BD 4A 60
        sta $617b,x          // $69EF  9D 7B 61
        lda $6050,x          // $69F2  BD 50 60
        sta $6181,x          // $69F5  9D 81 61
        lda $60da,x          // $69F8  BD DA 60
        beq $6a0c            // $69FB  F0 0F
        ldy $fd              // $69FD  A4 FD
        clc                  // $69FF  18
        adc $630d,y          // $6A00  79 0D 63
        ldy $fe              // $6A03  A4 FE
        clc                  // $6A05  18
        adc $6315,y          // $6A06  79 15 63
        clc                  // $6A09  18
        bcc $6a14            // $6A0A  90 08
        lda $60e0,x          // $6A0C  BD E0 60
        beq $6a1f            // $6A0F  F0 0E
        lda $60ca,x          // $6A11  BD CA 60
        ldy $62cb,x          // $6A14  BC CB 62
        sta $6189,y          // $6A17  99 89 61
        lda #$00             // $6A1A  A9 00
        sta $6187,y          // $6A1C  99 87 61
        lda $606e,x          // $6A1F  BD 6E 60
        sta $6103,x          // $6A22  9D 03 61
        lda $602c,x          // $6A25  BD 2C 60
        and #$40             // $6A28  29 40
        sta $60fd,x          // $6A2A  9D FD 60
        lda $602c,x          // $6A2D  BD 2C 60
        lsr a                // $6A30  4A
        lsr a                // $6A31  4A
        and #$07             // $6A32  29 07
        bne $6a61            // $6A34  D0 2B
        lda $602c,x          // $6A36  BD 2C 60
        bmi $6a4d            // $6A39  30 12
        lda $8c              // $6A3B  A5 8C
        and #$3c             // $6A3D  29 3C
        bne $6a5c            // $6A3F  D0 1B
        lda $8c              // $6A41  A5 8C
        asl a                // $6A43  0A
        rol a                // $6A44  2A
        rol a                // $6A45  2A
        bne $6a4a            // $6A46  D0 02
        lda #$04             // $6A48  A9 04
        jmp $6ac2            // $6A4A  4C C2 6A
        lda $8d              // $6A4D  A5 8D
        beq $6a5c            // $6A4F  F0 0B
        and #$3f             // $6A51  29 3F
        bne $6a5c            // $6A53  D0 07
        lda $8d              // $6A55  A5 8D
        asl a                // $6A57  0A
        rol a                // $6A58  2A
        rol a                // $6A59  2A
        bne $6ac2            // $6A5A  D0 66
        lda #$02             // $6A5C  A9 02
        jmp $6f6f            // $6A5E  4C 6F 6F
        cmp #$01             // $6A61  C9 01
        bne $6a7b            // $6A63  D0 16
        lda $602c,x          // $6A65  BD 2C 60
        and #$20             // $6A68  29 20
        bne $6a75            // $6A6A  D0 09
        ldy $62cb,x          // $6A6C  BC CB 62
        lda $60d4,y          // $6A6F  B9 D4 60
        jmp $6ac2            // $6A72  4C C2 6A
        lda $6074,x          // $6A75  BD 74 60
        jmp $6ac2            // $6A78  4C C2 6A
        tay                  // $6A7B  A8
        lda $602c,x          // $6A7C  BD 2C 60
        and #$a0             // $6A7F  29 A0
        cmp #$80             // $6A81  C9 80
        beq $6ab4            // $6A83  F0 2F
        sta $ff              // $6A85  85 FF
        clc                  // $6A87  18
        lda $8c              // $6A88  A5 8C
        bne $6a8d            // $6A8A  D0 01
        sec                  // $6A8C  38
        dey                  // $6A8D  88
        dey                  // $6A8E  88
        beq $6a97            // $6A8F  F0 06
        ror a                // $6A91  6A
        bcs $6ae1            // $6A92  B0 4D
        dey                  // $6A94  88
        bne $6a91            // $6A95  D0 FA
        ldy $ff              // $6A97  A4 FF
        sta $ff              // $6A99  85 FF
        beq $6ac2            // $6A9B  F0 25
        lsr $ff              // $6A9D  46 FF
        bcs $6ae1            // $6A9F  B0 40
        beq $6ae4            // $6AA1  F0 41
        adc $ff              // $6AA3  65 FF
        bcs $6ae4            // $6AA5  B0 3D
        iny                  // $6AA7  C8
        bpl $6ac2            // $6AA8  10 18
        lsr $ff              // $6AAA  46 FF
        bcs $6ae1            // $6AAC  B0 33
        adc $ff              // $6AAE  65 FF
        bcc $6ac2            // $6AB0  90 10
        bcs $6ae4            // $6AB2  B0 30
        lda $8d              // $6AB4  A5 8D
        beq $6ae1            // $6AB6  F0 29
        dey                  // $6AB8  88
        dey                  // $6AB9  88
        beq $6ac2            // $6ABA  F0 06
        lsr a                // $6ABC  4A
        bcs $6ae1            // $6ABD  B0 22
        dey                  // $6ABF  88
        bne $6abc            // $6AC0  D0 FA
        sta $60f1,x          // $6AC2  9D F1 60
        lda $6056,x          // $6AC5  BD 56 60
        and #$fe             // $6AC8  29 FE
        sta $6056,x          // $6ACA  9D 56 60
        sec                  // $6ACD  38
        lda $6026,x          // $6ACE  BD 26 60
        and #$07             // $6AD1  29 07
        bne $6ad8            // $6AD3  D0 03
        ror $60fd,x          // $6AD5  7E FD 60
        lda $6056,x          // $6AD8  BD 56 60
        adc #$00             // $6ADB  69 00
        sta $6056,x          // $6ADD  9D 56 60
        rts                  // $6AE0  60
        lda #$02             // $6AE1  A9 02
        bit $03a9            // $6AE3  2C A9 03
        jmp $6f6f            // $6AE6  4C 6F 6F
        tya                  // $6AE9  98
        pha                  // $6AEA  48
        lda $ff              // $6AEB  A5 FF
        lsr a                // $6AED  4A
        bcc $6af3            // $6AEE  90 03
        jmp $6cc3            // $6AF0  4C C3 6C
        lsr a                // $6AF3  4A
        lsr a                // $6AF4  4A
        bcs $6b15            // $6AF5  B0 1E
        lsr a                // $6AF7  4A
        bcs $6b08            // $6AF8  B0 0E
        sta $6050,x          // $6AFA  9D 50 60
        sta $6181,x          // $6AFD  9D 81 61
        pla                  // $6B00  68
        sta $604a,x          // $6B01  9D 4A 60
        sta $617b,x          // $6B04  9D 7B 61
        rts                  // $6B07  60
        lsr a                // $6B08  4A
        bcc $6b0d            // $6B09  90 02
        ora #$f8             // $6B0B  09 F8
        sta $60aa,x          // $6B0D  9D AA 60
        pla                  // $6B10  68
        sta $60a4,x          // $6B11  9D A4 60
        rts                  // $6B14  60
        lsr a                // $6B15  4A
        bcs $6b1b            // $6B16  B0 03
        jmp $6b9e            // $6B18  4C 9E 6B
        lsr a                // $6B1B  4A
        bcs $6b82            // $6B1C  B0 64
        lsr a                // $6B1E  4A
        bcs $6b33            // $6B1F  B0 12
        bne $6b2e            // $6B21  D0 0B
        pla                  // $6B23  68
        sta $60ca,x          // $6B24  9D CA 60
        ldy $62cb,x          // $6B27  BC CB 62
        sta $6189,y          // $6B2A  99 89 61
        rts                  // $6B2D  60
        pla                  // $6B2E  68
        sta $606e,x          // $6B2F  9D 6E 60
        rts                  // $6B32  60
        bne $6b7d            // $6B33  D0 48
        pla                  // $6B35  68
        sta $60b0,x          // $6B36  9D B0 60
        cmp #$5b             // $6B39  C9 5B
        beq $6b70            // $6B3B  F0 33
        tay                  // $6B3D  A8
        lsr a                // $6B3E  4A
        lsr a                // $6B3F  4A
        lsr a                // $6B40  4A
        sec                  // $6B41  38
        sbc #$0b             // $6B42  E9 0B
        clc                  // $6B44  18
        adc $6169,x          // $6B45  7D 69 61
        bmi $6b56            // $6B48  30 0C
        cmp #$0c             // $6B4A  C9 0C
        bcc $6b5f            // $6B4C  90 11
        sbc #$0c             // $6B4E  E9 0C
        dec $6163,x          // $6B50  DE 63 61
        jmp $6b5f            // $6B53  4C 5F 6B
        cmp #$f5             // $6B56  C9 F5
        bcs $6b5f            // $6B58  B0 05
        adc #$0c             // $6B5A  69 0C
        inc $6163,x          // $6B5C  FE 63 61
        sta $6169,x          // $6B5F  9D 69 61
        tya                  // $6B62  98
        and #$07             // $6B63  29 07
        sec                  // $6B65  38
        sbc #$03             // $6B66  E9 03
        clc                  // $6B68  18
        adc $6163,x          // $6B69  7D 63 61
        sta $6163,x          // $6B6C  9D 63 61
        rts                  // $6B6F  60
        lda $6157,x          // $6B70  BD 57 61
        sta $6163,x          // $6B73  9D 63 61
        lda $615d,x          // $6B76  BD 5D 61
        sta $6169,x          // $6B79  9D 69 61
        rts                  // $6B7C  60
        pla                  // $6B7D  68
        sta $61bb,x          // $6B7E  9D BB 61
        rts                  // $6B81  60
        lsr a                // $6B82  4A
        bcs $6b8d            // $6B83  B0 08
        sta $6038,x          // $6B85  9D 38 60
        pla                  // $6B88  68
        sta $6032,x          // $6B89  9D 32 60
        rts                  // $6B8C  60
        lsr a                // $6B8D  4A
        ror a                // $6B8E  6A
        ror a                // $6B8F  6A
        adc $60d8            // $6B90  6D D8 60
        sta $60d6            // $6B93  8D D6 60
        pla                  // $6B96  68
        adc $60d9            // $6B97  6D D9 60
        sta $60d7            // $6B9A  8D D7 60
        rts                  // $6B9D  60
        lsr a                // $6B9E  4A
        bcc $6ba4            // $6B9F  90 03
        jmp $6c4d            // $6BA1  4C 4D 6C
        lsr a                // $6BA4  4A
        bcs $6c07            // $6BA5  B0 60
        lsr a                // $6BA7  4A
        bcs $6bdb            // $6BA8  B0 31
        lsr a                // $6BAA  4A
        bcs $6bd6            // $6BAB  B0 29
        pla                  // $6BAD  68
        cpx #$03             // $6BAE  E0 03
        bcs $6bc4            // $6BB0  B0 12
        sta $60d2            // $6BB2  8D D2 60
        sta $8c              // $6BB5  85 8C
        lsr a                // $6BB7  4A
        lsr a                // $6BB8  4A
        lsr a                // $6BB9  4A
        tay                  // $6BBA  A8
        lda $6332,y          // $6BBB  B9 32 63
        sta $60ef            // $6BBE  8D EF 60
        sta $8d              // $6BC1  85 8D
        rts                  // $6BC3  60
        sta $60d3            // $6BC4  8D D3 60
        sta $8c              // $6BC7  85 8C
        lsr a                // $6BC9  4A
        lsr a                // $6BCA  4A
        lsr a                // $6BCB  4A
        tay                  // $6BCC  A8
        lda $6332,y          // $6BCD  B9 32 63
        sta $60f0            // $6BD0  8D F0 60
        sta $8d              // $6BD3  85 8D
        rts                  // $6BD5  60
        pla                  // $6BD6  68
        sta $608c,x          // $6BD7  9D 8C 60
        rts                  // $6BDA  60
        lsr a                // $6BDB  4A
        bcs $6be6            // $6BDC  B0 08
        pla                  // $6BDE  68
        ldy $62cb,x          // $6BDF  BC CB 62
        sta $6024,y          // $6BE2  99 24 60
        rts                  // $6BE5  60
        pla                  // $6BE6  68
        sta $6092,x          // $6BE7  9D 92 60
        beq $6bfd            // $6BEA  F0 11
        sta $614b,x          // $6BEC  9D 4B 61
        ldy $6151,x          // $6BEF  BC 51 61
        bne $6bfc            // $6BF2  D0 08
        sta $6151,x          // $6BF4  9D 51 61
        lda #$01             // $6BF7  A9 01
        sta $6133,x          // $6BF9  9D 33 61
        rts                  // $6BFC  60
        sta $6151,x          // $6BFD  9D 51 61
        sta $6139,x          // $6C00  9D 39 61
        sta $613f,x          // $6C03  9D 3F 61
        rts                  // $6C06  60
        lsr a                // $6C07  4A
        bcs $6c3d            // $6C08  B0 33
        lsr a                // $6C0A  4A
        bcs $6c12            // $6C0B  B0 05
        pla                  // $6C0D  68
        sta $6068,x          // $6C0E  9D 68 60
        rts                  // $6C11  60
        pla                  // $6C12  68
        sta $60b6,x          // $6C13  9D B6 60
        ldy #$00             // $6C16  A0 00
        lsr a                // $6C18  4A
        bcc $6c1d            // $6C19  90 02
        iny                  // $6C1B  C8
        clc                  // $6C1C  18
        pha                  // $6C1D  48
        and #$07             // $6C1E  29 07
        adc $632f,y          // $6C20  79 2F 63
        sta $6157,x          // $6C23  9D 57 61
        sta $6163,x          // $6C26  9D 63 61
        pla                  // $6C29  68
        lsr a                // $6C2A  4A
        lsr a                // $6C2B  4A
        lsr a                // $6C2C  4A
        clc                  // $6C2D  18
        adc $6330,y          // $6C2E  79 30 63
        sta $615d,x          // $6C31  9D 5D 61
        sta $6169,x          // $6C34  9D 69 61
        lda #$5b             // $6C37  A9 5B
        sta $60b0,x          // $6C39  9D B0 60
        rts                  // $6C3C  60
        lsr a                // $6C3D  4A
        bcs $6c45            // $6C3E  B0 05
        pla                  // $6C40  68
        sta $60e0,x          // $6C41  9D E0 60
        rts                  // $6C44  60
        pla                  // $6C45  68
        ldy $62cb,x          // $6C46  BC CB 62
        sta $60ec,y          // $6C49  99 EC 60
        rts                  // $6C4C  60
        lsr a                // $6C4D  4A
        bcs $6c7a            // $6C4E  B0 2A
        lsr a                // $6C50  4A
        bcs $6c63            // $6C51  B0 10
        lsr a                // $6C53  4A
        bcs $6c5e            // $6C54  B0 08
        pla                  // $6C56  68
        ldy $62cb,x          // $6C57  BC CB 62
        sta $60d4,y          // $6C5A  99 D4 60
        rts                  // $6C5D  60
        pla                  // $6C5E  68
        sta $60da,x          // $6C5F  9D DA 60
        rts                  // $6C62  60
        lsr a                // $6C63  4A
        bcs $6c75            // $6C64  B0 0F
        pla                  // $6C66  68
        sta $60bc,x          // $6C67  9D BC 60
        ldy #$00             // $6C6A  A0 00
        asl a                // $6C6C  0A
        bcc $6c70            // $6C6D  90 01
        dey                  // $6C6F  88
        tya                  // $6C70  98
        sta $60c2,x          // $6C71  9D C2 60
        rts                  // $6C74  60
        pla                  // $6C75  68
        sta $6098,x          // $6C76  9D 98 60
        rts                  // $6C79  60
        lsr a                // $6C7A  4A
        bcs $6c9a            // $6C7B  B0 1D
        lsr a                // $6C7D  4A
        bcs $6c95            // $6C7E  B0 15
        pla                  // $6C80  68
        sta $619d,x          // $6C81  9D 9D 61
        lda $fd              // $6C84  A5 FD
        sta $6191,x          // $6C86  9D 91 61
        lda $fe              // $6C89  A5 FE
        sta $6197,x          // $6C8B  9D 97 61
        lda $60f7,x          // $6C8E  BD F7 60
        sta $618b,x          // $6C91  9D 8B 61
        rts                  // $6C94  60
        pla                  // $6C95  68
        sta $6ff9,x          // $6C96  9D F9 6F
        rts                  // $6C99  60
        lsr a                // $6C9A  4A
        bcs $6cbe            // $6C9B  B0 21
        pla                  // $6C9D  68
        sta $6086,x          // $6C9E  9D 86 60
        bne $6cad            // $6CA1  D0 0A
        sta $612d,x          // $6CA3  9D 2D 61
        sta $6115,x          // $6CA6  9D 15 61
        sta $611b,x          // $6CA9  9D 1B 61
        rts                  // $6CAC  60
        sta $6127,x          // $6CAD  9D 27 61
        ldy $612d,x          // $6CB0  BC 2D 61
        bne $6cbd            // $6CB3  D0 08
        sta $612d,x          // $6CB5  9D 2D 61
        lda #$01             // $6CB8  A9 01
        sta $610f,x          // $6CBA  9D 0F 61
        rts                  // $6CBD  60
        pla                  // $6CBE  68
        sta $6074,x          // $6CBF  9D 74 60
        rts                  // $6CC2  60
        lsr a                // $6CC3  4A
        bcc $6cce            // $6CC4  90 08
        sta $6080,x          // $6CC6  9D 80 60
        pla                  // $6CC9  68
        sta $607a,x          // $6CCA  9D 7A 60
        rts                  // $6CCD  60
        pla                  // $6CCE  68
        lsr a                // $6CCF  4A
        bcs $6cfa            // $6CD0  B0 28
        lsr a                // $6CD2  4A
        bcs $6cfc            // $6CD3  B0 27
        lsr a                // $6CD5  4A
        bcs $6cdd            // $6CD6  B0 05
        lsr a                // $6CD8  4A
        ldy #$f0             // $6CD9  A0 F0
        bne $6ce3            // $6CDB  D0 06
        asl a                // $6CDD  0A
        asl a                // $6CDE  0A
        asl a                // $6CDF  0A
        asl a                // $6CE0  0A
        ldy #$0f             // $6CE1  A0 0F
        sta $ff              // $6CE3  85 FF
        tya                  // $6CE5  98
        bcs $6cf1            // $6CE6  B0 09
        and $605c,x          // $6CE8  3D 5C 60
        ora $ff              // $6CEB  05 FF
        sta $605c,x          // $6CED  9D 5C 60
        rts                  // $6CF0  60
        and $6062,x          // $6CF1  3D 62 60
        ora $ff              // $6CF4  05 FF
        sta $6062,x          // $6CF6  9D 62 60
        rts                  // $6CF9  60
        bcs $6d66            // $6CFA  B0 6A
        lsr a                // $6CFC  4A
        bcs $6d68            // $6CFD  B0 69
        lsr a                // $6CFF  4A
        bcs $6d5c            // $6D00  B0 5A
        sta $ff              // $6D02  85 FF
        lda $61a3,x          // $6D04  BD A3 61
        cmp $6329,x          // $6D07  DD 29 63
        beq $6d61            // $6D0A  F0 55
        inc $61a3,x          // $6D0C  FE A3 61
        tay                  // $6D0F  A8
        lda $fd              // $6D10  A5 FD
        cpx #$03             // $6D12  E0 03
        bcs $6d39            // $6D14  B0 23
        sta $61e1,y          // $6D16  99 E1 61
        lda $fe              // $6D19  A5 FE
        sta $61ff,y          // $6D1B  99 FF 61
        lda $60f7,x          // $6D1E  BD F7 60
        sta $627d,y          // $6D21  99 7D 62
        ldy $ff              // $6D24  A4 FF
        lda $624d,y          // $6D26  B9 4D 62
        beq $6d5e            // $6D29  F0 33
        sta $fe              // $6D2B  85 FE
        lda $621d,y          // $6D2D  B9 1D 62
        sta $fd              // $6D30  85 FD
        lda $629b,y          // $6D32  B9 9B 62
        sta $60f7,x          // $6D35  9D F7 60
        rts                  // $6D38  60
        sta $61f0,y          // $6D39  99 F0 61
        lda $fe              // $6D3C  A5 FE
        sta $620e,y          // $6D3E  99 0E 62
        lda $60f7,x          // $6D41  BD F7 60
        sta $628c,y          // $6D44  99 8C 62
        ldy $ff              // $6D47  A4 FF
        lda $6265,y          // $6D49  B9 65 62
        beq $6d5e            // $6D4C  F0 10
        sta $fe              // $6D4E  85 FE
        lda $6235,y          // $6D50  B9 35 62
        sta $fd              // $6D53  85 FD
        lda $62b3,y          // $6D55  B9 B3 62
        sta $60f7,x          // $6D58  9D F7 60
        rts                  // $6D5B  60
        bcs $6db2            // $6D5C  B0 54
        lda #$06             // $6D5E  A9 06
        bit $05a9            // $6D60  2C A9 05
        jmp $6f6f            // $6D63  4C 6F 6F
        bcs $6dd4            // $6D66  B0 6C
        lsr a                // $6D68  4A
        bcs $6dc5            // $6D69  B0 5A
        tay                  // $6D6B  A8
        lda $fd              // $6D6C  A5 FD
        cpx #$03             // $6D6E  E0 03
        bcs $6d92            // $6D70  B0 20
        sta $621d,y          // $6D72  99 1D 62
        lda $fe              // $6D75  A5 FE
        sta $624d,y          // $6D77  99 4D 62
        lda $60f7,x          // $6D7A  BD F7 60
        sta $629b,y          // $6D7D  99 9B 62
        lda $61a3,x          // $6D80  BD A3 61
        cmp $6329,x          // $6D83  DD 29 63
        beq $6d61            // $6D86  F0 D9
        inc $61a3,x          // $6D88  FE A3 61
        tay                  // $6D8B  A8
        lda #$00             // $6D8C  A9 00
        sta $61ff,y          // $6D8E  99 FF 61
        rts                  // $6D91  60
        sta $6235,y          // $6D92  99 35 62
        lda $fe              // $6D95  A5 FE
        sta $6265,y          // $6D97  99 65 62
        lda $60f7,x          // $6D9A  BD F7 60
        sta $62b3,y          // $6D9D  99 B3 62
        lda $61a3,x          // $6DA0  BD A3 61
        cmp $6329,x          // $6DA3  DD 29 63
        beq $6d61            // $6DA6  F0 B9
        inc $61a3,x          // $6DA8  FE A3 61
        tay                  // $6DAB  A8
        lda #$00             // $6DAC  A9 00
        sta $620e,y          // $6DAE  99 0E 62
        rts                  // $6DB1  60
        asl a                // $6DB2  0A
        asl a                // $6DB3  0A
        asl a                // $6DB4  0A
        asl a                // $6DB5  0A
        ldy $62cb,x          // $6DB6  BC CB 62
        eor $60c8,y          // $6DB9  59 C8 60
        and #$f0             // $6DBC  29 F0
        eor $60c8,y          // $6DBE  59 C8 60
        sta $60c8,y          // $6DC1  99 C8 60
        rts                  // $6DC4  60
        ldy $62cb,x          // $6DC5  BC CB 62
        eor $60d0,y          // $6DC8  59 D0 60
        and #$0f             // $6DCB  29 0F
        eor $60d0,y          // $6DCD  59 D0 60
        sta $60d0,y          // $6DD0  99 D0 60
        rts                  // $6DD3  60
        lsr a                // $6DD4  4A
        bcs $6de8            // $6DD5  B0 11
        lsr a                // $6DD7  4A
        bcs $6de1            // $6DD8  B0 07
        ldy $62cb,x          // $6DDA  BC CB 62
        sta $60e8,y          // $6DDD  99 E8 60
        rts                  // $6DE0  60
        ldy $62cb,x          // $6DE1  BC CB 62
        sta $60ea,y          // $6DE4  99 EA 60
        rts                  // $6DE7  60
        lsr a                // $6DE8  4A
        bcc $6dee            // $6DE9  90 03
        jmp $6ea8            // $6DEB  4C A8 6E
        lsr a                // $6DEE  4A
        tay                  // $6DEF  A8
        beq $6e13            // $6DF0  F0 21
        dey                  // $6DF2  88
        beq $6e31            // $6DF3  F0 3C
        dey                  // $6DF5  88
        beq $6e45            // $6DF6  F0 4D
        dey                  // $6DF8  88
        beq $6e50            // $6DF9  F0 55
        dey                  // $6DFB  88
        beq $6e5b            // $6DFC  F0 5D
        dey                  // $6DFE  88
        beq $6e6b            // $6DFF  F0 6A
        dey                  // $6E01  88
        beq $6e7d            // $6E02  F0 79
        dey                  // $6E04  88
        beq $6e7b            // $6E05  F0 74
        and #$07             // $6E07  29 07
        ora #$10             // $6E09  09 10
        bcs $6e10            // $6E0B  B0 03
        jmp $6d6b            // $6E0D  4C 6B 6D
        jmp $6d02            // $6E10  4C 02 6D
        ldy $62cb,x          // $6E13  BC CB 62
        lda $60d0,y          // $6E16  B9 D0 60
        tay                  // $6E19  A8
        bcs $6e23            // $6E1A  B0 07
        iny                  // $6E1C  C8
        tya                  // $6E1D  98
        and #$0f             // $6E1E  29 0F
        bne $6e29            // $6E20  D0 07
        rts                  // $6E22  60
        tya                  // $6E23  98
        and #$0f             // $6E24  29 0F
        beq $6e22            // $6E26  F0 FA
        dey                  // $6E28  88
        tya                  // $6E29  98
        ldy $62cb,x          // $6E2A  BC CB 62
        sta $60d0,y          // $6E2D  99 D0 60
        rts                  // $6E30  60
        ldy $62cb,x          // $6E31  BC CB 62
        lda $62d7,x          // $6E34  BD D7 62
        eor #$ff             // $6E37  49 FF
        and $60c8,y          // $6E39  39 C8 60
        bcc $6e41            // $6E3C  90 03
        ora $62d7,x          // $6E3E  1D D7 62
        sta $60c8,y          // $6E41  99 C8 60
        rts                  // $6E44  60
        lda $6056,x          // $6E45  BD 56 60
        and #$fb             // $6E48  29 FB
        bcc $6ebe            // $6E4A  90 72
        ora #$04             // $6E4C  09 04
        bcs $6ebe            // $6E4E  B0 6E
        lda $6056,x          // $6E50  BD 56 60
        and #$fd             // $6E53  29 FD
        bcc $6ebe            // $6E55  90 67
        ora #$02             // $6E57  09 02
        bcs $6ebe            // $6E59  B0 63
        ldy $62cb,x          // $6E5B  BC CB 62
        lda $60c8,y          // $6E5E  B9 C8 60
        and #$f7             // $6E61  29 F7
        bcc $6e67            // $6E63  90 02
        ora #$08             // $6E65  09 08
        sta $60c8,y          // $6E67  99 C8 60
        rts                  // $6E6A  60
        ldy $62cb,x          // $6E6B  BC CB 62
        lda $60d0,y          // $6E6E  B9 D0 60
        and #$7f             // $6E71  29 7F
        bcc $6e77            // $6E73  90 02
        ora #$80             // $6E75  09 80
        sta $60d0,y          // $6E77  99 D0 60
        rts                  // $6E7A  60
        beq $6ea2            // $6E7B  F0 25
        lda $62cb,x          // $6E7D  BD CB 62
        bne $6e92            // $6E80  D0 10
        tya                  // $6E82  98
        sta $61a9            // $6E83  8D A9 61
        sta $61dd            // $6E86  8D DD 61
        iny                  // $6E89  C8
        sty $61df            // $6E8A  8C DF 61
        rol a                // $6E8D  2A
        sta $60e6            // $6E8E  8D E6 60
        rts                  // $6E91  60
        tya                  // $6E92  98
        sta $61ac            // $6E93  8D AC 61
        sta $61de            // $6E96  8D DE 61
        iny                  // $6E99  C8
        sty $61e0            // $6E9A  8C E0 61
        rol a                // $6E9D  2A
        sta $60e7            // $6E9E  8D E7 60
        rts                  // $6EA1  60
        tya                  // $6EA2  98
        rol a                // $6EA3  2A
        sta $609e,x          // $6EA4  9D 9E 60
        rts                  // $6EA7  60
        lsr a                // $6EA8  4A
        bcs $6ed5            // $6EA9  B0 2A
        lsr a                // $6EAB  4A
        bcs $6ec2            // $6EAC  B0 14
        bne $6eb2            // $6EAE  D0 02
        lda #$08             // $6EB0  A9 08
        asl a                // $6EB2  0A
        asl a                // $6EB3  0A
        asl a                // $6EB4  0A
        asl a                // $6EB5  0A
        eor $6056,x          // $6EB6  5D 56 60
        and #$f0             // $6EB9  29 F0
        eor $6056,x          // $6EBB  5D 56 60
        sta $6056,x          // $6EBE  9D 56 60
        rts                  // $6EC1  60
        asl a                // $6EC2  0A
        asl a                // $6EC3  0A
        asl a                // $6EC4  0A
        asl a                // $6EC5  0A
        ldy $62cb,x          // $6EC6  BC CB 62
        eor $60d0,y          // $6EC9  59 D0 60
        and #$70             // $6ECC  29 70
        eor $60d0,y          // $6ECE  59 D0 60
        sta $60d0,y          // $6ED1  99 D0 60
        rts                  // $6ED4  60
        lsr a                // $6ED5  4A
        bcc $6edc            // $6ED6  90 04
        sta $61af,x          // $6ED8  9D AF 61
        rts                  // $6EDB  60
        tay                  // $6EDC  A8
        beq $6f02            // $6EDD  F0 23
        dey                  // $6EDF  88
        beq $6f24            // $6EE0  F0 42
        dey                  // $6EE2  88
        beq $6f60            // $6EE3  F0 7B
        and #$03             // $6EE5  29 03
        sta $61b5,x          // $6EE7  9D B5 61
        lda #$00             // $6EEA  A9 00
        sta $61c1,x          // $6EEC  9D C1 61
        sta $61c7,x          // $6EEF  9D C7 61
        sta $61cd,x          // $6EF2  9D CD 61
        sta $61d3,x          // $6EF5  9D D3 61
        ldy $62cb,x          // $6EF8  BC CB 62
        sta $61d9,y          // $6EFB  99 D9 61
        sta $61db,y          // $6EFE  99 DB 61
        rts                  // $6F01  60
        lda $619d,x          // $6F02  BD 9D 61
        beq $6f0c            // $6F05  F0 05
        dec $619d,x          // $6F07  DE 9D 61
        beq $6f1e            // $6F0A  F0 12
        lda $60f7,x          // $6F0C  BD F7 60
        cmp $618b,x          // $6F0F  DD 8B 61
        bne $6f1f            // $6F12  D0 0B
        lda $6191,x          // $6F14  BD 91 61
        sta $fd              // $6F17  85 FD
        lda $6197,x          // $6F19  BD 97 61
        sta $fe              // $6F1C  85 FE
        rts                  // $6F1E  60
        lda #$07             // $6F1F  A9 07
        jmp $6f6f            // $6F21  4C 6F 6F
        lda $61a3,x          // $6F24  BD A3 61
        cmp $6323,x          // $6F27  DD 23 63
        beq $6f5b            // $6F2A  F0 2F
        dec $61a3,x          // $6F2C  DE A3 61
        tay                  // $6F2F  A8
        dey                  // $6F30  88
        cpx #$03             // $6F31  E0 03
        bcs $6f48            // $6F33  B0 13
        lda $61ff,y          // $6F35  B9 FF 61
        beq $6f47            // $6F38  F0 0D
        sta $fe              // $6F3A  85 FE
        lda $61e1,y          // $6F3C  B9 E1 61
        sta $fd              // $6F3F  85 FD
        lda $627d,y          // $6F41  B9 7D 62
        sta $60f7,x          // $6F44  9D F7 60
        rts                  // $6F47  60
        lda $620e,y          // $6F48  B9 0E 62
        beq $6f5a            // $6F4B  F0 0D
        sta $fe              // $6F4D  85 FE
        lda $61f0,y          // $6F4F  B9 F0 61
        sta $fd              // $6F52  85 FD
        lda $628c,y          // $6F54  B9 8C 62
        sta $60f7,x          // $6F57  9D F7 60
        rts                  // $6F5A  60
        lda #$04             // $6F5B  A9 04
        jmp $6f6f            // $6F5D  4C 6F 6F
        lda $600c            // $6F60  AD 0C 60
        eor $62d1,x          // $6F63  5D D1 62
        sta $600c            // $6F66  8D 0C 60
        lda #$01             // $6F69  A9 01
        sta $60f1,x          // $6F6B  9D F1 60
        rts                  // $6F6E  60
        sta $600d            // $6F6F  8D 0D 60
        txa                  // $6F72  8A
        ora #$30             // $6F73  09 30
        clc                  // $6F75  18
        adc #$01             // $6F76  69 01
        sta $600e            // $6F78  8D 0E 60
        lda #$00             // $6F7B  A9 00
        sta $600c            // $6F7D  8D 0C 60
        rts                  // $6F80  60
