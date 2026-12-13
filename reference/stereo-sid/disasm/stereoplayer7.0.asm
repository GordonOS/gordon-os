; C:\Dev\gordon-os\reference\stereo-sid\src\stereoplayer7.0.prg
;   load $0801  end $56CF
;   entry $080E
;
; Mechanical disassembly from tools/dis6502.py --asm. Instructions are the
; code the walk reached from the entry points and from handlers installed
; through the KERNAL/hardware vectors; every other byte is emitted as .byte,
; so code entered only through an indirect jump appears as data. The address
; and raw bytes are in the comment on each line.
;
; hardware touches (381):
;   $098B  jsr $ffc6            CHKIN
;   $0990  jsr $ffb7            CLRCHN
;   $0997  jsr $ffcc            KERNAL
;   $099B  jsr $ffcf            CHRIN
;   $09BA  jsr $ffcc            KERNAL
;   $09DD  lda $d800,y          colour RAM
;   $09E3  lda $d900,y          IO
;   $09E9  lda $da00,y          IO
;   $09EF  lda $db00,y          IO
;   $0A42  sta $d018            VIC ptrs
;   $0A58  sta $dad1,y          IO
;   $0A5B  sta $db21,y          IO
;   $0A8D  sta $daa9,y          IO
;   $0AE8  sta $d870,y          IO
;   $0AEB  sta $d898,y          IO
;   $0AEE  sta $d8c0,y          IO
;   $0B31  sta $d025            IO
;   $0B3B  sta $d02e            IO
;   $0B3E  sta $d02d            IO
;   $0B48  sta $d026            IO
;   $0B76  sta $d004            IO
;   $0B80  sta $d002            IO
;   $0B86  sta $d000            IO
;   $0BBC  sta $d005            IO
;   $0BC2  sta $d004            IO
;   $0BD2  sta $d003            IO
;   $0BD8  sta $d002            IO
;   $0BE4  sta $d001            IO
;   $0BEA  sta $d000            IO
;   $0EFF  lda $d829,y          IO
;   $0F04  lda $d829,y          IO
;   $0F08  sta $d829,y          IO
;   $0F10  sta $d82a            IO
;   $0F15  lda $d855            IO
;   $0F19  lda $d855,y          IO
;   $0F1D  sta $d855,y          IO
;   $0F27  sta $d854,y          IO
;   $10E9  lda $db49,y          IO
;   $10EC  sta $daf9,y          IO
;   $10F1  sta $db49,y          IO
;   $10FE  jsr $ffd2            CHROUT
;   $1118  jsr $ffd2            CHROUT
;   $113F  lda $dbc1,y          IO
;   $1142  sta $db99,y          IO
;   $114F  jsr $ffd2            CHROUT
;   $115B  jsr $ffd2            CHROUT
;   $1175  jsr $ffd2            CHROUT
;   $1A6E  sta $d021            background
;   $1C04  sta $d989,y          IO
;   $1C0A  sta $d9b1,y          IO
;   $1C10  sta $d9d9,y          IO
;   $1C16  sta $da01,y          IO
;   $1C1C  sta $da29,y          IO
;   $1C5E  sta $d020            border
;   $1C61  sta $d021            background
;   $1C72  sta $d800,y          colour RAM
;   $1C7E  sta $d900,y          IO
;   $1C8A  sta $da00,y          IO
;   $1C9B  sta $db00,y          IO
;   $1CA6  sta $d015            IO
;   $1CBB  sta $d018            VIC ptrs
;   $1CC1  sta $d018            VIC ptrs
;   $1CCA  sta $d015            IO
;   $1CF7  sta $d00a            IO
;   $1D01  sta $d008            IO
;   $1D07  sta $d006            IO
;   $1D3D  sta $d00b            IO
;   $1D43  sta $d00a            IO
;   $1D53  sta $d009            IO
;   $1D59  sta $d008            IO
;   $1D65  sta $d007            IO
;   $1D6B  sta $d006            IO
;   $1D84  lda $0314            IRQ vector
;   $1D92  sta $0314            IRQ vector
;   $1D9C  sta $dc0d            CIA1 icr
;   $1DA1  sta $d01a            VIC irqmask
;   $1DA4  lda $d018            VIC ptrs
;   $1DB0  sta $0314            IRQ vector
;   $1DBB  sta $d01a            VIC irqmask
;   $1DC0  sta $dc0d            CIA1 icr
;   $1DC6  sta $d018            VIC ptrs
;   $1F67  sta $d417            IO
;   $1F6A  sta $df17            IO
;   $1F6D  sta $d415            IO
;   $1F70  sta $df15            IO
;   $1F73  sta $d416            IO
;   $1F76  sta $df16            IO
;   $1F7E  sta $d418            SID vol
;   $1F81  sta $df18            IO
;   $2029  sta $0314            IRQ vector
;   $2033  sta $d01a            VIC irqmask
;   $2038  sta $dc0d            CIA1 icr
;   $286C  sta $d019            VIC irqflag
;   $286F  lda $d012            VIC raster
;   $2876  sta $d012            VIC raster
;   $287B  sta $dd00            CIA2 PA vicbank
;   $2880  sta $d018            VIC ptrs
;   $2885  sta $d011            VIC ctrl1
;   $288A  sta $d016            VIC ctrl2
;   $288F  sta $d021            background
;   $2897  sta $d012            VIC raster
;   $289D  sta $d021            background
;   $28A2  sta $dd00            CIA2 PA vicbank
;   $28A7  sta $d018            VIC ptrs
;   $28AC  sta $d011            VIC ctrl1
;   $28B2  sta $d016            VIC ctrl2
;   $28B5  lda $dc0d            CIA1 icr
;   $2A41  sta $d417            IO
;   $2A44  sta $d415            IO
;   $2A47  sta $d416            IO
;   $2A4F  sta $d418            SID vol
;   $2ADF  sta $0314            IRQ vector
;   $2AE9  sta $d01a            VIC irqmask
;   $2AEE  sta $dc0d            CIA1 icr
;   $30AD  sta $d021            background
;   $30B0  sta $d020            border
;   $30B5  jsr $ffd2            CHROUT
;   $311F  jsr $ffd2            CHROUT
;   $3124  jsr $ffd2            CHROUT
;   $3166  jsr $ffba            SETLFS
;   $316B  jsr $ffbd            SETNAM
;   $316E  jsr $ffc0            OPEN
;   $3175  jsr $ffba            SETLFS
;   $317E  jsr $ffbd            SETNAM
;   $3181  jsr $ffc0            OPEN
;   $3186  jsr $ffc6            CHKIN
;   $3189  jsr $ffe4            GETIN
;   $3192  jsr $ffe4            GETIN
;   $319A  jsr $ffc3            CLOSE
;   $319D  jsr $ffe7            KERNAL
;   $31A3  jsr $ffc3            CLOSE
;   $31A6  jsr $ffe7            KERNAL
;   $31AD  jsr $ffba            SETLFS
;   $31B6  jsr $ffbd            SETNAM
;   $31B9  jsr $ffc0            OPEN
;   $31BE  jsr $ffc6            CHKIN
;   $31C1  jsr $ffe4            GETIN
;   $31C9  jsr $ffe4            GETIN
;   $31CF  jsr $ffe4            GETIN
;   $31D8  jsr $ffe4            GETIN
;   $31E0  jsr $ffc3            CLOSE
;   $31E3  jsr $ffe7            KERNAL
;   $31EB  sta $d000,y          IO
;   $31FA  sta $d010            IO
;   $31FF  sta $d017            IO
;   $3204  sta $d027            IO
;   $3209  sta $d028            IO
;   $320E  sta $d029            IO
;   $3215  sta $d02a,y          IO
;   $323E  sta $d020            border
;   $3241  sta $d021            background
;   $3246  sta $d011            VIC ctrl1
;   $3252  sta $d011            VIC ctrl1
;   $3263  jsr $ffe4            GETIN
;   $3285  jsr $ffe4            GETIN
;   $32D7  jsr $ffd2            CHROUT
;   $36A9  jsr $ffba            SETLFS
;   $36B2  jsr $ffbd            SETNAM
;   $36B5  jsr $ffc0            OPEN
;   $36BA  jsr $ffc6            CHKIN
;   $36BD  jsr $ffe4            GETIN
;   $36C0  jsr $ffe4            GETIN
;   $36D3  jsr $ffd2            CHROUT
;   $36DE  jsr $ffe4            GETIN
;   $36E1  jsr $ffe4            GETIN
;   $36EB  jsr $ffe4            GETIN
;   $36EE  jsr $ffe4            GETIN
;   $36F1  jsr $ffe4            GETIN
;   $3794  jsr $ffd2            CHROUT
;   $37F3  jsr $ffc3            CLOSE
;   $37F6  jsr $ffe7            KERNAL
;   $3984  sta $db1a,y          IO
;   $399C  sta $db1a,y          IO
;   $4037  sta $dbb9,y          IO
;   $4055  sta $dbb9,y          IO
;   $4073  sta $dbb9,y          IO
;   $4088  jsr $ffba            SETLFS
;   $40FF  jsr $ffd5            LOAD
;   $412C  jsr $ffbd            SETNAM
;   $4137  jsr $ffe4            GETIN
;   $4176  jsr $ffd2            CHROUT
;   $418F  jsr $ffba            SETLFS
;   $4198  jsr $ffbd            SETNAM
;   $419B  jsr $ffc0            OPEN
;   $41A0  jsr $ffc6            CHKIN
;   $41A3  jsr $ffe4            GETIN
;   $41A6  jsr $ffe4            GETIN
;   $41A9  jsr $ffe4            GETIN
;   $41AC  jsr $ffe4            GETIN
;   $41B3  jsr $ffcc            KERNAL
;   $41B6  jsr $ffe4            GETIN
;   $41C2  jsr $ffc6            CHKIN
;   $41C5  jsr $ffe4            GETIN
;   $41CB  jsr $ffe4            GETIN
;   $41D6  jsr $ffd2            CHROUT
;   $41D9  jsr $ffe4            GETIN
;   $41E2  jsr $ffd2            CHROUT
;   $41E8  jsr $ffd2            CHROUT
;   $41F0  jsr $ffc3            CLOSE
;   $41F3  jsr $ffe7            KERNAL
;   $41FC  jsr $ffe4            GETIN
;   $4216  jsr $ffba            SETLFS
;   $421F  jsr $ffbd            SETNAM
;   $4222  jsr $ffc0            OPEN
;   $4227  jsr $ffc3            CLOSE
;   $422A  jsr $ffe7            KERNAL
;   $4231  jsr $ffba            SETLFS
;   $423A  jsr $ffbd            SETNAM
;   $423D  jsr $ffc0            OPEN
;   $4242  jsr $ffc9            CHKOUT
;   $4248  jsr $ffd2            CHROUT
;   $424E  jsr $ffd2            CHROUT
;   $4254  jsr $ffd2            CHROUT
;   $425A  jsr $ffd2            CHROUT
;   $425F  jsr $ffc3            CLOSE
;   $4262  jsr $ffe7            KERNAL
;   $42A7  jsr $ffcf            CHRIN
;   $42B6  jsr $ffcf            CHRIN
;   $42D5  jsr $ffba            SETLFS
;   $42DF  jsr $ffbd            SETNAM
;   $42E2  jsr $ffc0            OPEN
;   $42E7  jsr $ffc3            CLOSE
;   $42EA  jsr $ffe7            KERNAL
;   $4318  sta $d020            border
;   $431B  sta $d021            background
;   $4320  sta $d011            VIC ctrl1
;   $4328  sta $d011            VIC ctrl1
;   $43B9  sta $db61,y          IO
;   $43D3  sta $db61,y          IO
;   $43ED  sta $d982,y          IO
;   $4400  sta $d982,y          IO
;   $442B  jsr $ffd2            CHROUT
;   $4430  jsr $ffd2            CHROUT
;   $4436  jsr $ffd2            CHROUT
;   $443B  jsr $ffd2            CHROUT
;   $4440  jsr $ffd2            CHROUT
;   $4445  jsr $ffd2            CHROUT
;   $444A  jsr $ffd2            CHROUT
;   $444F  jsr $ffd2            CHROUT
;   $4455  jsr $ffd2            CHROUT
;   $4469  jsr $ffd2            CHROUT
;   $4476  jsr $ffd2            CHROUT
;   $4486  jsr $ffd2            CHROUT
;   $448F  jsr $ffd2            CHROUT
;   $4494  jsr $ffd2            CHROUT
;   $4499  jsr $ffd2            CHROUT
;   $44B2  jsr $ffd2            CHROUT
;   $44BC  jsr $ffd2            CHROUT
;   $44C1  jsr $ffd2            CHROUT
;   $44C8  jsr $ffe4            GETIN
;   $45AA  jsr $ffd2            CHROUT
;   $474D  jsr $ffba            SETLFS
;   $479F  jsr $ffbd            SETNAM
;   $47A2  jsr $ffc0            OPEN
;   $47A7  jsr $ffc6            CHKIN
;   $47B4  jsr $ffe4            GETIN
;   $47BB  jsr $ffb7            CLRCHN
;   $47C4  jsr $ffc3            CLOSE
;   $47CD  jsr $ffc3            CLOSE
;   $4830  sta $d020            border
;   $4833  sta $d021            background
;   $4838  sta $d011            VIC ctrl1
;   $4840  sta $d011            VIC ctrl1
;   $4853  jsr $ffd2            CHROUT
;   $485C  jsr $ffd2            CHROUT
;   $4888  sta $daab,y          IO
;   $4897  sta $dad3,y          IO
;   $489C  sta $dafb,y          IO
;   $48BD  sta $db23,y          IO
;   $48D5  jsr $ffba            SETLFS
;   $48DA  jsr $ffbd            SETNAM
;   $48DD  jsr $ffc0            OPEN
;   $48E4  sta $db4b,y          IO
;   $48F1  jsr $ffc6            CHKIN
;   $48F6  jsr $ffe4            GETIN
;   $48FE  jsr $ffc3            CLOSE
;   $4901  jsr $ffe7            KERNAL
;   $4978  sta $d412            IO
;   $497D  sta $d40e            IO
;   $4980  sta $d40f            IO
;   $4996  lda $d41b            IO
;   $49BD  jsr $ffd2            CHROUT
;   $49E7  jsr $ffd2            CHROUT
;   $49EC  jsr $ffd2            CHROUT
;   $49F1  jsr $ffd2            CHROUT
;   $49F6  jsr $ffd2            CHROUT
;   $4A1A  jsr $ffd2            CHROUT
;   $4AD3  sta $d015            IO
;   $4AF8  sta $d00e            IO
;   $4AFD  sta $d00f            IO
;   $4B00  sta $d00d            IO
;   $4B05  sta $d00c            IO
;   $4B0A  sta $d00a            IO
;   $4B0F  sta $d006            IO
;   $4B14  sta $d008            IO
;   $4B19  sta $d007            IO
;   $4B1E  sta $d009            IO
;   $4B23  sta $d00b            IO
;   $4B37  sta $d02e            IO
;   $4B3C  sta $d02d            IO
;   $4B41  sta $d025            IO
;   $4B46  sta $d026            IO
;   $4B4B  sta $d01c            IO
;   $4B56  sta $d017            IO
;   $4B5B  sta $d010            IO
;   $4B60  sta $d02a            IO
;   $4B63  sta $d02b            IO
;   $4B66  sta $d02c            IO
;   $4B85  sta $d010            IO
;   $4B8A  sta $d017            IO
;   $4B8F  sta $d02a            IO
;   $4B94  sta $d02b            IO
;   $4B99  sta $d02c            IO
;   $4DA7  jsr $ffe4            GETIN
;   $4DF0  sta $d000,y          IO
;   $4DF8  sta $d015            IO
;   $4E00  sta $d400,y          SID v1
;   $4E0E  sta $df00,y          IO
;   $4E14  sta $de00,y          IO
;   $4EB2  sta $d800,y          colour RAM
;   $4EB5  sta $d900,y          IO
;   $4EB8  sta $da00,y          IO
;   $4EBB  sta $db00,y          IO
;   $4EC3  sta $d020            border
;   $4EC8  sta $d021            background
;   $4ECE  sta $d015            IO
;   $4ED3  sta $dd02            IO
;   $4ED8  sta $dd00            CIA2 PA vicbank
;   $4EDD  sta $d018            VIC ptrs
;   $4EE2  sta $d011            VIC ctrl1
;   $4EF1  sta $d016            VIC ctrl2
;   $4EFB  sta $d021            background
;   $4F03  sta $d020            border
;   $4F06  sta $d015            IO
;   $4F26  sta $d800,y          colour RAM
;   $4F2C  sta $d900,y          IO
;   $4F32  sta $da00,y          IO
;   $4F38  sta $db00,y          IO
;   $4F40  sta $dd02            IO
;   $4F45  sta $dd00            CIA2 PA vicbank
;   $4F4A  sta $d018            VIC ptrs
;   $4F4F  sta $d011            VIC ctrl1
;   $4F54  sta $d016            VIC ctrl2
;   $4F67  sta $dd02            IO
;   $4F6C  sta $dd00            CIA2 PA vicbank
;   $4F71  sta $d018            VIC ptrs
;   $4F76  sta $d011            VIC ctrl1
;   $4F7B  sta $d016            VIC ctrl2
;   $51DE  jsr $ffe4            GETIN
;   $5385  jsr $ffba            SETLFS
;   $53AD  jsr $ffbd            SETNAM
;   $53B0  jsr $ffc0            OPEN
;   $53B5  jsr $ffc3            CLOSE
;   $53B8  jsr $ffe7            KERNAL
;   $53C1  jsr $ffba            SETLFS
;   $53D6  jsr $ffbd            SETNAM
;   $53E7  jsr $ffd8            SAVE
;   $5502  jsr $ffba            SETLFS
;   $5507  jsr $ffbd            SETNAM
;   $550A  jsr $ffc0            OPEN
;   $5511  jsr $ffba            SETLFS
;   $5566  jsr $ffbd            SETNAM
;   $5569  jsr $ffc0            OPEN
;   $556E  jsr $ffc6            CHKIN
;   $5571  jsr $ffe4            GETIN
;   $5574  jsr $ffe4            GETIN
;   $557A  jsr $ffb7            CLRCHN
;   $5580  jsr $ffc3            CLOSE
;   $5585  jsr $ffc3            CLOSE
;   $5588  jsr $ffe7            KERNAL
;   $5688  jsr $ffba            SETLFS
;   $5691  jsr $ffbd            SETNAM
;   $5694  jsr $ffc0            OPEN
;   $569B  jsr $ffba            SETLFS
;   $56A4  jsr $ffbd            SETNAM
;   $56A7  jsr $ffc0            OPEN
;   $56AC  jsr $ffc6            CHKIN
;   $56AF  jsr $ffe4            GETIN
;   $56B8  jsr $ffe4            GETIN
;   $56C5  jsr $ffc3            CLOSE
;   $56C8  jsr $ffe7            KERNAL

        // data $0801-$080D (13 bytes)
        .byte $0C,$08,$0C,$08,$9E,$20,$32,$30,$36,$32,$00,$00,$00
        jmp $30ab            // $080E  4C AB 30
        // data $0811-$0954 (324 bytes)
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$4D,$53,$30,$30,$53,$30
        .byte $30,$4D,$30,$31,$4C,$52,$4C,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$7C
        .byte $00,$00,$7C,$00,$00,$7C,$00,$00,$7C,$00,$00,$7C,$00,$00,$7C,$00
        .byte $00,$7C,$00,$00,$7C,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00
        .byte $FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$53,$30,$3A
        .byte $53,$49,$44,$53,$54,$45,$52,$45,$4F,$2E,$43,$4F,$4E,$46,$49,$47
        .byte $2C,$50,$2C,$52,$00,$00,$00,$00,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$00,$00,$00,$00
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$00,$00,$00,$0E,$05,$17,$0F,$0C,$04,$04,$06,$30,$30
        .byte $04,$05,$30,$30,$0E,$0F,$0E,$05,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$4D,$41,$44,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00
        jmp $09f9            // $0955  4C F9 09
        jmp $09cc            // $0958  4C CC 09
        jmp $09d3            // $095B  4C D3 09
        jmp $0964            // $095E  4C 64 09
        jmp $1a65            // $0961  4C 65 1A
        lda $0335            // $0964  AD 35 03
        sta $c3              // $0967  85 C3
        lda $0336            // $0969  AD 36 03
        sta $c4              // $096C  85 C4
        ldy #$01             // $096E  A0 01
        lda #$0d             // $0970  A9 0D
        sta ($c3),y          // $0972  91 C3
        iny                  // $0974  C8
        bne $0970            // $0975  D0 F9
        inc $c4              // $0977  E6 C4
        lda $c4              // $0979  A5 C4
        cmp #$c7             // $097B  C9 C7
        bne $0970            // $097D  D0 F1
        lda $0335            // $097F  AD 35 03
        sta $c3              // $0982  85 C3
        lda $0336            // $0984  AD 36 03
        sta $c4              // $0987  85 C4
        ldx #$08             // $0989  A2 08
        jsr $ffc6            // $098B  20 C6 FF  CHKIN
        ldy #$01             // $098E  A0 01
        jsr $ffb7            // $0990  20 B7 FF  CLRCHN
        cmp #$00             // $0993  C9 00
        beq $099b            // $0995  F0 04
        jsr $ffcc            // $0997  20 CC FF
        rts                  // $099A  60
        jsr $ffcf            // $099B  20 CF FF  CHRIN
        clc                  // $099E  18
        asl a                // $099F  0A
        bcs $09be            // $09A0  B0 1C
        asl a                // $09A2  0A
        bcc $09ab            // $09A3  90 06
        ror a                // $09A5  6A
        sec                  // $09A6  38
        ror a                // $09A7  6A
        jmp $09ad            // $09A8  4C AD 09
        lsr a                // $09AB  4A
        lsr a                // $09AC  4A
        sta ($c3),y          // $09AD  91 C3
        iny                  // $09AF  C8
        bne $0990            // $09B0  D0 DE
        inc $c4              // $09B2  E6 C4
        lda $c4              // $09B4  A5 C4
        cmp #$c7             // $09B6  C9 C7
        bne $0990            // $09B8  D0 D6
        jsr $ffcc            // $09BA  20 CC FF
        rts                  // $09BD  60
        asl a                // $09BE  0A
        bcs $09c7            // $09BF  B0 06
        lsr a                // $09C1  4A
        sec                  // $09C2  38
        ror a                // $09C3  6A
        jmp $09ad            // $09C4  4C AD 09
        sec                  // $09C7  38
        ror a                // $09C8  6A
        jmp $09ac            // $09C9  4C AC 09
        ldx #$83             // $09CC  A2 83
        ldy #$11             // $09CE  A0 11
        jmp $32ca            // $09D0  4C CA 32
        ldx #$d0             // $09D3  A2 D0
        ldy #$15             // $09D5  A0 15
        jsr $32ca            // $09D7  20 CA 32
        rts                  // $09DA  60
        ldy #$00             // $09DB  A0 00
        lda $d800,y          // $09DD  B9 00 D8  colour RAM
        sta $fb00,y          // $09E0  99 00 FB
        lda $d900,y          // $09E3  B9 00 D9
        sta $fc00,y          // $09E6  99 00 FC
        lda $da00,y          // $09E9  B9 00 DA
        sta $fd00,y          // $09EC  99 00 FD
        lda $db00,y          // $09EF  B9 00 DB
        sta $fe00,y          // $09F2  99 00 FE
        iny                  // $09F5  C8
        bne $09dd            // $09F6  D0 E5
        rts                  // $09F8  60
        sei                  // $09F9  78
        lda #$36             // $09FA  A9 36
        sta $01              // $09FC  85 01
        ldy #$00             // $09FE  A0 00
        lda $0c66,y          // $0A00  B9 66 0C
        sta $02c0,y          // $0A03  99 C0 02
        iny                  // $0A06  C8
        cpy #$40             // $0A07  C0 40
        bne $0a00            // $0A09  D0 F5
        ldy #$00             // $0A0B  A0 00
        lda $0ca6,y          // $0A0D  B9 A6 0C
        sta $0340,y          // $0A10  99 40 03
        iny                  // $0A13  C8
        cpy #$80             // $0A14  C0 80
        bne $0a0d            // $0A16  D0 F5
        lda $07ed            // $0A18  AD ED 07
        cmp #$80             // $0A1B  C9 80
        beq $0a22            // $0A1D  F0 03
        jmp $0acb            // $0A1F  4C CB 0A
        lda #$20             // $0A22  A9 20
        ldy #$00             // $0A24  A0 00
        sta $06a8,y          // $0A26  99 A8 06
        sta $06d0,y          // $0A29  99 D0 06
        sta $06f8,y          // $0A2C  99 F8 06
        sta $0720,y          // $0A2F  99 20 07
        sta $0748,y          // $0A32  99 48 07
        sta $0770,y          // $0A35  99 70 07
        sta $0680,y          // $0A38  99 80 06
        iny                  // $0A3B  C8
        cpy #$28             // $0A3C  C0 28
        bne $0a26            // $0A3E  D0 E6
        lda #$17             // $0A40  A9 17
        sta $d018            // $0A42  8D 18 D0  VIC ptrs
        lda #$40             // $0A45  A9 40
        ldy #$00             // $0A47  A0 00
        sta $06d1,y          // $0A49  99 D1 06
        sta $0721,y          // $0A4C  99 21 07
        iny                  // $0A4F  C8
        cpy #$26             // $0A50  C0 26
        bne $0a49            // $0A52  D0 F5
        lda #$0e             // $0A54  A9 0E
        ldy #$00             // $0A56  A0 00
        sta $dad1,y          // $0A58  99 D1 DA
        sta $db21,y          // $0A5B  99 21 DB
        iny                  // $0A5E  C8
        cpy #$26             // $0A5F  C0 26
        bne $0a58            // $0A61  D0 F5
        lda #$5d             // $0A63  A9 5D
        sta $06f8            // $0A65  8D F8 06
        sta $071f            // $0A68  8D 1F 07
        lda #$70             // $0A6B  A9 70
        sta $06d0            // $0A6D  8D D0 06
        lda #$6e             // $0A70  A9 6E
        sta $06f7            // $0A72  8D F7 06
        lda #$6d             // $0A75  A9 6D
        sta $0720            // $0A77  8D 20 07
        lda #$7d             // $0A7A  A9 7D
        sta $0747            // $0A7C  8D 47 07
        lda $0335            // $0A7F  AD 35 03
        sta $c3              // $0A82  85 C3
        lda $0336            // $0A84  AD 36 03
        sta $c4              // $0A87  85 C4
        ldy #$00             // $0A89  A0 00
        lda #$07             // $0A8B  A9 07
        sta $daa9,y          // $0A8D  99 A9 DA
        iny                  // $0A90  C8
        cpy #$26             // $0A91  C0 26
        bne $0a8d            // $0A93  D0 F8
        jsr $10c5            // $0A95  20 C5 10
        jsr $10c5            // $0A98  20 C5 10
        ldy #$00             // $0A9B  A0 00
        ldx #$00             // $0A9D  A2 00
        lda $06f9,y          // $0A9F  B9 F9 06
        cmp #$22             // $0AA2  C9 22
        bne $0aab            // $0AA4  D0 05
        inx                  // $0AA6  E8
        cpx #$02             // $0AA7  E0 02
        beq $0ab0            // $0AA9  F0 05
        iny                  // $0AAB  C8
        cpy #$25             // $0AAC  C0 25
        bne $0a9f            // $0AAE  D0 EF
        iny                  // $0AB0  C8
        sty $0c61            // $0AB1  8C 61 0C
        lda #$26             // $0AB4  A9 26
        sec                  // $0AB6  38
        sbc $0c61            // $0AB7  ED 61 0C
        lsr a                // $0ABA  4A
        ldx #$00             // $0ABB  A2 00
        tay                  // $0ABD  A8
        lda $06f9,x          // $0ABE  BD F9 06
        sta $06a9,y          // $0AC1  99 A9 06
        inx                  // $0AC4  E8
        iny                  // $0AC5  C8
        cpx $0c61            // $0AC6  EC 61 0C
        bne $0abe            // $0AC9  D0 F3
        cli                  // $0ACB  58
        jsr $09db            // $0ACC  20 DB 09
        jsr $4e9e            // $0ACF  20 9E 4E
        lda #$00             // $0AD2  A9 00
        sta $0c60            // $0AD4  8D 60 0C
        lda $02              // $0AD7  A5 02
        cmp #$63             // $0AD9  C9 63
        bne $0b01            // $0ADB  D0 24
        lda $0952            // $0ADD  AD 52 09
        cmp #$00             // $0AE0  C9 00
        bne $0af6            // $0AE2  D0 12
        ldy #$00             // $0AE4  A0 00
        lda #$01             // $0AE6  A9 01
        sta $d870,y          // $0AE8  99 70 D8
        sta $d898,y          // $0AEB  99 98 D8
        sta $d8c0,y          // $0AEE  99 C0 D8
        iny                  // $0AF1  C8
        cpy #$07             // $0AF2  C0 07
        bne $0ae8            // $0AF4  D0 F2
        lda #$07             // $0AF6  A9 07
        sta $1dcc            // $0AF8  8D CC 1D
        sta $28c3            // $0AFB  8D C3 28
        jmp $0b0b            // $0AFE  4C 0B 0B
        lda #$00             // $0B01  A9 00
        sta $28c3            // $0B03  8D C3 28
        lda #$07             // $0B06  A9 07
        sta $1dcc            // $0B08  8D CC 1D
        lda $07ed            // $0B0B  AD ED 07
        cmp #$00             // $0B0E  C9 00
        beq $0b18            // $0B10  F0 06
        jsr $10bd            // $0B12  20 BD 10
        jmp $0b1b            // $0B15  4C 1B 0B
        jsr $1b2c            // $0B18  20 2C 1B
        jsr $1bc0            // $0B1B  20 C0 1B
        ldy #$00             // $0B1E  A0 00
        lda $07e9,y          // $0B20  B9 E9 07
        and #$0f             // $0B23  29 0F
        cmp #$00             // $0B25  C9 00
        bne $0b2c            // $0B27  D0 03
        clc                  // $0B29  18
        adc #$01             // $0B2A  69 01
        clc                  // $0B2C  18
        cpy #$00             // $0B2D  C0 00
        bne $0b37            // $0B2F  D0 06
        sta $d025            // $0B31  8D 25 D0
        jmp $0b4b            // $0B34  4C 4B 0B
        cpy #$01             // $0B37  C0 01
        bne $0b44            // $0B39  D0 09
        sta $d02e            // $0B3B  8D 2E D0
        sta $d02d            // $0B3E  8D 2D D0
        jmp $0b4b            // $0B41  4C 4B 0B
        cpy #$02             // $0B44  C0 02
        bne $0b4f            // $0B46  D0 07
        sta $d026            // $0B48  8D 26 D0
        iny                  // $0B4B  C8
        jmp $0b20            // $0B4C  4C 20 0B
        lda #$02             // $0B4F  A9 02
        sta $0c01            // $0B51  8D 01 0C
        lda $07f7            // $0B54  AD F7 07
        cmp #$80             // $0B57  C9 80
        bne $0b67            // $0B59  D0 0C
        ldx $0c01            // $0B5B  AE 01 0C
        lda $1dce,x          // $0B5E  BD CE 1D
        cmp #$00             // $0B61  C9 00
        bne $0b8c            // $0B63  D0 27
        beq $0b70            // $0B65  F0 09
        ldx $0c01            // $0B67  AE 01 0C
        lda $1e44,x          // $0B6A  BD 44 1E
        lsr a                // $0B6D  4A
        bcs $0b8c            // $0B6E  B0 1C
        lda #$00             // $0B70  A9 00
        cpx #$02             // $0B72  E0 02
        bne $0b7c            // $0B74  D0 06
        sta $d004            // $0B76  8D 04 D0
        jmp $0bf3            // $0B79  4C F3 0B
        cpx #$01             // $0B7C  E0 01
        bne $0b86            // $0B7E  D0 06
        sta $d002            // $0B80  8D 02 D0
        jmp $0bf3            // $0B83  4C F3 0B
        sta $d000            // $0B86  8D 00 D0
        jmp $0bf3            // $0B89  4C F3 0B
        ldy #$60             // $0B8C  A0 60
        ldx $0c01            // $0B8E  AE 01 0C
        lda $1dd4,x          // $0B91  BD D4 1D
        cmp $0db5,y          // $0B94  D9 B5 0D
        bne $0bad            // $0B97  D0 14
        lda #$5a             // $0B99  A9 5A
        clc                  // $0B9B  18
        cpy #$30             // $0B9C  C0 30
        bcs $0bb2            // $0B9E  B0 12
        clc                  // $0BA0  18
        lda $1dd1,x          // $0BA1  BD D1 1D
        cmp $0d51,y          // $0BA4  D9 51 0D
        lda #$82             // $0BA7  A9 82
        beq $0bb2            // $0BA9  F0 07
        bcs $0bb2            // $0BAB  B0 05
        dey                  // $0BAD  88
        bne $0b91            // $0BAE  D0 E1
        beq $0bf3            // $0BB0  F0 41
        cpy #$30             // $0BB2  C0 30
        bne $0bb8            // $0BB4  D0 02
        lda #$82             // $0BB6  A9 82
        cpx #$02             // $0BB8  E0 02
        bne $0bce            // $0BBA  D0 12
        sta $d005            // $0BBC  8D 05 D0
        lda $0e19,y          // $0BBF  B9 19 0E
        sta $d004            // $0BC2  8D 04 D0
        lda $0e7c,y          // $0BC5  B9 7C 0E
        sta $07fa            // $0BC8  8D FA 07
        jmp $0bf3            // $0BCB  4C F3 0B
        cpx #$01             // $0BCE  E0 01
        bne $0be4            // $0BD0  D0 12
        sta $d003            // $0BD2  8D 03 D0
        lda $0e19,y          // $0BD5  B9 19 0E
        sta $d002            // $0BD8  8D 02 D0
        lda $0e7c,y          // $0BDB  B9 7C 0E
        sta $07f9            // $0BDE  8D F9 07
        jmp $0bf3            // $0BE1  4C F3 0B
        sta $d001            // $0BE4  8D 01 D0
        lda $0e19,y          // $0BE7  B9 19 0E
        sta $d000            // $0BEA  8D 00 D0
        lda $0e7c,y          // $0BED  B9 7C 0E
        sta $07f8            // $0BF0  8D F8 07
        ldx $0c01            // $0BF3  AE 01 0C
        dex                  // $0BF6  CA
        stx $0c01            // $0BF7  8E 01 0C
        cpx #$ff             // $0BFA  E0 FF
        beq $0c02            // $0BFC  F0 04
        jmp $0b54            // $0BFE  4C 54 0B
        // data $0C01-$0C01 (1 bytes)
        .byte $00
        lda $02              // $0C02  A5 02
        cmp #$63             // $0C04  C9 63
        bne $0c0b            // $0C06  D0 03
        jsr $1cd0            // $0C08  20 D0 1C
        lda $c6              // $0C0B  A5 C6
        cmp #$00             // $0C0D  C9 00
        bne $0c25            // $0C0F  D0 14
        lda $1dcc            // $0C11  AD CC 1D
        cmp #$00             // $0C14  C9 00
        beq $0c1b            // $0C16  F0 03
        jmp $0ee0            // $0C18  4C E0 0E
        lda $28c3            // $0C1B  AD C3 28
        cmp #$00             // $0C1E  C9 00
        beq $0c5b            // $0C20  F0 39
        jmp $0ee0            // $0C22  4C E0 0E
        lda $0952            // $0C25  AD 52 09
        cmp #$00             // $0C28  C9 00
        beq $0c46            // $0C2A  F0 1A
        lda $0277            // $0C2C  AD 77 02
        cmp #$20             // $0C2F  C9 20
        bne $0c46            // $0C31  D0 13
        lda $0c60            // $0C33  AD 60 0C
        cmp #$80             // $0C36  C9 80
        beq $0c40            // $0C38  F0 06
        jsr $1c3a            // $0C3A  20 3A 1C
        jmp $0c51            // $0C3D  4C 51 0C
        jsr $1cc5            // $0C40  20 C5 1C
        jmp $0c51            // $0C43  4C 51 0C
        lda $0277            // $0C46  AD 77 02
        cmp #$87             // $0C49  C9 87
        beq $0c5b            // $0C4B  F0 0E
        cmp #$88             // $0C4D  C9 88
        beq $0c5b            // $0C4F  F0 0A
        lda #$00             // $0C51  A9 00
        sta $c6              // $0C53  85 C6
        sta $0277            // $0C55  8D 77 02
        jmp $0ee0            // $0C58  4C E0 0E
        lda #$37             // $0C5B  A9 37
        sta $01              // $0C5D  85 01
        rts                  // $0C5F  60
        // data $0C60-$0EDF (640 bytes)
        .byte $00,$00,$00,$00,$00,$00,$E0,$00,$00,$E0,$00,$00,$E0,$00,$00,$E0
        .byte $00,$00,$E0,$00,$00,$E0,$00,$00,$E0,$00,$00,$E0,$00,$00,$FC,$00
        .byte $00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00
        .byte $FC,$00,$00,$FC,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC
        .byte $00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$60,$00,$00,$60,$00,$00,$60,$00,$00,$60
        .byte $00,$00,$60,$00,$00,$60,$00,$00,$60,$00,$00,$60,$00,$00,$FC,$00
        .byte $00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00
        .byte $FC,$00,$00,$FC,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$F2,$F1,$F0,$EF,$EE,$ED,$EC
        .byte $EB,$EC,$ED,$EE,$EF,$F0,$F1,$F2,$00,$FC,$FB,$FA,$F9,$F8,$F7,$F6
        .byte $F5,$F4,$F3,$F4,$F5,$F6,$F7,$F8,$F9,$FA,$FB,$00,$EA,$E9,$E8,$E7
        .byte $00,$00,$0C,$1C,$2D,$3E,$51,$66,$7B,$91,$A9,$C3,$DD,$FA,$18,$38
        .byte $5A,$7D,$A3,$CC,$F6,$23,$53,$86,$BB,$F4,$30,$70,$B4,$FB,$47,$98
        .byte $ED,$47,$A7,$0C,$77,$E9,$61,$E1,$68,$F7,$8F,$30,$DA,$8F,$4E,$18
        .byte $EF,$D2,$C3,$C3,$D1,$EF,$1F,$60,$B5,$1E,$9C,$31,$DF,$A5,$87,$86
        .byte $A2,$DF,$3E,$C1,$6B,$3C,$39,$63,$BE,$4B,$0F,$0C,$45,$BF,$7D,$83
        .byte $D6,$79,$73,$C7,$7C,$97,$1E,$18,$8B,$7E,$FA,$06,$AC,$F3,$E6,$8F
        .byte $F8,$2E,$00,$00,$00,$00,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01
        .byte $01,$01,$02,$02,$02,$02,$02,$02,$02,$03,$03,$03,$03,$03,$04,$04
        .byte $04,$04,$05,$05,$05,$06,$06,$07,$07,$07,$08,$08,$09,$09,$0A,$0B
        .byte $0B,$0C,$0D,$0E,$0E,$0F,$10,$11,$12,$13,$15,$16,$17,$19,$1A,$1C
        .byte $1D,$1F,$21,$23,$25,$27,$2A,$2C,$2F,$32,$35,$38,$3B,$3F,$43,$47
        .byte $4B,$4F,$54,$59,$5E,$64,$6A,$70,$77,$7E,$86,$8E,$96,$9F,$A8,$B3
        .byte $BD,$C8,$D4,$E1,$EE,$FD,$00,$00,$00,$00,$25,$28,$2D,$30,$35,$3D
        .byte $40,$45,$48,$4D,$50,$55,$5D,$60,$65,$68,$6D,$75,$78,$7D,$80,$85
        .byte $88,$8D,$95,$98,$9D,$A0,$A5,$AD,$B0,$B5,$B8,$BD,$C0,$C5,$CD,$D0
        .byte $D5,$D8,$DD,$E5,$E8,$ED,$F0,$F5,$F8,$FD,$25,$28,$2D,$30,$35,$3D
        .byte $40,$45,$48,$4D,$50,$55,$5D,$60,$65,$68,$6D,$75,$78,$7D,$80,$85
        .byte $88,$8D,$95,$98,$9D,$A0,$A5,$AD,$B0,$B5,$B8,$BD,$C0,$C5,$CD,$D0
        .byte $D5,$D8,$DD,$E5,$E8,$ED,$F0,$F5,$F8,$FD,$00,$00,$00,$0B,$0D,$0E
        .byte $0D,$21,$0B,$0D,$0E,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$21,$0B,$0D
        .byte $0E,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$0E,$0D
        .byte $21,$0B,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$0E,$0D,$21,$0B,$0D,$0E
        .byte $0D,$21,$0B,$0D,$0E,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$21,$0B,$0D
        .byte $0E,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$0E,$0D
        .byte $21,$0B,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$0E,$0D,$21,$00,$00,$00
        lda $0952            // $0EE0  AD 52 09
        cmp #$00             // $0EE3  C9 00
        beq $0eea            // $0EE5  F0 03
        jmp $0f2a            // $0EE7  4C 2A 0F
        ldy $0c62            // $0EEA  AC 62 0C
        dey                  // $0EED  88
        sty $0c62            // $0EEE  8C 62 0C
        cpy #$00             // $0EF1  C0 00
        beq $0ef8            // $0EF3  F0 03
        jmp $0f2a            // $0EF5  4C 2A 0F
        lda #$46             // $0EF8  A9 46
        sta $0c62            // $0EFA  8D 62 0C
        ldy #$1a             // $0EFD  A0 1A
        lda $d829,y          // $0EFF  B9 29 D8
        tax                  // $0F02  AA
        dey                  // $0F03  88
        lda $d829,y          // $0F04  B9 29 D8
        iny                  // $0F07  C8
        sta $d829,y          // $0F08  99 29 D8
        dey                  // $0F0B  88
        dey                  // $0F0C  88
        bne $0f04            // $0F0D  D0 F5
        txa                  // $0F0F  8A
        sta $d82a            // $0F10  8D 2A D8
        ldy #$01             // $0F13  A0 01
        lda $d855            // $0F15  AD 55 D8
        tax                  // $0F18  AA
        lda $d855,y          // $0F19  B9 55 D8
        dey                  // $0F1C  88
        sta $d855,y          // $0F1D  99 55 D8
        iny                  // $0F20  C8
        iny                  // $0F21  C8
        cpy #$14             // $0F22  C0 14
        bne $0f19            // $0F24  D0 F3
        txa                  // $0F26  8A
        sta $d854,y          // $0F27  99 54 D8
        lda $02              // $0F2A  A5 02
        cmp #$63             // $0F2C  C9 63
        bne $0f33            // $0F2E  D0 03
        jmp $0b0b            // $0F30  4C 0B 0B
        ldy $0c64            // $0F33  AC 64 0C
        dey                  // $0F36  88
        cpy #$00             // $0F37  C0 00
        beq $0f41            // $0F39  F0 06
        sty $0c64            // $0F3B  8C 64 0C
        jmp $0fbd            // $0F3E  4C BD 0F
        ldy #$3c             // $0F41  A0 3C
        sty $0c64            // $0F43  8C 64 0C
        lda $1e44            // $0F46  AD 44 1E
        lsr a                // $0F49  4A
        bcs $0f7f            // $0F4A  B0 33
        lda $1e45            // $0F4C  AD 45 1E
        lsr a                // $0F4F  4A
        bcs $0f7f            // $0F50  B0 2D
        lda $1e46            // $0F52  AD 46 1E
        lsr a                // $0F55  4A
        bcs $0f7f            // $0F56  B0 27
        lda $1dce            // $0F58  AD CE 1D
        cmp #$00             // $0F5B  C9 00
        bne $0f70            // $0F5D  D0 11
        lda $1dcf            // $0F5F  AD CF 1D
        cmp #$00             // $0F62  C9 00
        bne $0f70            // $0F64  D0 0A
        lda $1dd0            // $0F66  AD D0 1D
        cmp #$00             // $0F69  C9 00
        bne $0f70            // $0F6B  D0 03
        jmp $0b0b            // $0F6D  4C 0B 0B
        ldy $0f7e            // $0F70  AC 7E 0F
        dey                  // $0F73  88
        sty $0f7e            // $0F74  8C 7E 0F
        cpy #$00             // $0F77  C0 00
        beq $0f7f            // $0F79  F0 04
        jmp $0b0b            // $0F7B  4C 0B 0B
        // data $0F7E-$0F7E (1 bytes)
        .byte $02
        ldy #$02             // $0F7F  A0 02
        sty $0f7e            // $0F81  8C 7E 0F
        ldy $0d26            // $0F84  AC 26 0D
        iny                  // $0F87  C8
        cpy #$0f             // $0F88  C0 0F
        bne $0f8e            // $0F8A  D0 02
        ldy #$00             // $0F8C  A0 00
        sty $0d26            // $0F8E  8C 26 0D
        lda $0d29,y          // $0F91  B9 29 0D
        sta $07fb            // $0F94  8D FB 07
        ldy $0d27            // $0F97  AC 27 0D
        iny                  // $0F9A  C8
        cpy #$12             // $0F9B  C0 12
        bne $0fa1            // $0F9D  D0 02
        ldy #$00             // $0F9F  A0 00
        sty $0d27            // $0FA1  8C 27 0D
        lda $0d39,y          // $0FA4  B9 39 0D
        sta $07fd            // $0FA7  8D FD 07
        ldy $0d28            // $0FAA  AC 28 0D
        iny                  // $0FAD  C8
        cpy #$04             // $0FAE  C0 04
        bne $0fb4            // $0FB0  D0 02
        ldy #$00             // $0FB2  A0 00
        sty $0d28            // $0FB4  8C 28 0D
        lda $0d4c,y          // $0FB7  B9 4C 0D
        sta $07fc            // $0FBA  8D FC 07
        jmp $0b0b            // $0FBD  4C 0B 0B
        // data $0FC0-$10BC (253 bytes)
        .byte $13,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11
        .byte $11,$11,$11,$11,$11,$11,$1D,$1E,$00,$AD,$51,$09,$C9,$80,$F0,$01
        .byte $60,$AD,$CD,$1D,$8C,$BC,$10,$C9,$FF,$D0,$08,$A9,$4D,$8D,$EE,$07
        .byte $4C,$B0,$10,$C9,$FE,$D0,$08,$A9,$4D,$8D,$EF,$07,$4C,$B0,$10,$C9
        .byte $FD,$D0,$08,$A9,$4D,$8D,$F0,$07,$4C,$B0,$10,$C9,$FC,$D0,$18,$A9
        .byte $00,$8D,$F2,$07,$A9,$53,$8D,$EE,$07,$A9,$D4,$8D,$70,$26,$AD,$34
        .byte $03,$8D,$76,$26,$4C,$B0,$10,$C9,$FB,$D0,$18,$A9,$00,$8D,$F3,$07
        .byte $A9,$53,$8D,$EF,$07,$A9,$D4,$8D,$71,$26,$AD,$34,$03,$8D,$77,$26
        .byte $4C,$B0,$10,$C9,$FA,$D0,$18,$A9,$00,$8D,$F4,$07,$A9,$53,$8D,$F0
        .byte $07,$A9,$D4,$8D,$72,$26,$AD,$34,$03,$8D,$78,$26,$4C,$B0,$10,$C9
        .byte $F9,$D0,$18,$A9,$00,$8D,$F2,$07,$A9,$53,$8D,$EE,$07,$AD,$34,$03
        .byte $8D,$70,$26,$A9,$D4,$8D,$76,$26,$4C,$B0,$10,$C9,$F8,$D0,$18,$A9
        .byte $00,$8D,$F3,$07,$A9,$53,$8D,$EF,$07,$AD,$34,$03,$8D,$71,$26,$A9
        .byte $D4,$8D,$77,$26,$4C,$B0,$10,$C9,$F7,$D0,$1E,$A9,$00,$8D,$F4,$07
        .byte $A9,$53,$8D,$F0,$07,$AD,$34,$03,$8D,$72,$26,$A9,$D4,$8D,$78,$26
        .byte $A9,$00,$8D,$CD,$1D,$AC,$BC,$10,$60,$4C,$E5,$55,$00
        lda $1dcd            // $10BD  AD CD 1D
        cmp #$00             // $10C0  C9 00
        bne $10c5            // $10C2  D0 01
        rts                  // $10C4  60
        lda #$00             // $10C5  A9 00
        sta $1dcd            // $10C7  8D CD 1D
        lda $0952            // $10CA  AD 52 09
        cmp #$00             // $10CD  C9 00
        beq $10db            // $10CF  F0 0A
        lda $0c60            // $10D1  AD 60 0C
        cmp #$80             // $10D4  C9 80
        beq $10db            // $10D6  F0 03
        jmp $1132            // $10D8  4C 32 11
        sei                  // $10DB  78
        ldy #$00             // $10DC  A0 00
        lda $0749,y          // $10DE  B9 49 07
        sta $06f9,y          // $10E1  99 F9 06
        lda #$20             // $10E4  A9 20
        sta $0749,y          // $10E6  99 49 07
        lda $db49,y          // $10E9  B9 49 DB
        sta $daf9,y          // $10EC  99 F9 DA
        lda #$02             // $10EF  A9 02
        sta $db49,y          // $10F1  99 49 DB
        iny                  // $10F4  C8
        cpy #$26             // $10F5  C0 26
        bne $10de            // $10F7  D0 E5
        ldy #$00             // $10F9  A0 00
        lda $0fc0,y          // $10FB  B9 C0 0F
        jsr $ffd2            // $10FE  20 D2 FF  CHROUT
        iny                  // $1101  C8
        cpy #$18             // $1102  C0 18
        bne $10fb            // $1104  D0 F5
        ldy #$00             // $1106  A0 00
        lda ($c3),y          // $1108  B1 C3
        cmp #$90             // $110A  C9 90
        bne $1110            // $110C  D0 02
        lda #$05             // $110E  A9 05
        cmp #$0d             // $1110  C9 0D
        beq $1123            // $1112  F0 0F
        cmp #$00             // $1114  C9 00
        beq $1123            // $1116  F0 0B
        jsr $ffd2            // $1118  20 D2 FF  CHROUT
        lda #$00             // $111B  A9 00
        sta $d4              // $111D  85 D4
        iny                  // $111F  C8
        jmp $1108            // $1120  4C 08 11
        iny                  // $1123  C8
        clc                  // $1124  18
        tya                  // $1125  98
        adc $c3              // $1126  65 C3
        sta $c3              // $1128  85 C3
        lda #$00             // $112A  A9 00
        adc $c4              // $112C  65 C4
        sta $c4              // $112E  85 C4
        cli                  // $1130  58
        rts                  // $1131  60
        ldy #$00             // $1132  A0 00
        lda $07c1,y          // $1134  B9 C1 07
        sta $0799,y          // $1137  99 99 07
        lda #$20             // $113A  A9 20
        sta $07c1,y          // $113C  99 C1 07
        lda $dbc1,y          // $113F  B9 C1 DB
        sta $db99,y          // $1142  99 99 DB
        iny                  // $1145  C8
        cpy #$26             // $1146  C0 26
        bne $1134            // $1148  D0 EA
        ldy #$00             // $114A  A0 00
        lda $0fc0,y          // $114C  B9 C0 0F
        jsr $ffd2            // $114F  20 D2 FF  CHROUT
        iny                  // $1152  C8
        cpy #$18             // $1153  C0 18
        bne $114c            // $1155  D0 F5
        ldy #$00             // $1157  A0 00
        lda #$11             // $1159  A9 11
        jsr $ffd2            // $115B  20 D2 FF  CHROUT
        iny                  // $115E  C8
        cpy #$03             // $115F  C0 03
        bne $1159            // $1161  D0 F6
        ldy #$00             // $1163  A0 00
        lda ($c3),y          // $1165  B1 C3
        cmp #$90             // $1167  C9 90
        bne $116d            // $1169  D0 02
        lda #$05             // $116B  A9 05
        cmp #$0d             // $116D  C9 0D
        beq $1180            // $116F  F0 0F
        cmp #$00             // $1171  C9 00
        beq $1180            // $1173  F0 0B
        jsr $ffd2            // $1175  20 D2 FF  CHROUT
        lda #$00             // $1178  A9 00
        sta $d4              // $117A  85 D4
        iny                  // $117C  C8
        jmp $1165            // $117D  4C 65 11
        jmp $1123            // $1180  4C 23 11
        // data $1183-$1A64 (2274 bytes)
        .byte $93,$92,$8E,$9B,$B0,$B2,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$B2,$AE,$B0,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$AE,$0D,$C2,$C2,$9F,$53
        .byte $49,$44,$2D,$50,$4C,$41,$59,$45,$52,$20,$05,$37,$2E,$30,$9B,$C2
        .byte $C2,$C2,$20,$99,$53,$54,$45,$52,$45,$4F,$20,$53,$49,$44,$2D,$50
        .byte $4C,$41,$59,$45,$52,$20,$9B,$C2,$0D,$C2,$C2,$9F,$53,$4F,$4E,$47
        .byte $20,$20,$53,$45,$4C,$45,$43,$54,$4F,$52,$9B,$C2,$C2,$C2,$20,$9A
        .byte $42,$59,$20,$4D,$41,$52,$4B,$20,$44,$49,$43,$4B,$45,$4E,$53,$4F
        .byte $4E,$20,$9B,$C2,$0D,$C2,$AD,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$BD,$C2,$AB,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$B3,$0D,$C2,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$C2,$C2
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$C2,$0D,$C2,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$C2,$C2,$05,$27,$96,$46,$32,$05,$27,$20
        .byte $9C,$20,$50,$4C,$41,$59,$20,$53,$45,$4C,$45,$43,$54,$45,$44,$9B
        .byte $C2,$0D,$C2,$20,$B0,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$AE,$20,$C2,$C2,$05,$27,$96,$46,$33,$05,$27,$20,$20,$9C,$50
        .byte $4C,$41,$59,$20,$41,$4C,$4C,$20,$20,$20,$20,$20,$9B,$C2,$0D,$C2
        .byte $20,$C2,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$C2,$20
        .byte $C2,$AB,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$B3,$0D,$C2,$20,$C2,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$C2,$20,$C2,$C2,$05,$27,$96,$46,$34,$05
        .byte $27,$20,$20,$9C,$52,$45,$50,$45,$41,$54,$20,$54,$4F,$47,$47,$4C
        .byte $45,$9B,$C2,$0D,$C2,$20,$C2,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$C2,$20,$C2,$C2,$20,$20,$20,$20,$20,$20,$05,$28,$1E
        .byte $4F,$46,$46,$05,$29,$20,$20,$20,$20,$20,$20,$20,$20,$9B,$C2,$0D
        .byte $C2,$20,$C2,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$C2
        .byte $20,$C2,$AB,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$C3,$B3,$0D,$AB,$C3,$B3,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$AB,$C3,$B3,$C2,$05,$27,$96,$46,$35
        .byte $05,$27,$20,$20,$9C,$43,$48,$41,$4E,$47,$45,$20,$44,$49,$53,$4B
        .byte $20,$20,$9B,$C2,$0D,$C2,$20,$C2,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$C2,$20,$C2,$C2,$05,$27,$96,$46,$36,$05,$27,$20
        .byte $20,$9C,$43,$4C,$45,$41,$52,$20,$53,$4F,$4E,$47,$53,$20,$20,$9B
        .byte $C2,$0D,$AB,$C3,$B3,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$AB,$C3,$B3,$C2,$05,$27,$96,$46,$37,$05,$27,$20,$20,$9C,$50
        .byte $4C,$41,$59,$20,$41,$4C,$4C,$20,$46,$52,$4F,$4D,$9B,$C2,$0D,$C2
        .byte $20,$C2,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$C2,$20
        .byte $C2,$C2,$20,$20,$20,$20,$20,$20,$9C,$53,$45,$4C,$45,$43,$54,$45
        .byte $44,$20,$53,$4F,$4E,$47,$9B,$C2,$0D,$C2,$20,$C2,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$C2,$20,$C2,$C2,$05,$27,$96,$46
        .byte $38,$05,$27,$20,$20,$9C,$45,$58,$49,$54,$20,$50,$4C,$41,$59,$45
        .byte $52,$20,$20,$9B,$C2,$0D,$C2,$20,$C2,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$C2,$20,$C2,$AB,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$B3,$0D,$C2,$20
        .byte $AD,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$BD,$20,$C2
        .byte $C2,$05,$27,$9A,$52,$05,$27,$20,$20,$99,$52,$45,$50,$45,$41,$54
        .byte $20,$4C,$41,$53,$54,$20,$20,$20,$9B,$C2,$0D,$C2,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$C2,$C2,$20,$20
        .byte $20,$20,$20,$99,$53,$4F,$4E,$47,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$9B,$C2,$0D,$AB,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$C3,$B3,$C2,$05,$27,$9A,$4B,$05,$27,$20,$20
        .byte $99,$4B,$45,$59,$42,$4F,$41,$52,$44,$20,$05,$28,$96,$4E,$45,$57
        .byte $05,$29,$9B,$C2,$0D,$C2,$81,$41,$52,$52,$4F,$57,$53,$20,$4D,$4F
        .byte $56,$45,$20,$4C,$49,$53,$54,$9B,$C2,$C2,$05,$27,$9A,$4D,$05,$27
        .byte $20,$20,$99,$50,$4C,$41,$59,$42,$41,$43,$4B,$20,$4D,$4F,$44,$45
        .byte $20,$9B,$C2,$0D,$AB,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$B3,$C2,$20,$20,$20,$20,$20,$05,$28,$1F,$4D
        .byte $4F,$4E,$4F,$20,$20,$05,$29,$20,$20,$20,$20,$20,$20,$9B,$C2,$0D
        .byte $C2,$20,$05,$27,$9F,$46,$31,$05,$27,$20,$9E,$50,$4C,$41,$59,$20
        .byte $53,$4F,$4E,$47,$20,$9B,$C2,$C2,$05,$27,$1C,$5F,$05,$27,$20,$20
        .byte $9E,$53,$41,$56,$45,$20,$43,$4F,$4E,$46,$49,$47,$20,$20,$20,$9B
        .byte $C2,$0D,$C2,$05,$27,$9F,$52,$45,$54,$55,$52,$4E,$05,$27,$20,$20
        .byte $9E,$53,$45,$4C,$45,$43,$54,$9B,$C2,$C2,$05,$27,$9C,$41,$05,$27
        .byte $20,$20,$99,$41,$44,$44,$52,$45,$53,$53,$20,$05,$28,$20,$20,$20
        .byte $20,$29,$9B,$C2,$0D,$AD,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$C3,$BD,$AD,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$BD,$00,$8E,$93,$92
        .byte $9B,$20,$B0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        .byte $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$AE,$20,$20
        .byte $1C,$DD,$99,$54,$48,$45,$20,$42,$41,$4E,$44,$9B,$20,$DD,$05,$53
        .byte $54,$45,$52,$45,$4F,$20,$9A,$53,$49,$44,$2D,$50,$4C,$41,$59,$45
        .byte $52,$20,$99,$4B,$45,$59,$42,$4F,$41,$52,$44,$9B,$DD,$20,$20,$1C
        .byte $AB,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$9B,$20,$AD,$C0,$C0,$AE,$9C
        .byte $42,$59,$20,$9F,$4D,$41,$52,$4B,$20,$9E,$41,$2E,$20,$81,$44,$49
        .byte $43,$4B,$45,$4E,$53,$4F,$4E,$9B,$B0,$C0,$C0,$BD,$20,$20,$1C,$DD
        .byte $20,$90,$54,$41,$4B,$49,$4E,$47,$0D,$9E,$37,$2E,$30,$20,$9B,$AD
        .byte $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        .byte $C0,$C0,$C0,$C0,$BD,$20,$9E,$37,$2E,$30,$20,$1C,$DD,$20,$90,$41
        .byte $20,$52,$45,$53,$54,$0D,$98,$12,$20,$AF,$AF,$AF,$AF,$AF,$AF,$AF
        .byte $AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF,$AF
        .byte $AF,$AF,$AF,$AF,$AF,$AF,$20,$92,$1C,$DD,$20,$90,$C0,$C0,$C0,$C0
        .byte $C0,$C0,$97,$0D,$12,$20,$05,$92,$B6,$A7,$A7,$12,$DD,$92,$A7,$A7
        .byte $A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7
        .byte $A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7
        .byte $A7,$A7,$92,$B5,$98,$12,$20,$92,$1C,$DD,$97,$0D,$12,$20,$05,$92
        .byte $B6,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD
        .byte $92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12
        .byte $DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$92,$B5,$98,$12,$20,$92
        .byte $1C,$DD,$97,$0D,$12,$20,$05,$92,$B6,$12,$DD,$DD,$DD,$DD,$DD,$DD
        .byte $DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD
        .byte $DD,$DD,$DD,$DD,$DD,$92,$B5,$98,$12,$20,$92,$1C,$DD,$12,$9F,$31
        .byte $96,$32,$99,$33,$92,$20,$20,$12,$9F,$34,$96,$35,$99,$36,$97,$12
        .byte $20,$05,$92,$B6,$12,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD
        .byte $DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD
        .byte $92,$B5,$98,$12,$20,$92,$1C,$AB,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        .byte $97,$12,$97,$20,$92,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        .byte $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        .byte $C0,$C0,$98,$12,$20,$92,$1C,$DD,$20,$9F,$2A,$46,$52,$45,$45,$2A
        .byte $97,$0D,$12,$20,$05,$92,$B6,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12
        .byte $DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12
        .byte $DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7
        .byte $92,$B5,$98,$12,$20,$92,$1C,$DD,$20,$9C,$50,$55,$42,$4C,$49,$43
        .byte $97,$0D,$12,$20,$05,$92,$B6,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12
        .byte $DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12
        .byte $DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7
        .byte $92,$B5,$98,$12,$20,$92,$1C,$DD,$20,$9C,$44,$4F,$4D,$41,$49,$4E
        .byte $97,$0D,$12,$20,$05,$92,$B6,$12,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD
        .byte $DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD
        .byte $DD,$DD,$DD,$92,$B5,$98,$12,$20,$92,$1C,$DD,$20,$9C,$50,$52,$4F
        .byte $47,$52,$41,$4D,$97,$12,$20,$05,$92,$B6,$12,$DD,$DD,$DD,$DD,$DD
        .byte $DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD,$DD
        .byte $DD,$DD,$DD,$DD,$DD,$DD,$92,$B5,$98,$12,$20,$92,$1C,$DD,$20,$99
        .byte $2A,$46,$52,$45,$45,$2A,$0D,$12,$97,$20,$B8,$B8,$B8,$B8,$B8,$B8
        .byte $B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8,$B8
        .byte $B8,$B8,$B8,$B8,$B8,$B8,$B8,$98,$12,$20,$92,$1C,$AD,$C0,$C0,$C0
        .byte $C0,$C0,$C0,$C0,$C0,$0D,$9A,$B0,$B2,$B2,$C0,$C0,$C0,$C0,$C0,$C0
        .byte $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        .byte $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$B2,$B2,$AE,$DD
        .byte $12,$9E,$DD,$92,$9A,$DD,$20,$20,$20,$20,$20,$20,$90,$53,$45,$41
        .byte $52,$43,$48,$49,$4E,$47,$20,$46,$4F,$52,$20,$2E,$50,$49,$43,$9A
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$DD,$12,$9E,$DD,$92,$9A
        .byte $DD,$DD,$12,$9E,$DD,$92,$9A,$DD,$20,$20,$20,$20,$20,$20,$90,$53
        .byte $45,$41,$52,$43,$48,$49,$4E,$47,$20,$46,$4F,$52,$20,$2E,$41,$4E
        .byte $49,$9A,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$DD,$12,$9E,$DD
        .byte $92,$9A,$DD,$DD,$12,$9E,$DD,$92,$9A,$DD,$20,$20,$20,$20,$20,$20
        .byte $90,$53,$45,$41,$52,$43,$48,$49,$4E,$47,$20,$46,$4F,$52,$20,$2E
        .byte $4D,$55,$53,$9A,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$DD,$12
        .byte $9E,$DD,$92,$9A,$DD,$DD,$12,$9E,$DD,$92,$9A,$DD,$20,$20,$20,$20
        .byte $20,$20,$90,$53,$45,$41,$52,$43,$48,$49,$4E,$47,$20,$46,$4F,$52
        .byte $20,$2E,$53,$54,$52,$9A,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $DD,$12,$9E,$DD,$92,$9A,$DD,$DD,$12,$9E,$DD,$92,$9A,$DD,$20,$20
        .byte $20,$20,$20,$20,$90,$53,$45,$41,$52,$43,$48,$49,$4E,$47,$20,$46
        .byte $4F,$52,$20,$2E,$57,$44,$53,$9A,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$DD,$12,$9E,$DD,$92,$9A,$DD,$9A,$AD,$B1,$B1,$C0,$C0,$C0
        .byte $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0
        .byte $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0,$B1
        .byte $B1,$BD,$20,$20,$05,$50,$52,$45,$53,$53,$20,$27,$99,$46,$35,$05
        .byte $27,$20,$54,$4F,$20,$9E,$51,$55,$49,$54,$05,$20,$4F,$52,$20,$27
        .byte $9A,$46,$37,$05,$27,$20,$54,$4F,$20,$9E,$42,$59,$50,$41,$53,$53
        .byte $13,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11
        .byte $11,$00
        lda $0952            // $1A65  AD 52 09
        cmp #$00             // $1A68  C9 00
        beq $1a72            // $1A6A  F0 06
        lda #$00             // $1A6C  A9 00
        sta $d021            // $1A6E  8D 21 D0  background
        rts                  // $1A71  60
        ldy #$00             // $1A72  A0 00
        lda #$20             // $1A74  A9 20
        sta $07c0,y          // $1A76  99 C0 07
        iny                  // $1A79  C8
        cpy #$28             // $1A7A  C0 28
        bne $1a76            // $1A7C  D0 F8
        lda #$28             // $1A7E  A9 28
        sta $1aea            // $1A80  8D EA 1A
        ldx #$00             // $1A83  A2 00
        lda $1aeb,x          // $1A85  BD EB 1A
        sta $fc              // $1A88  85 FC
        clc                  // $1A8A  18
        adc #$d4             // $1A8B  69 D4
        sta $fe              // $1A8D  85 FE
        lda $1b04,x          // $1A8F  BD 04 1B
        sta $fb              // $1A92  85 FB
        sta $fd              // $1A94  85 FD
        ldy #$01             // $1A96  A0 01
        lda ($fb),y          // $1A98  B1 FB
        dey                  // $1A9A  88
        sta ($fb),y          // $1A9B  91 FB
        iny                  // $1A9D  C8
        lda ($fd),y          // $1A9E  B1 FD
        dey                  // $1AA0  88
        sta ($fd),y          // $1AA1  91 FD
        iny                  // $1AA3  C8
        iny                  // $1AA4  C8
        cpy #$28             // $1AA5  C0 28
        bne $1a98            // $1AA7  D0 EF
        dey                  // $1AA9  88
        lda #$20             // $1AAA  A9 20
        sta ($fb),y          // $1AAC  91 FB
        inx                  // $1AAE  E8
        lda $1aeb,x          // $1AAF  BD EB 1A
        sta $fc              // $1AB2  85 FC
        clc                  // $1AB4  18
        adc #$d4             // $1AB5  69 D4
        sta $fe              // $1AB7  85 FE
        lda $1b04,x          // $1AB9  BD 04 1B
        sta $fb              // $1ABC  85 FB
        sta $fd              // $1ABE  85 FD
        ldy #$26             // $1AC0  A0 26
        lda ($fb),y          // $1AC2  B1 FB
        iny                  // $1AC4  C8
        sta ($fb),y          // $1AC5  91 FB
        dey                  // $1AC7  88
        lda ($fd),y          // $1AC8  B1 FD
        iny                  // $1ACA  C8
        sta ($fd),y          // $1ACB  91 FD
        dey                  // $1ACD  88
        dey                  // $1ACE  88
        cpy #$ff             // $1ACF  C0 FF
        bne $1ac2            // $1AD1  D0 EF
        iny                  // $1AD3  C8
        lda #$20             // $1AD4  A9 20
        sta ($fb),y          // $1AD6  91 FB
        inx                  // $1AD8  E8
        cpx #$18             // $1AD9  E0 18
        bne $1a85            // $1ADB  D0 A8
        ldy $1aea            // $1ADD  AC EA 1A
        dey                  // $1AE0  88
        sty $1aea            // $1AE1  8C EA 1A
        cpy #$00             // $1AE4  C0 00
        bne $1a83            // $1AE6  D0 9B
        rts                  // $1AE8  60
        // data $1AE9-$1B2B (67 bytes)
        .byte $60,$00,$04,$04,$04,$04,$04,$04,$04,$05,$05,$05,$05,$05,$05,$06
        .byte $06,$06,$06,$06,$06,$06,$07,$07,$07,$07,$07,$00,$28,$50,$78,$A0
        .byte $C8,$F0,$18,$40,$68,$90,$B8,$E0,$08,$30,$58,$80,$A8,$D0,$F8,$20
        .byte $48,$70,$98,$C0,$D4,$C7,$C2,$C8,$D9,$C8,$C2,$C7,$D4,$C7,$C2,$C8
        .byte $1E,$04,$00
        ldy $1b29            // $1B2C  AC 29 1B
        dey                  // $1B2F  88
        sty $1b29            // $1B30  8C 29 1B
        beq $1b36            // $1B33  F0 01
        rts                  // $1B35  60
        ldy #$1e             // $1B36  A0 1E
        sty $1b29            // $1B38  8C 29 1B
        ldy $1b2a            // $1B3B  AC 2A 1B
        lda $1b1d,y          // $1B3E  B9 1D 1B
        sta $06a9            // $1B41  8D A9 06
        lda $1b1e,y          // $1B44  B9 1E 1B
        sta $06d1            // $1B47  8D D1 06
        lda $1b1f,y          // $1B4A  B9 1F 1B
        sta $06f9            // $1B4D  8D F9 06
        lda $1b20,y          // $1B50  B9 20 1B
        sta $0721            // $1B53  8D 21 07
        lda $1b21,y          // $1B56  B9 21 1B
        sta $0749            // $1B59  8D 49 07
        iny                  // $1B5C  C8
        cpy #$08             // $1B5D  C0 08
        bne $1b63            // $1B5F  D0 02
        ldy #$00             // $1B61  A0 00
        sty $1b2a            // $1B63  8C 2A 1B
        ldy $1b2b            // $1B66  AC 2B 1B
        lda $1b1d,y          // $1B69  B9 1D 1B
        sta $06ce            // $1B6C  8D CE 06
        lda $1b1e,y          // $1B6F  B9 1E 1B
        sta $06f6            // $1B72  8D F6 06
        lda $1b1f,y          // $1B75  B9 1F 1B
        sta $071e            // $1B78  8D 1E 07
        lda $1b20,y          // $1B7B  B9 20 1B
        sta $0746            // $1B7E  8D 46 07
        lda $1b21,y          // $1B81  B9 21 1B
        sta $076e            // $1B84  8D 6E 07
        dey                  // $1B87  88
        cpy #$ff             // $1B88  C0 FF
        bne $1b8e            // $1B8A  D0 02
        ldy #$07             // $1B8C  A0 07
        sty $1b2b            // $1B8E  8C 2B 1B
        rts                  // $1B91  60
        // data $1B92-$1BBF (46 bytes)
        .byte $19,$00,$AF,$00,$24,$03,$04,$04,$04,$05,$01,$01,$01,$01,$0F,$0F
        .byte $0F,$0F,$0C,$0C,$0C,$0B,$0B,$0B,$00,$00,$00,$0B,$0B,$0B,$0C,$0C
        .byte $0C,$0F,$0F,$0F,$0F,$01,$01,$01,$01,$03,$04,$04,$04,$05
        lda $0952            // $1BC0  AD 52 09
        cmp #$00             // $1BC3  C9 00
        beq $1bc8            // $1BC5  F0 01
        rts                  // $1BC7  60
        ldy $1b95            // $1BC8  AC 95 1B
        cpy #$80             // $1BCB  C0 80
        beq $1be3            // $1BCD  F0 14
        ldy $1b93            // $1BCF  AC 93 1B
        dey                  // $1BD2  88
        sty $1b93            // $1BD3  8C 93 1B
        beq $1bd9            // $1BD6  F0 01
        rts                  // $1BD8  60
        ldy $1b94            // $1BD9  AC 94 1B
        dey                  // $1BDC  88
        sty $1b94            // $1BDD  8C 94 1B
        beq $1be3            // $1BE0  F0 01
        rts                  // $1BE2  60
        ldy #$af             // $1BE3  A0 AF
        sty $1b94            // $1BE5  8C 94 1B
        ldy #$80             // $1BE8  A0 80
        sty $1b95            // $1BEA  8C 95 1B
        ldy $1b92            // $1BED  AC 92 1B
        dey                  // $1BF0  88
        sty $1b92            // $1BF1  8C 92 1B
        beq $1bf7            // $1BF4  F0 01
        rts                  // $1BF6  60
        ldy #$19             // $1BF7  A0 19
        sty $1b92            // $1BF9  8C 92 1B
        ldx $1b96            // $1BFC  AE 96 1B
        ldy #$00             // $1BFF  A0 00
        lda $1b97,x          // $1C01  BD 97 1B
        sta $d989,y          // $1C04  99 89 D9
        lda $1b98,x          // $1C07  BD 98 1B
        sta $d9b1,y          // $1C0A  99 B1 D9
        lda $1b99,x          // $1C0D  BD 99 1B
        sta $d9d9,y          // $1C10  99 D9 D9
        lda $1b9a,x          // $1C13  BD 9A 1B
        sta $da01,y          // $1C16  99 01 DA
        lda $1b9b,x          // $1C19  BD 9B 1B
        sta $da29,y          // $1C1C  99 29 DA
        iny                  // $1C1F  C8
        cpy #$07             // $1C20  C0 07
        bne $1c01            // $1C22  D0 DD
        dex                  // $1C24  CA
        stx $1b96            // $1C25  8E 96 1B
        cpx #$ff             // $1C28  E0 FF
        bne $1c39            // $1C2A  D0 0D
        ldx #$24             // $1C2C  A2 24
        stx $1b96            // $1C2E  8E 96 1B
        lda #$00             // $1C31  A9 00
        sta $1b95            // $1C33  8D 95 1B
        sta $1b93            // $1C36  8D 93 1B
        rts                  // $1C39  60
        lda $07ed            // $1C3A  AD ED 07
        cmp #$00             // $1C3D  C9 00
        beq $1c59            // $1C3F  F0 18
        jsr $1dac            // $1C41  20 AC 1D
        ldy #$00             // $1C44  A0 00
        lda #$20             // $1C46  A9 20
        sta $07c1,y          // $1C48  99 C1 07
        sta $0799,y          // $1C4B  99 99 07
        sta $0749,y          // $1C4E  99 49 07
        sta $06f9,y          // $1C51  99 F9 06
        iny                  // $1C54  C8
        cpy #$26             // $1C55  C0 26
        bne $1c48            // $1C57  D0 EF
        jsr $4f65            // $1C59  20 65 4F
        lda #$00             // $1C5C  A9 00
        sta $d020            // $1C5E  8D 20 D0  border
        sta $d021            // $1C61  8D 21 D0  background
        sei                  // $1C64  78
        ldx $01              // $1C65  A6 01
        ldy #$00             // $1C67  A0 00
        lda #$00             // $1C69  A9 00
        sta $01              // $1C6B  85 01
        lda $fb00,y          // $1C6D  B9 00 FB
        stx $01              // $1C70  86 01
        sta $d800,y          // $1C72  99 00 D8  colour RAM
        lda #$00             // $1C75  A9 00
        sta $01              // $1C77  85 01
        lda $fc00,y          // $1C79  B9 00 FC
        stx $01              // $1C7C  86 01
        sta $d900,y          // $1C7E  99 00 D9
        lda #$00             // $1C81  A9 00
        sta $01              // $1C83  85 01
        lda $fd00,y          // $1C85  B9 00 FD
        stx $01              // $1C88  86 01
        sta $da00,y          // $1C8A  99 00 DA
        iny                  // $1C8D  C8
        bne $1c69            // $1C8E  D0 D9
        ldy #$00             // $1C90  A0 00
        lda #$00             // $1C92  A9 00
        sta $01              // $1C94  85 01
        lda $fe00,y          // $1C96  B9 00 FE
        stx $01              // $1C99  86 01
        sta $db00,y          // $1C9B  99 00 DB
        iny                  // $1C9E  C8
        cpy #$e6             // $1C9F  C0 E6
        bne $1c92            // $1CA1  D0 EF
        cli                  // $1CA3  58
        lda #$ff             // $1CA4  A9 FF
        sta $d015            // $1CA6  8D 15 D0
        jsr $1cb2            // $1CA9  20 B2 1C
        lda #$80             // $1CAC  A9 80
        sta $0c60            // $1CAE  8D 60 0C
        rts                  // $1CB1  60
        lda $07ed            // $1CB2  AD ED 07
        cmp #$00             // $1CB5  C9 00
        bne $1cbf            // $1CB7  D0 06
        lda #$15             // $1CB9  A9 15
        sta $d018            // $1CBB  8D 18 D0  VIC ptrs
        rts                  // $1CBE  60
        lda #$17             // $1CBF  A9 17
        sta $d018            // $1CC1  8D 18 D0  VIC ptrs
        rts                  // $1CC4  60
        lda #$00             // $1CC5  A9 00
        sta $0c60            // $1CC7  8D 60 0C
        sta $d015            // $1CCA  8D 15 D0
        jmp $4e9e            // $1CCD  4C 9E 4E
        lda #$02             // $1CD0  A9 02
        sta $0c01            // $1CD2  8D 01 0C
        lda $07f7            // $1CD5  AD F7 07
        cmp #$80             // $1CD8  C9 80
        bne $1ce8            // $1CDA  D0 0C
        ldx $0c01            // $1CDC  AE 01 0C
        lda $28c5,x          // $1CDF  BD C5 28
        cmp #$00             // $1CE2  C9 00
        bne $1d0d            // $1CE4  D0 27
        beq $1cf1            // $1CE6  F0 09
        ldx $0c01            // $1CE8  AE 01 0C
        lda $293b,x          // $1CEB  BD 3B 29
        lsr a                // $1CEE  4A
        bcs $1d0d            // $1CEF  B0 1C
        lda #$00             // $1CF1  A9 00
        cpx #$02             // $1CF3  E0 02
        bne $1cfd            // $1CF5  D0 06
        sta $d00a            // $1CF7  8D 0A D0
        jmp $1d74            // $1CFA  4C 74 1D
        cpx #$01             // $1CFD  E0 01
        bne $1d07            // $1CFF  D0 06
        sta $d008            // $1D01  8D 08 D0
        jmp $1d74            // $1D04  4C 74 1D
        sta $d006            // $1D07  8D 06 D0
        jmp $1d74            // $1D0A  4C 74 1D
        ldy #$60             // $1D0D  A0 60
        ldx $0c01            // $1D0F  AE 01 0C
        lda $28cb,x          // $1D12  BD CB 28
        cmp $0db5,y          // $1D15  D9 B5 0D
        bne $1d2e            // $1D18  D0 14
        lda #$5a             // $1D1A  A9 5A
        clc                  // $1D1C  18
        cpy #$30             // $1D1D  C0 30
        bcs $1d33            // $1D1F  B0 12
        clc                  // $1D21  18
        lda $28c8,x          // $1D22  BD C8 28
        cmp $0d51,y          // $1D25  D9 51 0D
        lda #$82             // $1D28  A9 82
        beq $1d33            // $1D2A  F0 07
        bcs $1d33            // $1D2C  B0 05
        dey                  // $1D2E  88
        bne $1d12            // $1D2F  D0 E1
        beq $1d74            // $1D31  F0 41
        cpy #$30             // $1D33  C0 30
        bne $1d39            // $1D35  D0 02
        lda #$82             // $1D37  A9 82
        cpx #$02             // $1D39  E0 02
        bne $1d4f            // $1D3B  D0 12
        sta $d00b            // $1D3D  8D 0B D0
        lda $0e19,y          // $1D40  B9 19 0E
        sta $d00a            // $1D43  8D 0A D0
        lda $0e7c,y          // $1D46  B9 7C 0E
        sta $07fd            // $1D49  8D FD 07
        jmp $1d74            // $1D4C  4C 74 1D
        cpx #$01             // $1D4F  E0 01
        bne $1d65            // $1D51  D0 12
        sta $d009            // $1D53  8D 09 D0
        lda $0e19,y          // $1D56  B9 19 0E
        sta $d008            // $1D59  8D 08 D0
        lda $0e7c,y          // $1D5C  B9 7C 0E
        sta $07fc            // $1D5F  8D FC 07
        jmp $1d74            // $1D62  4C 74 1D
        sta $d007            // $1D65  8D 07 D0
        lda $0e19,y          // $1D68  B9 19 0E
        sta $d006            // $1D6B  8D 06 D0
        lda $0e7c,y          // $1D6E  B9 7C 0E
        sta $07fb            // $1D71  8D FB 07
        ldx $0c01            // $1D74  AE 01 0C
        dex                  // $1D77  CA
        stx $0c01            // $1D78  8E 01 0C
        cpx #$ff             // $1D7B  E0 FF
        beq $1d82            // $1D7D  F0 03
        jmp $1cd5            // $1D7F  4C D5 1C
        rts                  // $1D82  60
        sei                  // $1D83  78
        lda $0314            // $1D84  AD 14 03  IRQ vector
        sta $28bd            // $1D87  8D BD 28
        lda $0315            // $1D8A  AD 15 03
        sta $28be            // $1D8D  8D BE 28
        lda #$6a             // $1D90  A9 6A
        sta $0314            // $1D92  8D 14 03  IRQ vector
        lda #$28             // $1D95  A9 28
        sta $0315            // $1D97  8D 15 03
        lda #$7f             // $1D9A  A9 7F
        sta $dc0d            // $1D9C  8D 0D DC  CIA1 icr
        lda #$81             // $1D9F  A9 81
        sta $d01a            // $1DA1  8D 1A D0  VIC irqmask
        lda $d018            // $1DA4  AD 18 D0  VIC ptrs
        sta $1dcb            // $1DA7  8D CB 1D
        cli                  // $1DAA  58
        rts                  // $1DAB  60
        sei                  // $1DAC  78
        lda $28bd            // $1DAD  AD BD 28
        sta $0314            // $1DB0  8D 14 03  IRQ vector
        lda $28be            // $1DB3  AD BE 28
        sta $0315            // $1DB6  8D 15 03
        lda #$00             // $1DB9  A9 00
        sta $d01a            // $1DBB  8D 1A D0  VIC irqmask
        lda #$81             // $1DBE  A9 81
        sta $dc0d            // $1DC0  8D 0D DC  CIA1 icr
        lda $1dcb            // $1DC3  AD CB 1D
        sta $d018            // $1DC6  8D 18 D0  VIC ptrs
        cli                  // $1DC9  58
        rts                  // $1DCA  60
        // data $1DCB-$1F21 (343 bytes)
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
        .byte $00,$4C,$C2,$20,$4C,$91,$23,$3D,$20,$00,$00,$DC,$1E,$DC,$1E,$DC
        .byte $1E,$60,$01,$02,$04,$00,$07,$0E,$01,$00,$FF,$00,$02,$04,$05,$07
        .byte $09,$0B,$1E,$18,$8B,$7E,$FA,$06,$AC,$F3,$E6,$8F,$F8,$2E,$86,$8E
        .byte $96,$9F,$A8,$B3,$BD,$C8,$D4,$E1,$EE,$FD,$8C,$78,$64,$50,$3C,$28
        .byte $14,$00,$00,$02,$03,$05,$07,$08,$0A,$0C,$0D,$0F,$11,$12,$00,$E0
        .byte $00,$04,$08,$0C,$F9,$00,$F5
        sei                  // $1F22  78
        ldx #$02             // $1F23  A2 02
        lda $0313,x          // $1F25  BD 13 03
        sta $1ed3,x          // $1F28  9D D3 1E
        lda $1ed1,x          // $1F2B  BD D1 1E
        sta $0313,x          // $1F2E  9D 13 03
        dex                  // $1F31  CA
        bne $1f25            // $1F32  D0 F1
        stx $1dcc            // $1F34  8E CC 1D
        cli                  // $1F37  58
        rts                  // $1F38  60
        lda #$00             // $1F39  A9 00
        sta $1dcc            // $1F3B  8D CC 1D
        stx $fb              // $1F3E  86 FB
        sty $fc              // $1F40  84 FC
        ldy #$00             // $1F42  A0 00
        lda #$2d             // $1F44  A9 2D
        sta $269d,y          // $1F46  99 9D 26
        sta $2742,y          // $1F49  99 42 27
        sta $2745,y          // $1F4C  99 45 27
        lda #$00             // $1F4F  A9 00
        sta $26a0,y          // $1F51  99 A0 26
        sta $2748,y          // $1F54  99 48 27
        sta $274b,y          // $1F57  99 4B 27
        iny                  // $1F5A  C8
        cpy #$03             // $1F5B  C0 03
        bne $1f44            // $1F5D  D0 E5
        ldy #$c4             // $1F5F  A0 C4
        sta $1dcc,y          // $1F61  99 CC 1D
        dey                  // $1F64  88
        bne $1f61            // $1F65  D0 FA
        sta $d417            // $1F67  8D 17 D4
        sta $df17            // $1F6A  8D 17 DF
        sta $d415            // $1F6D  8D 15 D4
        sta $df15            // $1F70  8D 15 DF
        sta $d416            // $1F73  8D 16 D4
        sta $df16            // $1F76  8D 16 DF
        lda #$08             // $1F79  A9 08
        sta $1de9            // $1F7B  8D E9 1D
        sta $d418            // $1F7E  8D 18 D4  SID vol
        sta $df18            // $1F81  8D 18 DF
        lda #$90             // $1F84  A9 90
        sta $1dea            // $1F86  8D EA 1D
        lda #$0c             // $1F89  A9 0C
        sta $1deb            // $1F8B  8D EB 1D
        lda #$d4             // $1F8E  A9 D4
        sta $fe              // $1F90  85 FE
        lda $0334            // $1F92  AD 34 03
        sta $04              // $1F95  85 04
        ldx #$02             // $1F97  A2 02
        lda #$01             // $1F99  A9 01
        sta $1ded,x          // $1F9B  9D ED 1D
        lda #$04             // $1F9E  A9 04
        sta $1df3,x          // $1FA0  9D F3 1D
        lda #$04             // $1FA3  A9 04
        sta $1e3b,x          // $1FA5  9D 3B 1E
        lda $1f1b,x          // $1FA8  BD 1B 1F
        sta $1e56,x          // $1FAB  9D 56 1E
        lda $1ee0,x          // $1FAE  BD E0 1E
        sta $fd              // $1FB1  85 FD
        sta $03              // $1FB3  85 03
        lda #$00             // $1FB5  A9 00
        ldy #$02             // $1FB7  A0 02
        sta ($fd),y          // $1FB9  91 FD
        sta ($03),y          // $1FBB  91 03
        lda #$08             // $1FBD  A9 08
        sta $1dda,x          // $1FBF  9D DA 1D
        sta $1e2f,x          // $1FC2  9D 2F 1E
        iny                  // $1FC5  C8
        sta ($fd),y          // $1FC6  91 FD
        sta ($03),y          // $1FC8  91 03
        iny                  // $1FCA  C8
        sta ($fd),y          // $1FCB  91 FD
        sta ($03),y          // $1FCD  91 03
        lda #$40             // $1FCF  A9 40
        sta $1ddd,x          // $1FD1  9D DD 1D
        sta ($fd),y          // $1FD4  91 FD
        sta ($03),y          // $1FD6  91 03
        lda #$20             // $1FD8  A9 20
        sta $1de0,x          // $1FDA  9D E0 1D
        iny                  // $1FDD  C8
        sta ($fd),y          // $1FDE  91 FD
        sta ($03),y          // $1FE0  91 03
        lda #$f5             // $1FE2  A9 F5
        sta $1de3,x          // $1FE4  9D E3 1D
        iny                  // $1FE7  C8
        sta ($fd),y          // $1FE8  91 FD
        sta ($03),y          // $1FEA  91 03
        dex                  // $1FEC  CA
        bpl $1f99            // $1FED  10 AA
        lda $fb              // $1FEF  A5 FB
        clc                  // $1FF1  18
        adc #$06             // $1FF2  69 06
        sta $fd              // $1FF4  85 FD
        sta $03              // $1FF6  85 03
        lda #$00             // $1FF8  A9 00
        tax                  // $1FFA  AA
        tay                  // $1FFB  A8
        adc $fc              // $1FFC  65 FC
        sta $fe              // $1FFE  85 FE
        sta $04              // $2000  85 04
        sta $1e4a,x          // $2002  9D 4A 1E
        sta $1e50,x          // $2005  9D 50 1E
        lda $fd              // $2008  A5 FD
        sta $1e47,x          // $200A  9D 47 1E
        sta $1e4d,x          // $200D  9D 4D 1E
        clc                  // $2010  18
        adc ($fb),y          // $2011  71 FB
        sta $fd              // $2013  85 FD
        sta $03              // $2015  85 03
        lda $fe              // $2017  A5 FE
        iny                  // $2019  C8
        adc ($fb),y          // $201A  71 FB
        iny                  // $201C  C8
        inx                  // $201D  E8
        cpx #$03             // $201E  E0 03
        bne $1ffe            // $2020  D0 DC
        ldx $fd              // $2022  A6 FD
        tay                  // $2024  A8
        rts                  // $2025  60
        sei                  // $2026  78
        lda #$31             // $2027  A9 31
        sta $0314            // $2029  8D 14 03  IRQ vector
        lda #$ea             // $202C  A9 EA
        sta $0315            // $202E  8D 15 03
        lda #$00             // $2031  A9 00
        sta $d01a            // $2033  8D 1A D0  VIC irqmask
        lda #$81             // $2036  A9 81
        sta $dc0d            // $2038  8D 0D DC  CIA1 icr
        cli                  // $203B  58
        rts                  // $203C  60
        // data $203D-$2869 (2093 bytes)
        .byte $AD,$0D,$DC,$AD,$CC,$1D,$30,$72,$09,$80,$A8,$29,$07,$F0,$70,$D8
        .byte $8C,$CC,$1D,$A9,$D4,$85,$FC,$AD,$34,$03,$85,$04,$A2,$00,$AD,$CC
        .byte $1D,$3D,$DD,$1E,$F0,$0D,$8E,$EC,$1D,$20,$CC,$1E,$AD,$CC,$1D,$29
        .byte $78,$D0,$49,$E8,$E0,$03,$D0,$E6,$CA,$AD,$CC,$1D,$3D,$DD,$1E,$F0
        .byte $2D,$BD,$E0,$1E,$85,$FB,$85,$03,$BD,$D1,$1D,$A0,$00,$91,$FB,$91
        .byte $03,$BD,$D4,$1D,$C8,$91,$FB,$91,$03,$A5,$02,$C9,$7B,$D0,$06,$20
        .byte $05,$26,$4C,$AB,$20,$BD,$44,$1E,$A0,$04,$91,$FB,$91,$03,$20,$A3
        .byte $26,$CA,$10,$C5,$AD,$CC,$1D,$29,$7F,$2C,$A9,$08,$8D,$CC,$1D,$6C
        .byte $D4,$1E,$6C,$D6,$1E,$BD,$E0,$1E,$85,$FB,$85,$03,$DE,$ED,$1D,$F0
        .byte $4F,$BD,$F0,$1D,$30,$EC,$D0,$0E,$BD,$F3,$1D,$DD,$ED,$1D,$90,$06
        .byte $BD,$DD,$1D,$9D,$44,$1E,$BD,$F6,$1D,$F0,$56,$0A,$BD,$D1,$1D,$B0
        .byte $31,$7D,$F9,$1D,$9D,$D1,$1D,$A8,$BD,$D4,$1D,$7D,$FC,$1D,$9D,$D4
        .byte $1D,$48,$98,$DD,$20,$1E,$68,$FD,$23,$1E,$90,$33,$BD,$20,$1E,$9D
        .byte $D1,$1D,$BD,$23,$1E,$9D,$D4,$1D,$A9,$00,$9D,$F6,$1D,$18,$90,$1F
        .byte $F0,$75,$FD,$F9,$1D,$9D,$D1,$1D,$BD,$D4,$1D,$FD,$FC,$1D,$9D,$D4
        .byte $1D,$BD,$20,$1E,$DD,$D1,$1D,$BD,$23,$1E,$FD,$D4,$1D,$B0,$CD,$90
        .byte $65,$BD,$FF,$1D,$F0,$60,$A0,$00,$DE,$02,$1E,$D0,$31,$BD,$05,$1E
        .byte $1D,$08,$1E,$D0,$1B,$BD,$11,$1E,$9D,$0B,$1E,$9D,$02,$1E,$BD,$FF
        .byte $1D,$0A,$BD,$0E,$1E,$90,$04,$49,$FF,$69,$00,$9D,$FF,$1D,$D0,$10
        .byte $BD,$0B,$1E,$9D,$02,$1E,$98,$38,$FD,$FF,$1D,$9D,$FF,$1D,$C9,$00
        .byte $10,$01,$88,$18,$7D,$05,$1E,$9D,$05,$1E,$48,$98,$7D,$08,$1E,$9D
        .byte $08,$1E,$A8,$68,$18,$90,$02,$F0,$5F,$7D,$20,$1E,$9D,$D1,$1D,$98
        .byte $7D,$23,$1E,$9D,$D4,$1D,$BD,$26,$1E,$F0,$1B,$18,$7D,$D7,$1D,$9D
        .byte $D7,$1D,$A0,$02,$91,$FB,$91,$03,$BD,$29,$1E,$7D,$DA,$1D,$9D,$DA
        .byte $1D,$C8,$91,$FB,$91,$03,$A0,$00,$BD,$35,$1E,$F0,$28,$10,$01,$C8
        .byte $18,$6D,$E6,$1D,$48,$29,$07,$8D,$E6,$1D,$8D,$15,$D4,$8D,$15,$DF
        .byte $68,$6A,$4A,$4A,$18,$79,$19,$1F,$18,$6D,$E7,$1D,$8D,$E7,$1D,$8D
        .byte $16,$D4,$8D,$16,$DF,$6C,$D6,$1E,$BD,$47,$1E,$85,$FD,$BD,$4A,$1E
        .byte $85,$FE,$D0,$06,$6C,$D8,$1E,$20,$CF,$1E,$AD,$CC,$1D,$3D,$DD,$1E
        .byte $F0,$F2,$A0,$00,$B1,$FD,$85,$FF,$C8,$B1,$FD,$A8,$A5,$FD,$18,$69
        .byte $02,$85,$FD,$9D,$47,$1E,$A5,$FE,$69,$00,$85,$FE,$9D,$4A,$1E,$A5
        .byte $FF,$29,$03,$D0,$D2,$BD,$20,$1E,$9D,$D1,$1D,$BD,$23,$1E,$9D,$D4
        .byte $1D,$98,$9D,$CE,$1D,$29,$38,$4A,$4A,$4A,$7D,$14,$1E,$85,$FD,$98
        .byte $29,$C0,$0A,$2A,$2A,$A8,$B9,$E2,$1E,$85,$FE,$BD,$CE,$1D,$29,$07
        .byte $F0,$68,$D0,$02,$F0,$92,$A8,$B9,$E5,$1E,$65,$FE,$18,$7D,$17,$1E
        .byte $10,$05,$18,$69,$0C,$E6,$FD,$C9,$0C,$90,$04,$E9,$0C,$C6,$FD,$85
        .byte $FE,$A8,$A5,$FF,$48,$B9,$F9,$1E,$85,$FF,$B9,$ED,$1E,$A4,$FD,$88
        .byte $30,$06,$46,$FF,$6A,$88,$10,$FA,$18,$7D,$1A,$1E,$9D,$20,$1E,$A5
        .byte $FF,$7D,$1D,$1E,$9D,$23,$1E,$68,$85,$FF,$29,$1C,$F0,$B6,$BD,$F9
        .byte $1D,$1D,$FC,$1D,$F0,$16,$BD,$D1,$1D,$DD,$20,$1E,$BD,$D4,$1D,$FD
        .byte $23,$1E,$A9,$FE,$6A,$9D,$F6,$1D,$90,$11,$F0,$61,$9D,$F6,$1D,$BD
        .byte $20,$1E,$9D,$D1,$1D,$BD,$23,$1E,$9D,$D4,$1D,$BD,$F0,$1D,$0A,$D0
        .byte $4C,$BD,$26,$1E,$F0,$17,$BD,$2C,$1E,$9D,$D7,$1D,$A0,$02,$91,$FB
        .byte $91,$03,$BD,$2F,$1E,$9D,$DA,$1D,$C8,$91,$FB,$91,$03,$BD,$32,$1E
        .byte $F0,$0F,$A4,$FD,$18,$79,$05,$1F,$A4,$FE,$18,$79,$0D,$1F,$18,$90
        .byte $08,$BD,$35,$1E,$F0,$17,$BD,$38,$1E,$8D,$E7,$1D,$8D,$16,$D4,$8D
        .byte $16,$DF,$A9,$00,$8D,$E6,$1D,$8D,$15,$D4,$8D,$15,$DF,$A5,$FF,$A8
        .byte $29,$20,$85,$FF,$98,$29,$40,$9D,$F0,$1D,$98,$29,$1C,$4A,$4A,$A8
        .byte $AD,$EB,$1D,$88,$F0,$1C,$AD,$EA,$1D,$D0,$01,$38,$88,$F0,$06,$6A
        .byte $B0,$39,$88,$D0,$FA,$A4,$FF,$85,$FF,$F0,$07,$4A,$B0,$2D,$65,$FF
        .byte $B0,$2C,$9D,$ED,$1D,$BD,$3B,$1E,$0A,$0A,$1D,$3E,$1E,$0A,$1D,$41
        .byte $1E,$0A,$9D,$DD,$1D,$38,$BD,$CE,$1D,$29,$07,$D0,$03,$7E,$F0,$1D
        .byte $BD,$DD,$1D,$69,$00,$9D,$44,$1E,$6C,$D8,$1E,$A9,$10,$2C,$A9,$18
        .byte $8D,$CC,$1D,$60,$98,$48,$A5,$FF,$4A,$B0,$7B,$4A,$4A,$B0,$23,$4A
        .byte $B0,$13,$9D,$2F,$1E,$A0,$03,$91,$FB,$91,$03,$68,$9D,$2C,$1E,$88
        .byte $91,$FB,$91,$03,$60,$4A,$90,$02,$09,$F8,$9D,$1D,$1E,$68,$9D,$1A
        .byte $1E,$60,$4A,$90,$0E,$4A,$68,$B0,$09,$9D,$38,$1E,$8D,$16,$D4,$8D
        .byte $16,$DF,$60,$A8,$F0,$25,$68,$88,$F0,$26,$88,$F0,$27,$88,$F0,$28
        .byte $88,$F0,$35,$88,$F0,$39,$88,$F0,$42,$88,$F0,$43,$88,$F0,$5F,$88
        .byte $F0,$60,$88,$F0,$61,$9D,$E9,$07,$6C,$DA,$1E,$68,$8D,$EA,$1D,$60
        .byte $8D,$EB,$1D,$60,$9D,$F3,$1D,$60,$9D,$53,$1E,$A5,$FD,$9D,$4D,$1E
        .byte $A5,$FE,$9D,$50,$1E,$60,$B0,$58,$8D,$CD,$1D,$20,$D9,$0F,$60,$9D
        .byte $26,$1E,$0A,$90,$01,$88,$98,$9D,$29,$1E,$60,$9D,$35,$1E,$60,$A8
        .byte $D0,$04,$9D,$FF,$1D,$60,$9D,$0E,$1E,$BC,$FF,$1D,$D0,$0F,$9D,$FF
        .byte $1D,$98,$9D,$05,$1E,$9D,$08,$1E,$A9,$01,$9D,$02,$1E,$60,$9D,$11
        .byte $1E,$60,$9D,$32,$1E,$60,$4A,$90,$02,$C8,$18,$48,$29,$07,$79,$1F
        .byte $1F,$9D,$14,$1E,$68,$4A,$4A,$4A,$18,$79,$20,$1F,$9D,$17,$1E,$60
        .byte $4A,$90,$08,$9D,$FC,$1D,$68,$9D,$F9,$1D,$60,$68,$4A,$B0,$60,$4A
        .byte $B0,$30,$4A,$B0,$05,$4A,$A0,$F0,$D0,$06,$0A,$0A,$0A,$0A,$A0,$0F
        .byte $85,$FF,$98,$A0,$05,$B0,$0D,$3D,$E0,$1D,$05,$FF,$9D,$E0,$1D,$91
        .byte $FB,$91,$03,$60,$3D,$E3,$1D,$05,$FF,$9D,$E3,$1D,$C8,$91,$FB,$91
        .byte $03,$60,$4A,$B0,$2C,$4A,$B0,$52,$85,$FF,$BD,$56,$1E,$DD,$1C,$1F
        .byte $F0,$42,$FE,$56,$1E,$A8,$A5,$FD,$99,$59,$1E,$A5,$FE,$99,$65,$1E
        .byte $A4,$FF,$B9,$81,$1E,$F0,$2A,$85,$FE,$B9,$71,$1E,$85,$FD,$60,$B0
        .byte $49,$4A,$B0,$34,$A8,$A5,$FD,$99,$71,$1E,$A5,$FE,$99,$81,$1E,$BD
        .byte $56,$1E,$DD,$1C,$1F,$F0,$0D,$FE,$56,$1E,$A8,$A9,$00,$99,$65,$1E
        .byte $60,$A9,$30,$2C,$A9,$28,$8D,$CC,$1D,$60,$0A,$0A,$0A,$0A,$4D,$E8
        .byte $1D,$29,$F0,$4D,$E8,$1D,$90,$71,$4D,$E9,$1D,$29,$0F,$4D,$E9,$1D
        .byte $8D,$E9,$1D,$8D,$18,$D4,$8D,$18,$DF,$60,$4A,$4A,$B0,$65,$4A,$A8
        .byte $F0,$17,$88,$F0,$30,$88,$F0,$3C,$88,$F0,$3F,$88,$F0,$42,$AD,$E9
        .byte $1D,$29,$7F,$90,$68,$09,$80,$B0,$64,$AC,$E9,$1D,$B0,$07,$C8,$98
        .byte $29,$0F,$D0,$07,$60,$98,$29,$0F,$F0,$0A,$88,$8C,$E9,$1D,$8C,$18
        .byte $D4,$8C,$18,$DF,$60,$BD,$DD,$1E,$49,$FF,$2D,$E8,$1D,$90,$1A,$1D
        .byte $DD,$1E,$B0,$15,$98,$2A,$9D,$3E,$1E,$60,$98,$2A,$9D,$41,$1E,$60
        .byte $AD,$E8,$1D,$29,$F7,$90,$02,$09,$08,$8D,$E8,$1D,$8D,$17,$D4,$8D
        .byte $17,$DF,$60,$4A,$B0,$21,$4A,$B0,$08,$D0,$02,$A9,$08,$9D,$3B,$1E
        .byte $60,$0A,$0A,$0A,$0A,$4D,$E9,$1D,$29,$70,$4D,$E9,$1D,$8D,$E9,$1D
        .byte $8D,$18,$D4,$8D,$18,$DF,$60,$4A,$A8,$D0,$15,$BD,$53,$1E,$F0,$05
        .byte $DE,$53,$1E,$F0,$0A,$BD,$4D,$1E,$85,$FD,$BD,$50,$1E,$85,$FE,$60
        .byte $88,$D0,$20,$BD,$56,$1E,$DD,$1B,$1F,$F0,$12,$DE,$56,$1E,$A8,$88
        .byte $B9,$65,$1E,$F0,$07,$85,$FE,$B9,$59,$1E,$85,$FD,$60,$A9,$20,$8D
        .byte $CC,$1D,$60,$AD,$CC,$1D,$5D,$DD,$1E,$8D,$CC,$1D,$88,$98,$91,$FB
        .byte $91,$03,$C8,$91,$FB,$91,$03,$60,$BD,$EE,$07,$C9,$4D,$D0,$05,$68
        .byte $68,$4C,$A2,$20,$BD,$44,$1E,$18,$4A,$B0,$36,$BD,$44,$1E,$A0,$04
        .byte $91,$FB,$91,$03,$BD,$73,$26,$C9,$80,$F0,$54,$60,$A9,$00,$9D,$73
        .byte $26,$BD,$70,$26,$CD,$34,$03,$F0,$0C,$AD,$34,$03,$9D,$70,$26,$A9
        .byte $D4,$9D,$76,$26,$60,$A9,$D4,$9D,$70,$26,$AD,$34,$03,$9D,$76,$26
        .byte $60,$A4,$FB,$84,$05,$BD,$70,$26,$85,$06,$BD,$44,$1E,$A0,$04,$91
        .byte $05,$BD,$76,$26,$85,$06,$BD,$44,$1E,$4A,$0A,$91,$05,$A9,$80,$9D
        .byte $73,$26,$60,$D4,$D4,$D4,$00,$00,$00,$DF,$DF,$DF,$01,$01,$01,$BD
        .byte $79,$26,$A8,$88,$C0,$00,$F0,$0F,$C0,$FF,$D0,$01,$C8,$98,$9D,$79
        .byte $26,$A9,$00,$9D,$73,$26,$60,$BD,$F2,$07,$9D,$79,$26,$4C,$29,$26
        .byte $2D,$2D,$2D,$00,$00,$00,$A5,$02,$C9,$63,$D0,$01,$60,$C9,$7B,$D0
        .byte $0A,$BD,$EE,$07,$C9,$4D,$F0,$03,$4C,$4E,$27,$BD,$44,$1E,$18,$4A
        .byte $B0,$03,$4C,$04,$27,$18,$BD,$9D,$26,$C9,$00,$D0,$03,$4C,$03,$27
        .byte $A8,$BD,$A0,$26,$C9,$00,$F0,$03,$88,$88,$88,$A9,$01,$9D,$A0,$26
        .byte $98,$9D,$9D,$26,$E0,$02,$D0,$09,$A9,$3C,$99,$82,$3F,$99,$42,$3F
        .byte $60,$E0,$01,$D0,$09,$A9,$28,$99,$81,$3F,$99,$41,$3F,$60,$A9,$14
        .byte $99,$80,$3F,$99,$40,$3F,$60,$BD,$9D,$26,$C9,$2D,$F0,$F8,$A8,$BD
        .byte $A0,$26,$C9,$01,$F0,$03,$C8,$C8,$C8,$A9,$00,$9D,$A0,$26,$98,$9D
        .byte $9D,$26,$E0,$02,$D0,$09,$A9,$00,$99,$82,$3F,$99,$42,$3F,$60,$E0
        .byte $01,$D0,$09,$A9,$00,$99,$81,$3F,$99,$41,$3F,$60,$A9,$00,$99,$80
        .byte $3F,$99,$40,$3F,$60,$2D,$2D,$2D,$2D,$2D,$2D,$00,$00,$00,$00,$00
        .byte $00,$BD,$44,$1E,$18,$4A,$B0,$03,$4C,$63,$28,$18,$BD,$70,$26,$C9
        .byte $D4,$F0,$03,$4C,$E3,$27,$BD,$42,$27,$C9,$00,$D0,$36,$BD,$45,$27
        .byte $C9,$2D,$D0,$01,$60,$A8,$BD,$4B,$27,$C9,$01,$F0,$03,$C8,$C8,$C8
        .byte $A9,$00,$9D,$4B,$27,$98,$9D,$45,$27,$E0,$02,$D0,$06,$A9,$00,$99
        .byte $42,$3F,$60,$E0,$01,$D0,$06,$A9,$00,$99,$41,$3F,$60,$A9,$00,$99
        .byte $40,$3F,$60,$A8,$BD,$48,$27,$C9,$00,$F0,$03,$88,$88,$88,$A9,$01
        .byte $9D,$48,$27,$98,$9D,$42,$27,$E0,$02,$D0,$0C,$A9,$3C,$99,$82,$3F
        .byte $A5,$02,$C9,$63,$D0,$1D,$60,$E0,$01,$D0,$0C,$A9,$28,$99,$81,$3F
        .byte $A5,$02,$C9,$63,$D0,$0D,$60,$A9,$14,$99,$80,$3F,$A5,$02,$C9,$63
        .byte $D0,$01,$60,$4C,$6A,$27,$BD,$45,$27,$C9,$00,$D0,$36,$BD,$42,$27
        .byte $C9,$2D,$D0,$01,$60,$A8,$BD,$48,$27,$C9,$01,$F0,$03,$C8,$C8,$C8
        .byte $A9,$00,$9D,$48,$27,$98,$9D,$42,$27,$E0,$02,$D0,$06,$A9,$00,$99
        .byte $82,$3F,$60,$E0,$01,$D0,$06,$A9,$00,$99,$81,$3F,$60,$A9,$00,$99
        .byte $80,$3F,$60,$A8,$BD,$4B,$27,$C9,$00,$F0,$03,$88,$88,$88,$A9,$01
        .byte $9D,$4B,$27,$98,$9D,$45,$27,$E0,$02,$D0,$0C,$A9,$3C,$99,$42,$3F
        .byte $A5,$02,$C9,$63,$D0,$1D,$60,$E0,$01,$D0,$0C,$A9,$28,$99,$41,$3F
        .byte $A5,$02,$C9,$63,$D0,$0D,$60,$A9,$14,$99,$40,$3F,$A5,$02,$C9,$63
        .byte $D0,$01,$60,$4C,$EA,$27,$20,$6A,$27,$20,$EA,$27,$60
        lda #$01             // $286A  A9 01
        sta $d019            // $286C  8D 19 D0  VIC irqflag
        lda $d012            // $286F  AD 12 D0  VIC raster
        bpl $2895            // $2872  10 21
        lda #$26             // $2874  A9 26
        sta $d012            // $2876  8D 12 D0  VIC raster
        lda #$c7             // $2879  A9 C7
        sta $dd00            // $287B  8D 00 DD  CIA2 PA vicbank
        lda #$17             // $287E  A9 17
        sta $d018            // $2880  8D 18 D0  VIC ptrs
        lda #$1b             // $2883  A9 1B
        sta $d011            // $2885  8D 11 D0  VIC ctrl1
        lda #$c8             // $2888  A9 C8
        sta $d016            // $288A  8D 16 D0  VIC ctrl2
        lda #$00             // $288D  A9 00
        sta $d021            // $288F  8D 21 D0  background
        jmp $28b5            // $2892  4C B5 28
        lda #$e9             // $2895  A9 E9
        sta $d012            // $2897  8D 12 D0  VIC raster
        lda $28c2            // $289A  AD C2 28
        sta $d021            // $289D  8D 21 D0  background
        lda #$c6             // $28A0  A9 C6
        sta $dd00            // $28A2  8D 00 DD  CIA2 PA vicbank
        lda #$78             // $28A5  A9 78
        sta $d018            // $28A7  8D 18 D0  VIC ptrs
        lda #$3b             // $28AA  A9 3B
        sta $d011            // $28AC  8D 11 D0  VIC ctrl1
        lda $4f7f            // $28AF  AD 7F 4F
        sta $d016            // $28B2  8D 16 D0  VIC ctrl2
        lda $dc0d            // $28B5  AD 0D DC  CIA1 icr
        and #$01             // $28B8  29 01
        beq $28bf            // $28BA  F0 03
        jmp $ea31            // $28BC  4C 31 EA
        jmp $febc            // $28BF  4C BC FE
        // data $28C2-$2A18 (343 bytes)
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
        .byte $00,$4C,$60,$2B,$4C,$19,$2E,$F3,$2A,$00,$00,$D3,$29,$D3,$29,$D3
        .byte $29,$60,$01,$02,$04,$00,$07,$0E,$01,$00,$FF,$00,$02,$04,$05,$07
        .byte $09,$0B,$1E,$18,$8B,$7E,$FA,$06,$AC,$F3,$E6,$8F,$F8,$2E,$86,$8E
        .byte $96,$9F,$A8,$B3,$BD,$C8,$D4,$E1,$EE,$FD,$8C,$78,$64,$50,$3C,$28
        .byte $14,$00,$00,$02,$03,$05,$07,$08,$0A,$0C,$0D,$0F,$11,$12,$00,$E0
        .byte $00,$04,$08,$0C,$F9,$00,$F5
        sei                  // $2A19  78
        ldx #$02             // $2A1A  A2 02
        lda $0313,x          // $2A1C  BD 13 03
        sta $29ca,x          // $2A1F  9D CA 29
        lda $29c8,x          // $2A22  BD C8 29
        sta $0313,x          // $2A25  9D 13 03
        dex                  // $2A28  CA
        bne $2a1c            // $2A29  D0 F1
        stx $28c3            // $2A2B  8E C3 28
        cli                  // $2A2E  58
        rts                  // $2A2F  60
        lda #$00             // $2A30  A9 00
        sta $28c3            // $2A32  8D C3 28
        stx $6a              // $2A35  86 6A
        sty $6b              // $2A37  84 6B
        ldy #$c4             // $2A39  A0 C4
        sta $28c3,y          // $2A3B  99 C3 28
        dey                  // $2A3E  88
        bne $2a3b            // $2A3F  D0 FA
        sta $d417            // $2A41  8D 17 D4
        sta $d415            // $2A44  8D 15 D4
        sta $d416            // $2A47  8D 16 D4
        lda #$08             // $2A4A  A9 08
        sta $28e0            // $2A4C  8D E0 28
        sta $d418            // $2A4F  8D 18 D4  SID vol
        lda #$90             // $2A52  A9 90
        sta $28e1            // $2A54  8D E1 28
        lda #$0c             // $2A57  A9 0C
        sta $28e2            // $2A59  8D E2 28
        lda $0337            // $2A5C  AD 37 03
        sta $6d              // $2A5F  85 6D
        ldx #$02             // $2A61  A2 02
        lda #$01             // $2A63  A9 01
        sta $28e4,x          // $2A65  9D E4 28
        lda #$04             // $2A68  A9 04
        sta $28ea,x          // $2A6A  9D EA 28
        lda #$04             // $2A6D  A9 04
        sta $2932,x          // $2A6F  9D 32 29
        lda $2a12,x          // $2A72  BD 12 2A
        sta $294d,x          // $2A75  9D 4D 29
        lda $29d7,x          // $2A78  BD D7 29
        sta $6c              // $2A7B  85 6C
        lda #$00             // $2A7D  A9 00
        ldy #$02             // $2A7F  A0 02
        sta ($6c),y          // $2A81  91 6C
        lda #$08             // $2A83  A9 08
        sta $28d1,x          // $2A85  9D D1 28
        sta $2926,x          // $2A88  9D 26 29
        iny                  // $2A8B  C8
        sta ($6c),y          // $2A8C  91 6C
        iny                  // $2A8E  C8
        sta ($6c),y          // $2A8F  91 6C
        lda #$40             // $2A91  A9 40
        sta $28d4,x          // $2A93  9D D4 28
        sta ($6c),y          // $2A96  91 6C
        lda #$20             // $2A98  A9 20
        sta $28d7,x          // $2A9A  9D D7 28
        iny                  // $2A9D  C8
        sta ($6c),y          // $2A9E  91 6C
        lda #$f5             // $2AA0  A9 F5
        sta $28da,x          // $2AA2  9D DA 28
        iny                  // $2AA5  C8
        sta ($6c),y          // $2AA6  91 6C
        dex                  // $2AA8  CA
        bpl $2a63            // $2AA9  10 B8
        lda $6a              // $2AAB  A5 6A
        clc                  // $2AAD  18
        adc #$06             // $2AAE  69 06
        sta $6c              // $2AB0  85 6C
        lda #$00             // $2AB2  A9 00
        tax                  // $2AB4  AA
        tay                  // $2AB5  A8
        adc $6b              // $2AB6  65 6B
        sta $6d              // $2AB8  85 6D
        sta $2941,x          // $2ABA  9D 41 29
        sta $2947,x          // $2ABD  9D 47 29
        lda $6c              // $2AC0  A5 6C
        sta $293e,x          // $2AC2  9D 3E 29
        sta $2944,x          // $2AC5  9D 44 29
        clc                  // $2AC8  18
        adc ($6a),y          // $2AC9  71 6A
        sta $6c              // $2ACB  85 6C
        lda $6d              // $2ACD  A5 6D
        iny                  // $2ACF  C8
        adc ($6a),y          // $2AD0  71 6A
        iny                  // $2AD2  C8
        inx                  // $2AD3  E8
        cpx #$03             // $2AD4  E0 03
        bne $2ab8            // $2AD6  D0 E0
        ldx $6c              // $2AD8  A6 6C
        tay                  // $2ADA  A8
        rts                  // $2ADB  60
        sei                  // $2ADC  78
        lda #$31             // $2ADD  A9 31
        sta $0314            // $2ADF  8D 14 03  IRQ vector
        lda #$ea             // $2AE2  A9 EA
        sta $0315            // $2AE4  8D 15 03
        lda #$00             // $2AE7  A9 00
        sta $d01a            // $2AE9  8D 1A D0  VIC irqmask
        lda #$81             // $2AEC  A9 81
        sta $dc0d            // $2AEE  8D 0D DC  CIA1 icr
        cli                  // $2AF1  58
        rts                  // $2AF2  60
        // data $2AF3-$30AA (1464 bytes)
        .byte $AD,$0D,$DC,$AD,$C3,$28,$30,$5A,$09,$80,$A8,$29,$07,$F0,$58,$D8
        .byte $8C,$C3,$28,$AD,$37,$03,$85,$6B,$A2,$00,$AD,$C3,$28,$3D,$D4,$29
        .byte $F0,$0D,$8E,$E3,$28,$20,$C3,$29,$AD,$C3,$28,$29,$78,$D0,$35,$E8
        .byte $E0,$03,$D0,$E6,$CA,$AD,$C3,$28,$3D,$D4,$29,$F0,$19,$BD,$D7,$29
        .byte $85,$6A,$BD,$C8,$28,$A0,$00,$91,$6A,$BD,$CB,$28,$C8,$91,$6A,$BD
        .byte $3B,$29,$A0,$04,$91,$6A,$20,$6F,$30,$CA,$10,$D9,$AD,$C3,$28,$29
        .byte $7F,$2C,$A9,$08,$8D,$C3,$28,$6C,$CB,$29,$6C,$CD,$29,$BD,$D7,$29
        .byte $85,$6A,$DE,$E4,$28,$F0,$4F,$BD,$E7,$28,$30,$EE,$D0,$0E,$BD,$EA
        .byte $28,$DD,$E4,$28,$90,$06,$BD,$D4,$28,$9D,$3B,$29,$BD,$ED,$28,$F0
        .byte $56,$0A,$BD,$C8,$28,$B0,$31,$7D,$F0,$28,$9D,$C8,$28,$A8,$BD,$CB
        .byte $28,$7D,$F3,$28,$9D,$CB,$28,$48,$98,$DD,$17,$29,$68,$FD,$1A,$29
        .byte $90,$33,$BD,$17,$29,$9D,$C8,$28,$BD,$1A,$29,$9D,$CB,$28,$A9,$00
        .byte $9D,$ED,$28,$18,$90,$1F,$F0,$75,$FD,$F0,$28,$9D,$C8,$28,$BD,$CB
        .byte $28,$FD,$F3,$28,$9D,$CB,$28,$BD,$17,$29,$DD,$C8,$28,$BD,$1A,$29
        .byte $FD,$CB,$28,$B0,$CD,$90,$65,$BD,$F6,$28,$F0,$60,$A0,$00,$DE,$F9
        .byte $28,$D0,$31,$BD,$FC,$28,$1D,$FF,$28,$D0,$1B,$BD,$08,$29,$9D,$02
        .byte $29,$9D,$F9,$28,$BD,$F6,$28,$0A,$BD,$05,$29,$90,$04,$49,$FF,$69
        .byte $00,$9D,$F6,$28,$D0,$10,$BD,$02,$29,$9D,$F9,$28,$98,$38,$FD,$F6
        .byte $28,$9D,$F6,$28,$C9,$00,$10,$01,$88,$18,$7D,$FC,$28,$9D,$FC,$28
        .byte $48,$98,$7D,$FF,$28,$9D,$FF,$28,$A8,$68,$18,$90,$02,$F0,$55,$7D
        .byte $17,$29,$9D,$C8,$28,$98,$7D,$1A,$29,$9D,$CB,$28,$BD,$1D,$29,$F0
        .byte $17,$18,$7D,$CE,$28,$9D,$CE,$28,$A0,$02,$91,$6A,$BD,$20,$29,$7D
        .byte $D1,$28,$9D,$D1,$28,$C8,$91,$6A,$A0,$00,$BD,$2C,$29,$F0,$22,$10
        .byte $01,$C8,$18,$6D,$DD,$28,$48,$29,$07,$8D,$DD,$28,$8D,$15,$D4,$68
        .byte $6A,$4A,$4A,$18,$79,$10,$2A,$18,$6D,$DE,$28,$8D,$DE,$28,$8D,$16
        .byte $D4,$6C,$CD,$29,$BD,$3E,$29,$85,$6C,$BD,$41,$29,$85,$6D,$D0,$06
        .byte $6C,$CF,$29,$20,$C6,$29,$AD,$C3,$28,$3D,$D4,$29,$F0,$F2,$A0,$00
        .byte $B1,$6C,$85,$6E,$C8,$B1,$6C,$A8,$A5,$6C,$18,$69,$02,$85,$6C,$9D
        .byte $3E,$29,$A5,$6D,$69,$00,$85,$6D,$9D,$41,$29,$A5,$6E,$29,$03,$D0
        .byte $D2,$BD,$17,$29,$9D,$C8,$28,$BD,$1A,$29,$9D,$CB,$28,$98,$9D,$C5
        .byte $28,$29,$38,$4A,$4A,$4A,$7D,$0B,$29,$85,$6C,$98,$29,$C0,$0A,$2A
        .byte $2A,$A8,$B9,$D9,$29,$85,$6D,$BD,$C5,$28,$29,$07,$F0,$68,$D0,$02
        .byte $F0,$92,$A8,$B9,$DC,$29,$65,$6D,$18,$7D,$0E,$29,$10,$05,$18,$69
        .byte $0C,$E6,$6C,$C9,$0C,$90,$04,$E9,$0C,$C6,$6C,$85,$6D,$A8,$A5,$6E
        .byte $48,$B9,$F0,$29,$85,$6E,$B9,$E4,$29,$A4,$6C,$88,$30,$06,$46,$6E
        .byte $6A,$88,$10,$FA,$18,$7D,$11,$29,$9D,$17,$29,$A5,$6E,$7D,$14,$29
        .byte $9D,$1A,$29,$68,$85,$6E,$29,$1C,$F0,$B6,$BD,$F0,$28,$1D,$F3,$28
        .byte $F0,$16,$BD,$C8,$28,$DD,$17,$29,$BD,$CB,$28,$FD,$1A,$29,$A9,$FE
        .byte $6A,$9D,$ED,$28,$90,$11,$F0,$57,$9D,$ED,$28,$BD,$17,$29,$9D,$C8
        .byte $28,$BD,$1A,$29,$9D,$CB,$28,$BD,$E7,$28,$0A,$D0,$42,$BD,$1D,$29
        .byte $F0,$13,$BD,$23,$29,$9D,$CE,$28,$A0,$02,$91,$6A,$BD,$26,$29,$9D
        .byte $D1,$28,$C8,$91,$6A,$BD,$29,$29,$F0,$0F,$A4,$6C,$18,$79,$FC,$29
        .byte $A4,$6D,$18,$79,$04,$2A,$18,$90,$08,$BD,$2C,$29,$F0,$11,$BD,$2F
        .byte $29,$8D,$DE,$28,$8D,$16,$D4,$A9,$00,$8D,$DD,$28,$8D,$15,$D4,$A5
        .byte $6E,$A8,$29,$20,$85,$6E,$98,$29,$40,$9D,$E7,$28,$98,$29,$1C,$4A
        .byte $4A,$A8,$AD,$E2,$28,$88,$F0,$1C,$AD,$E1,$28,$D0,$01,$38,$88,$F0
        .byte $06,$6A,$B0,$39,$88,$D0,$FA,$A4,$6E,$85,$6E,$F0,$07,$4A,$B0,$2D
        .byte $65,$6E,$B0,$2C,$9D,$E4,$28,$BD,$32,$29,$0A,$0A,$1D,$35,$29,$0A
        .byte $1D,$38,$29,$0A,$9D,$D4,$28,$38,$BD,$C5,$28,$29,$07,$D0,$03,$7E
        .byte $E7,$28,$BD,$D4,$28,$69,$00,$9D,$3B,$29,$6C,$CF,$29,$A9,$10,$2C
        .byte $A9,$18,$8D,$C3,$28,$60,$98,$48,$A5,$6E,$4A,$B0,$74,$4A,$4A,$B0
        .byte $1F,$4A,$B0,$0F,$9D,$26,$29,$A0,$03,$91,$6A,$68,$9D,$23,$29,$88
        .byte $91,$6A,$60,$4A,$90,$02,$09,$F8,$9D,$14,$29,$68,$9D,$11,$29,$60
        .byte $4A,$90,$0B,$4A,$68,$B0,$06,$9D,$2F,$29,$8D,$16,$D4,$60,$A8,$F0
        .byte $25,$68,$88,$F0,$26,$88,$F0,$27,$88,$F0,$28,$88,$F0,$35,$88,$F0
        .byte $36,$88,$F0,$3F,$88,$F0,$40,$88,$F0,$5C,$88,$F0,$5D,$88,$F0,$5E
        .byte $9D,$39,$03,$6C,$D1,$29,$68,$8D,$E1,$28,$60,$8D,$E2,$28,$60,$9D
        .byte $EA,$28,$60,$9D,$4A,$29,$A5,$6C,$9D,$44,$29,$A5,$6D,$9D,$47,$29
        .byte $60,$B0,$55,$8D,$C4,$28,$60,$9D,$1D,$29,$0A,$90,$01,$88,$98,$9D
        .byte $20,$29,$60,$9D,$2C,$29,$60,$A8,$D0,$04,$9D,$F6,$28,$60,$9D,$05
        .byte $29,$BC,$F6,$28,$D0,$0F,$9D,$F6,$28,$98,$9D,$FC,$28,$9D,$FF,$28
        .byte $A9,$01,$9D,$F9,$28,$60,$9D,$08,$29,$60,$9D,$29,$29,$60,$4A,$90
        .byte $02,$C8,$18,$48,$29,$07,$79,$16,$2A,$9D,$0B,$29,$68,$4A,$4A,$4A
        .byte $18,$79,$17,$2A,$9D,$0E,$29,$60,$4A,$90,$08,$9D,$F3,$28,$68,$9D
        .byte $F0,$28,$60,$68,$4A,$B0,$5C,$4A,$B0,$2C,$4A,$B0,$05,$4A,$A0,$F0
        .byte $D0,$06,$0A,$0A,$0A,$0A,$A0,$0F,$85,$6E,$98,$A0,$05,$B0,$0B,$3D
        .byte $D7,$28,$05,$6E,$9D,$D7,$28,$91,$6A,$60,$3D,$DA,$28,$05,$6E,$9D
        .byte $DA,$28,$C8,$91,$6A,$60,$4A,$B0,$2C,$4A,$B0,$52,$85,$6E,$BD,$4D
        .byte $29,$DD,$13,$2A,$F0,$42,$FE,$4D,$29,$A8,$A5,$6C,$99,$50,$29,$A5
        .byte $6D,$99,$5C,$29,$A4,$6E,$B9,$78,$29,$F0,$2A,$85,$6D,$B9,$68,$29
        .byte $85,$6C,$60,$B0,$46,$4A,$B0,$34,$A8,$A5,$6C,$99,$68,$29,$A5,$6D
        .byte $99,$78,$29,$BD,$4D,$29,$DD,$13,$2A,$F0,$0D,$FE,$4D,$29,$A8,$A9
        .byte $00,$99,$5C,$29,$60,$A9,$30,$2C,$A9,$28,$8D,$C3,$28,$60,$0A,$0A
        .byte $0A,$0A,$4D,$DF,$28,$29,$F0,$4D,$DF,$28,$90,$6B,$4D,$E0,$28,$29
        .byte $0F,$4D,$E0,$28,$8D,$E0,$28,$8D,$18,$D4,$60,$4A,$4A,$B0,$5F,$4A
        .byte $A8,$F0,$17,$88,$F0,$2D,$88,$F0,$39,$88,$F0,$3C,$88,$F0,$3F,$AD
        .byte $E0,$28,$29,$7F,$90,$62,$09,$80,$B0,$5E,$AC,$E0,$28,$B0,$07,$C8
        .byte $98,$29,$0F,$D0,$07,$60,$98,$29,$0F,$F0,$07,$88,$8C,$E0,$28,$8C
        .byte $18,$D4,$60,$BD,$D4,$29,$49,$FF,$2D,$DF,$28,$90,$1A,$1D,$D4,$29
        .byte $B0,$15,$98,$2A,$9D,$35,$29,$60,$98,$2A,$9D,$38,$29,$60,$AD,$DF
        .byte $28,$29,$F7,$90,$02,$09,$08,$8D,$DF,$28,$8D,$17,$D4,$60,$4A,$B0
        .byte $1E,$4A,$B0,$08,$D0,$02,$A9,$08,$9D,$32,$29,$60,$0A,$0A,$0A,$0A
        .byte $4D,$E0,$28,$29,$70,$4D,$E0,$28,$8D,$E0,$28,$8D,$18,$D4,$60,$4A
        .byte $A8,$D0,$15,$BD,$4A,$29,$F0,$05,$DE,$4A,$29,$F0,$0A,$BD,$44,$29
        .byte $85,$6C,$BD,$47,$29,$85,$6D,$60,$88,$D0,$20,$BD,$4D,$29,$DD,$12
        .byte $2A,$F0,$12,$DE,$4D,$29,$A8,$88,$B9,$5C,$29,$F0,$07,$85,$6D,$B9
        .byte $50,$29,$85,$6C,$60,$A9,$20,$8D,$C3,$28,$60,$AD,$C3,$28,$5D,$D4
        .byte $29,$8D,$C3,$28,$88,$98,$91,$6A,$C8,$91,$6A,$60,$AD,$52,$09,$C9
        .byte $00,$F0,$08,$AD,$60,$0C,$C9,$80,$F0,$01,$60,$BD,$44,$1E,$18,$4A
        .byte $B0,$06,$20,$EA,$27,$4C,$95,$30,$BD,$42,$27,$C9,$00,$F0,$03,$20
        .byte $A0,$27,$BD,$3B,$29,$18,$4A,$B0,$04,$20,$6A,$27,$60,$BD,$45,$27
        .byte $C9,$00,$F0,$03,$20,$20,$28,$60
        lda #$00             // $30AB  A9 00
        sta $d021            // $30AD  8D 21 D0  background
        sta $d020            // $30B0  8D 20 D0  border
        lda #$93             // $30B3  A9 93
        jsr $ffd2            // $30B5  20 D2 FF  CHROUT
        lda #$cf             // $30B8  A9 CF
        sta $0337            // $30BA  8D 37 03
        sta $0334            // $30BD  8D 34 03
        sta $0811            // $30C0  8D 11 08
        ldy #$00             // $30C3  A0 00
        lda #$00             // $30C5  A9 00
        sta $cc00,y          // $30C7  99 00 CC
        lda #$31             // $30CA  A9 31
        sta $cd00,y          // $30CC  99 00 CD
        lda #$4d             // $30CF  A9 4D
        sta $ce00,y          // $30D1  99 00 CE
        iny                  // $30D4  C8
        cpy #$9b             // $30D5  C0 9B
        bne $30c5            // $30D7  D0 EC
        lda #$00             // $30D9  A9 00
        sta $07f7            // $30DB  8D F7 07
        lda #$20             // $30DE  A9 20
        sta $ea00            // $30E0  8D 00 EA
        lda #$00             // $30E3  A9 00
        sta $ea01            // $30E5  8D 01 EA
        lda #$01             // $30E8  A9 01
        sta $08d6            // $30EA  8D D6 08
        lda #$20             // $30ED  A9 20
        sta $0880            // $30EF  8D 80 08
        lda #$00             // $30F2  A9 00
        sta $0881            // $30F4  8D 81 08
        lda #$01             // $30F7  A9 01
        sta $081a            // $30F9  8D 1A 08
        jsr $379d            // $30FC  20 9D 37
        lda $081a            // $30FF  AD 1A 08
        cmp #$9b             // $3102  C9 9B
        bne $30fc            // $3104  D0 F6
        lda #$01             // $3106  A9 01
        sta $08ee            // $3108  8D EE 08
        jsr $3817            // $310B  20 17 38
        lda $08ee            // $310E  AD EE 08
        cmp #$9b             // $3111  C9 9B
        beq $311d            // $3113  F0 08
        tay                  // $3115  A8
        iny                  // $3116  C8
        sty $08ee            // $3117  8C EE 08
        jmp $310b            // $311A  4C 0B 31
        lda #$8e             // $311D  A9 8E
        jsr $ffd2            // $311F  20 D2 FF  CHROUT
        lda #$08             // $3122  A9 08
        jsr $ffd2            // $3124  20 D2 FF  CHROUT
        lda #$01             // $3127  A9 01
        sta $0813            // $3129  8D 13 08
        lda #$12             // $312C  A9 12
        sta $5092            // $312E  8D 92 50
        lda #$31             // $3131  A9 31
        sta $5093            // $3133  8D 93 50
        lda #$92             // $3136  A9 92
        sta $5094            // $3138  8D 94 50
        lda #$32             // $313B  A9 32
        sta $50bd            // $313D  8D BD 50
        lda #$33             // $3140  A9 33
        sta $50e7            // $3142  8D E7 50
        lda #$05             // $3145  A9 05
        sta $50bc            // $3147  8D BC 50
        sta $50be            // $314A  8D BE 50
        sta $50e6            // $314D  8D E6 50
        sta $50e8            // $3150  8D E8 50
        lda #$01             // $3153  A9 01
        sta $0814            // $3155  8D 14 08
        jmp $31e7            // $3158  4C E7 31
        lda #$00             // $315B  A9 00
        sta $0816            // $315D  8D 16 08
        lda #$0f             // $3160  A9 0F
        ldx #$08             // $3162  A2 08
        ldy #$0f             // $3164  A0 0F
        jsr $ffba            // $3166  20 BA FF  SETLFS
        lda #$00             // $3169  A9 00
        jsr $ffbd            // $316B  20 BD FF  SETNAM
        jsr $ffc0            // $316E  20 C0 FF  OPEN
        lda #$08             // $3171  A9 08
        tax                  // $3173  AA
        tay                  // $3174  A8
        jsr $ffba            // $3175  20 BA FF  SETLFS
        lda #$16             // $3178  A9 16
        ldx #$bf             // $317A  A2 BF
        ldy #$08             // $317C  A0 08
        jsr $ffbd            // $317E  20 BD FF  SETNAM
        jsr $ffc0            // $3181  20 C0 FF  OPEN
        ldx #$0f             // $3184  A2 0F
        jsr $ffc6            // $3186  20 C6 FF  CHKIN
        jsr $ffe4            // $3189  20 E4 FF  GETIN
        cmp #$30             // $318C  C9 30
        beq $31a1            // $318E  F0 11
        ldy #$00             // $3190  A0 00
        jsr $ffe4            // $3192  20 E4 FF  GETIN
        iny                  // $3195  C8
        bne $3192            // $3196  D0 FA
        lda #$0f             // $3198  A9 0F
        jsr $ffc3            // $319A  20 C3 FF  CLOSE
        jsr $ffe7            // $319D  20 E7 FF
        rts                  // $31A0  60
        lda #$0f             // $31A1  A9 0F
        jsr $ffc3            // $31A3  20 C3 FF  CLOSE
        jsr $ffe7            // $31A6  20 E7 FF
        lda #$08             // $31A9  A9 08
        tax                  // $31AB  AA
        tay                  // $31AC  A8
        jsr $ffba            // $31AD  20 BA FF  SETLFS
        lda #$16             // $31B0  A9 16
        ldx #$bf             // $31B2  A2 BF
        ldy #$08             // $31B4  A0 08
        jsr $ffbd            // $31B6  20 BD FF  SETNAM
        jsr $ffc0            // $31B9  20 C0 FF  OPEN
        ldx #$08             // $31BC  A2 08
        jsr $ffc6            // $31BE  20 C6 FF  CHKIN
        jsr $ffe4            // $31C1  20 E4 FF  GETIN
        sta $02              // $31C4  85 02
        sta $0817            // $31C6  8D 17 08
        jsr $ffe4            // $31C9  20 E4 FF  GETIN
        sta $07f7            // $31CC  8D F7 07
        jsr $ffe4            // $31CF  20 E4 FF  GETIN
        sta $0334            // $31D2  8D 34 03
        sta $0811            // $31D5  8D 11 08
        jsr $ffe4            // $31D8  20 E4 FF  GETIN
        sta $0818            // $31DB  8D 18 08
        lda #$08             // $31DE  A9 08
        jsr $ffc3            // $31E0  20 C3 FF  CLOSE
        jsr $ffe7            // $31E3  20 E7 FF
        rts                  // $31E6  60
        ldy #$00             // $31E7  A0 00
        lda #$00             // $31E9  A9 00
        sta $d000,y          // $31EB  99 00 D0
        iny                  // $31EE  C8
        cpy #$0a             // $31EF  C0 0A
        bne $31eb            // $31F1  D0 F8
        lda #$05             // $31F3  A9 05
        sta $0819            // $31F5  8D 19 08
        lda #$f8             // $31F8  A9 F8
        sta $d010            // $31FA  8D 10 D0
        lda #$07             // $31FD  A9 07
        sta $d017            // $31FF  8D 17 D0
        lda #$03             // $3202  A9 03
        sta $d027            // $3204  8D 27 D0
        lda #$0a             // $3207  A9 0A
        sta $d028            // $3209  8D 28 D0
        lda #$05             // $320C  A9 05
        sta $d029            // $320E  8D 29 D0
        ldy #$00             // $3211  A0 00
        lda #$00             // $3213  A9 00
        sta $d02a,y          // $3215  99 2A D0
        iny                  // $3218  C8
        cpy #$05             // $3219  C0 05
        bne $3215            // $321B  D0 F8
        lda #$f2             // $321D  A9 F2
        sta $07fb            // $321F  8D FB 07
        lda #$ea             // $3222  A9 EA
        sta $07fc            // $3224  8D FC 07
        lda #$fc             // $3227  A9 FC
        sta $07fd            // $3229  8D FD 07
        lda #$fd             // $322C  A9 FD
        sta $07fe            // $322E  8D FE 07
        lda #$fe             // $3231  A9 FE
        sta $07ff            // $3233  8D FF 07
        jsr $323c            // $3236  20 3C 32
        jmp $430e            // $3239  4C 0E 43
        lda #$00             // $323C  A9 00
        sta $d020            // $323E  8D 20 D0  border
        sta $d021            // $3241  8D 21 D0  background
        lda #$0b             // $3244  A9 0B
        sta $d011            // $3246  8D 11 D0  VIC ctrl1
        ldx #$e2             // $3249  A2 E2
        ldy #$32             // $324B  A0 32
        jsr $32ca            // $324D  20 CA 32
        lda #$1b             // $3250  A9 1B
        sta $d011            // $3252  8D 11 D0  VIC ctrl1
        lda $0812            // $3255  AD 12 08
        cmp #$00             // $3258  C9 00
        bne $326d            // $325A  D0 11
        ldx #$4f             // $325C  A2 4F
        ldy #$35             // $325E  A0 35
        jsr $32ca            // $3260  20 CA 32
        jsr $ffe4            // $3263  20 E4 FF  GETIN
        cmp #$0d             // $3266  C9 0D
        bne $3263            // $3268  D0 F9
        jsr $315b            // $326A  20 5B 31
        ldx #$8c             // $326D  A2 8C
        ldy #$35             // $326F  A0 35
        jsr $32ca            // $3271  20 CA 32
        jsr $368e            // $3274  20 8E 36
        lda $081a            // $3277  AD 1A 08
        cmp #$0a             // $327A  C9 0A
        bne $328f            // $327C  D0 11
        ldx #$dd             // $327E  A2 DD
        ldy #$35             // $3280  A0 35
        jsr $32ca            // $3282  20 CA 32
        jsr $ffe4            // $3285  20 E4 FF  GETIN
        cmp #$0d             // $3288  C9 0D
        bne $3285            // $328A  D0 F9
        jmp $323c            // $328C  4C 3C 32
        lda #$05             // $328F  A9 05
        sta $0819            // $3291  8D 19 08
        lda #$80             // $3294  A9 80
        sta $0812            // $3296  8D 12 08
        ldx #$05             // $3299  A2 05
        jsr $3858            // $329B  20 58 38
        ldy #$00             // $329E  A0 00
        lda $08d9,y          // $32A0  B9 D9 08
        sta $0880,y          // $32A3  99 80 08
        iny                  // $32A6  C8
        cmp #$00             // $32A7  C9 00
        bne $32a0            // $32A9  D0 F5
        dey                  // $32AB  88
        lda #$2e             // $32AC  A9 2E
        sta $0880,y          // $32AE  99 80 08
        iny                  // $32B1  C8
        lda #$4d             // $32B2  A9 4D
        sta $0880,y          // $32B4  99 80 08
        iny                  // $32B7  C8
        lda #$55             // $32B8  A9 55
        sta $0880,y          // $32BA  99 80 08
        iny                  // $32BD  C8
        lda #$53             // $32BE  A9 53
        sta $0880,y          // $32C0  99 80 08
        iny                  // $32C3  C8
        lda #$00             // $32C4  A9 00
        sta $0880,y          // $32C6  99 80 08
        rts                  // $32C9  60
        stx $61              // $32CA  86 61
        sty $62              // $32CC  84 62
        ldy #$00             // $32CE  A0 00
        lda ($61),y          // $32D0  B1 61
        cmp #$00             // $32D2  C9 00
        bne $32d7            // $32D4  D0 01
        rts                  // $32D6  60
        jsr $ffd2            // $32D7  20 D2 FF  CHROUT
        iny                  // $32DA  C8
        bne $32d0            // $32DB  D0 F3
        inc $62              // $32DD  E6 62
        jmp $32ce            // $32DF  4C CE 32
        // data $32E2-$3653 (882 bytes)
        .byte $93,$96,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$54,$48
        .byte $45,$20,$20,$53,$49,$44,$2D,$50,$4C,$41,$59,$45,$52,$0D,$05,$20
        .byte $20,$20,$20,$20,$20,$53,$54,$45,$52,$45,$4F,$20,$9C,$4B,$45,$59
        .byte $42,$4F,$41,$52,$44,$20,$56,$45,$52,$53,$49,$4F,$4E,$9E,$20,$37
        .byte $2E,$30,$0D,$0D,$9E,$20,$20,$20,$20,$20,$20,$28,$43,$29,$20,$31
        .byte $39,$38,$37,$20,$20,$4D,$41,$52,$4B,$20,$41,$2E,$20,$44,$49,$43
        .byte $4B,$45,$4E,$53,$4F,$4E,$0D,$05,$20,$20,$20,$20,$20,$20,$53,$41
        .byte $4C,$45,$20,$46,$4F,$52,$42,$49,$44,$44,$45,$4E,$2C,$20,$43,$4F
        .byte $50,$59,$49,$4E,$47,$20,$4E,$4F,$54,$0D,$1F,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$49,$46,$20,$46,$4F,$55,$4E,$44,$20,$4F,$4E,$20,$20
        .byte $81,$43,$4F,$4D,$50,$55,$53,$45,$52,$56,$45,$0D,$98,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$52,$45,$4D,$4F,$56,$45,$20,$96,$49
        .byte $4D,$4D,$45,$44,$49,$41,$54,$45,$4C,$59,$21,$0D,$9E,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$4E,$4F,$4E,$2D,$41,$55,$54,$48,$4F,$52,$49
        .byte $5A,$45,$44,$20,$20,$53,$45,$52,$56,$49,$43,$45,$0D,$0D,$9F,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$49,$20,$57,$4F,$55,$4C,$44,$20
        .byte $4C,$49,$4B,$45,$20,$54,$4F,$20,$54,$48,$41,$4E,$4B,$0D,$9A,$20
        .byte $4A,$45,$52,$52,$59,$20,$52,$4F,$54,$48,$20,$28,$44,$52,$2E,$20
        .byte $4A,$29,$28,$43,$41,$4E,$27,$54,$20,$54,$48,$41,$4E,$4B,$20,$45
        .byte $4E,$4F,$55,$47,$48,$29,$0D,$9C,$20,$20,$4E,$49,$43,$4B,$20,$5A
        .byte $45,$4C,$49,$4E,$53,$4B,$59,$20,$28,$4E,$49,$43,$4B,$5A,$29,$20
        .byte $28,$36,$20,$56,$4F,$49,$43,$45,$20,$49,$44,$45,$41,$29,$0D,$98
        .byte $20,$20,$20,$20,$3A,$3E,$20,$42,$54,$57,$2C,$20,$57,$48,$41,$54
        .byte $27,$53,$20,$41,$4E,$20,$2E,$41,$4E,$49,$20,$46,$49,$4C,$45,$3F
        .byte $20,$3C,$3A,$0D,$0D,$99,$20,$20,$54,$48,$45,$20,$4F,$52,$49,$47
        .byte $49,$4E,$41,$4C,$20,$20,$53,$49,$44,$50,$4C,$41,$59,$45,$52,$20
        .byte $28,$43,$29,$20,$20,$49,$53,$20,$46,$52,$4F,$4D,$0D,$20,$43,$4F
        .byte $4D,$50,$55,$54,$45,$21,$27,$53,$20,$2C,$41,$4C,$4C,$20,$41,$42
        .byte $4F,$55,$54,$20,$54,$48,$45,$20,$43,$4F,$4D,$4D,$4F,$44,$4F,$52
        .byte $45,$20,$36,$34,$0D,$20,$20,$20,$56,$4F,$4C,$2E,$20,$32,$2C,$20
        .byte $42,$59,$20,$43,$52,$41,$49,$47,$20,$43,$48,$41,$4D,$42,$45,$52
        .byte $4C,$41,$49,$4E,$20,$2D,$20,$42,$55,$59,$0D,$20,$20,$20,$54,$48
        .byte $49,$53,$20,$42,$4F,$4F,$4B,$20,$54,$4F,$20,$47,$45,$54,$20,$54
        .byte $48,$45,$20,$53,$49,$44,$2D,$45,$44,$49,$54,$4F,$52,$20,$42,$59
        .byte $0D,$20,$20,$20,$48,$41,$52,$52,$59,$20,$42,$52,$41,$54,$54,$2C
        .byte $20,$28,$49,$54,$20,$43,$52,$45,$41,$54,$45,$44,$20,$54,$48,$45
        .byte $20,$53,$4F,$4E,$47,$53,$0D,$20,$20,$20,$20,$20,$50,$4C,$41,$59
        .byte $45,$44,$20,$42,$59,$20,$54,$48,$45,$20,$53,$54,$45,$52,$45,$4F
        .byte $20,$50,$4C,$41,$59,$45,$52,$21,$29,$2E,$0D,$0D,$00,$05,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$49,$4E,$53,$45,$52,$54,$20,$4D,$55
        .byte $53,$49,$43,$20,$44,$49,$53,$4B,$20,$41,$4E,$44,$0D,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$50,$52,$45,$53,$53,$20
        .byte $52,$45,$54,$55,$52,$4E,$0D,$91,$91,$00,$9A,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$53,$43,$41,$4E,$4E,$49,$4E,$47,$20,$20,$44
        .byte $49,$52,$45,$43,$54,$4F,$52,$59,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$0D,$9F,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$46,$4F,$55,$4E,$44,$20,$20,$23,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$0D,$00,$93,$96,$0D,$0D,$0D
        .byte $0D,$0D,$0D,$0D,$0D,$0D,$0D,$20,$20,$4D,$55,$53,$49,$43,$20,$46
        .byte $49,$4C,$45,$53,$20,$41,$52,$45,$20,$4E,$4F,$54,$20,$50,$52,$45
        .byte $53,$45,$4E,$54,$20,$4F,$4E,$20,$54,$48,$49,$53,$0D,$20,$44,$49
        .byte $53,$4B,$2E,$20,$20,$50,$52,$45,$53,$53,$20,$3C,$52,$45,$54,$55
        .byte $52,$4E,$3E,$20,$57,$48,$45,$4E,$20,$44,$49,$53,$4B,$20,$49,$53
        .byte $20,$49,$4E,$0D,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $54,$48,$45,$20,$44,$49,$53,$4B,$20,$20,$44,$52,$49,$56,$45,$2E
        .byte $0D,$00
        ldy #$00             // $3654  A0 00
        tya                  // $3656  98
        sta $0061,y          // $3657  99 61 00
        sta $0069,y          // $365A  99 69 00
        iny                  // $365D  C8
        cpy #$08             // $365E  C0 08
        bne $3657            // $3660  D0 F5
        lda #$87             // $3662  A9 87
        sta $61              // $3664  85 61
        sta $69              // $3666  85 69
        lda #$65             // $3668  A9 65
        sta $65              // $366A  85 65
        sta $6d              // $366C  85 6D
        lda #$4c             // $366E  A9 4C
        sta $66              // $3670  85 66
        sta $6e              // $3672  85 6E
        rts                  // $3674  60
        // data $3675-$368D (25 bytes)
        .byte $91,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$9E,$4C,$4F,$41,$44,$49
        .byte $4E,$47,$3A,$20,$20,$00,$49,$30,$00
        jsr $3654            // $368E  20 54 36
        lda #$05             // $3691  A9 05
        sta $081a            // $3693  8D 1A 08
        jsr $567e            // $3696  20 7E 56
        lda $56cc            // $3699  AD CC 56
        cmp #$80             // $369C  C9 80
        bne $36a3            // $369E  D0 03
        jmp $37e6            // $36A0  4C E6 37
        lda #$01             // $36A3  A9 01
        ldx #$08             // $36A5  A2 08
        ldy #$00             // $36A7  A0 00
        jsr $ffba            // $36A9  20 BA FF  SETLFS
        lda #$02             // $36AC  A9 02
        ldx #$15             // $36AE  A2 15
        ldy #$38             // $36B0  A0 38
        jsr $ffbd            // $36B2  20 BD FF  SETNAM
        jsr $ffc0            // $36B5  20 C0 FF  OPEN
        ldx #$01             // $36B8  A2 01
        jsr $ffc6            // $36BA  20 C6 FF  CHKIN
        jsr $ffe4            // $36BD  20 E4 FF  GETIN
        jsr $ffe4            // $36C0  20 E4 FF  GETIN
        ldx #$fa             // $36C3  A2 FA
        ldy #$37             // $36C5  A0 37
        jsr $32ca            // $36C7  20 CA 32
        lda #$00             // $36CA  A9 00
        ldx #$00             // $36CC  A2 00
        jsr $bdcd            // $36CE  20 CD BD
        lda #$0d             // $36D1  A9 0D
        jsr $ffd2            // $36D3  20 D2 FF  CHROUT
        lda #$00             // $36D6  A9 00
        sta $08d6            // $36D8  8D D6 08
        sta $0880            // $36DB  8D 80 08
        jsr $ffe4            // $36DE  20 E4 FF  GETIN
        jsr $ffe4            // $36E1  20 E4 FF  GETIN
        cmp #$00             // $36E4  C9 00
        bne $36eb            // $36E6  D0 03
        jmp $37e6            // $36E8  4C E6 37
        jsr $ffe4            // $36EB  20 E4 FF  GETIN
        jsr $ffe4            // $36EE  20 E4 FF  GETIN
        jsr $ffe4            // $36F1  20 E4 FF  GETIN
        cmp #$00             // $36F4  C9 00
        beq $370a            // $36F6  F0 12
        ldy $08d6            // $36F8  AC D6 08
        sta $0880,y          // $36FB  99 80 08
        iny                  // $36FE  C8
        lda #$00             // $36FF  A9 00
        sta $0880,y          // $3701  99 80 08
        sty $08d6            // $3704  8C D6 08
        jmp $36f1            // $3707  4C F1 36
        ldy #$00             // $370A  A0 00
        lda $0880,y          // $370C  B9 80 08
        cmp #$22             // $370F  C9 22
        beq $371c            // $3711  F0 09
        iny                  // $3713  C8
        cpy $08d6            // $3714  CC D6 08
        bne $370c            // $3717  D0 F3
        jmp $37e6            // $3719  4C E6 37
        ldx #$00             // $371C  A2 00
        iny                  // $371E  C8
        lda $0880,y          // $371F  B9 80 08
        sta $0880,x          // $3722  9D 80 08
        inx                  // $3725  E8
        iny                  // $3726  C8
        cpy $08d6            // $3727  CC D6 08
        bne $371f            // $372A  D0 F3
        stx $08d6            // $372C  8E D6 08
        lda #$00             // $372F  A9 00
        sta $0880,x          // $3731  9D 80 08
        ldy #$00             // $3734  A0 00
        lda $0880,y          // $3736  B9 80 08
        cmp #$22             // $3739  C9 22
        beq $3746            // $373B  F0 09
        iny                  // $373D  C8
        cpy $08d6            // $373E  CC D6 08
        bne $3736            // $3741  D0 F3
        jmp $37e6            // $3743  4C E6 37
        lda #$00             // $3746  A9 00
        sta $0880,y          // $3748  99 80 08
        dey                  // $374B  88
        lda $0880,y          // $374C  B9 80 08
        cmp #$53             // $374F  C9 53
        beq $3756            // $3751  F0 03
        jmp $36d6            // $3753  4C D6 36
        dey                  // $3756  88
        lda $0880,y          // $3757  B9 80 08
        cmp #$55             // $375A  C9 55
        beq $3761            // $375C  F0 03
        jmp $36d6            // $375E  4C D6 36
        dey                  // $3761  88
        lda $0880,y          // $3762  B9 80 08
        cmp #$4d             // $3765  C9 4D
        beq $376c            // $3767  F0 03
        jmp $36d6            // $3769  4C D6 36
        dey                  // $376C  88
        lda $0880,y          // $376D  B9 80 08
        cmp #$2e             // $3770  C9 2E
        beq $3777            // $3772  F0 03
        jmp $36d6            // $3774  4C D6 36
        sty $08d6            // $3777  8C D6 08
        lda #$00             // $377A  A9 00
        sta $0880,y          // $377C  99 80 08
        ldx #$fa             // $377F  A2 FA
        ldy #$37             // $3781  A0 37
        jsr $32ca            // $3783  20 CA 32
        ldx $081a            // $3786  AE 1A 08
        lda #$00             // $3789  A9 00
        dex                  // $378B  CA
        dex                  // $378C  CA
        dex                  // $378D  CA
        dex                  // $378E  CA
        jsr $bdcd            // $378F  20 CD BD
        lda #$0d             // $3792  A9 0D
        jsr $ffd2            // $3794  20 D2 FF  CHROUT
        jsr $379d            // $3797  20 9D 37
        jmp $36d6            // $379A  4C D6 36
        lda #$00             // $379D  A9 00
        sta $08d7            // $379F  8D D7 08
        sta $08d8            // $37A2  8D D8 08
        ldy #$00             // $37A5  A0 00
        clc                  // $37A7  18
        lda #$0d             // $37A8  A9 0D
        adc $08d7            // $37AA  6D D7 08
        sta $08d7            // $37AD  8D D7 08
        lda #$00             // $37B0  A9 00
        adc $08d8            // $37B2  6D D8 08
        sta $08d8            // $37B5  8D D8 08
        iny                  // $37B8  C8
        cpy $081a            // $37B9  CC 1A 08
        bne $37a7            // $37BC  D0 E9
        clc                  // $37BE  18
        lda #$00             // $37BF  A9 00
        adc $08d7            // $37C1  6D D7 08
        sta $63              // $37C4  85 63
        lda #$ea             // $37C6  A9 EA
        adc $08d8            // $37C8  6D D8 08
        sta $64              // $37CB  85 64
        ldy #$00             // $37CD  A0 00
        lda $0880,y          // $37CF  B9 80 08
        sta ($63),y          // $37D2  91 63
        iny                  // $37D4  C8
        cpy $08d6            // $37D5  CC D6 08
        bne $37cf            // $37D8  D0 F5
        lda #$00             // $37DA  A9 00
        sta ($63),y          // $37DC  91 63
        ldx $081a            // $37DE  AE 1A 08
        inx                  // $37E1  E8
        stx $081a            // $37E2  8E 1A 08
        rts                  // $37E5  60
        ldx $081a            // $37E6  AE 1A 08
        inx                  // $37E9  E8
        inx                  // $37EA  E8
        inx                  // $37EB  E8
        inx                  // $37EC  E8
        inx                  // $37ED  E8
        stx $081a            // $37EE  8E 1A 08
        lda #$01             // $37F1  A9 01
        jsr $ffc3            // $37F3  20 C3 FF  CLOSE
        jsr $ffe7            // $37F6  20 E7 FF
        rts                  // $37F9  60
        // data $37FA-$3816 (29 bytes)
        .byte $91,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D
        .byte $1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$1D,$05,$00,$24,$30
        lda #$00             // $3817  A9 00
        sta $08d7            // $3819  8D D7 08
        sta $08d8            // $381C  8D D8 08
        ldy #$00             // $381F  A0 00
        clc                  // $3821  18
        lda #$0f             // $3822  A9 0F
        adc $08d7            // $3824  6D D7 08
        sta $08d7            // $3827  8D D7 08
        lda #$00             // $382A  A9 00
        adc $08d8            // $382C  6D D8 08
        sta $08d8            // $382F  8D D8 08
        iny                  // $3832  C8
        cpy $08ee            // $3833  CC EE 08
        bne $3821            // $3836  D0 E9
        clc                  // $3838  18
        lda #$00             // $3839  A9 00
        adc $08d7            // $383B  6D D7 08
        sta $63              // $383E  85 63
        lda #$e0             // $3840  A9 E0
        adc $08d8            // $3842  6D D8 08
        sta $64              // $3845  85 64
        ldy #$00             // $3847  A0 00
        lda $081b,y          // $3849  B9 1B 08
        sta ($63),y          // $384C  91 63
        iny                  // $384E  C8
        cpy #$0e             // $384F  C0 0E
        bne $3849            // $3851  D0 F6
        lda #$00             // $3853  A9 00
        sta ($63),y          // $3855  91 63
        rts                  // $3857  60
        stx $08d6            // $3858  8E D6 08
        cpx #$00             // $385B  E0 00
        bne $386a            // $385D  D0 0B
        lda #$00             // $385F  A9 00
        sta $63              // $3861  85 63
        lda #$ea             // $3863  A9 EA
        sta $64              // $3865  85 64
        jmp $389a            // $3867  4C 9A 38
        lda #$00             // $386A  A9 00
        sta $08d7            // $386C  8D D7 08
        sta $08d8            // $386F  8D D8 08
        ldy #$00             // $3872  A0 00
        clc                  // $3874  18
        lda #$0d             // $3875  A9 0D
        adc $08d7            // $3877  6D D7 08
        sta $08d7            // $387A  8D D7 08
        lda #$00             // $387D  A9 00
        adc $08d8            // $387F  6D D8 08
        sta $08d8            // $3882  8D D8 08
        iny                  // $3885  C8
        cpy $08d6            // $3886  CC D6 08
        bne $3874            // $3889  D0 E9
        clc                  // $388B  18
        lda #$00             // $388C  A9 00
        adc $08d7            // $388E  6D D7 08
        sta $63              // $3891  85 63
        lda #$ea             // $3893  A9 EA
        adc $08d8            // $3895  6D D8 08
        sta $64              // $3898  85 64
        ldx $01              // $389A  A6 01
        lda #$00             // $389C  A9 00
        sei                  // $389E  78
        sta $01              // $389F  85 01
        ldy #$00             // $38A1  A0 00
        lda ($63),y          // $38A3  B1 63
        sta $08d9,y          // $38A5  99 D9 08
        iny                  // $38A8  C8
        cmp #$00             // $38A9  C9 00
        bne $38a3            // $38AB  D0 F6
        stx $01              // $38AD  86 01
        cli                  // $38AF  58
        rts                  // $38B0  60
        jsr $0961            // $38B1  20 61 09
        ldx $081a            // $38B4  AE 1A 08
        dex                  // $38B7  CA
        dex                  // $38B8  CA
        dex                  // $38B9  CA
        dex                  // $38BA  CA
        dex                  // $38BB  CA
        stx $08ed            // $38BC  8E ED 08
        lda $0819            // $38BF  AD 19 08
        sta $08ee            // $38C2  8D EE 08
        tax                  // $38C5  AA
        jsr $3858            // $38C6  20 58 38
        ldy #$00             // $38C9  A0 00
        lda $08d9,y          // $38CB  B9 D9 08
        sta $0880,y          // $38CE  99 80 08
        iny                  // $38D1  C8
        cmp #$00             // $38D2  C9 00
        bne $38cb            // $38D4  D0 F5
        lda #$00             // $38D6  A9 00
        sta $0880,y          // $38D8  99 80 08
        jsr $482e            // $38DB  20 2E 48
        lda $0916            // $38DE  AD 16 09
        cmp #$63             // $38E1  C9 63
        beq $38ec            // $38E3  F0 07
        lda $08ef            // $38E5  AD EF 08
        cmp #$87             // $38E8  C9 87
        bne $38ed            // $38EA  D0 01
        rts                  // $38EC  60
        ldx $08ee            // $38ED  AE EE 08
        inx                  // $38F0  E8
        stx $08ee            // $38F1  8E EE 08
        cpx $08ed            // $38F4  EC ED 08
        bne $38c6            // $38F7  D0 CD
        lda $0818            // $38F9  AD 18 08
        cmp #$80             // $38FC  C9 80
        beq $38b1            // $38FE  F0 B1
        rts                  // $3900  60
        jsr $0961            // $3901  20 61 09
        ldx $081a            // $3904  AE 1A 08
        dex                  // $3907  CA
        dex                  // $3908  CA
        dex                  // $3909  CA
        dex                  // $390A  CA
        dex                  // $390B  CA
        stx $08ed            // $390C  8E ED 08
        lda #$05             // $390F  A9 05
        sta $08ee            // $3911  8D EE 08
        lda #$00             // $3914  A9 00
        sta $08f0            // $3916  8D F0 08
        ldy $08ee            // $3919  AC EE 08
        lda $cc00,y          // $391C  B9 00 CC
        cmp #$00             // $391F  C9 00
        beq $3954            // $3921  F0 31
        lda #$80             // $3923  A9 80
        sta $08f0            // $3925  8D F0 08
        ldx $08ee            // $3928  AE EE 08
        jsr $3858            // $392B  20 58 38
        ldy #$00             // $392E  A0 00
        lda $08d9,y          // $3930  B9 D9 08
        sta $0880,y          // $3933  99 80 08
        iny                  // $3936  C8
        cmp #$00             // $3937  C9 00
        bne $3930            // $3939  D0 F5
        lda #$00             // $393B  A9 00
        sta $0880,y          // $393D  99 80 08
        jsr $482e            // $3940  20 2E 48
        lda $0916            // $3943  AD 16 09
        cmp #$63             // $3946  C9 63
        beq $3951            // $3948  F0 07
        lda $08ef            // $394A  AD EF 08
        cmp #$87             // $394D  C9 87
        bne $3954            // $394F  D0 03
        jmp $430e            // $3951  4C 0E 43
        ldx $08ee            // $3954  AE EE 08
        inx                  // $3957  E8
        stx $08ee            // $3958  8E EE 08
        cpx $08ed            // $395B  EC ED 08
        bne $3919            // $395E  D0 B9
        lda $08f0            // $3960  AD F0 08
        cmp #$00             // $3963  C9 00
        bne $396a            // $3965  D0 03
        jmp $430e            // $3967  4C 0E 43
        lda $0818            // $396A  AD 18 08
        cmp #$80             // $396D  C9 80
        beq $3901            // $396F  F0 90
        jmp $430e            // $3971  4C 0E 43
        lda $07f7            // $3974  AD F7 07
        cmp #$80             // $3977  C9 80
        bne $3993            // $3979  D0 18
        lda #$00             // $397B  A9 00
        sta $07f7            // $397D  8D F7 07
        ldy #$00             // $3980  A0 00
        lda #$0a             // $3982  A9 0A
        sta $db1a,y          // $3984  99 1A DB
        lda $0917,y          // $3987  B9 17 09
        sta $071a,y          // $398A  99 1A 07
        iny                  // $398D  C8
        cpy #$03             // $398E  C0 03
        bne $3982            // $3990  D0 F0
        rts                  // $3992  60
        lda #$80             // $3993  A9 80
        sta $07f7            // $3995  8D F7 07
        ldy #$00             // $3998  A0 00
        lda #$0c             // $399A  A9 0C
        sta $db1a,y          // $399C  99 1A DB
        lda $091a,y          // $399F  B9 1A 09
        sta $071a,y          // $39A2  99 1A 07
        iny                  // $39A5  C8
        cpy #$03             // $39A6  C0 03
        bne $399a            // $39A8  D0 F0
        rts                  // $39AA  60
        // data $39AB-$401C (1650 bytes)
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$70,$00
        .byte $0E,$70,$00,$0F,$70,$00,$0E,$28,$00,$32,$74,$00,$D7,$3A,$00,$4E
        .byte $51,$04,$01,$70,$C6,$07,$70,$CD,$07,$50,$14,$05,$50,$04,$09,$50
        .byte $04,$11,$50,$04,$09,$48,$0E,$11,$20,$11,$02,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$70,$00
        .byte $07,$70,$01,$07,$70,$01,$FF,$28,$01,$72,$74,$00,$17,$3E,$00,$08
        .byte $49,$04,$07,$70,$C6,$07,$70,$CD,$07,$50,$14,$05,$50,$04,$09,$50
        .byte $04,$11,$50,$04,$09,$68,$0E,$11,$00,$11,$02,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$40,$70,$00
        .byte $C2,$70,$00,$37,$70,$00,$1F,$28,$00,$13,$74,$00,$09,$32,$00,$06
        .byte $4D,$04,$07,$72,$C6,$07,$70,$CD,$07,$50,$14,$05,$50,$04,$05,$50
        .byte $04,$05,$50,$04,$05,$68,$0E,$09,$00,$11,$02,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$70,$00
        .byte $07,$70,$01,$07,$70,$01,$FF,$28,$01,$72,$74,$00,$17,$3A,$00,$08
        .byte $4F,$04,$07,$70,$C6,$07,$70,$CD,$07,$50,$14,$05,$50,$04,$05,$50
        .byte $04,$05,$50,$04,$05,$48,$0E,$09,$20,$11,$02,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$80,$00,$40,$40,$00,$40,$30,$00,$40,$10,$00
        .byte $40,$18,$00,$00,$14,$00,$00,$12,$18,$00,$10,$3C,$00,$10,$3C,$28
        .byte $00,$18,$30,$04,$1A,$60,$1F,$7E,$A0,$04,$BC,$20,$1F,$7C,$20,$04
        .byte $42,$20,$04,$81,$20,$04,$81,$20,$04,$81,$20,$0A,$42,$50,$11,$BD
        .byte $88,$00,$00,$00,$00,$80,$00,$20,$40,$00,$40,$30,$00,$80,$10,$01
        .byte $00,$18,$00,$00,$14,$00,$00,$12,$18,$00,$10,$3C,$08,$10,$3C,$30
        .byte $00,$18,$30,$04,$1A,$60,$1F,$7E,$60,$04,$BC,$A0,$1F,$7C,$20,$04
        .byte $42,$20,$04,$A5,$20,$04,$81,$20,$04,$A5,$20,$0A,$42,$50,$11,$BD
        .byte $88,$00,$00,$00,$00,$00,$00,$00,$40,$00,$00,$30,$0C,$00,$10,$03
        .byte $00,$18,$00,$C0,$14,$00,$00,$10,$18,$00,$10,$3C,$04,$10,$3C,$28
        .byte $01,$18,$30,$04,$DA,$60,$1F,$3E,$A0,$04,$3C,$20,$1F,$3C,$20,$04
        .byte $42,$20,$04,$BD,$20,$04,$81,$20,$04,$BD,$20,$0A,$42,$50,$11,$BD
        .byte $88,$00,$00,$00,$00,$40,$00,$00,$20,$01,$00,$10,$01,$00,$10,$00
        .byte $80,$10,$00,$80,$18,$00,$40,$14,$18,$00,$10,$3C,$00,$12,$3C,$2C
        .byte $01,$98,$30,$04,$5A,$E0,$04,$3F,$20,$1F,$3C,$20,$04,$3C,$20,$04
        .byte $66,$20,$04,$DB,$20,$04,$A5,$20,$04,$DB,$20,$0A,$66,$50,$11,$BD
        .byte $88,$00,$00,$00,$00,$80,$00,$00,$40,$00,$00,$30,$00,$00,$10,$00
        .byte $40,$18,$00,$80,$14,$01,$00,$13,$18,$00,$11,$3C,$04,$10,$BC,$28
        .byte $00,$98,$30,$04,$5A,$60,$1F,$3E,$A0,$04,$3C,$20,$1F,$3C,$20,$04
        .byte $66,$20,$04,$DB,$20,$04,$BD,$20,$04,$DB,$20,$0A,$66,$50,$11,$BD
        .byte $88,$00,$00,$00,$00,$80,$00,$00,$40,$00,$00,$30,$00,$00,$10,$00
        .byte $00,$18,$00,$00,$14,$80,$00,$12,$98,$80,$10,$BC,$08,$10,$BC,$30
        .byte $00,$99,$30,$04,$5A,$20,$1F,$3E,$60,$04,$3C,$A0,$1F,$3C,$20,$04
        .byte $7E,$20,$04,$E7,$20,$04,$DB,$20,$04,$E7,$20,$0A,$7E,$50,$11,$BD
        .byte $88,$00,$00,$00,$00,$80,$00,$00,$40,$00,$00,$30,$00,$00,$10,$00
        .byte $00,$18,$00,$00,$14,$00,$00,$12,$18,$00,$10,$3C,$04,$10,$3C,$28
        .byte $00,$18,$30,$04,$59,$60,$1F,$7E,$A0,$04,$3C,$20,$1F,$3C,$20,$04
        .byte $7E,$20,$04,$FF,$20,$04,$E7,$20,$04,$FF,$20,$0A,$7E,$50,$11,$BD
        .byte $88,$00,$00,$00,$00,$80,$00,$00,$40,$00,$00,$30,$00,$00,$10,$00
        .byte $00,$18,$00,$00,$14,$00,$00,$12,$18,$00,$10,$3C,$04,$10,$3C,$28
        .byte $00,$19,$30,$04,$1A,$60,$1F,$7C,$A0,$04,$BC,$20,$1F,$7C,$20,$04
        .byte $7E,$20,$04,$FF,$20,$04,$FF,$20,$04,$FF,$20,$0A,$7E,$50,$11,$BD
        .byte $88,$00,$00,$00,$00,$00,$20,$00,$00,$AE,$00,$00,$DB,$00,$00,$3C
        .byte $00,$00,$FB,$00,$00,$38,$00,$00,$10,$00,$00,$FE,$00,$01,$39,$00
        .byte $00,$F8,$80,$00,$38,$80,$00,$28,$80,$00,$28,$00,$00,$28,$00,$00
        .byte $6E,$00,$01,$FF,$80,$03,$C3,$C0,$07,$E7,$E0,$08,$00,$10,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$04,$00,$01,$98,$00,$00,$56,$00,$00,$F9
        .byte $00,$00,$7C,$00,$00,$B8,$00,$00,$10,$00,$00,$FE,$00,$01,$39,$00
        .byte $00,$F9,$00,$00,$39,$00,$00,$28,$00,$00,$28,$00,$00,$28,$00,$00
        .byte $6E,$00,$01,$FF,$80,$03,$E7,$C0,$07,$E7,$E0,$08,$00,$10,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$00,$00,$00,$00,$00,$00,$CA,$00,$01,$2C
        .byte $00,$00,$FE,$00,$00,$B9,$00,$00,$38,$00,$00,$10,$00,$00,$FC,$00
        .byte $01,$3A,$00,$00,$FA,$00,$00,$38,$00,$00,$28,$00,$00,$2A,$00,$00
        .byte $6C,$00,$01,$FF,$80,$03,$FF,$C0,$07,$E7,$E0,$08,$00,$10,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$14,$00,$00,$A4,$00,$01,$FA,$00,$00,$7C
        .byte $00,$00,$F8,$00,$00,$38,$00,$00,$10,$00,$00,$FC,$00,$01,$3A,$00
        .byte $00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00,$00,$2A,$00,$00
        .byte $6C,$00,$01,$FF,$80,$03,$FF,$C0,$07,$FF,$E0,$08,$00,$10,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$00,$00,$00,$2E,$00,$00,$F4,$00,$01,$7E
        .byte $00,$00,$FA,$00,$00,$B8,$00,$00,$10,$00,$00,$FE,$00,$01,$38,$00
        .byte $00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00,$00,$28,$00,$00
        .byte $6E,$00,$01,$FF,$80,$03,$FF,$C0,$07,$FF,$E0,$0C,$00,$30,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$00,$00,$00,$00,$00,$01,$C4,$00,$00,$AD
        .byte $00,$01,$7E,$00,$00,$B8,$00,$00,$B8,$00,$00,$12,$00,$00,$FC,$00
        .byte $01,$38,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00,$00
        .byte $6E,$00,$01,$FF,$80,$03,$FF,$C0,$07,$FF,$E0,$0E,$00,$70,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$44,$00,$00,$48,$00,$00,$AA,$00,$01,$74
        .byte $00,$00,$3E,$00,$00,$39,$00,$00,$11,$00,$00,$FE,$00,$01,$38,$00
        .byte $00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00,$00,$2A,$00,$00
        .byte $6C,$00,$01,$FF,$80,$03,$FF,$C0,$07,$FF,$E0,$0F,$00,$F0,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$32,$00,$01,$94,$80,$00,$59,$00,$01,$37
        .byte $00,$00,$FC,$80,$00,$38,$80,$00,$11,$00,$00,$FE,$00,$01,$38,$00
        .byte $00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00,$00,$2A,$00,$00
        .byte $6C,$00,$01,$FF,$80,$03,$FF,$C0,$07,$FF,$E0,$0F,$81,$F0,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$24,$00,$01,$24,$00,$00,$DB,$00,$00,$34
        .byte $00,$01,$FA,$40,$00,$38,$40,$00,$11,$80,$00,$FE,$00,$01,$38,$00
        .byte $00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00,$00,$28,$00,$00
        .byte $6E,$00,$01,$FF,$80,$03,$FF,$C0,$07,$FF,$E0,$0F,$C3,$F0,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$00,$00,$00,$00,$00,$00,$16,$00,$01,$D8
        .byte $40,$00,$B6,$40,$01,$79,$40,$00,$38,$40,$00,$11,$80,$00,$FE,$00
        .byte $01,$38,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00,$00
        .byte $6E,$00,$01,$FF,$80,$03,$FF,$C0,$07,$FF,$E0,$0F,$E7,$F0,$1F,$FF
        .byte $F8,$00,$00,$00,$FF,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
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
        .byte $00,$00
        lda $0334            // $401D  AD 34 03
        cmp #$df             // $4020  C9 DF
        beq $4064            // $4022  F0 40
        cmp #$de             // $4024  C9 DE
        beq $4046            // $4026  F0 1E
        lda #$df             // $4028  A9 DF
        sta $0334            // $402A  8D 34 03
        sta $0337            // $402D  8D 37 03
        sta $0811            // $4030  8D 11 08
        ldy #$00             // $4033  A0 00
        lda #$02             // $4035  A9 02
        sta $dbb9,y          // $4037  99 B9 DB
        lda $091d,y          // $403A  B9 1D 09
        sta $07b9,y          // $403D  99 B9 07
        iny                  // $4040  C8
        cpy #$04             // $4041  C0 04
        bne $4035            // $4043  D0 F0
        rts                  // $4045  60
        lda #$cf             // $4046  A9 CF
        sta $0334            // $4048  8D 34 03
        sta $0337            // $404B  8D 37 03
        sta $0811            // $404E  8D 11 08
        ldy #$00             // $4051  A0 00
        lda #$04             // $4053  A9 04
        sta $dbb9,y          // $4055  99 B9 DB
        lda $0925,y          // $4058  B9 25 09
        sta $07b9,y          // $405B  99 B9 07
        iny                  // $405E  C8
        cpy #$04             // $405F  C0 04
        bne $4053            // $4061  D0 F0
        rts                  // $4063  60
        lda #$de             // $4064  A9 DE
        sta $0334            // $4066  8D 34 03
        sta $0337            // $4069  8D 37 03
        sta $0811            // $406C  8D 11 08
        ldy #$00             // $406F  A0 00
        lda #$03             // $4071  A9 03
        sta $dbb9,y          // $4073  99 B9 DB
        lda $0921,y          // $4076  B9 21 09
        sta $07b9,y          // $4079  99 B9 07
        iny                  // $407C  C8
        cpy #$04             // $407D  C0 04
        bne $4071            // $407F  D0 F0
        rts                  // $4081  60
        lda #$01             // $4082  A9 01
        ldx #$08             // $4084  A2 08
        ldy #$00             // $4086  A0 00
        jsr $ffba            // $4088  20 BA FF  SETLFS
        ldy #$00             // $408B  A0 00
        lda $0880,y          // $408D  B9 80 08
        iny                  // $4090  C8
        cmp #$00             // $4091  C9 00
        bne $408d            // $4093  D0 F8
        dey                  // $4095  88
        lda #$2e             // $4096  A9 2E
        sta $0880,y          // $4098  99 80 08
        iny                  // $409B  C8
        sty $0c61            // $409C  8C 61 0C
        lda $094e            // $409F  AD 4E 09
        cmp #$36             // $40A2  C9 36
        beq $40c2            // $40A4  F0 1C
        cmp #$50             // $40A6  C9 50
        bne $40da            // $40A8  D0 30
        ldy $0c61            // $40AA  AC 61 0C
        lda #$50             // $40AD  A9 50
        sta $0880,y          // $40AF  99 80 08
        iny                  // $40B2  C8
        lda #$49             // $40B3  A9 49
        sta $0880,y          // $40B5  99 80 08
        iny                  // $40B8  C8
        lda #$43             // $40B9  A9 43
        sta $0880,y          // $40BB  99 80 08
        iny                  // $40BE  C8
        jmp $40ef            // $40BF  4C EF 40
        ldy $0c61            // $40C2  AC 61 0C
        lda #$53             // $40C5  A9 53
        sta $0880,y          // $40C7  99 80 08
        iny                  // $40CA  C8
        lda #$54             // $40CB  A9 54
        sta $0880,y          // $40CD  99 80 08
        iny                  // $40D0  C8
        lda #$52             // $40D1  A9 52
        sta $0880,y          // $40D3  99 80 08
        iny                  // $40D6  C8
        jmp $40ef            // $40D7  4C EF 40
        ldy $0c61            // $40DA  AC 61 0C
        lda #$4d             // $40DD  A9 4D
        sta $0880,y          // $40DF  99 80 08
        iny                  // $40E2  C8
        lda #$55             // $40E3  A9 55
        sta $0880,y          // $40E5  99 80 08
        iny                  // $40E8  C8
        lda #$53             // $40E9  A9 53
        sta $0880,y          // $40EB  99 80 08
        iny                  // $40EE  C8
        lda #$00             // $40EF  A9 00
        sta $0880,y          // $40F1  99 80 08
        jsr $4119            // $40F4  20 19 41
        lda #$00             // $40F7  A9 00
        ldx $0914            // $40F9  AE 14 09
        ldy $0915            // $40FC  AC 15 09
        jsr $ffd5            // $40FF  20 D5 FF  LOAD
        php                  // $4102  08
        lda #$00             // $4103  A9 00
        sta $0916            // $4105  8D 16 09
        pla                  // $4108  68
        lsr a                // $4109  4A
        bcc $4112            // $410A  90 06
        lda #$63             // $410C  A9 63
        sta $0916            // $410E  8D 16 09
        rts                  // $4111  60
        stx $0335            // $4112  8E 35 03
        sty $0336            // $4115  8C 36 03
        rts                  // $4118  60
        ldy #$00             // $4119  A0 00
        lda $0880,y          // $411B  B9 80 08
        sta $0249,y          // $411E  99 49 02
        iny                  // $4121  C8
        cmp #$00             // $4122  C9 00
        bne $411b            // $4124  D0 F5
        dey                  // $4126  88
        tya                  // $4127  98
        ldx #$49             // $4128  A2 49
        ldy #$02             // $412A  A0 02
        jsr $ffbd            // $412C  20 BD FF  SETNAM
        rts                  // $412F  60
        ldx #$48             // $4130  A2 48
        ldy #$41             // $4132  A0 41
        jsr $32ca            // $4134  20 CA 32
        jsr $ffe4            // $4137  20 E4 FF  GETIN
        cmp #$59             // $413A  C9 59
        bne $4141            // $413C  D0 03
        jmp $fce2            // $413E  4C E2 FC
        cmp #$4e             // $4141  C9 4E
        bne $4137            // $4143  D0 F2
        jmp $430e            // $4145  4C 0E 43
        // data $4148-$4173 (44 bytes)
        .byte $93,$1C,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$51,$55,$49,$54,$20,$28,$59,$29
        .byte $45,$53,$20,$4F,$52,$20,$28,$4E,$29,$4F,$3F,$00
        lda #$93             // $4174  A9 93
        jsr $ffd2            // $4176  20 D2 FF  CHROUT
        jsr $3654            // $4179  20 54 36
        jsr $567e            // $417C  20 7E 56
        lda $56cc            // $417F  AD CC 56
        cmp #$80             // $4182  C9 80
        bne $4189            // $4184  D0 03
        jmp $430e            // $4186  4C 0E 43
        lda #$01             // $4189  A9 01
        ldx #$08             // $418B  A2 08
        ldy #$00             // $418D  A0 00
        jsr $ffba            // $418F  20 BA FF  SETLFS
        lda #$02             // $4192  A9 02
        ldx #$15             // $4194  A2 15
        ldy #$38             // $4196  A0 38
        jsr $ffbd            // $4198  20 BD FF  SETNAM
        jsr $ffc0            // $419B  20 C0 FF  OPEN
        ldx #$01             // $419E  A2 01
        jsr $ffc6            // $41A0  20 C6 FF  CHKIN
        jsr $ffe4            // $41A3  20 E4 FF  GETIN
        jsr $ffe4            // $41A6  20 E4 FF  GETIN
        jsr $ffe4            // $41A9  20 E4 FF  GETIN
        jsr $ffe4            // $41AC  20 E4 FF  GETIN
        cmp #$00             // $41AF  C9 00
        beq $41ee            // $41B1  F0 3B
        jsr $ffcc            // $41B3  20 CC FF
        jsr $ffe4            // $41B6  20 E4 FF  GETIN
        cmp #$20             // $41B9  C9 20
        bne $41c0            // $41BB  D0 03
        jsr $41fc            // $41BD  20 FC 41
        ldx #$01             // $41C0  A2 01
        jsr $ffc6            // $41C2  20 C6 FF  CHKIN
        jsr $ffe4            // $41C5  20 E4 FF  GETIN
        sta $08d6            // $41C8  8D D6 08
        jsr $ffe4            // $41CB  20 E4 FF  GETIN
        ldx $08d6            // $41CE  AE D6 08
        jsr $bdcd            // $41D1  20 CD BD
        lda #$20             // $41D4  A9 20
        jsr $ffd2            // $41D6  20 D2 FF  CHROUT
        jsr $ffe4            // $41D9  20 E4 FF  GETIN
        cmp #$00             // $41DC  C9 00
        bne $41e8            // $41DE  D0 08
        lda #$0d             // $41E0  A9 0D
        jsr $ffd2            // $41E2  20 D2 FF  CHROUT
        jmp $41a9            // $41E5  4C A9 41
        jsr $ffd2            // $41E8  20 D2 FF  CHROUT
        jmp $41d9            // $41EB  4C D9 41
        lda #$01             // $41EE  A9 01
        jsr $ffc3            // $41F0  20 C3 FF  CLOSE
        jsr $ffe7            // $41F3  20 E7 FF
        jsr $41fc            // $41F6  20 FC 41
        jmp $430e            // $41F9  4C 0E 43
        jsr $ffe4            // $41FC  20 E4 FF  GETIN
        cmp #$0d             // $41FF  C9 0D
        bne $41fc            // $4201  D0 F9
        rts                  // $4203  60
        ldx #$68             // $4204  A2 68
        ldy #$42             // $4206  A0 42
        jsr $32ca            // $4208  20 CA 32
        lda #$57             // $420B  A9 57
        sta $08d4            // $420D  8D D4 08
        lda #$0f             // $4210  A9 0F
        ldx #$08             // $4212  A2 08
        ldy #$0f             // $4214  A0 0F
        jsr $ffba            // $4216  20 BA FF  SETLFS
        lda #$13             // $4219  A9 13
        ldx #$be             // $421B  A2 BE
        ldy #$08             // $421D  A0 08
        jsr $ffbd            // $421F  20 BD FF  SETNAM
        jsr $ffc0            // $4222  20 C0 FF  OPEN
        lda #$0f             // $4225  A9 0F
        jsr $ffc3            // $4227  20 C3 FF  CLOSE
        jsr $ffe7            // $422A  20 E7 FF
        lda #$08             // $422D  A9 08
        tax                  // $422F  AA
        tay                  // $4230  A8
        jsr $ffba            // $4231  20 BA FF  SETLFS
        lda #$16             // $4234  A9 16
        ldx #$bf             // $4236  A2 BF
        ldy #$08             // $4238  A0 08
        jsr $ffbd            // $423A  20 BD FF  SETNAM
        jsr $ffc0            // $423D  20 C0 FF  OPEN
        ldx #$08             // $4240  A2 08
        jsr $ffc9            // $4242  20 C9 FF  CHKOUT
        lda $0817            // $4245  AD 17 08
        jsr $ffd2            // $4248  20 D2 FF  CHROUT
        lda $07f7            // $424B  AD F7 07
        jsr $ffd2            // $424E  20 D2 FF  CHROUT
        lda $0334            // $4251  AD 34 03
        jsr $ffd2            // $4254  20 D2 FF  CHROUT
        lda $0818            // $4257  AD 18 08
        jsr $ffd2            // $425A  20 D2 FF  CHROUT
        lda #$08             // $425D  A9 08
        jsr $ffc3            // $425F  20 C3 FF  CLOSE
        jsr $ffe7            // $4262  20 E7 FF
        jmp $430e            // $4265  4C 0E 43
        // data $4268-$429D (54 bytes)
        .byte $93,$9C,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$53,$41
        .byte $56,$49,$4E,$47,$20,$43,$4F,$4E,$46,$49,$47,$55,$52,$41,$54,$49
        .byte $4F,$4E,$20,$46,$49,$4C,$45,$2C,$20,$50,$4C,$45,$41,$53,$45,$20
        .byte $57,$41,$49,$54,$2E,$00
        ldx #$f0             // $429E  A2 F0
        ldy #$42             // $42A0  A0 42
        jsr $32ca            // $42A2  20 CA 32
        ldy #$00             // $42A5  A0 00
        jsr $ffcf            // $42A7  20 CF FF  CHRIN
        sta $08f1,y          // $42AA  99 F1 08
        cmp #$0d             // $42AD  C9 0D
        beq $42c0            // $42AF  F0 0F
        iny                  // $42B1  C8
        cpy #$50             // $42B2  C0 50
        bne $42a7            // $42B4  D0 F1
        jsr $ffcf            // $42B6  20 CF FF  CHRIN
        cmp #$0d             // $42B9  C9 0D
        bne $42b6            // $42BB  D0 F9
        jmp $4316            // $42BD  4C 16 43
        lda #$00             // $42C0  A9 00
        sta $08f1,y          // $42C2  99 F1 08
        cpy #$00             // $42C5  C0 00
        bne $42cc            // $42C7  D0 03
        jmp $4316            // $42C9  4C 16 43
        sty $08d6            // $42CC  8C D6 08
        lda #$0f             // $42CF  A9 0F
        ldx #$08             // $42D1  A2 08
        ldy #$0f             // $42D3  A0 0F
        jsr $ffba            // $42D5  20 BA FF  SETLFS
        lda $08d6            // $42D8  AD D6 08
        ldx #$f1             // $42DB  A2 F1
        ldy #$08             // $42DD  A0 08
        jsr $ffbd            // $42DF  20 BD FF  SETNAM
        jsr $ffc0            // $42E2  20 C0 FF  OPEN
        lda #$0f             // $42E5  A9 0F
        jsr $ffc3            // $42E7  20 C3 FF  CLOSE
        jsr $ffe7            // $42EA  20 E7 FF
        jmp $430e            // $42ED  4C 0E 43
        // data $42F0-$430D (30 bytes)
        .byte $93,$1E,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$45,$4E
        .byte $54,$45,$52,$20,$43,$4F,$4D,$4D,$41,$4E,$44,$3A,$20,$00
        lda #$01             // $430E  A9 01
        sta $07f6            // $4310  8D F6 07
        jsr $0961            // $4313  20 61 09
        lda #$00             // $4316  A9 00
        sta $d020            // $4318  8D 20 D0  border
        sta $d021            // $431B  8D 21 D0  background
        lda #$0b             // $431E  A9 0B
        sta $d011            // $4320  8D 11 D0  VIC ctrl1
        jsr $0958            // $4323  20 58 09
        lda #$1b             // $4326  A9 1B
        sta $d011            // $4328  8D 11 D0  VIC ctrl1
        lda $07f7            // $432B  AD F7 07
        cmp #$80             // $432E  C9 80
        bne $433d            // $4330  D0 0B
        lda #$00             // $4332  A9 00
        sta $07f7            // $4334  8D F7 07
        jsr $3974            // $4337  20 74 39
        jmp $4345            // $433A  4C 45 43
        lda #$80             // $433D  A9 80
        sta $07f7            // $433F  8D F7 07
        jsr $3974            // $4342  20 74 39
        lda $0817            // $4345  AD 17 08
        cmp #$00             // $4348  C9 00
        beq $4356            // $434A  F0 0A
        lda #$00             // $434C  A9 00
        sta $02              // $434E  85 02
        jsr $43a8            // $4350  20 A8 43
        jmp $435d            // $4353  4C 5D 43
        lda #$7b             // $4356  A9 7B
        sta $02              // $4358  85 02
        jsr $43a8            // $435A  20 A8 43
        ldx #$92             // $435D  A2 92
        ldy #$43             // $435F  A0 43
        jsr $32ca            // $4361  20 CA 32
        lda #$00             // $4364  A9 00
        sta $092c            // $4366  8D 2C 09
        jsr $43e2            // $4369  20 E2 43
        lda $0334            // $436C  AD 34 03
        cmp #$df             // $436F  C9 DF
        bne $4381            // $4371  D0 0E
        lda #$cf             // $4373  A9 CF
        sta $0334            // $4375  8D 34 03
        sta $0811            // $4378  8D 11 08
        jsr $401d            // $437B  20 1D 40
        jmp $438f            // $437E  4C 8F 43
        cmp #$de             // $4381  C9 DE
        bne $438a            // $4383  D0 05
        lda #$df             // $4385  A9 DF
        jmp $4375            // $4387  4C 75 43
        lda #$de             // $438A  A9 DE
        jmp $4375            // $438C  4C 75 43
        jmp $4415            // $438F  4C 15 44
        // data $4392-$43A7 (22 bytes)
        .byte $13,$11,$11,$11,$11,$11,$11,$11,$1E,$00,$0D,$0F,$0E,$0F,$20,$20
        .byte $13,$14,$05,$12,$05,$0F
        lda $02              // $43A8  A5 02
        cmp #$7b             // $43AA  C9 7B
        bne $43c8            // $43AC  D0 1A
        lda #$00             // $43AE  A9 00
        sta $02              // $43B0  85 02
        sta $0817            // $43B2  8D 17 08
        ldy #$00             // $43B5  A0 00
        lda #$06             // $43B7  A9 06
        sta $db61,y          // $43B9  99 61 DB
        lda $439c,y          // $43BC  B9 9C 43
        sta $0761,y          // $43BF  99 61 07
        iny                  // $43C2  C8
        cpy #$06             // $43C3  C0 06
        bne $43b7            // $43C5  D0 F0
        rts                  // $43C7  60
        lda #$7b             // $43C8  A9 7B
        sta $02              // $43CA  85 02
        sta $0817            // $43CC  8D 17 08
        ldy #$00             // $43CF  A0 00
        lda #$02             // $43D1  A9 02
        sta $db61,y          // $43D3  99 61 DB
        lda $43a2,y          // $43D6  B9 A2 43
        sta $0761,y          // $43D9  99 61 07
        iny                  // $43DC  C8
        cpy #$06             // $43DD  C0 06
        bne $43d1            // $43DF  D0 F0
        rts                  // $43E1  60
        lda $0818            // $43E2  AD 18 08
        cmp #$00             // $43E5  C9 00
        beq $43fc            // $43E7  F0 13
        ldy #$00             // $43E9  A0 00
        lda #$0a             // $43EB  A9 0A
        sta $d982,y          // $43ED  99 82 D9
        lda $440f,y          // $43F0  B9 0F 44
        sta $0582,y          // $43F3  99 82 05
        iny                  // $43F6  C8
        cpy #$03             // $43F7  C0 03
        bne $43eb            // $43F9  D0 F0
        rts                  // $43FB  60
        ldy #$00             // $43FC  A0 00
        lda #$0d             // $43FE  A9 0D
        sta $d982,y          // $4400  99 82 D9
        lda $4412,y          // $4403  B9 12 44
        sta $0582,y          // $4406  99 82 05
        iny                  // $4409  C8
        cpy #$03             // $440A  C0 03
        bne $43fe            // $440C  D0 F0
        rts                  // $440E  60
        // data $440F-$4414 (6 bytes)
        .byte $0F,$0E,$20,$0F,$06,$06
        ldy $0819            // $4415  AC 19 08
        dey                  // $4418  88
        dey                  // $4419  88
        dey                  // $441A  88
        dey                  // $441B  88
        dey                  // $441C  88
        lda #$00             // $441D  A9 00
        sta $092a            // $441F  8D 2A 09
        lda $092a            // $4422  AD 2A 09
        cmp #$05             // $4425  C9 05
        bne $4443            // $4427  D0 1A
        lda #$1d             // $4429  A9 1D
        jsr $ffd2            // $442B  20 D2 FF  CHROUT
        lda #$05             // $442E  A9 05
        jsr $ffd2            // $4430  20 D2 FF  CHROUT
        lda $cd00,y          // $4433  B9 00 CD
        jsr $ffd2            // $4436  20 D2 FF  CHROUT
        lda #$9d             // $4439  A9 9D
        jsr $ffd2            // $443B  20 D2 FF  CHROUT
        lda #$9d             // $443E  A9 9D
        jsr $ffd2            // $4440  20 D2 FF  CHROUT
        lda #$1d             // $4443  A9 1D
        jsr $ffd2            // $4445  20 D2 FF  CHROUT
        lda #$1d             // $4448  A9 1D
        jsr $ffd2            // $444A  20 D2 FF  CHROUT
        lda #$1d             // $444D  A9 1D
        jsr $ffd2            // $444F  20 D2 FF  CHROUT
        lda $cc00,y          // $4452  B9 00 CC
        jsr $ffd2            // $4455  20 D2 FF  CHROUT
        sty $092b            // $4458  8C 2B 09
        tya                  // $445B  98
        tax                  // $445C  AA
        jsr $3858            // $445D  20 58 38
        ldy #$00             // $4460  A0 00
        lda $08d9,y          // $4462  B9 D9 08
        cmp #$00             // $4465  C9 00
        beq $4470            // $4467  F0 07
        jsr $ffd2            // $4469  20 D2 FF  CHROUT
        iny                  // $446C  C8
        jmp $4462            // $446D  4C 62 44
        lda #$20             // $4470  A9 20
        cpy #$0c             // $4472  C0 0C
        beq $447d            // $4474  F0 07
        jsr $ffd2            // $4476  20 D2 FF  CHROUT
        iny                  // $4479  C8
        jmp $4470            // $447A  4C 70 44
        lda $092a            // $447D  AD 2A 09
        cmp #$05             // $4480  C9 05
        bne $4492            // $4482  D0 0E
        lda #$1d             // $4484  A9 1D
        jsr $ffd2            // $4486  20 D2 FF  CHROUT
        ldy $092b            // $4489  AC 2B 09
        lda $ce00,y          // $448C  B9 00 CE
        jsr $ffd2            // $448F  20 D2 FF  CHROUT
        lda #$1e             // $4492  A9 1E
        jsr $ffd2            // $4494  20 D2 FF  CHROUT
        lda #$0d             // $4497  A9 0D
        jsr $ffd2            // $4499  20 D2 FF  CHROUT
        ldy $092a            // $449C  AC 2A 09
        iny                  // $449F  C8
        cpy #$0a             // $44A0  C0 0A
        beq $44ae            // $44A2  F0 0A
        sty $092a            // $44A4  8C 2A 09
        ldy $092b            // $44A7  AC 2B 09
        iny                  // $44AA  C8
        jmp $4422            // $44AB  4C 22 44
        ldy #$00             // $44AE  A0 00
        lda #$91             // $44B0  A9 91
        jsr $ffd2            // $44B2  20 D2 FF  CHROUT
        iny                  // $44B5  C8
        cpy #$0b             // $44B6  C0 0B
        bne $44b0            // $44B8  D0 F6
        lda #$1e             // $44BA  A9 1E
        jsr $ffd2            // $44BC  20 D2 FF  CHROUT
        lda #$0d             // $44BF  A9 0D
        jsr $ffd2            // $44C1  20 D2 FF  CHROUT
        lda #$00             // $44C4  A9 00
        sta $c6              // $44C6  85 C6
        jsr $ffe4            // $44C8  20 E4 FF  GETIN
        cmp #$00             // $44CB  C9 00
        beq $44c8            // $44CD  F0 F9
        sta $08ef            // $44CF  8D EF 08
        cmp #$8a             // $44D2  C9 8A
        bne $44f3            // $44D4  D0 1D
        lda $0818            // $44D6  AD 18 08
        cmp #$00             // $44D9  C9 00
        beq $44e8            // $44DB  F0 0B
        lda #$00             // $44DD  A9 00
        sta $0818            // $44DF  8D 18 08
        jsr $43e2            // $44E2  20 E2 43
        jmp $44c4            // $44E5  4C C4 44
        lda #$80             // $44E8  A9 80
        sta $0818            // $44EA  8D 18 08
        jsr $43e2            // $44ED  20 E2 43
        jmp $44c4            // $44F0  4C C4 44
        lda #$00             // $44F3  A9 00
        sta $c6              // $44F5  85 C6
        sta $092d            // $44F7  8D 2D 09
        lda $08ef            // $44FA  AD EF 08
        cmp #$85             // $44FD  C9 85
        bne $451a            // $44FF  D0 19
        ldx $0819            // $4501  AE 19 08
        stx $08ee            // $4504  8E EE 08
        jsr $3858            // $4507  20 58 38
        ldy #$00             // $450A  A0 00
        lda $08d9,y          // $450C  B9 D9 08
        sta $0880,y          // $450F  99 80 08
        iny                  // $4512  C8
        cmp #$00             // $4513  C9 00
        bne $450c            // $4515  D0 F5
        jmp $46f4            // $4517  4C F4 46
        cmp #$50             // $451A  C9 50
        beq $4501            // $451C  F0 E3
        lda $08ef            // $451E  AD EF 08
        cmp #$91             // $4521  C9 91
        bne $4528            // $4523  D0 03
        jmp $46c0            // $4525  4C C0 46
        cmp #$11             // $4528  C9 11
        bne $452f            // $452A  D0 03
        jmp $46d3            // $452C  4C D3 46
        cmp #$13             // $452F  C9 13
        bne $453b            // $4531  D0 08
        lda #$05             // $4533  A9 05
        sta $0819            // $4535  8D 19 08
        jmp $4415            // $4538  4C 15 44
        cmp #$93             // $453B  C9 93
        bne $454e            // $453D  D0 0F
        ldx $081a            // $453F  AE 1A 08
        dex                  // $4542  CA
        dex                  // $4543  CA
        dex                  // $4544  CA
        dex                  // $4545  CA
        dex                  // $4546  CA
        dex                  // $4547  CA
        stx $0819            // $4548  8E 19 08
        jmp $4415            // $454B  4C 15 44
        cmp #$2b             // $454E  C9 2B
        beq $4555            // $4550  F0 03
        jmp $4579            // $4552  4C 79 45
        jmp $4558            // $4555  4C 58 45
        ldx $081a            // $4558  AE 1A 08
        ldy #$00             // $455B  A0 00
        dex                  // $455D  CA
        iny                  // $455E  C8
        cpy #$0b             // $455F  C0 0B
        bne $455d            // $4561  D0 FA
        clc                  // $4563  18
        txa                  // $4564  8A
        cmp $0819            // $4565  CD 19 08
        bcs $456d            // $4568  B0 03
        jmp $44c4            // $456A  4C C4 44
        lda #$05             // $456D  A9 05
        clc                  // $456F  18
        adc $0819            // $4570  6D 19 08
        sta $0819            // $4573  8D 19 08
        jmp $4415            // $4576  4C 15 44
        cmp #$2d             // $4579  C9 2D
        bne $4595            // $457B  D0 18
        lda $0819            // $457D  AD 19 08
        cmp #$0a             // $4580  C9 0A
        bcs $4587            // $4582  B0 03
        jmp $44c4            // $4584  4C C4 44
        ldx $0819            // $4587  AE 19 08
        dex                  // $458A  CA
        dex                  // $458B  CA
        dex                  // $458C  CA
        dex                  // $458D  CA
        dex                  // $458E  CA
        stx $0819            // $458F  8E 19 08
        jmp $4415            // $4592  4C 15 44
        cmp #$86             // $4595  C9 86
        bne $45a4            // $4597  D0 0B
        lda #$05             // $4599  A9 05
        sta $0819            // $459B  8D 19 08
        jsr $38b1            // $459E  20 B1 38
        jmp $430e            // $45A1  4C 0E 43
        cmp #$87             // $45A4  C9 87
        bne $45b5            // $45A6  D0 0D
        lda #$93             // $45A8  A9 93
        jsr $ffd2            // $45AA  20 D2 FF  CHROUT
        lda #$00             // $45AD  A9 00
        sta $092e            // $45AF  8D 2E 09
        jmp $30c3            // $45B2  4C C3 30
        cmp #$43             // $45B5  C9 43
        bne $45bc            // $45B7  D0 03
        jmp $429e            // $45B9  4C 9E 42
        cmp #$44             // $45BC  C9 44
        bne $45c3            // $45BE  D0 03
        jmp $4174            // $45C0  4C 74 41
        cmp #$5f             // $45C3  C9 5F
        bne $45ca            // $45C5  D0 03
        jmp $4204            // $45C7  4C 04 42
        cmp #$88             // $45CA  C9 88
        bne $45d4            // $45CC  D0 06
        jsr $38b1            // $45CE  20 B1 38
        jmp $430e            // $45D1  4C 0E 43
        cmp #$8b             // $45D4  C9 8B
        bne $45ea            // $45D6  D0 12
        lda #$00             // $45D8  A9 00
        sta $092e            // $45DA  8D 2E 09
        ldy #$00             // $45DD  A0 00
        sta $cc00,y          // $45DF  99 00 CC
        iny                  // $45E2  C8
        cpy #$9b             // $45E3  C0 9B
        bne $45df            // $45E5  D0 F8
        jmp $4415            // $45E7  4C 15 44
        cmp #$8c             // $45EA  C9 8C
        bne $45f1            // $45EC  D0 03
        jmp $4130            // $45EE  4C 30 41
        cmp #$41             // $45F1  C9 41
        bne $45fb            // $45F3  D0 06
        jsr $401d            // $45F5  20 1D 40
        jmp $44c4            // $45F8  4C C4 44
        cmp #$4b             // $45FB  C9 4B
        bne $4605            // $45FD  D0 06
        jsr $3974            // $45FF  20 74 39
        jmp $44c4            // $4602  4C C4 44
        cmp #$89             // $4605  C9 89
        bne $460c            // $4607  D0 03
        jmp $3901            // $4609  4C 01 39
        cmp #$52             // $460C  C9 52
        bne $463b            // $460E  D0 2B
        lda $092e            // $4610  AD 2E 09
        cmp #$80             // $4613  C9 80
        beq $461a            // $4615  F0 03
        jmp $44c4            // $4617  4C C4 44
        ldy #$00             // $461A  A0 00
        lda $0880,y          // $461C  B9 80 08
        cmp #$00             // $461F  C9 00
        beq $4627            // $4621  F0 04
        iny                  // $4623  C8
        jmp $461c            // $4624  4C 1C 46
        dey                  // $4627  88
        dey                  // $4628  88
        dey                  // $4629  88
        dey                  // $462A  88
        lda #$00             // $462B  A9 00
        sta $0880,y          // $462D  99 80 08
        lda #$80             // $4630  A9 80
        sta $092d            // $4632  8D 2D 09
        jsr $482e            // $4635  20 2E 48
        jmp $4690            // $4638  4C 90 46
        cmp #$0d             // $463B  C9 0D
        bne $4642            // $463D  D0 03
        jmp $46a6            // $463F  4C A6 46
        cmp #$4d             // $4642  C9 4D
        bne $464c            // $4644  D0 06
        jsr $43a8            // $4646  20 A8 43
        jmp $44c4            // $4649  4C C4 44
        cmp #$20             // $464C  C9 20
        bne $4660            // $464E  D0 10
        ldy $0819            // $4650  AC 19 08
        lda $ce00,y          // $4653  B9 00 CE
        cmp #$36             // $4656  C9 36
        bne $465d            // $4658  D0 03
        jmp $44c4            // $465A  4C C4 44
        jmp $513b            // $465D  4C 3B 51
        cmp #$31             // $4660  C9 31
        beq $4687            // $4662  F0 23
        cmp #$32             // $4664  C9 32
        beq $4687            // $4666  F0 1F
        cmp #$33             // $4668  C9 33
        beq $4687            // $466A  F0 1B
        cmp #$34             // $466C  C9 34
        beq $4687            // $466E  F0 17
        cmp #$35             // $4670  C9 35
        beq $4687            // $4672  F0 13
        cmp #$36             // $4674  C9 36
        beq $4687            // $4676  F0 0F
        cmp #$37             // $4678  C9 37
        beq $4687            // $467A  F0 0B
        cmp #$38             // $467C  C9 38
        beq $4687            // $467E  F0 07
        cmp #$39             // $4680  C9 39
        beq $4687            // $4682  F0 03
        jmp $44c4            // $4684  4C C4 44
        ldy $0819            // $4687  AC 19 08
        sta $cd00,y          // $468A  99 00 CD
        jmp $4415            // $468D  4C 15 44
        lda $08ef            // $4690  AD EF 08
        cmp #$87             // $4693  C9 87
        beq $46a3            // $4695  F0 0C
        lda $0818            // $4697  AD 18 08
        cmp #$00             // $469A  C9 00
        beq $46a3            // $469C  F0 05
        lda #$52             // $469E  A9 52
        jmp $460c            // $46A0  4C 0C 46
        jmp $430e            // $46A3  4C 0E 43
        ldy $0819            // $46A6  AC 19 08
        lda $cc00,y          // $46A9  B9 00 CC
        cmp #$00             // $46AC  C9 00
        beq $46b8            // $46AE  F0 08
        lda #$00             // $46B0  A9 00
        sta $cc00,y          // $46B2  99 00 CC
        jmp $4415            // $46B5  4C 15 44
        lda #$12             // $46B8  A9 12
        sta $cc00,y          // $46BA  99 00 CC
        jmp $4415            // $46BD  4C 15 44
        ldy $0819            // $46C0  AC 19 08
        dey                  // $46C3  88
        cpy #$04             // $46C4  C0 04
        bne $46cd            // $46C6  D0 05
        ldy #$05             // $46C8  A0 05
        jmp $44c4            // $46CA  4C C4 44
        sty $0819            // $46CD  8C 19 08
        jmp $4415            // $46D0  4C 15 44
        ldy $0819            // $46D3  AC 19 08
        iny                  // $46D6  C8
        ldx $081a            // $46D7  AE 1A 08
        dex                  // $46DA  CA
        dex                  // $46DB  CA
        dex                  // $46DC  CA
        dex                  // $46DD  CA
        dex                  // $46DE  CA
        stx $08d6            // $46DF  8E D6 08
        cpy $08d6            // $46E2  CC D6 08
        bne $46ee            // $46E5  D0 07
        dex                  // $46E7  CA
        stx $0819            // $46E8  8E 19 08
        jmp $44c4            // $46EB  4C C4 44
        sty $0819            // $46EE  8C 19 08
        jmp $4415            // $46F1  4C 15 44
        ldy #$00             // $46F4  A0 00
        lda $05e3,y          // $46F6  B9 E3 05
        clc                  // $46F9  18
        cmp #$80             // $46FA  C9 80
        bcs $4707            // $46FC  B0 09
        clc                  // $46FE  18
        adc #$80             // $46FF  69 80
        sta $05e3,y          // $4701  99 E3 05
        jmp $470d            // $4704  4C 0D 47
        sec                  // $4707  38
        sbc #$80             // $4708  E9 80
        sta $05e3,y          // $470A  99 E3 05
        iny                  // $470D  C8
        cpy #$0c             // $470E  C0 0C
        bne $46f6            // $4710  D0 E4
        lda #$01             // $4712  A9 01
        sta $07f6            // $4714  8D F6 07
        ldx #$00             // $4717  A2 00
        ldy #$00             // $4719  A0 00
        lda $28              // $471B  A5 28
        sta $28              // $471D  85 28
        iny                  // $471F  C8
        bne $471b            // $4720  D0 F9
        inx                  // $4722  E8
        bne $471b            // $4723  D0 F6
        jsr $0961            // $4725  20 61 09
        jsr $482e            // $4728  20 2E 48
        lda $08ef            // $472B  AD EF 08
        cmp #$87             // $472E  C9 87
        bne $4735            // $4730  D0 03
        jmp $430e            // $4732  4C 0E 43
        lda $0818            // $4735  AD 18 08
        cmp #$80             // $4738  C9 80
        beq $473f            // $473A  F0 03
        jmp $430e            // $473C  4C 0E 43
        lda #$52             // $473F  A9 52
        jmp $460c            // $4741  4C 0C 46
        lda #$00             // $4744  A9 00
        sta $07ed            // $4746  8D ED 07
        lda #$08             // $4749  A9 08
        tax                  // $474B  AA
        tay                  // $474C  A8
        jsr $ffba            // $474D  20 BA FF  SETLFS
        ldy #$02             // $4750  A0 02
        lda #$30             // $4752  A9 30
        sta $08f1            // $4754  8D F1 08
        lda #$3a             // $4757  A9 3A
        sta $08f2            // $4759  8D F2 08
        lda $087e,y          // $475C  B9 7E 08
        sta $08f1,y          // $475F  99 F1 08
        iny                  // $4762  C8
        cmp #$00             // $4763  C9 00
        bne $475c            // $4765  D0 F5
        dey                  // $4767  88
        dey                  // $4768  88
        dey                  // $4769  88
        dey                  // $476A  88
        lda #$57             // $476B  A9 57
        sta $08f1,y          // $476D  99 F1 08
        iny                  // $4770  C8
        lda #$44             // $4771  A9 44
        sta $08f1,y          // $4773  99 F1 08
        iny                  // $4776  C8
        lda #$53             // $4777  A9 53
        sta $08f1,y          // $4779  99 F1 08
        iny                  // $477C  C8
        lda #$2c             // $477D  A9 2C
        sta $08f1,y          // $477F  99 F1 08
        iny                  // $4782  C8
        lda #$50             // $4783  A9 50
        sta $08f1,y          // $4785  99 F1 08
        iny                  // $4788  C8
        lda #$2c             // $4789  A9 2C
        sta $08f1,y          // $478B  99 F1 08
        iny                  // $478E  C8
        lda #$52             // $478F  A9 52
        sta $08f1,y          // $4791  99 F1 08
        iny                  // $4794  C8
        lda #$00             // $4795  A9 00
        sta $08f1,y          // $4797  99 F1 08
        tya                  // $479A  98
        ldx #$f1             // $479B  A2 F1
        ldy #$08             // $479D  A0 08
        jsr $ffbd            // $479F  20 BD FF  SETNAM
        jsr $ffc0            // $47A2  20 C0 FF  OPEN
        ldx #$08             // $47A5  A2 08
        jsr $ffc6            // $47A7  20 C6 FF  CHKIN
        lda $0335            // $47AA  AD 35 03
        sta $69              // $47AD  85 69
        lda $0336            // $47AF  AD 36 03
        sta $6a              // $47B2  85 6A
        jsr $ffe4            // $47B4  20 E4 FF  GETIN
        ldy #$00             // $47B7  A0 00
        sta ($69),y          // $47B9  91 69
        jsr $ffb7            // $47BB  20 B7 FF  CLRCHN
        cmp #$00             // $47BE  C9 00
        beq $47c8            // $47C0  F0 06
        lda #$08             // $47C2  A9 08
        jsr $ffc3            // $47C4  20 C3 FF  CLOSE
        rts                  // $47C7  60
        jsr $095e            // $47C8  20 5E 09
        lda #$08             // $47CB  A9 08
        jsr $ffc3            // $47CD  20 C3 FF  CLOSE
        lda $c4              // $47D0  A5 C4
        cmp #$00             // $47D2  C9 00
        bne $47dc            // $47D4  D0 06
        lda #$00             // $47D6  A9 00
        sta $07ed            // $47D8  8D ED 07
        rts                  // $47DB  60
        lda #$80             // $47DC  A9 80
        sta $07ed            // $47DE  8D ED 07
        rts                  // $47E1  60
        stx $08d6            // $47E2  8E D6 08
        lda #$00             // $47E5  A9 00
        sta $08d7            // $47E7  8D D7 08
        sta $08d8            // $47EA  8D D8 08
        ldy #$00             // $47ED  A0 00
        clc                  // $47EF  18
        lda #$0f             // $47F0  A9 0F
        adc $08d7            // $47F2  6D D7 08
        sta $08d7            // $47F5  8D D7 08
        lda #$00             // $47F8  A9 00
        adc $08d8            // $47FA  6D D8 08
        sta $08d8            // $47FD  8D D8 08
        iny                  // $4800  C8
        cpy $08d6            // $4801  CC D6 08
        bne $47ef            // $4804  D0 E9
        clc                  // $4806  18
        lda #$00             // $4807  A9 00
        adc $08d7            // $4809  6D D7 08
        sta $63              // $480C  85 63
        lda #$e0             // $480E  A9 E0
        adc $08d8            // $4810  6D D8 08
        sta $64              // $4813  85 64
        lda $01              // $4815  A5 01
        tax                  // $4817  AA
        sei                  // $4818  78
        lda #$00             // $4819  A9 00
        sta $01              // $481B  85 01
        ldy #$00             // $481D  A0 00
        lda ($63),y          // $481F  B1 63
        sta $0935,y          // $4821  99 35 09
        iny                  // $4824  C8
        cmp #$00             // $4825  C9 00
        bne $481f            // $4827  D0 F6
        txa                  // $4829  8A
        sta $01              // $482A  85 01
        cli                  // $482C  58
        rts                  // $482D  60
        lda #$00             // $482E  A9 00
        sta $d020            // $4830  8D 20 D0  border
        sta $d021            // $4833  8D 21 D0  background
        lda #$0b             // $4836  A9 0B
        sta $d011            // $4838  8D 11 D0  VIC ctrl1
        jsr $095b            // $483B  20 5B 09
        lda #$1b             // $483E  A9 1B
        sta $d011            // $4840  8D 11 D0  VIC ctrl1
        ldx #$75             // $4843  A2 75
        ldy #$36             // $4845  A0 36
        jsr $32ca            // $4847  20 CA 32
        ldy #$00             // $484A  A0 00
        lda $0880,y          // $484C  B9 80 08
        cmp #$00             // $484F  C9 00
        beq $485a            // $4851  F0 07
        jsr $ffd2            // $4853  20 D2 FF  CHROUT
        iny                  // $4856  C8
        jmp $484c            // $4857  4C 4C 48
        lda #$0d             // $485A  A9 0D
        jsr $ffd2            // $485C  20 D2 FF  CHROUT
        lda $092d            // $485F  AD 2D 09
        cmp #$00             // $4862  C9 00
        beq $4869            // $4864  F0 03
        jmp $4904            // $4866  4C 04 49
        lda #$00             // $4869  A9 00
        sta $0914            // $486B  8D 14 09
        sta $0953            // $486E  8D 53 09
        lda #$5c             // $4871  A9 5C
        sta $0915            // $4873  8D 15 09
        sta $0954            // $4876  8D 54 09
        lda #$00             // $4879  A9 00
        sta $094c            // $487B  8D 4C 09
        sta $094e            // $487E  8D 4E 09
        sta $07ed            // $4881  8D ED 07
        lda #$01             // $4884  A9 01
        ldy #$00             // $4886  A0 00
        sta $daab,y          // $4888  99 AB DA
        iny                  // $488B  C8
        cpy #$22             // $488C  C0 22
        bne $4888            // $488E  D0 F8
        jsr $54fd            // $4890  20 FD 54
        ldy #$00             // $4893  A0 00
        lda #$03             // $4895  A9 03
        sta $dad3,y          // $4897  99 D3 DA
        lda #$0e             // $489A  A9 0E
        sta $dafb,y          // $489C  99 FB DA
        iny                  // $489F  C8
        cpy #$22             // $48A0  C0 22
        bne $4895            // $48A2  D0 F1
        jsr $4082            // $48A4  20 82 40
        lda $0916            // $48A7  AD 16 09
        cmp #$63             // $48AA  C9 63
        bne $48b4            // $48AC  D0 06
        lda #$00             // $48AE  A9 00
        sta $092e            // $48B0  8D 2E 09
        rts                  // $48B3  60
        lda #$80             // $48B4  A9 80
        sta $092e            // $48B6  8D 2E 09
        ldy #$00             // $48B9  A0 00
        lda #$04             // $48BB  A9 04
        sta $db23,y          // $48BD  99 23 DB
        iny                  // $48C0  C8
        cpy #$22             // $48C1  C0 22
        bne $48bd            // $48C3  D0 F8
        lda $0811            // $48C5  AD 11 08
        cmp #$cf             // $48C8  C9 CF
        beq $48cf            // $48CA  F0 03
        jsr $4e56            // $48CC  20 56 4E
        lda #$0f             // $48CF  A9 0F
        ldx #$08             // $48D1  A2 08
        ldy #$0f             // $48D3  A0 0F
        jsr $ffba            // $48D5  20 BA FF  SETLFS
        lda #$00             // $48D8  A9 00
        jsr $ffbd            // $48DA  20 BD FF  SETNAM
        jsr $ffc0            // $48DD  20 C0 FF  OPEN
        ldy #$00             // $48E0  A0 00
        lda #$05             // $48E2  A9 05
        sta $db4b,y          // $48E4  99 4B DB
        iny                  // $48E7  C8
        cpy #$22             // $48E8  C0 22
        bne $48e4            // $48EA  D0 F8
        jsr $4744            // $48EC  20 44 47
        ldx #$0f             // $48EF  A2 0F
        jsr $ffc6            // $48F1  20 C6 FF  CHKIN
        ldy #$00             // $48F4  A0 00
        jsr $ffe4            // $48F6  20 E4 FF  GETIN
        iny                  // $48F9  C8
        bne $48f6            // $48FA  D0 FA
        lda #$0f             // $48FC  A9 0F
        jsr $ffc3            // $48FE  20 C3 FF  CLOSE
        jsr $ffe7            // $4901  20 E7 FF
        ldy #$00             // $4904  A0 00
        lda #$20             // $4906  A9 20
        sta $06ab,y          // $4908  99 AB 06
        sta $06d3,y          // $490B  99 D3 06
        sta $06fb,y          // $490E  99 FB 06
        sta $0723,y          // $4911  99 23 07
        sta $074b,y          // $4914  99 4B 07
        iny                  // $4917  C8
        cpy #$21             // $4918  C0 21
        bne $4908            // $491A  D0 EC
        lda $092d            // $491C  AD 2D 09
        cmp #$00             // $491F  C9 00
        beq $4945            // $4921  F0 22
        ldy #$00             // $4923  A0 00
        lda $0880,y          // $4925  B9 80 08
        iny                  // $4928  C8
        cmp #$00             // $4929  C9 00
        bne $4925            // $492B  D0 F8
        dey                  // $492D  88
        lda #$20             // $492E  A9 20
        sta $0880,y          // $4930  99 80 08
        iny                  // $4933  C8
        sta $0880,y          // $4934  99 80 08
        iny                  // $4937  C8
        sta $0880,y          // $4938  99 80 08
        iny                  // $493B  C8
        sta $0880,y          // $493C  99 80 08
        iny                  // $493F  C8
        lda #$00             // $4940  A9 00
        sta $0880,y          // $4942  99 80 08
        ldx #$3c             // $4945  A2 3C
        ldy #$4e             // $4947  A0 4E
        jsr $32ca            // $4949  20 CA 32
        lda $094c            // $494C  AD 4C 09
        cmp #$80             // $494F  C9 80
        bne $4956            // $4951  D0 03
        jsr $2a19            // $4953  20 19 2A
        jsr $1f22            // $4956  20 22 1F
        ldx $0953            // $4959  AE 53 09
        ldy $0954            // $495C  AC 54 09
        jsr $1f39            // $495F  20 39 1F
        dec $01              // $4962  C6 01
        stx $67              // $4964  86 67
        sty $68              // $4966  84 68
        lda #$00             // $4968  A9 00
        sta $092f            // $496A  8D 2F 09
        sta $0930            // $496D  8D 30 09
        sta $0931            // $4970  8D 31 09
        sta $094b            // $4973  8D 4B 09
        lda #$80             // $4976  A9 80
        sta $d412            // $4978  8D 12 D4
        lda #$ff             // $497B  A9 FF
        sta $d40e            // $497D  8D 0E D4
        sta $d40f            // $4980  8D 0F D4
        ldy #$00             // $4983  A0 00
        lda ($67),y          // $4985  B1 67
        clc                  // $4987  18
        cmp #$60             // $4988  C9 60
        bcs $4996            // $498A  B0 0A
        clc                  // $498C  18
        cmp #$20             // $498D  C9 20
        bcc $4996            // $498F  90 05
        lda #$80             // $4991  A9 80
        sta $0931            // $4993  8D 31 09
        lda $d41b            // $4996  AD 1B D4
        and #$0f             // $4999  29 0F
        cmp #$00             // $499B  C9 00
        beq $4996            // $499D  F0 F7
        sta $0286            // $499F  8D 86 02
        lda ($67),y          // $49A2  B1 67
        cmp #$00             // $49A4  C9 00
        bne $49b7            // $49A6  D0 0F
        tya                  // $49A8  98
        clc                  // $49A9  18
        adc $67              // $49AA  65 67
        sta $67              // $49AC  85 67
        lda #$00             // $49AE  A9 00
        adc $68              // $49B0  65 68
        sta $68              // $49B2  85 68
        jmp $4a4b            // $49B4  4C 4B 4A
        cmp #$90             // $49B7  C9 90
        bne $49bd            // $49B9  D0 02
        lda #$05             // $49BB  A9 05
        jsr $ffd2            // $49BD  20 D2 FF  CHROUT
        lda ($67),y          // $49C0  B1 67
        cmp #$0d             // $49C2  C9 0D
        bne $49f9            // $49C4  D0 33
        ldx $094b            // $49C6  AE 4B 09
        inx                  // $49C9  E8
        stx $094b            // $49CA  8E 4B 09
        cpx #$05             // $49CD  E0 05
        bne $49d9            // $49CF  D0 08
        iny                  // $49D1  C8
        lda #$00             // $49D2  A9 00
        sta ($67),y          // $49D4  91 67
        jmp $49a2            // $49D6  4C A2 49
        lda #$00             // $49D9  A9 00
        sta $0930            // $49DB  8D 30 09
        ldx $092f            // $49DE  AE 2F 09
        inx                  // $49E1  E8
        stx $092f            // $49E2  8E 2F 09
        lda #$1d             // $49E5  A9 1D
        jsr $ffd2            // $49E7  20 D2 FF  CHROUT
        lda #$1d             // $49EA  A9 1D
        jsr $ffd2            // $49EC  20 D2 FF  CHROUT
        lda #$1d             // $49EF  A9 1D
        jsr $ffd2            // $49F1  20 D2 FF  CHROUT
        lda #$1d             // $49F4  A9 1D
        jsr $ffd2            // $49F6  20 D2 FF  CHROUT
        lda $092f            // $49F9  AD 2F 09
        cmp #$02             // $49FC  C9 02
        bne $4a0a            // $49FE  D0 0A
        lda $0930            // $4A00  AD 30 09
        cmp #$00             // $4A03  C9 00
        bne $4a0a            // $4A05  D0 03
        jmp $4a18            // $4A07  4C 18 4A
        lda $092f            // $4A0A  AD 2F 09
        cmp #$04             // $4A0D  C9 04
        bne $4a22            // $4A0F  D0 11
        lda $0930            // $4A11  AD 30 09
        cmp #$00             // $4A14  C9 00
        bne $4a22            // $4A16  D0 0A
        lda #$91             // $4A18  A9 91
        jsr $ffd2            // $4A1A  20 D2 FF  CHROUT
        lda #$01             // $4A1D  A9 01
        sta $0930            // $4A1F  8D 30 09
        lda ($67),y          // $4A22  B1 67
        cmp #$0d             // $4A24  C9 0D
        bne $4a3d            // $4A26  D0 15
        lda $0931            // $4A28  AD 31 09
        cmp #$00             // $4A2B  C9 00
        beq $4a3d            // $4A2D  F0 0E
        iny                  // $4A2F  C8
        beq $4a35            // $4A30  F0 03
        jmp $4996            // $4A32  4C 96 49
        ldx $68              // $4A35  A6 68
        inx                  // $4A37  E8
        stx $68              // $4A38  86 68
        jmp $4996            // $4A3A  4C 96 49
        iny                  // $4A3D  C8
        beq $4a43            // $4A3E  F0 03
        jmp $49a2            // $4A40  4C A2 49
        ldx $68              // $4A43  A6 68
        inx                  // $4A45  E8
        stx $68              // $4A46  86 68
        jmp $49a2            // $4A48  4C A2 49
        ldx $08ee            // $4A4B  AE EE 08
        inc $01              // $4A4E  E6 01
        jsr $47e2            // $4A50  20 E2 47
        ldy #$01             // $4A53  A0 01
        lda $0935,y          // $4A55  B9 35 09
        cmp $081b,y          // $4A58  D9 1B 08
        bne $4a65            // $4A5B  D0 08
        cmp #$00             // $4A5D  C9 00
        beq $4a68            // $4A5F  F0 07
        iny                  // $4A61  C8
        jmp $4a55            // $4A62  4C 55 4A
        jmp $4abf            // $4A65  4C BF 4A
        ldx #$01             // $4A68  A2 01
        lda #$4d             // $4A6A  A9 4D
        sta $08f1            // $4A6C  8D F1 08
        ldy #$01             // $4A6F  A0 01
        lda ($67),y          // $4A71  B1 67
        cmp #$4d             // $4A73  C9 4D
        bne $4a89            // $4A75  D0 12
        iny                  // $4A77  C8
        lda ($67),y          // $4A78  B1 67
        cmp #$41             // $4A7A  C9 41
        bne $4a89            // $4A7C  D0 0B
        iny                  // $4A7E  C8
        lda ($67),y          // $4A7F  B1 67
        cmp #$44             // $4A81  C9 44
        bne $4a89            // $4A83  D0 04
        iny                  // $4A85  C8
        jmp $4a8c            // $4A86  4C 8C 4A
        jmp $4abf            // $4A89  4C BF 4A
        ldx #$00             // $4A8C  A2 00
        lda $081b,x          // $4A8E  BD 1B 08
        sta $0935,x          // $4A91  9D 35 09
        lda ($67),y          // $4A94  B1 67
        sta $081b,x          // $4A96  9D 1B 08
        inx                  // $4A99  E8
        iny                  // $4A9A  C8
        cpx #$0e             // $4A9B  E0 0E
        bne $4a8e            // $4A9D  D0 EF
        lda $0811            // $4A9F  AD 11 08
        cmp #$cf             // $4AA2  C9 CF
        beq $4aaf            // $4AA4  F0 09
        ldy $08ee            // $4AA6  AC EE 08
        lda $081b            // $4AA9  AD 1B 08
        sta $ce00,y          // $4AAC  99 00 CE
        jsr $3817            // $4AAF  20 17 38
        ldy #$00             // $4AB2  A0 00
        lda $0935,y          // $4AB4  B9 35 09
        sta $081b,y          // $4AB7  99 1B 08
        iny                  // $4ABA  C8
        cpy #$0e             // $4ABB  C0 0E
        bne $4ab4            // $4ABD  D0 F5
        ldx $08ee            // $4ABF  AE EE 08
        jsr $47e2            // $4AC2  20 E2 47
        ldy $08ee            // $4AC5  AC EE 08
        lda $cd00,y          // $4AC8  B9 00 CD
        sec                  // $4ACB  38
        sbc #$30             // $4ACC  E9 30
        sta $0949            // $4ACE  8D 49 09
        lda #$ff             // $4AD1  A9 FF
        sta $d015            // $4AD3  8D 15 D0
        jmp $4b9d            // $4AD6  4C 9D 4B
        ldy #$00             // $4AD9  A0 00
        lda #$00             // $4ADB  A9 00
        sta $3fc0,y          // $4ADD  99 C0 3F
        sta $3f40,y          // $4AE0  99 40 3F
        sta $3f80,y          // $4AE3  99 80 3F
        iny                  // $4AE6  C8
        cpy #$40             // $4AE7  C0 40
        bne $4add            // $4AE9  D0 F2
        lda #$ff             // $4AEB  A9 FF
        sta $07fb            // $4AED  8D FB 07
        sta $07fc            // $4AF0  8D FC 07
        sta $07fd            // $4AF3  8D FD 07
        lda #$18             // $4AF6  A9 18
        sta $d00e            // $4AF8  8D 0E D0
        lda #$5a             // $4AFB  A9 5A
        sta $d00f            // $4AFD  8D 0F D0
        sta $d00d            // $4B00  8D 0D D0
        lda #$40             // $4B03  A9 40
        sta $d00c            // $4B05  8D 0C D0
        lda #$2c             // $4B08  A9 2C
        sta $d00a            // $4B0A  8D 0A D0
        lda #$18             // $4B0D  A9 18
        sta $d006            // $4B0F  8D 06 D0
        lda #$40             // $4B12  A9 40
        sta $d008            // $4B14  8D 08 D0
        lda #$44             // $4B17  A9 44
        sta $d007            // $4B19  8D 07 D0
        lda #$46             // $4B1C  A9 46
        sta $d009            // $4B1E  8D 09 D0
        lda #$55             // $4B21  A9 55
        sta $d00b            // $4B23  8D 0B D0
        lda #$03             // $4B26  A9 03
        sta $07e9            // $4B28  8D E9 07
        lda #$0a             // $4B2B  A9 0A
        sta $07ea            // $4B2D  8D EA 07
        lda #$0d             // $4B30  A9 0D
        sta $07eb            // $4B32  8D EB 07
        lda #$0a             // $4B35  A9 0A
        sta $d02e            // $4B37  8D 2E D0
        lda #$0a             // $4B3A  A9 0A
        sta $d02d            // $4B3C  8D 2D D0
        lda #$03             // $4B3F  A9 03
        sta $d025            // $4B41  8D 25 D0
        lda #$0d             // $4B44  A9 0D
        sta $d026            // $4B46  8D 26 D0
        lda #$c0             // $4B49  A9 C0
        sta $d01c            // $4B4B  8D 1C D0
        lda $02              // $4B4E  A5 02
        cmp #$63             // $4B50  C9 63
        beq $4b83            // $4B52  F0 2F
        lda #$07             // $4B54  A9 07
        sta $d017            // $4B56  8D 17 D0
        lda #$f8             // $4B59  A9 F8
        sta $d010            // $4B5B  8D 10 D0
        lda #$01             // $4B5E  A9 01
        sta $d02a            // $4B60  8D 2A D0
        sta $d02b            // $4B63  8D 2B D0
        sta $d02c            // $4B66  8D 2C D0
        lda #$f2             // $4B69  A9 F2
        sta $07fb            // $4B6B  8D FB 07
        lda #$ea             // $4B6E  A9 EA
        sta $07fc            // $4B70  8D FC 07
        lda #$fc             // $4B73  A9 FC
        sta $07fd            // $4B75  8D FD 07
        lda #$fd             // $4B78  A9 FD
        sta $07fe            // $4B7A  8D FE 07
        lda #$fe             // $4B7D  A9 FE
        sta $07ff            // $4B7F  8D FF 07
        rts                  // $4B82  60
        lda #$c0             // $4B83  A9 C0
        sta $d010            // $4B85  8D 10 D0
        lda #$3f             // $4B88  A9 3F
        sta $d017            // $4B8A  8D 17 D0
        lda #$07             // $4B8D  A9 07
        sta $d02a            // $4B8F  8D 2A D0
        lda #$04             // $4B92  A9 04
        sta $d02b            // $4B94  8D 2B D0
        lda #$0e             // $4B97  A9 0E
        sta $d02c            // $4B99  8D 2C D0
        rts                  // $4B9C  60
        lda #$00             // $4B9D  A9 00
        sta $02              // $4B9F  85 02
        sta $0951            // $4BA1  8D 51 09
        ldy $08ee            // $4BA4  AC EE 08
        lda $ce00,y          // $4BA7  B9 00 CE
        cmp #$45             // $4BAA  C9 45
        beq $4bb2            // $4BAC  F0 04
        cmp #$53             // $4BAE  C9 53
        bne $4bbb            // $4BB0  D0 09
        lda #$7b             // $4BB2  A9 7B
        sta $02              // $4BB4  85 02
        lda #$80             // $4BB6  A9 80
        sta $0951            // $4BB8  8D 51 09
        lda $0817            // $4BBB  AD 17 08
        cmp #$7b             // $4BBE  C9 7B
        bne $4bc6            // $4BC0  D0 04
        lda #$7b             // $4BC2  A9 7B
        sta $02              // $4BC4  85 02
        lda $094c            // $4BC6  AD 4C 09
        cmp #$80             // $4BC9  C9 80
        bne $4bdf            // $4BCB  D0 12
        lda #$cf             // $4BCD  A9 CF
        sta $0334            // $4BCF  8D 34 03
        ldx $094f            // $4BD2  AE 4F 09
        ldy $0950            // $4BD5  AC 50 09
        jsr $2a30            // $4BD8  20 30 2A
        lda #$63             // $4BDB  A9 63
        sta $02              // $4BDD  85 02
        lda $07ed            // $4BDF  AD ED 07
        cmp #$80             // $4BE2  C9 80
        beq $4bed            // $4BE4  F0 07
        lda $0952            // $4BE6  AD 52 09
        cmp #$00             // $4BE9  C9 00
        beq $4c0b            // $4BEB  F0 1E
        lda #$00             // $4BED  A9 00
        sta $094a            // $4BEF  8D 4A 09
        ldx #$00             // $4BF2  A2 00
        ldy #$00             // $4BF4  A0 00
        lda $28              // $4BF6  A5 28
        sta $28              // $4BF8  85 28
        iny                  // $4BFA  C8
        bne $4bf6            // $4BFB  D0 F9
        inx                  // $4BFD  E8
        bne $4bf6            // $4BFE  D0 F6
        ldy $094a            // $4C00  AC 4A 09
        iny                  // $4C03  C8
        sty $094a            // $4C04  8C 4A 09
        cpy #$05             // $4C07  C0 05
        bne $4bf2            // $4C09  D0 E7
        ldy #$01             // $4C0B  A0 01
        lda $0935,y          // $4C0D  B9 35 09
        sta $07ee            // $4C10  8D EE 07
        ldy #$04             // $4C13  A0 04
        lda $0935,y          // $4C15  B9 35 09
        sta $07ef            // $4C18  8D EF 07
        ldy #$07             // $4C1B  A0 07
        lda $0935,y          // $4C1D  B9 35 09
        sta $07f0            // $4C20  8D F0 07
        ldy #$02             // $4C23  A0 02
        lda $0935,y          // $4C25  B9 35 09
        sec                  // $4C28  38
        sbc #$30             // $4C29  E9 30
        sta $08ef            // $4C2B  8D EF 08
        lda #$00             // $4C2E  A9 00
        ldy #$00             // $4C30  A0 00
        clc                  // $4C32  18
        adc $08ef            // $4C33  6D EF 08
        iny                  // $4C36  C8
        cpy #$0a             // $4C37  C0 0A
        bne $4c32            // $4C39  D0 F7
        sta $08ef            // $4C3B  8D EF 08
        ldy #$03             // $4C3E  A0 03
        lda $0935,y          // $4C40  B9 35 09
        sec                  // $4C43  38
        sbc #$30             // $4C44  E9 30
        clc                  // $4C46  18
        adc $08ef            // $4C47  6D EF 08
        sta $07f2            // $4C4A  8D F2 07
        ldy #$05             // $4C4D  A0 05
        lda $0935,y          // $4C4F  B9 35 09
        sec                  // $4C52  38
        sbc #$30             // $4C53  E9 30
        sta $08ef            // $4C55  8D EF 08
        lda #$00             // $4C58  A9 00
        ldy #$00             // $4C5A  A0 00
        clc                  // $4C5C  18
        adc $08ef            // $4C5D  6D EF 08
        iny                  // $4C60  C8
        cpy #$0a             // $4C61  C0 0A
        bne $4c5c            // $4C63  D0 F7
        sta $08ef            // $4C65  8D EF 08
        ldy #$06             // $4C68  A0 06
        lda $0935,y          // $4C6A  B9 35 09
        sec                  // $4C6D  38
        sbc #$30             // $4C6E  E9 30
        clc                  // $4C70  18
        adc $08ef            // $4C71  6D EF 08
        sta $07f3            // $4C74  8D F3 07
        ldy #$08             // $4C77  A0 08
        lda $0935,y          // $4C79  B9 35 09
        sec                  // $4C7C  38
        sbc #$30             // $4C7D  E9 30
        sta $08ef            // $4C7F  8D EF 08
        lda #$00             // $4C82  A9 00
        ldy #$00             // $4C84  A0 00
        clc                  // $4C86  18
        adc $08ef            // $4C87  6D EF 08
        iny                  // $4C8A  C8
        cpy #$0a             // $4C8B  C0 0A
        bne $4c86            // $4C8D  D0 F7
        sta $08ef            // $4C8F  8D EF 08
        ldy #$09             // $4C92  A0 09
        lda $0935,y          // $4C94  B9 35 09
        sec                  // $4C97  38
        sbc #$30             // $4C98  E9 30
        clc                  // $4C9A  18
        adc $08ef            // $4C9B  6D EF 08
        sta $07f4            // $4C9E  8D F4 07
        ldy #$00             // $4CA1  A0 00
        lda $07f2,y          // $4CA3  B9 F2 07
        sta $2679,y          // $4CA6  99 79 26
        lda #$2d             // $4CA9  A9 2D
        sta $2742,y          // $4CAB  99 42 27
        sta $2745,y          // $4CAE  99 45 27
        iny                  // $4CB1  C8
        cpy #$03             // $4CB2  C0 03
        bne $4ca3            // $4CB4  D0 ED
        ldx #$0a             // $4CB6  A2 0A
        ldy #$01             // $4CB8  A0 01
        lda $0935,x          // $4CBA  BD 35 09
        cmp #$4c             // $4CBD  C9 4C
        beq $4ccf            // $4CBF  F0 0E
        lda $0811            // $4CC1  AD 11 08
        sta $266f,y          // $4CC4  99 6F 26
        lda #$d4             // $4CC7  A9 D4
        sta $2675,y          // $4CC9  99 75 26
        jmp $4cda            // $4CCC  4C DA 4C
        lda #$d4             // $4CCF  A9 D4
        sta $266f,y          // $4CD1  99 6F 26
        lda $0811            // $4CD4  AD 11 08
        sta $2675,y          // $4CD7  99 75 26
        inx                  // $4CDA  E8
        iny                  // $4CDB  C8
        cpy #$04             // $4CDC  C0 04
        bne $4cba            // $4CDE  D0 DA
        lda $02              // $4CE0  A5 02
        cmp #$7b             // $4CE2  C9 7B
        beq $4ce9            // $4CE4  F0 03
        jmp $4d1d            // $4CE6  4C 1D 4D
        lda $07ee            // $4CE9  AD EE 07
        cmp #$4d             // $4CEC  C9 4D
        beq $4cf3            // $4CEE  F0 03
        jmp $4d1d            // $4CF0  4C 1D 4D
        lda $07ef            // $4CF3  AD EF 07
        cmp #$4d             // $4CF6  C9 4D
        beq $4cfd            // $4CF8  F0 03
        jmp $4d1d            // $4CFA  4C 1D 4D
        lda $07f0            // $4CFD  AD F0 07
        cmp #$4d             // $4D00  C9 4D
        beq $4d07            // $4D02  F0 03
        jmp $4d1d            // $4D04  4C 1D 4D
        ldy $08ee            // $4D07  AC EE 08
        lda $ce00,y          // $4D0A  B9 00 CE
        cmp #$4d             // $4D0D  C9 4D
        bne $4d1d            // $4D0F  D0 0C
        ldy #$00             // $4D11  A0 00
        lda #$53             // $4D13  A9 53
        sta $07ee,y          // $4D15  99 EE 07
        iny                  // $4D18  C8
        cpy #$03             // $4D19  C0 03
        bne $4d15            // $4D1B  D0 F8
        lda $0334            // $4D1D  AD 34 03
        sta $1f6c            // $4D20  8D 6C 1F
        sta $258e            // $4D23  8D 8E 25
        sta $1f72            // $4D26  8D 72 1F
        sta $21dc            // $4D29  8D DC 21
        sta $2329            // $4D2C  8D 29 23
        sta $1f78            // $4D2F  8D 78 1F
        sta $21f1            // $4D32  8D F1 21
        sta $231e            // $4D35  8D 1E 23
        sta $23ce            // $4D38  8D CE 23
        sta $1f83            // $4D3B  8D 83 1F
        sta $2525            // $4D3E  8D 25 25
        sta $2560            // $4D41  8D 60 25
        sta $25b2            // $4D44  8D B2 25
        lda $0337            // $4D47  AD 37 03
        sta $2a43            // $4D4A  8D 43 2A
        sta $2a46            // $4D4D  8D 46 2A
        sta $2a49            // $4D50  8D 49 2A
        sta $2a51            // $4D53  8D 51 2A
        sta $2c71            // $4D56  8D 71 2C
        sta $2c83            // $4D59  8D 83 2C
        sta $2da9            // $4D5C  8D A9 2D
        sta $2db1            // $4D5F  8D B1 2D
        sta $2f9c            // $4D62  8D 9C 2F
        sta $2fd4            // $4D65  8D D4 2F
        sta $2fff            // $4D68  8D FF 2F
        sta $3020            // $4D6B  8D 20 30
        sta $2e4f            // $4D6E  8D 4F 2E
        lda $02              // $4D71  A5 02
        cmp #$63             // $4D73  C9 63
        bne $4d8d            // $4D75  D0 16
        ldy #$00             // $4D77  A0 00
        lda $4e30,y          // $4D79  B9 30 4E
        sta $0679,y          // $4D7C  99 79 06
        lda $4e36,y          // $4D7F  B9 36 4E
        sta $0659,y          // $4D82  99 59 06
        iny                  // $4D85  C8
        cpy #$06             // $4D86  C0 06
        bne $4d79            // $4D88  D0 EF
        jmp $4da1            // $4D8A  4C A1 4D
        cmp #$7b             // $4D8D  C9 7B
        bne $4da1            // $4D8F  D0 10
        ldy #$00             // $4D91  A0 00
        lda $4e30,y          // $4D93  B9 30 4E
        sta $0659,y          // $4D96  99 59 06
        sta $0679,y          // $4D99  99 79 06
        iny                  // $4D9C  C8
        cpy #$06             // $4D9D  C0 06
        bne $4d93            // $4D9F  D0 F2
        jsr $4ad9            // $4DA1  20 D9 4A
        jsr $0955            // $4DA4  20 55 09
        jsr $ffe4            // $4DA7  20 E4 FF  GETIN
        ldy #$00             // $4DAA  A0 00
        sty $c6              // $4DAC  84 C6
        sta $08ef            // $4DAE  8D EF 08
        cmp #$00             // $4DB1  C9 00
        bne $4ddc            // $4DB3  D0 27
        lda $0949            // $4DB5  AD 49 09
        cmp #$01             // $4DB8  C9 01
        beq $4ddc            // $4DBA  F0 20
        tay                  // $4DBC  A8
        dey                  // $4DBD  88
        sty $0949            // $4DBE  8C 49 09
        ldx $0953            // $4DC1  AE 53 09
        ldy $0954            // $4DC4  AC 54 09
        jsr $1f39            // $4DC7  20 39 1F
        lda $02              // $4DCA  A5 02
        cmp #$63             // $4DCC  C9 63
        bne $4da1            // $4DCE  D0 D1
        ldx $094f            // $4DD0  AE 4F 09
        ldy $0950            // $4DD3  AC 50 09
        jsr $2a30            // $4DD6  20 30 2A
        jmp $4da1            // $4DD9  4C A1 4D
        lda $094c            // $4DDC  AD 4C 09
        cmp #$80             // $4DDF  C9 80
        bne $4de9            // $4DE1  D0 06
        jsr $2adc            // $4DE3  20 DC 2A
        jmp $4dec            // $4DE6  4C EC 4D
        jsr $2026            // $4DE9  20 26 20
        ldy #$00             // $4DEC  A0 00
        lda #$00             // $4DEE  A9 00
        sta $d000,y          // $4DF0  99 00 D0
        iny                  // $4DF3  C8
        cpy #$10             // $4DF4  C0 10
        bne $4df0            // $4DF6  D0 F8
        sta $d015            // $4DF8  8D 15 D0
        jsr $4f65            // $4DFB  20 65 4F
        ldy #$00             // $4DFE  A0 00
        sta $d400,y          // $4E00  99 00 D4  SID v1
        ldx $0811            // $4E03  AE 11 08
        cpx #$cf             // $4E06  E0 CF
        beq $4e17            // $4E08  F0 0D
        cpx #$de             // $4E0A  E0 DE
        beq $4e14            // $4E0C  F0 06
        sta $df00,y          // $4E0E  99 00 DF
        jmp $4e17            // $4E11  4C 17 4E
        sta $de00,y          // $4E14  99 00 DE
        iny                  // $4E17  C8
        cpy #$19             // $4E18  C0 19
        bne $4e00            // $4E1A  D0 E4
        lda $094c            // $4E1C  AD 4C 09
        cmp #$80             // $4E1F  C9 80
        beq $4e24            // $4E21  F0 01
        rts                  // $4E23  60
        lda $0817            // $4E24  AD 17 08
        sta $02              // $4E27  85 02
        lda $0337            // $4E29  AD 37 03
        sta $0334            // $4E2C  8D 34 03
        rts                  // $4E2F  60
        // data $4E30-$4E55 (38 bytes)
        .byte $13,$14,$05,$12,$05,$0F,$36,$16,$0F,$09,$03,$05,$91,$1D,$1D,$1D
        .byte $1D,$1D,$1D,$1D,$1D,$1D,$9F,$50,$4C,$41,$59,$49,$4E,$47,$3A,$0D
        .byte $11,$1D,$1D,$1D,$1D,$00
        ldy #$00             // $4E56  A0 00
        lda $0880,y          // $4E58  B9 80 08
        iny                  // $4E5B  C8
        cmp #$00             // $4E5C  C9 00
        bne $4e58            // $4E5E  D0 F8
        dey                  // $4E60  88
        dey                  // $4E61  88
        dey                  // $4E62  88
        dey                  // $4E63  88
        dey                  // $4E64  88
        lda #$00             // $4E65  A9 00
        sta $0880,y          // $4E67  99 80 08
        lda $0335            // $4E6A  AD 35 03
        sta $0914            // $4E6D  8D 14 09
        sta $094f            // $4E70  8D 4F 09
        lda $0336            // $4E73  AD 36 03
        sta $0915            // $4E76  8D 15 09
        sta $0950            // $4E79  8D 50 09
        lda #$36             // $4E7C  A9 36
        sta $094e            // $4E7E  8D 4E 09
        jsr $4082            // $4E81  20 82 40
        lda $0916            // $4E84  AD 16 09
        cmp #$63             // $4E87  C9 63
        beq $4e98            // $4E89  F0 0D
        ldy $08ee            // $4E8B  AC EE 08
        lda #$36             // $4E8E  A9 36
        sta $ce00,y          // $4E90  99 00 CE
        lda #$80             // $4E93  A9 80
        sta $094c            // $4E95  8D 4C 09
        lda #$00             // $4E98  A9 00
        sta $0916            // $4E9A  8D 16 09
        rts                  // $4E9D  60
        lda $0952            // $4E9E  AD 52 09
        cmp #$00             // $4EA1  C9 00
        bne $4ea6            // $4EA3  D0 01
        rts                  // $4EA5  60
        cmp #$01             // $4EA6  C9 01
        beq $4ef8            // $4EA8  F0 4E
        cmp #$02             // $4EAA  C9 02
        beq $4ec1            // $4EAC  F0 13
        ldy #$00             // $4EAE  A0 00
        lda #$10             // $4EB0  A9 10
        sta $d800,y          // $4EB2  99 00 D8  colour RAM
        sta $d900,y          // $4EB5  99 00 D9
        sta $da00,y          // $4EB8  99 00 DA
        sta $db00,y          // $4EBB  99 00 DB
        iny                  // $4EBE  C8
        bne $4eb2            // $4EBF  D0 F1
        lda #$0c             // $4EC1  A9 0C
        sta $d020            // $4EC3  8D 20 D0  border
        lda #$00             // $4EC6  A9 00
        sta $d021            // $4EC8  8D 21 D0  background
        sta $28c2            // $4ECB  8D C2 28
        sta $d015            // $4ECE  8D 15 D0
        lda #$3f             // $4ED1  A9 3F
        sta $dd02            // $4ED3  8D 02 DD
        lda #$c6             // $4ED6  A9 C6
        sta $dd00            // $4ED8  8D 00 DD  CIA2 PA vicbank
        lda #$78             // $4EDB  A9 78
        sta $d018            // $4EDD  8D 18 D0  VIC ptrs
        lda #$3b             // $4EE0  A9 3B
        sta $d011            // $4EE2  8D 11 D0  VIC ctrl1
        lda $07ed            // $4EE5  AD ED 07
        cmp #$00             // $4EE8  C9 00
        beq $4eef            // $4EEA  F0 03
        jsr $1d83            // $4EEC  20 83 1D
        lda #$c8             // $4EEF  A9 C8
        sta $d016            // $4EF1  8D 16 D0  VIC ctrl2
        sta $4f7f            // $4EF4  8D 7F 4F
        rts                  // $4EF7  60
        lda $8710            // $4EF8  AD 10 87
        sta $d021            // $4EFB  8D 21 D0  background
        sta $28c2            // $4EFE  8D C2 28
        lda #$00             // $4F01  A9 00
        sta $d020            // $4F03  8D 20 D0  border
        sta $d015            // $4F06  8D 15 D0
        ldy #$00             // $4F09  A0 00
        lda $7f40,y          // $4F0B  B9 40 7F
        sta $5c00,y          // $4F0E  99 00 5C
        lda $8040,y          // $4F11  B9 40 80
        sta $5d00,y          // $4F14  99 00 5D
        lda $8140,y          // $4F17  B9 40 81
        sta $5e00,y          // $4F1A  99 00 5E
        lda $8240,y          // $4F1D  B9 40 82
        sta $5f00,y          // $4F20  99 00 5F
        lda $8328,y          // $4F23  B9 28 83
        sta $d800,y          // $4F26  99 00 D8  colour RAM
        lda $8428,y          // $4F29  B9 28 84
        sta $d900,y          // $4F2C  99 00 D9
        lda $8528,y          // $4F2F  B9 28 85
        sta $da00,y          // $4F32  99 00 DA
        lda $8628,y          // $4F35  B9 28 86
        sta $db00,y          // $4F38  99 00 DB
        iny                  // $4F3B  C8
        bne $4f0b            // $4F3C  D0 CD
        lda #$3f             // $4F3E  A9 3F
        sta $dd02            // $4F40  8D 02 DD
        lda #$c6             // $4F43  A9 C6
        sta $dd00            // $4F45  8D 00 DD  CIA2 PA vicbank
        lda #$78             // $4F48  A9 78
        sta $d018            // $4F4A  8D 18 D0  VIC ptrs
        lda #$3b             // $4F4D  A9 3B
        sta $d011            // $4F4F  8D 11 D0  VIC ctrl1
        lda #$d8             // $4F52  A9 D8
        sta $d016            // $4F54  8D 16 D0  VIC ctrl2
        sta $4f7f            // $4F57  8D 7F 4F
        lda $07ed            // $4F5A  AD ED 07
        cmp #$00             // $4F5D  C9 00
        beq $4f64            // $4F5F  F0 03
        jsr $1d83            // $4F61  20 83 1D
        rts                  // $4F64  60
        lda #$3f             // $4F65  A9 3F
        sta $dd02            // $4F67  8D 02 DD
        lda #$c7             // $4F6A  A9 C7
        sta $dd00            // $4F6C  8D 00 DD  CIA2 PA vicbank
        lda #$17             // $4F6F  A9 17
        sta $d018            // $4F71  8D 18 D0  VIC ptrs
        lda #$1b             // $4F74  A9 1B
        sta $d011            // $4F76  8D 11 D0  VIC ctrl1
        lda #$c8             // $4F79  A9 C8
        sta $d016            // $4F7B  8D 16 D0  VIC ctrl2
        rts                  // $4F7E  60
        // data $4F7F-$513A (444 bytes)
        .byte $00,$13,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$05
        .byte $B0,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $C3,$C3,$C3,$B2,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $AE,$0D,$C2,$99,$20,$53,$54,$45,$52,$45,$4F,$20,$20,$4D,$4F,$44
        .byte $49,$46,$49,$45,$52,$20,$05,$C2,$99,$20,$20,$43,$4F,$4E,$54,$52
        .byte $4F,$4C,$53,$20,$20,$05,$C2,$0D,$C2,$A3,$A3,$A3,$A3,$A3,$A3,$A3
        .byte $A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$C2,$A3,$A3,$A3,$A3
        .byte $A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$C2,$0D,$C2,$9F,$20,$50,$4C,$41
        .byte $59,$42,$41,$43,$4B,$3A,$20,$9E,$53,$54,$45,$52,$45,$4F,$20,$05
        .byte $C2,$9C,$41,$52,$52,$4F,$57,$53,$2D,$4E,$4F,$54,$45,$53,$05,$C2
        .byte $0D,$C2,$20,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$A3,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$C2,$9C,$4C,$2F,$52,$2D,$53,$49,$44,$45,$20,$20
        .byte $20,$20,$05,$C2,$0D,$C2,$96,$20,$56,$4F,$49,$43,$45,$20,$20,$4D
        .byte $2F,$53,$20,$4E,$4F,$54,$45,$53,$20,$05,$C2,$9C,$46,$31,$2D,$53
        .byte $4F,$4E,$47,$20,$4D,$2F,$53,$20,$05,$C2,$0D,$C2,$20,$A3,$A3,$A3
        .byte $A3,$A3,$20,$20,$A3,$A3,$A3,$20,$A3,$A3,$A3,$A3,$A3,$20,$C2,$9C
        .byte $46,$33,$2D,$56,$4F,$49,$43,$45,$20,$20,$20,$20,$05,$C2,$0D,$C2
        .byte $20,$20,$20,$00,$00,$00,$99,$20,$20,$20,$20,$20,$00,$9E,$20,$20
        .byte $20,$00,$00,$20,$9A,$00,$05,$20,$C2,$9C,$46,$35,$2D,$56,$4F,$49
        .byte $43,$45,$20,$4D,$2F,$53,$05,$C2,$0D,$C2,$20,$20,$20,$00,$00,$00
        .byte $99,$20,$20,$20,$20,$20,$00,$9E,$20,$20,$20,$00,$00,$20,$9A,$00
        .byte $05,$20,$C2,$9C,$46,$37,$2D,$45,$58,$49,$54,$20,$20,$20,$20,$20
        .byte $05,$C2,$0D,$C2,$20,$20,$20,$00,$00,$00,$99,$20,$20,$20,$20,$20
        .byte $00,$9E,$20,$20,$20,$00,$00,$20,$9A,$00,$05,$20,$C2,$9C,$46,$38
        .byte $2D,$53,$54,$41,$4D,$50,$20,$4D,$55,$53,$05,$C2,$0D,$AD,$C3,$C3
        .byte $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        .byte $B1,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$BD,$0D,$00
        .byte $4D,$4F,$4E,$4F,$20,$20,$53,$54,$45,$52,$45,$4F
        ldx $0819            // $513B  AE 19 08
        jsr $47e2            // $513E  20 E2 47
        ldy $0819            // $5141  AC 19 08
        lda $ce00,y          // $5144  B9 00 CE
        cmp #$53             // $5147  C9 53
        bne $515b            // $5149  D0 10
        ldy #$00             // $514B  A0 00
        lda $5135,y          // $514D  B9 35 51
        sta $5007,y          // $5150  99 07 50
        iny                  // $5153  C8
        cpy #$06             // $5154  C0 06
        bne $514d            // $5156  D0 F5
        jmp $517c            // $5158  4C 7C 51
        cmp #$4d             // $515B  C9 4D
        beq $516f            // $515D  F0 10
        ldy #$00             // $515F  A0 00
        lda $5135,y          // $5161  B9 35 51
        sta $5007,y          // $5164  99 07 50
        iny                  // $5167  C8
        cpy #$06             // $5168  C0 06
        bne $5161            // $516A  D0 F5
        jmp $517c            // $516C  4C 7C 51
        ldy #$00             // $516F  A0 00
        lda $512f,y          // $5171  B9 2F 51
        sta $5007,y          // $5174  99 07 50
        iny                  // $5177  C8
        cpy #$06             // $5178  C0 06
        bne $5171            // $517A  D0 F5
        ldy #$01             // $517C  A0 01
        lda $0935,y          // $517E  B9 35 09
        sta $509b            // $5181  8D 9B 50
        ldy #$04             // $5184  A0 04
        lda $0935,y          // $5186  B9 35 09
        sta $50c5            // $5189  8D C5 50
        ldy #$07             // $518C  A0 07
        lda $0935,y          // $518E  B9 35 09
        sta $50ef            // $5191  8D EF 50
        ldy #$02             // $5194  A0 02
        lda $0935,y          // $5196  B9 35 09
        sta $50a0            // $5199  8D A0 50
        iny                  // $519C  C8
        lda $0935,y          // $519D  B9 35 09
        sta $50a1            // $51A0  8D A1 50
        ldy #$05             // $51A3  A0 05
        lda $0935,y          // $51A5  B9 35 09
        sta $50ca            // $51A8  8D CA 50
        iny                  // $51AB  C8
        lda $0935,y          // $51AC  B9 35 09
        sta $50cb            // $51AF  8D CB 50
        ldy #$08             // $51B2  A0 08
        lda $0935,y          // $51B4  B9 35 09
        sta $50f4            // $51B7  8D F4 50
        iny                  // $51BA  C8
        lda $0935,y          // $51BB  B9 35 09
        sta $50f5            // $51BE  8D F5 50
        ldy #$0a             // $51C1  A0 0A
        lda $0935,y          // $51C3  B9 35 09
        sta $50a4            // $51C6  8D A4 50
        iny                  // $51C9  C8
        lda $0935,y          // $51CA  B9 35 09
        sta $50ce            // $51CD  8D CE 50
        iny                  // $51D0  C8
        lda $0935,y          // $51D1  B9 35 09
        sta $50f8            // $51D4  8D F8 50
        ldx #$80             // $51D7  A2 80
        ldy #$4f             // $51D9  A0 4F
        jsr $32ca            // $51DB  20 CA 32
        jsr $ffe4            // $51DE  20 E4 FF  GETIN
        cmp #$00             // $51E1  C9 00
        beq $51de            // $51E3  F0 F9
        cmp #$85             // $51E5  C9 85
        bne $5203            // $51E7  D0 1A
        ldy $0819            // $51E9  AC 19 08
        lda $ce00,y          // $51EC  B9 00 CE
        cmp #$53             // $51EF  C9 53
        bne $51f8            // $51F1  D0 05
        lda #$4d             // $51F3  A9 4D
        jmp $51fa            // $51F5  4C FA 51
        lda #$53             // $51F8  A9 53
        sta $ce00,y          // $51FA  99 00 CE
        sta $0935            // $51FD  8D 35 09
        jmp $5141            // $5200  4C 41 51
        cmp #$86             // $5203  C9 86
        bne $524f            // $5205  D0 48
        ldy $0813            // $5207  AC 13 08
        iny                  // $520A  C8
        cpy #$04             // $520B  C0 04
        bne $5211            // $520D  D0 02
        ldy #$01             // $520F  A0 01
        sty $0813            // $5211  8C 13 08
        lda #$05             // $5214  A9 05
        sta $5092            // $5216  8D 92 50
        sta $50bc            // $5219  8D BC 50
        sta $50e6            // $521C  8D E6 50
        sta $5094            // $521F  8D 94 50
        sta $50be            // $5222  8D BE 50
        sta $50e8            // $5225  8D E8 50
        lda #$12             // $5228  A9 12
        ldx #$92             // $522A  A2 92
        cpy #$01             // $522C  C0 01
        bne $5239            // $522E  D0 09
        sta $5092            // $5230  8D 92 50
        stx $5094            // $5233  8E 94 50
        jmp $5141            // $5236  4C 41 51
        cpy #$02             // $5239  C0 02
        bne $5246            // $523B  D0 09
        sta $50bc            // $523D  8D BC 50
        stx $50be            // $5240  8E BE 50
        jmp $5141            // $5243  4C 41 51
        sta $50e6            // $5246  8D E6 50
        stx $50e8            // $5249  8E E8 50
        jmp $5141            // $524C  4C 41 51
        cmp #$87             // $524F  C9 87
        bne $5281            // $5251  D0 2E
        lda $0813            // $5253  AD 13 08
        cmp #$01             // $5256  C9 01
        bne $525f            // $5258  D0 05
        ldy #$01             // $525A  A0 01
        jmp $526a            // $525C  4C 6A 52
        cmp #$02             // $525F  C9 02
        bne $5268            // $5261  D0 05
        ldy #$04             // $5263  A0 04
        jmp $526a            // $5265  4C 6A 52
        ldy #$07             // $5268  A0 07
        lda $0935,y          // $526A  B9 35 09
        cmp #$53             // $526D  C9 53
        beq $5279            // $526F  F0 08
        lda #$53             // $5271  A9 53
        sta $0935,y          // $5273  99 35 09
        jmp $5141            // $5276  4C 41 51
        lda #$4d             // $5279  A9 4D
        sta $0935,y          // $527B  99 35 09
        jmp $5141            // $527E  4C 41 51
        cmp #$4c             // $5281  C9 4C
        bne $52a4            // $5283  D0 1F
        lda #$4c             // $5285  A9 4C
        ldx $0813            // $5287  AE 13 08
        cpx #$01             // $528A  E0 01
        bne $5293            // $528C  D0 05
        ldy #$0a             // $528E  A0 0A
        jmp $529e            // $5290  4C 9E 52
        cpx #$02             // $5293  E0 02
        bne $529c            // $5295  D0 05
        ldy #$0b             // $5297  A0 0B
        jmp $529e            // $5299  4C 9E 52
        ldy #$0c             // $529C  A0 0C
        sta $0935,y          // $529E  99 35 09
        jmp $5141            // $52A1  4C 41 51
        cmp #$52             // $52A4  C9 52
        bne $52ad            // $52A6  D0 05
        lda #$52             // $52A8  A9 52
        jmp $5287            // $52AA  4C 87 52
        cmp #$8c             // $52AD  C9 8C
        beq $52b4            // $52AF  F0 03
        jmp $53ed            // $52B1  4C ED 53
        ldx #$cc             // $52B4  A2 CC
        ldy #$54             // $52B6  A0 54
        jsr $32ca            // $52B8  20 CA 32
        lda #$00             // $52BB  A9 00
        sta $092d            // $52BD  8D 2D 09
        sta $092e            // $52C0  8D 2E 09
        ldx $0819            // $52C3  AE 19 08
        jsr $3858            // $52C6  20 58 38
        ldy #$00             // $52C9  A0 00
        lda $08d9,y          // $52CB  B9 D9 08
        sta $0880,y          // $52CE  99 80 08
        iny                  // $52D1  C8
        cmp #$00             // $52D2  C9 00
        bne $52cb            // $52D4  D0 F5
        lda #$00             // $52D6  A9 00
        sta $094e            // $52D8  8D 4E 09
        sta $0914            // $52DB  8D 14 09
        lda #$5c             // $52DE  A9 5C
        sta $0915            // $52E0  8D 15 09
        jsr $4082            // $52E3  20 82 40
        lda $0916            // $52E6  AD 16 09
        cmp #$63             // $52E9  C9 63
        bne $52f0            // $52EB  D0 03
        jmp $54a0            // $52ED  4C A0 54
        ldx #$00             // $52F0  A2 00
        ldy #$5c             // $52F2  A0 5C
        jsr $1f39            // $52F4  20 39 1F
        stx $22              // $52F7  86 22
        sty $23              // $52F9  84 23
        ldy #$00             // $52FB  A0 00
        sty $094b            // $52FD  8C 4B 09
        lda ($22),y          // $5300  B1 22
        cmp #$00             // $5302  C9 00
        beq $5334            // $5304  F0 2E
        cmp #$0d             // $5306  C9 0D
        bne $532c            // $5308  D0 22
        ldx $094b            // $530A  AE 4B 09
        inx                  // $530D  E8
        stx $094b            // $530E  8E 4B 09
        cpx #$05             // $5311  E0 05
        bne $532c            // $5313  D0 17
        clc                  // $5315  18
        tya                  // $5316  98
        adc $22              // $5317  65 22
        sta $22              // $5319  85 22
        lda #$00             // $531B  A9 00
        adc $23              // $531D  65 23
        sta $23              // $531F  85 23
        ldy #$01             // $5321  A0 01
        lda #$00             // $5323  A9 00
        sta ($22),y          // $5325  91 22
        lda #$02             // $5327  A9 02
        jmp $5342            // $5329  4C 42 53
        iny                  // $532C  C8
        bne $5300            // $532D  D0 D1
        inc $23              // $532F  E6 23
        jmp $5300            // $5331  4C 00 53
        clc                  // $5334  18
        tya                  // $5335  98
        adc $22              // $5336  65 22
        sta $22              // $5338  85 22
        lda #$00             // $533A  A9 00
        adc $23              // $533C  65 23
        sta $23              // $533E  85 23
        lda #$01             // $5340  A9 01
        clc                  // $5342  18
        adc $22              // $5343  65 22
        sta $22              // $5345  85 22
        lda #$00             // $5347  A9 00
        adc $23              // $5349  65 23
        sta $23              // $534B  85 23
        ldy #$00             // $534D  A0 00
        lda $0935            // $534F  AD 35 09
        sta $094d            // $5352  8D 4D 09
        cmp #$4d             // $5355  C9 4D
        bne $535b            // $5357  D0 02
        lda #$53             // $5359  A9 53
        sta $0935            // $535B  8D 35 09
        lda $0932,y          // $535E  B9 32 09
        sta ($22),y          // $5361  91 22
        iny                  // $5363  C8
        cpy #$10             // $5364  C0 10
        bne $535e            // $5366  D0 F6
        lda $094d            // $5368  AD 4D 09
        sta $0935            // $536B  8D 35 09
        iny                  // $536E  C8
        iny                  // $536F  C8
        iny                  // $5370  C8
        iny                  // $5371  C8
        iny                  // $5372  C8
        clc                  // $5373  18
        tya                  // $5374  98
        adc $22              // $5375  65 22
        sta $22              // $5377  85 22
        lda #$00             // $5379  A9 00
        adc $23              // $537B  65 23
        sta $23              // $537D  85 23
        lda #$0f             // $537F  A9 0F
        ldx #$08             // $5381  A2 08
        ldy #$0f             // $5383  A0 0F
        jsr $ffba            // $5385  20 BA FF  SETLFS
        lda #$53             // $5388  A9 53
        sta $08f1            // $538A  8D F1 08
        lda #$30             // $538D  A9 30
        sta $08f2            // $538F  8D F2 08
        lda #$3a             // $5392  A9 3A
        sta $08f3            // $5394  8D F3 08
        ldy #$03             // $5397  A0 03
        ldx #$00             // $5399  A2 00
        lda $0880,x          // $539B  BD 80 08
        sta $08f1,y          // $539E  99 F1 08
        iny                  // $53A1  C8
        inx                  // $53A2  E8
        cmp #$00             // $53A3  C9 00
        bne $539b            // $53A5  D0 F4
        dey                  // $53A7  88
        tya                  // $53A8  98
        ldx #$f1             // $53A9  A2 F1
        ldy #$08             // $53AB  A0 08
        jsr $ffbd            // $53AD  20 BD FF  SETNAM
        jsr $ffc0            // $53B0  20 C0 FF  OPEN
        lda #$0f             // $53B3  A9 0F
        jsr $ffc3            // $53B5  20 C3 FF  CLOSE
        jsr $ffe7            // $53B8  20 E7 FF
        lda #$01             // $53BB  A9 01
        ldx #$08             // $53BD  A2 08
        ldy #$00             // $53BF  A0 00
        jsr $ffba            // $53C1  20 BA FF  SETLFS
        ldy #$00             // $53C4  A0 00
        lda $0880,y          // $53C6  B9 80 08
        cmp #$00             // $53C9  C9 00
        beq $53d1            // $53CB  F0 04
        iny                  // $53CD  C8
        jmp $53c6            // $53CE  4C C6 53
        tya                  // $53D1  98
        ldx #$80             // $53D2  A2 80
        ldy #$08             // $53D4  A0 08
        jsr $ffbd            // $53D6  20 BD FF  SETNAM
        lda #$00             // $53D9  A9 00
        sta $24              // $53DB  85 24
        lda #$5c             // $53DD  A9 5C
        sta $25              // $53DF  85 25
        lda #$24             // $53E1  A9 24
        ldx $22              // $53E3  A6 22
        ldy $23              // $53E5  A4 23
        jsr $ffd8            // $53E7  20 D8 FF  SAVE
        jmp $54a0            // $53EA  4C A0 54
        cmp #$11             // $53ED  C9 11
        beq $53f4            // $53EF  F0 03
        jmp $5492            // $53F1  4C 92 54
        sta $08ef            // $53F4  8D EF 08
        ldy $0813            // $53F7  AC 13 08
        cpy #$01             // $53FA  C0 01
        bne $5403            // $53FC  D0 05
        ldy #$03             // $53FE  A0 03
        jmp $540e            // $5400  4C 0E 54
        cpy #$02             // $5403  C0 02
        bne $540c            // $5405  D0 05
        ldy #$06             // $5407  A0 06
        jmp $540e            // $5409  4C 0E 54
        ldy #$09             // $540C  A0 09
        lda $08ef            // $540E  AD EF 08
        cmp #$11             // $5411  C9 11
        bne $5459            // $5413  D0 44
        lda $0935,y          // $5415  B9 35 09
        tax                  // $5418  AA
        dex                  // $5419  CA
        txa                  // $541A  8A
        sta $0935,y          // $541B  99 35 09
        clc                  // $541E  18
        cpx #$31             // $541F  E0 31
        bcs $5426            // $5421  B0 03
        jmp $5429            // $5423  4C 29 54
        jmp $5141            // $5426  4C 41 51
        cpx #$2f             // $5429  E0 2F
        bne $543f            // $542B  D0 12
        dey                  // $542D  88
        lda $0935,y          // $542E  B9 35 09
        cmp #$30             // $5431  C9 30
        bne $543e            // $5433  D0 09
        iny                  // $5435  C8
        lda #$30             // $5436  A9 30
        sta $0935,y          // $5438  99 35 09
        jmp $5141            // $543B  4C 41 51
        iny                  // $543E  C8
        lda $0935,y          // $543F  B9 35 09
        clc                  // $5442  18
        cmp #$30             // $5443  C9 30
        bcs $5426            // $5445  B0 DF
        lda #$39             // $5447  A9 39
        sta $0935,y          // $5449  99 35 09
        dey                  // $544C  88
        lda $0935,y          // $544D  B9 35 09
        tax                  // $5450  AA
        dex                  // $5451  CA
        txa                  // $5452  8A
        sta $0935,y          // $5453  99 35 09
        jmp $5141            // $5456  4C 41 51
        lda $0935,y          // $5459  B9 35 09
        tax                  // $545C  AA
        inx                  // $545D  E8
        txa                  // $545E  8A
        sta $0935,y          // $545F  99 35 09
        clc                  // $5462  18
        cmp #$3a             // $5463  C9 3A
        bcs $546a            // $5465  B0 03
        jmp $547a            // $5467  4C 7A 54
        lda #$30             // $546A  A9 30
        sta $0935,y          // $546C  99 35 09
        dey                  // $546F  88
        lda $0935,y          // $5470  B9 35 09
        tax                  // $5473  AA
        inx                  // $5474  E8
        txa                  // $5475  8A
        sta $0935,y          // $5476  99 35 09
        iny                  // $5479  C8
        lda $0935,y          // $547A  B9 35 09
        cmp #$39             // $547D  C9 39
        bne $548f            // $547F  D0 0E
        dey                  // $5481  88
        lda $0935,y          // $5482  B9 35 09
        cmp #$39             // $5485  C9 39
        bne $548f            // $5487  D0 06
        iny                  // $5489  C8
        lda #$38             // $548A  A9 38
        sta $0935,y          // $548C  99 35 09
        jmp $5141            // $548F  4C 41 51
        cmp #$91             // $5492  C9 91
        bne $5499            // $5494  D0 03
        jmp $53f4            // $5496  4C F4 53
        cmp #$88             // $5499  C9 88
        beq $54a0            // $549B  F0 03
        jmp $51de            // $549D  4C DE 51
        ldy #$00             // $54A0  A0 00
        lda $081b,y          // $54A2  B9 1B 08
        sta $08f1,y          // $54A5  99 F1 08
        lda $0935,y          // $54A8  B9 35 09
        sta $081b,y          // $54AB  99 1B 08
        iny                  // $54AE  C8
        cpy #$0e             // $54AF  C0 0E
        bne $54a2            // $54B1  D0 EF
        lda $0819            // $54B3  AD 19 08
        sta $08ee            // $54B6  8D EE 08
        jsr $3817            // $54B9  20 17 38
        ldy #$00             // $54BC  A0 00
        lda $08f1,y          // $54BE  B9 F1 08
        sta $081b,y          // $54C1  99 1B 08
        iny                  // $54C4  C8
        cpy #$0e             // $54C5  C0 0E
        bne $54be            // $54C7  D0 F5
        jmp $4316            // $54C9  4C 16 43
        // data $54CC-$54FC (49 bytes)
        .byte $93,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$05,$20,$20
        .byte $20,$20,$20,$20,$20,$50,$4C,$45,$41,$53,$45,$20,$57,$41,$49,$54
        .byte $20,$2D,$20,$41,$44,$44,$49,$4E,$47,$20,$53,$54,$41,$4D,$50,$0D
        .byte $00
        lda #$0f             // $54FD  A9 0F
        ldx #$08             // $54FF  A2 08
        tay                  // $5501  A8
        jsr $ffba            // $5502  20 BA FF  SETLFS
        lda #$00             // $5505  A9 00
        jsr $ffbd            // $5507  20 BD FF  SETNAM
        jsr $ffc0            // $550A  20 C0 FF  OPEN
        lda #$08             // $550D  A9 08
        tax                  // $550F  AA
        tay                  // $5510  A8
        jsr $ffba            // $5511  20 BA FF  SETLFS
        ldy #$02             // $5514  A0 02
        lda #$30             // $5516  A9 30
        sta $08f1            // $5518  8D F1 08
        lda #$3a             // $551B  A9 3A
        sta $08f2            // $551D  8D F2 08
        lda $087e,y          // $5520  B9 7E 08
        sta $08f1,y          // $5523  99 F1 08
        iny                  // $5526  C8
        cmp #$00             // $5527  C9 00
        bne $5520            // $5529  D0 F5
        dey                  // $552B  88
        lda #$2e             // $552C  A9 2E
        sta $08f1,y          // $552E  99 F1 08
        iny                  // $5531  C8
        lda #$50             // $5532  A9 50
        sta $08f1,y          // $5534  99 F1 08
        iny                  // $5537  C8
        lda #$49             // $5538  A9 49
        sta $08f1,y          // $553A  99 F1 08
        iny                  // $553D  C8
        lda #$43             // $553E  A9 43
        sta $08f1,y          // $5540  99 F1 08
        iny                  // $5543  C8
        lda #$2c             // $5544  A9 2C
        sta $08f1,y          // $5546  99 F1 08
        iny                  // $5549  C8
        lda #$50             // $554A  A9 50
        sta $08f1,y          // $554C  99 F1 08
        iny                  // $554F  C8
        lda #$2c             // $5550  A9 2C
        sta $08f1,y          // $5552  99 F1 08
        iny                  // $5555  C8
        lda #$52             // $5556  A9 52
        sta $08f1,y          // $5558  99 F1 08
        iny                  // $555B  C8
        lda #$00             // $555C  A9 00
        sta $08f1,y          // $555E  99 F1 08
        tya                  // $5561  98
        ldx #$f1             // $5562  A2 F1
        ldy #$08             // $5564  A0 08
        jsr $ffbd            // $5566  20 BD FF  SETNAM
        jsr $ffc0            // $5569  20 C0 FF  OPEN
        ldx #$08             // $556C  A2 08
        jsr $ffc6            // $556E  20 C6 FF  CHKIN
        jsr $ffe4            // $5571  20 E4 FF  GETIN
        jsr $ffe4            // $5574  20 E4 FF  GETIN
        sta $0c61            // $5577  8D 61 0C
        jsr $ffb7            // $557A  20 B7 FF  CLRCHN
        pha                  // $557D  48
        lda #$08             // $557E  A9 08
        jsr $ffc3            // $5580  20 C3 FF  CLOSE
        lda #$0f             // $5583  A9 0F
        jsr $ffc3            // $5585  20 C3 FF  CLOSE
        jsr $ffe7            // $5588  20 E7 FF
        lda #$00             // $558B  A9 00
        sta $0952            // $558D  8D 52 09
        pla                  // $5590  68
        cmp #$00             // $5591  C9 00
        beq $5596            // $5593  F0 01
        rts                  // $5595  60
        lda $0c61            // $5596  AD 61 0C
        cmp #$5c             // $5599  C9 5C
        beq $55a8            // $559B  F0 0B
        cmp #$60             // $559D  C9 60
        beq $55ad            // $559F  F0 0C
        lda #$60             // $55A1  A9 60
        ldy #$03             // $55A3  A0 03
        jmp $55af            // $55A5  4C AF 55
        ldy #$02             // $55A8  A0 02
        jmp $55af            // $55AA  4C AF 55
        ldy #$01             // $55AD  A0 01
        sta $0915            // $55AF  8D 15 09
        sty $0952            // $55B2  8C 52 09
        lda #$50             // $55B5  A9 50
        sta $094e            // $55B7  8D 4E 09
        jsr $4082            // $55BA  20 82 40
        ldy #$00             // $55BD  A0 00
        lda $0880,y          // $55BF  B9 80 08
        iny                  // $55C2  C8
        cmp #$00             // $55C3  C9 00
        bne $55bf            // $55C5  D0 F8
        dey                  // $55C7  88
        dey                  // $55C8  88
        dey                  // $55C9  88
        dey                  // $55CA  88
        dey                  // $55CB  88
        lda #$00             // $55CC  A9 00
        sta $0880,y          // $55CE  99 80 08
        lda #$88             // $55D1  A9 88
        sta $0915            // $55D3  8D 15 09
        sta $0954            // $55D6  8D 54 09
        lda #$00             // $55D9  A9 00
        sta $0914            // $55DB  8D 14 09
        sta $0953            // $55DE  8D 53 09
        sta $094e            // $55E1  8D 4E 09
        rts                  // $55E4  60
        // data $55E5-$567D (153 bytes)
        .byte $C9,$F6,$D0,$0D,$AD,$70,$26,$C9,$D4,$D0,$03,$4C,$63,$10,$4C,$0F
        .byte $10,$C9,$F5,$D0,$0D,$AD,$71,$26,$C9,$D4,$D0,$03,$4C,$7F,$10,$4C
        .byte $2B,$10,$C9,$F4,$D0,$0D,$AD,$72,$26,$C9,$D4,$D0,$03,$4C,$9B,$10
        .byte $4C,$47,$10,$C9,$F3,$D0,$0E,$AC,$F2,$07,$C0,$62,$F0,$01,$C8,$8C
        .byte $F2,$07,$4C,$B0,$10,$C9,$F2,$D0,$0E,$AC,$F3,$07,$C0,$62,$F0,$01
        .byte $C8,$8C,$F3,$07,$4C,$B0,$10,$C9,$F1,$D0,$0E,$AC,$F4,$07,$C0,$62
        .byte $F0,$01,$C8,$8C,$F4,$07,$4C,$B0,$10,$C9,$F0,$D0,$0B,$AC,$F2,$07
        .byte $C0,$00,$F0,$01,$88,$4C,$24,$56,$C9,$EF,$D0,$0B,$AC,$F3,$07,$C0
        .byte $00,$F0,$01,$88,$4C,$36,$56,$C9,$EE,$D0,$0B,$AC,$F4,$07,$C0,$00
        .byte $F0,$01,$88,$4C,$48,$56,$4C,$B5,$10
        lda #$00             // $567E  A9 00
        sta $56cc            // $5680  8D CC 56
        lda #$0f             // $5683  A9 0F
        tay                  // $5685  A8
        ldx #$08             // $5686  A2 08
        jsr $ffba            // $5688  20 BA FF  SETLFS
        lda #$02             // $568B  A9 02
        ldx #$8b             // $568D  A2 8B
        ldy #$36             // $568F  A0 36
        jsr $ffbd            // $5691  20 BD FF  SETNAM
        jsr $ffc0            // $5694  20 C0 FF  OPEN
        lda #$08             // $5697  A9 08
        tax                  // $5699  AA
        tay                  // $569A  A8
        jsr $ffba            // $569B  20 BA FF  SETLFS
        lda #$02             // $569E  A9 02
        ldx #$15             // $56A0  A2 15
        ldy #$38             // $56A2  A0 38
        jsr $ffbd            // $56A4  20 BD FF  SETNAM
        jsr $ffc0            // $56A7  20 C0 FF  OPEN
        ldx #$0f             // $56AA  A2 0F
        jsr $ffc6            // $56AC  20 C6 FF  CHKIN
        jsr $ffe4            // $56AF  20 E4 FF  GETIN
        cmp #$30             // $56B2  C9 30
        beq $56c3            // $56B4  F0 0D
        ldy #$00             // $56B6  A0 00
        jsr $ffe4            // $56B8  20 E4 FF  GETIN
        iny                  // $56BB  C8
        bne $56b8            // $56BC  D0 FA
        lda #$80             // $56BE  A9 80
        sta $56cc            // $56C0  8D CC 56
        lda #$0f             // $56C3  A9 0F
        jsr $ffc3            // $56C5  20 C3 FF  CLOSE
        jsr $ffe7            // $56C8  20 E7 FF
        rts                  // $56CB  60
        // data $56CC-$56CF (4 bytes)
        .byte $00,$00,$00,$00
