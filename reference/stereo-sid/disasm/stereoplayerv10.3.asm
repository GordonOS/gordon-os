; C:\Dev\gordon-os\reference\stereo-sid\src\stereoplayerv10.3.prg
;   load $0801  end $75EA
;   entry $080E
;
; Mechanical disassembly from tools/dis6502.py --asm. Instructions are the
; code the walk reached from the entry points and from handlers installed
; through the KERNAL/hardware vectors; every other byte is emitted as .byte,
; so code entered only through an indirect jump appears as data. The address
; and raw bytes are in the comment on each line.
;
; hardware touches (553):
;   $118B  jsr $ffba            SETLFS
;   $11AC  jsr $ffbd            SETNAM
;   $11AF  jsr $ffc0            OPEN
;   $11B4  jsr $ffc6            CHKIN
;   $11B7  jsr $ffe4            GETIN
;   $11BD  jsr $ffe4            GETIN
;   $11C5  jsr $ffc3            CLOSE
;   $11C8  jsr $ffe7            KERNAL
;   $1265  lda $d800,y          colour RAM
;   $126B  lda $d900,y          IO
;   $1271  lda $da00,y          IO
;   $1277  lda $db00,y          IO
;   $12EB  sta $d018            VIC ptrs
;   $130B  sta $dad1,y          IO
;   $130E  sta $db21,y          IO
;   $1340  sta $daa9,y          IO
;   $1391  sta $dc07,y          IO
;   $13BC  sta $d870,y          IO
;   $13BF  sta $d898,y          IO
;   $13C2  sta $d8c0,y          IO
;   $140B  sta $d025            IO
;   $1415  sta $d027            IO
;   $141F  sta $d02e            IO
;   $1422  sta $d02d            IO
;   $1429  sta $d028            IO
;   $1433  sta $d026            IO
;   $143A  sta $d029            IO
;   $1462  sta $d02a            IO
;   $146C  sta $d02b            IO
;   $1476  sta $d02c            IO
;   $14B4  sta $d004            IO
;   $14C4  sta $d002            IO
;   $14D0  sta $d000            IO
;   $1518  sta $d005            IO
;   $151E  sta $d004            IO
;   $154E  sta $d003            IO
;   $1554  sta $d002            IO
;   $1580  sta $d001            IO
;   $1586  sta $d000            IO
;   $1647  sta $dc05            IO
;   $16C7  sta $d418            SID vol
;   $16DB  sta $de18            IO
;   $16DE  sta $df18            IO
;   $16EA  sta $d418            SID vol
;   $16F7  sta $de18            IO
;   $16FD  sta $df18            IO
;   $18F4  lda $d829,y          IO
;   $18F9  lda $d829,y          IO
;   $18FD  sta $d829,y          IO
;   $1905  sta $d82a            IO
;   $190A  lda $d855            IO
;   $190E  lda $d855,y          IO
;   $1912  sta $d855,y          IO
;   $191C  sta $d854,y          IO
;   $19FF  lda $db49,y          IO
;   $1A02  sta $daf9,y          IO
;   $1A07  sta $db49,y          IO
;   $1A14  jsr $ffd2            CHROUT
;   $1A2E  jsr $ffd2            CHROUT
;   $1A55  lda $dbc1,y          IO
;   $1A58  sta $db99,y          IO
;   $1A65  jsr $ffd2            CHROUT
;   $1A71  jsr $ffd2            CHROUT
;   $1A8B  jsr $ffd2            CHROUT
;   $1AA7  sta $d015            IO
;   $1AB4  sta $d015            IO
;   $1AC5  jsr $ffd2            CHROUT
;   $1BB4  sta $d020            border
;   $1BB7  sta $d021            background
;   $1BCE  sta $d015            IO
;   $1BE1  sta $d018            VIC ptrs
;   $1BE7  sta $d018            VIC ptrs
;   $1BF0  sta $d015            IO
;   $1C25  sta $d00a            IO
;   $1C35  sta $d008            IO
;   $1C41  sta $d006            IO
;   $1C89  sta $d00b            IO
;   $1C8F  sta $d00a            IO
;   $1CBF  sta $d009            IO
;   $1CC5  sta $d008            IO
;   $1CF1  sta $d007            IO
;   $1CF7  sta $d006            IO
;   $1D3E  sta $db98,y          IO
;   $1D41  sta $dbc1,y          IO
;   $1D55  lda $0314            IRQ vector
;   $1D63  sta $0314            IRQ vector
;   $1D6D  sta $dc0d            CIA1 icr
;   $1D72  sta $d01a            VIC irqmask
;   $1D75  lda $d018            VIC ptrs
;   $1D87  sta $0314            IRQ vector
;   $1D92  sta $d01a            VIC irqmask
;   $1D97  sta $dc0d            CIA1 icr
;   $1D9D  sta $d018            VIC ptrs
;   $1EC3  lda $d018            VIC ptrs
;   $1F80  lda $d018            VIC ptrs
;   $2072  lda $ffff            KERNAL
;   $2078  sta $ffff            KERNAL
;   $2110  lda $ffff            KERNAL
;   $2115  lda $ffff            KERNAL
;   $2134  lda $dc0b            IO
;   $2137  lda $dc0a            IO
;   $2150  lda $dc09            IO
;   $2169  lda $dc08            IO
;   $2192  lda $0314            IRQ vector
;   $21A1  sta $0314            IRQ vector
;   $2218  sta $d415            IO
;   $221B  sta $d416            IO
;   $221E  sta $d415            IO
;   $2221  sta $d416            IO
;   $222C  sta $d417            IO
;   $222F  sta $d417            IO
;   $2238  sta $d418            SID vol
;   $223B  sta $d418            SID vol
;   $2354  sta $0314            IRQ vector
;   $235E  sta $d01a            VIC irqmask
;   $2363  sta $dc0d            CIA1 icr
;   $236E  lda $dc0d            CIA1 icr
;   $23C9  sty $d415            IO
;   $23CC  sty $d415            IO
;   $23CF  sta $d416            IO
;   $23D2  sta $d416            IO
;   $23D8  sta $d417            IO
;   $23DB  sta $d417            IO
;   $23E1  sta $d418            SID vol
;   $23E4  sta $d418            SID vol
;   $2498  sty $d404            IO
;   $249B  stx $d40b            IO
;   $249E  sta $d412            IO
;   $24A1  sty $d404            IO
;   $24A4  stx $d40b            IO
;   $24A7  sta $d412            IO
;   $24B0  stx $dc04            CIA1 timerA
;   $24B3  sty $dc05            IO
;   $24B6  lda $d41b            IO
;   $24BC  lda $d41c            IO
;   $3118  sta $d019            VIC irqflag
;   $311B  lda $d012            VIC raster
;   $3122  sta $d012            VIC raster
;   $3127  sta $dd00            CIA2 PA vicbank
;   $312C  sta $d018            VIC ptrs
;   $3131  sta $d011            VIC ctrl1
;   $3136  sta $d016            VIC ctrl2
;   $313B  sta $d021            background
;   $3143  sta $d012            VIC raster
;   $3149  sta $d021            background
;   $314E  sta $dd00            CIA2 PA vicbank
;   $3153  sta $d018            VIC ptrs
;   $3158  sta $d011            VIC ctrl1
;   $315E  sta $d016            VIC ctrl2
;   $3166  lda $dc0d            CIA1 icr
;   $3207  sty $d415            IO
;   $320A  sta $d416            IO
;   $3210  sta $d417            IO
;   $3216  sta $d418            SID vol
;   $32A1  sty $d404            IO
;   $32A4  stx $d40b            IO
;   $32A7  sta $d412            IO
;   $32AA  lda $d41b            IO
;   $32B0  lda $d41c            IO
;   $3450  sta $d415            IO
;   $3453  sta $d416            IO
;   $3458  sta $d417            IO
;   $345B  sta $d418            SID vol
;   $35B3  jsr $ffd2            CHROUT
;   $35B8  jsr $ffd2            CHROUT
;   $35ED  sta $d000,y          IO
;   $35FC  sta $d010            IO
;   $3601  sta $d017            IO
;   $3607  sta $d02a,y          IO
;   $3630  sta $d020            border
;   $3633  sta $d021            background
;   $3638  sta $d011            VIC ctrl1
;   $363D  jsr $ffd2            CHROUT
;   $369A  sta $d8c8,y          IO
;   $369D  sta $db20,y          IO
;   $36FA  sta $d800,y          colour RAM
;   $3723  sta $d011            VIC ctrl1
;   $374B  jsr $ffe4            GETIN
;   $374E  jsr $ffe4            GETIN
;   $37BC  jsr $ffd2            CHROUT
;   $37C8  jsr $ffd2            CHROUT
;   $37E9  lda $d900,y          IO
;   $38F4  jsr $ffd2            CHROUT
;   $3970  jsr $ffd2            CHROUT
;   $4022  sta $d961,y          IO
;   $4085  sta $d938,y          IO
;   $40C3  jsr $ffba            SETLFS
;   $40F1  jsr $ffd5            LOAD
;   $4119  jsr $ffbd            SETNAM
;   $4124  jsr $ffe4            GETIN
;   $4137  jsr $ffd2            CHROUT
;   $4151  jsr $ffba            SETLFS
;   $415A  jsr $ffbd            SETNAM
;   $415D  jsr $ffc0            OPEN
;   $4162  jsr $ffc6            CHKIN
;   $4165  jsr $ffe4            GETIN
;   $4168  jsr $ffe4            GETIN
;   $416B  jsr $ffe4            GETIN
;   $416E  jsr $ffe4            GETIN
;   $4175  jsr $ffcc            KERNAL
;   $4181  jsr $ffe4            GETIN
;   $418D  jsr $ffc6            CHKIN
;   $4190  jsr $ffe4            GETIN
;   $4196  jsr $ffe4            GETIN
;   $41A1  jsr $ffd2            CHROUT
;   $41A4  jsr $ffe4            GETIN
;   $41AD  jsr $ffd2            CHROUT
;   $41B3  jsr $ffd2            CHROUT
;   $41BB  jsr $ffc3            CLOSE
;   $41BE  jsr $ffe7            KERNAL
;   $41CE  jsr $ffe4            GETIN
;   $4200  jsr $ffba            SETLFS
;   $4209  jsr $ffbd            SETNAM
;   $420C  jsr $ffc0            OPEN
;   $4211  jsr $ffc3            CLOSE
;   $4214  jsr $ffe7            KERNAL
;   $421B  jsr $ffba            SETLFS
;   $4224  jsr $ffbd            SETNAM
;   $4227  jsr $ffc0            OPEN
;   $422C  jsr $ffc9            CHKOUT
;   $4232  jsr $ffd2            CHROUT
;   $4238  jsr $ffd2            CHROUT
;   $423E  jsr $ffd2            CHROUT
;   $4244  jsr $ffd2            CHROUT
;   $424A  jsr $ffd2            CHROUT
;   $4250  jsr $ffd2            CHROUT
;   $4256  jsr $ffd2            CHROUT
;   $425B  jsr $ffd2            CHROUT
;   $4261  jsr $ffd2            CHROUT
;   $4267  jsr $ffd2            CHROUT
;   $426D  jsr $ffd2            CHROUT
;   $4273  jsr $ffd2            CHROUT
;   $427B  jsr $ffd2            CHROUT
;   $4285  jsr $ffc3            CLOSE
;   $4288  jsr $ffe7            KERNAL
;   $429A  jsr $ffcf            CHRIN
;   $42A9  jsr $ffcf            CHRIN
;   $42C8  jsr $ffba            SETLFS
;   $42D2  jsr $ffbd            SETNAM
;   $42D5  jsr $ffc0            OPEN
;   $42DA  jsr $ffc3            CLOSE
;   $42DD  jsr $ffe7            KERNAL
;   $42E9  sta $d020            border
;   $42EC  sta $d021            background
;   $42F1  sta $d011            VIC ctrl1
;   $4317  sta $d011            VIC ctrl1
;   $439C  sta $d985,y          IO
;   $43F5  sta $d9d8,y          IO
;   $4408  sta $d9d8,y          IO
;   $4433  jsr $ffd2            CHROUT
;   $4438  jsr $ffd2            CHROUT
;   $443E  jsr $ffd2            CHROUT
;   $4443  jsr $ffd2            CHROUT
;   $4448  jsr $ffd2            CHROUT
;   $4450  jsr $ffd2            CHROUT
;   $4455  jsr $ffd2            CHROUT
;   $445A  jsr $ffd2            CHROUT
;   $4465  jsr $ffd2            CHROUT
;   $4471  stx $da5f            IO
;   $4474  stx $da60            IO
;   $4477  stx $da61            IO
;   $447A  stx $da62            IO
;   $4482  stx $da5f            IO
;   $448A  stx $da60            IO
;   $4492  stx $da61            IO
;   $449A  stx $da62            IO
;   $44AD  jsr $ffd2            CHROUT
;   $44BA  jsr $ffd2            CHROUT
;   $44CA  jsr $ffd2            CHROUT
;   $44D3  jsr $ffd2            CHROUT
;   $44D8  jsr $ffd2            CHROUT
;   $44DD  jsr $ffd2            CHROUT
;   $44F6  jsr $ffd2            CHROUT
;   $4500  jsr $ffd2            CHROUT
;   $4505  jsr $ffd2            CHROUT
;   $4523  jsr $ffe4            GETIN
;   $470B  sta $d020            border
;   $4713  sta $d020            border
;   $4720  sta $d021            background
;   $4728  sta $d021            background
;   $47FA  sta $da51            IO
;   $47FD  sta $da52            IO
;   $4903  sta $db4b,y          IO
;   $4962  sta $d020            border
;   $4965  sta $d021            background
;   $4996  lda $d000,y          IO
;   $4999  sta $0400,y          screen RAM
;   $49AE  lda $d300,y          IO
;   $49ED  jsr $ffd2            CHROUT
;   $4A01  jsr $ffd2            CHROUT
;   $4A31  sta $dafb,y          IO
;   $4A64  jsr $ffba            SETLFS
;   $4A69  jsr $ffbd            SETNAM
;   $4A6C  jsr $ffc0            OPEN
;   $4A74  jsr $ffc6            CHKIN
;   $4A79  jsr $ffe4            GETIN
;   $4A81  jsr $ffc3            CLOSE
;   $4A84  jsr $ffe7            KERNAL
;   $4AE6  sta $d412            IO
;   $4AEB  sta $d40e            IO
;   $4AEE  sta $d40f            IO
;   $4AF3  lda $d41b            IO
;   $4B2D  jsr $ffd2            CHROUT
;   $4B4B  jsr $ffd2            CHROUT
;   $4B50  jsr $ffd2            CHROUT
;   $4B55  jsr $ffd2            CHROUT
;   $4B5A  jsr $ffd2            CHROUT
;   $4BA4  sta $d015            IO
;   $4D91  sta $d00e            IO
;   $4D96  sta $d00f            IO
;   $4D99  sta $d00d            IO
;   $4D9E  sta $d00c            IO
;   $4DA3  sta $d00a            IO
;   $4DA8  sta $d006            IO
;   $4DAD  sta $d008            IO
;   $4DB2  sta $d007            IO
;   $4DB7  sta $d009            IO
;   $4DBC  sta $d00b            IO
;   $4DC4  sta $d027            IO
;   $4DCC  sta $d028            IO
;   $4DD4  sta $d029            IO
;   $4DD9  sta $d02e            IO
;   $4DDC  sta $d02d            IO
;   $4DE1  sta $d025            IO
;   $4DE6  sta $d026            IO
;   $4DEB  sta $d01c            IO
;   $4DF6  sta $d017            IO
;   $4DFB  sta $d010            IO
;   $4E00  sta $d01c            IO
;   $4E05  sta $d02a            IO
;   $4E0A  sta $d02b            IO
;   $4E0F  sta $d02c            IO
;   $4E2E  sta $d010            IO
;   $4E33  sta $d017            IO
;   $4E38  sta $d02a            IO
;   $4E40  sta $d02b            IO
;   $4E48  sta $d02c            IO
;   $4EC4  jsr $ffe4            GETIN
;   $4F0C  sta $d000,y          IO
;   $4F14  sta $d015            IO
;   $4F19  sta $d400,y          SID v1
;   $4F27  sta $df00,y          IO
;   $4F2D  sta $de00,y          IO
;   $5103  sta $d800,y          colour RAM
;   $5144  jsr $ffba            SETLFS
;   $518B  jsr $ffbd            SETNAM
;   $518E  jsr $ffc0            OPEN
;   $51A1  jsr $ffc6            CHKIN
;   $51A4  jsr $ffe4            GETIN
;   $51A9  jsr $ffe4            GETIN
;   $51AE  jsr $ffb7            CLRCHN
;   $51B3  jsr $ffe4            GETIN
;   $51C7  jsr $ffe4            GETIN
;   $51CB  jsr $ffe4            GETIN
;   $51E6  jsr $ffcc            KERNAL
;   $51EB  jsr $ffc3            CLOSE
;   $5200  sta $d020            border
;   $520A  sta $d021            background
;   $5220  sta $dad3,y          IO
;   $5266  sta $db23,y          IO
;   $52BF  sta $d800,y          colour RAM
;   $52C2  sta $d900,y          IO
;   $52C5  sta $da00,y          IO
;   $52C8  sta $db00,y          IO
;   $52D0  sta $d020            border
;   $52D5  sta $d021            background
;   $52DB  sta $d015            IO
;   $52E0  sta $dd02            IO
;   $52E5  sta $dd00            CIA2 PA vicbank
;   $52EA  sta $d018            VIC ptrs
;   $52EF  sta $d011            VIC ctrl1
;   $52FC  sta $d016            VIC ctrl2
;   $5305  sta $d015            IO
;   $5313  sta $d020            border
;   $5326  sta $dd02            IO
;   $532B  sta $dd00            CIA2 PA vicbank
;   $5330  sta $d018            VIC ptrs
;   $5335  sta $d011            VIC ctrl1
;   $533A  sta $d016            VIC ctrl2
;   $5455  jsr $ffe4            GETIN
;   $55DB  jsr $ffba            SETLFS
;   $55E8  jsr $ffbd            SETNAM
;   $55EB  jsr $ffc0            OPEN
;   $55F0  jsr $ffc3            CLOSE
;   $55F3  jsr $ffe7            KERNAL
;   $55FD  jsr $ffba            SETLFS
;   $560A  jsr $ffbd            SETNAM
;   $561B  jsr $ffd8            SAVE
;   $56EE  sta $daab,y          IO
;   $5700  lda $d800,y          colour RAM
;   $5724  jsr $ffba            SETLFS
;   $5729  jsr $ffbd            SETNAM
;   $572C  jsr $ffc0            OPEN
;   $5735  jsr $ffba            SETLFS
;   $575E  jsr $ffbd            SETNAM
;   $5761  jsr $ffc0            OPEN
;   $5766  jsr $ffc6            CHKIN
;   $5769  jsr $ffe4            GETIN
;   $576C  jsr $ffe4            GETIN
;   $5772  jsr $ffb7            CLRCHN
;   $5778  jsr $ffc3            CLOSE
;   $577D  jsr $ffc3            CLOSE
;   $5780  jsr $ffe7            KERNAL
;   $57DE  jsr $ffba            SETLFS
;   $57E7  jsr $ffbd            SETNAM
;   $57EA  jsr $ffc0            OPEN
;   $57EF  jsr $ffc6            CHKIN
;   $57F2  jsr $ffe4            GETIN
;   $57FB  jsr $ffe4            GETIN
;   $5808  jsr $ffc3            CLOSE
;   $580B  jsr $ffe7            KERNAL
;   $582F  sta $da01,y          IO
;   $5842  sta $da01,y          IO
;   $5872  sta $d9d9,y          IO
;   $5885  sta $d9d9,y          IO
;   $58C1  sta $d9b2,y          IO
;   $58DE  sta $d9b2,y          IO
;   $5902  sta $da2a            IO
;   $5905  sta $da2b            IO
;   $595F  jsr $ffba            SETLFS
;   $5968  jsr $ffbd            SETNAM
;   $596B  jsr $ffc0            OPEN
;   $5970  jsr $ffc6            CHKIN
;   $5973  jsr $ffe4            GETIN
;   $5976  jsr $ffe4            GETIN
;   $5988  jsr $ffd2            CHROUT
;   $5993  jsr $ffe4            GETIN
;   $5996  jsr $ffe4            GETIN
;   $59A0  jsr $ffe4            GETIN
;   $59A3  jsr $ffe4            GETIN
;   $59A6  jsr $ffe4            GETIN
;   $5A49  jsr $ffd2            CHROUT
;   $5AC4  jsr $ffc3            CLOSE
;   $5AC7  jsr $ffe7            KERNAL
;   $5C92  sta $d800,y          colour RAM
;   $6A06  jsr $ffba            SETLFS
;   $6A0B  jsr $ffbd            SETNAM
;   $6A0E  jsr $ffc0            OPEN
;   $6A16  jsr $ffba            SETLFS
;   $6A1F  jsr $ffbd            SETNAM
;   $6A22  jsr $ffc0            OPEN
;   $6A27  jsr $ffc6            CHKIN
;   $6A2A  jsr $ffe4            GETIN
;   $6A30  jsr $ffe4            GETIN
;   $6A36  jsr $ffb7            CLRCHN
;   $6A3F  jsr $ffc3            CLOSE
;   $6A44  jsr $ffc6            CHKIN
;   $6A49  jsr $ffe4            GETIN
;   $6A51  jsr $ffc3            CLOSE
;   $6A54  jsr $ffe7            KERNAL
;   $6A64  jsr $ffe4            GETIN
;   $6A6A  jsr $ffe4            GETIN
;   $6A70  jsr $ffe4            GETIN
;   $6A76  jsr $ffe4            GETIN
;   $6A7C  jsr $ffe4            GETIN
;   $6A82  jsr $ffe4            GETIN
;   $6A88  jsr $ffe4            GETIN
;   $6A8E  jsr $ffe4            GETIN
;   $6A94  jsr $ffe4            GETIN
;   $6A9A  jsr $ffe4            GETIN
;   $6AA0  jsr $ffe4            GETIN
;   $6AA6  jsr $ffe4            GETIN
;   $6AAC  jsr $ffe4            GETIN
;   $6AB4  jsr $ffe4            GETIN
;   $6AC2  jsr $ffe4            GETIN
;   $6AD0  jsr $ffe4            GETIN
;   $6ADE  jsr $ffe4            GETIN
;   $6AF6  jsr $ffd2            CHROUT
;   $6AFB  sta $d021            background
;   $6AFE  sta $d020            border
;   $6B4F  jsr $ffd2            CHROUT
;   $6B5F  sta $d011            VIC ctrl1
;   $6B75  lda $0400,y          screen RAM
;   $6B78  sta $d000,y          IO
;   $6B8F  lda $d800,y          colour RAM
;   $6B98  sta $d400,y          SID v1
;   $6BF9  lda $0400,y          screen RAM
;   $6C16  jsr $ffd2            CHROUT
;   $6C1B  sta $d011            VIC ctrl1
;   $6C1F  lda $0314            IRQ vector
;   $6C2D  sta $0314            IRQ vector
;   $6C3D  sta $d011            VIC ctrl1
;   $6C53  jsr $ffe4            GETIN
;   $6C5F  sta $d016            VIC ctrl2
;   $6C64  sta $d011            VIC ctrl1
;   $6C6A  sta $d400,y          SID v1
;   $6C6D  sta $d400,y          SID v1
;   $6C7A  sta $0400,y          screen RAM
;   $6CCA  lda $d012            VIC raster
;   $6CD1  lda $d011            VIC ctrl1
;   $6CDA  sta $d011            VIC ctrl1
;   $6D17  lda $d012            VIC raster
;   $6D23  sta $0400,y          screen RAM
;   $6D3A  sta $d011            VIC ctrl1
;   $6D69  sta $0314            IRQ vector
;   $6D74  sta $d011            VIC ctrl1
;   $6D85  jsr $ffba            SETLFS
;   $6D8A  jsr $ffbd            SETNAM
;   $6D8D  jsr $ffc0            OPEN
;   $6D95  jsr $ffba            SETLFS
;   $6D9E  jsr $ffbd            SETNAM
;   $6DA1  jsr $ffc0            OPEN
;   $6DA6  jsr $ffc6            CHKIN
;   $6DA9  jsr $ffe4            GETIN
;   $6DB2  jsr $ffe4            GETIN
;   $6DBA  jsr $ffc3            CLOSE
;   $6DBD  jsr $ffe7            KERNAL
;   $6DC6  jsr $ffc3            CLOSE
;   $6DC9  jsr $ffe7            KERNAL
;   $6DD1  jsr $ffba            SETLFS
;   $6DDA  jsr $ffbd            SETNAM
;   $6DDD  jsr $ffc0            OPEN
;   $6DE2  jsr $ffc6            CHKIN
;   $6DE5  jsr $ffe4            GETIN
;   $6DED  jsr $ffe4            GETIN
;   $6DF3  jsr $ffe4            GETIN
;   $6DFC  jsr $ffe4            GETIN
;   $6E02  jsr $ffe4            GETIN
;   $6E08  jsr $ffe4            GETIN
;   $6E0E  jsr $ffe4            GETIN
;   $6E23  jsr $ffc3            CLOSE
;   $6E26  jsr $ffe7            KERNAL
;   $6E30  jsr $ffe4            GETIN
;   $6E37  jsr $ffe4            GETIN
;   $6E3D  jsr $ffe4            GETIN
;   $6E43  jsr $ffe4            GETIN
;   $6E49  jsr $ffe4            GETIN
;   $6E51  jsr $ffe4            GETIN
;   $6E62  sta $dc00            CIA1 PA kbd
;   $6E65  lda $dc01            CIA1 PB kbd
;   $6E6E  sta $d020            border
;   $6E73  lda $d011            VIC ctrl1
;   $6E7E  lda $d012            VIC raster
;   $6E88  sta $d020            border
;   $6EA0  lda $d012            VIC raster
;   $6EAA  sta $d020            border
;   $6EC2  lda $d012            VIC raster
;   $6ECC  sta $d020            border
;   $6EE4  lda $d012            VIC raster
;   $6EEE  sta $d020            border
;   $7038  sty $d016            VIC ctrl2
;   $709B  jsr $ffba            SETLFS
;   $70A4  jsr $ffbd            SETNAM
;   $70AD  jsr $ffd5            LOAD
;   $70B5  jsr $ffba            SETLFS
;   $70BA  jsr $ffbd            SETNAM
;   $70BD  jsr $ffc0            OPEN
;   $70C2  jsr $ffc6            CHKIN
;   $70C5  jsr $ffe4            GETIN
;   $70CB  jsr $ffe4            GETIN
;   $70D3  jsr $ffc3            CLOSE
;   $70D6  jsr $ffe7            KERNAL
;   $7192  sta $d900,y          IO

        // data $0801-$080D (13 bytes)
        .byte $0C,$08,$0C,$08,$9E,$20,$32,$30,$36,$32,$00,$00,$00
        jmp $6af4            // $080E  4C F4 6A
        // data $0811-$115F (2383 bytes)
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$4D,$53,$30,$30,$53,$30
        .byte $30,$4D,$30,$30,$4C,$52,$4C,$00,$00,$00,$00,$00,$00,$00,$00,$00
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
        .byte $53,$30,$3A,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$00,$00,$00,$4C,$40,$59,$4C,$6E,$21,$4C
        .byte $AB,$21,$4C,$1C,$34,$4C,$51,$23,$4C,$BC,$40,$4C,$E7,$48,$4C,$4F
        .byte $4E,$4C,$73,$4D,$4C,$81,$12,$4C,$AD,$52,$4C,$90,$1B,$4C,$D5,$56
        .byte $4C,$2F,$1D,$4C,$83,$1D,$4C,$24,$53,$50,$4F,$52,$4E,$45,$57,$4F
        .byte $4C,$44,$44,$46,$30,$30,$44,$45,$30,$30,$4E,$4F,$4E,$45,$00,$00
        .byte $00,$00,$00,$00,$4D,$41,$44,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$08,$00,$00,$00,$50,$49,$43
        .byte $00,$57,$44,$53,$00,$53,$54,$52,$00,$41,$4E,$49,$00,$4D,$55,$53
        .byte $00,$2C,$50,$2C,$52,$00,$00,$30,$30,$00,$00,$00,$00,$4D,$49,$44
        .byte $49,$20,$20,$00,$00,$00,$00,$00,$00,$4E,$4F,$52,$4D,$41,$4C,$53
        .byte $54,$45,$52,$45,$4F,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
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
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $A3,$0C,$60,$01,$02,$04,$01,$02,$04,$00,$07,$0E,$00,$07,$0E,$00
        .byte $02,$02,$FE,$02,$02,$FE,$FE,$00,$01,$00,$FF,$00,$02,$04,$05,$07
        .byte $09,$0B,$1E,$18,$8B,$7E,$FA,$06,$AC,$F3,$E6,$8F,$F8,$2E,$86,$8E
        .byte $96,$9F,$A8,$B3,$BD,$C8,$D4,$E1,$EE,$FD,$8C,$78,$64,$50,$3C,$28
        .byte $14,$00,$00,$02,$03,$05,$07,$08,$0A,$0C,$0D,$0F,$11,$12,$00,$E0
        .byte $00,$05,$0A,$00,$05,$0A,$05,$0A,$0F,$05,$0A,$0F,$F9,$00,$F5,$00
        .byte $00,$00,$10,$00,$00,$20,$00,$00,$30,$00,$00,$40,$00,$00,$50,$00
        .byte $00,$60,$00,$00,$70,$00,$00,$80,$00,$00,$90,$00,$00,$A0,$00,$A9
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$D4,$D4,$D4,$00,$00,$00,$DF,$DF,$DF,$01,$01,$01,$2D
        .byte $2D,$2D,$00,$00,$00,$2D,$2D,$2D,$2D,$2D,$2D,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $4D,$4F,$4E,$4F,$20,$20,$53,$54,$45,$52,$45,$4F,$44,$45,$4C,$41
        .byte $59,$20,$4C,$3F,$52,$85,$9F,$A5,$BA,$85,$BF,$20,$88,$0D,$20,$8A
        .byte $0E,$20,$77,$0E,$A5,$90,$60,$A0,$00,$84,$90,$B1,$BB,$C9,$24,$D0
        .byte $07,$68,$68,$A5,$9F,$4C,$A5,$F4,$84,$A8,$A5,$9F,$85,$93,$F0,$20
        .byte $8C,$3C,$03,$A2,$04,$B1,$C3,$99,$3D,$03,$C8,$CA,$D0,$F7,$C6,$93
        .byte $D0,$F1,$E6,$93,$A2,$03,$BD,$3D,$03,$95,$AE,$CA,$10,$F8,$30,$08
        .byte $A5,$C3,$85,$AE,$A5,$C4,$85,$AF,$AD,$0E,$DC,$85,$AC,$AD,$00,$DD
        .byte $29,$07,$85,$AD,$A9,$00,$8D,$0E,$DC,$A9,$7F,$8D,$0D,$DD,$A9,$0F
        .byte $85,$A7,$A9,$04,$85,$A9,$A9,$85,$85,$AA,$A9,$0F,$85,$AB,$20,$AE
        .byte $FF,$20,$4D,$0F,$90,$07,$20,$AE,$FF,$A9,$05,$D0,$73,$A9,$49,$20
        .byte $A8,$FF,$20,$AE,$FF,$20,$63,$0F,$A5,$A8,$20,$A8,$FF,$A5,$A9,$20
        .byte $A8,$FF,$A9,$20,$20,$A8,$FF,$A0,$00,$B1,$AA,$20,$A8,$FF,$C8,$C0
        .byte $20,$D0,$F6,$98,$18,$65,$A8,$85,$A8,$90,$02,$E6,$A9,$98,$18,$65
        .byte $AA,$85,$AA,$90,$02,$E6,$AB,$20,$AE,$FF,$C6,$A7,$D0,$C7,$20,$6B
        .byte $0F,$A9,$1A,$20,$A8,$FF,$A9,$05,$20,$A8,$FF,$A5,$B7,$20,$A8,$FF
        .byte $A0,$00,$B1,$BB,$20,$A8,$FF,$C8,$C4,$B7,$D0,$F6,$20,$AE,$FF,$AD
        .byte $00,$DD,$09,$10,$8D,$00,$DD,$78,$2C,$00,$DD,$30,$FB,$60,$A9,$04
        .byte $A2,$80,$86,$90,$38,$60,$48,$A5,$AD,$8D,$00,$DD,$A5,$AC,$8D,$0E
        .byte $DC,$58,$68,$A6,$AE,$A4,$AF,$18,$60,$20,$04,$0F,$85,$AA,$A5,$AA
        .byte $30,$DC,$29,$02,$F0,$10,$20,$04,$0F,$A6,$B9,$8D,$21,$17,$20,$04
        .byte $0F,$A6,$B9,$8D,$5F,$11,$20,$04,$0F,$85,$AB,$20,$04,$0F,$A4,$93
        .byte $D0,$06,$20,$C7,$0E,$4C,$BC,$0E,$20,$D2,$0E,$C6,$AB,$D0,$EC,$A5
        .byte $AA,$29,$01,$F0,$C4,$60,$A0,$00,$91,$AE,$E6,$AE,$D0,$02,$E6,$AF
        .byte $60,$A4,$9F,$D0,$01,$60,$20,$C7,$0E,$A5,$AE,$C5,$B0,$D0,$06,$A5
        .byte $AF,$C5,$B1,$F0,$01,$60,$8A,$48,$EE,$3C,$03,$C6,$9F,$AD,$3C,$03
        .byte $0A,$0A,$A8,$A2,$00,$B9,$3D,$03,$95,$AE,$C8,$E8,$E0,$04,$D0,$F5
        .byte $68,$AA,$60,$AD,$00,$DD,$10,$FB,$29,$03,$AA,$AD,$11,$D0,$30,$FB
        .byte $29,$10,$F0,$0D,$AD,$12,$D0,$C9,$32,$90,$06,$29,$07,$C9,$03,$90
        .byte $F3,$8E,$00,$DD,$A9,$00,$A6,$00,$EA,$EA,$EA,$EA,$0D,$00,$DD,$4A
        .byte $4A,$EA,$0D,$00,$DD,$4A,$4A,$EA,$0D,$00,$DD,$4A,$4A,$85,$A5,$AD
        .byte $00,$DD,$09,$10,$8D,$00,$DD,$29,$C0,$05,$A5,$60,$A5,$BA,$20,$B1
        .byte $FF,$24,$90,$30,$0B,$A9,$FF,$20,$93,$FF,$24,$90,$30,$02,$18,$60
        .byte $38,$60,$20,$73,$0F,$A9,$57,$4C,$A8,$FF,$20,$73,$0F,$A9,$45,$4C
        .byte $A8,$FF,$20,$4D,$0F,$90,$03,$68,$68,$60,$A9,$4D,$20,$A8,$FF,$A9
        .byte $2D,$4C,$A8,$FF,$A9,$03,$85,$31,$A5,$22,$C5,$08,$D0,$23,$20,$0A
        .byte $F5,$50,$FE,$B8,$AD,$01,$1C,$99,$00,$03,$C8,$D0,$F4,$A0,$BA,$50
        .byte $FE,$B8,$AD,$01,$1C,$99,$00,$01,$C8,$D0,$F4,$20,$E0,$F8,$6C,$14
        .byte $00,$A9,$00,$4C,$69,$F9,$A0,$00,$84,$21,$AD,$06,$02,$C9,$2A,$F0
        .byte $51,$A4,$21,$A2,$00,$B9,$02,$03,$10,$2C,$29,$07,$C9,$02,$D0,$26
        .byte $BD,$06,$02,$C9,$2A,$F0,$3B,$C9,$0D,$F0,$37,$C9,$3F,$F0,$05,$D9
        .byte $05,$03,$D0,$12,$C8,$E8,$EC,$05,$02,$90,$E5,$B9,$05,$03,$C9,$A0
        .byte $F0,$20,$E0,$10,$F0,$1C,$A5,$21,$18,$69,$20,$85,$21,$90,$C2,$AD
        .byte $00,$03,$F0,$29,$85,$08,$AD,$01,$03,$C5,$09,$F0,$20,$85,$09,$4C
        .byte $00,$04,$A4,$21,$B9,$03,$03,$85,$08,$B9,$04,$03,$85,$09,$A9,$AD
        .byte $85,$14,$A9,$04,$85,$15,$A9,$02,$85,$3C,$4C,$00,$04,$A9,$FF,$85
        .byte $3C,$AD,$00,$03,$D0,$06,$A5,$3C,$09,$01,$85,$3C,$A5,$3C,$20,$74
        .byte $05,$A5,$3C,$30,$54,$29,$02,$F0,$0F,$AD,$02,$03,$20,$74,$05,$AD
        .byte $03,$03,$20,$74,$05,$A9,$04,$2C,$A9,$02,$8D,$FA,$04,$A4,$3C,$98
        .byte $29,$01,$F0,$05,$AE,$01,$03,$CA,$2C,$A2,$FE,$98,$29,$02,$F0,$07
        .byte $CA,$CA,$98,$29,$FD,$85,$3C,$86,$1F,$8A,$20,$74,$05,$AD,$00,$03
        .byte $20,$74,$05,$EE,$FA,$04,$C6,$1F,$D0,$F3,$AD,$00,$03,$F0,$0A,$85
        .byte $08,$AD,$01,$03,$85,$09,$4C,$00,$04,$A9,$01,$4C,$69,$F9,$A9,$02
        .byte $8D,$00,$18,$A9,$12,$85,$08,$A9,$01,$85,$09,$A9,$32,$85,$14,$A9
        .byte $04,$85,$15,$A2,$00,$BD,$06,$02,$C9,$2C,$F0,$06,$E8,$EC,$05,$02
        .byte $D0,$F3,$8E,$05,$02,$AD,$06,$02,$C9,$30,$D0,$03,$20,$62,$05,$AD
        .byte $06,$02,$C9,$3A,$D0,$03,$20,$62,$05,$A9,$E0,$85,$01,$A5,$01,$30
        .byte $FC,$F0,$F6,$4C,$E7,$EB,$A2,$00,$BD,$07,$02,$9D,$06,$02,$E8,$EC
        .byte $05,$02,$D0,$F4,$CE,$05,$02,$60,$AA,$4A,$4A,$4A,$4A,$8D,$9A,$05
        .byte $8A,$29,$0F,$AA,$BC,$B0,$05,$A9,$00,$8D,$00,$18,$A9,$04,$2C,$00
        .byte $18,$D0,$FB,$8C,$00,$18,$98,$0A,$29,$0F,$8D,$00,$18,$A0,$00,$B9
        .byte $B0,$05,$8D,$00,$18,$0A,$29,$0F,$EA,$8D,$00,$18,$A9,$02,$48,$68
        .byte $8D,$00,$18,$60,$0F,$07,$0D,$05,$0B,$03,$09,$01,$0E,$06,$0C,$04
        .byte $0A,$02,$08,$00,$0E,$06,$0C,$04,$0A,$02,$08,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        lda $0335            // $1160  AD 35 03
        sta $115d            // $1163  8D 5D 11
        clc                  // $1166  18
        adc #$02             // $1167  69 02
        sta $0917            // $1169  8D 17 09
        lda $0336            // $116C  AD 36 03
        sta $115e            // $116F  8D 5E 11
        adc #$00             // $1172  69 00
        sta $0918            // $1174  8D 18 09
        lda #$04             // $1177  A9 04
        sta $0981            // $1179  8D 81 09
        jsr $40bc            // $117C  20 BC 40
        lda $0989            // $117F  AD 89 09
        beq $11cb            // $1182  F0 47
        lda #$08             // $1184  A9 08
        ldx $098a            // $1186  AE 8A 09
        ldy #$08             // $1189  A0 08
        jsr $ffba            // $118B  20 BA FF  SETLFS
        ldy #$00             // $118E  A0 00
        lda $08f4,y          // $1190  B9 F4 08
        iny                  // $1193  C8
        cmp #$00             // $1194  C9 00
        bne $1190            // $1196  D0 F8
        dey                  // $1198  88
        ldx #$14             // $1199  A2 14
        lda $098e,x          // $119B  BD 8E 09
        sta $08f4,y          // $119E  99 F4 08
        inx                  // $11A1  E8
        iny                  // $11A2  C8
        cpx #$18             // $11A3  E0 18
        bne $119b            // $11A5  D0 F4
        tya                  // $11A7  98
        ldx #$f4             // $11A8  A2 F4
        ldy #$08             // $11AA  A0 08
        jsr $ffbd            // $11AC  20 BD FF  SETNAM
        jsr $ffc0            // $11AF  20 C0 FF  OPEN
        ldx #$08             // $11B2  A2 08
        jsr $ffc6            // $11B4  20 C6 FF  CHKIN
        jsr $ffe4            // $11B7  20 E4 FF  GETIN
        sta $1721            // $11BA  8D 21 17
        jsr $ffe4            // $11BD  20 E4 FF  GETIN
        sta $115f            // $11C0  8D 5F 11
        lda #$08             // $11C3  A9 08
        jsr $ffc3            // $11C5  20 C3 FF  CLOSE
        jsr $ffe7            // $11C8  20 E7 FF
        lda $115d            // $11CB  AD 5D 11
        sta $c3              // $11CE  85 C3
        lda $115e            // $11D0  AD 5E 11
        sta $c4              // $11D3  85 C4
        lda #$0d             // $11D5  A9 0D
        sta $1204            // $11D7  8D 04 12
        lda $1721            // $11DA  AD 21 17
        ldy #$00             // $11DD  A0 00
        sta ($c3),y          // $11DF  91 C3
        lda $115f            // $11E1  AD 5F 11
        iny                  // $11E4  C8
        sta ($c3),y          // $11E5  91 C3
        lda $1721            // $11E7  AD 21 17
        cmp #$ff             // $11EA  C9 FF
        bne $11f3            // $11EC  D0 05
        lda #$00             // $11EE  A9 00
        sta $1204            // $11F0  8D 04 12
        lda $0335            // $11F3  AD 35 03
        sta $c3              // $11F6  85 C3
        lda $0336            // $11F8  AD 36 03
        sta $c4              // $11FB  85 C4
        lda #$36             // $11FD  A9 36
        sta $01              // $11FF  85 01
        ldy #$00             // $1201  A0 00
        lda #$0d             // $1203  A9 0D
        sta ($c3),y          // $1205  91 C3
        iny                  // $1207  C8
        bne $1203            // $1208  D0 F9
        inc $c4              // $120A  E6 C4
        lda $c4              // $120C  A5 C4
        cmp #$bf             // $120E  C9 BF
        bne $1203            // $1210  D0 F1
        lda $115d            // $1212  AD 5D 11
        sta $c3              // $1215  85 C3
        sta $0335            // $1217  8D 35 03
        lda $115e            // $121A  AD 5E 11
        sta $c4              // $121D  85 C4
        sta $0336            // $121F  8D 36 03
        ldy #$00             // $1222  A0 00
        lda ($c3),y          // $1224  B1 C3
        ldx $1721            // $1226  AE 21 17
        cpx #$ff             // $1229  E0 FF
        beq $123c            // $122B  F0 0F
        clc                  // $122D  18
        asl a                // $122E  0A
        bcs $124e            // $122F  B0 1D
        asl a                // $1231  0A
        bcc $123a            // $1232  90 06
        ror a                // $1234  6A
        sec                  // $1235  38
        ror a                // $1236  6A
        jmp $123c            // $1237  4C 3C 12
        lsr a                // $123A  4A
        lsr a                // $123B  4A
        sta ($c3),y          // $123C  91 C3
        iny                  // $123E  C8
        bne $1224            // $123F  D0 E3
        inc $c4              // $1241  E6 C4
        lda $c4              // $1243  A5 C4
        cmp #$bf             // $1245  C9 BF
        bne $1224            // $1247  D0 DB
        lda #$37             // $1249  A9 37
        sta $01              // $124B  85 01
        rts                  // $124D  60
        asl a                // $124E  0A
        bcs $1257            // $124F  B0 06
        lsr a                // $1251  4A
        sec                  // $1252  38
        ror a                // $1253  6A
        jmp $123c            // $1254  4C 3C 12
        sec                  // $1257  38
        ror a                // $1258  6A
        jmp $123b            // $1259  4C 3B 12
        ldx #$f7             // $125C  A2 F7
        ldy #$c4             // $125E  A0 C4
        jmp $378c            // $1260  4C 8C 37
        ldy #$00             // $1263  A0 00
        lda $d800,y          // $1265  B9 00 D8  colour RAM
        sta $fb00,y          // $1268  99 00 FB
        lda $d900,y          // $126B  B9 00 D9
        sta $fc00,y          // $126E  99 00 FC
        lda $da00,y          // $1271  B9 00 DA
        sta $fd00,y          // $1274  99 00 FD
        lda $db00,y          // $1277  B9 00 DB
        sta $fe00,y          // $127A  99 00 FE
        iny                  // $127D  C8
        bne $1265            // $127E  D0 E5
        rts                  // $1280  60
        sei                  // $1281  78
        lda #$00             // $1282  A9 00
        sta $1714            // $1284  8D 14 17
        sta $19c9            // $1287  8D C9 19
        lda #$36             // $128A  A9 36
        sta $01              // $128C  85 01
        lda $07ed            // $128E  AD ED 07
        cmp #$80             // $1291  C9 80
        beq $1298            // $1293  F0 03
        jmp $137e            // $1295  4C 7E 13
        lda #$20             // $1298  A9 20
        ldy #$00             // $129A  A0 00
        sta $06a8,y          // $129C  99 A8 06
        sta $06d0,y          // $129F  99 D0 06
        sta $06f8,y          // $12A2  99 F8 06
        sta $0720,y          // $12A5  99 20 07
        sta $0748,y          // $12A8  99 48 07
        sta $0770,y          // $12AB  99 70 07
        sta $0680,y          // $12AE  99 80 06
        iny                  // $12B1  C8
        cpy #$28             // $12B2  C0 28
        bne $129c            // $12B4  D0 E6
        lda $1721            // $12B6  AD 21 17
        cmp #$ff             // $12B9  C9 FF
        bne $12e9            // $12BB  D0 2C
        lda $0335            // $12BD  AD 35 03
        sta $c3              // $12C0  85 C3
        lda $0336            // $12C2  AD 36 03
        sta $c4              // $12C5  85 C4
        ldy #$01             // $12C7  A0 01
        lda ($c3),y          // $12C9  B1 C3
        cmp #$ff             // $12CB  C9 FF
        beq $12d7            // $12CD  F0 08
        iny                  // $12CF  C8
        bne $12c9            // $12D0  D0 F7
        inc $c4              // $12D2  E6 C4
        jmp $12c9            // $12D4  4C C9 12
        tya                  // $12D7  98
        clc                  // $12D8  18
        adc $c3              // $12D9  65 C3
        sta $c3              // $12DB  85 C3
        lda #$00             // $12DD  A9 00
        adc $c4              // $12DF  65 C4
        sta $c4              // $12E1  85 C4
        jsr $19d0            // $12E3  20 D0 19
        jmp $137e            // $12E6  4C 7E 13
        lda #$17             // $12E9  A9 17
        sta $d018            // $12EB  8D 18 D0  VIC ptrs
        lda $042a            // $12EE  AD 2A 04
        asl a                // $12F1  0A
        asl a                // $12F2  0A
        bcs $12f8            // $12F3  B0 03
        jsr $205c            // $12F5  20 5C 20
        lda #$40             // $12F8  A9 40
        ldy #$00             // $12FA  A0 00
        sta $06d1,y          // $12FC  99 D1 06
        sta $0721,y          // $12FF  99 21 07
        iny                  // $1302  C8
        cpy #$26             // $1303  C0 26
        bne $12fc            // $1305  D0 F5
        lda #$0e             // $1307  A9 0E
        ldy #$00             // $1309  A0 00
        sta $dad1,y          // $130B  99 D1 DA
        sta $db21,y          // $130E  99 21 DB
        iny                  // $1311  C8
        cpy #$26             // $1312  C0 26
        bne $130b            // $1314  D0 F5
        lda #$5d             // $1316  A9 5D
        sta $06f8            // $1318  8D F8 06
        sta $071f            // $131B  8D 1F 07
        lda #$70             // $131E  A9 70
        sta $06d0            // $1320  8D D0 06
        lda #$6e             // $1323  A9 6E
        sta $06f7            // $1325  8D F7 06
        lda #$6d             // $1328  A9 6D
        sta $0720            // $132A  8D 20 07
        lda #$7d             // $132D  A9 7D
        sta $0747            // $132F  8D 47 07
        lda $0335            // $1332  AD 35 03
        sta $c3              // $1335  85 C3
        lda $0336            // $1337  AD 36 03
        sta $c4              // $133A  85 C4
        ldy #$00             // $133C  A0 00
        lda #$07             // $133E  A9 07
        sta $daa9,y          // $1340  99 A9 DA
        iny                  // $1343  C8
        cpy #$26             // $1344  C0 26
        bne $1340            // $1346  D0 F8
        jsr $19d0            // $1348  20 D0 19
        jsr $19d0            // $134B  20 D0 19
        ldy #$00             // $134E  A0 00
        ldx #$00             // $1350  A2 00
        lda $06f9,y          // $1352  B9 F9 06
        cmp #$22             // $1355  C9 22
        bne $135e            // $1357  D0 05
        inx                  // $1359  E8
        cpx #$02             // $135A  E0 02
        beq $1363            // $135C  F0 05
        iny                  // $135E  C8
        cpy #$25             // $135F  C0 25
        bne $1352            // $1361  D0 EF
        iny                  // $1363  C8
        sty $171c            // $1364  8C 1C 17
        lda #$26             // $1367  A9 26
        sec                  // $1369  38
        sbc $171c            // $136A  ED 1C 17
        lsr a                // $136D  4A
        ldx #$00             // $136E  A2 00
        tay                  // $1370  A8
        lda $06f9,x          // $1371  BD F9 06
        sta $06a9,y          // $1374  99 A9 06
        inx                  // $1377  E8
        iny                  // $1378  C8
        cpx $171c            // $1379  EC 1C 17
        bne $1371            // $137C  D0 F3
        cli                  // $137E  58
        lda #$00             // $137F  A9 00
        sta $1d82            // $1381  8D 82 1D
        sta $0988            // $1384  8D 88 09
        jsr $1263            // $1387  20 63 12
        jsr $52ad            // $138A  20 AD 52
        lda #$00             // $138D  A9 00
        ldy #$04             // $138F  A0 04
        sta $dc07,y          // $1391  99 07 DC
        dey                  // $1394  88
        bne $1391            // $1395  D0 FA
        lda #$3a             // $1397  A9 3A
        sta $058c            // $1399  8D 8C 05
        lda $0984            // $139C  AD 84 09
        beq $13a6            // $139F  F0 05
        lda $07ed            // $13A1  AD ED 07
        beq $13a6            // $13A4  F0 00
        lda #$00             // $13A6  A9 00
        sta $171b            // $13A8  8D 1B 17
        lda $02              // $13AB  A5 02
        cmp #$63             // $13AD  C9 63
        bne $13d7            // $13AF  D0 26
        lda $0984            // $13B1  AD 84 09
        cmp #$00             // $13B4  C9 00
        bne $13ca            // $13B6  D0 12
        ldy #$00             // $13B8  A0 00
        lda #$01             // $13BA  A9 01
        sta $d870,y          // $13BC  99 70 D8
        sta $d898,y          // $13BF  99 98 D8
        sta $d8c0,y          // $13C2  99 C0 D8
        iny                  // $13C5  C8
        cpy #$07             // $13C6  C0 07
        bne $13bc            // $13C8  D0 F2
        sei                  // $13CA  78
        lda #$07             // $13CB  A9 07
        sta $0a3b            // $13CD  8D 3B 0A
        sta $0a3c            // $13D0  8D 3C 0A
        cli                  // $13D3  58
        jmp $13e3            // $13D4  4C E3 13
        lda #$00             // $13D7  A9 00
        sei                  // $13D9  78
        sta $0a3c            // $13DA  8D 3C 0A
        lda #$07             // $13DD  A9 07
        sta $0a3b            // $13DF  8D 3B 0A
        cli                  // $13E2  58
        lda $07ed            // $13E3  AD ED 07
        cmp #$00             // $13E6  C9 00
        beq $13f5            // $13E8  F0 0B
        jsr $19ca            // $13EA  20 CA 19
        lda $19c9            // $13ED  AD C9 19
        beq $13f8            // $13F0  F0 06
        jmp $15cc            // $13F2  4C CC 15
        jsr $1b2a            // $13F5  20 2A 1B
        ldy #$00             // $13F8  A0 00
        lda $0a57,y          // $13FA  B9 57 0A
        and #$0f             // $13FD  29 0F
        cmp #$00             // $13FF  C9 00
        bne $1406            // $1401  D0 03
        clc                  // $1403  18
        adc #$01             // $1404  69 01
        clc                  // $1406  18
        cpy #$00             // $1407  C0 00
        bne $141b            // $1409  D0 10
        sta $d025            // $140B  8D 25 D0
        ldx $098b            // $140E  AE 8B 09
        cpx #$80             // $1411  E0 80
        bne $143d            // $1413  D0 28
        sta $d027            // $1415  8D 27 D0
        jmp $143d            // $1418  4C 3D 14
        cpy #$01             // $141B  C0 01
        bne $142f            // $141D  D0 10
        sta $d02e            // $141F  8D 2E D0
        sta $d02d            // $1422  8D 2D D0
        cpx #$80             // $1425  E0 80
        bne $143d            // $1427  D0 14
        sta $d028            // $1429  8D 28 D0
        jmp $143d            // $142C  4C 3D 14
        cpy #$02             // $142F  C0 02
        bne $1441            // $1431  D0 0E
        sta $d026            // $1433  8D 26 D0
        cpx #$80             // $1436  E0 80
        bne $143d            // $1438  D0 03
        sta $d029            // $143A  8D 29 D0
        iny                  // $143D  C8
        jmp $13fa            // $143E  4C FA 13
        lda $097f            // $1441  AD 7F 09
        cmp #$80             // $1444  C9 80
        bne $147d            // $1446  D0 35
        lda $098b            // $1448  AD 8B 09
        cmp #$80             // $144B  C9 80
        bne $147d            // $144D  D0 2E
        ldy #$00             // $144F  A0 00
        lda $0a5a,y          // $1451  B9 5A 0A
        and #$0f             // $1454  29 0F
        cmp #$00             // $1456  C9 00
        bne $145d            // $1458  D0 03
        clc                  // $145A  18
        adc #$01             // $145B  69 01
        clc                  // $145D  18
        cpy #$00             // $145E  C0 00
        bne $1468            // $1460  D0 06
        sta $d02a            // $1462  8D 2A D0
        jmp $1479            // $1465  4C 79 14
        cpy #$01             // $1468  C0 01
        bne $1472            // $146A  D0 06
        sta $d02b            // $146C  8D 2B D0
        jmp $1479            // $146F  4C 79 14
        cpy #$02             // $1472  C0 02
        bne $147d            // $1474  D0 07
        sta $d02c            // $1476  8D 2C D0
        iny                  // $1479  C8
        jmp $1451            // $147A  4C 51 14
        jsr $2134            // $147D  20 34 21
        lda #$02             // $1480  A9 02
        sta $15c2            // $1482  8D C2 15
        lda #$00             // $1485  A9 00
        sta $204b            // $1487  8D 4B 20
        lda $07f7            // $148A  AD F7 07
        cmp #$80             // $148D  C9 80
        beq $14a3            // $148F  F0 12
        lda #$00             // $1491  A9 00
        sta $1711            // $1493  8D 11 17
        lda $07f7            // $1496  AD F7 07
        cmp #$60             // $1499  C9 60
        beq $14a0            // $149B  F0 03
        jmp $1da8            // $149D  4C A8 1D
        jmp $20b0            // $14A0  4C B0 20
        ldx $15c2            // $14A3  AE C2 15
        lda $0a87,x          // $14A6  BD 87 0A
        lsr a                // $14A9  4A
        bcs $14dc            // $14AA  B0 30
        lda #$00             // $14AC  A9 00
        ldy #$20             // $14AE  A0 20
        cpx #$02             // $14B0  E0 02
        bne $14c0            // $14B2  D0 0C
        sta $d004            // $14B4  8D 04 D0
        sty $062a            // $14B7  8C 2A 06
        sty $062b            // $14BA  8C 2B 06
        jmp $15af            // $14BD  4C AF 15
        cpx #$01             // $14C0  E0 01
        bne $14d0            // $14C2  D0 0C
        sta $d002            // $14C4  8D 02 D0
        sty $0602            // $14C7  8C 02 06
        sty $0603            // $14CA  8C 03 06
        jmp $15af            // $14CD  4C AF 15
        sta $d000            // $14D0  8D 00 D0
        sty $05da            // $14D3  8C DA 05
        sty $05db            // $14D6  8C DB 05
        jmp $15af            // $14D9  4C AF 15
        ldy #$60             // $14DC  A0 60
        ldx $15c2            // $14DE  AE C2 15
        lda $0d59,x          // $14E1  BD 59 0D
        cmp $1804,y          // $14E4  D9 04 18
        bne $14fd            // $14E7  D0 14
        lda #$5a             // $14E9  A9 5A
        clc                  // $14EB  18
        cpy #$30             // $14EC  C0 30
        bcs $1503            // $14EE  B0 13
        clc                  // $14F0  18
        lda $0d53,x          // $14F1  BD 53 0D
        cmp $17a0,y          // $14F4  D9 A0 17
        lda #$82             // $14F7  A9 82
        beq $1503            // $14F9  F0 08
        bcs $1503            // $14FB  B0 06
        dey                  // $14FD  88
        bne $14e1            // $14FE  D0 E1
        jmp $15af            // $1500  4C AF 15
        cpy #$30             // $1503  C0 30
        bne $1509            // $1505  D0 02
        lda #$82             // $1507  A9 82
        cpy #$31             // $1509  C0 31
        bmi $1514            // $150B  30 07
        pha                  // $150D  48
        tya                  // $150E  98
        sec                  // $150F  38
        sbc #$30             // $1510  E9 30
        tay                  // $1512  A8
        pla                  // $1513  68
        cpx #$02             // $1514  E0 02
        bne $154a            // $1516  D0 32
        sta $d005            // $1518  8D 05 D0
        lda $1868,y          // $151B  B9 68 18
        sta $d004            // $151E  8D 04 D0
        lda $189b,y          // $1521  B9 9B 18
        sta $07fa            // $1524  8D FA 07
        lda $204b            // $1527  AD 4B 20
        cmp #$80             // $152A  C9 80
        beq $1535            // $152C  F0 07
        lda $07f7            // $152E  AD F7 07
        cmp #$80             // $1531  C9 80
        bne $153b            // $1533  D0 06
        ldx $15c2            // $1535  AE C2 15
        jsr $1df5            // $1538  20 F5 1D
        lda $2049            // $153B  AD 49 20
        sta $062a            // $153E  8D 2A 06
        lda $204a            // $1541  AD 4A 20
        sta $062b            // $1544  8D 2B 06
        jmp $15af            // $1547  4C AF 15
        cpx #$01             // $154A  E0 01
        bne $1580            // $154C  D0 32
        sta $d003            // $154E  8D 03 D0
        lda $1868,y          // $1551  B9 68 18
        sta $d002            // $1554  8D 02 D0
        lda $189b,y          // $1557  B9 9B 18
        sta $07f9            // $155A  8D F9 07
        lda $204b            // $155D  AD 4B 20
        cmp #$80             // $1560  C9 80
        beq $156b            // $1562  F0 07
        lda $07f7            // $1564  AD F7 07
        cmp #$80             // $1567  C9 80
        bne $1571            // $1569  D0 06
        ldx $15c2            // $156B  AE C2 15
        jsr $1df5            // $156E  20 F5 1D
        lda $2049            // $1571  AD 49 20
        sta $0602            // $1574  8D 02 06
        lda $204a            // $1577  AD 4A 20
        sta $0603            // $157A  8D 03 06
        jmp $15af            // $157D  4C AF 15
        sta $d001            // $1580  8D 01 D0
        lda $1868,y          // $1583  B9 68 18
        sta $d000            // $1586  8D 00 D0
        lda $189b,y          // $1589  B9 9B 18
        sta $07f8            // $158C  8D F8 07
        lda $204b            // $158F  AD 4B 20
        cmp #$80             // $1592  C9 80
        beq $159d            // $1594  F0 07
        lda $07f7            // $1596  AD F7 07
        cmp #$80             // $1599  C9 80
        bne $15a3            // $159B  D0 06
        ldx $15c2            // $159D  AE C2 15
        jsr $1df5            // $15A0  20 F5 1D
        lda $2049            // $15A3  AD 49 20
        sta $05da            // $15A6  8D DA 05
        lda $204a            // $15A9  AD 4A 20
        sta $05db            // $15AC  8D DB 05
        ldx $15c2            // $15AF  AE C2 15
        dex                  // $15B2  CA
        stx $15c2            // $15B3  8E C2 15
        cpx #$ff             // $15B6  E0 FF
        beq $15c3            // $15B8  F0 09
        lda #$00             // $15BA  A9 00
        sta $204b            // $15BC  8D 4B 20
        jmp $148a            // $15BF  4C 8A 14
        // data $15C2-$15C2 (1 bytes)
        .byte $00
        lda $02              // $15C3  A5 02
        cmp #$63             // $15C5  C9 63
        bne $15cc            // $15C7  D0 03
        jsr $1bf6            // $15C9  20 F6 1B
        lda $c6              // $15CC  A5 C6
        bne $15e0            // $15CE  D0 10
        lda $0a3b            // $15D0  AD 3B 0A
        beq $15d8            // $15D3  F0 03
        jmp $18cf            // $15D5  4C CF 18
        lda $0a3c            // $15D8  AD 3C 0A
        beq $163e            // $15DB  F0 61
        jmp $18cf            // $15DD  4C CF 18
        lda $0984            // $15E0  AD 84 09
        beq $15ff            // $15E3  F0 1A
        lda $0277            // $15E5  AD 77 02
        cmp #$0d             // $15E8  C9 0D
        bne $15ff            // $15EA  D0 13
        lda $171b            // $15EC  AD 1B 17
        cmp #$80             // $15EF  C9 80
        beq $15f9            // $15F1  F0 06
        jsr $1b90            // $15F3  20 90 1B
        jmp $161d            // $15F6  4C 1D 16
        jsr $1beb            // $15F9  20 EB 1B
        jmp $161d            // $15FC  4C 1D 16
        lda $0277            // $15FF  AD 77 02
        cmp #$87             // $1602  C9 87
        beq $163e            // $1604  F0 38
        cmp #$88             // $1606  C9 88
        beq $163e            // $1608  F0 34
        cmp #$50             // $160A  C9 50
        bne $1611            // $160C  D0 03
        jmp $16ad            // $160E  4C AD 16
        cmp #$20             // $1611  C9 20
        bne $161d            // $1613  D0 08
        lda #$88             // $1615  A9 88
        sta $0277            // $1617  8D 77 02
        jmp $163e            // $161A  4C 3E 16
        pha                  // $161D  48
        lda #$00             // $161E  A9 00
        sta $c6              // $1620  85 C6
        sta $0277            // $1622  8D 77 02
        pla                  // $1625  68
        cmp #$4e             // $1626  C9 4E
        bne $162d            // $1628  D0 03
        jmp $1674            // $162A  4C 74 16
        cmp #$46             // $162D  C9 46
        bne $1634            // $162F  D0 03
        jmp $1689            // $1631  4C 89 16
        cmp #$53             // $1634  C9 53
        bne $163b            // $1636  D0 03
        jmp $16a3            // $1638  4C A3 16
        jmp $18cf            // $163B  4C CF 18
        lda #$37             // $163E  A9 37
        sta $01              // $1640  85 01
        lda #$42             // $1642  A9 42
        sta $1714            // $1644  8D 14 17
        sta $dc05            // $1647  8D 05 DC
        lda $1715            // $164A  AD 15 17
        bne $1650            // $164D  D0 01
        rts                  // $164F  60
        lda #$00             // $1650  A9 00
        sta $1715            // $1652  8D 15 17
        lda $1716            // $1655  AD 16 17
        sta $097f            // $1658  8D 7F 09
        lda $1717            // $165B  AD 17 17
        sta $0982            // $165E  8D 82 09
        lda $1718            // $1661  AD 18 17
        sta $0983            // $1664  8D 83 09
        lda $1719            // $1667  AD 19 17
        sta $0985            // $166A  8D 85 09
        lda $171a            // $166D  AD 1A 17
        sta $0986            // $1670  8D 86 09
        rts                  // $1673  60
        lda $1714            // $1674  AD 14 17
        beq $1686            // $1677  F0 0D
        sei                  // $1679  78
        lda $216d            // $167A  AD 6D 21
        sta $0aaf            // $167D  8D AF 0A
        lda #$00             // $1680  A9 00
        sta $1714            // $1682  8D 14 17
        cli                  // $1685  58
        jmp $163b            // $1686  4C 3B 16
        lda $1714            // $1689  AD 14 17
        bne $1686            // $168C  D0 F8
        ldy #$16             // $168E  A0 16
        sei                  // $1690  78
        lda $0aaf            // $1691  AD AF 0A
        sta $216d            // $1694  8D 6D 21
        sty $0aaf            // $1697  8C AF 0A
        lda #$80             // $169A  A9 80
        sta $1714            // $169C  8D 14 17
        cli                  // $169F  58
        jmp $163b            // $16A0  4C 3B 16
        lda $1714            // $16A3  AD 14 17
        bne $1686            // $16A6  D0 DE
        ldy #$a5             // $16A8  A0 A5
        jmp $1690            // $16AA  4C 90 16
        lda $0a3b            // $16AD  AD 3B 0A
        sta $170f            // $16B0  8D 0F 17
        lda $0a3c            // $16B3  AD 3C 0A
        sta $1710            // $16B6  8D 10 17
        lda $0a9f            // $16B9  AD 9F 0A
        sta $1712            // $16BC  8D 12 17
        lda #$00             // $16BF  A9 00
        sta $0a3b            // $16C1  8D 3B 0A
        sta $0a3c            // $16C4  8D 3C 0A
        sta $d418            // $16C7  8D 18 D4  SID vol
        sta $c6              // $16CA  85 C6
        lda $0337            // $16CC  AD 37 03
        cmp #$cf             // $16CF  C9 CF
        beq $16e1            // $16D1  F0 0E
        lda $0aa0            // $16D3  AD A0 0A
        sta $1713            // $16D6  8D 13 17
        lda #$00             // $16D9  A9 00
        sta $de18            // $16DB  8D 18 DE
        sta $df18            // $16DE  8D 18 DF
        ldy #$00             // $16E1  A0 00
        lda $c6              // $16E3  A5 C6
        beq $16e3            // $16E5  F0 FC
        lda $1712            // $16E7  AD 12 17
        sta $d418            // $16EA  8D 18 D4  SID vol
        lda $0337            // $16ED  AD 37 03
        cmp #$cf             // $16F0  C9 CF
        beq $1700            // $16F2  F0 0C
        lda $1713            // $16F4  AD 13 17
        sta $de18            // $16F7  8D 18 DE
        lda $1713            // $16FA  AD 13 17
        sta $df18            // $16FD  8D 18 DF
        lda $170f            // $1700  AD 0F 17
        sta $0a3b            // $1703  8D 3B 0A
        lda $1710            // $1706  AD 10 17
        sta $0a3c            // $1709  8D 3C 0A
        jmp $161d            // $170C  4C 1D 16
        // data $170F-$18CE (448 bytes)
        .byte $00,$00,$00,$00,$00,$42,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$F2,$F1,$F0,$EF,$EE,$ED,$EC,$EB,$EC,$ED
        .byte $EE,$EF,$F0,$F1,$F2,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$FC
        .byte $FB,$FA,$F9,$F8,$F7,$F6,$F5,$F4,$F3,$F4,$F5,$F6,$F7,$F8,$F9,$FA
        .byte $FB,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$EA,$E9,$E8,$E7,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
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
        .byte $D5,$D8,$DD,$E5,$E8,$ED,$F0,$F5,$F8,$FD,$00,$00,$00,$0B,$0D,$0E
        .byte $0D,$21,$0B,$0D,$0E,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$21,$0B,$0D
        .byte $0E,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$0E,$0D
        .byte $21,$0B,$0D,$0E,$0D,$21,$0B,$0D,$0E,$0D,$0E,$0D,$21,$00,$00,$00
        lda $0984            // $18CF  AD 84 09
        beq $18d7            // $18D2  F0 03
        jmp $191f            // $18D4  4C 1F 19
        lda $19c9            // $18D7  AD C9 19
        beq $18df            // $18DA  F0 03
        jmp $191f            // $18DC  4C 1F 19
        ldy $171d            // $18DF  AC 1D 17
        dey                  // $18E2  88
        sty $171d            // $18E3  8C 1D 17
        cpy #$00             // $18E6  C0 00
        beq $18ed            // $18E8  F0 03
        jmp $191f            // $18EA  4C 1F 19
        lda #$46             // $18ED  A9 46
        sta $171d            // $18EF  8D 1D 17
        ldy #$1a             // $18F2  A0 1A
        lda $d829,y          // $18F4  B9 29 D8
        tax                  // $18F7  AA
        dey                  // $18F8  88
        lda $d829,y          // $18F9  B9 29 D8
        iny                  // $18FC  C8
        sta $d829,y          // $18FD  99 29 D8
        dey                  // $1900  88
        dey                  // $1901  88
        bne $18f9            // $1902  D0 F5
        txa                  // $1904  8A
        sta $d82a            // $1905  8D 2A D8
        ldy #$01             // $1908  A0 01
        lda $d855            // $190A  AD 55 D8
        tax                  // $190D  AA
        lda $d855,y          // $190E  B9 55 D8
        dey                  // $1911  88
        sta $d855,y          // $1912  99 55 D8
        iny                  // $1915  C8
        iny                  // $1916  C8
        cpy #$14             // $1917  C0 14
        bne $190e            // $1919  D0 F3
        txa                  // $191B  8A
        sta $d854,y          // $191C  99 54 D8
        lda $02              // $191F  A5 02
        cmp #$63             // $1921  C9 63
        bne $1928            // $1923  D0 03
        jmp $13e3            // $1925  4C E3 13
        ldy $171f            // $1928  AC 1F 17
        dey                  // $192B  88
        cpy #$00             // $192C  C0 00
        beq $1936            // $192E  F0 06
        sty $171f            // $1930  8C 1F 17
        jmp $19ac            // $1933  4C AC 19
        ldy #$3c             // $1936  A0 3C
        sty $171f            // $1938  8C 1F 17
        lda $0a87            // $193B  AD 87 0A
        lsr a                // $193E  4A
        bcs $196e            // $193F  B0 2D
        lda $0a88            // $1941  AD 88 0A
        lsr a                // $1944  4A
        bcs $196e            // $1945  B0 27
        lda $0a89            // $1947  AD 89 0A
        lsr a                // $194A  4A
        bcs $196e            // $194B  B0 21
        lda $0a51            // $194D  AD 51 0A
        bne $195f            // $1950  D0 0D
        lda $0a52            // $1952  AD 52 0A
        bne $195f            // $1955  D0 08
        lda $0a53            // $1957  AD 53 0A
        bne $195f            // $195A  D0 03
        jmp $13e3            // $195C  4C E3 13
        ldy $196d            // $195F  AC 6D 19
        dey                  // $1962  88
        sty $196d            // $1963  8C 6D 19
        cpy #$00             // $1966  C0 00
        beq $196e            // $1968  F0 04
        jmp $13e3            // $196A  4C E3 13
        // data $196D-$196D (1 bytes)
        .byte $02
        ldy #$02             // $196E  A0 02
        sty $196d            // $1970  8C 6D 19
        ldy $1722            // $1973  AC 22 17
        iny                  // $1976  C8
        cpy #$0f             // $1977  C0 0F
        bne $197d            // $1979  D0 02
        ldy #$00             // $197B  A0 00
        sty $1722            // $197D  8C 22 17
        lda $1725,y          // $1980  B9 25 17
        sta $07fb            // $1983  8D FB 07
        ldy $1723            // $1986  AC 23 17
        iny                  // $1989  C8
        cpy #$12             // $198A  C0 12
        bne $1990            // $198C  D0 02
        ldy #$00             // $198E  A0 00
        sty $1723            // $1990  8C 23 17
        lda $174e,y          // $1993  B9 4E 17
        sta $07fd            // $1996  8D FD 07
        ldy $1724            // $1999  AC 24 17
        iny                  // $199C  C8
        cpy #$04             // $199D  C0 04
        bne $19a3            // $199F  D0 02
        ldy #$00             // $19A1  A0 00
        sty $1724            // $19A3  8C 24 17
        lda $1777,y          // $19A6  B9 77 17
        sta $07fc            // $19A9  8D FC 07
        jmp $13e3            // $19AC  4C E3 13
        // data $19AF-$19C9 (27 bytes)
        .byte $13,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11,$11
        .byte $11,$11,$11,$11,$11,$11,$1D,$1E,$00,$00,$00
        lda $0a3d            // $19CA  AD 3D 0A
        bne $19d0            // $19CD  D0 01
        rts                  // $19CF  60
        sta $19c8            // $19D0  8D C8 19
        lda #$00             // $19D3  A9 00
        sta $0a3d            // $19D5  8D 3D 0A
        lda $0984            // $19D8  AD 84 09
        beq $19e7            // $19DB  F0 0A
        lda $171b            // $19DD  AD 1B 17
        cmp #$80             // $19E0  C9 80
        beq $19f1            // $19E2  F0 0D
        jmp $1a48            // $19E4  4C 48 1A
        lda $1721            // $19E7  AD 21 17
        cmp #$ff             // $19EA  C9 FF
        bne $19f1            // $19EC  D0 03
        jmp $1a99            // $19EE  4C 99 1A
        sei                  // $19F1  78
        ldy #$00             // $19F2  A0 00
        lda $0749,y          // $19F4  B9 49 07
        sta $06f9,y          // $19F7  99 F9 06
        lda #$20             // $19FA  A9 20
        sta $0749,y          // $19FC  99 49 07
        lda $db49,y          // $19FF  B9 49 DB
        sta $daf9,y          // $1A02  99 F9 DA
        lda #$02             // $1A05  A9 02
        sta $db49,y          // $1A07  99 49 DB
        iny                  // $1A0A  C8
        cpy #$26             // $1A0B  C0 26
        bne $19f4            // $1A0D  D0 E5
        ldy #$00             // $1A0F  A0 00
        lda $19af,y          // $1A11  B9 AF 19
        jsr $ffd2            // $1A14  20 D2 FF  CHROUT
        iny                  // $1A17  C8
        cpy #$18             // $1A18  C0 18
        bne $1a11            // $1A1A  D0 F5
        ldy #$00             // $1A1C  A0 00
        lda ($c3),y          // $1A1E  B1 C3
        cmp #$90             // $1A20  C9 90
        bne $1a26            // $1A22  D0 02
        lda #$05             // $1A24  A9 05
        cmp #$0d             // $1A26  C9 0D
        beq $1a39            // $1A28  F0 0F
        cmp #$00             // $1A2A  C9 00
        beq $1a39            // $1A2C  F0 0B
        jsr $ffd2            // $1A2E  20 D2 FF  CHROUT
        lda #$00             // $1A31  A9 00
        sta $d4              // $1A33  85 D4
        iny                  // $1A35  C8
        jmp $1a1e            // $1A36  4C 1E 1A
        iny                  // $1A39  C8
        clc                  // $1A3A  18
        tya                  // $1A3B  98
        adc $c3              // $1A3C  65 C3
        sta $c3              // $1A3E  85 C3
        lda #$00             // $1A40  A9 00
        adc $c4              // $1A42  65 C4
        sta $c4              // $1A44  85 C4
        cli                  // $1A46  58
        rts                  // $1A47  60
        ldy #$00             // $1A48  A0 00
        lda $07c1,y          // $1A4A  B9 C1 07
        sta $0799,y          // $1A4D  99 99 07
        lda #$20             // $1A50  A9 20
        sta $07c1,y          // $1A52  99 C1 07
        lda $dbc1,y          // $1A55  B9 C1 DB
        sta $db99,y          // $1A58  99 99 DB
        iny                  // $1A5B  C8
        cpy #$26             // $1A5C  C0 26
        bne $1a4a            // $1A5E  D0 EA
        ldy #$00             // $1A60  A0 00
        lda $19af,y          // $1A62  B9 AF 19
        jsr $ffd2            // $1A65  20 D2 FF  CHROUT
        iny                  // $1A68  C8
        cpy #$18             // $1A69  C0 18
        bne $1a62            // $1A6B  D0 F5
        ldy #$00             // $1A6D  A0 00
        lda #$11             // $1A6F  A9 11
        jsr $ffd2            // $1A71  20 D2 FF  CHROUT
        iny                  // $1A74  C8
        cpy #$03             // $1A75  C0 03
        bne $1a6f            // $1A77  D0 F6
        ldy #$00             // $1A79  A0 00
        lda ($c3),y          // $1A7B  B1 C3
        cmp #$90             // $1A7D  C9 90
        bne $1a83            // $1A7F  D0 02
        lda #$05             // $1A81  A9 05
        cmp #$0d             // $1A83  C9 0D
        beq $1a96            // $1A85  F0 0F
        cmp #$00             // $1A87  C9 00
        beq $1a96            // $1A89  F0 0B
        jsr $ffd2            // $1A8B  20 D2 FF  CHROUT
        lda #$00             // $1A8E  A9 00
        sta $d4              // $1A90  85 D4
        iny                  // $1A92  C8
        jmp $1a7b            // $1A93  4C 7B 1A
        jmp $1a39            // $1A96  4C 39 1A
        ldy #$00             // $1A99  A0 00
        lda $19c8            // $1A9B  AD C8 19
        cmp #$ff             // $1A9E  C9 FF
        bne $1abf            // $1AA0  D0 1D
        lda $19c9            // $1AA2  AD C9 19
        bne $1ab2            // $1AA5  D0 0B
        sta $d015            // $1AA7  8D 15 D0
        lda #$80             // $1AAA  A9 80
        sta $19c9            // $1AAC  8D C9 19
        jmp $1ac2            // $1AAF  4C C2 1A
        lda #$ff             // $1AB2  A9 FF
        sta $d015            // $1AB4  8D 15 D0
        lda #$00             // $1AB7  A9 00
        sta $19c9            // $1AB9  8D C9 19
        jmp $1ac2            // $1ABC  4C C2 1A
        jsr $51ef            // $1ABF  20 EF 51
        lda $19af,y          // $1AC2  B9 AF 19
        jsr $ffd2            // $1AC5  20 D2 FF  CHROUT
        iny                  // $1AC8  C8
        cpy #$12             // $1AC9  C0 12
        bne $1ac2            // $1ACB  D0 F5
        ldx $c3              // $1ACD  A6 C3
        ldy $c4              // $1ACF  A4 C4
        jsr $378c            // $1AD1  20 8C 37
        cpy #$ff             // $1AD4  C0 FF
        bne $1ada            // $1AD6  D0 02
        inc $62              // $1AD8  E6 62
        iny                  // $1ADA  C8
        tya                  // $1ADB  98
        clc                  // $1ADC  18
        adc $61              // $1ADD  65 61
        sta $c3              // $1ADF  85 C3
        lda #$00             // $1AE1  A9 00
        adc $62              // $1AE3  65 62
        sta $c4              // $1AE5  85 C4
        rts                  // $1AE7  60
        // data $1AE8-$1B29 (66 bytes)
        .byte $00,$04,$04,$04,$04,$04,$04,$04,$05,$05,$05,$05,$05,$05,$06,$06
        .byte $06,$06,$06,$06,$06,$07,$07,$07,$07,$07,$00,$28,$50,$78,$A0,$C8
        .byte $F0,$18,$40,$68,$90,$B8,$E0,$08,$30,$58,$80,$A8,$D0,$F8,$20,$48
        .byte $70,$98,$C0,$D4,$C7,$C2,$C8,$D9,$C8,$C2,$C7,$D4,$C7,$C2,$C8,$1E
        .byte $04,$00
        ldy $1b27            // $1B2A  AC 27 1B
        dey                  // $1B2D  88
        sty $1b27            // $1B2E  8C 27 1B
        beq $1b34            // $1B31  F0 01
        rts                  // $1B33  60
        ldy #$1e             // $1B34  A0 1E
        sty $1b27            // $1B36  8C 27 1B
        ldy $1b28            // $1B39  AC 28 1B
        lda $1b1b,y          // $1B3C  B9 1B 1B
        sta $06a9            // $1B3F  8D A9 06
        lda $1b1c,y          // $1B42  B9 1C 1B
        sta $06d1            // $1B45  8D D1 06
        lda $1b1d,y          // $1B48  B9 1D 1B
        sta $06f9            // $1B4B  8D F9 06
        lda $1b1e,y          // $1B4E  B9 1E 1B
        sta $0721            // $1B51  8D 21 07
        lda $1b1f,y          // $1B54  B9 1F 1B
        sta $0749            // $1B57  8D 49 07
        iny                  // $1B5A  C8
        cpy #$08             // $1B5B  C0 08
        bne $1b61            // $1B5D  D0 02
        ldy #$00             // $1B5F  A0 00
        sty $1b28            // $1B61  8C 28 1B
        ldy $1b29            // $1B64  AC 29 1B
        lda $1b1b,y          // $1B67  B9 1B 1B
        sta $06ce            // $1B6A  8D CE 06
        lda $1b1c,y          // $1B6D  B9 1C 1B
        sta $06f6            // $1B70  8D F6 06
        lda $1b1d,y          // $1B73  B9 1D 1B
        sta $071e            // $1B76  8D 1E 07
        lda $1b1e,y          // $1B79  B9 1E 1B
        sta $0746            // $1B7C  8D 46 07
        lda $1b1f,y          // $1B7F  B9 1F 1B
        sta $076e            // $1B82  8D 6E 07
        dey                  // $1B85  88
        cpy #$ff             // $1B86  C0 FF
        bne $1b8c            // $1B88  D0 02
        ldy #$07             // $1B8A  A0 07
        sty $1b29            // $1B8C  8C 29 1B
        rts                  // $1B8F  60
        lda $07ed            // $1B90  AD ED 07
        cmp #$00             // $1B93  C9 00
        beq $1baf            // $1B95  F0 18
        jsr $1d83            // $1B97  20 83 1D
        ldy #$00             // $1B9A  A0 00
        lda #$20             // $1B9C  A9 20
        sta $07c1,y          // $1B9E  99 C1 07
        sta $0799,y          // $1BA1  99 99 07
        sta $0749,y          // $1BA4  99 49 07
        sta $06f9,y          // $1BA7  99 F9 06
        iny                  // $1BAA  C8
        cpy #$26             // $1BAB  C0 26
        bne $1b9e            // $1BAD  D0 EF
        jsr $5324            // $1BAF  20 24 53
        lda #$00             // $1BB2  A9 00
        sta $d020            // $1BB4  8D 20 D0  border
        sta $d021            // $1BB7  8D 21 D0  background
        sei                  // $1BBA  78
        ldx $01              // $1BBB  A6 01
        ldy #$00             // $1BBD  A0 00
        lda #$fb             // $1BBF  A9 FB
        sta $36f7            // $1BC1  8D F7 36
        lda #$d8             // $1BC4  A9 D8
        sta $36fc            // $1BC6  8D FC 36
        jsr $36f1            // $1BC9  20 F1 36
        lda #$ff             // $1BCC  A9 FF
        sta $d015            // $1BCE  8D 15 D0
        jsr $1bda            // $1BD1  20 DA 1B
        lda #$80             // $1BD4  A9 80
        sta $171b            // $1BD6  8D 1B 17
        rts                  // $1BD9  60
        lda $07ed            // $1BDA  AD ED 07
        bne $1be5            // $1BDD  D0 06
        lda #$15             // $1BDF  A9 15
        sta $d018            // $1BE1  8D 18 D0  VIC ptrs
        rts                  // $1BE4  60
        lda #$17             // $1BE5  A9 17
        sta $d018            // $1BE7  8D 18 D0  VIC ptrs
        rts                  // $1BEA  60
        lda #$00             // $1BEB  A9 00
        sta $171b            // $1BED  8D 1B 17
        sta $d015            // $1BF0  8D 15 D0
        jmp $52ad            // $1BF3  4C AD 52
        lda #$02             // $1BF6  A9 02
        sta $15c2            // $1BF8  8D C2 15
        lda $07f7            // $1BFB  AD F7 07
        cmp #$80             // $1BFE  C9 80
        beq $1c14            // $1C00  F0 12
        lda #$80             // $1C02  A9 80
        sta $1711            // $1C04  8D 11 17
        lda $07f7            // $1C07  AD F7 07
        cmp #$60             // $1C0A  C9 60
        beq $1c11            // $1C0C  F0 03
        jmp $1da8            // $1C0E  4C A8 1D
        jmp $20b0            // $1C11  4C B0 20
        ldx $15c2            // $1C14  AE C2 15
        lda $0a8a,x          // $1C17  BD 8A 0A
        lsr a                // $1C1A  4A
        bcs $1c4d            // $1C1B  B0 30
        lda #$00             // $1C1D  A9 00
        ldy #$20             // $1C1F  A0 20
        cpx #$02             // $1C21  E0 02
        bne $1c31            // $1C23  D0 0C
        sta $d00a            // $1C25  8D 0A D0
        sty $062d            // $1C28  8C 2D 06
        sty $062e            // $1C2B  8C 2E 06
        jmp $1d20            // $1C2E  4C 20 1D
        cpx #$01             // $1C31  E0 01
        bne $1c41            // $1C33  D0 0C
        sta $d008            // $1C35  8D 08 D0
        sty $0605            // $1C38  8C 05 06
        sty $0606            // $1C3B  8C 06 06
        jmp $1d20            // $1C3E  4C 20 1D
        sta $d006            // $1C41  8D 06 D0
        sty $05dd            // $1C44  8C DD 05
        sty $05de            // $1C47  8C DE 05
        jmp $1d20            // $1C4A  4C 20 1D
        ldy #$60             // $1C4D  A0 60
        ldx $15c2            // $1C4F  AE C2 15
        lda $0d5c,x          // $1C52  BD 5C 0D
        cmp $1804,y          // $1C55  D9 04 18
        bne $1c6e            // $1C58  D0 14
        lda #$5a             // $1C5A  A9 5A
        clc                  // $1C5C  18
        cpy #$30             // $1C5D  C0 30
        bcs $1c74            // $1C5F  B0 13
        clc                  // $1C61  18
        lda $0d56,x          // $1C62  BD 56 0D
        cmp $17a0,y          // $1C65  D9 A0 17
        lda #$82             // $1C68  A9 82
        beq $1c74            // $1C6A  F0 08
        bcs $1c74            // $1C6C  B0 06
        dey                  // $1C6E  88
        bne $1c52            // $1C6F  D0 E1
        jmp $1d20            // $1C71  4C 20 1D
        cpy #$30             // $1C74  C0 30
        bne $1c7a            // $1C76  D0 02
        lda #$82             // $1C78  A9 82
        cpy #$31             // $1C7A  C0 31
        bmi $1c85            // $1C7C  30 07
        pha                  // $1C7E  48
        tya                  // $1C7F  98
        sec                  // $1C80  38
        sbc #$30             // $1C81  E9 30
        tay                  // $1C83  A8
        pla                  // $1C84  68
        cpx #$02             // $1C85  E0 02
        bne $1cbb            // $1C87  D0 32
        sta $d00b            // $1C89  8D 0B D0
        lda $1868,y          // $1C8C  B9 68 18
        sta $d00a            // $1C8F  8D 0A D0
        lda $189b,y          // $1C92  B9 9B 18
        sta $07fd            // $1C95  8D FD 07
        lda $204b            // $1C98  AD 4B 20
        cmp #$80             // $1C9B  C9 80
        beq $1ca6            // $1C9D  F0 07
        lda $07f7            // $1C9F  AD F7 07
        cmp #$80             // $1CA2  C9 80
        bne $1cac            // $1CA4  D0 06
        ldx $15c2            // $1CA6  AE C2 15
        jsr $1de9            // $1CA9  20 E9 1D
        lda $2049            // $1CAC  AD 49 20
        sta $062d            // $1CAF  8D 2D 06
        lda $204a            // $1CB2  AD 4A 20
        sta $062e            // $1CB5  8D 2E 06
        jmp $1d20            // $1CB8  4C 20 1D
        cpx #$01             // $1CBB  E0 01
        bne $1cf1            // $1CBD  D0 32
        sta $d009            // $1CBF  8D 09 D0
        lda $1868,y          // $1CC2  B9 68 18
        sta $d008            // $1CC5  8D 08 D0
        lda $189b,y          // $1CC8  B9 9B 18
        sta $07fc            // $1CCB  8D FC 07
        lda $204b            // $1CCE  AD 4B 20
        cmp #$80             // $1CD1  C9 80
        beq $1cdc            // $1CD3  F0 07
        lda $07f7            // $1CD5  AD F7 07
        cmp #$80             // $1CD8  C9 80
        bne $1ce2            // $1CDA  D0 06
        ldx $15c2            // $1CDC  AE C2 15
        jsr $1de9            // $1CDF  20 E9 1D
        lda $2049            // $1CE2  AD 49 20
        sta $0605            // $1CE5  8D 05 06
        lda $204a            // $1CE8  AD 4A 20
        sta $0606            // $1CEB  8D 06 06
        jmp $1d20            // $1CEE  4C 20 1D
        sta $d007            // $1CF1  8D 07 D0
        lda $1868,y          // $1CF4  B9 68 18
        sta $d006            // $1CF7  8D 06 D0
        lda $189b,y          // $1CFA  B9 9B 18
        sta $07fb            // $1CFD  8D FB 07
        lda $204b            // $1D00  AD 4B 20
        cmp #$80             // $1D03  C9 80
        beq $1d0e            // $1D05  F0 07
        lda $07f7            // $1D07  AD F7 07
        cmp #$80             // $1D0A  C9 80
        bne $1d14            // $1D0C  D0 06
        ldx $15c2            // $1D0E  AE C2 15
        jsr $1de9            // $1D11  20 E9 1D
        lda $2049            // $1D14  AD 49 20
        sta $05dd            // $1D17  8D DD 05
        lda $204a            // $1D1A  AD 4A 20
        sta $05de            // $1D1D  8D DE 05
        ldx $15c2            // $1D20  AE C2 15
        dex                  // $1D23  CA
        stx $15c2            // $1D24  8E C2 15
        cpx #$ff             // $1D27  E0 FF
        beq $1d2e            // $1D29  F0 03
        jmp $1bfb            // $1D2B  4C FB 1B
        rts                  // $1D2E  60
        sei                  // $1D2F  78
        lda $1d82            // $1D30  AD 82 1D
        bne $1d55            // $1D33  D0 20
        lda #$80             // $1D35  A9 80
        sta $1d82            // $1D37  8D 82 1D
        ldy #$00             // $1D3A  A0 00
        lda #$05             // $1D3C  A9 05
        sta $db98,y          // $1D3E  99 98 DB
        sta $dbc1,y          // $1D41  99 C1 DB
        lda $06a9,y          // $1D44  B9 A9 06
        sta $0799,y          // $1D47  99 99 07
        lda $0749,y          // $1D4A  B9 49 07
        sta $07c1,y          // $1D4D  99 C1 07
        iny                  // $1D50  C8
        cpy #$26             // $1D51  C0 26
        bne $1d3c            // $1D53  D0 E7
        lda $0314            // $1D55  AD 14 03  IRQ vector
        sta $316e            // $1D58  8D 6E 31
        lda $0315            // $1D5B  AD 15 03
        sta $316f            // $1D5E  8D 6F 31
        lda #$16             // $1D61  A9 16
        sta $0314            // $1D63  8D 14 03  IRQ vector
        lda #$31             // $1D66  A9 31
        sta $0315            // $1D68  8D 15 03
        lda #$7f             // $1D6B  A9 7F
        sta $dc0d            // $1D6D  8D 0D DC  CIA1 icr
        lda #$81             // $1D70  A9 81
        sta $d01a            // $1D72  8D 1A D0  VIC irqmask
        lda $d018            // $1D75  AD 18 D0  VIC ptrs
        sta $1da7            // $1D78  8D A7 1D
        lda #$80             // $1D7B  A9 80
        sta $0d2d            // $1D7D  8D 2D 0D
        cli                  // $1D80  58
        rts                  // $1D81  60
        // data $1D82-$1D82 (1 bytes)
        .byte $00
        sei                  // $1D83  78
        lda $316e            // $1D84  AD 6E 31
        sta $0314            // $1D87  8D 14 03  IRQ vector
        lda $316f            // $1D8A  AD 6F 31
        sta $0315            // $1D8D  8D 15 03
        lda #$00             // $1D90  A9 00
        sta $d01a            // $1D92  8D 1A D0  VIC irqmask
        lda #$81             // $1D95  A9 81
        sta $dc0d            // $1D97  8D 0D DC  CIA1 icr
        lda $1da7            // $1D9A  AD A7 1D
        sta $d018            // $1D9D  8D 18 D0  VIC ptrs
        lda #$00             // $1DA0  A9 00
        sta $0d2d            // $1DA2  8D 2D 0D
        cli                  // $1DA5  58
        rts                  // $1DA6  60
        // data $1DA7-$1DA7 (1 bytes)
        .byte $00
        ldx $15c2            // $1DA8  AE C2 15
        lda #$00             // $1DAB  A9 00
        sta $204b            // $1DAD  8D 4B 20
        lda $1711            // $1DB0  AD 11 17
        bne $1dcf            // $1DB3  D0 1A
        lda $0add,x          // $1DB5  BD DD 0A
        beq $1dc2            // $1DB8  F0 08
        lda #$80             // $1DBA  A9 80
        sta $204b            // $1DBC  8D 4B 20
        jmp $14a3            // $1DBF  4C A3 14
        lda $0ae3,x          // $1DC2  BD E3 0A
        beq $1df5            // $1DC5  F0 2E
        lda #$80             // $1DC7  A9 80
        sta $204b            // $1DC9  8D 4B 20
        jmp $14a3            // $1DCC  4C A3 14
        lda $0ae0,x          // $1DCF  BD E0 0A
        beq $1ddc            // $1DD2  F0 08
        lda #$80             // $1DD4  A9 80
        sta $204b            // $1DD6  8D 4B 20
        jmp $1c14            // $1DD9  4C 14 1C
        lda $0ae6,x          // $1DDC  BD E6 0A
        beq $1de9            // $1DDF  F0 08
        lda #$80             // $1DE1  A9 80
        sta $204b            // $1DE3  8D 4B 20
        jmp $1c14            // $1DE6  4C 14 1C
        lda $0a8a,x          // $1DE9  BD 8A 0A
        lsr a                // $1DEC  4A
        bcc $1e05            // $1DED  90 16
        lda $0a54,x          // $1DEF  BD 54 0A
        jmp $1dfe            // $1DF2  4C FE 1D
        lda $0a87,x          // $1DF5  BD 87 0A
        lsr a                // $1DF8  4A
        bcc $1e05            // $1DF9  90 0A
        lda $0a51,x          // $1DFB  BD 51 0A
        tax                  // $1DFE  AA
        and #$07             // $1DFF  29 07
        cmp #$00             // $1E01  C9 00
        bne $1e31            // $1E03  D0 2C
        ldy #$00             // $1E05  A0 00
        lda #$20             // $1E07  A9 20
        sta $2049            // $1E09  8D 49 20
        sta $204a            // $1E0C  8D 4A 20
        lda $07f7            // $1E0F  AD F7 07
        cmp #$80             // $1E12  C9 80
        bne $1e17            // $1E14  D0 01
        rts                  // $1E16  60
        lda $204b            // $1E17  AD 4B 20
        cmp #$80             // $1E1A  C9 80
        bne $1e21            // $1E1C  D0 03
        jmp $1fdc            // $1E1E  4C DC 1F
        ldx $15c2            // $1E21  AE C2 15
        lda $1711            // $1E24  AD 11 17
        beq $1e2d            // $1E27  F0 04
        tya                  // $1E29  98
        jmp $1c7a            // $1E2A  4C 7A 1C
        tya                  // $1E2D  98
        jmp $1509            // $1E2E  4C 09 15
        sta $203f            // $1E31  8D 3F 20
        txa                  // $1E34  8A
        and #$38             // $1E35  29 38
        clc                  // $1E37  18
        lsr a                // $1E38  4A
        lsr a                // $1E39  4A
        lsr a                // $1E3A  4A
        sta $203d            // $1E3B  8D 3D 20
        txa                  // $1E3E  8A
        and #$c0             // $1E3F  29 C0
        clc                  // $1E41  18
        lsr a                // $1E42  4A
        lsr a                // $1E43  4A
        lsr a                // $1E44  4A
        lsr a                // $1E45  4A
        lsr a                // $1E46  4A
        lsr a                // $1E47  4A
        sta $203e            // $1E48  8D 3E 20
        lda $203f            // $1E4B  AD 3F 20
        cmp #$01             // $1E4E  C9 01
        bne $1e69            // $1E50  D0 17
        lda $203e            // $1E52  AD 3E 20
        cmp #$03             // $1E55  C9 03
        bne $1e69            // $1E57  D0 10
        lda #$07             // $1E59  A9 07
        sta $203f            // $1E5B  8D 3F 20
        lda #$02             // $1E5E  A9 02
        sta $203e            // $1E60  8D 3E 20
        inc $203d            // $1E63  EE 3D 20
        jmp $1eba            // $1E66  4C BA 1E
        lda $203f            // $1E69  AD 3F 20
        cmp #$04             // $1E6C  C9 04
        bne $1e84            // $1E6E  D0 14
        lda $203e            // $1E70  AD 3E 20
        cmp #$03             // $1E73  C9 03
        bne $1e84            // $1E75  D0 0D
        lda #$03             // $1E77  A9 03
        sta $203f            // $1E79  8D 3F 20
        lda #$02             // $1E7C  A9 02
        sta $203e            // $1E7E  8D 3E 20
        jmp $1eba            // $1E81  4C BA 1E
        lda $203f            // $1E84  AD 3F 20
        cmp #$03             // $1E87  C9 03
        bne $1e9f            // $1E89  D0 14
        lda $203e            // $1E8B  AD 3E 20
        cmp #$01             // $1E8E  C9 01
        bne $1e9f            // $1E90  D0 0D
        lda #$04             // $1E92  A9 04
        sta $203f            // $1E94  8D 3F 20
        lda #$02             // $1E97  A9 02
        sta $203e            // $1E99  8D 3E 20
        jmp $1eba            // $1E9C  4C BA 1E
        lda $203f            // $1E9F  AD 3F 20
        cmp #$07             // $1EA2  C9 07
        bne $1eba            // $1EA4  D0 14
        lda $203e            // $1EA6  AD 3E 20
        cmp #$01             // $1EA9  C9 01
        bne $1eba            // $1EAB  D0 0D
        lda #$01             // $1EAD  A9 01
        sta $203f            // $1EAF  8D 3F 20
        lda #$02             // $1EB2  A9 02
        sta $203e            // $1EB4  8D 3E 20
        dec $203d            // $1EB7  CE 3D 20
        ldy $203f            // $1EBA  AC 3F 20
        lda $204c,y          // $1EBD  B9 4C 20
        sta $2049            // $1EC0  8D 49 20
        lda $d018            // $1EC3  AD 18 D0  VIC ptrs
        cmp #$15             // $1EC6  C9 15
        beq $1ed0            // $1EC8  F0 06
        lda $2054,y          // $1ECA  B9 54 20
        sta $2049            // $1ECD  8D 49 20
        lda $2041,y          // $1ED0  B9 41 20
        tax                  // $1ED3  AA
        lda #$20             // $1ED4  A9 20
        sta $204a            // $1ED6  8D 4A 20
        lda $203e            // $1ED9  AD 3E 20
        cmp #$02             // $1EDC  C9 02
        beq $1ef3            // $1EDE  F0 13
        cmp #$01             // $1EE0  C9 01
        bne $1eed            // $1EE2  D0 09
        inx                  // $1EE4  E8
        lda #$23             // $1EE5  A9 23
        sta $204a            // $1EE7  8D 4A 20
        jmp $1ef3            // $1EEA  4C F3 1E
        dex                  // $1EED  CA
        lda #$2d             // $1EEE  A9 2D
        sta $204a            // $1EF0  8D 4A 20
        stx $2040            // $1EF3  8E 40 20
        ldx $15c2            // $1EF6  AE C2 15
        lda #$00             // $1EF9  A9 00
        sta $2010            // $1EFB  8D 10 20
        sta $2011            // $1EFE  8D 11 20
        lda $1711            // $1F01  AD 11 17
        beq $1f28            // $1F04  F0 22
        lda $0b58,x          // $1F06  BD 58 0B
        sta $2011            // $1F09  8D 11 20
        lda $0b5e,x          // $1F0C  BD 5E 0B
        sta $2010            // $1F0F  8D 10 20
        lda $203d            // $1F12  AD 3D 20
        clc                  // $1F15  18
        adc $0b58,x          // $1F16  7D 58 0B
        and #$07             // $1F19  29 07
        sta $203d            // $1F1B  8D 3D 20
        lda $2040            // $1F1E  AD 40 20
        clc                  // $1F21  18
        adc $0b5e,x          // $1F22  7D 5E 0B
        jmp $1f47            // $1F25  4C 47 1F
        lda $0b55,x          // $1F28  BD 55 0B
        sta $2011            // $1F2B  8D 11 20
        lda $0b5b,x          // $1F2E  BD 5B 0B
        sta $2010            // $1F31  8D 10 20
        lda $203d            // $1F34  AD 3D 20
        clc                  // $1F37  18
        adc $0b55,x          // $1F38  7D 55 0B
        and #$07             // $1F3B  29 07
        sta $203d            // $1F3D  8D 3D 20
        lda $2040            // $1F40  AD 40 20
        clc                  // $1F43  18
        adc $0b5b,x          // $1F44  7D 5B 0B
        bpl $1f4f            // $1F47  10 06
        clc                  // $1F49  18
        adc #$0c             // $1F4A  69 0C
        inc $203d            // $1F4C  EE 3D 20
        cmp #$0c             // $1F4F  C9 0C
        bcc $1f66            // $1F51  90 13
        bne $1f60            // $1F53  D0 0B
        ldx $203d            // $1F55  AE 3D 20
        cpx #$04             // $1F58  E0 04
        beq $1f66            // $1F5A  F0 0A
        cpx #$00             // $1F5C  E0 00
        beq $1f66            // $1F5E  F0 06
        sec                  // $1F60  38
        sbc #$0c             // $1F61  E9 0C
        dec $203d            // $1F63  CE 3D 20
        sta $2040            // $1F66  8D 40 20
        tay                  // $1F69  A8
        lda $2010            // $1F6A  AD 10 20
        bne $1f74            // $1F6D  D0 05
        lda $2011            // $1F6F  AD 11 20
        beq $1f8d            // $1F72  F0 19
        lda $2012,y          // $1F74  B9 12 20
        sta $2049            // $1F77  8D 49 20
        lda $202e,y          // $1F7A  B9 2E 20
        sta $204a            // $1F7D  8D 4A 20
        lda $d018            // $1F80  AD 18 D0  VIC ptrs
        cmp #$15             // $1F83  C9 15
        beq $1f8d            // $1F85  F0 06
        lda $2020,y          // $1F87  B9 20 20
        sta $2049            // $1F8A  8D 49 20
        lda $2040            // $1F8D  AD 40 20
        bne $1fa3            // $1F90  D0 11
        lda $203d            // $1F92  AD 3D 20
        cmp #$03             // $1F95  C9 03
        bne $1fa3            // $1F97  D0 0A
        lda #$0c             // $1F99  A9 0C
        sta $2040            // $1F9B  8D 40 20
        lda #$04             // $1F9E  A9 04
        sta $203d            // $1FA0  8D 3D 20
        lda $203d            // $1FA3  AD 3D 20
        cmp #$04             // $1FA6  C9 04
        bcs $1faf            // $1FA8  B0 05
        lda #$5a             // $1FAA  A9 5A
        jmp $1fba            // $1FAC  4C BA 1F
        lda $203d            // $1FAF  AD 3D 20
        sec                  // $1FB2  38
        sbc #$04             // $1FB3  E9 04
        sta $203d            // $1FB5  8D 3D 20
        lda #$82             // $1FB8  A9 82
        sta $203c            // $1FBA  8D 3C 20
        ldx $203d            // $1FBD  AE 3D 20
        cpx #$03             // $1FC0  E0 03
        beq $1fd5            // $1FC2  F0 11
        jsr $2006            // $1FC4  20 06 20
        cpx #$02             // $1FC7  E0 02
        beq $1fd5            // $1FC9  F0 0A
        jsr $2006            // $1FCB  20 06 20
        cpx #$01             // $1FCE  E0 01
        beq $1fd5            // $1FD0  F0 03
        jsr $2006            // $1FD2  20 06 20
        lda $07f7            // $1FD5  AD F7 07
        cmp #$80             // $1FD8  C9 80
        bne $1fe2            // $1FDA  D0 06
        lda #$00             // $1FDC  A9 00
        sta $204b            // $1FDE  8D 4B 20
        rts                  // $1FE1  60
        lda $204b            // $1FE2  AD 4B 20
        cmp #$80             // $1FE5  C9 80
        beq $1fdc            // $1FE7  F0 F3
        lda $1711            // $1FE9  AD 11 17
        beq $1ffa            // $1FEC  F0 0C
        ldy $2040            // $1FEE  AC 40 20
        lda $203c            // $1FF1  AD 3C 20
        ldx $15c2            // $1FF4  AE C2 15
        jmp $1c7a            // $1FF7  4C 7A 1C
        ldy $2040            // $1FFA  AC 40 20
        lda $203c            // $1FFD  AD 3C 20
        ldx $15c2            // $2000  AE C2 15
        jmp $1509            // $2003  4C 09 15
        clc                  // $2006  18
        lda #$0c             // $2007  A9 0C
        adc $2040            // $2009  6D 40 20
        sta $2040            // $200C  8D 40 20
        rts                  // $200F  60
        // data $2010-$205B (76 bytes)
        .byte $00,$00,$82,$83,$83,$84,$84,$85,$86,$86,$87,$87,$81,$81,$82,$3F
        .byte $C2,$C3,$C3,$C4,$C4,$C5,$C6,$C6,$C7,$C7,$C1,$C1,$C2,$3F,$20,$20
        .byte $A3,$20,$A3,$20,$20,$A3,$20,$A3,$20,$A3,$20,$3F,$00,$00,$00,$00
        .byte $00,$00,$01,$03,$05,$06,$08,$0A,$0C,$00,$00,$00,$20,$03,$04,$05
        .byte $06,$07,$01,$02,$20,$43,$44,$45,$46,$47,$41,$42
        ldy #$00             // $205C  A0 00
        lda $2080,y          // $205E  B9 80 20
        sta $2073            // $2061  8D 73 20
        sta $2079            // $2064  8D 79 20
        iny                  // $2067  C8
        lda $2080,y          // $2068  B9 80 20
        sta $2074            // $206B  8D 74 20
        sta $207a            // $206E  8D 7A 20
        iny                  // $2071  C8
        lda $ffff            // $2072  AD FF FF
        clc                  // $2075  18
        adc #$40             // $2076  69 40
        sta $ffff            // $2078  8D FF FF
        cpy #$30             // $207B  C0 30
        bne $205e            // $207D  D0 DF
        rts                  // $207F  60
        // data $2080-$20AF (48 bytes)
        .byte $2A,$04,$31,$04,$35,$04,$3C,$04,$55,$04,$58,$04,$5D,$04,$60,$04
        .byte $24,$04,$20,$04,$B5,$05,$B2,$05,$B0,$05,$88,$05,$61,$06,$9A,$07
        .byte $9E,$07,$A8,$07,$B0,$07,$B7,$07,$C3,$07,$CD,$07,$D6,$07,$DF,$07
        ldx $15c2            // $20B0  AE C2 15
        lda #$00             // $20B3  A9 00
        sta $204b            // $20B5  8D 4B 20
        lda $1711            // $20B8  AD 11 17
        bne $20c0            // $20BB  D0 03
        jmp $1df5            // $20BD  4C F5 1D
        jmp $1de9            // $20C0  4C E9 1D
        lda #$00             // $20C3  A9 00
        sta $1ae8            // $20C5  8D E8 1A
        ldx #$00             // $20C8  A2 00
        lda $1ae9,x          // $20CA  BD E9 1A
        sta $fc              // $20CD  85 FC
        clc                  // $20CF  18
        adc #$d4             // $20D0  69 D4
        sta $fe              // $20D2  85 FE
        lda $1b02,x          // $20D4  BD 02 1B
        sta $fb              // $20D7  85 FB
        sta $fd              // $20D9  85 FD
        ldy #$01             // $20DB  A0 01
        lda ($fb),y          // $20DD  B1 FB
        dey                  // $20DF  88
        sta ($fb),y          // $20E0  91 FB
        iny                  // $20E2  C8
        lda ($fd),y          // $20E3  B1 FD
        dey                  // $20E5  88
        sta ($fd),y          // $20E6  91 FD
        iny                  // $20E8  C8
        iny                  // $20E9  C8
        cpy #$28             // $20EA  C0 28
        bne $20dd            // $20EC  D0 EF
        dey                  // $20EE  88
        lda $1ae8            // $20EF  AD E8 1A
        clc                  // $20F2  18
        adc $fb              // $20F3  65 FB
        sta $2116            // $20F5  8D 16 21
        sta $2111            // $20F8  8D 11 21
        lda $fc              // $20FB  A5 FC
        adc #$cc             // $20FD  69 CC
        sta $2112            // $20FF  8D 12 21
        clc                  // $2102  18
        adc #$04             // $2103  69 04
        sta $2117            // $2105  8D 17 21
        sei                  // $2108  78
        lda $01              // $2109  A5 01
        pha                  // $210B  48
        lda #$00             // $210C  A9 00
        sta $01              // $210E  85 01
        lda $ffff            // $2110  AD FF FF
        sta ($fb),y          // $2113  91 FB
        lda $ffff            // $2115  AD FF FF
        sta $171c            // $2118  8D 1C 17
        pla                  // $211B  68
        sta $01              // $211C  85 01
        cli                  // $211E  58
        lda $171c            // $211F  AD 1C 17
        sta ($fd),y          // $2122  91 FD
        inx                  // $2124  E8
        cpx #$19             // $2125  E0 19
        bne $20ca            // $2127  D0 A1
        inc $1ae8            // $2129  EE E8 1A
        lda $1ae8            // $212C  AD E8 1A
        cmp #$28             // $212F  C9 28
        bne $20c8            // $2131  D0 95
        rts                  // $2133  60
        lda $dc0b            // $2134  AD 0B DC
        lda $dc0a            // $2137  AD 0A DC
        tax                  // $213A  AA
        and #$f0             // $213B  29 F0
        lsr a                // $213D  4A
        lsr a                // $213E  4A
        lsr a                // $213F  4A
        lsr a                // $2140  4A
        clc                  // $2141  18
        adc #$30             // $2142  69 30
        sta $058a            // $2144  8D 8A 05
        txa                  // $2147  8A
        and #$0f             // $2148  29 0F
        clc                  // $214A  18
        adc #$30             // $214B  69 30
        sta $058b            // $214D  8D 8B 05
        lda $dc09            // $2150  AD 09 DC
        tax                  // $2153  AA
        and #$f0             // $2154  29 F0
        lsr a                // $2156  4A
        lsr a                // $2157  4A
        lsr a                // $2158  4A
        lsr a                // $2159  4A
        clc                  // $215A  18
        adc #$30             // $215B  69 30
        sta $058d            // $215D  8D 8D 05
        txa                  // $2160  8A
        and #$0f             // $2161  29 0F
        clc                  // $2163  18
        adc #$30             // $2164  69 30
        sta $058e            // $2166  8D 8E 05
        lda $dc08            // $2169  AD 08 DC
        rts                  // $216C  60
        // data $216D-$216D (1 bytes)
        .byte $00
        lda #$00             // $216E  A9 00
        sta $0a3b            // $2170  8D 3B 0A
        sta $0a3c            // $2173  8D 3C 0A
        sta $0d2d            // $2176  8D 2D 0D
        ldx #$95             // $2179  A2 95
        ldy #$42             // $217B  A0 42
        lda $02a6            // $217D  AD A6 02
        beq $2186            // $2180  F0 04
        ldx #$25             // $2182  A2 25
        ldy #$40             // $2184  A0 40
        stx $0c94            // $2186  8E 94 0C
        stx $0c95            // $2189  8E 95 0C
        sty $0c96            // $218C  8C 96 0C
        sty $0c97            // $218F  8C 97 0C
        lda $0314            // $2192  AD 14 03  IRQ vector
        sta $0c98            // $2195  8D 98 0C
        lda $0315            // $2198  AD 15 03
        sta $0c99            // $219B  8D 99 0C
        sei                  // $219E  78
        lda #$dd             // $219F  A9 DD
        sta $0314            // $21A1  8D 14 03  IRQ vector
        lda #$33             // $21A4  A9 33
        sta $0315            // $21A6  8D 15 03
        cli                  // $21A9  58
        rts                  // $21AA  60
        lda #$00             // $21AB  A9 00
        sei                  // $21AD  78
        sta $0a3b            // $21AE  8D 3B 0A
        sta $0a3c            // $21B1  8D 3C 0A
        stx $61              // $21B4  86 61
        sty $62              // $21B6  84 62
        lda $09ad            // $21B8  AD AD 09
        cmp #$02             // $21BB  C9 02
        bne $21cc            // $21BD  D0 0D
        lda $01              // $21BF  A5 01
        pha                  // $21C1  48
        lda #$00             // $21C2  A9 00
        sta $01              // $21C4  85 01
        jsr $b803            // $21C6  20 03 B8
        pla                  // $21C9  68
        sta $01              // $21CA  85 01
        ldy #$00             // $21CC  A0 00
        lda #$2d             // $21CE  A9 2D
        sta $0d40,y          // $21D0  99 40 0D
        sta $0d46,y          // $21D3  99 46 0D
        sta $0d49,y          // $21D6  99 49 0D
        lda #$00             // $21D9  A9 00
        sta $0d43,y          // $21DB  99 43 0D
        sta $0d4c,y          // $21DE  99 4C 0D
        sta $0d4f,y          // $21E1  99 4F 0D
        iny                  // $21E4  C8
        cpy #$03             // $21E5  C0 03
        bne $21ce            // $21E7  D0 E5
        lda #$c6             // $21E9  A9 C6
        sta $21f6            // $21EB  8D F6 21
        lda #$09             // $21EE  A9 09
        sta $21f7            // $21F0  8D F7 21
        lda #$00             // $21F3  A9 00
        sta $0457            // $21F5  8D 57 04
        inc $21f6            // $21F8  EE F6 21
        ldy $21f6            // $21FB  AC F6 21
        cpy #$92             // $21FE  C0 92
        beq $220c            // $2200  F0 0A
        cpy #$00             // $2202  C0 00
        bne $21f5            // $2204  D0 EF
        inc $21f7            // $2206  EE F7 21
        jmp $21f5            // $2209  4C F5 21
        ldy $21f7            // $220C  AC F7 21
        cpy #$0c             // $220F  C0 0C
        bne $2202            // $2211  D0 EF
        lda #$00             // $2213  A9 00
        sta $0c92            // $2215  8D 92 0C
        sta $d415            // $2218  8D 15 D4
        sta $d416            // $221B  8D 16 D4
        sta $d415            // $221E  8D 15 D4
        sta $d416            // $2221  8D 16 D4
        lda #$08             // $2224  A9 08
        sta $0a9d            // $2226  8D 9D 0A
        sta $0a9e            // $2229  8D 9E 0A
        sta $d417            // $222C  8D 17 D4
        sta $d417            // $222F  8D 17 D4
        sta $0a9f            // $2232  8D 9F 0A
        sta $0aa0            // $2235  8D A0 0A
        sta $d418            // $2238  8D 18 D4  SID vol
        sta $d418            // $223B  8D 18 D4  SID vol
        lda #$90             // $223E  A9 90
        sta $0aa1            // $2240  8D A1 0A
        sta $0aa2            // $2243  8D A2 0A
        lda #$60             // $2246  A9 60
        sta $0aa3            // $2248  8D A3 0A
        sta $0aa4            // $224B  8D A4 0A
        lda #$0c             // $224E  A9 0C
        sta $0aa5            // $2250  8D A5 0A
        sta $0aa6            // $2253  8D A6 0A
        lda $0c94            // $2256  AD 94 0C
        sta $0aad            // $2259  8D AD 0A
        sta $0aae            // $225C  8D AE 0A
        lda $0c96            // $225F  AD 96 0C
        sta $0aaf            // $2262  8D AF 0A
        sta $0ab0            // $2265  8D B0 0A
        lda #$ff             // $2268  A9 FF
        sta $0beb            // $226A  8D EB 0B
        sta $0bec            // $226D  8D EC 0B
        lda #$d4             // $2270  A9 D4
        sta $64              // $2272  85 64
        lda $0337            // $2274  AD 37 03
        sta $04              // $2277  85 04
        ldx #$02             // $2279  A2 02
        lda #$ff             // $227B  A9 FF
        sta $0a69,x          // $227D  9D 69 0A
        sta $0a6a,x          // $2280  9D 6A 0A
        lda #$01             // $2283  A9 01
        sta $0ab3,x          // $2285  9D B3 0A
        sta $0ab6,x          // $2288  9D B6 0A
        sta $0aa7,x          // $228B  9D A7 0A
        sta $0aaa,x          // $228E  9D AA 0A
        txa                  // $2291  8A
        sta $0ab9,x          // $2292  9D B9 0A
        sta $0abc,x          // $2295  9D BC 0A
        sta $0baf,x          // $2298  9D AF 0B
        sta $0bb2,x          // $229B  9D B2 0B
        lda #$04             // $229E  A9 04
        sta $0ac5,x          // $22A0  9D C5 0A
        sta $0ac8,x          // $22A3  9D C8 0A
        lda $0cf1,x          // $22A6  BD F1 0C
        sta $0bc7,x          // $22A9  9D C7 0B
        sta $0bca,x          // $22AC  9D CA 0B
        lda #$5b             // $22AF  A9 5B
        sta $0b4f,x          // $22B1  9D 4F 0B
        sta $0b52,x          // $22B4  9D 52 0B
        lda $0caa,x          // $22B7  BD AA 0C
        sta $63              // $22BA  85 63
        sta $03              // $22BC  85 03
        lda #$00             // $22BE  A9 00
        tay                  // $22C0  A8
        sta ($63),y          // $22C1  91 63
        sta ($03),y          // $22C3  91 03
        iny                  // $22C5  C8
        sta ($63),y          // $22C6  91 63
        sta ($03),y          // $22C8  91 03
        iny                  // $22CA  C8
        sta ($63),y          // $22CB  91 63
        sta ($03),y          // $22CD  91 03
        lda #$08             // $22CF  A9 08
        sta $0a81,x          // $22D1  9D 81 0A
        sta $0a84,x          // $22D4  9D 84 0A
        sta $0b8b,x          // $22D7  9D 8B 0B
        sta $0b8e,x          // $22DA  9D 8E 0B
        iny                  // $22DD  C8
        sta ($63),y          // $22DE  91 63
        sta ($03),y          // $22E0  91 03
        iny                  // $22E2  C8
        sta ($63),y          // $22E3  91 63
        sta ($03),y          // $22E5  91 03
        lda #$40             // $22E7  A9 40
        sta $0a87,x          // $22E9  9D 87 0A
        sta $0a8a,x          // $22EC  9D 8A 0A
        sta ($63),y          // $22EF  91 63
        sta ($03),y          // $22F1  91 03
        lda #$20             // $22F3  A9 20
        sta $0a8d,x          // $22F5  9D 8D 0A
        sta $0a90,x          // $22F8  9D 90 0A
        iny                  // $22FB  C8
        sta ($63),y          // $22FC  91 63
        sta ($03),y          // $22FE  91 03
        lda #$f5             // $2300  A9 F5
        sta $0a93,x          // $2302  9D 93 0A
        sta $0a96,x          // $2305  9D 96 0A
        iny                  // $2308  C8
        sta ($63),y          // $2309  91 63
        sta ($03),y          // $230B  91 03
        dex                  // $230D  CA
        bpl $234e            // $230E  10 3E
        txa                  // $2310  8A
        ldx #$17             // $2311  A2 17
        sta $0c72,x          // $2313  9D 72 0C
        sta $0a23,x          // $2316  9D 23 0A
        dex                  // $2319  CA
        bpl $2313            // $231A  10 F7
        lda $61              // $231C  A5 61
        clc                  // $231E  18
        adc #$06             // $231F  69 06
        sta $63              // $2321  85 63
        lda #$00             // $2323  A9 00
        tax                  // $2325  AA
        tay                  // $2326  A8
        adc $62              // $2327  65 62
        sta $64              // $2329  85 64
        sta $0ba9,x          // $232B  9D A9 0B
        sta $0bbb,x          // $232E  9D BB 0B
        lda $63              // $2331  A5 63
        sta $0ba3,x          // $2333  9D A3 0B
        sta $0bb5,x          // $2336  9D B5 0B
        clc                  // $2339  18
        adc ($61),y          // $233A  71 61
        sta $63              // $233C  85 63
        lda $64              // $233E  A5 64
        iny                  // $2340  C8
        adc ($61),y          // $2341  71 61
        iny                  // $2343  C8
        inx                  // $2344  E8
        cpx #$03             // $2345  E0 03
        bne $2329            // $2347  D0 E0
        ldx $63              // $2349  A6 63
        tay                  // $234B  A8
        cli                  // $234C  58
        rts                  // $234D  60
        jmp $227b            // $234E  4C 7B 22
        sei                  // $2351  78
        lda #$31             // $2352  A9 31
        sta $0314            // $2354  8D 14 03  IRQ vector
        lda #$ea             // $2357  A9 EA
        sta $0315            // $2359  8D 15 03
        lda #$00             // $235C  A9 00
        sta $d01a            // $235E  8D 1A D0  VIC irqmask
        lda #$81             // $2361  A9 81
        sta $dc0d            // $2363  8D 0D DC  CIA1 icr
        cli                  // $2366  58
        rts                  // $2367  60
        lda #$08             // $2368  A9 08
        sta $0a3b            // $236A  8D 3B 0A
        rts                  // $236D  60
        lda $dc0d            // $236E  AD 0D DC  CIA1 icr
        lda $0a3b            // $2371  AD 3B 0A
        bmi $2368            // $2374  30 F2
        ora #$80             // $2376  09 80
        tay                  // $2378  A8
        and #$07             // $2379  29 07
        beq $236d            // $237B  F0 F0
        cld                  // $237D  D8
        sty $0a3b            // $237E  8C 3B 0A
        lda $0d27            // $2381  AD 27 0D
        sta $fb              // $2384  85 FB
        sta $0c8a            // $2386  8D 8A 0C
        lda $0d28            // $2389  AD 28 0D
        sta $fc              // $238C  85 FC
        sta $0c8c            // $238E  8D 8C 0C
        lda $0d29            // $2391  AD 29 0D
        sta $fd              // $2394  85 FD
        sta $0c8e            // $2396  8D 8E 0C
        lda $0d2a            // $2399  AD 2A 0D
        sta $fe              // $239C  85 FE
        sta $0c90            // $239E  8D 90 0C
        lda $0d2b            // $23A1  AD 2B 0D
        sta $ff              // $23A4  85 FF
        sta $0c92            // $23A6  8D 92 0C
        lda $0a99            // $23A9  AD 99 0A
        clc                  // $23AC  18
        adc $0c05            // $23AD  6D 05 0C
        pha                  // $23B0  48
        and #$07             // $23B1  29 07
        tay                  // $23B3  A8
        lda $0c0b            // $23B4  AD 0B 0C
        adc #$00             // $23B7  69 00
        sta $ff              // $23B9  85 FF
        pla                  // $23BB  68
        lsr $ff              // $23BC  46 FF
        ror a                // $23BE  6A
        lsr $ff              // $23BF  46 FF
        ror a                // $23C1  6A
        lsr $ff              // $23C2  46 FF
        ror a                // $23C4  6A
        clc                  // $23C5  18
        adc $0a9b            // $23C6  6D 9B 0A
        sty $d415            // $23C9  8C 15 D4
        sty $d415            // $23CC  8C 15 D4
        sta $d416            // $23CF  8D 16 D4
        sta $d416            // $23D2  8D 16 D4
        lda $0a9d            // $23D5  AD 9D 0A
        sta $d417            // $23D8  8D 17 D4
        sta $d417            // $23DB  8D 17 D4
        lda $0a9f            // $23DE  AD 9F 0A
        sta $d418            // $23E1  8D 18 D4  SID vol
        sta $d418            // $23E4  8D 18 D4  SID vol
        lda #$d4             // $23E7  A9 D4
        sta $fc              // $23E9  85 FC
        lda $0334            // $23EB  AD 34 03
        sta $04              // $23EE  85 04
        ldx #$00             // $23F0  A2 00
        lda $0a3b            // $23F2  AD 3B 0A
        and $0ca4,x          // $23F5  3D A4 0C
        bne $23fd            // $23F8  D0 03
        jmp $2476            // $23FA  4C 76 24
        lda $0caa,x          // $23FD  BD AA 0C
        sta $fb              // $2400  85 FB
        sta $03              // $2402  85 03
        lda $0a6f,x          // $2404  BD 6F 0A
        clc                  // $2407  18
        adc $0af5,x          // $2408  7D F5 0A
        tay                  // $240B  A8
        lda $0a75,x          // $240C  BD 75 0A
        adc $0afb,x          // $240F  7D FB 0A
        pha                  // $2412  48
        tya                  // $2413  98
        clc                  // $2414  18
        adc $0bed,x          // $2415  7D ED 0B
        sta $0d53,x          // $2418  9D 53 0D
        pla                  // $241B  68
        adc $0bf3,x          // $241C  7D F3 0B
        sta $0d59,x          // $241F  9D 59 0D
        lda $0a7b,x          // $2422  BD 7B 0A
        clc                  // $2425  18
        adc $0b25,x          // $2426  7D 25 0B
        sta $ff              // $2429  85 FF
        lda $0a81,x          // $242B  BD 81 0A
        adc $0b2b,x          // $242E  7D 2B 0B
        pha                  // $2431  48
        lda $ff              // $2432  A5 FF
        clc                  // $2434  18
        adc $0bf9,x          // $2435  7D F9 0B
        sta $09ab            // $2438  8D AB 09
        pla                  // $243B  68
        adc $0bff,x          // $243C  7D FF 0B
        sta $09ac            // $243F  8D AC 09
        lda $0d53,x          // $2442  BD 53 0D
        ldy #$00             // $2445  A0 00
        sta ($fb),y          // $2447  91 FB
        sta ($03),y          // $2449  91 03
        lda $0d59,x          // $244B  BD 59 0D
        iny                  // $244E  C8
        sta ($fb),y          // $244F  91 FB
        sta ($03),y          // $2451  91 03
        lda $09ab            // $2453  AD AB 09
        iny                  // $2456  C8
        sta ($fb),y          // $2457  91 FB
        sta ($03),y          // $2459  91 03
        lda $09ac            // $245B  AD AC 09
        iny                  // $245E  C8
        sta ($fb),y          // $245F  91 FB
        sta ($03),y          // $2461  91 03
        ldy #$03             // $2463  A0 03
        lda $0a8d,x          // $2465  BD 8D 0A
        iny                  // $2468  C8
        iny                  // $2469  C8
        sta ($fb),y          // $246A  91 FB
        sta ($03),y          // $246C  91 03
        lda $0a93,x          // $246E  BD 93 0A
        iny                  // $2471  C8
        sta ($fb),y          // $2472  91 FB
        sta ($03),y          // $2474  91 03
        inx                  // $2476  E8
        cpx #$03             // $2477  E0 03
        beq $247e            // $2479  F0 03
        jmp $23f2            // $247B  4C F2 23
        lda $02              // $247E  A5 02
        cmp #$7b             // $2480  C9 7B
        bne $248f            // $2482  D0 0B
        ldx #$02             // $2484  A2 02
        jsr $2ecd            // $2486  20 CD 2E
        dex                  // $2489  CA
        bpl $2486            // $248A  10 FA
        jmp $24aa            // $248C  4C AA 24
        ldy $0a87            // $248F  AC 87 0A
        ldx $0a88            // $2492  AE 88 0A
        lda $0a89            // $2495  AD 89 0A
        sty $d404            // $2498  8C 04 D4
        stx $d40b            // $249B  8E 0B D4
        sta $d412            // $249E  8D 12 D4
        sty $d404            // $24A1  8C 04 D4
        stx $d40b            // $24A4  8E 0B D4
        sta $d412            // $24A7  8D 12 D4
        ldx $0aad            // $24AA  AE AD 0A
        ldy $0aaf            // $24AD  AC AF 0A
        stx $dc04            // $24B0  8E 04 DC  CIA1 timerA
        sty $dc05            // $24B3  8C 05 DC
        lda $d41b            // $24B6  AD 1B D4
        sta $0bce            // $24B9  8D CE 0B
        lda $d41c            // $24BC  AD 1C D4
        sta $0bcf            // $24BF  8D CF 0B
        lda $0d2d            // $24C2  AD 2D 0D
        beq $24c8            // $24C5  F0 01
        cli                  // $24C7  58
        ldx #$00             // $24C8  A2 00
        lda $0a3b            // $24CA  AD 3B 0A
        and $0ca4,x          // $24CD  3D A4 0C
        beq $24ee            // $24D0  F0 1C
        stx $0ab1            // $24D2  8E B1 0A
        ldy $0d5f            // $24D5  AC 5F 0D
        sty $0cb8            // $24D8  8C B8 0C
        jsr $25fa            // $24DB  20 FA 25
        ldy $0cb8            // $24DE  AC B8 0C
        sty $0d5f            // $24E1  8C 5F 0D
        lda $0a3b            // $24E4  AD 3B 0A
        and #$78             // $24E7  29 78
        beq $24ee            // $24E9  F0 03
        jmp $25cd            // $24EB  4C CD 25
        inx                  // $24EE  E8
        cpx #$03             // $24EF  E0 03
        bne $24ca            // $24F1  D0 D7
        lda $0be5            // $24F3  AD E5 0B
        bne $254a            // $24F6  D0 52
        lda $0be7            // $24F8  AD E7 0B
        ora $0be9            // $24FB  0D E9 0B
        beq $2578            // $24FE  F0 78
        lda $0c11            // $2500  AD 11 0C
        bne $252d            // $2503  D0 28
        lda $0be7            // $2505  AD E7 0B
        beq $2532            // $2508  F0 28
        clc                  // $250A  18
        adc $0bcd            // $250B  6D CD 0B
        bcs $2517            // $250E  B0 07
        cmp $0beb            // $2510  CD EB 0B
        bcc $2575            // $2513  90 60
        beq $2575            // $2515  F0 5E
        lda #$00             // $2517  A9 00
        sta $0c11            // $2519  8D 11 0C
        lda $0be9            // $251C  AD E9 0B
        beq $2575            // $251F  F0 54
        inc $0c11            // $2521  EE 11 0C
        lda $0bcd            // $2524  AD CD 0B
        sbc $0be9            // $2527  ED E9 0B
        jmp $2575            // $252A  4C 75 25
        lda $0be9            // $252D  AD E9 0B
        beq $2505            // $2530  F0 D3
        lda $0bcd            // $2532  AD CD 0B
        sec                  // $2535  38
        sbc $0be9            // $2536  ED E9 0B
        bcs $2575            // $2539  B0 3A
        lda #$00             // $253B  A9 00
        sta $0c11            // $253D  8D 11 0C
        lda $0be7            // $2540  AD E7 0B
        bne $2575            // $2543  D0 30
        inc $0c11            // $2545  EE 11 0C
        bne $2572            // $2548  D0 28
        dec $0c13            // $254A  CE 13 0C
        bne $2578            // $254D  D0 29
        lda $0c11            // $254F  AD 11 0C
        bne $2565            // $2552  D0 11
        inc $0c11            // $2554  EE 11 0C
        lda $0be9            // $2557  AD E9 0B
        bne $255e            // $255A  D0 02
        lda #$20             // $255C  A9 20
        sta $0c13            // $255E  8D 13 0C
        lda #$00             // $2561  A9 00
        beq $2575            // $2563  F0 10
        dec $0c11            // $2565  CE 11 0C
        lda $0be7            // $2568  AD E7 0B
        bne $256f            // $256B  D0 02
        lda #$20             // $256D  A9 20
        sta $0c13            // $256F  8D 13 0C
        lda $0beb            // $2572  AD EB 0B
        sta $0bcd            // $2575  8D CD 0B
        ldx #$00             // $2578  A2 00
        lda $0bd9,x          // $257A  BD D9 0B
        beq $25c3            // $257D  F0 44
        lda #$00             // $257F  A9 00
        sta $ff              // $2581  85 FF
        ldy $0bd3,x          // $2583  BC D3 0B
        lda $0bcd,y          // $2586  B9 CD 0B
        ldy $0bdf,x          // $2589  BC DF 0B
        beq $259c            // $258C  F0 0E
        bmi $2598            // $258E  30 08
        asl a                // $2590  0A
        rol $ff              // $2591  26 FF
        dey                  // $2593  88
        bne $2590            // $2594  D0 FA
        beq $259c            // $2596  F0 04
        lsr a                // $2598  4A
        iny                  // $2599  C8
        bne $2598            // $259A  D0 FC
        ldy $0bd9,x          // $259C  BC D9 0B
        dey                  // $259F  88
        bne $25ad            // $25A0  D0 0B
        sta $0bed,x          // $25A2  9D ED 0B
        lda $ff              // $25A5  A5 FF
        sta $0bf3,x          // $25A7  9D F3 0B
        jmp $25c3            // $25AA  4C C3 25
        dey                  // $25AD  88
        bne $25bb            // $25AE  D0 0B
        sta $0bf9,x          // $25B0  9D F9 0B
        lda $ff              // $25B3  A5 FF
        sta $0bff,x          // $25B5  9D FF 0B
        jmp $25c3            // $25B8  4C C3 25
        sta $0c05            // $25BB  8D 05 0C
        lda $ff              // $25BE  A5 FF
        sta $0c0b            // $25C0  8D 0B 0C
        inx                  // $25C3  E8
        cpx #$03             // $25C4  E0 03
        bne $257a            // $25C6  D0 B2
        lda $0a3b            // $25C8  AD 3B 0A
        and #$7f             // $25CB  29 7F
        sta $0a3b            // $25CD  8D 3B 0A
        lda $0c8a            // $25D0  AD 8A 0C
        sta $0d27            // $25D3  8D 27 0D
        lda $0c8c            // $25D6  AD 8C 0C
        sta $0d28            // $25D9  8D 28 0D
        lda $0c8e            // $25DC  AD 8E 0C
        sta $0d29            // $25DF  8D 29 0D
        lda $0c90            // $25E2  AD 90 0C
        sta $0d2a            // $25E5  8D 2A 0D
        lda $0c92            // $25E8  AD 92 0C
        sta $0d2b            // $25EB  8D 2B 0D
        rts                  // $25EE  60
        lda $0b13,x          // $25EF  BD 13 0B
        bne $25f7            // $25F2  D0 03
        jmp $279a            // $25F4  4C 9A 27
        jmp $267e            // $25F7  4C 7E 26
        dec $0ab3,x          // $25FA  DE B3 0A
        bne $2602            // $25FD  D0 03
        jmp $279b            // $25FF  4C 9B 27
        lda $0abf,x          // $2602  BD BF 0A
        bmi $25ef            // $2605  30 E8
        bne $2623            // $2607  D0 1A
        lda $0ad1,x          // $2609  BD D1 0A
        beq $2613            // $260C  F0 05
        dec $0ad1,x          // $260E  DE D1 0A
        bne $2623            // $2611  D0 10
        lda $0ac5,x          // $2613  BD C5 0A
        cmp $0ab3,x          // $2616  DD B3 0A
        bcc $2623            // $2619  90 08
        lda $0a87,x          // $261B  BD 87 0A
        and #$fe             // $261E  29 FE
        sta $0a87,x          // $2620  9D 87 0A
        lda $0ad7,x          // $2623  BD D7 0A
        beq $267e            // $2626  F0 56
        asl a                // $2628  0A
        lda $0a6f,x          // $2629  BD 6F 0A
        bcs $264b            // $262C  B0 1D
        adc $0add,x          // $262E  7D DD 0A
        sta $0a6f,x          // $2631  9D 6F 0A
        tay                  // $2634  A8
        lda $0a75,x          // $2635  BD 75 0A
        adc $0ae3,x          // $2638  7D E3 0A
        sta $0a75,x          // $263B  9D 75 0A
        pha                  // $263E  48
        tya                  // $263F  98
        cmp $0b6d,x          // $2640  DD 6D 0B
        pla                  // $2643  68
        sbc $0b73,x          // $2644  FD 73 0B
        bcs $2668            // $2647  B0 1F
        bcc $2679            // $2649  90 2E
        sbc $0add,x          // $264B  FD DD 0A
        sta $0a6f,x          // $264E  9D 6F 0A
        lda $0a75,x          // $2651  BD 75 0A
        sbc $0ae3,x          // $2654  FD E3 0A
        sta $0a75,x          // $2657  9D 75 0A
        lda $0b6d,x          // $265A  BD 6D 0B
        cmp $0a6f,x          // $265D  DD 6F 0A
        lda $0b73,x          // $2660  BD 73 0B
        sbc $0a75,x          // $2663  FD 75 0A
        bcc $2679            // $2666  90 11
        lda $0b6d,x          // $2668  BD 6D 0B
        sta $0a6f,x          // $266B  9D 6F 0A
        lda $0b73,x          // $266E  BD 73 0B
        sta $0a75,x          // $2671  9D 75 0A
        lda #$00             // $2674  A9 00
        sta $0ad7,x          // $2676  9D D7 0A
        lda $0b13,x          // $2679  BD 13 0B
        beq $26f0            // $267C  F0 72
        lda $0a87,x          // $267E  BD 87 0A
        clc                  // $2681  18
        lsr a                // $2682  4A
        bcs $269b            // $2683  B0 16
        lda #$00             // $2685  A9 00
        sta $0af5,x          // $2687  9D F5 0A
        sta $0afb,x          // $268A  9D FB 0A
        lda #$01             // $268D  A9 01
        sta $0aef,x          // $268F  9D EF 0A
        lda $0a45,x          // $2692  BD 45 0A
        sta $0ae9,x          // $2695  9D E9 0A
        jmp $26eb            // $2698  4C EB 26
        lda $0ae9,x          // $269B  BD E9 0A
        beq $26eb            // $269E  F0 4B
        ldy #$00             // $26A0  A0 00
        dec $0aef,x          // $26A2  DE EF 0A
        bne $26d8            // $26A5  D0 31
        lda $0af5,x          // $26A7  BD F5 0A
        ora $0afb,x          // $26AA  1D FB 0A
        bne $26ca            // $26AD  D0 1B
        lda $0b0d,x          // $26AF  BD 0D 0B
        sta $0b01,x          // $26B2  9D 01 0B
        sta $0aef,x          // $26B5  9D EF 0A
        lda $0ae9,x          // $26B8  BD E9 0A
        asl a                // $26BB  0A
        lda $0b07,x          // $26BC  BD 07 0B
        bcc $26c5            // $26BF  90 04
        eor #$ff             // $26C1  49 FF
        adc #$00             // $26C3  69 00
        sta $0ae9,x          // $26C5  9D E9 0A
        bne $26da            // $26C8  D0 10
        lda $0b01,x          // $26CA  BD 01 0B
        sta $0aef,x          // $26CD  9D EF 0A
        tya                  // $26D0  98
        sec                  // $26D1  38
        sbc $0ae9,x          // $26D2  FD E9 0A
        sta $0ae9,x          // $26D5  9D E9 0A
        cmp #$00             // $26D8  C9 00
        bpl $26dd            // $26DA  10 01
        dey                  // $26DC  88
        clc                  // $26DD  18
        adc $0af5,x          // $26DE  7D F5 0A
        sta $0af5,x          // $26E1  9D F5 0A
        tya                  // $26E4  98
        adc $0afb,x          // $26E5  7D FB 0A
        sta $0afb,x          // $26E8  9D FB 0A
        lda $0abf,x          // $26EB  BD BF 0A
        bmi $2705            // $26EE  30 15
        lda $0b79,x          // $26F0  BD 79 0B
        beq $2705            // $26F3  F0 10
        clc                  // $26F5  18
        adc $0a7b,x          // $26F6  7D 7B 0A
        sta $0a7b,x          // $26F9  9D 7B 0A
        lda $0b7f,x          // $26FC  BD 7F 0B
        adc $0a81,x          // $26FF  7D 81 0A
        sta $0a81,x          // $2702  9D 81 0A
        lda $0b19,x          // $2705  BD 19 0B
        beq $2755            // $2708  F0 4B
        ldy #$00             // $270A  A0 00
        dec $0b1f,x          // $270C  DE 1F 0B
        bne $2742            // $270F  D0 31
        lda $0b25,x          // $2711  BD 25 0B
        ora $0b2b,x          // $2714  1D 2B 0B
        bne $2734            // $2717  D0 1B
        lda $0b37,x          // $2719  BD 37 0B
        sta $0b31,x          // $271C  9D 31 0B
        sta $0b1f,x          // $271F  9D 1F 0B
        lda $0b19,x          // $2722  BD 19 0B
        asl a                // $2725  0A
        lda $0b3d,x          // $2726  BD 3D 0B
        bcc $272f            // $2729  90 04
        eor #$ff             // $272B  49 FF
        adc #$00             // $272D  69 00
        sta $0b19,x          // $272F  9D 19 0B
        bne $2744            // $2732  D0 10
        lda $0b31,x          // $2734  BD 31 0B
        sta $0b1f,x          // $2737  9D 1F 0B
        tya                  // $273A  98
        sec                  // $273B  38
        sbc $0b19,x          // $273C  FD 19 0B
        sta $0b19,x          // $273F  9D 19 0B
        cmp #$00             // $2742  C9 00
        bpl $2747            // $2744  10 01
        dey                  // $2746  88
        clc                  // $2747  18
        adc $0b25,x          // $2748  7D 25 0B
        sta $0b25,x          // $274B  9D 25 0B
        tya                  // $274E  98
        adc $0b2b,x          // $274F  7D 2B 0B
        sta $0b2b,x          // $2752  9D 2B 0B
        lda $0abf,x          // $2755  BD BF 0A
        bpl $275d            // $2758  10 03
        jmp $279a            // $275A  4C 9A 27
        ldy #$00             // $275D  A0 00
        lda $0b97,x          // $275F  BD 97 0B
        beq $279a            // $2762  F0 36
        bpl $2767            // $2764  10 01
        iny                  // $2766  C8
        clc                  // $2767  18
        php                  // $2768  08
        cpx #$03             // $2769  E0 03
        bpl $2774            // $276B  10 07
        plp                  // $276D  28
        adc $0a99            // $276E  6D 99 0A
        jmp $2778            // $2771  4C 78 27
        plp                  // $2774  28
        adc $0a9a            // $2775  6D 9A 0A
        pha                  // $2778  48
        and #$07             // $2779  29 07
        jsr $345f            // $277B  20 5F 34
        pla                  // $277E  68
        ror a                // $277F  6A
        lsr a                // $2780  4A
        lsr a                // $2781  4A
        clc                  // $2782  18
        adc $0cef,y          // $2783  79 EF 0C
        clc                  // $2786  18
        php                  // $2787  08
        cpx #$03             // $2788  E0 03
        bpl $2793            // $278A  10 07
        plp                  // $278C  28
        adc $0a9b            // $278D  6D 9B 0A
        jmp $2797            // $2790  4C 97 27
        plp                  // $2793  28
        adc $0a9c            // $2794  6D 9C 0A
        jsr $348c            // $2797  20 8C 34
        rts                  // $279A  60
        lda $0ba3,x          // $279B  BD A3 0B
        sta $fd              // $279E  85 FD
        lda $0ba9,x          // $27A0  BD A9 0B
        sta $fe              // $27A3  85 FE
        bne $27ab            // $27A5  D0 04
        rts                  // $27A7  60
        jsr $29b9            // $27A8  20 B9 29
        jsr $346e            // $27AB  20 6E 34
        and $0ca4,x          // $27AE  3D A4 0C
        beq $27a7            // $27B1  F0 F4
        ldy #$00             // $27B3  A0 00
        lda ($fd),y          // $27B5  B1 FD
        sta $ff              // $27B7  85 FF
        iny                  // $27B9  C8
        lda ($fd),y          // $27BA  B1 FD
        tay                  // $27BC  A8
        lda $fd              // $27BD  A5 FD
        clc                  // $27BF  18
        adc #$02             // $27C0  69 02
        sta $fd              // $27C2  85 FD
        sta $0ba3,x          // $27C4  9D A3 0B
        lda $fe              // $27C7  A5 FE
        adc #$00             // $27C9  69 00
        sta $fe              // $27CB  85 FE
        sta $0ba9,x          // $27CD  9D A9 0B
        lda $ff              // $27D0  A5 FF
        and #$03             // $27D2  29 03
        bne $27a8            // $27D4  D0 D2
        lda $0b6d,x          // $27D6  BD 6D 0B
        sta $0a6f,x          // $27D9  9D 6F 0A
        lda $0b73,x          // $27DC  BD 73 0B
        sta $0a75,x          // $27DF  9D 75 0A
        lda $ff              // $27E2  A5 FF
        sta $0a5d,x          // $27E4  9D 5D 0A
        tya                  // $27E7  98
        sta $0a51,x          // $27E8  9D 51 0A
        and #$07             // $27EB  29 07
        tay                  // $27ED  A8
        bne $2800            // $27EE  D0 10
        lda $0a3f,x          // $27F0  BD 3F 0A
        beq $2806            // $27F3  F0 11
        lda #$00             // $27F5  A9 00
        sta $0af5,x          // $27F7  9D F5 0A
        sta $0afb,x          // $27FA  9D FB 0A
        jmp $2806            // $27FD  4C 06 28
        lda $0a51,x          // $2800  BD 51 0A
        sta $0a3f,x          // $2803  9D 3F 0A
        lda $0cb0,y          // $2806  B9 B0 0C
        sta $0cb8            // $2809  8D B8 0C
        lda $0a51,x          // $280C  BD 51 0A
        and #$38             // $280F  29 38
        lsr a                // $2811  4A
        lsr a                // $2812  4A
        lsr a                // $2813  4A
        adc $0b55,x          // $2814  7D 55 0B
        sta $fd              // $2817  85 FD
        lda $0a51,x          // $2819  BD 51 0A
        and #$c0             // $281C  29 C0
        asl a                // $281E  0A
        rol a                // $281F  2A
        rol a                // $2820  2A
        tay                  // $2821  A8
        lda $0cb8,y          // $2822  B9 B8 0C
        sta $fe              // $2825  85 FE
        lda $0a51,x          // $2827  BD 51 0A
        and #$07             // $282A  29 07
        beq $2890            // $282C  F0 62
        tay                  // $282E  A8
        lda $0cbb,y          // $282F  B9 BB 0C
        adc $fe              // $2832  65 FE
        clc                  // $2834  18
        adc $0b5b,x          // $2835  7D 5B 0B
        bpl $283f            // $2838  10 05
        clc                  // $283A  18
        adc #$0c             // $283B  69 0C
        inc $fd              // $283D  E6 FD
        cmp #$0c             // $283F  C9 0C
        bcc $2847            // $2841  90 04
        sbc #$0c             // $2843  E9 0C
        dec $fd              // $2845  C6 FD
        sta $fe              // $2847  85 FE
        tay                  // $2849  A8
        lda $0ccf,y          // $284A  B9 CF 0C
        sta $ff              // $284D  85 FF
        lda $0cc3,y          // $284F  B9 C3 0C
        ldy $fd              // $2852  A4 FD
        dey                  // $2854  88
        bmi $285d            // $2855  30 06
        lsr $ff              // $2857  46 FF
        ror a                // $2859  6A
        dey                  // $285A  88
        bpl $2857            // $285B  10 FA
        clc                  // $285D  18
        adc $0b61,x          // $285E  7D 61 0B
        sta $0b6d,x          // $2861  9D 6D 0B
        lda $ff              // $2864  A5 FF
        adc $0b67,x          // $2866  7D 67 0B
        sta $0b73,x          // $2869  9D 73 0B
        lda $0a5d,x          // $286C  BD 5D 0A
        bne $2874            // $286F  D0 03
        jmp $279b            // $2871  4C 9B 27
        lda $0add,x          // $2874  BD DD 0A
        ora $0ae3,x          // $2877  1D E3 0A
        beq $2892            // $287A  F0 16
        lda $0a6f,x          // $287C  BD 6F 0A
        cmp $0b6d,x          // $287F  DD 6D 0B
        lda $0a75,x          // $2882  BD 75 0A
        sbc $0b73,x          // $2885  FD 73 0B
        lda #$fe             // $2888  A9 FE
        ror a                // $288A  6A
        sta $0ad7,x          // $288B  9D D7 0A
        bcc $28a1            // $288E  90 11
        beq $28dc            // $2890  F0 4A
        sta $0ad7,x          // $2892  9D D7 0A
        lda $0b6d,x          // $2895  BD 6D 0B
        sta $0a6f,x          // $2898  9D 6F 0A
        lda $0b73,x          // $289B  BD 73 0B
        sta $0a75,x          // $289E  9D 75 0A
        lda $0abf,x          // $28A1  BD BF 0A
        asl a                // $28A4  0A
        bne $28dc            // $28A5  D0 35
        lda $0b79,x          // $28A7  BD 79 0B
        beq $28b8            // $28AA  F0 0C
        lda $0b85,x          // $28AC  BD 85 0B
        sta $0a7b,x          // $28AF  9D 7B 0A
        lda $0b8b,x          // $28B2  BD 8B 0B
        sta $0a81,x          // $28B5  9D 81 0A
        lda $0b91,x          // $28B8  BD 91 0B
        beq $28cc            // $28BB  F0 0F
        ldy $fd              // $28BD  A4 FD
        clc                  // $28BF  18
        adc $0cdb,y          // $28C0  79 DB 0C
        ldy $fe              // $28C3  A4 FE
        clc                  // $28C5  18
        adc $0ce3,y          // $28C6  79 E3 0C
        clc                  // $28C9  18
        bcc $28d4            // $28CA  90 08
        lda $0b97,x          // $28CC  BD 97 0B
        beq $28dc            // $28CF  F0 0B
        lda $0b9d,x          // $28D1  BD 9D 0B
        jsr $348c            // $28D4  20 8C 34
        lda #$00             // $28D7  A9 00
        jsr $345f            // $28D9  20 5F 34
        lda $0acb,x          // $28DC  BD CB 0A
        sta $0ad1,x          // $28DF  9D D1 0A
        lda $0a5d,x          // $28E2  BD 5D 0A
        and #$40             // $28E5  29 40
        sta $0abf,x          // $28E7  9D BF 0A
        lda $0a5d,x          // $28EA  BD 5D 0A
        lsr a                // $28ED  4A
        lsr a                // $28EE  4A
        and #$07             // $28EF  29 07
        bne $2923            // $28F1  D0 30
        lda $0a5d,x          // $28F3  BD 5D 0A
        bmi $290c            // $28F6  30 14
        jsr $349b            // $28F8  20 9B 34
        and #$3c             // $28FB  29 3C
        bne $291d            // $28FD  D0 1E
        jsr $349b            // $28FF  20 9B 34
        asl a                // $2902  0A
        rol a                // $2903  2A
        rol a                // $2904  2A
        bne $2909            // $2905  D0 02
        lda #$04             // $2907  A9 04
        jmp $2990            // $2909  4C 90 29
        jsr $34aa            // $290C  20 AA 34
        beq $291d            // $290F  F0 0C
        and #$3f             // $2911  29 3F
        bne $291d            // $2913  D0 08
        jsr $34aa            // $2915  20 AA 34
        asl a                // $2918  0A
        rol a                // $2919  2A
        rol a                // $291A  2A
        bne $2990            // $291B  D0 73
        lda #$10             // $291D  A9 10
        jsr $347d            // $291F  20 7D 34
        rts                  // $2922  60
        cmp #$01             // $2923  C9 01
        bne $2947            // $2925  D0 20
        lda $0a5d,x          // $2927  BD 5D 0A
        and #$20             // $292A  29 20
        bne $2941            // $292C  D0 13
        php                  // $292E  08
        cpx #$03             // $292F  E0 03
        bpl $293a            // $2931  10 07
        plp                  // $2933  28
        lda $0aa5            // $2934  AD A5 0A
        jmp $2990            // $2937  4C 90 29
        plp                  // $293A  28
        lda $0aa6            // $293B  AD A6 0A
        jmp $2990            // $293E  4C 90 29
        lda $0aa7,x          // $2941  BD A7 0A
        jmp $2990            // $2944  4C 90 29
        tay                  // $2947  A8
        lda $0a5d,x          // $2948  BD 5D 0A
        and #$a0             // $294B  29 A0
        cmp #$80             // $294D  C9 80
        beq $2981            // $294F  F0 30
        sta $ff              // $2951  85 FF
        clc                  // $2953  18
        jsr $349b            // $2954  20 9B 34
        bne $295a            // $2957  D0 01
        sec                  // $2959  38
        dey                  // $295A  88
        dey                  // $295B  88
        beq $2964            // $295C  F0 06
        ror a                // $295E  6A
        bcs $29b0            // $295F  B0 4F
        dey                  // $2961  88
        bne $295e            // $2962  D0 FA
        ldy $ff              // $2964  A4 FF
        sta $ff              // $2966  85 FF
        beq $2990            // $2968  F0 26
        lsr $ff              // $296A  46 FF
        bcs $29b0            // $296C  B0 42
        beq $29b3            // $296E  F0 43
        adc $ff              // $2970  65 FF
        bcs $29b3            // $2972  B0 3F
        iny                  // $2974  C8
        bpl $2990            // $2975  10 19
        lsr $ff              // $2977  46 FF
        bcs $29b0            // $2979  B0 35
        adc $ff              // $297B  65 FF
        bcc $2990            // $297D  90 11
        bcs $29b3            // $297F  B0 32
        jsr $34aa            // $2981  20 AA 34
        beq $29b0            // $2984  F0 2A
        dey                  // $2986  88
        dey                  // $2987  88
        beq $2990            // $2988  F0 06
        lsr a                // $298A  4A
        bcs $29b0            // $298B  B0 23
        dey                  // $298D  88
        bne $298a            // $298E  D0 FA
        sta $0ab3,x          // $2990  9D B3 0A
        lda $0a87,x          // $2993  BD 87 0A
        and #$f6             // $2996  29 F6
        sta $0a87,x          // $2998  9D 87 0A
        sec                  // $299B  38
        lda $0a51,x          // $299C  BD 51 0A
        and #$07             // $299F  29 07
        bne $29a7            // $29A1  D0 04
        ror $0abf,x          // $29A3  7E BF 0A
        clc                  // $29A6  18
        lda $0a87,x          // $29A7  BD 87 0A
        adc #$00             // $29AA  69 00
        sta $0a87,x          // $29AC  9D 87 0A
        rts                  // $29AF  60
        lda #$10             // $29B0  A9 10
        bit $18a9            // $29B2  2C A9 18
        jsr $347d            // $29B5  20 7D 34
        rts                  // $29B8  60
        tya                  // $29B9  98
        pha                  // $29BA  48
        lda $ff              // $29BB  A5 FF
        lsr a                // $29BD  4A
        bcc $29c3            // $29BE  90 03
        jmp $2bfe            // $29C0  4C FE 2B
        lsr a                // $29C3  4A
        lsr a                // $29C4  4A
        bcs $29e5            // $29C5  B0 1E
        lsr a                // $29C7  4A
        bcs $29d8            // $29C8  B0 0E
        sta $0b8b,x          // $29CA  9D 8B 0B
        sta $0a81,x          // $29CD  9D 81 0A
        pla                  // $29D0  68
        sta $0b85,x          // $29D1  9D 85 0B
        sta $0a7b,x          // $29D4  9D 7B 0A
        rts                  // $29D7  60
        lsr a                // $29D8  4A
        bcc $29dd            // $29D9  90 02
        ora #$f8             // $29DB  09 F8
        sta $0b67,x          // $29DD  9D 67 0B
        pla                  // $29E0  68
        sta $0b61,x          // $29E1  9D 61 0B
        rts                  // $29E4  60
        lsr a                // $29E5  4A
        bcs $29eb            // $29E6  B0 03
        jmp $2aa5            // $29E8  4C A5 2A
        lsr a                // $29EB  4A
        bcs $29fb            // $29EC  B0 0D
        lsr a                // $29EE  4A
        bcs $2a03            // $29EF  B0 12
        bne $29fe            // $29F1  D0 0B
        pla                  // $29F3  68
        sta $0b9d,x          // $29F4  9D 9D 0B
        jsr $348c            // $29F7  20 8C 34
        rts                  // $29FA  60
        jmp $2a74            // $29FB  4C 74 2A
        pla                  // $29FE  68
        sta $0acb,x          // $29FF  9D CB 0A
        rts                  // $2A02  60
        bne $2a6f            // $2A03  D0 6A
        pla                  // $2A05  68
        sta $0b4f,x          // $2A06  9D 4F 0B
        cmp #$5b             // $2A09  C9 5B
        beq $2a62            // $2A0B  F0 55
        tay                  // $2A0D  A8
        lsr a                // $2A0E  4A
        lsr a                // $2A0F  4A
        lsr a                // $2A10  4A
        sec                  // $2A11  38
        sbc #$0b             // $2A12  E9 0B
        clc                  // $2A14  18
        adc $0b5b,x          // $2A15  7D 5B 0B
        bmi $2a26            // $2A18  30 0C
        cmp #$0c             // $2A1A  C9 0C
        bcc $2a2f            // $2A1C  90 11
        sbc #$0c             // $2A1E  E9 0C
        dec $0b55,x          // $2A20  DE 55 0B
        jmp $2a2f            // $2A23  4C 2F 2A
        cmp #$f5             // $2A26  C9 F5
        bcs $2a2f            // $2A28  B0 05
        adc #$0c             // $2A2A  69 0C
        inc $0b55,x          // $2A2C  FE 55 0B
        sta $0b5b,x          // $2A2F  9D 5B 0B
        tya                  // $2A32  98
        and #$07             // $2A33  29 07
        sec                  // $2A35  38
        sbc #$03             // $2A36  E9 03
        clc                  // $2A38  18
        adc $0b55,x          // $2A39  7D 55 0B
        sta $0b55,x          // $2A3C  9D 55 0B
        clc                  // $2A3F  18
        adc $0839,x          // $2A40  7D 39 08
        sta $0b55,x          // $2A43  9D 55 0B
        lda $0b5b,x          // $2A46  BD 5B 0B
        clc                  // $2A49  18
        adc $0d2e,x          // $2A4A  7D 2E 0D
        bpl $2a55            // $2A4D  10 06
        clc                  // $2A4F  18
        adc #$0c             // $2A50  69 0C
        inc $0b55,x          // $2A52  FE 55 0B
        cmp #$0c             // $2A55  C9 0C
        bcc $2a5e            // $2A57  90 05
        sbc #$0c             // $2A59  E9 0C
        dec $0b55,x          // $2A5B  DE 55 0B
        sta $0b5b,x          // $2A5E  9D 5B 0B
        rts                  // $2A61  60
        lda $0b43,x          // $2A62  BD 43 0B
        sta $0b55,x          // $2A65  9D 55 0B
        lda $0b49,x          // $2A68  BD 49 0B
        sta $0b5b,x          // $2A6B  9D 5B 0B
        rts                  // $2A6E  60
        pla                  // $2A6F  68
        sta $0bdf,x          // $2A70  9D DF 0B
        rts                  // $2A73  60
        lsr a                // $2A74  4A
        bcs $2a7f            // $2A75  B0 08
        sta $0a69,x          // $2A77  9D 69 0A
        pla                  // $2A7A  68
        sta $0a63,x          // $2A7B  9D 63 0A
        rts                  // $2A7E  60
        lsr a                // $2A7F  4A
        ror a                // $2A80  6A
        ror a                // $2A81  6A
        php                  // $2A82  08
        cpx #$03             // $2A83  E0 03
        bpl $2a96            // $2A85  10 0F
        plp                  // $2A87  28
        adc $0c94            // $2A88  6D 94 0C
        sta $0aad            // $2A8B  8D AD 0A
        pla                  // $2A8E  68
        adc $0c96            // $2A8F  6D 96 0C
        sta $0aaf            // $2A92  8D AF 0A
        rts                  // $2A95  60
        plp                  // $2A96  28
        adc $0c95            // $2A97  6D 95 0C
        sta $0aae            // $2A9A  8D AE 0A
        pla                  // $2A9D  68
        adc $0c97            // $2A9E  6D 97 0C
        sta $0ab0            // $2AA1  8D B0 0A
        rts                  // $2AA4  60
        lsr a                // $2AA5  4A
        bcc $2aab            // $2AA6  90 03
        jmp $2b7b            // $2AA8  4C 7B 2B
        lsr a                // $2AAB  4A
        bcs $2b11            // $2AAC  B0 63
        lsr a                // $2AAE  4A
        bcs $2ae0            // $2AAF  B0 2F
        lsr a                // $2AB1  4A
        bcs $2adb            // $2AB2  B0 27
        pla                  // $2AB4  68
        php                  // $2AB5  08
        cpx #$03             // $2AB6  E0 03
        bpl $2ac1            // $2AB8  10 07
        plp                  // $2ABA  28
        sta $0aa1            // $2ABB  8D A1 0A
        jmp $2ac5            // $2ABE  4C C5 2A
        plp                  // $2AC1  28
        sta $0aa2            // $2AC2  8D A2 0A
        lsr a                // $2AC5  4A
        lsr a                // $2AC6  4A
        lsr a                // $2AC7  4A
        tay                  // $2AC8  A8
        lda $0d00,y          // $2AC9  B9 00 0D
        php                  // $2ACC  08
        cpx #$03             // $2ACD  E0 03
        bpl $2ad6            // $2ACF  10 05
        plp                  // $2AD1  28
        sta $0aa3            // $2AD2  8D A3 0A
        rts                  // $2AD5  60
        plp                  // $2AD6  28
        sta $0aa4            // $2AD7  8D A4 0A
        rts                  // $2ADA  60
        pla                  // $2ADB  68
        sta $0b0d,x          // $2ADC  9D 0D 0B
        rts                  // $2ADF  60
        lsr a                // $2AE0  4A
        bcs $2af3            // $2AE1  B0 10
        pla                  // $2AE3  68
        php                  // $2AE4  08
        cpx #$03             // $2AE5  E0 03
        bpl $2aee            // $2AE7  10 05
        plp                  // $2AE9  28
        sta $0a3d            // $2AEA  8D 3D 0A
        rts                  // $2AED  60
        plp                  // $2AEE  28
        sta $0a3e            // $2AEF  8D 3E 0A
        rts                  // $2AF2  60
        pla                  // $2AF3  68
        beq $2b07            // $2AF4  F0 11
        sta $0b3d,x          // $2AF6  9D 3D 0B
        ldy $0b19,x          // $2AF9  BC 19 0B
        bne $2b06            // $2AFC  D0 08
        sta $0b19,x          // $2AFE  9D 19 0B
        lda #$01             // $2B01  A9 01
        sta $0b1f,x          // $2B03  9D 1F 0B
        rts                  // $2B06  60
        sta $0b19,x          // $2B07  9D 19 0B
        sta $0b25,x          // $2B0A  9D 25 0B
        sta $0b2b,x          // $2B0D  9D 2B 0B
        rts                  // $2B10  60
        lsr a                // $2B11  4A
        bcs $2b63            // $2B12  B0 4F
        lsr a                // $2B14  4A
        bcs $2b1c            // $2B15  B0 05
        pla                  // $2B17  68
        sta $0ac5,x          // $2B18  9D C5 0A
        rts                  // $2B1B  60
        pla                  // $2B1C  68
        ldy #$00             // $2B1D  A0 00
        lsr a                // $2B1F  4A
        bcc $2b24            // $2B20  90 02
        iny                  // $2B22  C8
        clc                  // $2B23  18
        pha                  // $2B24  48
        and #$07             // $2B25  29 07
        adc $0cfd,y          // $2B27  79 FD 0C
        clc                  // $2B2A  18
        adc $0839,x          // $2B2B  7D 39 08
        sta $0b43,x          // $2B2E  9D 43 0B
        sta $0b55,x          // $2B31  9D 55 0B
        pla                  // $2B34  68
        lsr a                // $2B35  4A
        lsr a                // $2B36  4A
        lsr a                // $2B37  4A
        clc                  // $2B38  18
        adc $0cfe,y          // $2B39  79 FE 0C
        clc                  // $2B3C  18
        adc $0d2e,x          // $2B3D  7D 2E 0D
        bpl $2b4b            // $2B40  10 09
        clc                  // $2B42  18
        adc #$0c             // $2B43  69 0C
        inc $0b43,x          // $2B45  FE 43 0B
        inc $0b55,x          // $2B48  FE 55 0B
        cmp #$0c             // $2B4B  C9 0C
        bcc $2b57            // $2B4D  90 08
        sbc #$0c             // $2B4F  E9 0C
        dec $0b43,x          // $2B51  DE 43 0B
        dec $0b55,x          // $2B54  DE 55 0B
        sta $0b49,x          // $2B57  9D 49 0B
        sta $0b5b,x          // $2B5A  9D 5B 0B
        lda #$5b             // $2B5D  A9 5B
        sta $0b4f,x          // $2B5F  9D 4F 0B
        rts                  // $2B62  60
        lsr a                // $2B63  4A
        bcs $2b6b            // $2B64  B0 05
        pla                  // $2B66  68
        sta $0b97,x          // $2B67  9D 97 0B
        rts                  // $2B6A  60
        pla                  // $2B6B  68
        php                  // $2B6C  08
        cpx #$03             // $2B6D  E0 03
        bpl $2b76            // $2B6F  10 05
        plp                  // $2B71  28
        sta $0beb            // $2B72  8D EB 0B
        rts                  // $2B75  60
        plp                  // $2B76  28
        sta $0bec            // $2B77  8D EC 0B
        rts                  // $2B7A  60
        lsr a                // $2B7B  4A
        bcs $2bb0            // $2B7C  B0 32
        lsr a                // $2B7E  4A
        bcs $2b99            // $2B7F  B0 18
        lsr a                // $2B81  4A
        bcs $2b94            // $2B82  B0 10
        pla                  // $2B84  68
        php                  // $2B85  08
        cpx #$03             // $2B86  E0 03
        bpl $2b8f            // $2B88  10 05
        plp                  // $2B8A  28
        sta $0aa5            // $2B8B  8D A5 0A
        rts                  // $2B8E  60
        plp                  // $2B8F  28
        sta $0aa6            // $2B90  8D A6 0A
        rts                  // $2B93  60
        pla                  // $2B94  68
        sta $0b91,x          // $2B95  9D 91 0B
        rts                  // $2B98  60
        lsr a                // $2B99  4A
        bcs $2bab            // $2B9A  B0 0F
        pla                  // $2B9C  68
        sta $0b79,x          // $2B9D  9D 79 0B
        ldy #$00             // $2BA0  A0 00
        asl a                // $2BA2  0A
        bcc $2ba6            // $2BA3  90 01
        dey                  // $2BA5  88
        tya                  // $2BA6  98
        sta $0b7f,x          // $2BA7  9D 7F 0B
        rts                  // $2BAA  60
        pla                  // $2BAB  68
        sta $0b37,x          // $2BAC  9D 37 0B
        rts                  // $2BAF  60
        lsr a                // $2BB0  4A
        bcs $2bd2            // $2BB1  B0 1F
        lsr a                // $2BB3  4A
        bcs $2bcb            // $2BB4  B0 15
        pla                  // $2BB6  68
        sta $0bc1,x          // $2BB7  9D C1 0B
        lda $fd              // $2BBA  A5 FD
        sta $0bb5,x          // $2BBC  9D B5 0B
        lda $fe              // $2BBF  A5 FE
        sta $0bbb,x          // $2BC1  9D BB 0B
        lda $0ab9,x          // $2BC4  BD B9 0A
        sta $0baf,x          // $2BC7  9D AF 0B
        rts                  // $2BCA  60
        pla                  // $2BCB  68
        sta $0a57,x          // $2BCC  9D 57 0A
        jmp ($0ca1)          // $2BCF  6C A1 0C
        lsr a                // $2BD2  4A
        bcs $2bf9            // $2BD3  B0 24
        pla                  // $2BD5  68
        bne $2be5            // $2BD6  D0 0D
        sta $0ae9,x          // $2BD8  9D E9 0A
        sta $0af5,x          // $2BDB  9D F5 0A
        sta $0afb,x          // $2BDE  9D FB 0A
        sta $0a45,x          // $2BE1  9D 45 0A
        rts                  // $2BE4  60
        sta $0b07,x          // $2BE5  9D 07 0B
        ldy $0ae9,x          // $2BE8  BC E9 0A
        bne $2bf8            // $2BEB  D0 0B
        sta $0ae9,x          // $2BED  9D E9 0A
        sta $0a45,x          // $2BF0  9D 45 0A
        lda #$01             // $2BF3  A9 01
        sta $0aef,x          // $2BF5  9D EF 0A
        rts                  // $2BF8  60
        pla                  // $2BF9  68
        sta $0aa7,x          // $2BFA  9D A7 0A
        rts                  // $2BFD  60
        lsr a                // $2BFE  4A
        bcc $2c09            // $2BFF  90 08
        sta $0ae3,x          // $2C01  9D E3 0A
        pla                  // $2C04  68
        sta $0add,x          // $2C05  9D DD 0A
        rts                  // $2C08  60
        pla                  // $2C09  68
        lsr a                // $2C0A  4A
        bcs $2c77            // $2C0B  B0 6A
        lsr a                // $2C0D  4A
        bcs $2c35            // $2C0E  B0 25
        lsr a                // $2C10  4A
        bcs $2c18            // $2C11  B0 05
        lsr a                // $2C13  4A
        ldy #$f0             // $2C14  A0 F0
        bne $2c1e            // $2C16  D0 06
        asl a                // $2C18  0A
        asl a                // $2C19  0A
        asl a                // $2C1A  0A
        asl a                // $2C1B  0A
        ldy #$0f             // $2C1C  A0 0F
        sta $ff              // $2C1E  85 FF
        tya                  // $2C20  98
        bcs $2c2c            // $2C21  B0 09
        and $0a8d,x          // $2C23  3D 8D 0A
        ora $ff              // $2C26  05 FF
        sta $0a8d,x          // $2C28  9D 8D 0A
        rts                  // $2C2B  60
        and $0a93,x          // $2C2C  3D 93 0A
        ora $ff              // $2C2F  05 FF
        sta $0a93,x          // $2C31  9D 93 0A
        rts                  // $2C34  60
        lsr a                // $2C35  4A
        bcs $2c79            // $2C36  B0 41
        lsr a                // $2C38  4A
        bcs $2cb1            // $2C39  B0 76
        sta $ff              // $2C3B  85 FF
        lda $0bc7,x          // $2C3D  BD C7 0B
        cmp $0cf7,x          // $2C40  DD F7 0C
        beq $2cab            // $2C43  F0 66
        inc $0bc7,x          // $2C45  FE C7 0B
        tay                  // $2C48  A8
        php                  // $2C49  08
        cpx #$03             // $2C4A  E0 03
        bpl $2c74            // $2C4C  10 26
        plp                  // $2C4E  28
        lda $fd              // $2C4F  A5 FD
        sta $0c15,y          // $2C51  99 15 0C
        lda $fe              // $2C54  A5 FE
        sta $0c24,y          // $2C56  99 24 0C
        lda $0ab9,x          // $2C59  BD B9 0A
        sta $0c63,y          // $2C5C  99 63 0C
        ldy $ff              // $2C5F  A4 FF
        lda $0c4b,y          // $2C61  B9 4B 0C
        beq $2ca8            // $2C64  F0 42
        sta $fe              // $2C66  85 FE
        lda $0c33,y          // $2C68  B9 33 0C
        sta $fd              // $2C6B  85 FD
        lda $0c72,y          // $2C6D  B9 72 0C
        sta $0ab9,x          // $2C70  9D B9 0A
        rts                  // $2C73  60
        jmp $34f5            // $2C74  4C F5 34
        bcs $2ccd            // $2C77  B0 54
        lsr a                // $2C79  4A
        bcs $2cc1            // $2C7A  B0 45
        tay                  // $2C7C  A8
        php                  // $2C7D  08
        cpx #$03             // $2C7E  E0 03
        bpl $2ca5            // $2C80  10 23
        plp                  // $2C82  28
        lda $fd              // $2C83  A5 FD
        sta $0c33,y          // $2C85  99 33 0C
        lda $fe              // $2C88  A5 FE
        sta $0c4b,y          // $2C8A  99 4B 0C
        lda $0ab9,x          // $2C8D  BD B9 0A
        sta $0c72,y          // $2C90  99 72 0C
        lda $0bc7,x          // $2C93  BD C7 0B
        cmp $0cf7,x          // $2C96  DD F7 0C
        beq $2cab            // $2C99  F0 10
        inc $0bc7,x          // $2C9B  FE C7 0B
        tay                  // $2C9E  A8
        lda #$00             // $2C9F  A9 00
        sta $0c24,y          // $2CA1  99 24 0C
        rts                  // $2CA4  60
        jmp $351e            // $2CA5  4C 1E 35
        lda #$30             // $2CA8  A9 30
        bit $28a9            // $2CAA  2C A9 28
        jsr $347d            // $2CAD  20 7D 34
        rts                  // $2CB0  60
        asl a                // $2CB1  0A
        asl a                // $2CB2  0A
        asl a                // $2CB3  0A
        asl a                // $2CB4  0A
        jsr $34b9            // $2CB5  20 B9 34
        and #$f0             // $2CB8  29 F0
        jsr $34b9            // $2CBA  20 B9 34
        jsr $34c8            // $2CBD  20 C8 34
        rts                  // $2CC0  60
        jsr $34d7            // $2CC1  20 D7 34
        and #$0f             // $2CC4  29 0F
        jsr $34d7            // $2CC6  20 D7 34
        jsr $34e6            // $2CC9  20 E6 34
        rts                  // $2CCC  60
        lsr a                // $2CCD  4A
        bcs $2cee            // $2CCE  B0 1E
        lsr a                // $2CD0  4A
        bcs $2ce2            // $2CD1  B0 0F
        php                  // $2CD3  08
        cpx #$03             // $2CD4  E0 03
        bpl $2cdd            // $2CD6  10 05
        plp                  // $2CD8  28
        sta $0be7            // $2CD9  8D E7 0B
        rts                  // $2CDC  60
        plp                  // $2CDD  28
        sta $0be8            // $2CDE  8D E8 0B
        rts                  // $2CE1  60
        cpx #$03             // $2CE2  E0 03
        bpl $2cea            // $2CE4  10 04
        sta $0be9            // $2CE6  8D E9 0B
        rts                  // $2CE9  60
        sta $0bea            // $2CEA  8D EA 0B
        rts                  // $2CED  60
        lsr a                // $2CEE  4A
        bcc $2cf7            // $2CEF  90 06
        jmp $2e0a            // $2CF1  4C 0A 2E
        jmp $2d82            // $2CF4  4C 82 2D
        lsr a                // $2CF7  4A
        tay                  // $2CF8  A8
        beq $2d2b            // $2CF9  F0 30
        dey                  // $2CFB  88
        beq $2d61            // $2CFC  F0 63
        dey                  // $2CFE  88
        beq $2cf4            // $2CFF  F0 F3
        dey                  // $2D01  88
        beq $2d19            // $2D02  F0 15
        dey                  // $2D04  88
        beq $2d1c            // $2D05  F0 15
        dey                  // $2D07  88
        beq $2d1f            // $2D08  F0 15
        dey                  // $2D0A  88
        beq $2d22            // $2D0B  F0 15
        dey                  // $2D0D  88
        beq $2d25            // $2D0E  F0 15
        and #$07             // $2D10  29 07
        ora #$10             // $2D12  09 10
        bcs $2d28            // $2D14  B0 12
        jmp $2c7c            // $2D16  4C 7C 2C
        jmp $2d8d            // $2D19  4C 8D 2D
        jmp $2d98            // $2D1C  4C 98 2D
        jmp $2db2            // $2D1F  4C B2 2D
        jmp $2dcc            // $2D22  4C CC 2D
        jmp $2e04            // $2D25  4C 04 2E
        jmp $2c3b            // $2D28  4C 3B 2C
        bcs $2d49            // $2D2B  B0 1C
        jsr $2d33            // $2D2D  20 33 2D
        jmp $2d42            // $2D30  4C 42 2D
        php                  // $2D33  08
        cpx #$03             // $2D34  E0 03
        bpl $2d3d            // $2D36  10 05
        plp                  // $2D38  28
        ldy $0a9f            // $2D39  AC 9F 0A
        rts                  // $2D3C  60
        plp                  // $2D3D  28
        ldy $0aa0            // $2D3E  AC A0 0A
        rts                  // $2D41  60
        iny                  // $2D42  C8
        tya                  // $2D43  98
        and #$0f             // $2D44  29 0F
        bne $2d52            // $2D46  D0 0A
        rts                  // $2D48  60
        jsr $2d33            // $2D49  20 33 2D
        tya                  // $2D4C  98
        and #$0f             // $2D4D  29 0F
        beq $2d60            // $2D4F  F0 0F
        dey                  // $2D51  88
        php                  // $2D52  08
        cpx #$03             // $2D53  E0 03
        bpl $2d5c            // $2D55  10 05
        plp                  // $2D57  28
        sty $0a9f            // $2D58  8C 9F 0A
        rts                  // $2D5B  60
        plp                  // $2D5C  28
        sty $0aa0            // $2D5D  8C A0 0A
        rts                  // $2D60  60
        lda $0ca4,x          // $2D61  BD A4 0C
        eor #$ff             // $2D64  49 FF
        php                  // $2D66  08
        cpx #$03             // $2D67  E0 03
        bpl $2d72            // $2D69  10 07
        plp                  // $2D6B  28
        and $0a9d            // $2D6C  2D 9D 0A
        jmp $2d76            // $2D6F  4C 76 2D
        plp                  // $2D72  28
        and $0a9e            // $2D73  2D 9E 0A
        bcc $2d7b            // $2D76  90 03
        ora $0ca4,x          // $2D78  1D A4 0C
        jsr $34c8            // $2D7B  20 C8 34
        rts                  // $2D7E  60
        jmp $2e20            // $2D7F  4C 20 2E
        lda $0a87,x          // $2D82  BD 87 0A
        and #$fb             // $2D85  29 FB
        bcc $2d7f            // $2D87  90 F6
        ora #$04             // $2D89  09 04
        bcs $2d7f            // $2D8B  B0 F2
        lda $0a87,x          // $2D8D  BD 87 0A
        and #$fd             // $2D90  29 FD
        bcc $2d7f            // $2D92  90 EB
        ora #$02             // $2D94  09 02
        bcs $2d7f            // $2D96  B0 E7
        php                  // $2D98  08
        cpx #$03             // $2D99  E0 03
        bpl $2da4            // $2D9B  10 07
        plp                  // $2D9D  28
        lda $0a9d            // $2D9E  AD 9D 0A
        jmp $2da8            // $2DA1  4C A8 2D
        plp                  // $2DA4  28
        lda $0a9e            // $2DA5  AD 9E 0A
        and #$f7             // $2DA8  29 F7
        bcc $2dae            // $2DAA  90 02
        ora #$08             // $2DAC  09 08
        jsr $34c8            // $2DAE  20 C8 34
        rts                  // $2DB1  60
        php                  // $2DB2  08
        cpx #$03             // $2DB3  E0 03
        bpl $2dbe            // $2DB5  10 07
        plp                  // $2DB7  28
        lda $0a9f            // $2DB8  AD 9F 0A
        jmp $2dc2            // $2DBB  4C C2 2D
        plp                  // $2DBE  28
        lda $0aa0            // $2DBF  AD A0 0A
        and #$7f             // $2DC2  29 7F
        bcc $2dc8            // $2DC4  90 02
        ora #$80             // $2DC6  09 80
        jsr $34e6            // $2DC8  20 E6 34
        rts                  // $2DCB  60
        tya                  // $2DCC  98
        php                  // $2DCD  08
        cpx #$03             // $2DCE  E0 03
        bpl $2ddc            // $2DD0  10 0A
        plp                  // $2DD2  28
        sta $0c11            // $2DD3  8D 11 0C
        sta $0bcd            // $2DD6  8D CD 0B
        jmp $2de3            // $2DD9  4C E3 2D
        plp                  // $2DDC  28
        sta $0c12            // $2DDD  8D 12 0C
        sta $0bd0            // $2DE0  8D D0 0B
        iny                  // $2DE3  C8
        php                  // $2DE4  08
        cpx #$03             // $2DE5  E0 03
        bpl $2df0            // $2DE7  10 07
        plp                  // $2DE9  28
        sty $0c13            // $2DEA  8C 13 0C
        jmp $2df4            // $2DED  4C F4 2D
        plp                  // $2DF0  28
        sty $0c14            // $2DF1  8C 14 0C
        rol a                // $2DF4  2A
        php                  // $2DF5  08
        cpx #$03             // $2DF6  E0 03
        bpl $2dff            // $2DF8  10 05
        plp                  // $2DFA  28
        sta $0be5            // $2DFB  8D E5 0B
        rts                  // $2DFE  60
        plp                  // $2DFF  28
        sta $0be6            // $2E00  8D E6 0B
        rts                  // $2E03  60
        tya                  // $2E04  98
        rol a                // $2E05  2A
        sta $0b13,x          // $2E06  9D 13 0B
        rts                  // $2E09  60
        lsr a                // $2E0A  4A
        bcs $2e34            // $2E0B  B0 27
        lsr a                // $2E0D  4A
        bcs $2e24            // $2E0E  B0 14
        bne $2e14            // $2E10  D0 02
        lda #$08             // $2E12  A9 08
        asl a                // $2E14  0A
        asl a                // $2E15  0A
        asl a                // $2E16  0A
        asl a                // $2E17  0A
        eor $0a87,x          // $2E18  5D 87 0A
        and #$f0             // $2E1B  29 F0
        eor $0a87,x          // $2E1D  5D 87 0A
        sta $0a87,x          // $2E20  9D 87 0A
        rts                  // $2E23  60
        asl a                // $2E24  0A
        asl a                // $2E25  0A
        asl a                // $2E26  0A
        asl a                // $2E27  0A
        jsr $34d7            // $2E28  20 D7 34
        and #$70             // $2E2B  29 70
        jsr $34d7            // $2E2D  20 D7 34
        jsr $34e6            // $2E30  20 E6 34
        rts                  // $2E33  60
        lsr a                // $2E34  4A
        bcc $2e3b            // $2E35  90 04
        sta $0bd3,x          // $2E37  9D D3 0B
        rts                  // $2E3A  60
        tay                  // $2E3B  A8
        beq $2e6c            // $2E3C  F0 2E
        dey                  // $2E3E  88
        beq $2e8f            // $2E3F  F0 4E
        dey                  // $2E41  88
        beq $2ebe            // $2E42  F0 7A
        and #$03             // $2E44  29 03
        sta $0bd9,x          // $2E46  9D D9 0B
        lda #$00             // $2E49  A9 00
        sta $0bed,x          // $2E4B  9D ED 0B
        sta $0bf3,x          // $2E4E  9D F3 0B
        sta $0bf9,x          // $2E51  9D F9 0B
        sta $0bff,x          // $2E54  9D FF 0B
        php                  // $2E57  08
        cpx #$03             // $2E58  E0 03
        bpl $2e64            // $2E5A  10 08
        plp                  // $2E5C  28
        sta $0c05            // $2E5D  8D 05 0C
        sta $0c0b            // $2E60  8D 0B 0C
        rts                  // $2E63  60
        plp                  // $2E64  28
        sta $0c08            // $2E65  8D 08 0C
        sta $0c0e            // $2E68  8D 0E 0C
        rts                  // $2E6B  60
        lda $0bc1,x          // $2E6C  BD C1 0B
        beq $2e76            // $2E6F  F0 05
        dec $0bc1,x          // $2E71  DE C1 0B
        beq $2e88            // $2E74  F0 12
        lda $0ab9,x          // $2E76  BD B9 0A
        cmp $0baf,x          // $2E79  DD AF 0B
        bne $2e89            // $2E7C  D0 0B
        lda $0bb5,x          // $2E7E  BD B5 0B
        sta $fd              // $2E81  85 FD
        lda $0bbb,x          // $2E83  BD BB 0B
        sta $fe              // $2E86  85 FE
        rts                  // $2E88  60
        lda #$38             // $2E89  A9 38
        jsr $347d            // $2E8B  20 7D 34
        rts                  // $2E8E  60
        lda $0bc7,x          // $2E8F  BD C7 0B
        cmp $0cf1,x          // $2E92  DD F1 0C
        beq $2eb8            // $2E95  F0 21
        dec $0bc7,x          // $2E97  DE C7 0B
        tay                  // $2E9A  A8
        dey                  // $2E9B  88
        php                  // $2E9C  08
        cpx #$03             // $2E9D  E0 03
        bpl $2eb5            // $2E9F  10 14
        plp                  // $2EA1  28
        lda $0c24,y          // $2EA2  B9 24 0C
        beq $2eb4            // $2EA5  F0 0D
        sta $fe              // $2EA7  85 FE
        lda $0c15,y          // $2EA9  B9 15 0C
        sta $fd              // $2EAC  85 FD
        lda $0c63,y          // $2EAE  B9 63 0C
        sta $0ab9,x          // $2EB1  9D B9 0A
        rts                  // $2EB4  60
        jmp $3544            // $2EB5  4C 44 35
        lda #$20             // $2EB8  A9 20
        jsr $347d            // $2EBA  20 7D 34
        rts                  // $2EBD  60
        jsr $346e            // $2EBE  20 6E 34
        eor $0ca4,x          // $2EC1  5D A4 0C
        jsr $347d            // $2EC4  20 7D 34
        lda #$01             // $2EC7  A9 01
        sta $0ab3,x          // $2EC9  9D B3 0A
        rts                  // $2ECC  60
        lda $0caa,x          // $2ECD  BD AA 0C
        sta $fb              // $2ED0  85 FB
        sta $03              // $2ED2  85 03
        lda $07ee,x          // $2ED4  BD EE 07
        cmp #$4d             // $2ED7  C9 4D
        bne $2ee5            // $2ED9  D0 0A
        lda $0a87,x          // $2EDB  BD 87 0A
        ldy #$04             // $2EDE  A0 04
        sta ($fb),y          // $2EE0  91 FB
        sta ($03),y          // $2EE2  91 03
        rts                  // $2EE4  60
        lda $0a87,x          // $2EE5  BD 87 0A
        clc                  // $2EE8  18
        lsr a                // $2EE9  4A
        bcs $2f22            // $2EEA  B0 36
        lda $0a87,x          // $2EEC  BD 87 0A
        ldy #$04             // $2EEF  A0 04
        sta ($fb),y          // $2EF1  91 FB
        sta ($03),y          // $2EF3  91 03
        lda $0d37,x          // $2EF5  BD 37 0D
        cmp #$80             // $2EF8  C9 80
        beq $2f44            // $2EFA  F0 48
        rts                  // $2EFC  60
        lda #$00             // $2EFD  A9 00
        sta $0d37,x          // $2EFF  9D 37 0D
        lda $0d34,x          // $2F02  BD 34 0D
        cmp $0334            // $2F05  CD 34 03
        beq $2f16            // $2F08  F0 0C
        lda $0334            // $2F0A  AD 34 03
        sta $0d34,x          // $2F0D  9D 34 0D
        lda #$d4             // $2F10  A9 D4
        sta $0d3a,x          // $2F12  9D 3A 0D
        rts                  // $2F15  60
        lda #$d4             // $2F16  A9 D4
        sta $0d34,x          // $2F18  9D 34 0D
        lda $0334            // $2F1B  AD 34 03
        sta $0d3a,x          // $2F1E  9D 3A 0D
        rts                  // $2F21  60
        ldy $fb              // $2F22  A4 FB
        sty $05              // $2F24  84 05
        lda $0d34,x          // $2F26  BD 34 0D
        sta $06              // $2F29  85 06
        lda $0a87,x          // $2F2B  BD 87 0A
        ldy #$04             // $2F2E  A0 04
        sta ($05),y          // $2F30  91 05
        lda $0d3a,x          // $2F32  BD 3A 0D
        sta $06              // $2F35  85 06
        lda $0a87,x          // $2F37  BD 87 0A
        lsr a                // $2F3A  4A
        asl a                // $2F3B  0A
        sta ($05),y          // $2F3C  91 05
        lda #$80             // $2F3E  A9 80
        sta $0d37,x          // $2F40  9D 37 0D
        rts                  // $2F43  60
        lda $0d3d,x          // $2F44  BD 3D 0D
        tay                  // $2F47  A8
        dey                  // $2F48  88
        cpy #$00             // $2F49  C0 00
        beq $2f5c            // $2F4B  F0 0F
        cpy #$ff             // $2F4D  C0 FF
        bne $2f52            // $2F4F  D0 01
        iny                  // $2F51  C8
        tya                  // $2F52  98
        sta $0d3d,x          // $2F53  9D 3D 0D
        lda #$00             // $2F56  A9 00
        sta $0d37,x          // $2F58  9D 37 0D
        rts                  // $2F5B  60
        lda $07f2,x          // $2F5C  BD F2 07
        sta $0d3d,x          // $2F5F  9D 3D 0D
        jmp $2efd            // $2F62  4C FD 2E
        lda $02              // $2F65  A5 02
        cmp #$63             // $2F67  C9 63
        bne $2f6e            // $2F69  D0 03
        jmp $3173            // $2F6B  4C 73 31
        cmp #$7b             // $2F6E  C9 7B
        bne $2f7c            // $2F70  D0 0A
        lda $07ee,x          // $2F72  BD EE 07
        cmp #$4d             // $2F75  C9 4D
        beq $2f7c            // $2F77  F0 03
        jmp $3002            // $2F79  4C 02 30
        lda $0a87,x          // $2F7C  BD 87 0A
        clc                  // $2F7F  18
        lsr a                // $2F80  4A
        bcs $2f86            // $2F81  B0 03
        jmp $2fc4            // $2F83  4C C4 2F
        clc                  // $2F86  18
        lda $0d40,x          // $2F87  BD 40 0D
        bne $2f8f            // $2F8A  D0 03
        jmp $2fc3            // $2F8C  4C C3 2F
        tay                  // $2F8F  A8
        lda $0d43,x          // $2F90  BD 43 0D
        beq $2f98            // $2F93  F0 03
        dey                  // $2F95  88
        dey                  // $2F96  88
        dey                  // $2F97  88
        lda #$01             // $2F98  A9 01
        sta $0d43,x          // $2F9A  9D 43 0D
        tya                  // $2F9D  98
        sta $0d40,x          // $2F9E  9D 40 0D
        cpx #$02             // $2FA1  E0 02
        bne $2fae            // $2FA3  D0 09
        lda #$3c             // $2FA5  A9 3C
        sta $3f82,y          // $2FA7  99 82 3F
        sta $3f42,y          // $2FAA  99 42 3F
        rts                  // $2FAD  60
        cpx #$01             // $2FAE  E0 01
        bne $2fbb            // $2FB0  D0 09
        lda #$28             // $2FB2  A9 28
        sta $3f81,y          // $2FB4  99 81 3F
        sta $3f41,y          // $2FB7  99 41 3F
        rts                  // $2FBA  60
        lda #$14             // $2FBB  A9 14
        sta $3f80,y          // $2FBD  99 80 3F
        sta $3f40,y          // $2FC0  99 40 3F
        rts                  // $2FC3  60
        lda $0d40,x          // $2FC4  BD 40 0D
        cmp #$2d             // $2FC7  C9 2D
        beq $2fc3            // $2FC9  F0 F8
        tay                  // $2FCB  A8
        lda $0d43,x          // $2FCC  BD 43 0D
        cmp #$01             // $2FCF  C9 01
        beq $2fd6            // $2FD1  F0 03
        iny                  // $2FD3  C8
        iny                  // $2FD4  C8
        iny                  // $2FD5  C8
        lda #$00             // $2FD6  A9 00
        sta $0d43,x          // $2FD8  9D 43 0D
        tya                  // $2FDB  98
        sta $0d40,x          // $2FDC  9D 40 0D
        cpx #$02             // $2FDF  E0 02
        bne $2fec            // $2FE1  D0 09
        lda #$00             // $2FE3  A9 00
        sta $3f82,y          // $2FE5  99 82 3F
        sta $3f42,y          // $2FE8  99 42 3F
        rts                  // $2FEB  60
        cpx #$01             // $2FEC  E0 01
        bne $2ff9            // $2FEE  D0 09
        lda #$00             // $2FF0  A9 00
        sta $3f81,y          // $2FF2  99 81 3F
        sta $3f41,y          // $2FF5  99 41 3F
        rts                  // $2FF8  60
        lda #$00             // $2FF9  A9 00
        sta $3f80,y          // $2FFB  99 80 3F
        sta $3f40,y          // $2FFE  99 40 3F
        rts                  // $3001  60
        lda $0a87,x          // $3002  BD 87 0A
        clc                  // $3005  18
        lsr a                // $3006  4A
        bcs $300c            // $3007  B0 03
        jmp $310f            // $3009  4C 0F 31
        clc                  // $300C  18
        lda $0d34,x          // $300D  BD 34 0D
        cmp #$d4             // $3010  C9 D4
        beq $3017            // $3012  F0 03
        jmp $3093            // $3014  4C 93 30
        lda $0d46,x          // $3017  BD 46 0D
        bne $3052            // $301A  D0 36
        lda $0d49,x          // $301C  BD 49 0D
        cmp #$2d             // $301F  C9 2D
        bne $3024            // $3021  D0 01
        rts                  // $3023  60
        tay                  // $3024  A8
        lda $0d4f,x          // $3025  BD 4F 0D
        cmp #$01             // $3028  C9 01
        beq $302f            // $302A  F0 03
        iny                  // $302C  C8
        iny                  // $302D  C8
        iny                  // $302E  C8
        lda #$00             // $302F  A9 00
        sta $0d4f,x          // $3031  9D 4F 0D
        tya                  // $3034  98
        sta $0d49,x          // $3035  9D 49 0D
        cpx #$02             // $3038  E0 02
        bne $3042            // $303A  D0 06
        lda #$00             // $303C  A9 00
        sta $3f42,y          // $303E  99 42 3F
        rts                  // $3041  60
        cpx #$01             // $3042  E0 01
        bne $304c            // $3044  D0 06
        lda #$00             // $3046  A9 00
        sta $3f41,y          // $3048  99 41 3F
        rts                  // $304B  60
        lda #$00             // $304C  A9 00
        sta $3f40,y          // $304E  99 40 3F
        rts                  // $3051  60
        tay                  // $3052  A8
        lda $0d4c,x          // $3053  BD 4C 0D
        beq $305b            // $3056  F0 03
        dey                  // $3058  88
        dey                  // $3059  88
        dey                  // $305A  88
        lda #$01             // $305B  A9 01
        sta $0d4c,x          // $305D  9D 4C 0D
        tya                  // $3060  98
        sta $0d46,x          // $3061  9D 46 0D
        cpx #$02             // $3064  E0 02
        bne $3074            // $3066  D0 0C
        lda #$3c             // $3068  A9 3C
        sta $3f82,y          // $306A  99 82 3F
        lda $02              // $306D  A5 02
        cmp #$63             // $306F  C9 63
        bne $3090            // $3071  D0 1D
        rts                  // $3073  60
        cpx #$01             // $3074  E0 01
        bne $3084            // $3076  D0 0C
        lda #$28             // $3078  A9 28
        sta $3f81,y          // $307A  99 81 3F
        lda $02              // $307D  A5 02
        cmp #$63             // $307F  C9 63
        bne $3090            // $3081  D0 0D
        rts                  // $3083  60
        lda #$14             // $3084  A9 14
        sta $3f80,y          // $3086  99 80 3F
        lda $02              // $3089  A5 02
        cmp #$63             // $308B  C9 63
        bne $3090            // $308D  D0 01
        rts                  // $308F  60
        jmp $301c            // $3090  4C 1C 30
        lda $0d49,x          // $3093  BD 49 0D
        bne $30ce            // $3096  D0 36
        lda $0d46,x          // $3098  BD 46 0D
        cmp #$2d             // $309B  C9 2D
        bne $30a0            // $309D  D0 01
        rts                  // $309F  60
        tay                  // $30A0  A8
        lda $0d4c,x          // $30A1  BD 4C 0D
        cmp #$01             // $30A4  C9 01
        beq $30ab            // $30A6  F0 03
        iny                  // $30A8  C8
        iny                  // $30A9  C8
        iny                  // $30AA  C8
        lda #$00             // $30AB  A9 00
        sta $0d4c,x          // $30AD  9D 4C 0D
        tya                  // $30B0  98
        sta $0d46,x          // $30B1  9D 46 0D
        cpx #$02             // $30B4  E0 02
        bne $30be            // $30B6  D0 06
        lda #$00             // $30B8  A9 00
        sta $3f82,y          // $30BA  99 82 3F
        rts                  // $30BD  60
        cpx #$01             // $30BE  E0 01
        bne $30c8            // $30C0  D0 06
        lda #$00             // $30C2  A9 00
        sta $3f81,y          // $30C4  99 81 3F
        rts                  // $30C7  60
        lda #$00             // $30C8  A9 00
        sta $3f80,y          // $30CA  99 80 3F
        rts                  // $30CD  60
        tay                  // $30CE  A8
        lda $0d4f,x          // $30CF  BD 4F 0D
        beq $30d7            // $30D2  F0 03
        dey                  // $30D4  88
        dey                  // $30D5  88
        dey                  // $30D6  88
        lda #$01             // $30D7  A9 01
        sta $0d4f,x          // $30D9  9D 4F 0D
        tya                  // $30DC  98
        sta $0d49,x          // $30DD  9D 49 0D
        cpx #$02             // $30E0  E0 02
        bne $30f0            // $30E2  D0 0C
        lda #$3c             // $30E4  A9 3C
        sta $3f42,y          // $30E6  99 42 3F
        lda $02              // $30E9  A5 02
        cmp #$63             // $30EB  C9 63
        bne $310c            // $30ED  D0 1D
        rts                  // $30EF  60
        cpx #$01             // $30F0  E0 01
        bne $3100            // $30F2  D0 0C
        lda #$28             // $30F4  A9 28
        sta $3f41,y          // $30F6  99 41 3F
        lda $02              // $30F9  A5 02
        cmp #$63             // $30FB  C9 63
        bne $310c            // $30FD  D0 0D
        rts                  // $30FF  60
        lda #$14             // $3100  A9 14
        sta $3f40,y          // $3102  99 40 3F
        lda $02              // $3105  A5 02
        cmp #$63             // $3107  C9 63
        bne $310c            // $3109  D0 01
        rts                  // $310B  60
        jmp $3098            // $310C  4C 98 30
        jsr $301c            // $310F  20 1C 30
        jsr $3098            // $3112  20 98 30
        rts                  // $3115  60
        lda #$01             // $3116  A9 01
        sta $d019            // $3118  8D 19 D0  VIC irqflag
        lda $d012            // $311B  AD 12 D0  VIC raster
        bpl $3141            // $311E  10 21
        lda #$26             // $3120  A9 26
        sta $d012            // $3122  8D 12 D0  VIC raster
        lda #$c7             // $3125  A9 C7
        sta $dd00            // $3127  8D 00 DD  CIA2 PA vicbank
        lda #$17             // $312A  A9 17
        sta $d018            // $312C  8D 18 D0  VIC ptrs
        lda #$1b             // $312F  A9 1B
        sta $d011            // $3131  8D 11 D0  VIC ctrl1
        lda #$c8             // $3134  A9 C8
        sta $d016            // $3136  8D 16 D0  VIC ctrl2
        lda #$00             // $3139  A9 00
        sta $d021            // $313B  8D 21 D0  background
        jmp $3161            // $313E  4C 61 31
        lda #$e9             // $3141  A9 E9
        sta $d012            // $3143  8D 12 D0  VIC raster
        lda $0d52            // $3146  AD 52 0D
        sta $d021            // $3149  8D 21 D0  background
        lda #$c6             // $314C  A9 C6
        sta $dd00            // $314E  8D 00 DD  CIA2 PA vicbank
        lda #$78             // $3151  A9 78
        sta $d018            // $3153  8D 18 D0  VIC ptrs
        lda #$3b             // $3156  A9 3B
        sta $d011            // $3158  8D 11 D0  VIC ctrl1
        lda $533e            // $315B  AD 3E 53
        sta $d016            // $315E  8D 16 D0  VIC ctrl2
        lda $0988            // $3161  AD 88 09
        bne $3170            // $3164  D0 0A
        lda $dc0d            // $3166  AD 0D DC  CIA1 icr
        and #$01             // $3169  29 01
        beq $3170            // $316B  F0 03
        jmp $ea31            // $316D  4C 31 EA
        jmp $febc            // $3170  4C BC FE
        lda $0984            // $3173  AD 84 09
        beq $3180            // $3176  F0 08
        lda $171b            // $3178  AD 1B 17
        cmp #$80             // $317B  C9 80
        beq $3180            // $317D  F0 01
        rts                  // $317F  60
        lda $0a87,x          // $3180  BD 87 0A
        clc                  // $3183  18
        lsr a                // $3184  4A
        bcs $318d            // $3185  B0 06
        jsr $3098            // $3187  20 98 30
        jmp $3195            // $318A  4C 95 31
        lda $0d46,x          // $318D  BD 46 0D
        beq $3195            // $3190  F0 03
        jsr $3052            // $3192  20 52 30
        lda $0a8a,x          // $3195  BD 8A 0A
        clc                  // $3198  18
        lsr a                // $3199  4A
        bcs $31a0            // $319A  B0 04
        jsr $301c            // $319C  20 1C 30
        rts                  // $319F  60
        lda $0d49,x          // $31A0  BD 49 0D
        beq $31a8            // $31A3  F0 03
        jsr $30ce            // $31A5  20 CE 30
        rts                  // $31A8  60
        lda #$08             // $31A9  A9 08
        sta $0a3c            // $31AB  8D 3C 0A
        rts                  // $31AE  60
        lda $0a3c            // $31AF  AD 3C 0A
        bmi $31a9            // $31B2  30 F5
        ora #$80             // $31B4  09 80
        tay                  // $31B6  A8
        and #$07             // $31B7  29 07
        beq $31ae            // $31B9  F0 F3
        cld                  // $31BB  D8
        sty $0a3c            // $31BC  8C 3C 0A
        lda $0d22            // $31BF  AD 22 0D
        sta $fb              // $31C2  85 FB
        sta $0c8b            // $31C4  8D 8B 0C
        lda $0d23            // $31C7  AD 23 0D
        sta $fc              // $31CA  85 FC
        sta $0c8d            // $31CC  8D 8D 0C
        lda $0d24            // $31CF  AD 24 0D
        sta $fd              // $31D2  85 FD
        sta $0c8f            // $31D4  8D 8F 0C
        lda $0d25            // $31D7  AD 25 0D
        sta $fe              // $31DA  85 FE
        sta $0c91            // $31DC  8D 91 0C
        lda $0d26            // $31DF  AD 26 0D
        sta $ff              // $31E2  85 FF
        sta $0c93            // $31E4  8D 93 0C
        lda $0a9a            // $31E7  AD 9A 0A
        clc                  // $31EA  18
        adc $0c08            // $31EB  6D 08 0C
        pha                  // $31EE  48
        and #$07             // $31EF  29 07
        tay                  // $31F1  A8
        lda $0c0e            // $31F2  AD 0E 0C
        adc #$00             // $31F5  69 00
        sta $ff              // $31F7  85 FF
        pla                  // $31F9  68
        lsr $ff              // $31FA  46 FF
        ror a                // $31FC  6A
        lsr $ff              // $31FD  46 FF
        ror a                // $31FF  6A
        lsr $ff              // $3200  46 FF
        ror a                // $3202  6A
        clc                  // $3203  18
        adc $0a9c            // $3204  6D 9C 0A
        sty $d415            // $3207  8C 15 D4
        sta $d416            // $320A  8D 16 D4
        lda $0a9e            // $320D  AD 9E 0A
        sta $d417            // $3210  8D 17 D4
        lda $0aa0            // $3213  AD A0 0A
        sta $d418            // $3216  8D 18 D4  SID vol
        lda $0337            // $3219  AD 37 03
        sta $fc              // $321C  85 FC
        ldx #$03             // $321E  A2 03
        lda $0a3c            // $3220  AD 3C 0A
        and $0ca4,x          // $3223  3D A4 0C
        beq $3293            // $3226  F0 6B
        lda $0caa,x          // $3228  BD AA 0C
        sta $fb              // $322B  85 FB
        lda $0a6f,x          // $322D  BD 6F 0A
        clc                  // $3230  18
        adc $0af5,x          // $3231  7D F5 0A
        tay                  // $3234  A8
        lda $0a75,x          // $3235  BD 75 0A
        adc $0afb,x          // $3238  7D FB 0A
        pha                  // $323B  48
        tya                  // $323C  98
        clc                  // $323D  18
        adc $0bed,x          // $323E  7D ED 0B
        sta $0d53,x          // $3241  9D 53 0D
        pla                  // $3244  68
        adc $0bf3,x          // $3245  7D F3 0B
        sta $0d59,x          // $3248  9D 59 0D
        lda $0a7b,x          // $324B  BD 7B 0A
        clc                  // $324E  18
        adc $0b25,x          // $324F  7D 25 0B
        sta $ff              // $3252  85 FF
        lda $0a81,x          // $3254  BD 81 0A
        adc $0b2b,x          // $3257  7D 2B 0B
        pha                  // $325A  48
        lda $ff              // $325B  A5 FF
        clc                  // $325D  18
        adc $0bf9,x          // $325E  7D F9 0B
        sta $09ab            // $3261  8D AB 09
        pla                  // $3264  68
        adc $0bff,x          // $3265  7D FF 0B
        sta $09ac            // $3268  8D AC 09
        lda $0d53,x          // $326B  BD 53 0D
        ldy #$00             // $326E  A0 00
        sta ($fb),y          // $3270  91 FB
        lda $0d59,x          // $3272  BD 59 0D
        iny                  // $3275  C8
        sta ($fb),y          // $3276  91 FB
        lda $09ab            // $3278  AD AB 09
        iny                  // $327B  C8
        sta ($fb),y          // $327C  91 FB
        lda $09ac            // $327E  AD AC 09
        iny                  // $3281  C8
        sta ($fb),y          // $3282  91 FB
        ldy #$03             // $3284  A0 03
        lda $0a8d,x          // $3286  BD 8D 0A
        iny                  // $3289  C8
        iny                  // $328A  C8
        sta ($fb),y          // $328B  91 FB
        lda $0a93,x          // $328D  BD 93 0A
        iny                  // $3290  C8
        sta ($fb),y          // $3291  91 FB
        inx                  // $3293  E8
        cpx #$06             // $3294  E0 06
        bne $3220            // $3296  D0 88
        ldy $0a8a            // $3298  AC 8A 0A
        ldx $0a8b            // $329B  AE 8B 0A
        lda $0a8c            // $329E  AD 8C 0A
        sty $d404            // $32A1  8C 04 D4
        stx $d40b            // $32A4  8E 0B D4
        sta $d412            // $32A7  8D 12 D4
        lda $d41b            // $32AA  AD 1B D4
        sta $0bd1            // $32AD  8D D1 0B
        lda $d41c            // $32B0  AD 1C D4
        sta $0bd2            // $32B3  8D D2 0B
        ldx #$03             // $32B6  A2 03
        lda $0a3c            // $32B8  AD 3C 0A
        and $0ca4,x          // $32BB  3D A4 0C
        beq $32dc            // $32BE  F0 1C
        stx $0ab2            // $32C0  8E B2 0A
        ldy $0d60            // $32C3  AC 60 0D
        sty $0cb8            // $32C6  8C B8 0C
        jsr $25fa            // $32C9  20 FA 25
        ldy $0cb8            // $32CC  AC B8 0C
        sty $0d60            // $32CF  8C 60 0D
        lda $0a3c            // $32D2  AD 3C 0A
        and #$78             // $32D5  29 78
        beq $32dc            // $32D7  F0 03
        jmp $33bb            // $32D9  4C BB 33
        inx                  // $32DC  E8
        cpx #$06             // $32DD  E0 06
        bne $32b8            // $32DF  D0 D7
        lda $0be6            // $32E1  AD E6 0B
        bne $3338            // $32E4  D0 52
        lda $0be8            // $32E6  AD E8 0B
        ora $0bea            // $32E9  0D EA 0B
        beq $3366            // $32EC  F0 78
        lda $0c12            // $32EE  AD 12 0C
        bne $331b            // $32F1  D0 28
        lda $0be8            // $32F3  AD E8 0B
        beq $3320            // $32F6  F0 28
        clc                  // $32F8  18
        adc $0bd0            // $32F9  6D D0 0B
        bcs $3305            // $32FC  B0 07
        cmp $0bec            // $32FE  CD EC 0B
        bcc $3363            // $3301  90 60
        beq $3363            // $3303  F0 5E
        lda #$00             // $3305  A9 00
        sta $0c12            // $3307  8D 12 0C
        lda $0bea            // $330A  AD EA 0B
        beq $3363            // $330D  F0 54
        inc $0c12            // $330F  EE 12 0C
        lda $0bd0            // $3312  AD D0 0B
        sbc $0bea            // $3315  ED EA 0B
        jmp $3363            // $3318  4C 63 33
        lda $0bea            // $331B  AD EA 0B
        beq $32f3            // $331E  F0 D3
        lda $0bd0            // $3320  AD D0 0B
        sec                  // $3323  38
        sbc $0bea            // $3324  ED EA 0B
        bcs $3363            // $3327  B0 3A
        lda #$00             // $3329  A9 00
        sta $0c12            // $332B  8D 12 0C
        lda $0be8            // $332E  AD E8 0B
        bne $3363            // $3331  D0 30
        inc $0c12            // $3333  EE 12 0C
        bne $3360            // $3336  D0 28
        dec $0c14            // $3338  CE 14 0C
        bne $3366            // $333B  D0 29
        lda $0c12            // $333D  AD 12 0C
        bne $3353            // $3340  D0 11
        inc $0c12            // $3342  EE 12 0C
        lda $0bea            // $3345  AD EA 0B
        bne $334c            // $3348  D0 02
        lda #$20             // $334A  A9 20
        sta $0c14            // $334C  8D 14 0C
        lda #$00             // $334F  A9 00
        beq $3363            // $3351  F0 10
        dec $0c12            // $3353  CE 12 0C
        lda $0be8            // $3356  AD E8 0B
        bne $335d            // $3359  D0 02
        lda #$20             // $335B  A9 20
        sta $0c14            // $335D  8D 14 0C
        lda $0bec            // $3360  AD EC 0B
        sta $0bd0            // $3363  8D D0 0B
        ldx #$03             // $3366  A2 03
        lda $0bd9,x          // $3368  BD D9 0B
        beq $33b1            // $336B  F0 44
        lda #$00             // $336D  A9 00
        sta $ff              // $336F  85 FF
        ldy $0bd3,x          // $3371  BC D3 0B
        lda $0bd0,y          // $3374  B9 D0 0B
        ldy $0bdf,x          // $3377  BC DF 0B
        beq $338a            // $337A  F0 0E
        bmi $3386            // $337C  30 08
        asl a                // $337E  0A
        rol $ff              // $337F  26 FF
        dey                  // $3381  88
        bne $337e            // $3382  D0 FA
        beq $338a            // $3384  F0 04
        lsr a                // $3386  4A
        iny                  // $3387  C8
        bne $3386            // $3388  D0 FC
        ldy $0bd9,x          // $338A  BC D9 0B
        dey                  // $338D  88
        bne $339b            // $338E  D0 0B
        sta $0bed,x          // $3390  9D ED 0B
        lda $ff              // $3393  A5 FF
        sta $0bf3,x          // $3395  9D F3 0B
        jmp $33b1            // $3398  4C B1 33
        dey                  // $339B  88
        bne $33a9            // $339C  D0 0B
        sta $0bf9,x          // $339E  9D F9 0B
        lda $ff              // $33A1  A5 FF
        sta $0bff,x          // $33A3  9D FF 0B
        jmp $33b1            // $33A6  4C B1 33
        sta $0c08            // $33A9  8D 08 0C
        lda $ff              // $33AC  A5 FF
        sta $0c0e            // $33AE  8D 0E 0C
        inx                  // $33B1  E8
        cpx #$06             // $33B2  E0 06
        bne $3368            // $33B4  D0 B2
        lda $0a3c            // $33B6  AD 3C 0A
        and #$7f             // $33B9  29 7F
        sta $0a3c            // $33BB  8D 3C 0A
        lda $0c8b            // $33BE  AD 8B 0C
        sta $0d22            // $33C1  8D 22 0D
        lda $0c8d            // $33C4  AD 8D 0C
        sta $0d23            // $33C7  8D 23 0D
        lda $0c8f            // $33CA  AD 8F 0C
        sta $0d24            // $33CD  8D 24 0D
        lda $0c91            // $33D0  AD 91 0C
        sta $0d25            // $33D3  8D 25 0D
        lda $0c93            // $33D6  AD 93 0C
        sta $0d26            // $33D9  8D 26 0D
        rts                  // $33DC  60
        lda #$80             // $33DD  A9 80
        sta $0988            // $33DF  8D 88 09
        lda $02              // $33E2  A5 02
        cmp #$63             // $33E4  C9 63
        bne $33ff            // $33E6  D0 17
        jsr $236e            // $33E8  20 6E 23
        ldy $09aa            // $33EB  AC AA 09
        cpy #$00             // $33EE  C0 00
        beq $33f9            // $33F0  F0 07
        dey                  // $33F2  88
        sty $09aa            // $33F3  8C AA 09
        jmp $3402            // $33F6  4C 02 34
        jsr $31af            // $33F9  20 AF 31
        jmp $3402            // $33FC  4C 02 34
        jsr $236e            // $33FF  20 6E 23
        ldx #$02             // $3402  A2 02
        jsr $2f65            // $3404  20 65 2F
        dex                  // $3407  CA
        bpl $3404            // $3408  10 FA
        lda #$00             // $340A  A9 00
        sta $0988            // $340C  8D 88 09
        lda $09ad            // $340F  AD AD 09
        cmp #$02             // $3412  C9 02
        bne $3419            // $3414  D0 03
        jsr $b806            // $3416  20 06 B8
        jmp ($0c98)          // $3419  6C 98 0C
        stx $61              // $341C  86 61
        sty $62              // $341E  84 62
        lda $61              // $3420  A5 61
        clc                  // $3422  18
        adc #$06             // $3423  69 06
        sta $63              // $3425  85 63
        lda #$00             // $3427  A9 00
        ldx #$03             // $3429  A2 03
        tay                  // $342B  A8
        adc $62              // $342C  65 62
        sta $64              // $342E  85 64
        sta $0ba9,x          // $3430  9D A9 0B
        sta $0bbb,x          // $3433  9D BB 0B
        lda $63              // $3436  A5 63
        sta $0ba3,x          // $3438  9D A3 0B
        sta $0bb5,x          // $343B  9D B5 0B
        clc                  // $343E  18
        adc ($61),y          // $343F  71 61
        sta $63              // $3441  85 63
        lda $64              // $3443  A5 64
        iny                  // $3445  C8
        adc ($61),y          // $3446  71 61
        iny                  // $3448  C8
        inx                  // $3449  E8
        cpx #$06             // $344A  E0 06
        bne $342e            // $344C  D0 E0
        lda #$00             // $344E  A9 00
        sta $d415            // $3450  8D 15 D4
        sta $d416            // $3453  8D 16 D4
        lda #$08             // $3456  A9 08
        sta $d417            // $3458  8D 17 D4
        sta $d418            // $345B  8D 18 D4  SID vol
        rts                  // $345E  60
        php                  // $345F  08
        cpx #$03             // $3460  E0 03
        bpl $3469            // $3462  10 05
        plp                  // $3464  28
        sta $0a99            // $3465  8D 99 0A
        rts                  // $3468  60
        plp                  // $3469  28
        sta $0a9a            // $346A  8D 9A 0A
        rts                  // $346D  60
        php                  // $346E  08
        cpx #$03             // $346F  E0 03
        bpl $3478            // $3471  10 05
        plp                  // $3473  28
        lda $0a3b            // $3474  AD 3B 0A
        rts                  // $3477  60
        plp                  // $3478  28
        lda $0a3c            // $3479  AD 3C 0A
        rts                  // $347C  60
        php                  // $347D  08
        cpx #$03             // $347E  E0 03
        bpl $3487            // $3480  10 05
        plp                  // $3482  28
        sta $0a3b            // $3483  8D 3B 0A
        rts                  // $3486  60
        plp                  // $3487  28
        sta $0a3c            // $3488  8D 3C 0A
        rts                  // $348B  60
        php                  // $348C  08
        cpx #$03             // $348D  E0 03
        bpl $3496            // $348F  10 05
        plp                  // $3491  28
        sta $0a9b            // $3492  8D 9B 0A
        rts                  // $3495  60
        plp                  // $3496  28
        sta $0a9c            // $3497  8D 9C 0A
        rts                  // $349A  60
        php                  // $349B  08
        cpx #$03             // $349C  E0 03
        bpl $34a5            // $349E  10 05
        plp                  // $34A0  28
        lda $0aa1            // $34A1  AD A1 0A
        rts                  // $34A4  60
        plp                  // $34A5  28
        lda $0aa2            // $34A6  AD A2 0A
        rts                  // $34A9  60
        php                  // $34AA  08
        cpx #$03             // $34AB  E0 03
        bpl $34b4            // $34AD  10 05
        plp                  // $34AF  28
        lda $0aa3            // $34B0  AD A3 0A
        rts                  // $34B3  60
        plp                  // $34B4  28
        lda $0aa4            // $34B5  AD A4 0A
        rts                  // $34B8  60
        php                  // $34B9  08
        cpx #$03             // $34BA  E0 03
        bpl $34c3            // $34BC  10 05
        plp                  // $34BE  28
        eor $0a9d            // $34BF  4D 9D 0A
        rts                  // $34C2  60
        plp                  // $34C3  28
        eor $0a9e            // $34C4  4D 9E 0A
        rts                  // $34C7  60
        php                  // $34C8  08
        cpx #$03             // $34C9  E0 03
        bpl $34d2            // $34CB  10 05
        plp                  // $34CD  28
        sta $0a9d            // $34CE  8D 9D 0A
        rts                  // $34D1  60
        plp                  // $34D2  28
        sta $0a9e            // $34D3  8D 9E 0A
        rts                  // $34D6  60
        php                  // $34D7  08
        cpx #$03             // $34D8  E0 03
        bpl $34e1            // $34DA  10 05
        plp                  // $34DC  28
        eor $0a9f            // $34DD  4D 9F 0A
        rts                  // $34E0  60
        plp                  // $34E1  28
        eor $0aa0            // $34E2  4D A0 0A
        rts                  // $34E5  60
        php                  // $34E6  08
        cpx #$03             // $34E7  E0 03
        bpl $34f0            // $34E9  10 05
        plp                  // $34EB  28
        sta $0a9f            // $34EC  8D 9F 0A
        rts                  // $34EF  60
        plp                  // $34F0  28
        sta $0aa0            // $34F1  8D A0 0A
        rts                  // $34F4  60
        plp                  // $34F5  28
        lda $fd              // $34F6  A5 FD
        sta $09c6,y          // $34F8  99 C6 09
        lda $fe              // $34FB  A5 FE
        sta $09d5,y          // $34FD  99 D5 09
        lda $0ab9,x          // $3500  BD B9 0A
        sta $0a14,y          // $3503  99 14 0A
        ldy $ff              // $3506  A4 FF
        lda $09fc,y          // $3508  B9 FC 09
        beq $351b            // $350B  F0 0E
        sta $fe              // $350D  85 FE
        lda $09e4,y          // $350F  B9 E4 09
        sta $fd              // $3512  85 FD
        lda $0a23,y          // $3514  B9 23 0A
        sta $0ab9,x          // $3517  9D B9 0A
        rts                  // $351A  60
        jmp $2ca8            // $351B  4C A8 2C
        plp                  // $351E  28
        lda $fd              // $351F  A5 FD
        sta $09e4,y          // $3521  99 E4 09
        lda $fe              // $3524  A5 FE
        sta $09fc,y          // $3526  99 FC 09
        lda $0ab9,x          // $3529  BD B9 0A
        sta $0a23,y          // $352C  99 23 0A
        lda $0bc7,x          // $352F  BD C7 0B
        cmp $0cf7,x          // $3532  DD F7 0C
        beq $3541            // $3535  F0 0A
        inc $0bc7,x          // $3537  FE C7 0B
        tay                  // $353A  A8
        lda #$00             // $353B  A9 00
        sta $09d5,y          // $353D  99 D5 09
        rts                  // $3540  60
        jmp $2cab            // $3541  4C AB 2C
        plp                  // $3544  28
        lda $09d5,y          // $3545  B9 D5 09
        beq $3557            // $3548  F0 0D
        sta $fe              // $354A  85 FE
        lda $09c6,y          // $354C  B9 C6 09
        sta $fd              // $354F  85 FD
        lda $0a14,y          // $3551  B9 14 0A
        sta $0ab9,x          // $3554  9D B9 0A
        rts                  // $3557  60
        ldy #$00             // $3558  A0 00
        lda #$00             // $355A  A9 00
        sta $cc00,y          // $355C  99 00 CC
        lda #$31             // $355F  A9 31
        sta $cd00,y          // $3561  99 00 CD
        lda #$4d             // $3564  A9 4D
        sta $ce00,y          // $3566  99 00 CE
        iny                  // $3569  C8
        cpy #$e6             // $356A  C0 E6
        bne $355a            // $356C  D0 EC
        jsr $37d7            // $356E  20 D7 37
        lda #$20             // $3571  A9 20
        sta $e000            // $3573  8D 00 E0
        lda #$00             // $3576  A9 00
        sta $e001            // $3578  8D 01 E0
        sta $0881            // $357B  8D 81 08
        lda #$01             // $357E  A9 01
        sta $08d6            // $3580  8D D6 08
        sta $3807            // $3583  8D 07 38
        lda #$20             // $3586  A9 20
        sta $0880            // $3588  8D 80 08
        lda #$e0             // $358B  A9 E0
        sta $3806            // $358D  8D 06 38
        jsr $5a72            // $3590  20 72 5A
        lda $3807            // $3593  AD 07 38
        cmp #$e6             // $3596  C9 E6
        bne $3590            // $3598  D0 F6
        lda #$01             // $359A  A9 01
        sta $08ee            // $359C  8D EE 08
        jsr $3810            // $359F  20 10 38
        lda $08ee            // $35A2  AD EE 08
        cmp #$9b             // $35A5  C9 9B
        beq $35b1            // $35A7  F0 08
        tay                  // $35A9  A8
        iny                  // $35AA  C8
        sty $08ee            // $35AB  8C EE 08
        jmp $359f            // $35AE  4C 9F 35
        lda #$8e             // $35B1  A9 8E
        jsr $ffd2            // $35B3  20 D2 FF  CHROUT
        lda #$08             // $35B6  A9 08
        jsr $ffd2            // $35B8  20 D2 FF  CHROUT
        lda #$01             // $35BB  A9 01
        sta $0813            // $35BD  8D 13 08
        sta $0814            // $35C0  8D 14 08
        lda #$12             // $35C3  A9 12
        sta $c933            // $35C5  8D 33 C9
        lda #$31             // $35C8  A9 31
        sta $c934            // $35CA  8D 34 C9
        lda #$92             // $35CD  A9 92
        sta $c935            // $35CF  8D 35 C9
        lda #$32             // $35D2  A9 32
        sta $c95e            // $35D4  8D 5E C9
        lda #$33             // $35D7  A9 33
        sta $c988            // $35D9  8D 88 C9
        lda #$05             // $35DC  A9 05
        sta $c95d            // $35DE  8D 5D C9
        sta $c95f            // $35E1  8D 5F C9
        sta $c987            // $35E4  8D 87 C9
        sta $c989            // $35E7  8D 89 C9
        ldy #$00             // $35EA  A0 00
        tya                  // $35EC  98
        sta $d000,y          // $35ED  99 00 D0
        iny                  // $35F0  C8
        cpy #$0a             // $35F1  C0 0A
        bne $35ed            // $35F3  D0 F8
        lda #$05             // $35F5  A9 05
        sta $0819            // $35F7  8D 19 08
        lda #$f8             // $35FA  A9 F8
        sta $d010            // $35FC  8D 10 D0
        lda #$07             // $35FF  A9 07
        sta $d017            // $3601  8D 17 D0
        ldy #$00             // $3604  A0 00
        tya                  // $3606  98
        sta $d02a,y          // $3607  99 2A D0
        iny                  // $360A  C8
        cpy #$05             // $360B  C0 05
        bne $3607            // $360D  D0 F8
        lda #$f2             // $360F  A9 F2
        sta $07fb            // $3611  8D FB 07
        lda #$ea             // $3614  A9 EA
        sta $07fc            // $3616  8D FC 07
        lda #$fc             // $3619  A9 FC
        sta $07fd            // $361B  8D FD 07
        lda #$fd             // $361E  A9 FD
        sta $07fe            // $3620  8D FE 07
        lda #$fe             // $3623  A9 FE
        sta $07ff            // $3625  8D FF 07
        jsr $362e            // $3628  20 2E 36
        jmp $42e7            // $362B  4C E7 42
        lda #$00             // $362E  A9 00
        sta $d020            // $3630  8D 20 D0  border
        sta $d021            // $3633  8D 21 D0  background
        lda #$0b             // $3636  A9 0B
        sta $d011            // $3638  8D 11 D0  VIC ctrl1
        lda #$9b             // $363B  A9 9B
        jsr $ffd2            // $363D  20 D2 FF  CHROUT
        lda #$0f             // $3640  A9 0F
        jsr $50fc            // $3642  20 FC 50
        jsr $125c            // $3645  20 5C 12
        ldx #$0e             // $3648  A2 0E
        ldy #$00             // $364A  A0 00
        lda #$f0             // $364C  A9 F0
        sta $fd              // $364E  85 FD
        sta $fb              // $3650  85 FB
        lda #$04             // $3652  A9 04
        sta $fe              // $3654  85 FE
        lda #$d8             // $3656  A9 D8
        sta $fc              // $3658  85 FC
        lda #$20             // $365A  A9 20
        sta ($fd),y          // $365C  91 FD
        lda #$0f             // $365E  A9 0F
        sta ($fb),y          // $3660  91 FB
        iny                  // $3662  C8
        cpy #$29             // $3663  C0 29
        bne $365a            // $3665  D0 F3
        ldy #$27             // $3667  A0 27
        lda #$5d             // $3669  A9 5D
        sta ($fd),y          // $366B  91 FD
        ldy #$00             // $366D  A0 00
        sta ($fd),y          // $366F  91 FD
        lda #$28             // $3671  A9 28
        clc                  // $3673  18
        adc $fb              // $3674  65 FB
        sta $fb              // $3676  85 FB
        lda #$00             // $3678  A9 00
        adc $fc              // $367A  65 FC
        sta $fc              // $367C  85 FC
        lda #$28             // $367E  A9 28
        clc                  // $3680  18
        adc $fd              // $3681  65 FD
        sta $fd              // $3683  85 FD
        lda #$00             // $3685  A9 00
        adc $fe              // $3687  65 FE
        sta $fe              // $3689  85 FE
        dex                  // $368B  CA
        bne $365a            // $368C  D0 CC
        ldy #$00             // $368E  A0 00
        lda #$40             // $3690  A9 40
        sta $04c8,y          // $3692  99 C8 04
        sta $0720,y          // $3695  99 20 07
        lda #$0f             // $3698  A9 0F
        sta $d8c8,y          // $369A  99 C8 D8
        sta $db20,y          // $369D  99 20 DB
        iny                  // $36A0  C8
        cpy #$28             // $36A1  C0 28
        bne $3690            // $36A3  D0 EB
        lda #$70             // $36A5  A9 70
        sta $04c8            // $36A7  8D C8 04
        lda #$6e             // $36AA  A9 6E
        sta $04ef            // $36AC  8D EF 04
        lda #$6d             // $36AF  A9 6D
        sta $0720            // $36B1  8D 20 07
        lda #$7d             // $36B4  A9 7D
        sta $0747            // $36B6  8D 47 07
        ldx #$20             // $36B9  A2 20
        ldy #$c0             // $36BB  A0 C0
        jsr $378c            // $36BD  20 8C 37
        jsr $50d9            // $36C0  20 D9 50
        jsr $1263            // $36C3  20 63 12
        lda #$00             // $36C6  A9 00
        jsr $50fc            // $36C8  20 FC 50
        lda #$fb             // $36CB  A9 FB
        sta $36f7            // $36CD  8D F7 36
        lda #$d8             // $36D0  A9 D8
        sta $36fc            // $36D2  8D FC 36
        jmp $370f            // $36D5  4C 0F 37
        lda #$0b             // $36D8  A9 0B
        jsr $50fc            // $36DA  20 FC 50
        lda #$0c             // $36DD  A9 0C
        jsr $50fc            // $36DF  20 FC 50
        lda #$0f             // $36E2  A9 0F
        jsr $50fc            // $36E4  20 FC 50
        lda #$01             // $36E7  A9 01
        jsr $50fc            // $36E9  20 FC 50
        sei                  // $36EC  78
        ldx $01              // $36ED  A6 01
        ldy #$00             // $36EF  A0 00
        lda #$00             // $36F1  A9 00
        sta $01              // $36F3  85 01
        lda $fb00,y          // $36F5  B9 00 FB
        stx $01              // $36F8  86 01
        sta $d800,y          // $36FA  99 00 D8  colour RAM
        iny                  // $36FD  C8
        bne $36f1            // $36FE  D0 F1
        inc $36f7            // $3700  EE F7 36
        inc $36fc            // $3703  EE FC 36
        lda $36fc            // $3706  AD FC 36
        cmp #$dc             // $3709  C9 DC
        bne $36f1            // $370B  D0 E4
        cli                  // $370D  58
        rts                  // $370E  60
        lda $0812            // $370F  AD 12 08
        bne $3721            // $3712  D0 0D
        jsr $6d7b            // $3714  20 7B 6D
        ldx #$53             // $3717  A2 53
        ldy #$c1             // $3719  A0 C1
        jsr $378c            // $371B  20 8C 37
        jsr $6bbf            // $371E  20 BF 6B
        lda #$1b             // $3721  A9 1B
        sta $d011            // $3723  8D 11 D0  VIC ctrl1
        lda #$fb             // $3726  A9 FB
        sta $36f7            // $3728  8D F7 36
        lda #$d8             // $372B  A9 D8
        sta $36fc            // $372D  8D FC 36
        jsr $36d8            // $3730  20 D8 36
        ldx #$c3             // $3733  A2 C3
        ldy #$c1             // $3735  A0 C1
        jsr $378c            // $3737  20 8C 37
        jsr $3803            // $373A  20 03 38
        lda $081a            // $373D  AD 1A 08
        cmp #$0a             // $3740  C9 0A
        bne $375d            // $3742  D0 19
        ldx #$f1             // $3744  A2 F1
        ldy #$c1             // $3746  A0 C1
        jsr $378c            // $3748  20 8C 37
        jsr $ffe4            // $374B  20 E4 FF  GETIN
        jsr $ffe4            // $374E  20 E4 FF  GETIN
        cmp #$0d             // $3751  C9 0D
        bne $374e            // $3753  D0 F9
        lda #$80             // $3755  A9 80
        sta $0812            // $3757  8D 12 08
        jmp $362e            // $375A  4C 2E 36
        ldy #$00             // $375D  A0 00
        tya                  // $375F  98
        sta $cb00,y          // $3760  99 00 CB
        iny                  // $3763  C8
        cpy #$e6             // $3764  C0 E6
        bne $3760            // $3766  D0 F8
        sta $378b            // $3768  8D 8B 37
        lda #$05             // $376B  A9 05
        sta $0819            // $376D  8D 19 08
        lda #$80             // $3770  A9 80
        sta $0812            // $3772  8D 12 08
        jsr $5122            // $3775  20 22 51
        ldx #$05             // $3778  A2 05
        jsr $3850            // $377A  20 50 38
        ldy #$00             // $377D  A0 00
        lda $08d9,y          // $377F  B9 D9 08
        sta $0880,y          // $3782  99 80 08
        iny                  // $3785  C8
        cmp #$00             // $3786  C9 00
        bne $377f            // $3788  D0 F5
        rts                  // $378A  60
        // data $378B-$378B (1 bytes)
        .byte $00
        stx $61              // $378C  86 61
        sty $62              // $378E  84 62
        ldy #$00             // $3790  A0 00
        lda #$00             // $3792  A9 00
        sta $d4              // $3794  85 D4
        lda ($61),y          // $3796  B1 61
        bne $379b            // $3798  D0 01
        rts                  // $379A  60
        cmp #$01             // $379B  C9 01
        bne $37c8            // $379D  D0 29
        iny                  // $379F  C8
        bne $37a4            // $37A0  D0 02
        inc $62              // $37A2  E6 62
        lda ($61),y          // $37A4  B1 61
        tax                  // $37A6  AA
        iny                  // $37A7  C8
        bne $37ac            // $37A8  D0 02
        inc $62              // $37AA  E6 62
        lda ($61),y          // $37AC  B1 61
        iny                  // $37AE  C8
        bne $37b3            // $37AF  D0 02
        inc $62              // $37B1  E6 62
        sty $170f            // $37B3  8C 0F 17
        stx $1710            // $37B6  8E 10 17
        ldy $1710            // $37B9  AC 10 17
        jsr $ffd2            // $37BC  20 D2 FF  CHROUT
        dey                  // $37BF  88
        bne $37bc            // $37C0  D0 FA
        ldy $170f            // $37C2  AC 0F 17
        jmp $3792            // $37C5  4C 92 37
        jsr $ffd2            // $37C8  20 D2 FF  CHROUT
        iny                  // $37CB  C8
        bne $3792            // $37CC  D0 C4
        inc $62              // $37CE  E6 62
        jmp $3790            // $37D0  4C 90 37
        // data $37D3-$37D6 (4 bytes)
        .byte $00,$00,$00,$00
        lda #$59             // $37D7  A9 59
        sta $37ee            // $37D9  8D EE 37
        lda #$d9             // $37DC  A9 D9
        sta $37eb            // $37DE  8D EB 37
        ldx $01              // $37E1  A6 01
        sei                  // $37E3  78
        lda #$00             // $37E4  A9 00
        sta $01              // $37E6  85 01
        tay                  // $37E8  A8
        lda $d900,y          // $37E9  B9 00 D9
        sta $5937,y          // $37EC  99 37 59
        iny                  // $37EF  C8
        bne $37e9            // $37F0  D0 F7
        inc $37eb            // $37F2  EE EB 37
        inc $37ee            // $37F5  EE EE 37
        lda $37eb            // $37F8  AD EB 37
        cmp #$df             // $37FB  C9 DF
        bne $37e9            // $37FD  D0 EA
        stx $01              // $37FF  86 01
        cli                  // $3801  58
        rts                  // $3802  60
        jmp $5937            // $3803  4C 37 59
        // data $3806-$380F (10 bytes)
        .byte $00,$00,$91,$01,$18,$1D,$05,$00,$24,$30
        lda #$00             // $3810  A9 00
        sta $08d7            // $3812  8D D7 08
        sta $08d8            // $3815  8D D8 08
        tay                  // $3818  A8
        clc                  // $3819  18
        lda #$0f             // $381A  A9 0F
        adc $08d7            // $381C  6D D7 08
        sta $08d7            // $381F  8D D7 08
        lda #$00             // $3822  A9 00
        adc $08d8            // $3824  6D D8 08
        sta $08d8            // $3827  8D D8 08
        iny                  // $382A  C8
        cpy $08ee            // $382B  CC EE 08
        bne $3819            // $382E  D0 E9
        clc                  // $3830  18
        lda #$00             // $3831  A9 00
        adc $08d7            // $3833  6D D7 08
        sta $63              // $3836  85 63
        lda #$ec             // $3838  A9 EC
        adc $08d8            // $383A  6D D8 08
        sta $64              // $383D  85 64
        ldy #$00             // $383F  A0 00
        lda $081b,y          // $3841  B9 1B 08
        sta ($63),y          // $3844  91 63
        iny                  // $3846  C8
        cpy #$0e             // $3847  C0 0E
        bne $3841            // $3849  D0 F6
        lda #$00             // $384B  A9 00
        sta ($63),y          // $384D  91 63
        rts                  // $384F  60
        lda #$e0             // $3850  A9 E0
        sta $3806            // $3852  8D 06 38
        stx $08d6            // $3855  8E D6 08
        cpx #$00             // $3858  E0 00
        bne $3868            // $385A  D0 0C
        lda #$00             // $385C  A9 00
        sta $63              // $385E  85 63
        lda $3806            // $3860  AD 06 38
        sta $64              // $3863  85 64
        jmp $3898            // $3865  4C 98 38
        lda #$00             // $3868  A9 00
        sta $08d7            // $386A  8D D7 08
        sta $08d8            // $386D  8D D8 08
        tay                  // $3870  A8
        clc                  // $3871  18
        lda #$0d             // $3872  A9 0D
        adc $08d7            // $3874  6D D7 08
        sta $08d7            // $3877  8D D7 08
        lda #$00             // $387A  A9 00
        adc $08d8            // $387C  6D D8 08
        sta $08d8            // $387F  8D D8 08
        iny                  // $3882  C8
        cpy $08d6            // $3883  CC D6 08
        bne $3871            // $3886  D0 E9
        clc                  // $3888  18
        lda #$00             // $3889  A9 00
        adc $08d7            // $388B  6D D7 08
        sta $63              // $388E  85 63
        lda $3806            // $3890  AD 06 38
        adc $08d8            // $3893  6D D8 08
        sta $64              // $3896  85 64
        ldx $01              // $3898  A6 01
        lda #$00             // $389A  A9 00
        sei                  // $389C  78
        sta $01              // $389D  85 01
        ldy #$00             // $389F  A0 00
        lda ($63),y          // $38A1  B1 63
        sta $08d9,y          // $38A3  99 D9 08
        iny                  // $38A6  C8
        cpy #$0d             // $38A7  C0 0D
        beq $38b3            // $38A9  F0 08
        cmp #$00             // $38AB  C9 00
        bne $38a1            // $38AD  D0 F2
        stx $01              // $38AF  86 01
        cli                  // $38B1  58
        rts                  // $38B2  60
        lda #$00             // $38B3  A9 00
        sta $08d9,y          // $38B5  99 D9 08
        iny                  // $38B8  C8
        jmp $38af            // $38B9  4C AF 38
        // data $38BC-$38BC (1 bytes)
        .byte $00
        jsr $20c3            // $38BD  20 C3 20
        lda #$80             // $38C0  A9 80
        sta $38bc            // $38C2  8D BC 38
        ldx $081a            // $38C5  AE 1A 08
        dex                  // $38C8  CA
        dex                  // $38C9  CA
        dex                  // $38CA  CA
        dex                  // $38CB  CA
        dex                  // $38CC  CA
        stx $08ed            // $38CD  8E ED 08
        lda $0819            // $38D0  AD 19 08
        sta $08ee            // $38D3  8D EE 08
        tax                  // $38D6  AA
        jsr $3850            // $38D7  20 50 38
        ldy #$00             // $38DA  A0 00
        lda $08d9,y          // $38DC  B9 D9 08
        sta $0880,y          // $38DF  99 80 08
        iny                  // $38E2  C8
        cmp #$00             // $38E3  C9 00
        bne $38dc            // $38E5  D0 F5
        lda #$00             // $38E7  A9 00
        sta $0880,y          // $38E9  99 80 08
        jsr $4960            // $38EC  20 60 49
        jsr $5122            // $38EF  20 22 51
        lda #$93             // $38F2  A9 93
        jsr $ffd2            // $38F4  20 D2 FF  CHROUT
        lda #$00             // $38F7  A9 00
        sta $38bc            // $38F9  8D BC 38
        lda $0919            // $38FC  AD 19 09
        cmp #$63             // $38FF  C9 63
        beq $390a            // $3901  F0 07
        lda $08ef            // $3903  AD EF 08
        cmp #$87             // $3906  C9 87
        bne $3911            // $3908  D0 07
        lda $08ee            // $390A  AD EE 08
        sta $0819            // $390D  8D 19 08
        rts                  // $3910  60
        inc $08ee            // $3911  EE EE 08
        ldx $08ee            // $3914  AE EE 08
        cpx $08ed            // $3917  EC ED 08
        bne $38d7            // $391A  D0 BB
        lda $0818            // $391C  AD 18 08
        cmp #$80             // $391F  C9 80
        beq $38bd            // $3921  F0 9A
        rts                  // $3923  60
        // data $3924-$3924 (1 bytes)
        .byte $00
        jsr $20c3            // $3925  20 C3 20
        lda #$80             // $3928  A9 80
        sta $38bc            // $392A  8D BC 38
        ldx $081a            // $392D  AE 1A 08
        dex                  // $3930  CA
        dex                  // $3931  CA
        dex                  // $3932  CA
        dex                  // $3933  CA
        dex                  // $3934  CA
        stx $08ed            // $3935  8E ED 08
        lda #$00             // $3938  A9 00
        sta $08f0            // $393A  8D F0 08
        sta $3924            // $393D  8D 24 39
        ldy $3924            // $3940  AC 24 39
        lda $cb00,y          // $3943  B9 00 CB
        beq $3992            // $3946  F0 4A
        sta $08ee            // $3948  8D EE 08
        lda #$80             // $394B  A9 80
        sta $08f0            // $394D  8D F0 08
        ldx $08ee            // $3950  AE EE 08
        jsr $3850            // $3953  20 50 38
        ldy #$00             // $3956  A0 00
        lda $08d9,y          // $3958  B9 D9 08
        sta $0880,y          // $395B  99 80 08
        iny                  // $395E  C8
        cmp #$00             // $395F  C9 00
        bne $3958            // $3961  D0 F5
        lda #$00             // $3963  A9 00
        sta $0880,y          // $3965  99 80 08
        jsr $4960            // $3968  20 60 49
        jsr $5122            // $396B  20 22 51
        lda #$93             // $396E  A9 93
        jsr $ffd2            // $3970  20 D2 FF  CHROUT
        lda #$00             // $3973  A9 00
        sta $38bc            // $3975  8D BC 38
        lda $0919            // $3978  AD 19 09
        cmp #$63             // $397B  C9 63
        beq $3986            // $397D  F0 07
        lda $08ef            // $397F  AD EF 08
        cmp #$87             // $3982  C9 87
        bne $3992            // $3984  D0 0C
        ldy $3924            // $3986  AC 24 39
        lda $cb00,y          // $3989  B9 00 CB
        sta $0819            // $398C  8D 19 08
        jmp $42e7            // $398F  4C E7 42
        inc $3924            // $3992  EE 24 39
        ldx $3924            // $3995  AE 24 39
        cpx $08ed            // $3998  EC ED 08
        bne $3940            // $399B  D0 A3
        lda $08f0            // $399D  AD F0 08
        bne $39aa            // $39A0  D0 08
        lda #$00             // $39A2  A9 00
        sta $38bc            // $39A4  8D BC 38
        jmp $42e7            // $39A7  4C E7 42
        lda $0818            // $39AA  AD 18 08
        cmp #$80             // $39AD  C9 80
        beq $39b4            // $39AF  F0 03
        jmp $42e7            // $39B1  4C E7 42
        jmp $3925            // $39B4  4C 25 39
        // data $39B7-$4005 (1615 bytes)
        .byte $0E,$6F,$48,$30,$37,$33,$20,$20,$0E,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$70,$00,$0E,$70,$00,$0F,$70,$00,$0E,$28,$00,$32,$74,$00
        .byte $D7,$3A,$00,$4E,$51,$04,$01,$70,$C6,$07,$70,$CD,$07,$50,$14,$05
        .byte $50,$04,$09,$50,$04,$11,$50,$04,$09,$48,$0E,$11,$20,$11,$02,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$70,$00,$07,$70,$01,$07,$70,$01,$FF,$28,$01,$72,$74,$00
        .byte $17,$3E,$00,$08,$49,$04,$07,$70,$C6,$07,$70,$CD,$07,$50,$14,$05
        .byte $50,$04,$09,$50,$04,$11,$50,$04,$09,$68,$0E,$11,$00,$11,$02,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$40,$70,$00,$C2,$70,$00,$37,$70,$00,$1F,$28,$00,$13,$74,$00
        .byte $09,$32,$00,$06,$4D,$04,$07,$72,$C6,$07,$70,$CD,$07,$50,$14,$05
        .byte $50,$04,$05,$50,$04,$05,$50,$04,$05,$68,$0E,$09,$00,$11,$02,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$70,$00,$07,$70,$01,$07,$70,$01,$FF,$28,$01,$72,$74,$00
        .byte $17,$3A,$00,$08,$4F,$04,$07,$70,$C6,$07,$70,$CD,$07,$50,$14,$05
        .byte $50,$04,$05,$50,$04,$05,$50,$04,$05,$48,$0E,$09,$20,$11,$02,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$80,$00,$40,$40,$00,$40,$30
        .byte $00,$40,$10,$00,$40,$18,$00,$00,$14,$00,$00,$12,$18,$00,$10,$3C
        .byte $00,$10,$3C,$28,$00,$18,$30,$04,$1A,$60,$1F,$7E,$A0,$04,$BC,$20
        .byte $1F,$7C,$20,$04,$42,$20,$04,$81,$20,$04,$81,$20,$04,$81,$20,$0A
        .byte $42,$50,$11,$BD,$88,$00,$00,$00,$00,$80,$00,$20,$40,$00,$40,$30
        .byte $00,$80,$10,$01,$00,$18,$00,$00,$14,$00,$00,$12,$18,$00,$10,$3C
        .byte $08,$10,$3C,$30,$00,$18,$30,$04,$1A,$60,$1F,$7E,$60,$04,$BC,$A0
        .byte $1F,$7C,$20,$04,$42,$20,$04,$A5,$20,$04,$81,$20,$04,$A5,$20,$0A
        .byte $42,$50,$11,$BD,$88,$00,$00,$00,$00,$00,$00,$00,$40,$00,$00,$30
        .byte $0C,$00,$10,$03,$00,$18,$00,$C0,$14,$00,$00,$10,$18,$00,$10,$3C
        .byte $04,$10,$3C,$28,$01,$18,$30,$04,$DA,$60,$1F,$3E,$A0,$04,$3C,$20
        .byte $1F,$3C,$20,$04,$42,$20,$04,$BD,$20,$04,$81,$20,$04,$BD,$20,$0A
        .byte $42,$50,$11,$BD,$88,$00,$00,$00,$00,$40,$00,$00,$20,$01,$00,$10
        .byte $01,$00,$10,$00,$80,$10,$00,$80,$18,$00,$40,$14,$18,$00,$10,$3C
        .byte $00,$12,$3C,$2C,$01,$98,$30,$04,$5A,$E0,$04,$3F,$20,$1F,$3C,$20
        .byte $04,$3C,$20,$04,$66,$20,$04,$DB,$20,$04,$A5,$20,$04,$DB,$20,$0A
        .byte $66,$50,$11,$BD,$88,$00,$00,$00,$00,$80,$00,$00,$40,$00,$00,$30
        .byte $00,$00,$10,$00,$40,$18,$00,$80,$14,$01,$00,$13,$18,$00,$11,$3C
        .byte $04,$10,$BC,$28,$00,$98,$30,$04,$5A,$60,$1F,$3E,$A0,$04,$3C,$20
        .byte $1F,$3C,$20,$04,$66,$20,$04,$DB,$20,$04,$BD,$20,$04,$DB,$20,$0A
        .byte $66,$50,$11,$BD,$88,$00,$00,$00,$00,$80,$00,$00,$40,$00,$00,$30
        .byte $00,$00,$10,$00,$00,$18,$00,$00,$14,$80,$00,$12,$98,$80,$10,$BC
        .byte $08,$10,$BC,$30,$00,$99,$30,$04,$5A,$20,$1F,$3E,$60,$04,$3C,$A0
        .byte $1F,$3C,$20,$04,$7E,$20,$04,$E7,$20,$04,$DB,$20,$04,$E7,$20,$0A
        .byte $7E,$50,$11,$BD,$88,$00,$00,$00,$00,$80,$00,$00,$40,$00,$00,$30
        .byte $00,$00,$10,$00,$00,$18,$00,$00,$14,$00,$00,$12,$18,$00,$10,$3C
        .byte $04,$10,$3C,$28,$00,$18,$30,$04,$59,$60,$1F,$7E,$A0,$04,$3C,$20
        .byte $1F,$3C,$20,$04,$7E,$20,$04,$FF,$20,$04,$E7,$20,$04,$FF,$20,$0A
        .byte $7E,$50,$11,$BD,$88,$00,$00,$00,$00,$80,$00,$00,$40,$00,$00,$30
        .byte $00,$00,$10,$00,$00,$18,$00,$00,$14,$00,$00,$12,$18,$00,$10,$3C
        .byte $04,$10,$3C,$28,$00,$19,$30,$04,$1A,$60,$1F,$7C,$A0,$04,$BC,$20
        .byte $1F,$7C,$20,$04,$7E,$20,$04,$FF,$20,$04,$FF,$20,$04,$FF,$20,$0A
        .byte $7E,$50,$11,$BD,$88,$00,$00,$00,$00,$00,$20,$00,$00,$AE,$00,$00
        .byte $DB,$00,$00,$3C,$00,$00,$FB,$00,$00,$38,$00,$00,$10,$00,$00,$FE
        .byte $00,$01,$39,$00,$00,$F8,$80,$00,$38,$80,$00,$28,$80,$00,$28,$00
        .byte $00,$28,$00,$00,$6E,$00,$03,$FF,$C0,$03,$E7,$C0,$0F,$E7,$F0,$08
        .byte $00,$10,$3F,$E7,$FC,$3F,$FF,$FC,$FF,$00,$04,$00,$01,$98,$00,$00
        .byte $56,$00,$00,$F9,$00,$00,$7C,$00,$00,$B8,$00,$00,$10,$00,$00,$FE
        .byte $00,$01,$39,$00,$00,$F9,$00,$00,$39,$00,$00,$28,$00,$00,$28,$00
        .byte $00,$28,$00,$00,$6E,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$E7,$F0,$08
        .byte $00,$10,$3F,$E7,$FC,$3F,$FF,$FC,$FF,$00,$00,$00,$00,$00,$00,$00
        .byte $CA,$00,$01,$2C,$00,$00,$FE,$00,$00,$B9,$00,$00,$38,$00,$00,$10
        .byte $00,$00,$FC,$00,$01,$3A,$00,$00,$FA,$00,$00,$38,$00,$00,$28,$00
        .byte $00,$2A,$00,$00,$6C,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$E7,$F0,$08
        .byte $00,$10,$3F,$FF,$FC,$3F,$FF,$FC,$FF,$00,$14,$00,$00,$A4,$00,$01
        .byte $FA,$00,$00,$7C,$00,$00,$F8,$00,$00,$38,$00,$00,$10,$00,$00,$FC
        .byte $00,$01,$3A,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00
        .byte $00,$2A,$00,$00,$6C,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$FF,$F0,$08
        .byte $00,$10,$3F,$FF,$FC,$3F,$FF,$FC,$FF,$00,$00,$00,$00,$2E,$00,$00
        .byte $F4,$00,$01,$7E,$00,$00,$FA,$00,$00,$B8,$00,$00,$10,$00,$00,$FE
        .byte $00,$01,$38,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00
        .byte $00,$28,$00,$00,$6E,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$FF,$F0,$0C
        .byte $00,$30,$3F,$FF,$FC,$3F,$FF,$FC,$FF,$00,$00,$00,$00,$00,$00,$01
        .byte $C4,$00,$00,$AD,$00,$01,$7E,$00,$00,$B8,$00,$00,$B8,$00,$00,$12
        .byte $00,$00,$FC,$00,$01,$38,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00
        .byte $00,$28,$00,$00,$6E,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$FF,$F0,$0E
        .byte $00,$70,$3F,$FF,$FC,$3F,$FF,$FC,$FF,$00,$44,$00,$00,$48,$00,$00
        .byte $AA,$00,$01,$74,$00,$00,$3E,$00,$00,$39,$00,$00,$11,$00,$00,$FE
        .byte $00,$01,$38,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00
        .byte $00,$2A,$00,$00,$6C,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$FF,$F0,$0F
        .byte $00,$F0,$3F,$FF,$FC,$3F,$FF,$FC,$FF,$00,$32,$00,$01,$94,$80,$00
        .byte $59,$00,$01,$37,$00,$00,$FC,$80,$00,$38,$80,$00,$11,$00,$00,$FE
        .byte $00,$01,$38,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00
        .byte $00,$2A,$00,$00,$6C,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$FF,$F0,$0F
        .byte $81,$F0,$3F,$FF,$FC,$3F,$FF,$FC,$FF,$00,$24,$00,$01,$24,$00,$00
        .byte $DB,$00,$00,$34,$00,$01,$FA,$40,$00,$38,$40,$00,$11,$80,$00,$FE
        .byte $00,$01,$38,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00,$00,$28,$00
        .byte $00,$28,$00,$00,$6E,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$FF,$F0,$0F
        .byte $C3,$F0,$3F,$FF,$FC,$3F,$FF,$FC,$FF,$00,$00,$00,$00,$00,$00,$00
        .byte $16,$00,$01,$D8,$40,$00,$B6,$40,$01,$79,$40,$00,$38,$40,$00,$11
        .byte $80,$00,$FE,$00,$01,$38,$00,$00,$F8,$00,$00,$38,$00,$00,$28,$00
        .byte $00,$28,$00,$00,$6E,$00,$03,$FF,$C0,$03,$FF,$C0,$0F,$FF,$F0,$0F
        .byte $E7,$F0,$3F,$FF,$FC,$3F,$FF,$FC,$FF,$00,$00,$00,$00,$00,$00,$00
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
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$81,$4C,$32,$34,$30,$20
        lda $07f7            // $4006  AD F7 07
        beq $403a            // $4009  F0 2F
        cmp #$60             // $400B  C9 60
        beq $4031            // $400D  F0 22
        ldx #$50             // $400F  A2 50
        ldy #$09             // $4011  A0 09
        lda #$0c             // $4013  A9 0C
        stx $4026            // $4015  8E 26 40
        sty $4027            // $4018  8C 27 40
        sta $4021            // $401B  8D 21 40
        ldy #$00             // $401E  A0 00
        lda #$0c             // $4020  A9 0C
        sta $d961,y          // $4022  99 61 D9
        lda $0950,y          // $4025  B9 50 09
        sta $0561,y          // $4028  99 61 05
        iny                  // $402B  C8
        cpy #$03             // $402C  C0 03
        bne $4020            // $402E  D0 F0
        rts                  // $4030  60
        ldx #$4d             // $4031  A2 4D
        ldy #$09             // $4033  A0 09
        lda #$0a             // $4035  A9 0A
        jmp $4015            // $4037  4C 15 40
        ldx #$4a             // $403A  A2 4A
        ldy #$09             // $403C  A0 09
        lda #$07             // $403E  A9 07
        jmp $4015            // $4040  4C 15 40
        lda $07f7            // $4043  AD F7 07
        beq $4054            // $4046  F0 0C
        cmp #$60             // $4048  C9 60
        beq $4058            // $404A  F0 0C
        lda #$00             // $404C  A9 00
        sta $07f7            // $404E  8D F7 07
        jmp $4006            // $4051  4C 06 40
        lda #$60             // $4054  A9 60
        bne $404e            // $4056  D0 F6
        lda #$80             // $4058  A9 80
        bne $404e            // $405A  D0 F2
        lda $0334            // $405C  AD 34 03
        cmp #$df             // $405F  C9 DF
        beq $40a8            // $4061  F0 45
        cmp #$de             // $4063  C9 DE
        beq $4094            // $4065  F0 2D
        lda #$df             // $4067  A9 DF
        sta $0334            // $4069  8D 34 03
        sta $0337            // $406C  8D 37 03
        sta $0811            // $406F  8D 11 08
        ldx #$53             // $4072  A2 53
        ldy #$09             // $4074  A0 09
        lda #$02             // $4076  A9 02
        stx $4089            // $4078  8E 89 40
        sty $408a            // $407B  8C 8A 40
        sta $4084            // $407E  8D 84 40
        ldy #$00             // $4081  A0 00
        lda #$02             // $4083  A9 02
        sta $d938,y          // $4085  99 38 D9
        lda $0953,y          // $4088  B9 53 09
        sta $0538,y          // $408B  99 38 05
        iny                  // $408E  C8
        cpy #$04             // $408F  C0 04
        bne $4083            // $4091  D0 F0
        rts                  // $4093  60
        lda #$cf             // $4094  A9 CF
        sta $0334            // $4096  8D 34 03
        sta $0337            // $4099  8D 37 03
        sta $0811            // $409C  8D 11 08
        ldx #$5b             // $409F  A2 5B
        ldy #$09             // $40A1  A0 09
        lda #$04             // $40A3  A9 04
        jmp $4078            // $40A5  4C 78 40
        lda #$de             // $40A8  A9 DE
        sta $0334            // $40AA  8D 34 03
        sta $0337            // $40AD  8D 37 03
        sta $0811            // $40B0  8D 11 08
        ldx #$57             // $40B3  A2 57
        ldy #$09             // $40B5  A0 09
        lda #$03             // $40B7  A9 03
        jmp $4078            // $40B9  4C 78 40
        lda #$01             // $40BC  A9 01
        ldx $098a            // $40BE  AE 8A 09
        ldy #$00             // $40C1  A0 00
        jsr $ffba            // $40C3  20 BA FF  SETLFS
        lda #$00             // $40C6  A9 00
        sta $171c            // $40C8  8D 1C 17
        sta $0919            // $40CB  8D 19 09
        ldy $09a7            // $40CE  AC A7 09
        ldx $0981            // $40D1  AE 81 09
        lda $098e,x          // $40D4  BD 8E 09
        sta $08f4,y          // $40D7  99 F4 08
        inx                  // $40DA  E8
        iny                  // $40DB  C8
        inc $171c            // $40DC  EE 1C 17
        lda $171c            // $40DF  AD 1C 17
        cmp #$04             // $40E2  C9 04
        bne $40d4            // $40E4  D0 EE
        jsr $4106            // $40E6  20 06 41
        lda #$00             // $40E9  A9 00
        ldx $0917            // $40EB  AE 17 09
        ldy $0918            // $40EE  AC 18 09
        jsr $ffd5            // $40F1  20 D5 FF  LOAD
        lda $90              // $40F4  A5 90
        lsr a                // $40F6  4A
        bcc $40ff            // $40F7  90 06
        lda #$63             // $40F9  A9 63
        sta $0919            // $40FB  8D 19 09
        rts                  // $40FE  60
        stx $0335            // $40FF  8E 35 03
        sty $0336            // $4102  8C 36 03
        rts                  // $4105  60
        ldy #$00             // $4106  A0 00
        lda $08f4,y          // $4108  B9 F4 08
        sta $0249,y          // $410B  99 49 02
        iny                  // $410E  C8
        cmp #$00             // $410F  C9 00
        bne $4108            // $4111  D0 F5
        dey                  // $4113  88
        tya                  // $4114  98
        ldx #$49             // $4115  A2 49
        ldy #$02             // $4117  A0 02
        jsr $ffbd            // $4119  20 BD FF  SETNAM
        rts                  // $411C  60
        ldx #$7c             // $411D  A2 7C
        ldy #$c1             // $411F  A0 C1
        jsr $378c            // $4121  20 8C 37
        jsr $ffe4            // $4124  20 E4 FF  GETIN
        cmp #$59             // $4127  C9 59
        bne $412e            // $4129  D0 03
        jmp $fce2            // $412B  4C E2 FC
        cmp #$4e             // $412E  C9 4E
        bne $4124            // $4130  D0 F2
        jmp $42e4            // $4132  4C E4 42
        lda #$93             // $4135  A9 93
        jsr $ffd2            // $4137  20 D2 FF  CHROUT
        jsr $4f49            // $413A  20 49 4F
        jsr $57d3            // $413D  20 D3 57
        lda $580f            // $4140  AD 0F 58
        cmp #$80             // $4143  C9 80
        bne $414a            // $4145  D0 03
        jmp $42e7            // $4147  4C E7 42
        lda #$01             // $414A  A9 01
        ldx $098a            // $414C  AE 8A 09
        ldy #$00             // $414F  A0 00
        jsr $ffba            // $4151  20 BA FF  SETLFS
        lda #$02             // $4154  A9 02
        ldx #$0e             // $4156  A2 0E
        ldy #$38             // $4158  A0 38
        jsr $ffbd            // $415A  20 BD FF  SETNAM
        jsr $ffc0            // $415D  20 C0 FF  OPEN
        ldx #$01             // $4160  A2 01
        jsr $ffc6            // $4162  20 C6 FF  CHKIN
        jsr $ffe4            // $4165  20 E4 FF  GETIN
        jsr $ffe4            // $4168  20 E4 FF  GETIN
        jsr $ffe4            // $416B  20 E4 FF  GETIN
        jsr $ffe4            // $416E  20 E4 FF  GETIN
        cmp #$00             // $4171  C9 00
        beq $41b9            // $4173  F0 44
        jsr $ffcc            // $4175  20 CC FF
        lda $91              // $4178  A5 91
        cmp #$7f             // $417A  C9 7F
        bne $4181            // $417C  D0 03
        jmp $41b9            // $417E  4C B9 41
        jsr $ffe4            // $4181  20 E4 FF  GETIN
        cmp #$20             // $4184  C9 20
        bne $418b            // $4186  D0 03
        jsr $41ce            // $4188  20 CE 41
        ldx #$01             // $418B  A2 01
        jsr $ffc6            // $418D  20 C6 FF  CHKIN
        jsr $ffe4            // $4190  20 E4 FF  GETIN
        sta $08d6            // $4193  8D D6 08
        jsr $ffe4            // $4196  20 E4 FF  GETIN
        ldx $08d6            // $4199  AE D6 08
        jsr $bdcd            // $419C  20 CD BD
        lda #$20             // $419F  A9 20
        jsr $ffd2            // $41A1  20 D2 FF  CHROUT
        jsr $ffe4            // $41A4  20 E4 FF  GETIN
        cmp #$00             // $41A7  C9 00
        bne $41b3            // $41A9  D0 08
        lda #$0d             // $41AB  A9 0D
        jsr $ffd2            // $41AD  20 D2 FF  CHROUT
        jmp $416b            // $41B0  4C 6B 41
        jsr $ffd2            // $41B3  20 D2 FF  CHROUT
        jmp $41a4            // $41B6  4C A4 41
        lda #$01             // $41B9  A9 01
        jsr $ffc3            // $41BB  20 C3 FF  CLOSE
        jsr $ffe7            // $41BE  20 E7 FF
        ldx #$d6             // $41C1  A2 D6
        ldy #$41             // $41C3  A0 41
        jsr $378c            // $41C5  20 8C 37
        jsr $41ce            // $41C8  20 CE 41
        jmp $42e4            // $41CB  4C E4 42
        jsr $ffe4            // $41CE  20 E4 FF  GETIN
        cmp #$0d             // $41D1  C9 0D
        bne $41ce            // $41D3  D0 F9
        rts                  // $41D5  60
        // data $41D6-$41EB (22 bytes)
        .byte $0D,$50,$52,$45,$53,$53,$20,$54,$48,$45,$20,$52,$45,$54,$55,$52
        .byte $4E,$20,$4B,$45,$59,$00
        ldx #$62             // $41EC  A2 62
        ldy #$c2             // $41EE  A0 C2
        jsr $378c            // $41F0  20 8C 37
        jsr $57d3            // $41F3  20 D3 57
        lda #$57             // $41F6  A9 57
        sta $08d4            // $41F8  8D D4 08
        lda #$0f             // $41FB  A9 0F
        ldx #$08             // $41FD  A2 08
        tay                  // $41FF  A8
        jsr $ffba            // $4200  20 BA FF  SETLFS
        lda #$13             // $4203  A9 13
        ldx #$be             // $4205  A2 BE
        ldy #$08             // $4207  A0 08
        jsr $ffbd            // $4209  20 BD FF  SETNAM
        jsr $ffc0            // $420C  20 C0 FF  OPEN
        lda #$0f             // $420F  A9 0F
        jsr $ffc3            // $4211  20 C3 FF  CLOSE
        jsr $ffe7            // $4214  20 E7 FF
        lda #$08             // $4217  A9 08
        tax                  // $4219  AA
        tay                  // $421A  A8
        jsr $ffba            // $421B  20 BA FF  SETLFS
        lda #$16             // $421E  A9 16
        ldx #$bf             // $4220  A2 BF
        ldy #$08             // $4222  A0 08
        jsr $ffbd            // $4224  20 BD FF  SETNAM
        jsr $ffc0            // $4227  20 C0 FF  OPEN
        ldx #$08             // $422A  A2 08
        jsr $ffc9            // $422C  20 C9 FF  CHKOUT
        lda $0817            // $422F  AD 17 08
        jsr $ffd2            // $4232  20 D2 FF  CHROUT
        lda $07f7            // $4235  AD F7 07
        jsr $ffd2            // $4238  20 D2 FF  CHROUT
        lda $0334            // $423B  AD 34 03
        jsr $ffd2            // $423E  20 D2 FF  CHROUT
        lda $0818            // $4241  AD 18 08
        jsr $ffd2            // $4244  20 D2 FF  CHROUT
        lda $0989            // $4247  AD 89 09
        jsr $ffd2            // $424A  20 D2 FF  CHROUT
        lda $098b            // $424D  AD 8B 09
        jsr $ffd2            // $4250  20 D2 FF  CHROUT
        lda $098a            // $4253  AD 8A 09
        jsr $ffd2            // $4256  20 D2 FF  CHROUT
        lda #$ff             // $4259  A9 FF
        jsr $ffd2            // $425B  20 D2 FF  CHROUT
        lda $09a8            // $425E  AD A8 09
        jsr $ffd2            // $4261  20 D2 FF  CHROUT
        lda $09a9            // $4264  AD A9 09
        jsr $ffd2            // $4267  20 D2 FF  CHROUT
        lda $0815            // $426A  AD 15 08
        jsr $ffd2            // $426D  20 D2 FF  CHROUT
        lda $09ad            // $4270  AD AD 09
        jsr $ffd2            // $4273  20 D2 FF  CHROUT
        ldy #$00             // $4276  A0 00
        lda $0829,y          // $4278  B9 29 08
        jsr $ffd2            // $427B  20 D2 FF  CHROUT
        iny                  // $427E  C8
        cpy #$10             // $427F  C0 10
        bne $4278            // $4281  D0 F5
        lda #$08             // $4283  A9 08
        jsr $ffc3            // $4285  20 C3 FF  CLOSE
        jsr $ffe7            // $4288  20 E7 FF
        jmp $42e4            // $428B  4C E4 42
        ldx #$8f             // $428E  A2 8F
        ldy #$c2             // $4290  A0 C2
        jsr $378c            // $4292  20 8C 37
        jsr $57d3            // $4295  20 D3 57
        ldy #$00             // $4298  A0 00
        jsr $ffcf            // $429A  20 CF FF  CHRIN
        sta $08f4,y          // $429D  99 F4 08
        cmp #$0d             // $42A0  C9 0D
        beq $42b3            // $42A2  F0 0F
        iny                  // $42A4  C8
        cpy #$50             // $42A5  C0 50
        bne $429a            // $42A7  D0 F1
        jsr $ffcf            // $42A9  20 CF FF  CHRIN
        cmp #$0d             // $42AC  C9 0D
        bne $42a9            // $42AE  D0 F9
        jmp $42e7            // $42B0  4C E7 42
        lda #$00             // $42B3  A9 00
        sta $08f4,y          // $42B5  99 F4 08
        cpy #$00             // $42B8  C0 00
        bne $42bf            // $42BA  D0 03
        jmp $42e7            // $42BC  4C E7 42
        sty $08d6            // $42BF  8C D6 08
        lda #$0f             // $42C2  A9 0F
        ldx $098a            // $42C4  AE 8A 09
        tay                  // $42C7  A8
        jsr $ffba            // $42C8  20 BA FF  SETLFS
        lda $08d6            // $42CB  AD D6 08
        ldx #$f4             // $42CE  A2 F4
        ldy #$08             // $42D0  A0 08
        jsr $ffbd            // $42D2  20 BD FF  SETNAM
        jsr $ffc0            // $42D5  20 C0 FF  OPEN
        lda #$0f             // $42D8  A9 0F
        jsr $ffc3            // $42DA  20 C3 FF  CLOSE
        jsr $ffe7            // $42DD  20 E7 FF
        jmp $42e4            // $42E0  4C E4 42
        // data $42E3-$42E3 (1 bytes)
        .byte $00
        jsr $5122            // $42E4  20 22 51
        lda #$00             // $42E7  A9 00
        sta $d020            // $42E9  8D 20 D0  border
        sta $d021            // $42EC  8D 21 D0  background
        lda #$0b             // $42EF  A9 0B
        sta $d011            // $42F1  8D 11 D0  VIC ctrl1
        jsr $125c            // $42F4  20 5C 12
        lda $42e3            // $42F7  AD E3 42
        beq $4303            // $42FA  F0 07
        ldx #$a4             // $42FC  A2 A4
        ldy #$c2             // $42FE  A0 C2
        jsr $378c            // $4300  20 8C 37
        jsr $1263            // $4303  20 63 12
        lda #$00             // $4306  A9 00
        jsr $50fc            // $4308  20 FC 50
        lda #$fb             // $430B  A9 FB
        sta $36f7            // $430D  8D F7 36
        lda #$d8             // $4310  A9 D8
        sta $36fc            // $4312  8D FC 36
        lda #$1b             // $4315  A9 1B
        sta $d011            // $4317  8D 11 D0  VIC ctrl1
        jsr $36d8            // $431A  20 D8 36
        lda $42e3            // $431D  AD E3 42
        beq $433a            // $4320  F0 18
        jsr $4fb5            // $4322  20 B5 4F
        jsr $4006            // $4325  20 06 40
        jsr $5826            // $4328  20 26 58
        jsr $58aa            // $432B  20 AA 58
        jsr $5900            // $432E  20 00 59
        jsr $5867            // $4331  20 67 58
        jsr $47f2            // $4334  20 F2 47
        jsr $4380            // $4337  20 80 43
        ldx #$79             // $433A  A2 79
        ldy #$43             // $433C  A0 43
        jsr $378c            // $433E  20 8C 37
        lda #$00             // $4341  A9 00
        sta $0961            // $4343  8D 61 09
        lda $42e3            // $4346  AD E3 42
        bne $434e            // $4349  D0 03
        jsr $43ec            // $434B  20 EC 43
        lda $42e3            // $434E  AD E3 42
        beq $4376            // $4351  F0 23
        lda $0334            // $4353  AD 34 03
        cmp #$df             // $4356  C9 DF
        bne $4368            // $4358  D0 0E
        lda #$cf             // $435A  A9 CF
        sta $0334            // $435C  8D 34 03
        sta $0811            // $435F  8D 11 08
        jsr $405c            // $4362  20 5C 40
        jmp $4376            // $4365  4C 76 43
        cmp #$de             // $4368  C9 DE
        bne $4371            // $436A  D0 05
        lda #$df             // $436C  A9 DF
        jmp $435c            // $436E  4C 5C 43
        lda #$de             // $4371  A9 DE
        jmp $435c            // $4373  4C 5C 43
        jmp $441d            // $4376  4C 1D 44
        // data $4379-$437F (7 bytes)
        .byte $13,$11,$11,$11,$11,$1E,$00
        lda $09ad            // $4380  AD AD 09
        beq $43ab            // $4383  F0 26
        cmp #$01             // $4385  C9 01
        beq $43b4            // $4387  F0 2B
        ldx #$ae             // $4389  A2 AE
        ldy #$09             // $438B  A0 09
        lda #$0f             // $438D  A9 0F
        sta $439b            // $438F  8D 9B 43
        stx $43a0            // $4392  8E A0 43
        sty $43a1            // $4395  8C A1 43
        ldy #$00             // $4398  A0 00
        lda #$06             // $439A  A9 06
        sta $d985,y          // $439C  99 85 D9
        lda $09ae,y          // $439F  B9 AE 09
        sta $0585,y          // $43A2  99 85 05
        iny                  // $43A5  C8
        cpy #$06             // $43A6  C0 06
        bne $439a            // $43A8  D0 F0
        rts                  // $43AA  60
        ldx #$ba             // $43AB  A2 BA
        ldy #$09             // $43AD  A0 09
        lda #$06             // $43AF  A9 06
        jmp $438f            // $43B1  4C 8F 43
        ldx #$c0             // $43B4  A2 C0
        ldy #$09             // $43B6  A0 09
        lda #$02             // $43B8  A9 02
        jmp $438f            // $43BA  4C 8F 43
        lda $09ad            // $43BD  AD AD 09
        beq $43d3            // $43C0  F0 11
        cmp #$01             // $43C2  C9 01
        beq $43e2            // $43C4  F0 1C
        lda #$00             // $43C6  A9 00
        sta $09ad            // $43C8  8D AD 09
        sta $0817            // $43CB  8D 17 08
        sta $02              // $43CE  85 02
        jmp $4380            // $43D0  4C 80 43
        lda #$01             // $43D3  A9 01
        sta $09ad            // $43D5  8D AD 09
        lda #$7b             // $43D8  A9 7B
        sta $0817            // $43DA  8D 17 08
        sta $02              // $43DD  85 02
        jmp $4380            // $43DF  4C 80 43
        lda #$02             // $43E2  A9 02
        sta $09ad            // $43E4  8D AD 09
        lda #$00             // $43E7  A9 00
        jmp $43da            // $43E9  4C DA 43
        lda $0818            // $43EC  AD 18 08
        beq $4404            // $43EF  F0 13
        ldy #$00             // $43F1  A0 00
        lda #$0a             // $43F3  A9 0A
        sta $d9d8,y          // $43F5  99 D8 D9
        lda $4417,y          // $43F8  B9 17 44
        sta $05d8,y          // $43FB  99 D8 05
        iny                  // $43FE  C8
        cpy #$03             // $43FF  C0 03
        bne $43f3            // $4401  D0 F0
        rts                  // $4403  60
        ldy #$00             // $4404  A0 00
        lda #$0d             // $4406  A9 0D
        sta $d9d8,y          // $4408  99 D8 D9
        lda $441a,y          // $440B  B9 1A 44
        sta $05d8,y          // $440E  99 D8 05
        iny                  // $4411  C8
        cpy #$03             // $4412  C0 03
        bne $4406            // $4414  D0 F0
        rts                  // $4416  60
        // data $4417-$441C (6 bytes)
        .byte $4F,$4E,$20,$4F,$46,$46
        ldy $0819            // $441D  AC 19 08
        dey                  // $4420  88
        dey                  // $4421  88
        dey                  // $4422  88
        dey                  // $4423  88
        dey                  // $4424  88
        lda #$00             // $4425  A9 00
        sta $095f            // $4427  8D 5F 09
        lda $095f            // $442A  AD 5F 09
        cmp #$05             // $442D  C9 05
        bne $444e            // $442F  D0 1D
        lda #$1d             // $4431  A9 1D
        jsr $ffd2            // $4433  20 D2 FF  CHROUT
        lda #$05             // $4436  A9 05
        jsr $ffd2            // $4438  20 D2 FF  CHROUT
        lda $cd00,y          // $443B  B9 00 CD
        jsr $ffd2            // $443E  20 D2 FF  CHROUT
        lda #$9d             // $4441  A9 9D
        jsr $ffd2            // $4443  20 D2 FF  CHROUT
        lda #$9d             // $4446  A9 9D
        jsr $ffd2            // $4448  20 D2 FF  CHROUT
        jsr $446b            // $444B  20 6B 44
        lda #$1d             // $444E  A9 1D
        jsr $ffd2            // $4450  20 D2 FF  CHROUT
        lda #$1d             // $4453  A9 1D
        jsr $ffd2            // $4455  20 D2 FF  CHROUT
        lda #$1d             // $4458  A9 1D
        jsr $ffd2            // $445A  20 D2 FF  CHROUT
        lda $cc00,y          // $445D  B9 00 CC
        lsr a                // $4460  4A
        bcc $449e            // $4461  90 3B
        lda #$12             // $4463  A9 12
        jsr $ffd2            // $4465  20 D2 FF  CHROUT
        jmp $449e            // $4468  4C 9E 44
        lda $cc00,y          // $446B  B9 00 CC
        lsr a                // $446E  4A
        ldx #$00             // $446F  A2 00
        stx $da5f            // $4471  8E 5F DA
        stx $da60            // $4474  8E 60 DA
        stx $da61            // $4477  8E 61 DA
        stx $da62            // $447A  8E 62 DA
        lsr a                // $447D  4A
        bcc $4485            // $447E  90 05
        ldx #$01             // $4480  A2 01
        stx $da5f            // $4482  8E 5F DA
        lsr a                // $4485  4A
        bcc $448d            // $4486  90 05
        ldx #$03             // $4488  A2 03
        stx $da60            // $448A  8E 60 DA
        lsr a                // $448D  4A
        bcc $4495            // $448E  90 05
        ldx #$0e             // $4490  A2 0E
        stx $da61            // $4492  8E 61 DA
        lsr a                // $4495  4A
        bcc $449d            // $4496  90 05
        ldx #$04             // $4498  A2 04
        stx $da62            // $449A  8E 62 DA
        rts                  // $449D  60
        sty $0960            // $449E  8C 60 09
        tya                  // $44A1  98
        tax                  // $44A2  AA
        jsr $3850            // $44A3  20 50 38
        ldy #$00             // $44A6  A0 00
        lda $08d9,y          // $44A8  B9 D9 08
        beq $44b4            // $44AB  F0 07
        jsr $ffd2            // $44AD  20 D2 FF  CHROUT
        iny                  // $44B0  C8
        jmp $44a8            // $44B1  4C A8 44
        lda #$20             // $44B4  A9 20
        cpy #$0c             // $44B6  C0 0C
        beq $44c1            // $44B8  F0 07
        jsr $ffd2            // $44BA  20 D2 FF  CHROUT
        iny                  // $44BD  C8
        jmp $44b4            // $44BE  4C B4 44
        lda $095f            // $44C1  AD 5F 09
        cmp #$05             // $44C4  C9 05
        bne $44d6            // $44C6  D0 0E
        lda #$1d             // $44C8  A9 1D
        jsr $ffd2            // $44CA  20 D2 FF  CHROUT
        ldy $0960            // $44CD  AC 60 09
        lda $ce00,y          // $44D0  B9 00 CE
        jsr $ffd2            // $44D3  20 D2 FF  CHROUT
        lda #$1e             // $44D6  A9 1E
        jsr $ffd2            // $44D8  20 D2 FF  CHROUT
        lda #$0d             // $44DB  A9 0D
        jsr $ffd2            // $44DD  20 D2 FF  CHROUT
        ldy $095f            // $44E0  AC 5F 09
        iny                  // $44E3  C8
        cpy #$0a             // $44E4  C0 0A
        beq $44f2            // $44E6  F0 0A
        sty $095f            // $44E8  8C 5F 09
        ldy $0960            // $44EB  AC 60 09
        iny                  // $44EE  C8
        jmp $442a            // $44EF  4C 2A 44
        ldy #$00             // $44F2  A0 00
        lda #$91             // $44F4  A9 91
        jsr $ffd2            // $44F6  20 D2 FF  CHROUT
        iny                  // $44F9  C8
        cpy #$0b             // $44FA  C0 0B
        bne $44f4            // $44FC  D0 F6
        lda #$1e             // $44FE  A9 1E
        jsr $ffd2            // $4500  20 D2 FF  CHROUT
        lda #$0d             // $4503  A9 0D
        jsr $ffd2            // $4505  20 D2 FF  CHROUT
        lda #$00             // $4508  A9 00
        sta $c6              // $450A  85 C6
        lda $91              // $450C  A5 91
        cmp #$df             // $450E  C9 DF
        bne $4523            // $4510  D0 11
        lda $42e3            // $4512  AD E3 42
        beq $451f            // $4515  F0 08
        lda #$00             // $4517  A9 00
        sta $42e3            // $4519  8D E3 42
        jmp $42e4            // $451C  4C E4 42
        lda #$80             // $451F  A9 80
        bne $4519            // $4521  D0 F6
        jsr $ffe4            // $4523  20 E4 FF  GETIN
        cmp #$00             // $4526  C9 00
        beq $450c            // $4528  F0 E2
        sta $08ef            // $452A  8D EF 08
        lda #$00             // $452D  A9 00
        sta $c6              // $452F  85 C6
        sta $0962            // $4531  8D 62 09
        lda $08ef            // $4534  AD EF 08
        cmp #$85             // $4537  C9 85
        bne $4554            // $4539  D0 19
        ldx $0819            // $453B  AE 19 08
        stx $08ee            // $453E  8E EE 08
        jsr $3850            // $4541  20 50 38
        ldy #$00             // $4544  A0 00
        lda $08d9,y          // $4546  B9 D9 08
        sta $0880,y          // $4549  99 80 08
        iny                  // $454C  C8
        cmp #$00             // $454D  C9 00
        bne $4546            // $454F  D0 F5
        jmp $488d            // $4551  4C 8D 48
        cmp #$50             // $4554  C9 50
        bne $455b            // $4556  D0 03
        jmp $4695            // $4558  4C 95 46
        cmp #$2c             // $455B  C9 2C
        bne $4581            // $455D  D0 22
        ldy $097f            // $455F  AC 7F 09
        cpy #$80             // $4562  C0 80
        beq $4569            // $4564  F0 03
        jmp $4508            // $4566  4C 08 45
        sta $1715            // $4569  8D 15 17
        sty $1716            // $456C  8C 16 17
        jsr $535e            // $456F  20 5E 53
        lda $0985            // $4572  AD 85 09
        sta $0982            // $4575  8D 82 09
        lda $0986            // $4578  AD 86 09
        sta $0983            // $457B  8D 83 09
        jmp $46a2            // $457E  4C A2 46
        cmp #$2e             // $4581  C9 2E
        bne $45a7            // $4583  D0 22
        ldy $097f            // $4585  AC 7F 09
        cpy #$80             // $4588  C0 80
        beq $458f            // $458A  F0 03
        jmp $4508            // $458C  4C 08 45
        sta $1715            // $458F  8D 15 17
        sty $1716            // $4592  8C 16 17
        jsr $535e            // $4595  20 5E 53
        lda $0982            // $4598  AD 82 09
        sta $0985            // $459B  8D 85 09
        lda $0983            // $459E  AD 83 09
        sta $0986            // $45A1  8D 86 09
        jmp $46a2            // $45A4  4C A2 46
        cmp #$91             // $45A7  C9 91
        bne $45ae            // $45A9  D0 03
        jmp $4859            // $45AB  4C 59 48
        cmp #$11             // $45AE  C9 11
        bne $45b5            // $45B0  D0 03
        jmp $486c            // $45B2  4C 6C 48
        cmp #$13             // $45B5  C9 13
        bne $45c1            // $45B7  D0 08
        lda #$05             // $45B9  A9 05
        sta $0819            // $45BB  8D 19 08
        jmp $441d            // $45BE  4C 1D 44
        cmp #$93             // $45C1  C9 93
        bne $45d4            // $45C3  D0 0F
        ldx $081a            // $45C5  AE 1A 08
        dex                  // $45C8  CA
        dex                  // $45C9  CA
        dex                  // $45CA  CA
        dex                  // $45CB  CA
        dex                  // $45CC  CA
        dex                  // $45CD  CA
        stx $0819            // $45CE  8E 19 08
        jmp $441d            // $45D1  4C 1D 44
        cmp #$2b             // $45D4  C9 2B
        beq $45db            // $45D6  F0 03
        jmp $45fc            // $45D8  4C FC 45
        ldx $081a            // $45DB  AE 1A 08
        ldy #$00             // $45DE  A0 00
        dex                  // $45E0  CA
        iny                  // $45E1  C8
        cpy #$0b             // $45E2  C0 0B
        bne $45e0            // $45E4  D0 FA
        clc                  // $45E6  18
        txa                  // $45E7  8A
        cmp $0819            // $45E8  CD 19 08
        bcs $45f0            // $45EB  B0 03
        jmp $4508            // $45ED  4C 08 45
        lda #$05             // $45F0  A9 05
        clc                  // $45F2  18
        adc $0819            // $45F3  6D 19 08
        sta $0819            // $45F6  8D 19 08
        jmp $441d            // $45F9  4C 1D 44
        cmp #$2d             // $45FC  C9 2D
        bne $4618            // $45FE  D0 18
        lda $0819            // $4600  AD 19 08
        cmp #$0a             // $4603  C9 0A
        bcs $460a            // $4605  B0 03
        jmp $4508            // $4607  4C 08 45
        ldx $0819            // $460A  AE 19 08
        dex                  // $460D  CA
        dex                  // $460E  CA
        dex                  // $460F  CA
        dex                  // $4610  CA
        dex                  // $4611  CA
        stx $0819            // $4612  8E 19 08
        jmp $441d            // $4615  4C 1D 44
        cmp #$86             // $4618  C9 86
        bne $4627            // $461A  D0 0B
        lda #$05             // $461C  A9 05
        sta $0819            // $461E  8D 19 08
        jsr $38bd            // $4621  20 BD 38
        jmp $42e7            // $4624  4C E7 42
        cmp #$87             // $4627  C9 87
        bne $4636            // $4629  D0 0B
        jsr $5122            // $462B  20 22 51
        lda #$00             // $462E  A9 00
        sta $0963            // $4630  8D 63 09
        jmp $3558            // $4633  4C 58 35
        cmp #$43             // $4636  C9 43
        bne $4640            // $4638  D0 06
        jsr $5122            // $463A  20 22 51
        jmp $428e            // $463D  4C 8E 42
        cmp #$44             // $4640  C9 44
        bne $464a            // $4642  D0 06
        jsr $5122            // $4644  20 22 51
        jmp $4135            // $4647  4C 35 41
        cmp #$5f             // $464A  C9 5F
        bne $4654            // $464C  D0 06
        jsr $5122            // $464E  20 22 51
        jmp $41ec            // $4651  4C EC 41
        cmp #$88             // $4654  C9 88
        bne $465e            // $4656  D0 06
        jsr $38bd            // $4658  20 BD 38
        jmp $42e7            // $465B  4C E7 42
        cmp #$8b             // $465E  C9 8B
        bne $4680            // $4660  D0 1E
        lda #$00             // $4662  A9 00
        sta $0963            // $4664  8D 63 09
        tay                  // $4667  A8
        lda $cc00,y          // $4668  B9 00 CC
        lsr a                // $466B  4A
        asl a                // $466C  0A
        sta $cc00,y          // $466D  99 00 CC
        lda #$00             // $4670  A9 00
        sta $cb00,y          // $4672  99 00 CB
        sta $378b            // $4675  8D 8B 37
        iny                  // $4678  C8
        cpy #$e6             // $4679  C0 E6
        bne $4668            // $467B  D0 EB
        jmp $441d            // $467D  4C 1D 44
        cmp #$8c             // $4680  C9 8C
        bne $468a            // $4682  D0 06
        jsr $5122            // $4684  20 22 51
        jmp $411d            // $4687  4C 1D 41
        cmp #$89             // $468A  C9 89
        bne $4691            // $468C  D0 03
        jmp $3925            // $468E  4C 25 39
        cmp #$52             // $4691  C9 52
        bne $46b0            // $4693  D0 1B
        lda $0963            // $4695  AD 63 09
        cmp #$80             // $4698  C9 80
        beq $469f            // $469A  F0 03
        jmp $4508            // $469C  4C 08 45
        jsr $535e            // $469F  20 5E 53
        jsr $5122            // $46A2  20 22 51
        lda #$80             // $46A5  A9 80
        sta $0962            // $46A7  8D 62 09
        jsr $4960            // $46AA  20 60 49
        jmp $4807            // $46AD  4C 07 48
        cmp #$0d             // $46B0  C9 0D
        bne $46b7            // $46B2  D0 03
        jmp $4833            // $46B4  4C 33 48
        cmp #$20             // $46B7  C9 20
        bne $46cb            // $46B9  D0 10
        ldy $0819            // $46BB  AC 19 08
        lda $ce00,y          // $46BE  B9 00 CE
        cmp #$2a             // $46C1  C9 2A
        bne $46c8            // $46C3  D0 03
        jmp $4508            // $46C5  4C 08 45
        jmp $5377            // $46C8  4C 77 53
        cmp #$31             // $46CB  C9 31
        beq $46f2            // $46CD  F0 23
        cmp #$32             // $46CF  C9 32
        beq $46f2            // $46D1  F0 1F
        cmp #$33             // $46D3  C9 33
        beq $46f2            // $46D5  F0 1B
        cmp #$34             // $46D7  C9 34
        beq $46f2            // $46D9  F0 17
        cmp #$35             // $46DB  C9 35
        beq $46f2            // $46DD  F0 13
        cmp #$36             // $46DF  C9 36
        beq $46f2            // $46E1  F0 0F
        cmp #$37             // $46E3  C9 37
        beq $46f2            // $46E5  F0 0B
        cmp #$38             // $46E7  C9 38
        beq $46f2            // $46E9  F0 07
        cmp #$39             // $46EB  C9 39
        beq $46f2            // $46ED  F0 03
        jmp $46fb            // $46EF  4C FB 46
        ldy $0819            // $46F2  AC 19 08
        sta $cd00,y          // $46F5  99 00 CD
        jmp $441d            // $46F8  4C 1D 44
        cmp #$4f             // $46FB  C9 4F
        bne $472e            // $46FD  D0 2F
        lda $0815            // $46FF  AD 15 08
        beq $4719            // $4702  F0 15
        lda #$00             // $4704  A9 00
        sta $0815            // $4706  8D 15 08
        lda #$01             // $4709  A9 01
        sta $d020            // $470B  8D 20 D0  border
        jsr $47e3            // $470E  20 E3 47
        lda #$00             // $4711  A9 00
        sta $d020            // $4713  8D 20 D0  border
        jmp $4508            // $4716  4C 08 45
        lda #$80             // $4719  A9 80
        sta $0815            // $471B  8D 15 08
        lda #$01             // $471E  A9 01
        sta $d021            // $4720  8D 21 D0  background
        jsr $47e3            // $4723  20 E3 47
        lda #$00             // $4726  A9 00
        sta $d021            // $4728  8D 21 D0  background
        jmp $4508            // $472B  4C 08 45
        ldy $42e3            // $472E  AC E3 42
        cpy #$00             // $4731  C0 00
        bne $4738            // $4733  D0 03
        jmp $4786            // $4735  4C 86 47
        cmp #$46             // $4738  C9 46
        bne $473f            // $473A  D0 03
        jmp $5894            // $473C  4C 94 58
        cmp #$53             // $473F  C9 53
        bne $4753            // $4741  D0 10
        ldy $01              // $4743  A4 01
        tya                  // $4745  98
        pha                  // $4746  48
        dey                  // $4747  88
        sty $01              // $4748  84 01
        jsr $b800            // $474A  20 00 B8
        pla                  // $474D  68
        sta $01              // $474E  85 01
        jmp $4508            // $4750  4C 08 45
        cmp #$49             // $4753  C9 49
        bne $475a            // $4755  D0 03
        jmp $58ed            // $4757  4C ED 58
        cmp #$58             // $475A  C9 58
        bne $4761            // $475C  D0 03
        jmp $5851            // $475E  4C 51 58
        cmp #$4d             // $4761  C9 4D
        bne $476b            // $4763  D0 06
        jsr $43bd            // $4765  20 BD 43
        jmp $4508            // $4768  4C 08 45
        cmp #$41             // $476B  C9 41
        bne $4775            // $476D  D0 06
        jsr $405c            // $476F  20 5C 40
        jmp $4508            // $4772  4C 08 45
        cmp #$4b             // $4775  C9 4B
        bne $477f            // $4777  D0 06
        jsr $4043            // $4779  20 43 40
        jmp $4508            // $477C  4C 08 45
        cmp #$4c             // $477F  C9 4C
        bne $47a1            // $4781  D0 1E
        jmp $5812            // $4783  4C 12 58
        cmp #$8a             // $4786  C9 8A
        bne $479e            // $4788  D0 14
        lda $0818            // $478A  AD 18 08
        beq $479a            // $478D  F0 0B
        lda #$00             // $478F  A9 00
        sta $0818            // $4791  8D 18 08
        jsr $43ec            // $4794  20 EC 43
        jmp $4508            // $4797  4C 08 45
        lda #$80             // $479A  A9 80
        bne $4791            // $479C  D0 F3
        jmp $4508            // $479E  4C 08 45
        cmp #$45             // $47A1  C9 45
        bne $47c5            // $47A3  D0 20
        ldx $09a9            // $47A5  AE A9 09
        ldy $09a8            // $47A8  AC A8 09
        inx                  // $47AB  E8
        cpx #$3a             // $47AC  E0 3A
        bne $47b9            // $47AE  D0 09
        ldx #$30             // $47B0  A2 30
        iny                  // $47B2  C8
        cpy #$3a             // $47B3  C0 3A
        bne $47b9            // $47B5  D0 02
        ldy #$30             // $47B7  A0 30
        sty $09a8            // $47B9  8C A8 09
        stx $09a9            // $47BC  8E A9 09
        jsr $47f2            // $47BF  20 F2 47
        jmp $4508            // $47C2  4C 08 45
        cmp #$c5             // $47C5  C9 C5
        bne $47e0            // $47C7  D0 17
        ldx $09a9            // $47C9  AE A9 09
        ldy $09a8            // $47CC  AC A8 09
        dex                  // $47CF  CA
        cpx #$2f             // $47D0  E0 2F
        bne $47b9            // $47D2  D0 E5
        ldx #$39             // $47D4  A2 39
        dey                  // $47D6  88
        cpy #$2f             // $47D7  C0 2F
        bne $47b9            // $47D9  D0 DE
        ldy #$39             // $47DB  A0 39
        jmp $47b9            // $47DD  4C B9 47
        jmp $4508            // $47E0  4C 08 45
        ldx #$00             // $47E3  A2 00
        ldy #$00             // $47E5  A0 00
        lda $28              // $47E7  A5 28
        sta $28              // $47E9  85 28
        iny                  // $47EB  C8
        bne $47e7            // $47EC  D0 F9
        inx                  // $47EE  E8
        bne $47e7            // $47EF  D0 F6
        rts                  // $47F1  60
        lda $09a8            // $47F2  AD A8 09
        sta $0651            // $47F5  8D 51 06
        lda #$0a             // $47F8  A9 0A
        sta $da51            // $47FA  8D 51 DA
        sta $da52            // $47FD  8D 52 DA
        lda $09a9            // $4800  AD A9 09
        sta $0652            // $4803  8D 52 06
        rts                  // $4806  60
        lda $08ef            // $4807  AD EF 08
        cmp #$87             // $480A  C9 87
        beq $4818            // $480C  F0 0A
        lda $0818            // $480E  AD 18 08
        beq $4818            // $4811  F0 05
        lda #$52             // $4813  A9 52
        jmp $4691            // $4815  4C 91 46
        lda $1717            // $4818  AD 17 17
        sta $0982            // $481B  8D 82 09
        lda $1718            // $481E  AD 18 17
        sta $0983            // $4821  8D 83 09
        lda $1719            // $4824  AD 19 17
        sta $0985            // $4827  8D 85 09
        lda $171a            // $482A  AD 1A 17
        sta $0986            // $482D  8D 86 09
        jmp $42e4            // $4830  4C E4 42
        ldy $0819            // $4833  AC 19 08
        lda $cc00,y          // $4836  B9 00 CC
        lsr a                // $4839  4A
        bcc $4846            // $483A  90 0A
        asl a                // $483C  0A
        sta $cc00,y          // $483D  99 00 CC
        jsr $5342            // $4840  20 42 53
        jmp $441d            // $4843  4C 1D 44
        sec                  // $4846  38
        rol a                // $4847  2A
        sta $cc00,y          // $4848  99 00 CC
        tya                  // $484B  98
        ldy $378b            // $484C  AC 8B 37
        sta $cb00,y          // $484F  99 00 CB
        iny                  // $4852  C8
        sty $378b            // $4853  8C 8B 37
        jmp $441d            // $4856  4C 1D 44
        ldy $0819            // $4859  AC 19 08
        dey                  // $485C  88
        cpy #$04             // $485D  C0 04
        bne $4866            // $485F  D0 05
        ldy #$05             // $4861  A0 05
        jmp $4508            // $4863  4C 08 45
        sty $0819            // $4866  8C 19 08
        jmp $441d            // $4869  4C 1D 44
        ldy $0819            // $486C  AC 19 08
        iny                  // $486F  C8
        ldx $081a            // $4870  AE 1A 08
        dex                  // $4873  CA
        dex                  // $4874  CA
        dex                  // $4875  CA
        dex                  // $4876  CA
        dex                  // $4877  CA
        stx $08d6            // $4878  8E D6 08
        cpy $08d6            // $487B  CC D6 08
        bne $4887            // $487E  D0 07
        dex                  // $4880  CA
        stx $0819            // $4881  8E 19 08
        jmp $4508            // $4884  4C 08 45
        sty $0819            // $4887  8C 19 08
        jmp $441d            // $488A  4C 1D 44
        ldy #$00             // $488D  A0 00
        lda $056b,y          // $488F  B9 6B 05
        clc                  // $4892  18
        cmp #$80             // $4893  C9 80
        bcs $48a0            // $4895  B0 09
        clc                  // $4897  18
        adc #$80             // $4898  69 80
        sta $056b,y          // $489A  99 6B 05
        jmp $48a6            // $489D  4C A6 48
        sec                  // $48A0  38
        sbc #$80             // $48A1  E9 80
        sta $056b,y          // $48A3  99 6B 05
        iny                  // $48A6  C8
        cpy #$0c             // $48A7  C0 0C
        bne $488f            // $48A9  D0 E4
        lda #$01             // $48AB  A9 01
        sta $07f6            // $48AD  8D F6 07
        ldx #$00             // $48B0  A2 00
        ldy #$00             // $48B2  A0 00
        lda $28              // $48B4  A5 28
        sta $28              // $48B6  85 28
        iny                  // $48B8  C8
        bne $48b4            // $48B9  D0 F9
        inx                  // $48BB  E8
        bne $48b4            // $48BC  D0 F6
        jsr $20c3            // $48BE  20 C3 20
        lda #$80             // $48C1  A9 80
        sta $38bc            // $48C3  8D BC 38
        jsr $4960            // $48C6  20 60 49
        lda #$00             // $48C9  A9 00
        sta $38bc            // $48CB  8D BC 38
        lda $08ef            // $48CE  AD EF 08
        cmp #$87             // $48D1  C9 87
        bne $48d8            // $48D3  D0 03
        jmp $42e4            // $48D5  4C E4 42
        lda $0818            // $48D8  AD 18 08
        cmp #$80             // $48DB  C9 80
        beq $48e2            // $48DD  F0 03
        jmp $42e4            // $48DF  4C E4 42
        lda #$52             // $48E2  A9 52
        jmp $4691            // $48E4  4C 91 46
        ldy $08ee            // $48E7  AC EE 08
        lda $cc00,y          // $48EA  B9 00 CC
        lsr a                // $48ED  4A
        lsr a                // $48EE  4A
        lsr a                // $48EF  4A
        lsr a                // $48F0  4A
        lsr a                // $48F1  4A
        bcs $48fa            // $48F2  B0 06
        lda #$00             // $48F4  A9 00
        sta $07ed            // $48F6  8D ED 07
        rts                  // $48F9  60
        lda #$80             // $48FA  A9 80
        sta $07ed            // $48FC  8D ED 07
        ldy #$00             // $48FF  A0 00
        lda #$05             // $4901  A9 05
        sta $db4b,y          // $4903  99 4B DB
        iny                  // $4906  C8
        cpy #$22             // $4907  C0 22
        bne $4903            // $4909  D0 F8
        jsr $1160            // $490B  20 60 11
        rts                  // $490E  60
        stx $08d6            // $490F  8E D6 08
        lda #$00             // $4912  A9 00
        sta $08d7            // $4914  8D D7 08
        sta $08d8            // $4917  8D D8 08
        tay                  // $491A  A8
        clc                  // $491B  18
        lda #$0f             // $491C  A9 0F
        adc $08d7            // $491E  6D D7 08
        sta $08d7            // $4921  8D D7 08
        lda #$00             // $4924  A9 00
        adc $08d8            // $4926  6D D8 08
        sta $08d8            // $4929  8D D8 08
        iny                  // $492C  C8
        cpy $08d6            // $492D  CC D6 08
        bne $491b            // $4930  D0 E9
        clc                  // $4932  18
        lda #$00             // $4933  A9 00
        adc $08d7            // $4935  6D D7 08
        sta $63              // $4938  85 63
        lda #$ec             // $493A  A9 EC
        adc $08d8            // $493C  6D D8 08
        sta $64              // $493F  85 64
        lda $01              // $4941  A5 01
        tax                  // $4943  AA
        sei                  // $4944  78
        lda #$00             // $4945  A9 00
        sta $01              // $4947  85 01
        ldy #$00             // $4949  A0 00
        lda ($63),y          // $494B  B1 63
        sta $0968,y          // $494D  99 68 09
        iny                  // $4950  C8
        cmp #$00             // $4951  C9 00
        bne $494b            // $4953  D0 F6
        txa                  // $4955  8A
        sta $01              // $4956  85 01
        cli                  // $4958  58
        rts                  // $4959  60
        // data $495A-$495F (6 bytes)
        .byte $13,$8E,$01,$10,$11,$00
        lda #$00             // $4960  A9 00
        sta $d020            // $4962  8D 20 D0  border
        sta $d021            // $4965  8D 21 D0  background
        tay                  // $4968  A8
        sta $0839,y          // $4969  99 39 08
        sta $0d2e,y          // $496C  99 2E 0D
        iny                  // $496F  C8
        cpy #$06             // $4970  C0 06
        bne $4969            // $4972  D0 F5
        ldx #$5a             // $4974  A2 5A
        ldy #$49             // $4976  A0 49
        jsr $378c            // $4978  20 8C 37
        lda #$d4             // $497B  A9 D4
        sta $36f7            // $497D  8D F7 36
        lda #$d8             // $4980  A9 D8
        sta $36fc            // $4982  8D FC 36
        sei                  // $4985  78
        ldx $01              // $4986  A6 01
        lda #$d0             // $4988  A9 D0
        sta $4998            // $498A  8D 98 49
        lda #$04             // $498D  A9 04
        sta $499b            // $498F  8D 9B 49
        ldy #$00             // $4992  A0 00
        sty $01              // $4994  84 01
        lda $d000,y          // $4996  B9 00 D0
        sta $0400,y          // $4999  99 00 04  screen RAM
        iny                  // $499C  C8
        bne $4996            // $499D  D0 F7
        inc $4998            // $499F  EE 98 49
        inc $499b            // $49A2  EE 9B 49
        lda $4998            // $49A5  AD 98 49
        cmp #$d3             // $49A8  C9 D3
        bne $4996            // $49AA  D0 EA
        ldy #$00             // $49AC  A0 00
        lda $d300,y          // $49AE  B9 00 D3
        sta $0700,y          // $49B1  99 00 07
        iny                  // $49B4  C8
        cpy #$e8             // $49B5  C0 E8
        bne $49ae            // $49B7  D0 F5
        stx $01              // $49B9  86 01
        lda $0962            // $49BB  AD 62 09
        cmp #$80             // $49BE  C9 80
        beq $49c7            // $49C0  F0 05
        lda $38bc            // $49C2  AD BC 38
        bne $49cd            // $49C5  D0 06
        jsr $36d8            // $49C7  20 D8 36
        jmp $49d2            // $49CA  4C D2 49
        ldy #$00             // $49CD  A0 00
        jsr $36f1            // $49CF  20 F1 36
        ldx #$52             // $49D2  A2 52
        ldy #$c2             // $49D4  A0 C2
        jsr $378c            // $49D6  20 8C 37
        lda #$30             // $49D9  A9 30
        sta $08f4            // $49DB  8D F4 08
        lda #$3a             // $49DE  A9 3A
        sta $08f5            // $49E0  8D F5 08
        ldy #$00             // $49E3  A0 00
        lda $0880,y          // $49E5  B9 80 08
        sta $08f6,y          // $49E8  99 F6 08
        beq $49f4            // $49EB  F0 07
        jsr $ffd2            // $49ED  20 D2 FF  CHROUT
        iny                  // $49F0  C8
        jmp $49e5            // $49F1  4C E5 49
        lda #$2e             // $49F4  A9 2E
        sta $08f6,y          // $49F6  99 F6 08
        iny                  // $49F9  C8
        iny                  // $49FA  C8
        iny                  // $49FB  C8
        sty $09a7            // $49FC  8C A7 09
        lda #$0d             // $49FF  A9 0D
        jsr $ffd2            // $4A01  20 D2 FF  CHROUT
        lda $0962            // $4A04  AD 62 09
        beq $4a0c            // $4A07  F0 03
        jmp $4a87            // $4A09  4C 87 4A
        lda #$40             // $4A0C  A9 40
        sta $0917            // $4A0E  8D 17 09
        sta $0985            // $4A11  8D 85 09
        lda #$59             // $4A14  A9 59
        sta $0918            // $4A16  8D 18 09
        sta $0986            // $4A19  8D 86 09
        lda #$00             // $4A1C  A9 00
        sta $097f            // $4A1E  8D 7F 09
        sta $0981            // $4A21  8D 81 09
        sta $07ed            // $4A24  8D ED 07
        jmp $520e            // $4A27  4C 0E 52
        jsr $56d5            // $4A2A  20 D5 56
        ldy #$00             // $4A2D  A0 00
        lda #$0e             // $4A2F  A9 0E
        sta $dafb,y          // $4A31  99 FB DA
        iny                  // $4A34  C8
        cpy #$22             // $4A35  C0 22
        bne $4a31            // $4A37  D0 F8
        lda #$10             // $4A39  A9 10
        sta $0981            // $4A3B  8D 81 09
        jsr $40bc            // $4A3E  20 BC 40
        lda $0919            // $4A41  AD 19 09
        cmp #$63             // $4A44  C9 63
        bne $4a4e            // $4A46  D0 06
        lda #$00             // $4A48  A9 00
        sta $0963            // $4A4A  8D 63 09
        rts                  // $4A4D  60
        lda #$80             // $4A4E  A9 80
        sta $0963            // $4A50  8D 63 09
        lda $0811            // $4A53  AD 11 08
        cmp #$cf             // $4A56  C9 CF
        beq $4a5d            // $4A58  F0 03
        jsr $523f            // $4A5A  20 3F 52
        lda #$0f             // $4A5D  A9 0F
        ldx $098a            // $4A5F  AE 8A 09
        ldy #$0f             // $4A62  A0 0F
        jsr $ffba            // $4A64  20 BA FF  SETLFS
        lda #$00             // $4A67  A9 00
        jsr $ffbd            // $4A69  20 BD FF  SETNAM
        jsr $ffc0            // $4A6C  20 C0 FF  OPEN
        jsr $48e7            // $4A6F  20 E7 48
        ldx #$0f             // $4A72  A2 0F
        jsr $ffc6            // $4A74  20 C6 FF  CHKIN
        ldy #$00             // $4A77  A0 00
        jsr $ffe4            // $4A79  20 E4 FF  GETIN
        iny                  // $4A7C  C8
        bne $4a79            // $4A7D  D0 FA
        lda #$0f             // $4A7F  A9 0F
        jsr $ffc3            // $4A81  20 C3 FF  CLOSE
        jsr $ffe7            // $4A84  20 E7 FF
        ldy #$00             // $4A87  A0 00
        lda #$20             // $4A89  A9 20
        sta $06ab,y          // $4A8B  99 AB 06
        sta $06d3,y          // $4A8E  99 D3 06
        sta $06fb,y          // $4A91  99 FB 06
        sta $0723,y          // $4A94  99 23 07
        sta $074b,y          // $4A97  99 4B 07
        iny                  // $4A9A  C8
        cpy #$21             // $4A9B  C0 21
        bne $4a8b            // $4A9D  D0 EC
        lda $0962            // $4A9F  AD 62 09
        beq $4aa4            // $4AA2  F0 00
        ldx #$0c             // $4AA4  A2 0C
        ldy #$c0             // $4AA6  A0 C0
        jsr $378c            // $4AA8  20 8C 37
        jsr $4e4f            // $4AAB  20 4F 4E
        lda $097f            // $4AAE  AD 7F 09
        cmp #$80             // $4AB1  C9 80
        bne $4abd            // $4AB3  D0 08
        lda #$cf             // $4AB5  A9 CF
        sta $0334            // $4AB7  8D 34 03
        jsr $4e4f            // $4ABA  20 4F 4E
        ldx $0985            // $4ABD  AE 85 09
        ldy $0986            // $4AC0  AC 86 09
        jsr $21ab            // $4AC3  20 AB 21
        dec $01              // $4AC6  C6 01
        stx $67              // $4AC8  86 67
        sty $68              // $4ACA  84 68
        lda $097f            // $4ACC  AD 7F 09
        cmp #$80             // $4ACF  C9 80
        bne $4adc            // $4AD1  D0 09
        ldx $0982            // $4AD3  AE 82 09
        ldy $0983            // $4AD6  AC 83 09
        jsr $341c            // $4AD9  20 1C 34
        lda #$00             // $4ADC  A9 00
        sta $097e            // $4ADE  8D 7E 09
        lda #$80             // $4AE1  A9 80
        sta $0964            // $4AE3  8D 64 09
        sta $d412            // $4AE6  8D 12 D4
        lda #$ff             // $4AE9  A9 FF
        sta $d40e            // $4AEB  8D 0E D4
        sta $d40f            // $4AEE  8D 0F D4
        ldy #$00             // $4AF1  A0 00
        lda $d41b            // $4AF3  AD 1B D4
        and #$0f             // $4AF6  29 0F
        cmp #$00             // $4AF8  C9 00
        beq $4af3            // $4AFA  F0 F7
        sta $0286            // $4AFC  8D 86 02
        lda ($67),y          // $4AFF  B1 67
        bne $4b12            // $4B01  D0 0F
        tya                  // $4B03  98
        clc                  // $4B04  18
        adc $67              // $4B05  65 67
        sta $67              // $4B07  85 67
        lda #$00             // $4B09  A9 00
        adc $68              // $4B0B  65 68
        sta $68              // $4B0D  85 68
        jmp $4b84            // $4B0F  4C 84 4B
        clc                  // $4B12  18
        cmp #$60             // $4B13  C9 60
        bcs $4b20            // $4B15  B0 09
        clc                  // $4B17  18
        cmp #$1f             // $4B18  C9 1F
        bcs $4b27            // $4B1A  B0 0B
        cmp #$0d             // $4B1C  C9 0D
        beq $4b27            // $4B1E  F0 07
        pha                  // $4B20  48
        lda #$00             // $4B21  A9 00
        sta $0964            // $4B23  8D 64 09
        pla                  // $4B26  68
        cmp #$90             // $4B27  C9 90
        bne $4b2d            // $4B29  D0 02
        lda #$05             // $4B2B  A9 05
        jsr $ffd2            // $4B2D  20 D2 FF  CHROUT
        lda ($67),y          // $4B30  B1 67
        cmp #$0d             // $4B32  C9 0D
        bne $4b5d            // $4B34  D0 27
        ldx $097e            // $4B36  AE 7E 09
        inx                  // $4B39  E8
        stx $097e            // $4B3A  8E 7E 09
        cpx #$05             // $4B3D  E0 05
        bne $4b49            // $4B3F  D0 08
        iny                  // $4B41  C8
        lda #$00             // $4B42  A9 00
        sta ($67),y          // $4B44  91 67
        jmp $4aff            // $4B46  4C FF 4A
        lda #$1d             // $4B49  A9 1D
        jsr $ffd2            // $4B4B  20 D2 FF  CHROUT
        lda #$1d             // $4B4E  A9 1D
        jsr $ffd2            // $4B50  20 D2 FF  CHROUT
        lda #$1d             // $4B53  A9 1D
        jsr $ffd2            // $4B55  20 D2 FF  CHROUT
        lda #$1d             // $4B58  A9 1D
        jsr $ffd2            // $4B5A  20 D2 FF  CHROUT
        lda ($67),y          // $4B5D  B1 67
        cmp #$0d             // $4B5F  C9 0D
        bne $4b76            // $4B61  D0 13
        lda $0964            // $4B63  AD 64 09
        beq $4b76            // $4B66  F0 0E
        iny                  // $4B68  C8
        beq $4b6e            // $4B69  F0 03
        jmp $4af3            // $4B6B  4C F3 4A
        ldx $68              // $4B6E  A6 68
        inx                  // $4B70  E8
        stx $68              // $4B71  86 68
        jmp $4af3            // $4B73  4C F3 4A
        iny                  // $4B76  C8
        beq $4b7c            // $4B77  F0 03
        jmp $4aff            // $4B79  4C FF 4A
        ldx $68              // $4B7C  A6 68
        inx                  // $4B7E  E8
        stx $68              // $4B7F  86 68
        jmp $4aff            // $4B81  4C FF 4A
        ldy #$00             // $4B84  A0 00
        lda #$2d             // $4B86  A9 2D
        sta $0d46,y          // $4B88  99 46 0D
        sta $0d49,y          // $4B8B  99 49 0D
        iny                  // $4B8E  C8
        cpy #$03             // $4B8F  C0 03
        bne $4b86            // $4B91  D0 F3
        ldy $08ee            // $4B93  AC EE 08
        lda $cd00,y          // $4B96  B9 00 CD
        sta $0669            // $4B99  8D 69 06
        sec                  // $4B9C  38
        sbc #$30             // $4B9D  E9 30
        sta $097c            // $4B9F  8D 7C 09
        lda #$ff             // $4BA2  A9 FF
        sta $d015            // $4BA4  8D 15 D0
        lda $097f            // $4BA7  AD 7F 09
        beq $4bee            // $4BAA  F0 42
        lda $523e            // $4BAC  AD 3E 52
        bne $4bee            // $4BAF  D0 3D
        inc $01              // $4BB1  E6 01
        lda #$63             // $4BB3  A9 63
        sta $02              // $4BB5  85 02
        ldy #$00             // $4BB7  A0 00
        lda $c000,y          // $4BB9  B9 00 C0
        sta $0679,y          // $4BBC  99 79 06
        lda $c006,y          // $4BBF  B9 06 C0
        sta $0659,y          // $4BC2  99 59 06
        iny                  // $4BC5  C8
        cpy #$06             // $4BC6  C0 06
        bne $4bb9            // $4BC8  D0 EF
        lda $07ed            // $4BCA  AD ED 07
        cmp #$80             // $4BCD  C9 80
        beq $4bd6            // $4BCF  F0 05
        lda $0984            // $4BD1  AD 84 09
        beq $4be8            // $4BD4  F0 12
        lda #$00             // $4BD6  A9 00
        sta $097d            // $4BD8  8D 7D 09
        jsr $47e3            // $4BDB  20 E3 47
        inc $097d            // $4BDE  EE 7D 09
        ldy $097d            // $4BE1  AC 7D 09
        cpy #$05             // $4BE4  C0 05
        bne $4bdb            // $4BE6  D0 F3
        jsr $4e4f            // $4BE8  20 4F 4E
        jmp $4e9e            // $4BEB  4C 9E 4E
        ldx $08ee            // $4BEE  AE EE 08
        jsr $490f            // $4BF1  20 0F 49
        ldx #$01             // $4BF4  A2 01
        lda #$4d             // $4BF6  A9 4D
        sta $08f4            // $4BF8  8D F4 08
        ldy #$01             // $4BFB  A0 01
        lda ($67),y          // $4BFD  B1 67
        cmp #$4d             // $4BFF  C9 4D
        bne $4c15            // $4C01  D0 12
        iny                  // $4C03  C8
        lda ($67),y          // $4C04  B1 67
        cmp #$41             // $4C06  C9 41
        bne $4c15            // $4C08  D0 0B
        iny                  // $4C0A  C8
        lda ($67),y          // $4C0B  B1 67
        cmp #$44             // $4C0D  C9 44
        bne $4c15            // $4C0F  D0 04
        iny                  // $4C11  C8
        jmp $4c18            // $4C12  4C 18 4C
        jmp $4c44            // $4C15  4C 44 4C
        ldx #$00             // $4C18  A2 00
        lda $081b,x          // $4C1A  BD 1B 08
        sta $0968,x          // $4C1D  9D 68 09
        lda ($67),y          // $4C20  B1 67
        sta $081b,x          // $4C22  9D 1B 08
        inx                  // $4C25  E8
        iny                  // $4C26  C8
        cpx #$0e             // $4C27  E0 0E
        bne $4c1a            // $4C29  D0 EF
        ldy $08ee            // $4C2B  AC EE 08
        lda $081b            // $4C2E  AD 1B 08
        sta $ce00,y          // $4C31  99 00 CE
        jsr $3810            // $4C34  20 10 38
        ldy #$00             // $4C37  A0 00
        lda $0968,y          // $4C39  B9 68 09
        sta $081b,y          // $4C3C  99 1B 08
        iny                  // $4C3F  C8
        cpy #$0e             // $4C40  C0 0E
        bne $4c39            // $4C42  D0 F5
        ldx $08ee            // $4C44  AE EE 08
        jsr $490f            // $4C47  20 0F 49
        inc $01              // $4C4A  E6 01
        lda $0811            // $4C4C  AD 11 08
        cmp #$cf             // $4C4F  C9 CF
        bne $4c60            // $4C51  D0 0D
        lda #$00             // $4C53  A9 00
        sta $02              // $4C55  85 02
        sta $523e            // $4C57  8D 3E 52
        sta $097f            // $4C5A  8D 7F 09
        jmp $4bca            // $4C5D  4C CA 4B
        ldy $08ee            // $4C60  AC EE 08
        lda $ce00,y          // $4C63  B9 00 CE
        cmp #$41             // $4C66  C9 41
        bcs $4c7a            // $4C68  B0 10
        lda #$80             // $4C6A  A9 80
        sta $523e            // $4C6C  8D 3E 52
        lda #$cf             // $4C6F  A9 CF
        sta $0334            // $4C71  8D 34 03
        jsr $4e4f            // $4C74  20 4F 4E
        jmp $4d3d            // $4C77  4C 3D 4D
        lda $0817            // $4C7A  AD 17 08
        cmp #$7b             // $4C7D  C9 7B
        beq $4c84            // $4C7F  F0 03
        jmp $4d13            // $4C81  4C 13 4D
        lda #$7b             // $4C84  A9 7B
        sta $02              // $4C86  85 02
        lda #$00             // $4C88  A9 00
        sta $523e            // $4C8A  8D 3E 52
        sta $097f            // $4C8D  8D 7F 09
        lda $0337            // $4C90  AD 37 03
        sta $0334            // $4C93  8D 34 03
        jsr $4e4f            // $4C96  20 4F 4E
        ldy #$01             // $4C99  A0 01
        lda $0968,y          // $4C9B  B9 68 09
        sta $07ee            // $4C9E  8D EE 07
        ldy #$04             // $4CA1  A0 04
        lda $0968,y          // $4CA3  B9 68 09
        sta $07ef            // $4CA6  8D EF 07
        ldy #$07             // $4CA9  A0 07
        lda $0968,y          // $4CAB  B9 68 09
        sta $07f0            // $4CAE  8D F0 07
        ldy #$02             // $4CB1  A0 02
        jsr $4f92            // $4CB3  20 92 4F
        sta $07f2            // $4CB6  8D F2 07
        ldy #$05             // $4CB9  A0 05
        jsr $4f92            // $4CBB  20 92 4F
        sta $07f3            // $4CBE  8D F3 07
        ldy #$08             // $4CC1  A0 08
        jsr $4f92            // $4CC3  20 92 4F
        sta $07f4            // $4CC6  8D F4 07
        ldy #$00             // $4CC9  A0 00
        lda $07f2,y          // $4CCB  B9 F2 07
        sta $0d3d,y          // $4CCE  99 3D 0D
        iny                  // $4CD1  C8
        cpy #$03             // $4CD2  C0 03
        bne $4ccb            // $4CD4  D0 F5
        ldx #$0a             // $4CD6  A2 0A
        ldy #$01             // $4CD8  A0 01
        lda $0968,x          // $4CDA  BD 68 09
        cmp #$4c             // $4CDD  C9 4C
        beq $4cef            // $4CDF  F0 0E
        lda $0811            // $4CE1  AD 11 08
        sta $0d33,y          // $4CE4  99 33 0D
        lda #$d4             // $4CE7  A9 D4
        sta $0d39,y          // $4CE9  99 39 0D
        jmp $4cfa            // $4CEC  4C FA 4C
        lda #$d4             // $4CEF  A9 D4
        sta $0d33,y          // $4CF1  99 33 0D
        lda $0811            // $4CF4  AD 11 08
        sta $0d39,y          // $4CF7  99 39 0D
        inx                  // $4CFA  E8
        iny                  // $4CFB  C8
        cpy #$04             // $4CFC  C0 04
        bne $4cda            // $4CFE  D0 DA
        ldy #$00             // $4D00  A0 00
        lda $c000,y          // $4D02  B9 00 C0
        sta $0659,y          // $4D05  99 59 06
        sta $0679,y          // $4D08  99 79 06
        iny                  // $4D0B  C8
        cpy #$06             // $4D0C  C0 06
        bne $4d02            // $4D0E  D0 F2
        jmp $4bca            // $4D10  4C CA 4B
        ldy $08ee            // $4D13  AC EE 08
        lda $ce00,y          // $4D16  B9 00 CE
        cmp #$53             // $4D19  C9 53
        bne $4d20            // $4D1B  D0 03
        jmp $4c84            // $4D1D  4C 84 4C
        lda #$00             // $4D20  A9 00
        sta $02              // $4D22  85 02
        lda $09a8            // $4D24  AD A8 09
        cmp #$30             // $4D27  C9 30
        bne $4d3d            // $4D29  D0 12
        lda $09a9            // $4D2B  AD A9 09
        cmp #$30             // $4D2E  C9 30
        bne $4d3d            // $4D30  D0 0B
        lda #$00             // $4D32  A9 00
        sta $523e            // $4D34  8D 3E 52
        sta $097f            // $4D37  8D 7F 09
        jmp $4bca            // $4D3A  4C CA 4B
        lda #$80             // $4D3D  A9 80
        sta $097f            // $4D3F  8D 7F 09
        lda #$63             // $4D42  A9 63
        sta $02              // $4D44  85 02
        ldx $0982            // $4D46  AE 82 09
        ldy $0983            // $4D49  AC 83 09
        jsr $341c            // $4D4C  20 1C 34
        ldy #$00             // $4D4F  A0 00
        lda $c000,y          // $4D51  B9 00 C0
        sta $0679,y          // $4D54  99 79 06
        lda $4d6d,y          // $4D57  B9 6D 4D
        sta $0659,y          // $4D5A  99 59 06
        iny                  // $4D5D  C8
        cpy #$06             // $4D5E  C0 06
        bne $4d51            // $4D60  D0 EF
        lda #$cf             // $4D62  A9 CF
        sta $0334            // $4D64  8D 34 03
        jsr $4e4f            // $4D67  20 4F 4E
        jmp $4bca            // $4D6A  4C CA 4B
        // data $4D6D-$4D72 (6 bytes)
        .byte $05,$18,$10,$01,$0E,$04
        ldy #$00             // $4D73  A0 00
        tya                  // $4D75  98
        sta $3fc0,y          // $4D76  99 C0 3F
        sta $3f40,y          // $4D79  99 40 3F
        sta $3f80,y          // $4D7C  99 80 3F
        iny                  // $4D7F  C8
        cpy #$40             // $4D80  C0 40
        bne $4d76            // $4D82  D0 F2
        lda #$ff             // $4D84  A9 FF
        sta $07fb            // $4D86  8D FB 07
        sta $07fc            // $4D89  8D FC 07
        sta $07fd            // $4D8C  8D FD 07
        lda #$18             // $4D8F  A9 18
        sta $d00e            // $4D91  8D 0E D0
        lda #$5a             // $4D94  A9 5A
        sta $d00f            // $4D96  8D 0F D0
        sta $d00d            // $4D99  8D 0D D0
        lda #$40             // $4D9C  A9 40
        sta $d00c            // $4D9E  8D 0C D0
        lda #$2c             // $4DA1  A9 2C
        sta $d00a            // $4DA3  8D 0A D0
        lda #$18             // $4DA6  A9 18
        sta $d006            // $4DA8  8D 06 D0
        lda #$40             // $4DAB  A9 40
        sta $d008            // $4DAD  8D 08 D0
        lda #$44             // $4DB0  A9 44
        sta $d007            // $4DB2  8D 07 D0
        lda #$46             // $4DB5  A9 46
        sta $d009            // $4DB7  8D 09 D0
        lda #$55             // $4DBA  A9 55
        sta $d00b            // $4DBC  8D 0B D0
        lda #$03             // $4DBF  A9 03
        sta $0a57            // $4DC1  8D 57 0A
        sta $d027            // $4DC4  8D 27 D0
        lda #$0a             // $4DC7  A9 0A
        sta $0a58            // $4DC9  8D 58 0A
        sta $d028            // $4DCC  8D 28 D0
        lda #$05             // $4DCF  A9 05
        sta $0a59            // $4DD1  8D 59 0A
        sta $d029            // $4DD4  8D 29 D0
        lda #$0a             // $4DD7  A9 0A
        sta $d02e            // $4DD9  8D 2E D0
        sta $d02d            // $4DDC  8D 2D D0
        lda #$03             // $4DDF  A9 03
        sta $d025            // $4DE1  8D 25 D0
        lda #$0d             // $4DE4  A9 0D
        sta $d026            // $4DE6  8D 26 D0
        lda #$c0             // $4DE9  A9 C0
        sta $d01c            // $4DEB  8D 1C D0
        lda $02              // $4DEE  A5 02
        cmp #$63             // $4DF0  C9 63
        beq $4e2c            // $4DF2  F0 38
        lda #$07             // $4DF4  A9 07
        sta $d017            // $4DF6  8D 17 D0
        lda #$f8             // $4DF9  A9 F8
        sta $d010            // $4DFB  8D 10 D0
        lda #$c0             // $4DFE  A9 C0
        sta $d01c            // $4E00  8D 1C D0
        lda #$01             // $4E03  A9 01
        sta $d02a            // $4E05  8D 2A D0
        lda #$01             // $4E08  A9 01
        sta $d02b            // $4E0A  8D 2B D0
        lda #$01             // $4E0D  A9 01
        sta $d02c            // $4E0F  8D 2C D0
        lda #$f2             // $4E12  A9 F2
        sta $07fb            // $4E14  8D FB 07
        lda #$ea             // $4E17  A9 EA
        sta $07fc            // $4E19  8D FC 07
        lda #$fc             // $4E1C  A9 FC
        sta $07fd            // $4E1E  8D FD 07
        lda #$fd             // $4E21  A9 FD
        sta $07fe            // $4E23  8D FE 07
        lda #$fe             // $4E26  A9 FE
        sta $07ff            // $4E28  8D FF 07
        rts                  // $4E2B  60
        lda #$c0             // $4E2C  A9 C0
        sta $d010            // $4E2E  8D 10 D0
        lda #$3f             // $4E31  A9 3F
        sta $d017            // $4E33  8D 17 D0
        lda #$07             // $4E36  A9 07
        sta $d02a            // $4E38  8D 2A D0
        sta $0a5a            // $4E3B  8D 5A 0A
        lda #$04             // $4E3E  A9 04
        sta $d02b            // $4E40  8D 2B D0
        sta $0a5b            // $4E43  8D 5B 0A
        lda #$0e             // $4E46  A9 0E
        sta $d02c            // $4E48  8D 2C D0
        sta $0a5c            // $4E4B  8D 5C 0A
        rts                  // $4E4E  60
        lda $0334            // $4E4F  AD 34 03
        sta $2231            // $4E52  8D 31 22
        sta $23dd            // $4E55  8D DD 23
        sta $2220            // $4E58  8D 20 22
        sta $23ce            // $4E5B  8D CE 23
        sta $2223            // $4E5E  8D 23 22
        sta $23d4            // $4E61  8D D4 23
        sta $223d            // $4E64  8D 3D 22
        sta $23e6            // $4E67  8D E6 23
        sta $24a3            // $4E6A  8D A3 24
        sta $24a6            // $4E6D  8D A6 24
        sta $24a9            // $4E70  8D A9 24
        lda $0337            // $4E73  AD 37 03
        sta $345a            // $4E76  8D 5A 34
        sta $3452            // $4E79  8D 52 34
        sta $3455            // $4E7C  8D 55 34
        sta $345d            // $4E7F  8D 5D 34
        sta $3209            // $4E82  8D 09 32
        sta $320c            // $4E85  8D 0C 32
        sta $32a3            // $4E88  8D A3 32
        sta $32a6            // $4E8B  8D A6 32
        sta $3218            // $4E8E  8D 18 32
        sta $32a9            // $4E91  8D A9 32
        sta $3212            // $4E94  8D 12 32
        sta $32ac            // $4E97  8D AC 32
        sta $32b2            // $4E9A  8D B2 32
        rts                  // $4E9D  60
        jsr $216e            // $4E9E  20 6E 21
        sei                  // $4EA1  78
        jsr $4d73            // $4EA2  20 73 4D
        lda $523e            // $4EA5  AD 3E 52
        bne $4eb0            // $4EA8  D0 06
        sta $09aa            // $4EAA  8D AA 09
        jmp $4eb3            // $4EAD  4C B3 4E
        jsr $4f6a            // $4EB0  20 6A 4F
        cli                  // $4EB3  58
        jsr $1281            // $4EB4  20 81 12
        lda $0984            // $4EB7  AD 84 09
        beq $4ec4            // $4EBA  F0 08
        lda $171b            // $4EBC  AD 1B 17
        bne $4ec4            // $4EBF  D0 03
        jsr $1b90            // $4EC1  20 90 1B
        jsr $ffe4            // $4EC4  20 E4 FF  GETIN
        ldy #$00             // $4EC7  A0 00
        sty $c6              // $4EC9  84 C6
        sty $0987            // $4ECB  8C 87 09
        sty $0988            // $4ECE  8C 88 09
        sta $08ef            // $4ED1  8D EF 08
        cmp #$00             // $4ED4  C9 00
        bne $4f06            // $4ED6  D0 2E
        lda $097c            // $4ED8  AD 7C 09
        cmp #$01             // $4EDB  C9 01
        beq $4f06            // $4EDD  F0 27
        tay                  // $4EDF  A8
        dey                  // $4EE0  88
        sty $097c            // $4EE1  8C 7C 09
        tya                  // $4EE4  98
        clc                  // $4EE5  18
        adc #$30             // $4EE6  69 30
        sta $0669            // $4EE8  8D 69 06
        ldx $0985            // $4EEB  AE 85 09
        ldy $0986            // $4EEE  AC 86 09
        jsr $21ab            // $4EF1  20 AB 21
        lda $02              // $4EF4  A5 02
        cmp #$63             // $4EF6  C9 63
        bne $4ea1            // $4EF8  D0 A7
        ldx $0982            // $4EFA  AE 82 09
        ldy $0983            // $4EFD  AC 83 09
        jsr $341c            // $4F00  20 1C 34
        jmp $4ea1            // $4F03  4C A1 4E
        jsr $2351            // $4F06  20 51 23
        ldy #$00             // $4F09  A0 00
        tya                  // $4F0B  98
        sta $d000,y          // $4F0C  99 00 D0
        iny                  // $4F0F  C8
        cpy #$10             // $4F10  C0 10
        bne $4f0c            // $4F12  D0 F8
        sta $d015            // $4F14  8D 15 D0
        ldy #$00             // $4F17  A0 00
        sta $d400,y          // $4F19  99 00 D4  SID v1
        ldx $0811            // $4F1C  AE 11 08
        cpx #$cf             // $4F1F  E0 CF
        beq $4f30            // $4F21  F0 0D
        cpx #$de             // $4F23  E0 DE
        beq $4f2d            // $4F25  F0 06
        sta $df00,y          // $4F27  99 00 DF
        jmp $4f30            // $4F2A  4C 30 4F
        sta $de00,y          // $4F2D  99 00 DE
        iny                  // $4F30  C8
        cpy #$19             // $4F31  C0 19
        bne $4f19            // $4F33  D0 E4
        lda $097f            // $4F35  AD 7F 09
        cmp #$80             // $4F38  C9 80
        beq $4f3d            // $4F3A  F0 01
        rts                  // $4F3C  60
        lda $0817            // $4F3D  AD 17 08
        sta $02              // $4F40  85 02
        lda $0337            // $4F42  AD 37 03
        sta $0334            // $4F45  8D 34 03
        rts                  // $4F48  60
        ldy #$00             // $4F49  A0 00
        tya                  // $4F4B  98
        sta $0061,y          // $4F4C  99 61 00
        sta $0069,y          // $4F4F  99 69 00
        iny                  // $4F52  C8
        cpy #$08             // $4F53  C0 08
        bne $4f4c            // $4F55  D0 F5
        lda #$87             // $4F57  A9 87
        sta $61              // $4F59  85 61
        sta $69              // $4F5B  85 69
        lda #$65             // $4F5D  A9 65
        sta $65              // $4F5F  85 65
        sta $6d              // $4F61  85 6D
        lda #$4c             // $4F63  A9 4C
        sta $66              // $4F65  85 66
        sta $6e              // $4F67  85 6E
        rts                  // $4F69  60
        lda $09a8            // $4F6A  AD A8 09
        sec                  // $4F6D  38
        sbc #$30             // $4F6E  E9 30
        sta $08ef            // $4F70  8D EF 08
        lda #$00             // $4F73  A9 00
        tay                  // $4F75  A8
        clc                  // $4F76  18
        adc $08ef            // $4F77  6D EF 08
        iny                  // $4F7A  C8
        cpy #$0a             // $4F7B  C0 0A
        bne $4f76            // $4F7D  D0 F7
        sta $08ef            // $4F7F  8D EF 08
        lda $09a9            // $4F82  AD A9 09
        sec                  // $4F85  38
        sbc #$30             // $4F86  E9 30
        adc $08ef            // $4F88  6D EF 08
        sta $09aa            // $4F8B  8D AA 09
        jsr $5010            // $4F8E  20 10 50
        rts                  // $4F91  60
        lda $0968,y          // $4F92  B9 68 09
        sec                  // $4F95  38
        sbc #$30             // $4F96  E9 30
        sta $08ef            // $4F98  8D EF 08
        lda #$00             // $4F9B  A9 00
        tax                  // $4F9D  AA
        clc                  // $4F9E  18
        adc $08ef            // $4F9F  6D EF 08
        inx                  // $4FA2  E8
        cpx #$0a             // $4FA3  E0 0A
        bne $4f9e            // $4FA5  D0 F7
        sta $08ef            // $4FA7  8D EF 08
        lda $0969,y          // $4FAA  B9 69 09
        sec                  // $4FAD  38
        sbc #$30             // $4FAE  E9 30
        clc                  // $4FB0  18
        adc $08ef            // $4FB1  6D EF 08
        rts                  // $4FB4  60
        ldy #$01             // $4FB5  A0 01
        lda #$20             // $4FB7  A9 20
        sta $0696,y          // $4FB9  99 96 06
        sta $06be,y          // $4FBC  99 BE 06
        sta $06e6,y          // $4FBF  99 E6 06
        sta $070e,y          // $4FC2  99 0E 07
        sta $0736,y          // $4FC5  99 36 07
        sta $075e,y          // $4FC8  99 5E 07
        lda $0829,y          // $4FCB  B9 29 08
        tax                  // $4FCE  AA
        lda #$2a             // $4FCF  A9 2A
        cpx #$00             // $4FD1  E0 00
        bne $4fde            // $4FD3  D0 09
        sta $0696,y          // $4FD5  99 96 06
        iny                  // $4FD8  C8
        cpy #$10             // $4FD9  C0 10
        bne $4fb7            // $4FDB  D0 DA
        rts                  // $4FDD  60
        cpx #$01             // $4FDE  E0 01
        bne $4fe8            // $4FE0  D0 06
        sta $06be,y          // $4FE2  99 BE 06
        jmp $4fd8            // $4FE5  4C D8 4F
        cpx #$02             // $4FE8  E0 02
        bne $4ff2            // $4FEA  D0 06
        sta $06e6,y          // $4FEC  99 E6 06
        jmp $4fd8            // $4FEF  4C D8 4F
        cpx #$03             // $4FF2  E0 03
        bne $4ffc            // $4FF4  D0 06
        sta $070e,y          // $4FF6  99 0E 07
        jmp $4fd8            // $4FF9  4C D8 4F
        cpx #$04             // $4FFC  E0 04
        bne $5006            // $4FFE  D0 06
        sta $0736,y          // $5000  99 36 07
        jmp $4fd8            // $5003  4C D8 4F
        cpx #$05             // $5006  E0 05
        bne $4fd8            // $5008  D0 CE
        sta $075e,y          // $500A  99 5E 07
        jmp $4fd8            // $500D  4C D8 4F
        lda $0968            // $5010  AD 68 09
        cmp #$4d             // $5013  C9 4D
        bne $5018            // $5015  D0 01
        rts                  // $5017  60
        cmp #$53             // $5018  C9 53
        beq $5017            // $501A  F0 FB
        sec                  // $501C  38
        sbc #$30             // $501D  E9 30
        sta $09aa            // $501F  8D AA 09
        ldy #$01             // $5022  A0 01
        jsr $5087            // $5024  20 87 50
        lda $0972            // $5027  AD 72 09
        cmp #$52             // $502A  C9 52
        beq $5037            // $502C  F0 09
        stx $0d2e            // $502E  8E 2E 0D
        sty $0839            // $5031  8C 39 08
        jmp $503d            // $5034  4C 3D 50
        stx $0d31            // $5037  8E 31 0D
        sty $083c            // $503A  8C 3C 08
        ldy #$04             // $503D  A0 04
        jsr $5087            // $503F  20 87 50
        lda $0973            // $5042  AD 73 09
        cmp #$52             // $5045  C9 52
        beq $5052            // $5047  F0 09
        stx $0d2f            // $5049  8E 2F 0D
        sty $083a            // $504C  8C 3A 08
        jmp $5058            // $504F  4C 58 50
        stx $0d32            // $5052  8E 32 0D
        sty $083d            // $5055  8C 3D 08
        ldy #$07             // $5058  A0 07
        jsr $5087            // $505A  20 87 50
        lda $0974            // $505D  AD 74 09
        cmp #$52             // $5060  C9 52
        beq $506d            // $5062  F0 09
        stx $0d30            // $5064  8E 30 0D
        sty $083b            // $5067  8C 3B 08
        jmp $5073            // $506A  4C 73 50
        stx $0d33            // $506D  8E 33 0D
        sty $083e            // $5070  8C 3E 08
        ldx #$00             // $5073  A2 00
        lda $0839,x          // $5075  BD 39 08
        sta $0b55,x          // $5078  9D 55 0B
        lda $0d2e,x          // $507B  BD 2E 0D
        sta $0b5b,x          // $507E  9D 5B 0B
        inx                  // $5081  E8
        cpx #$06             // $5082  E0 06
        bne $5075            // $5084  D0 EF
        rts                  // $5086  60
        lda $0968,y          // $5087  B9 68 09
        pha                  // $508A  48
        iny                  // $508B  C8
        lda $0968,y          // $508C  B9 68 09
        sec                  // $508F  38
        sbc #$30             // $5090  E9 30
        sta $08ef            // $5092  8D EF 08
        lda #$00             // $5095  A9 00
        tax                  // $5097  AA
        clc                  // $5098  18
        adc $08ef            // $5099  6D EF 08
        inx                  // $509C  E8
        cpx #$0a             // $509D  E0 0A
        bne $5098            // $509F  D0 F7
        sta $08ef            // $50A1  8D EF 08
        iny                  // $50A4  C8
        lda $0968,y          // $50A5  B9 68 09
        sec                  // $50A8  38
        sbc #$30             // $50A9  E9 30
        clc                  // $50AB  18
        adc $08ef            // $50AC  6D EF 08
        ldy #$00             // $50AF  A0 00
        sec                  // $50B1  38
        sbc #$0c             // $50B2  E9 0C
        bmi $50ba            // $50B4  30 04
        iny                  // $50B6  C8
        jmp $50b1            // $50B7  4C B1 50
        clc                  // $50BA  18
        adc #$0c             // $50BB  69 0C
        tax                  // $50BD  AA
        pla                  // $50BE  68
        cmp #$4d             // $50BF  C9 4D
        beq $50ce            // $50C1  F0 0B
        stx $08ef            // $50C3  8E EF 08
        lda #$00             // $50C6  A9 00
        sec                  // $50C8  38
        sbc $08ef            // $50C9  ED EF 08
        tax                  // $50CC  AA
        rts                  // $50CD  60
        sty $08ef            // $50CE  8C EF 08
        lda #$00             // $50D1  A9 00
        sec                  // $50D3  38
        sbc $08ef            // $50D4  ED EF 08
        tay                  // $50D7  A8
        rts                  // $50D8  60
        lda #$27             // $50D9  A9 27
        sta $fd              // $50DB  85 FD
        lda #$d8             // $50DD  A9 D8
        sta $fe              // $50DF  85 FE
        ldy #$00             // $50E1  A0 00
        ldy #$00             // $50E3  A0 00
        lda #$0f             // $50E5  A9 0F
        sta ($fd),y          // $50E7  91 FD
        lda #$28             // $50E9  A9 28
        clc                  // $50EB  18
        adc $fd              // $50EC  65 FD
        sta $fd              // $50EE  85 FD
        lda #$00             // $50F0  A9 00
        adc $fe              // $50F2  65 FE
        sta $fe              // $50F4  85 FE
        inx                  // $50F6  E8
        cpx #$17             // $50F7  E0 17
        bne $50e5            // $50F9  D0 EA
        rts                  // $50FB  60
        ldy #$d8             // $50FC  A0 D8
        sty $5105            // $50FE  8C 05 51
        ldy #$00             // $5101  A0 00
        sta $d800,y          // $5103  99 00 D8  colour RAM
        iny                  // $5106  C8
        bne $5103            // $5107  D0 FA
        inc $5105            // $5109  EE 05 51
        ldx $5105            // $510C  AE 05 51
        cpx #$dc             // $510F  E0 DC
        bne $5103            // $5111  D0 F0
        ldx #$f0             // $5113  A2 F0
        ldy #$00             // $5115  A0 00
        lda $28              // $5117  A5 28
        sta $28              // $5119  85 28
        iny                  // $511B  C8
        bne $5117            // $511C  D0 F9
        inx                  // $511E  E8
        bne $5117            // $511F  D0 F6
        rts                  // $5121  60
        lda #$01             // $5122  A9 01
        jsr $50fc            // $5124  20 FC 50
        lda #$0f             // $5127  A9 0F
        jsr $50fc            // $5129  20 FC 50
        lda #$0c             // $512C  A9 0C
        jsr $50fc            // $512E  20 FC 50
        lda #$0b             // $5131  A9 0B
        jsr $50fc            // $5133  20 FC 50
        lda #$00             // $5136  A9 00
        jsr $50fc            // $5138  20 FC 50
        rts                  // $513B  60
        // data $513C-$513C (1 bytes)
        .byte $00
        lda #$08             // $513D  A9 08
        ldx $098a            // $513F  AE 8A 09
        ldy #$00             // $5142  A0 00
        jsr $ffba            // $5144  20 BA FF  SETLFS
        lda $513c            // $5147  AD 3C 51
        bne $5165            // $514A  D0 19
        ldy $09a7            // $514C  AC A7 09
        ldx #$00             // $514F  A2 00
        lda $5197,x          // $5151  BD 97 51
        sta $08f4,y          // $5154  99 F4 08
        inx                  // $5157  E8
        iny                  // $5158  C8
        cpx #$04             // $5159  E0 04
        bne $5151            // $515B  D0 F4
        lda #$01             // $515D  A9 01
        sta $0984            // $515F  8D 84 09
        jmp $517b            // $5162  4C 7B 51
        ldy $09a7            // $5165  AC A7 09
        ldx #$00             // $5168  A2 00
        lda $519b,x          // $516A  BD 9B 51
        sta $08f4,y          // $516D  99 F4 08
        inx                  // $5170  E8
        iny                  // $5171  C8
        cpx #$04             // $5172  E0 04
        bne $516a            // $5174  D0 F4
        lda #$02             // $5176  A9 02
        sta $0984            // $5178  8D 84 09
        ldy #$00             // $517B  A0 00
        lda $08f4,y          // $517D  B9 F4 08
        iny                  // $5180  C8
        cmp #$00             // $5181  C9 00
        bne $517d            // $5183  D0 F8
        dey                  // $5185  88
        tya                  // $5186  98
        ldx #$f4             // $5187  A2 F4
        ldy #$08             // $5189  A0 08
        jsr $ffbd            // $518B  20 BD FF  SETNAM
        jsr $ffc0            // $518E  20 C0 FF  OPEN
        jsr $519f            // $5191  20 9F 51
        jmp $57ba            // $5194  4C BA 57
        // data $5197-$519E (8 bytes)
        .byte $50,$47,$47,$00,$50,$4A,$4A,$00
        ldx #$08             // $519F  A2 08
        jsr $ffc6            // $51A1  20 C6 FF  CHKIN
        jsr $ffe4            // $51A4  20 E4 FF  GETIN
        sta $fb              // $51A7  85 FB
        jsr $ffe4            // $51A9  20 E4 FF  GETIN
        sta $fc              // $51AC  85 FC
        jsr $ffb7            // $51AE  20 B7 FF  CLRCHN
        bne $51e6            // $51B1  D0 33
        jsr $ffe4            // $51B3  20 E4 FF  GETIN
        cmp #$fe             // $51B6  C9 FE
        beq $51c7            // $51B8  F0 0D
        ldy #$00             // $51BA  A0 00
        sta ($fb),y          // $51BC  91 FB
        inc $fb              // $51BE  E6 FB
        bne $51c4            // $51C0  D0 02
        inc $fc              // $51C2  E6 FC
        clc                  // $51C4  18
        bcc $51ae            // $51C5  90 E7
        jsr $ffe4            // $51C7  20 E4 FF  GETIN
        pha                  // $51CA  48
        jsr $ffe4            // $51CB  20 E4 FF  GETIN
        tax                  // $51CE  AA
        tay                  // $51CF  A8
        pla                  // $51D0  68
        dey                  // $51D1  88
        sta ($fb),y          // $51D2  91 FB
        dey                  // $51D4  88
        cpy #$ff             // $51D5  C0 FF
        bne $51d2            // $51D7  D0 F9
        txa                  // $51D9  8A
        clc                  // $51DA  18
        adc $fb              // $51DB  65 FB
        sta $fb              // $51DD  85 FB
        bcc $51e3            // $51DF  90 02
        inc $fc              // $51E1  E6 FC
        clc                  // $51E3  18
        bcc $51ae            // $51E4  90 C8
        jsr $ffcc            // $51E6  20 CC FF
        lda #$08             // $51E9  A9 08
        jsr $ffc3            // $51EB  20 C3 FF  CLOSE
        rts                  // $51EE  60
        cmp #$c8             // $51EF  C9 C8
        bcs $51f4            // $51F1  B0 01
        rts                  // $51F3  60
        pha                  // $51F4  48
        asl a                // $51F5  0A
        asl a                // $51F6  0A
        asl a                // $51F7  0A
        bcs $5204            // $51F8  B0 0A
        asl a                // $51FA  0A
        bcs $51ff            // $51FB  B0 02
        pla                  // $51FD  68
        rts                  // $51FE  60
        pla                  // $51FF  68
        sta $d020            // $5200  8D 20 D0  border
        rts                  // $5203  60
        asl a                // $5204  0A
        bcc $5209            // $5205  90 02
        pla                  // $5207  68
        rts                  // $5208  60
        pla                  // $5209  68
        sta $d021            // $520A  8D 21 D0  background
        rts                  // $520D  60
        ldy $08ee            // $520E  AC EE 08
        lda $cc00,y          // $5211  B9 00 CC
        lsr a                // $5214  4A
        lsr a                // $5215  4A
        lsr a                // $5216  4A
        bcs $521c            // $5217  B0 03
        jmp $4a2a            // $5219  4C 2A 4A
        ldy #$00             // $521C  A0 00
        lda #$03             // $521E  A9 03
        sta $dad3,y          // $5220  99 D3 DA
        iny                  // $5223  C8
        cpy #$22             // $5224  C0 22
        bne $5220            // $5226  D0 F8
        lda #$00             // $5228  A9 00
        sta $0917            // $522A  8D 17 09
        lda #$88             // $522D  A9 88
        sta $0918            // $522F  8D 18 09
        lda #$0c             // $5232  A9 0C
        sta $0981            // $5234  8D 81 09
        jsr $40bc            // $5237  20 BC 40
        jsr $8800            // $523A  20 00 88
        rts                  // $523D  60
        // data $523E-$523E (1 bytes)
        .byte $00
        ldy $08ee            // $523F  AC EE 08
        lda $cc00,y          // $5242  B9 00 CC
        lsr a                // $5245  4A
        lsr a                // $5246  4A
        lsr a                // $5247  4A
        lsr a                // $5248  4A
        bcs $5262            // $5249  B0 17
        lda $0985            // $524B  AD 85 09
        sta $0982            // $524E  8D 82 09
        lda $0986            // $5251  AD 86 09
        sta $0983            // $5254  8D 83 09
        lda #$80             // $5257  A9 80
        sta $523e            // $5259  8D 3E 52
        lda #$00             // $525C  A9 00
        sta $097f            // $525E  8D 7F 09
        rts                  // $5261  60
        ldy #$00             // $5262  A0 00
        lda #$04             // $5264  A9 04
        sta $db23,y          // $5266  99 23 DB
        iny                  // $5269  C8
        cpy #$22             // $526A  C0 22
        bne $5266            // $526C  D0 F8
        lda $0335            // $526E  AD 35 03
        sta $0917            // $5271  8D 17 09
        sta $0982            // $5274  8D 82 09
        lda $0336            // $5277  AD 36 03
        sta $0918            // $527A  8D 18 09
        inc $0918            // $527D  EE 18 09
        sta $0983            // $5280  8D 83 09
        inc $0983            // $5283  EE 83 09
        lda #$08             // $5286  A9 08
        sta $0981            // $5288  8D 81 09
        jsr $40bc            // $528B  20 BC 40
        lda $0919            // $528E  AD 19 09
        cmp #$63             // $5291  C9 63
        beq $52a7            // $5293  F0 12
        lda #$00             // $5295  A9 00
        sta $09aa            // $5297  8D AA 09
        ldy $08ee            // $529A  AC EE 08
        lda #$80             // $529D  A9 80
        sta $097f            // $529F  8D 7F 09
        lda #$00             // $52A2  A9 00
        sta $523e            // $52A4  8D 3E 52
        lda #$00             // $52A7  A9 00
        sta $0919            // $52A9  8D 19 09
        rts                  // $52AC  60
        lda $0984            // $52AD  AD 84 09
        bne $52b3            // $52B0  D0 01
        rts                  // $52B2  60
        cmp #$01             // $52B3  C9 01
        beq $5303            // $52B5  F0 4C
        cmp #$02             // $52B7  C9 02
        beq $52ce            // $52B9  F0 13
        ldy #$00             // $52BB  A0 00
        lda #$10             // $52BD  A9 10
        sta $d800,y          // $52BF  99 00 D8  colour RAM
        sta $d900,y          // $52C2  99 00 D9
        sta $da00,y          // $52C5  99 00 DA
        sta $db00,y          // $52C8  99 00 DB
        iny                  // $52CB  C8
        bne $52bf            // $52CC  D0 F1
        lda #$0b             // $52CE  A9 0B
        sta $d020            // $52D0  8D 20 D0  border
        lda #$00             // $52D3  A9 00
        sta $d021            // $52D5  8D 21 D0  background
        sta $0d52            // $52D8  8D 52 0D
        sta $d015            // $52DB  8D 15 D0
        lda #$3f             // $52DE  A9 3F
        sta $dd02            // $52E0  8D 02 DD
        lda #$c6             // $52E3  A9 C6
        sta $dd00            // $52E5  8D 00 DD  CIA2 PA vicbank
        lda #$78             // $52E8  A9 78
        sta $d018            // $52EA  8D 18 D0  VIC ptrs
        lda #$3b             // $52ED  A9 3B
        sta $d011            // $52EF  8D 11 D0  VIC ctrl1
        lda $07ed            // $52F2  AD ED 07
        beq $52fa            // $52F5  F0 03
        jsr $1d2f            // $52F7  20 2F 1D
        lda #$c8             // $52FA  A9 C8
        sta $d016            // $52FC  8D 16 D0  VIC ctrl2
        sta $533e            // $52FF  8D 3E 53
        rts                  // $5302  60
        lda #$00             // $5303  A9 00
        sta $d015            // $5305  8D 15 D0
        jsr $ca00            // $5308  20 00 CA
        lda $8710            // $530B  AD 10 87
        sta $0d52            // $530E  8D 52 0D
        lda #$0b             // $5311  A9 0B
        sta $d020            // $5313  8D 20 D0  border
        lda #$d8             // $5316  A9 D8
        sta $533e            // $5318  8D 3E 53
        lda $07ed            // $531B  AD ED 07
        beq $5323            // $531E  F0 03
        jsr $1d2f            // $5320  20 2F 1D
        rts                  // $5323  60
        lda #$3f             // $5324  A9 3F
        sta $dd02            // $5326  8D 02 DD
        lda #$c7             // $5329  A9 C7
        sta $dd00            // $532B  8D 00 DD  CIA2 PA vicbank
        lda #$15             // $532E  A9 15
        sta $d018            // $5330  8D 18 D0  VIC ptrs
        lda #$1b             // $5333  A9 1B
        sta $d011            // $5335  8D 11 D0  VIC ctrl1
        lda #$c8             // $5338  A9 C8
        sta $d016            // $533A  8D 16 D0  VIC ctrl2
        rts                  // $533D  60
        // data $533E-$5341 (4 bytes)
        .byte $00,$49,$30,$00
        tya                  // $5342  98
        ldy #$00             // $5343  A0 00
        cmp $cb00,y          // $5345  D9 00 CB
        beq $5351            // $5348  F0 07
        iny                  // $534A  C8
        cpy $378b            // $534B  CC 8B 37
        bne $5345            // $534E  D0 F5
        rts                  // $5350  60
        lda $cb01,y          // $5351  B9 01 CB
        sta $cb00,y          // $5354  99 00 CB
        iny                  // $5357  C8
        cpy #$a0             // $5358  C0 A0
        bne $5351            // $535A  D0 F5
        dey                  // $535C  88
        rts                  // $535D  60
        lda $0982            // $535E  AD 82 09
        sta $1717            // $5361  8D 17 17
        lda $0983            // $5364  AD 83 09
        sta $1718            // $5367  8D 18 17
        lda $0985            // $536A  AD 85 09
        sta $1719            // $536D  8D 19 17
        lda $0986            // $5370  AD 86 09
        sta $171a            // $5373  8D 1A 17
        rts                  // $5376  60
        ldx $0819            // $5377  AE 19 08
        jsr $490f            // $537A  20 0F 49
        ldy $0819            // $537D  AC 19 08
        lda $ce00,y          // $5380  B9 00 CE
        cmp #$53             // $5383  C9 53
        bne $5397            // $5385  D0 10
        ldy #$00             // $5387  A0 00
        lda $0d67,y          // $5389  B9 67 0D
        sta $c8b7,y          // $538C  99 B7 C8
        iny                  // $538F  C8
        cpy #$06             // $5390  C0 06
        bne $5389            // $5392  D0 F5
        jmp $53bb            // $5394  4C BB 53
        cmp #$4d             // $5397  C9 4D
        beq $53ae            // $5399  F0 13
        sta $c8bc            // $539B  8D BC C8
        ldy #$00             // $539E  A0 00
        lda $0d6d,y          // $53A0  B9 6D 0D
        sta $c8b7,y          // $53A3  99 B7 C8
        iny                  // $53A6  C8
        cpy #$05             // $53A7  C0 05
        bne $53a0            // $53A9  D0 F5
        jmp $53bb            // $53AB  4C BB 53
        ldy #$00             // $53AE  A0 00
        lda $0d61,y          // $53B0  B9 61 0D
        sta $c8b7,y          // $53B3  99 B7 C8
        iny                  // $53B6  C8
        cpy #$06             // $53B7  C0 06
        bne $53b0            // $53B9  D0 F5
        ldy #$01             // $53BB  A0 01
        lda $0968            // $53BD  AD 68 09
        cmp #$41             // $53C0  C9 41
        bcs $53f5            // $53C2  B0 31
        ldx #$2b             // $53C4  A2 2B
        lda $0968,y          // $53C6  B9 68 09
        cmp #$4d             // $53C9  C9 4D
        beq $53cf            // $53CB  F0 02
        ldx #$2d             // $53CD  A2 2D
        stx $c93c            // $53CF  8E 3C C9
        ldx #$2b             // $53D2  A2 2B
        ldy #$04             // $53D4  A0 04
        lda $0968,y          // $53D6  B9 68 09
        cmp #$4d             // $53D9  C9 4D
        beq $53df            // $53DB  F0 02
        ldx #$2d             // $53DD  A2 2D
        stx $c966            // $53DF  8E 66 C9
        ldx #$2b             // $53E2  A2 2B
        ldy #$07             // $53E4  A0 07
        lda $0968,y          // $53E6  B9 68 09
        cmp #$4d             // $53E9  C9 4D
        beq $53ef            // $53EB  F0 02
        ldx #$2d             // $53ED  A2 2D
        stx $c990            // $53EF  8E 90 C9
        jmp $540b            // $53F2  4C 0B 54
        lda $0968,y          // $53F5  B9 68 09
        sta $c93c            // $53F8  8D 3C C9
        ldy #$04             // $53FB  A0 04
        lda $0968,y          // $53FD  B9 68 09
        sta $c966            // $5400  8D 66 C9
        ldy #$07             // $5403  A0 07
        lda $0968,y          // $5405  B9 68 09
        sta $c990            // $5408  8D 90 C9
        ldy #$02             // $540B  A0 02
        lda $0968,y          // $540D  B9 68 09
        sta $c941            // $5410  8D 41 C9
        iny                  // $5413  C8
        lda $0968,y          // $5414  B9 68 09
        sta $c942            // $5417  8D 42 C9
        ldy #$05             // $541A  A0 05
        lda $0968,y          // $541C  B9 68 09
        sta $c96b            // $541F  8D 6B C9
        iny                  // $5422  C8
        lda $0968,y          // $5423  B9 68 09
        sta $c96c            // $5426  8D 6C C9
        ldy #$08             // $5429  A0 08
        lda $0968,y          // $542B  B9 68 09
        sta $c995            // $542E  8D 95 C9
        iny                  // $5431  C8
        lda $0968,y          // $5432  B9 68 09
        sta $c996            // $5435  8D 96 C9
        ldy #$0a             // $5438  A0 0A
        lda $0968,y          // $543A  B9 68 09
        sta $c945            // $543D  8D 45 C9
        iny                  // $5440  C8
        lda $0968,y          // $5441  B9 68 09
        sta $c96f            // $5444  8D 6F C9
        iny                  // $5447  C8
        lda $0968,y          // $5448  B9 68 09
        sta $c999            // $544B  8D 99 C9
        ldx #$6a             // $544E  A2 6A
        ldy #$c8             // $5450  A0 C8
        jsr $378c            // $5452  20 8C 37
        jsr $ffe4            // $5455  20 E4 FF  GETIN
        cmp #$00             // $5458  C9 00
        beq $5455            // $545A  F0 F9
        cmp #$85             // $545C  C9 85
        bne $548d            // $545E  D0 2D
        ldy $0819            // $5460  AC 19 08
        lda $ce00,y          // $5463  B9 00 CE
        cmp #$4d             // $5466  C9 4D
        bne $546f            // $5468  D0 05
        lda #$53             // $546A  A9 53
        jmp $5484            // $546C  4C 84 54
        cmp #$53             // $546F  C9 53
        bne $5478            // $5471  D0 05
        lda #$31             // $5473  A9 31
        jmp $5484            // $5475  4C 84 54
        cmp #$39             // $5478  C9 39
        bne $5481            // $547A  D0 05
        lda #$4d             // $547C  A9 4D
        jmp $5484            // $547E  4C 84 54
        clc                  // $5481  18
        adc #$01             // $5482  69 01
        sta $ce00,y          // $5484  99 00 CE
        sta $0968            // $5487  8D 68 09
        jmp $537d            // $548A  4C 7D 53
        cmp #$86             // $548D  C9 86
        bne $54d9            // $548F  D0 48
        ldy $0813            // $5491  AC 13 08
        iny                  // $5494  C8
        cpy #$04             // $5495  C0 04
        bne $549b            // $5497  D0 02
        ldy #$01             // $5499  A0 01
        sty $0813            // $549B  8C 13 08
        lda #$05             // $549E  A9 05
        sta $c933            // $54A0  8D 33 C9
        sta $c95d            // $54A3  8D 5D C9
        sta $c987            // $54A6  8D 87 C9
        sta $c935            // $54A9  8D 35 C9
        sta $c95f            // $54AC  8D 5F C9
        sta $c989            // $54AF  8D 89 C9
        lda #$12             // $54B2  A9 12
        ldx #$92             // $54B4  A2 92
        cpy #$01             // $54B6  C0 01
        bne $54c3            // $54B8  D0 09
        sta $c933            // $54BA  8D 33 C9
        stx $c935            // $54BD  8E 35 C9
        jmp $537d            // $54C0  4C 7D 53
        cpy #$02             // $54C3  C0 02
        bne $54d0            // $54C5  D0 09
        sta $c95d            // $54C7  8D 5D C9
        stx $c95f            // $54CA  8E 5F C9
        jmp $537d            // $54CD  4C 7D 53
        sta $c987            // $54D0  8D 87 C9
        stx $c989            // $54D3  8E 89 C9
        jmp $537d            // $54D6  4C 7D 53
        cmp #$87             // $54D9  C9 87
        bne $550b            // $54DB  D0 2E
        lda $0813            // $54DD  AD 13 08
        cmp #$01             // $54E0  C9 01
        bne $54e9            // $54E2  D0 05
        ldy #$01             // $54E4  A0 01
        jmp $54f4            // $54E6  4C F4 54
        cmp #$02             // $54E9  C9 02
        bne $54f2            // $54EB  D0 05
        ldy #$04             // $54ED  A0 04
        jmp $54f4            // $54EF  4C F4 54
        ldy #$07             // $54F2  A0 07
        lda $0968,y          // $54F4  B9 68 09
        cmp #$53             // $54F7  C9 53
        beq $5503            // $54F9  F0 08
        lda #$53             // $54FB  A9 53
        sta $0968,y          // $54FD  99 68 09
        jmp $537d            // $5500  4C 7D 53
        lda #$4d             // $5503  A9 4D
        sta $0968,y          // $5505  99 68 09
        jmp $537d            // $5508  4C 7D 53
        cmp #$4c             // $550B  C9 4C
        bne $552e            // $550D  D0 1F
        lda #$4c             // $550F  A9 4C
        ldx $0813            // $5511  AE 13 08
        cpx #$01             // $5514  E0 01
        bne $551d            // $5516  D0 05
        ldy #$0a             // $5518  A0 0A
        jmp $5528            // $551A  4C 28 55
        cpx #$02             // $551D  E0 02
        bne $5526            // $551F  D0 05
        ldy #$0b             // $5521  A0 0B
        jmp $5528            // $5523  4C 28 55
        ldy #$0c             // $5526  A0 0C
        sta $0968,y          // $5528  99 68 09
        jmp $537d            // $552B  4C 7D 53
        cmp #$52             // $552E  C9 52
        bne $5537            // $5530  D0 05
        lda #$52             // $5532  A9 52
        jmp $5511            // $5534  4C 11 55
        cmp #$8c             // $5537  C9 8C
        beq $553e            // $5539  F0 03
        jmp $5621            // $553B  4C 21 56
        ldx #$9f             // $553E  A2 9F
        ldy #$c1             // $5540  A0 C1
        jsr $378c            // $5542  20 8C 37
        lda #$00             // $5545  A9 00
        sta $0962            // $5547  8D 62 09
        sta $0963            // $554A  8D 63 09
        ldy #$00             // $554D  A0 00
        lda $0880,y          // $554F  B9 80 08
        sta $08f4,y          // $5552  99 F4 08
        beq $555b            // $5555  F0 04
        iny                  // $5557  C8
        jmp $554f            // $5558  4C 4F 55
        lda #$2e             // $555B  A9 2E
        sta $08f4,y          // $555D  99 F4 08
        iny                  // $5560  C8
        sty $09a7            // $5561  8C A7 09
        lda #$10             // $5564  A9 10
        sta $0981            // $5566  8D 81 09
        lda #$40             // $5569  A9 40
        sta $0917            // $556B  8D 17 09
        lda #$59             // $556E  A9 59
        sta $0918            // $5570  8D 18 09
        jsr $40bc            // $5573  20 BC 40
        lda $0919            // $5576  AD 19 09
        cmp #$63             // $5579  C9 63
        bne $5580            // $557B  D0 03
        jmp $56a6            // $557D  4C A6 56
        jsr $57d3            // $5580  20 D3 57
        ldx #$40             // $5583  A2 40
        ldy #$59             // $5585  A0 59
        jsr $21ab            // $5587  20 AB 21
        stx $22              // $558A  86 22
        sty $23              // $558C  84 23
        ldy #$00             // $558E  A0 00
        ldx #$00             // $5590  A2 00
        lda ($22),y          // $5592  B1 22
        iny                  // $5594  C8
        bne $5599            // $5595  D0 02
        inc $23              // $5597  E6 23
        cmp #$00             // $5599  C9 00
        beq $55ac            // $559B  F0 0F
        cmp #$0d             // $559D  C9 0D
        bne $5592            // $559F  D0 F1
        inx                  // $55A1  E8
        cpx #$05             // $55A2  E0 05
        bne $5592            // $55A4  D0 EC
        lda #$00             // $55A6  A9 00
        sta ($22),y          // $55A8  91 22
        beq $5594            // $55AA  F0 E8
        clc                  // $55AC  18
        tya                  // $55AD  98
        adc $22              // $55AE  65 22
        sta $22              // $55B0  85 22
        lda #$00             // $55B2  A9 00
        adc $23              // $55B4  65 23
        sta $23              // $55B6  85 23
        ldy #$00             // $55B8  A0 00
        lda $0965,y          // $55BA  B9 65 09
        sta ($22),y          // $55BD  91 22
        iny                  // $55BF  C8
        cpy #$10             // $55C0  C0 10
        bne $55ba            // $55C2  D0 F6
        iny                  // $55C4  C8
        iny                  // $55C5  C8
        iny                  // $55C6  C8
        iny                  // $55C7  C8
        iny                  // $55C8  C8
        clc                  // $55C9  18
        tya                  // $55CA  98
        adc $22              // $55CB  65 22
        sta $22              // $55CD  85 22
        lda #$00             // $55CF  A9 00
        adc $23              // $55D1  65 23
        sta $23              // $55D3  85 23
        lda #$0f             // $55D5  A9 0F
        ldx $098a            // $55D7  AE 8A 09
        tay                  // $55DA  A8
        jsr $ffba            // $55DB  20 BA FF  SETLFS
        lda $09a7            // $55DE  AD A7 09
        clc                  // $55E1  18
        adc #$06             // $55E2  69 06
        ldx #$f1             // $55E4  A2 F1
        ldy #$08             // $55E6  A0 08
        jsr $ffbd            // $55E8  20 BD FF  SETNAM
        jsr $ffc0            // $55EB  20 C0 FF  OPEN
        lda #$0f             // $55EE  A9 0F
        jsr $ffc3            // $55F0  20 C3 FF  CLOSE
        jsr $ffe7            // $55F3  20 E7 FF
        lda #$08             // $55F6  A9 08
        ldx $098a            // $55F8  AE 8A 09
        ldy #$08             // $55FB  A0 08
        jsr $ffba            // $55FD  20 BA FF  SETLFS
        lda $09a7            // $5600  AD A7 09
        clc                  // $5603  18
        adc #$03             // $5604  69 03
        ldx #$f4             // $5606  A2 F4
        ldy #$08             // $5608  A0 08
        jsr $ffbd            // $560A  20 BD FF  SETNAM
        lda #$40             // $560D  A9 40
        sta $24              // $560F  85 24
        lda #$59             // $5611  A9 59
        sta $25              // $5613  85 25
        lda #$24             // $5615  A9 24
        ldx $22              // $5617  A6 22
        ldy $23              // $5619  A4 23
        jsr $ffd8            // $561B  20 D8 FF  SAVE
        jmp $56a6            // $561E  4C A6 56
        cmp #$11             // $5621  C9 11
        beq $5628            // $5623  F0 03
        jmp $5698            // $5625  4C 98 56
        sta $08ef            // $5628  8D EF 08
        ldy $0813            // $562B  AC 13 08
        cpy #$01             // $562E  C0 01
        bne $5637            // $5630  D0 05
        ldy #$03             // $5632  A0 03
        jmp $5642            // $5634  4C 42 56
        cpy #$02             // $5637  C0 02
        bne $5640            // $5639  D0 05
        ldy #$06             // $563B  A0 06
        jmp $5642            // $563D  4C 42 56
        ldy #$09             // $5640  A0 09
        sty $0980            // $5642  8C 80 09
        lda $08ef            // $5645  AD EF 08
        cmp #$11             // $5648  C9 11
        bne $567a            // $564A  D0 2E
        lda $0967,y          // $564C  B9 67 09
        sta $0d2c            // $564F  8D 2C 0D
        lda $0968,y          // $5652  B9 68 09
        tax                  // $5655  AA
        ldy $0d2c            // $5656  AC 2C 0D
        dex                  // $5659  CA
        cpx #$2f             // $565A  E0 2F
        bne $5667            // $565C  D0 09
        ldx #$39             // $565E  A2 39
        dey                  // $5660  88
        cpy #$2f             // $5661  C0 2F
        bne $5667            // $5663  D0 02
        ldy #$39             // $5665  A0 39
        sty $0d2c            // $5667  8C 2C 0D
        ldy $0980            // $566A  AC 80 09
        lda $0d2c            // $566D  AD 2C 0D
        sta $0967,y          // $5670  99 67 09
        txa                  // $5673  8A
        sta $0968,y          // $5674  99 68 09
        jmp $537d            // $5677  4C 7D 53
        lda $0967,y          // $567A  B9 67 09
        sta $0d2c            // $567D  8D 2C 0D
        lda $0968,y          // $5680  B9 68 09
        tax                  // $5683  AA
        ldy $0d2c            // $5684  AC 2C 0D
        inx                  // $5687  E8
        cpx #$3a             // $5688  E0 3A
        bne $5695            // $568A  D0 09
        ldx #$30             // $568C  A2 30
        iny                  // $568E  C8
        cpy #$3a             // $568F  C0 3A
        bne $5695            // $5691  D0 02
        ldy #$30             // $5693  A0 30
        jmp $5667            // $5695  4C 67 56
        cmp #$91             // $5698  C9 91
        bne $569f            // $569A  D0 03
        jmp $5628            // $569C  4C 28 56
        cmp #$88             // $569F  C9 88
        beq $56a6            // $56A1  F0 03
        jmp $5455            // $56A3  4C 55 54
        ldy #$00             // $56A6  A0 00
        lda $081b,y          // $56A8  B9 1B 08
        sta $08f4,y          // $56AB  99 F4 08
        lda $0968,y          // $56AE  B9 68 09
        sta $081b,y          // $56B1  99 1B 08
        iny                  // $56B4  C8
        cpy #$0e             // $56B5  C0 0E
        bne $56a8            // $56B7  D0 EF
        lda $0819            // $56B9  AD 19 08
        sta $08ee            // $56BC  8D EE 08
        jsr $3810            // $56BF  20 10 38
        ldy #$00             // $56C2  A0 00
        lda $08f4,y          // $56C4  B9 F4 08
        sta $081b,y          // $56C7  99 1B 08
        iny                  // $56CA  C8
        cpy #$0e             // $56CB  C0 0E
        bne $56c4            // $56CD  D0 F5
        jsr $5122            // $56CF  20 22 51
        jmp $42e7            // $56D2  4C E7 42
        ldy $08ee            // $56D5  AC EE 08
        lda $cc00,y          // $56D8  B9 00 CC
        lsr a                // $56DB  4A
        lsr a                // $56DC  4A
        bcs $56e5            // $56DD  B0 06
        lda #$00             // $56DF  A9 00
        sta $0984            // $56E1  8D 84 09
        rts                  // $56E4  60
        lda $5810            // $56E5  AD 10 58
        bne $56df            // $56E8  D0 F5
        lda #$01             // $56EA  A9 01
        ldy #$00             // $56EC  A0 00
        sta $daab,y          // $56EE  99 AB DA
        iny                  // $56F1  C8
        cpy #$22             // $56F2  C0 22
        bne $56ee            // $56F4  D0 F8
        ldx $01              // $56F6  A6 01
        sei                  // $56F8  78
        lda #$00             // $56F9  A9 00
        sta $01              // $56FB  85 01
        ldy $08ee            // $56FD  AC EE 08
        lda $d800,y          // $5700  B9 00 D8  colour RAM
        stx $01              // $5703  86 01
        cli                  // $5705  58
        cmp #$00             // $5706  C9 00
        beq $571e            // $5708  F0 14
        cmp #$80             // $570A  C9 80
        beq $5716            // $570C  F0 08
        lda #$00             // $570E  A9 00
        sta $513c            // $5710  8D 3C 51
        jmp $513d            // $5713  4C 3D 51
        lda #$80             // $5716  A9 80
        sta $513c            // $5718  8D 3C 51
        jmp $513d            // $571B  4C 3D 51
        lda #$0f             // $571E  A9 0F
        ldx $098a            // $5720  AE 8A 09
        tay                  // $5723  A8
        jsr $ffba            // $5724  20 BA FF  SETLFS
        lda #$00             // $5727  A9 00
        jsr $ffbd            // $5729  20 BD FF  SETNAM
        jsr $ffc0            // $572C  20 C0 FF  OPEN
        lda #$08             // $572F  A9 08
        ldx $098a            // $5731  AE 8A 09
        tay                  // $5734  A8
        jsr $ffba            // $5735  20 BA FF  SETLFS
        ldy $09a7            // $5738  AC A7 09
        ldx #$00             // $573B  A2 00
        lda $098e,x          // $573D  BD 8E 09
        sta $08f4,y          // $5740  99 F4 08
        iny                  // $5743  C8
        inx                  // $5744  E8
        cpx #$04             // $5745  E0 04
        bne $573d            // $5747  D0 F4
        dey                  // $5749  88
        ldx #$14             // $574A  A2 14
        lda $098e,x          // $574C  BD 8E 09
        sta $08f4,y          // $574F  99 F4 08
        iny                  // $5752  C8
        inx                  // $5753  E8
        cpx #$19             // $5754  E0 19
        bne $574c            // $5756  D0 F4
        dey                  // $5758  88
        tya                  // $5759  98
        ldx #$f4             // $575A  A2 F4
        ldy #$08             // $575C  A0 08
        jsr $ffbd            // $575E  20 BD FF  SETNAM
        jsr $ffc0            // $5761  20 C0 FF  OPEN
        ldx #$08             // $5764  A2 08
        jsr $ffc6            // $5766  20 C6 FF  CHKIN
        jsr $ffe4            // $5769  20 E4 FF  GETIN
        jsr $ffe4            // $576C  20 E4 FF  GETIN
        sta $171c            // $576F  8D 1C 17
        jsr $ffb7            // $5772  20 B7 FF  CLRCHN
        pha                  // $5775  48
        lda #$08             // $5776  A9 08
        jsr $ffc3            // $5778  20 C3 FF  CLOSE
        lda #$0f             // $577B  A9 0F
        jsr $ffc3            // $577D  20 C3 FF  CLOSE
        jsr $ffe7            // $5780  20 E7 FF
        lda #$00             // $5783  A9 00
        sta $0984            // $5785  8D 84 09
        pla                  // $5788  68
        cmp #$00             // $5789  C9 00
        beq $578e            // $578B  F0 01
        rts                  // $578D  60
        lda $171c            // $578E  AD 1C 17
        cmp #$5c             // $5791  C9 5C
        beq $57a0            // $5793  F0 0B
        cmp #$60             // $5795  C9 60
        beq $57a5            // $5797  F0 0C
        lda #$60             // $5799  A9 60
        ldy #$03             // $579B  A0 03
        jmp $57a7            // $579D  4C A7 57
        ldy #$02             // $57A0  A0 02
        jmp $57a7            // $57A2  4C A7 57
        ldy #$01             // $57A5  A0 01
        sta $0918            // $57A7  8D 18 09
        lda #$00             // $57AA  A9 00
        sta $0917            // $57AC  8D 17 09
        sty $0984            // $57AF  8C 84 09
        lda #$00             // $57B2  A9 00
        sta $0981            // $57B4  8D 81 09
        jsr $40bc            // $57B7  20 BC 40
        lda #$00             // $57BA  A9 00
        sta $0917            // $57BC  8D 17 09
        sta $0985            // $57BF  8D 85 09
        lda #$88             // $57C2  A9 88
        sta $0918            // $57C4  8D 18 09
        sta $0986            // $57C7  8D 86 09
        lda #$00             // $57CA  A9 00
        sta $0917            // $57CC  8D 17 09
        sta $0985            // $57CF  8D 85 09
        rts                  // $57D2  60
        lda #$00             // $57D3  A9 00
        sta $580f            // $57D5  8D 0F 58
        lda #$0f             // $57D8  A9 0F
        tay                  // $57DA  A8
        ldx $098a            // $57DB  AE 8A 09
        jsr $ffba            // $57DE  20 BA FF  SETLFS
        lda #$02             // $57E1  A9 02
        ldx #$3f             // $57E3  A2 3F
        ldy #$53             // $57E5  A0 53
        jsr $ffbd            // $57E7  20 BD FF  SETNAM
        jsr $ffc0            // $57EA  20 C0 FF  OPEN
        ldx #$0f             // $57ED  A2 0F
        jsr $ffc6            // $57EF  20 C6 FF  CHKIN
        jsr $ffe4            // $57F2  20 E4 FF  GETIN
        cmp #$30             // $57F5  C9 30
        beq $5806            // $57F7  F0 0D
        ldy #$00             // $57F9  A0 00
        jsr $ffe4            // $57FB  20 E4 FF  GETIN
        iny                  // $57FE  C8
        bne $57fb            // $57FF  D0 FA
        lda #$80             // $5801  A9 80
        sta $580f            // $5803  8D 0F 58
        lda #$0f             // $5806  A9 0F
        jsr $ffc3            // $5808  20 C3 FF  CLOSE
        jsr $ffe7            // $580B  20 E7 FF
        rts                  // $580E  60
        // data $580F-$5811 (3 bytes)
        .byte $00,$00,$00
        lda $5810            // $5812  AD 10 58
        beq $581b            // $5815  F0 04
        lda #$00             // $5817  A9 00
        beq $581d            // $5819  F0 02
        lda #$80             // $581B  A9 80
        sta $5810            // $581D  8D 10 58
        jsr $5826            // $5820  20 26 58
        jmp $4508            // $5823  4C 08 45
        lda $5810            // $5826  AD 10 58
        beq $583e            // $5829  F0 13
        ldy #$00             // $582B  A0 00
        lda #$0c             // $582D  A9 0C
        sta $da01,y          // $582F  99 01 DA
        lda $441a,y          // $5832  B9 1A 44
        sta $0601,y          // $5835  99 01 06
        iny                  // $5838  C8
        cpy #$03             // $5839  C0 03
        bne $582d            // $583B  D0 F0
        rts                  // $583D  60
        ldy #$00             // $583E  A0 00
        lda #$0a             // $5840  A9 0A
        sta $da01,y          // $5842  99 01 DA
        lda $4417,y          // $5845  B9 17 44
        sta $0601,y          // $5848  99 01 06
        iny                  // $584B  C8
        cpy #$03             // $584C  C0 03
        bne $5840            // $584E  D0 F0
        rts                  // $5850  60
        lda $098b            // $5851  AD 8B 09
        cmp #$80             // $5854  C9 80
        bne $585c            // $5856  D0 04
        lda #$00             // $5858  A9 00
        beq $585e            // $585A  F0 02
        lda #$80             // $585C  A9 80
        sta $098b            // $585E  8D 8B 09
        jsr $5867            // $5861  20 67 58
        jmp $4508            // $5864  4C 08 45
        lda $098b            // $5867  AD 8B 09
        cmp #$80             // $586A  C9 80
        bne $5881            // $586C  D0 13
        ldy #$00             // $586E  A0 00
        lda #$0e             // $5870  A9 0E
        sta $d9d9,y          // $5872  99 D9 D9
        lda $4417,y          // $5875  B9 17 44
        sta $05d9,y          // $5878  99 D9 05
        iny                  // $587B  C8
        cpy #$03             // $587C  C0 03
        bne $5870            // $587E  D0 F0
        rts                  // $5880  60
        ldy #$00             // $5881  A0 00
        lda #$0a             // $5883  A9 0A
        sta $d9d9,y          // $5885  99 D9 D9
        lda $441a,y          // $5888  B9 1A 44
        sta $05d9,y          // $588B  99 D9 05
        iny                  // $588E  C8
        cpy #$03             // $588F  C0 03
        bne $5883            // $5891  D0 F0
        rts                  // $5893  60
        lda $0989            // $5894  AD 89 09
        cmp #$80             // $5897  C9 80
        bne $589f            // $5899  D0 04
        lda #$00             // $589B  A9 00
        beq $58a1            // $589D  F0 02
        lda #$80             // $589F  A9 80
        sta $0989            // $58A1  8D 89 09
        jsr $58aa            // $58A4  20 AA 58
        jmp $4508            // $58A7  4C 08 45
        lda $0989            // $58AA  AD 89 09
        cmp #$80             // $58AD  C9 80
        bne $58d0            // $58AF  D0 1F
        lda $098c            // $58B1  AD 8C 09
        sta $0330            // $58B4  8D 30 03
        lda $098d            // $58B7  AD 8D 09
        sta $0331            // $58BA  8D 31 03
        ldy #$00             // $58BD  A0 00
        lda #$07             // $58BF  A9 07
        sta $d9b2,y          // $58C1  99 B2 D9
        lda $441a,y          // $58C4  B9 1A 44
        sta $05b2,y          // $58C7  99 B2 05
        iny                  // $58CA  C8
        cpy #$03             // $58CB  C0 03
        bne $58bf            // $58CD  D0 F0
        rts                  // $58CF  60
        lda #$76             // $58D0  A9 76
        sta $0330            // $58D2  8D 30 03
        lda #$0d             // $58D5  A9 0D
        sta $0331            // $58D7  8D 31 03
        ldy #$00             // $58DA  A0 00
        lda #$05             // $58DC  A9 05
        sta $d9b2,y          // $58DE  99 B2 D9
        lda $4417,y          // $58E1  B9 17 44
        sta $05b2,y          // $58E4  99 B2 05
        iny                  // $58E7  C8
        cpy #$03             // $58E8  C0 03
        bne $58dc            // $58EA  D0 F0
        rts                  // $58EC  60
        ldy $098a            // $58ED  AC 8A 09
        iny                  // $58F0  C8
        cpy #$0c             // $58F1  C0 0C
        bne $58f7            // $58F3  D0 02
        ldy #$08             // $58F5  A0 08
        sty $098a            // $58F7  8C 8A 09
        jsr $5900            // $58FA  20 00 59
        jmp $4508            // $58FD  4C 08 45
        lda #$03             // $5900  A9 03
        sta $da2a            // $5902  8D 2A DA
        sta $da2b            // $5905  8D 2B DA
        lda $098a            // $5908  AD 8A 09
        cmp #$08             // $590B  C9 08
        bne $591a            // $590D  D0 0B
        ldx #$20             // $590F  A2 20
        ldy #$38             // $5911  A0 38
        stx $062a            // $5913  8E 2A 06
        sty $062b            // $5916  8C 2B 06
        rts                  // $5919  60
        cmp #$09             // $591A  C9 09
        bne $5925            // $591C  D0 07
        ldx #$20             // $591E  A2 20
        ldy #$39             // $5920  A0 39
        jmp $5913            // $5922  4C 13 59
        cmp #$0a             // $5925  C9 0A
        bne $5930            // $5927  D0 07
        ldx #$31             // $5929  A2 31
        ldy #$30             // $592B  A0 30
        jmp $5913            // $592D  4C 13 59
        ldx #$31             // $5930  A2 31
        ldy #$31             // $5932  A0 31
        jmp $5913            // $5934  4C 13 59
        jsr $4f49            // $5937  20 49 4F
        lda #$05             // $593A  A9 05
        sta $081a            // $593C  8D 1A 08
        sta $37d3            // $593F  8D D3 37
        sta $37d4            // $5942  8D D4 37
        sta $37d5            // $5945  8D D5 37
        sta $37d6            // $5948  8D D6 37
        jsr $57d3            // $594B  20 D3 57
        lda $580f            // $594E  AD 0F 58
        cmp #$80             // $5951  C9 80
        bne $5958            // $5953  D0 03
        jmp $5ab7            // $5955  4C B7 5A
        lda #$01             // $5958  A9 01
        ldx $098a            // $595A  AE 8A 09
        ldy #$00             // $595D  A0 00
        jsr $ffba            // $595F  20 BA FF  SETLFS
        lda #$02             // $5962  A9 02
        ldx #$0e             // $5964  A2 0E
        ldy #$38             // $5966  A0 38
        jsr $ffbd            // $5968  20 BD FF  SETNAM
        jsr $ffc0            // $596B  20 C0 FF  OPEN
        ldx #$01             // $596E  A2 01
        jsr $ffc6            // $5970  20 C6 FF  CHKIN
        jsr $ffe4            // $5973  20 E4 FF  GETIN
        jsr $ffe4            // $5976  20 E4 FF  GETIN
        ldx #$08             // $5979  A2 08
        ldy #$38             // $597B  A0 38
        jsr $378c            // $597D  20 8C 37
        lda #$00             // $5980  A9 00
        tax                  // $5982  AA
        jsr $bdcd            // $5983  20 CD BD
        lda #$0d             // $5986  A9 0D
        jsr $ffd2            // $5988  20 D2 FF  CHROUT
        lda #$00             // $598B  A9 00
        sta $08d6            // $598D  8D D6 08
        sta $0880            // $5990  8D 80 08
        jsr $ffe4            // $5993  20 E4 FF  GETIN
        jsr $ffe4            // $5996  20 E4 FF  GETIN
        cmp #$00             // $5999  C9 00
        bne $59a0            // $599B  D0 03
        jmp $5ab7            // $599D  4C B7 5A
        jsr $ffe4            // $59A0  20 E4 FF  GETIN
        jsr $ffe4            // $59A3  20 E4 FF  GETIN
        jsr $ffe4            // $59A6  20 E4 FF  GETIN
        cmp #$00             // $59A9  C9 00
        beq $59bf            // $59AB  F0 12
        ldy $08d6            // $59AD  AC D6 08
        sta $0880,y          // $59B0  99 80 08
        iny                  // $59B3  C8
        lda #$00             // $59B4  A9 00
        sta $0880,y          // $59B6  99 80 08
        sty $08d6            // $59B9  8C D6 08
        jmp $59a6            // $59BC  4C A6 59
        ldy #$00             // $59BF  A0 00
        lda $0880,y          // $59C1  B9 80 08
        cmp #$22             // $59C4  C9 22
        beq $59d1            // $59C6  F0 09
        iny                  // $59C8  C8
        cpy $08d6            // $59C9  CC D6 08
        bne $59c1            // $59CC  D0 F3
        jmp $5ab7            // $59CE  4C B7 5A
        ldx #$00             // $59D1  A2 00
        iny                  // $59D3  C8
        lda $0880,y          // $59D4  B9 80 08
        sta $0880,x          // $59D7  9D 80 08
        inx                  // $59DA  E8
        iny                  // $59DB  C8
        cpy $08d6            // $59DC  CC D6 08
        bne $59d4            // $59DF  D0 F3
        stx $08d6            // $59E1  8E D6 08
        lda #$00             // $59E4  A9 00
        sta $0880,x          // $59E6  9D 80 08
        ldy #$00             // $59E9  A0 00
        lda $0880,y          // $59EB  B9 80 08
        cmp #$22             // $59EE  C9 22
        beq $59fb            // $59F0  F0 09
        iny                  // $59F2  C8
        cpy $08d6            // $59F3  CC D6 08
        bne $59eb            // $59F6  D0 F3
        jmp $5ab7            // $59F8  4C B7 5A
        lda #$00             // $59FB  A9 00
        sta $0880,y          // $59FD  99 80 08
        dey                  // $5A00  88
        lda $0880,y          // $5A01  B9 80 08
        cmp #$53             // $5A04  C9 53
        beq $5a0b            // $5A06  F0 03
        jmp $5acd            // $5A08  4C CD 5A
        dey                  // $5A0B  88
        lda $0880,y          // $5A0C  B9 80 08
        cmp #$55             // $5A0F  C9 55
        beq $5a16            // $5A11  F0 03
        jmp $5b9f            // $5A13  4C 9F 5B
        dey                  // $5A16  88
        lda $0880,y          // $5A17  B9 80 08
        cmp #$4d             // $5A1A  C9 4D
        beq $5a21            // $5A1C  F0 03
        jmp $598b            // $5A1E  4C 8B 59
        dey                  // $5A21  88
        lda $0880,y          // $5A22  B9 80 08
        cmp #$2e             // $5A25  C9 2E
        beq $5a2c            // $5A27  F0 03
        jmp $598b            // $5A29  4C 8B 59
        sty $08d6            // $5A2C  8C D6 08
        lda #$00             // $5A2F  A9 00
        sta $0880,y          // $5A31  99 80 08
        ldx #$08             // $5A34  A2 08
        ldy #$38             // $5A36  A0 38
        jsr $378c            // $5A38  20 8C 37
        ldx $081a            // $5A3B  AE 1A 08
        lda #$00             // $5A3E  A9 00
        dex                  // $5A40  CA
        dex                  // $5A41  CA
        dex                  // $5A42  CA
        dex                  // $5A43  CA
        jsr $bdcd            // $5A44  20 CD BD
        lda #$0d             // $5A47  A9 0D
        jsr $ffd2            // $5A49  20 D2 FF  CHROUT
        lda #$e0             // $5A4C  A9 E0
        sta $3806            // $5A4E  8D 06 38
        lda $081a            // $5A51  AD 1A 08
        sta $3807            // $5A54  8D 07 38
        jsr $5a72            // $5A57  20 72 5A
        lda $3807            // $5A5A  AD 07 38
        sta $081a            // $5A5D  8D 1A 08
        cmp #$e1             // $5A60  C9 E1
        beq $5a67            // $5A62  F0 03
        jmp $598b            // $5A64  4C 8B 59
        lda #$00             // $5A67  A9 00
        sta $08d6            // $5A69  8D D6 08
        sta $0880            // $5A6C  8D 80 08
        jmp $5ab7            // $5A6F  4C B7 5A
        lda #$00             // $5A72  A9 00
        sta $08d7            // $5A74  8D D7 08
        sta $08d8            // $5A77  8D D8 08
        tay                  // $5A7A  A8
        clc                  // $5A7B  18
        lda #$0d             // $5A7C  A9 0D
        adc $08d7            // $5A7E  6D D7 08
        sta $08d7            // $5A81  8D D7 08
        lda #$00             // $5A84  A9 00
        adc $08d8            // $5A86  6D D8 08
        sta $08d8            // $5A89  8D D8 08
        iny                  // $5A8C  C8
        cpy $3807            // $5A8D  CC 07 38
        bne $5a7b            // $5A90  D0 E9
        clc                  // $5A92  18
        lda #$00             // $5A93  A9 00
        adc $08d7            // $5A95  6D D7 08
        sta $63              // $5A98  85 63
        lda $3806            // $5A9A  AD 06 38
        adc $08d8            // $5A9D  6D D8 08
        sta $64              // $5AA0  85 64
        ldy #$00             // $5AA2  A0 00
        lda $0880,y          // $5AA4  B9 80 08
        sta ($63),y          // $5AA7  91 63
        iny                  // $5AA9  C8
        cpy $08d6            // $5AAA  CC D6 08
        bne $5aa4            // $5AAD  D0 F5
        lda #$00             // $5AAF  A9 00
        sta ($63),y          // $5AB1  91 63
        inc $3807            // $5AB3  EE 07 38
        rts                  // $5AB6  60
        ldx $081a            // $5AB7  AE 1A 08
        inx                  // $5ABA  E8
        inx                  // $5ABB  E8
        inx                  // $5ABC  E8
        inx                  // $5ABD  E8
        inx                  // $5ABE  E8
        stx $081a            // $5ABF  8E 1A 08
        lda #$01             // $5AC2  A9 01
        jsr $ffc3            // $5AC4  20 C3 FF  CLOSE
        jsr $ffe7            // $5AC7  20 E7 FF
        jmp $5bff            // $5ACA  4C FF 5B
        cmp #$43             // $5ACD  C9 43
        beq $5ad4            // $5ACF  F0 03
        jmp $5af7            // $5AD1  4C F7 5A
        dey                  // $5AD4  88
        lda $0880,y          // $5AD5  B9 80 08
        cmp #$49             // $5AD8  C9 49
        beq $5adf            // $5ADA  F0 03
        jmp $598b            // $5ADC  4C 8B 59
        dey                  // $5ADF  88
        lda $0880,y          // $5AE0  B9 80 08
        cmp #$50             // $5AE3  C9 50
        beq $5aea            // $5AE5  F0 03
        jmp $598b            // $5AE7  4C 8B 59
        dey                  // $5AEA  88
        sty $08d6            // $5AEB  8C D6 08
        lda #$60             // $5AEE  A9 60
        ldx #$d3             // $5AF0  A2 D3
        ldy #$37             // $5AF2  A0 37
        jmp $5bbe            // $5AF4  4C BE 5B
        cmp #$52             // $5AF7  C9 52
        beq $5afe            // $5AF9  F0 03
        jmp $5b21            // $5AFB  4C 21 5B
        dey                  // $5AFE  88
        lda $0880,y          // $5AFF  B9 80 08
        cmp #$54             // $5B02  C9 54
        beq $5b09            // $5B04  F0 03
        jmp $598b            // $5B06  4C 8B 59
        dey                  // $5B09  88
        lda $0880,y          // $5B0A  B9 80 08
        cmp #$53             // $5B0D  C9 53
        beq $5b14            // $5B0F  F0 03
        jmp $598b            // $5B11  4C 8B 59
        dey                  // $5B14  88
        sty $08d6            // $5B15  8C D6 08
        lda #$84             // $5B18  A9 84
        ldx #$d6             // $5B1A  A2 D6
        ldy #$37             // $5B1C  A0 37
        jmp $5bbe            // $5B1E  4C BE 5B
        cmp #$49             // $5B21  C9 49
        beq $5b28            // $5B23  F0 03
        jmp $5b4b            // $5B25  4C 4B 5B
        dey                  // $5B28  88
        lda $0880,y          // $5B29  B9 80 08
        cmp #$4e             // $5B2C  C9 4E
        beq $5b33            // $5B2E  F0 03
        jmp $598b            // $5B30  4C 8B 59
        dey                  // $5B33  88
        lda $0880,y          // $5B34  B9 80 08
        cmp #$41             // $5B37  C9 41
        beq $5b3e            // $5B39  F0 03
        jmp $598b            // $5B3B  4C 8B 59
        dey                  // $5B3E  88
        sty $08d6            // $5B3F  8C D6 08
        lda #$9c             // $5B42  A9 9C
        ldx #$d5             // $5B44  A2 D5
        ldy #$37             // $5B46  A0 37
        jmp $5bbe            // $5B48  4C BE 5B
        cmp #$4a             // $5B4B  C9 4A
        beq $5b52            // $5B4D  F0 03
        jmp $5b75            // $5B4F  4C 75 5B
        dey                  // $5B52  88
        lda $0880,y          // $5B53  B9 80 08
        cmp #$4a             // $5B56  C9 4A
        beq $5b5d            // $5B58  F0 03
        jmp $598b            // $5B5A  4C 8B 59
        dey                  // $5B5D  88
        lda $0880,y          // $5B5E  B9 80 08
        cmp #$50             // $5B61  C9 50
        beq $5b68            // $5B63  F0 03
        jmp $598b            // $5B65  4C 8B 59
        dey                  // $5B68  88
        sty $08d6            // $5B69  8C D6 08
        lda #$78             // $5B6C  A9 78
        ldx #$d3             // $5B6E  A2 D3
        ldy #$37             // $5B70  A0 37
        jmp $5bbe            // $5B72  4C BE 5B
        cmp #$47             // $5B75  C9 47
        beq $5b7c            // $5B77  F0 03
        jmp $598b            // $5B79  4C 8B 59
        dey                  // $5B7C  88
        lda $0880,y          // $5B7D  B9 80 08
        cmp #$47             // $5B80  C9 47
        beq $5b87            // $5B82  F0 03
        jmp $598b            // $5B84  4C 8B 59
        dey                  // $5B87  88
        lda $0880,y          // $5B88  B9 80 08
        cmp #$50             // $5B8B  C9 50
        beq $5b92            // $5B8D  F0 03
        jmp $598b            // $5B8F  4C 8B 59
        dey                  // $5B92  88
        sty $08d6            // $5B93  8C D6 08
        lda #$6c             // $5B96  A9 6C
        ldx #$d3             // $5B98  A2 D3
        ldy #$37             // $5B9A  A0 37
        jmp $5bbe            // $5B9C  4C BE 5B
        cmp #$44             // $5B9F  C9 44
        beq $5ba6            // $5BA1  F0 03
        jmp $598b            // $5BA3  4C 8B 59
        dey                  // $5BA6  88
        lda $0880,y          // $5BA7  B9 80 08
        cmp #$57             // $5BAA  C9 57
        beq $5bb1            // $5BAC  F0 03
        jmp $598b            // $5BAE  4C 8B 59
        dey                  // $5BB1  88
        sty $08d6            // $5BB2  8C D6 08
        lda #$90             // $5BB5  A9 90
        ldx #$d4             // $5BB7  A2 D4
        ldy #$37             // $5BB9  A0 37
        jmp $5bbe            // $5BBB  4C BE 5B
        sta $5bd6            // $5BBE  8D D6 5B
        stx $5bdb            // $5BC1  8E DB 5B
        stx $5be7            // $5BC4  8E E7 5B
        sty $5bdc            // $5BC7  8C DC 5B
        sty $5be8            // $5BCA  8C E8 5B
        ldy $08d6            // $5BCD  AC D6 08
        lda #$00             // $5BD0  A9 00
        sta $0880,y          // $5BD2  99 80 08
        lda #$00             // $5BD5  A9 00
        sta $3806            // $5BD7  8D 06 38
        lda $37d3            // $5BDA  AD D3 37
        sta $3807            // $5BDD  8D 07 38
        jsr $5a72            // $5BE0  20 72 5A
        lda $3807            // $5BE3  AD 07 38
        sta $37d3            // $5BE6  8D D3 37
        jmp $598b            // $5BE9  4C 8B 59
        // data $5BEC-$5BFE (19 bytes)
        .byte $00,$00,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20
        .byte $20,$20,$20
        lda #$05             // $5BFF  A9 05
        sta $3807            // $5C01  8D 07 38
        ldx $3807            // $5C04  AE 07 38
        jsr $3850            // $5C07  20 50 38
        ldy #$00             // $5C0A  A0 00
        lda $08d9,y          // $5C0C  B9 D9 08
        sta $5bee,y          // $5C0F  99 EE 5B
        iny                  // $5C12  C8
        cpy #$0d             // $5C13  C0 0D
        bne $5c0c            // $5C15  D0 F5
        lda #$00             // $5C17  A9 00
        sta $5bed            // $5C19  8D ED 5B
        ldx $37d3            // $5C1C  AE D3 37
        lda #$60             // $5C1F  A9 60
        jsr $5c99            // $5C21  20 99 5C
        lda $5bed            // $5C24  AD ED 5B
        beq $5c2e            // $5C27  F0 05
        lda #$00             // $5C29  A9 00
        jmp $5c54            // $5C2B  4C 54 5C
        ldx $37d3            // $5C2E  AE D3 37
        lda #$6c             // $5C31  A9 6C
        jsr $5c99            // $5C33  20 99 5C
        lda $5bed            // $5C36  AD ED 5B
        beq $5c40            // $5C39  F0 05
        lda #$40             // $5C3B  A9 40
        jmp $5c54            // $5C3D  4C 54 5C
        ldx $37d3            // $5C40  AE D3 37
        lda #$78             // $5C43  A9 78
        jsr $5c99            // $5C45  20 99 5C
        lda $5bed            // $5C48  AD ED 5B
        beq $5c52            // $5C4B  F0 05
        lda #$80             // $5C4D  A9 80
        jmp $5c54            // $5C4F  4C 54 5C
        lda #$00             // $5C52  A9 00
        jsr $5c88            // $5C54  20 88 5C
        ldx $37d5            // $5C57  AE D5 37
        lda #$9c             // $5C5A  A9 9C
        jsr $5c99            // $5C5C  20 99 5C
        ldx $37d6            // $5C5F  AE D6 37
        lda #$84             // $5C62  A9 84
        jsr $5c99            // $5C64  20 99 5C
        ldx $37d4            // $5C67  AE D4 37
        lda #$90             // $5C6A  A9 90
        jsr $5c99            // $5C6C  20 99 5C
        lda $5bed            // $5C6F  AD ED 5B
        lsr a                // $5C72  4A
        lsr a                // $5C73  4A
        lsr a                // $5C74  4A
        ldy $3807            // $5C75  AC 07 38
        sta $cc00,y          // $5C78  99 00 CC
        iny                  // $5C7B  C8
        sty $3807            // $5C7C  8C 07 38
        cpy $081a            // $5C7F  CC 1A 08
        beq $5c87            // $5C82  F0 03
        jmp $5c04            // $5C84  4C 04 5C
        rts                  // $5C87  60
        ldx $01              // $5C88  A6 01
        sei                  // $5C8A  78
        ldy #$00             // $5C8B  A0 00
        sty $01              // $5C8D  84 01
        ldy $3807            // $5C8F  AC 07 38
        sta $d800,y          // $5C92  99 00 D8  colour RAM
        stx $01              // $5C95  86 01
        cli                  // $5C97  58
        rts                  // $5C98  60
        dex                  // $5C99  CA
        stx $5bec            // $5C9A  8E EC 5B
        sta $3806            // $5C9D  8D 06 38
        sta $5811            // $5CA0  8D 11 58
        cpx #$04             // $5CA3  E0 04
        beq $5ce1            // $5CA5  F0 3A
        ldx $5bec            // $5CA7  AE EC 5B
        jsr $3855            // $5CAA  20 55 38
        ldy #$00             // $5CAD  A0 00
        lda $5bee,y          // $5CAF  B9 EE 5B
        beq $5cbd            // $5CB2  F0 09
        cmp $08d9,y          // $5CB4  D9 D9 08
        bne $5cd6            // $5CB7  D0 1D
        iny                  // $5CB9  C8
        jmp $5caf            // $5CBA  4C AF 5C
        lda $08d9,y          // $5CBD  B9 D9 08
        bne $5cd6            // $5CC0  D0 14
        sec                  // $5CC2  38
        ror $5bed            // $5CC3  6E ED 5B
        lda $5811            // $5CC6  AD 11 58
        cmp #$84             // $5CC9  C9 84
        bne $5cd5            // $5CCB  D0 08
        ldy $3807            // $5CCD  AC 07 38
        lda #$2a             // $5CD0  A9 2A
        sta $ce00,y          // $5CD2  99 00 CE
        rts                  // $5CD5  60
        ldx $5bec            // $5CD6  AE EC 5B
        dex                  // $5CD9  CA
        stx $5bec            // $5CDA  8E EC 5B
        cpx #$04             // $5CDD  E0 04
        bne $5ca7            // $5CDF  D0 C6
        clc                  // $5CE1  18
        ror $5bed            // $5CE2  6E ED 5B
        rts                  // $5CE5  60
        // data $5CE6-$6A00 (3355 bytes)
        .byte $13,$14,$05,$12,$05,$0F,$36,$16,$0F,$09,$03,$05,$91,$01,$09,$1D
        .byte $9F,$50,$4C,$41,$59,$49,$4E,$47,$3A,$0D,$11,$1D,$1D,$1D,$1D,$00
        .byte $13,$01,$06,$11,$99,$01,$04,$1D,$D4,$48,$45,$20,$D3,$54,$45,$52
        .byte $45,$4F,$20,$D0,$4C,$41,$59,$45,$52,$20,$CB,$45,$59,$42,$4F,$41
        .byte $52,$44,$20,$05,$D6,$31,$30,$2E,$33,$0D,$0D,$01,$07,$1D,$9E,$D3
        .byte $54,$45,$52,$45,$4F,$20,$99,$C3,$CF,$CE,$C3,$C5,$D0,$D4,$05,$20
        .byte $41,$4E,$44,$20,$9A,$C4,$C5,$D3,$C9,$C7,$CE,$0D,$01,$05,$1D,$05
        .byte $28,$43,$29,$20,$31,$39,$38,$37,$2C,$38,$38,$20,$99,$CD,$41,$52
        .byte $4B,$20,$C1,$2E,$20,$C4,$49,$43,$4B,$45,$4E,$53,$4F,$4E,$0D,$0D
        .byte $1D,$1D,$9F,$C3,$4F,$4E,$43,$45,$52,$54,$20,$54,$48,$45,$4D,$45
        .byte $20,$42,$59,$20,$20,$CA,$45,$52,$52,$59,$20,$D2,$4F,$54,$48,$20
        .byte $28,$C4,$52,$CA,$35,$29,$0D,$1D,$99,$D0,$52,$4F,$47,$52,$41,$4D
        .byte $20,$49,$53,$20,$44,$45,$44,$49,$43,$41,$54,$45,$44,$20,$54,$4F
        .byte $20,$05,$C2,$49,$4C,$4C,$20,$C4,$49,$43,$4B,$45,$4E,$53,$4F,$4E
        .byte $0D,$0D,$1D,$1D,$1D,$9C,$D4,$48,$45,$20,$4F,$52,$49,$47,$49,$4E
        .byte $41,$4C,$20,$D3,$49,$44,$D0,$4C,$41,$59,$45,$52,$20,$28,$43,$29
        .byte $20,$49,$53,$20,$46,$52,$4F,$4D,$0D,$1D,$20,$C3,$4F,$4D,$50,$55
        .byte $54,$45,$21,$27,$53,$20,$CD,$55,$53,$49,$43,$20,$D3,$59,$53,$54
        .byte $45,$4D,$20,$46,$4F,$52,$20,$54,$48,$45,$20,$C3,$2D,$36,$34,$20
        .byte $0D,$01,$06,$1D,$C1,$4E,$44,$20,$31,$32,$38,$2D,$C2,$59,$20,$C3
        .byte $52,$41,$49,$47,$20,$C3,$48,$41,$4D,$42,$45,$52,$4C,$41,$49,$4E
        .byte $0D,$0D,$00,$1D,$1D,$1D,$05,$C9,$4E,$53,$45,$52,$54,$20,$CD,$55
        .byte $53,$49,$43,$20,$C4,$49,$53,$4B,$20,$41,$4E,$44,$20,$D0,$52,$45
        .byte $53,$53,$20,$D2,$C5,$D4,$D5,$D2,$CE,$0D,$91,$00,$93,$1C,$01,$0C
        .byte $0D,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$D1,$55,$49,$54,$20
        .byte $28,$D9,$29,$45,$53,$20,$4F,$52,$20,$28,$CE,$29,$4F,$3F,$00,$93
        .byte $01,$0C,$0D,$05,$01,$07,$20,$50,$4C,$45,$41,$53,$45,$20,$57,$41
        .byte $49,$54,$20,$2D,$20,$41,$44,$44,$49,$4E,$47,$20,$53,$54,$41,$4D
        .byte $50,$0D,$00,$9A,$1D,$01,$09,$20,$D3,$43,$41,$4E,$4E,$49,$4E,$47
        .byte $20,$20,$C4,$49,$52,$45,$43,$54,$4F,$52,$59,$01,$09,$20,$0D,$9F
        .byte $1D,$01,$0D,$20,$C6,$4F,$55,$4E,$44,$20,$20,$23,$01,$10,$20,$0D
        .byte $00,$93,$96,$01,$0A,$0D,$20,$20,$CD,$55,$53,$49,$43,$20,$46,$49
        .byte $4C,$45,$53,$20,$41,$52,$45,$20,$4E,$4F,$54,$20,$50,$52,$45,$53
        .byte $45,$4E,$54,$20,$4F,$4E,$20,$54,$48,$49,$53,$0D,$20,$44,$49,$53
        .byte $4B,$2E,$20,$20,$D0,$52,$45,$53,$53,$20,$3C,$D2,$C5,$D4,$D5,$D2
        .byte $CE,$3E,$20,$57,$48,$45,$4E,$20,$44,$49,$53,$4B,$20,$49,$53,$20
        .byte $49,$4E,$0D,$01,$0F,$20,$54,$48,$45,$20,$44,$52,$49,$56,$45,$2E
        .byte $0D,$00,$91,$01,$09,$1D,$9E,$4C,$4F,$41,$44,$49,$4E,$47,$3A,$20
        .byte $20,$00,$93,$9C,$01,$0C,$0D,$D3,$41,$56,$49,$4E,$47,$20,$43,$4F
        .byte $4E,$46,$49,$47,$55,$52,$41,$54,$49,$4F,$4E,$20,$46,$49,$4C,$45
        .byte $2C,$20,$50,$4C,$45,$41,$53,$45,$20,$57,$41,$49,$54,$2E,$00,$93
        .byte $1E,$01,$0C,$0D,$C5,$4E,$54,$45,$52,$20,$43,$4F,$4D,$4D,$41,$4E
        .byte $44,$3A,$20,$00,$13,$9B,$01,$12,$1D,$B0,$01,$13,$C0,$AE,$0D,$01
        .byte $12,$1D,$DD,$20,$20,$99,$C3,$4F,$4D,$4D,$41,$4E,$44,$20,$CC,$49
        .byte $53,$54,$49,$4E,$47,$20,$20,$9B,$DD,$0D,$01,$12,$1D,$AB,$01,$13
        .byte $C0,$B3,$0D,$01,$12,$1D,$DD,$05,$27,$99,$31,$05,$2D,$99,$39,$05
        .byte $27,$20,$9E,$23,$20,$4F,$46,$20,$D2,$45,$50,$45,$41,$54,$53,$20
        .byte $9B,$DD,$0D,$01,$12,$1D,$DD,$05,$27,$99,$2B,$05,$27,$9E,$4F,$52
        .byte $05,$27,$99,$2D,$05,$27,$20,$9E,$CD,$4F,$56,$45,$20,$42,$59,$20
        .byte $35,$20,$9B,$DD,$0D,$01,$12,$1D,$DD,$05,$27,$99,$5F,$05,$27,$20
        .byte $9E,$D3,$41,$56,$45,$20,$C3,$4F,$4E,$46,$49,$47,$55,$52,$45,$20
        .byte $9B,$DD,$0D,$01,$12,$1D,$DD,$05,$27,$99,$D3,$05,$27,$20,$9E,$D3
        .byte $45,$54,$20,$CD,$C9,$C4,$C9,$20,$C3,$48,$41,$4E,$20,$20,$9B,$DD
        .byte $0D,$01,$12,$1D,$DD,$05,$27,$99,$C1,$05,$27,$20,$9E,$C1,$44,$44
        .byte $52,$45,$53,$53,$20,$05,$28,$01,$04,$20,$29,$20,$9B,$DD,$0D,$01
        .byte $12,$1D,$DD,$05,$27,$99,$CB,$05,$27,$20,$9E,$CB,$45,$59,$42,$4F
        .byte $41,$52,$44,$20,$05,$28,$20,$20,$20,$29,$20,$9B,$DD,$0D,$01,$12
        .byte $1D,$DD,$05,$27,$99,$CD,$05,$27,$20,$9E,$CD,$4F,$44,$45,$20,$05
        .byte $28,$01,$06,$20,$29,$20,$20,$9B,$DD,$0D,$01,$12,$1D,$DD,$05,$27
        .byte $99,$C6,$05,$27,$20,$9E,$C6,$41,$53,$54,$20,$CC,$4F,$41,$44,$20
        .byte $05,$28,$20,$20,$20,$29,$9B,$DD,$0D,$01,$12,$1D,$DD,$05,$27,$99
        .byte $D8,$05,$27,$20,$9E,$C1,$55,$58,$20,$CB,$45,$59,$53,$20,$05,$28
        .byte $20,$20,$20,$29,$20,$9B,$DD,$0D,$01,$12,$1D,$DD,$05,$27,$99,$CC
        .byte $05,$27,$20,$9E,$D0,$49,$43,$54,$55,$52,$45,$53,$20,$05,$28,$20
        .byte $20,$20,$29,$20,$9B,$DD,$0D,$01,$12,$1D,$DD,$05,$27,$99,$C9,$05
        .byte $27,$20,$9E,$C9,$4E,$50,$55,$54,$20,$C4,$45,$56,$20,$05,$28,$20
        .byte $20,$29,$20,$9B,$DD,$0D,$01,$12,$1D,$DD,$05,$27,$99,$C5,$05,$27
        .byte $20,$9E,$C5,$58,$50,$41,$4E,$44,$45,$52,$20,$05,$28,$20,$20,$29
        .byte $20,$20,$9B,$DD,$0D,$01,$12,$1D,$AB,$C0,$C0,$C0,$B3,$96,$31,$32
        .byte $33,$34,$35,$36,$37,$38,$39,$C1,$C2,$C3,$C4,$C5,$C6,$9B,$DD,$0D
        .byte $01,$12,$1D,$DD,$9F,$CD,$D6,$31,$05,$2D,$99,$01,$0F,$20,$9B,$DD
        .byte $0D,$01,$12,$1D,$DD,$9F,$CD,$D6,$32,$05,$2D,$99,$01,$0F,$20,$9B
        .byte $DD,$0D,$01,$12,$1D,$DD,$9F,$CD,$D6,$33,$05,$2D,$99,$01,$0F,$20
        .byte $9B,$DD,$0D,$01,$12,$1D,$DD,$9F,$CD,$D6,$34,$05,$2D,$99,$01,$0F
        .byte $20,$9B,$DD,$0D,$01,$12,$1D,$DD,$9F,$CD,$D6,$35,$05,$2D,$99,$01
        .byte $0F,$20,$9B,$DD,$0D,$01,$12,$1D,$DD,$9F,$CD,$D6,$36,$05,$2D,$99
        .byte $01,$0F,$20,$9B,$DD,$0D,$01,$12,$1D,$AB,$01,$13,$C0,$B3,$0D,$01
        .byte $12,$1D,$DD,$05,$27,$9A,$C3,$CF,$CD,$20,$CB,$C5,$D9,$05,$27,$20
        .byte $99,$CD,$45,$4E,$55,$20,$23,$05,$31,$20,$20,$9B,$DD,$0D,$01,$12
        .byte $1D,$AD,$01,$13,$C0,$BD,$00,$0E,$08,$93,$9B,$B0,$01,$10,$C0,$AE
        .byte $B0,$01,$13,$C0,$AE,$0D,$DD,$20,$9F,$D3,$4F,$4E,$47,$20,$20,$D3
        .byte $45,$4C,$45,$43,$54,$4F,$52,$20,$9B,$DD,$DD,$20,$20,$99,$C3,$4F
        .byte $4D,$4D,$41,$4E,$44,$20,$CC,$49,$53,$54,$49,$4E,$47,$20,$20,$9B
        .byte $DD,$0D,$AB,$01,$10,$C0,$B3,$AB,$01,$13,$C0,$B3,$0D,$DD,$20,$B0
        .byte $01,$0C,$C0,$AE,$20,$DD,$DD,$05,$27,$96,$C6,$31,$05,$27,$20,$9C
        .byte $D0,$4C,$41,$59,$20,$D3,$4F,$4E,$47,$01,$05,$20,$9B,$DD,$0D,$DD
        .byte $20,$DD,$01,$0C,$20,$DD,$20,$DD,$DD,$05,$27,$96,$C6,$32,$05,$27
        .byte $20,$9C,$D0,$4C,$41,$59,$20,$D3,$45,$4C,$45,$43,$54,$45,$44,$20
        .byte $9B,$DD,$0D,$DD,$20,$DD,$01,$0C,$20,$DD,$20,$DD,$DD,$05,$27,$96
        .byte $C6,$33,$05,$27,$20,$9C,$D0,$4C,$41,$59,$20,$C1,$4C,$4C,$20,$D3
        .byte $4F,$4E,$47,$53,$9B,$DD,$0D,$DD,$20,$DD,$01,$0C,$20,$DD,$20,$DD
        .byte $DD,$05,$27,$96,$C6,$37,$05,$27,$20,$9C,$D0,$4C,$41,$59,$20,$41
        .byte $4C,$4C,$20,$46,$52,$4F,$4D,$20,$9B,$DD,$0D,$DD,$20,$DD,$01,$0C
        .byte $20,$DD,$20,$DD,$DD,$01,$05,$20,$9C,$D3,$45,$4C,$45,$43,$54,$45
        .byte $44,$20,$D3,$4F,$4E,$47,$20,$9B,$DD,$0D,$AB,$C0,$B3,$01,$0C,$20
        .byte $AB,$C0,$B3,$DD,$05,$27,$96,$D2,$C5,$D4,$D5,$D2,$CE,$05,$27,$20
        .byte $9C,$D3,$45,$4C,$45,$43,$54,$01,$04,$20,$9B,$DD,$0D,$DD,$20,$DD
        .byte $01,$0C,$20,$DD,$20,$DD,$DD,$05,$27,$96,$D2,$05,$27,$9C,$4F,$52
        .byte $05,$27,$96,$D0,$05,$27,$20,$9C,$D2,$45,$50,$45,$41,$54,$01,$04
        .byte $20,$9B,$DD,$0D,$AB,$C0,$B3,$01,$0C,$20,$AB,$C0,$B3,$DD,$01,$09
        .byte $20,$9C,$CC,$41,$53,$54,$20,$D3,$4F,$4E,$47,$20,$9B,$DD,$0D,$DD
        .byte $20,$DD,$01,$0C,$20,$DD,$20,$DD,$DD,$05,$27,$96,$C6,$34,$05,$27
        .byte $20,$9C,$D2,$45,$50,$45,$41,$54,$20,$05,$28,$20,$20,$20,$29,$20
        .byte $20,$9B,$DD,$0D,$DD,$20,$DD,$01,$0C,$20,$DD,$20,$DD,$DD,$05,$27
        .byte $96,$C6,$35,$05,$27,$20,$9C,$C3,$48,$41,$4E,$47,$45,$20,$C4,$49
        .byte $53,$4B,$20,$20,$20,$9B,$DD,$0D,$DD,$20,$DD,$01,$0C,$20,$DD,$20
        .byte $DD,$DD,$05,$27,$96,$C6,$36,$05,$27,$20,$9C,$C3,$4C,$45,$41,$52
        .byte $20,$D3,$45,$4C,$45,$43,$54,$45,$44,$9B,$DD,$0D,$DD,$20,$AD,$C0
        .byte $C0,$C0,$B2,$01,$04,$C0,$B2,$C0,$C0,$C0,$BD,$20,$DD,$DD,$05,$27
        .byte $96,$C6,$38,$05,$27,$20,$9C,$C5,$58,$49,$54,$20,$D0,$4C,$41,$59
        .byte $45,$52,$20,$20,$20,$9B,$DD,$0D,$DD,$01,$05,$20,$DD,$90,$D0,$C1
        .byte $D3,$D7,$9B,$DD,$01,$05,$20,$DD,$AB,$01,$13,$C0,$B3,$0D,$AB,$01
        .byte $05,$C0,$B1,$01,$04,$C0,$B1,$01,$05,$C0,$B3,$DD,$05,$27,$9A,$2C
        .byte $05,$27,$20,$99,$D0,$4C,$41,$59,$20,$CC,$45,$46,$54,$20,$D3,$49
        .byte $44,$45,$20,$9B,$DD,$0D,$DD,$1C,$C1,$52,$52,$4F,$57,$53,$20,$CD
        .byte $4F,$56,$45,$20,$CC,$49,$53,$54,$9B,$DD,$DD,$05,$27,$9A,$2E,$05
        .byte $27,$20,$99,$D0,$4C,$41,$59,$20,$D2,$49,$47,$48,$54,$20,$D3,$49
        .byte $44,$45,$9B,$DD,$0D,$AB,$01,$10,$C0,$B3,$DD,$05,$27,$9A,$C3,$05
        .byte $27,$20,$99,$C4,$CF,$D3,$20,$C3,$4F,$4D,$4D,$41,$4E,$44,$53,$20
        .byte $20,$20,$9B,$DD,$0D,$DD,$20,$99,$D3,$54,$45,$52,$45,$4F,$20,$20
        .byte $D0,$4C,$41,$59,$45,$52,$20,$9B,$DD,$DD,$05,$27,$9A,$C4,$05,$27
        .byte $20,$99,$C4,$49,$53,$4B,$20,$C4,$49,$52,$45,$43,$54,$4F,$52,$59
        .byte $20,$9B,$DD,$0D,$DD,$20,$20,$99,$D6,$45,$52,$53,$49,$4F,$4E,$20
        .byte $05,$31,$30,$2E,$33,$9E,$20,$20,$9B,$DD,$DD,$05,$27,$9A,$C8,$CF
        .byte $CD,$C5,$05,$27,$20,$99,$D4,$4F,$50,$20,$4F,$46,$20,$CC,$49,$53
        .byte $54,$20,$9B,$DD,$0D,$DD,$20,$20,$20,$98,$2D,$2D,$9B,$3D,$3D,$05
        .byte $2A,$2A,$9B,$3D,$3D,$98,$2D,$2D,$20,$20,$20,$9B,$DD,$DD,$05,$27
        .byte $9A,$C3,$CC,$D2,$05,$27,$20,$99,$C2,$4F,$54,$54,$4F,$4D,$20,$CC
        .byte $49,$53,$54,$20,$20,$9B,$DD,$0D,$DD,$01,$07,$20,$9A,$C2,$59,$01
        .byte $07,$20,$9B,$DD,$DD,$05,$27,$9A,$D3,$D0,$C1,$C3,$C5,$05,$27,$20
        .byte $99,$D0,$41,$52,$41,$4D,$45,$54,$45,$52,$53,$20,$9B,$DD,$0D,$DD
        .byte $20,$9A,$CD,$41,$52,$4B,$20,$C4,$49,$43,$4B,$45,$4E,$53,$4F,$4E
        .byte $20,$9B,$DD,$DD,$05,$27,$9A,$C3,$CF,$CD,$20,$CB,$C5,$D9,$05,$27
        .byte $20,$99,$CD,$45,$4E,$55,$20,$23,$05,$32,$20,$20,$9B,$DD,$0D,$AD
        .byte $01,$10,$C0,$BD,$AD,$01,$13,$C0,$BD,$00,$13,$01,$0A,$11,$05,$B0
        .byte $01,$12,$C0,$B2,$01,$0C,$C0,$AE,$0D,$DD,$99,$20,$D3,$54,$45,$52
        .byte $45,$4F,$20,$20,$CD,$4F,$44,$49,$46,$49,$45,$52,$20,$05,$DD,$99
        .byte $20,$20,$C3,$4F,$4E,$54,$52,$4F,$4C,$53,$20,$20,$05,$DD,$0D,$DD
        .byte $01,$12,$A3,$DD,$01,$0C,$A3,$DD,$0D,$DD,$9F,$20,$D0,$4C,$41,$59
        .byte $42,$41,$43,$4B,$3A,$20,$9E,$53,$54,$45,$52,$45,$4F,$20,$05,$DD
        .byte $9C,$C1,$52,$52,$4F,$57,$53,$2D,$CE,$4F,$54,$45,$53,$05,$DD,$0D
        .byte $DD,$20,$01,$08,$A3,$01,$09,$20,$DD,$9C,$CC,$2F,$D2,$2D,$D3,$49
        .byte $44,$45,$20,$20,$20,$20,$05,$DD,$0D,$DD,$96,$20,$D6,$4F,$49,$43
        .byte $45,$20,$20,$CD,$2F,$D3,$20,$CE,$4F,$54,$45,$53,$20,$05,$DD,$9C
        .byte $C6,$31,$2D,$D3,$4F,$4E,$47,$20,$CD,$2F,$D3,$20,$05,$DD,$0D,$DD
        .byte $20,$01,$05,$A3,$20,$20,$A3,$A3,$A3,$20,$01,$05,$A3,$20,$DD,$9C
        .byte $C6,$33,$2D,$D6,$4F,$49,$43,$45,$20,$20,$20,$20,$05,$DD,$0D,$DD
        .byte $20,$20,$20,$00,$00,$00,$99,$20,$20,$20,$20,$20,$00,$9E,$20,$20
        .byte $20,$00,$00,$20,$9A,$00,$05,$20,$DD,$9C,$C6,$35,$2D,$D6,$4F,$49
        .byte $43,$45,$20,$CD,$2F,$D3,$05,$DD,$0D,$DD,$20,$20,$20,$00,$00,$00
        .byte $99,$20,$20,$20,$20,$20,$00,$9E,$20,$20,$20,$00,$00,$20,$9A,$00
        .byte $05,$20,$DD,$9C,$C6,$37,$2D,$C5,$58,$49,$54,$20,$20,$20,$20,$20
        .byte $05,$DD,$0D,$DD,$20,$20,$20,$00,$00,$00,$99,$20,$20,$20,$20,$20
        .byte $00,$9E,$20,$20,$20,$00,$00,$20,$9A,$00,$05,$20,$DD,$9C,$C6,$38
        .byte $2D,$D3,$54,$41,$4D,$50,$20,$4D,$55,$53,$05,$DD,$0D,$AD,$01,$12
        .byte $C0,$B1,$01,$0C,$C0,$BD,$0D,$00,$8E,$1E,$13,$92,$9B,$20,$B0,$01
        .byte $1A,$C0,$AE,$20,$20,$1C,$DD,$99,$54,$48,$45,$20,$42,$41,$4E,$44
        .byte $9B,$20,$DD,$05,$53,$54,$45,$52,$45,$4F,$20,$9A,$53,$49,$44,$2D
        .byte $50,$4C,$41,$59,$45,$52,$20,$99,$4B,$45,$59,$42,$4F,$41,$52,$44
        .byte $9B,$DD,$20,$20,$1C,$AB,$01,$08,$C0,$9B,$20,$AD,$C0,$C0,$AE,$9C
        .byte $42,$59,$20,$9F,$4D,$41,$52,$4B,$20,$9E,$41,$2E,$20,$81,$44,$49
        .byte $43,$4B,$45,$4E,$53,$4F,$4E,$9B,$B0,$C0,$C0,$BD,$20,$20,$1C,$DD
        .byte $20,$90,$54,$41,$4B,$49,$4E,$47,$0D,$9E,$31,$30,$2E,$33,$9B,$AD
        .byte $01,$14,$C0,$BD,$9E,$31,$30,$2E,$33,$20,$1C,$DD,$20,$90,$41,$20
        .byte $52,$45,$53,$54,$0D,$98,$12,$20,$01,$1D,$AF,$20,$92,$1C,$DD,$20
        .byte $90,$01,$06,$C0,$97,$0D,$12,$20,$05,$92,$B6,$A7,$A7,$12,$DD,$92
        .byte $A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD
        .byte $92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD
        .byte $92,$A7,$A7,$A7,$92,$B5,$98,$12,$20,$92,$1C,$DD,$97,$0D,$12,$20
        .byte $05,$92,$B6,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7
        .byte $12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7
        .byte $A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$92,$B5,$98,$12
        .byte $20,$92,$1C,$DD,$97,$0D,$12,$20,$05,$92,$B6,$12,$01,$1B,$DD,$92
        .byte $B5,$98,$12,$20,$92,$1C,$DD,$12,$9F,$31,$96,$32,$99,$33,$92,$20
        .byte $20,$12,$9F,$34,$96,$35,$99,$36,$97,$12,$20,$05,$92,$B6,$12,$01
        .byte $1B,$DD,$92,$B5,$98,$12,$20,$92,$1C,$AB,$01,$08,$C0,$97,$12,$97
        .byte $20,$92,$01,$1D,$C0,$98,$12,$20,$92,$1C,$DD,$9C,$54,$2D,$97,$0D
        .byte $12,$20,$05,$92,$B6,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92
        .byte $A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92
        .byte $A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$92,$B5
        .byte $98,$12,$20,$92,$1C,$DD,$9F,$56,$20,$4C,$20,$20,$52,$97,$0D,$12
        .byte $20,$05,$92,$B6,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7
        .byte $A7,$12,$DD,$92,$A7,$A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7
        .byte $A7,$A7,$12,$DD,$92,$A7,$A7,$12,$DD,$92,$A7,$A7,$A7,$92,$B5,$98
        .byte $12,$20,$92,$1C,$DD,$9C,$31,$97,$0D,$12,$20,$05,$92,$B6,$12,$01
        .byte $1B,$DD,$92,$B5,$98,$12,$20,$92,$1C,$DD,$9C,$32,$0D,$97,$12,$20
        .byte $05,$92,$B6,$12,$01,$1B,$DD,$92,$B5,$98,$12,$20,$92,$1C,$DD,$9C
        .byte $33,$0D,$12,$97,$20,$01,$1D,$B8,$98,$12,$20,$92,$1C,$AD,$01,$08
        .byte $C0,$0D,$9A,$B0,$B2,$B2,$01,$22,$C0,$B2,$B2,$AE,$DD,$12,$9E,$DD
        .byte $92,$9A,$DD,$01,$06,$20,$90,$53,$45,$41,$52,$43,$48,$49,$4E,$47
        .byte $20,$46,$4F,$52,$20,$2E,$50,$49,$43,$9A,$01,$0A,$20,$DD,$12,$9E
        .byte $DD,$92,$9A,$DD,$DD,$12,$9E,$DD,$92,$9A,$DD,$01,$06,$20,$90,$53
        .byte $45,$41,$52,$43,$48,$49,$4E,$47,$20,$46,$4F,$52,$20,$2E,$41,$4E
        .byte $49,$9A,$01,$0A,$20,$DD,$12,$9E,$DD,$92,$9A,$DD,$DD,$12,$9E,$DD
        .byte $92,$9A,$DD,$01,$06,$20,$90,$53,$45,$41,$52,$43,$48,$49,$4E,$47
        .byte $20,$46,$4F,$52,$20,$2E,$4D,$55,$53,$9A,$01,$0A,$20,$DD,$12,$9E
        .byte $DD,$92,$9A,$DD,$DD,$12,$9E,$DD,$92,$9A,$DD,$01,$06,$20,$90,$53
        .byte $45,$41,$52,$43,$48,$49,$4E,$47,$20,$46,$4F,$52,$20,$2E,$53,$54
        .byte $52,$9A,$01,$0A,$20,$DD,$12,$9E,$DD,$92,$9A,$DD,$DD,$12,$9E,$DD
        .byte $92,$9A,$DD,$01,$06,$20,$90,$53,$45,$41,$52,$43,$48,$49,$4E,$47
        .byte $20,$46,$4F,$52,$20,$2E,$57,$44,$53,$9A,$01,$0A,$20,$DD,$12,$9E
        .byte $DD,$92,$9A,$DD,$9A,$AD,$B1,$B1,$01,$22,$C0,$B1,$B1,$BD,$20,$9C
        .byte $28,$9E,$46,$35,$9C,$29,$99,$20,$41,$42,$4F,$52,$54,$53,$20,$2D
        .byte $20,$9C,$28,$9E,$46,$37,$9C,$29,$99,$20,$4F,$52,$20,$9C,$28,$9E
        .byte $53,$50,$41,$43,$45,$9C,$29,$99,$20,$42,$59,$50,$41,$53,$53,$45
        .byte $53,$0D,$20,$20,$9C,$28,$9E,$50,$9C,$29,$99,$41,$55,$53,$45,$20
        .byte $2D,$20,$9C,$28,$9E,$46,$9C,$29,$99,$41,$53,$54,$20,$2D,$20,$9C
        .byte $28,$9E,$53,$9C,$29,$99,$4C,$4F,$57,$20,$2D,$20,$9C,$28,$9E,$4E
        .byte $9C,$29,$99,$4F,$52,$4D,$41,$4C,$13,$01,$10,$11,$00,$30,$3A,$54
        .byte $48,$45,$20,$42,$41,$4E,$44,$2C,$50,$2C,$52
        lda #$0f             // $6A01  A9 0F
        ldx #$08             // $6A03  A2 08
        tay                  // $6A05  A8
        jsr $ffba            // $6A06  20 BA FF  SETLFS
        lda #$00             // $6A09  A9 00
        jsr $ffbd            // $6A0B  20 BD FF  SETNAM
        jsr $ffc0            // $6A0E  20 C0 FF  OPEN
        lda #$08             // $6A11  A9 08
        ldx #$08             // $6A13  A2 08
        tay                  // $6A15  A8
        jsr $ffba            // $6A16  20 BA FF  SETLFS
        lda #$0e             // $6A19  A9 0E
        ldx #$f3             // $6A1B  A2 F3
        ldy #$69             // $6A1D  A0 69
        jsr $ffbd            // $6A1F  20 BD FF  SETNAM
        jsr $ffc0            // $6A22  20 C0 FF  OPEN
        ldx #$08             // $6A25  A2 08
        jsr $ffc6            // $6A27  20 C6 FF  CHKIN
        jsr $ffe4            // $6A2A  20 E4 FF  GETIN
        sta $171c            // $6A2D  8D 1C 17
        jsr $ffe4            // $6A30  20 E4 FF  GETIN
        sta $171d            // $6A33  8D 1D 17
        jsr $ffb7            // $6A36  20 B7 FF  CLRCHN
        cmp #$00             // $6A39  C9 00
        beq $6a58            // $6A3B  F0 1B
        lda #$08             // $6A3D  A9 08
        jsr $ffc3            // $6A3F  20 C3 FF  CLOSE
        ldx #$0f             // $6A42  A2 0F
        jsr $ffc6            // $6A44  20 C6 FF  CHKIN
        ldy #$00             // $6A47  A0 00
        jsr $ffe4            // $6A49  20 E4 FF  GETIN
        iny                  // $6A4C  C8
        bne $6a49            // $6A4D  D0 FA
        lda #$0f             // $6A4F  A9 0F
        jsr $ffc3            // $6A51  20 C3 FF  CLOSE
        jsr $ffe7            // $6A54  20 E7 FF
        rts                  // $6A57  60
        lda $171c            // $6A58  AD 1C 17
        sta $4e04            // $6A5B  8D 04 4E
        lda $171d            // $6A5E  AD 1D 17
        sta $4e09            // $6A61  8D 09 4E
        jsr $ffe4            // $6A64  20 E4 FF  GETIN
        sta $4e0e            // $6A67  8D 0E 4E
        jsr $ffe4            // $6A6A  20 E4 FF  GETIN
        sta $4dff            // $6A6D  8D FF 4D
        jsr $ffe4            // $6A70  20 E4 FF  GETIN
        sta $4de0            // $6A73  8D E0 4D
        jsr $ffe4            // $6A76  20 E4 FF  GETIN
        sta $4de5            // $6A79  8D E5 4D
        jsr $ffe4            // $6A7C  20 E4 FF  GETIN
        sta $4da7            // $6A7F  8D A7 4D
        jsr $ffe4            // $6A82  20 E4 FF  GETIN
        sta $4db1            // $6A85  8D B1 4D
        jsr $ffe4            // $6A88  20 E4 FF  GETIN
        sta $4dac            // $6A8B  8D AC 4D
        jsr $ffe4            // $6A8E  20 E4 FF  GETIN
        sta $4db6            // $6A91  8D B6 4D
        jsr $ffe4            // $6A94  20 E4 FF  GETIN
        sta $4da2            // $6A97  8D A2 4D
        jsr $ffe4            // $6A9A  20 E4 FF  GETIN
        sta $4dbb            // $6A9D  8D BB 4D
        jsr $ffe4            // $6AA0  20 E4 FF  GETIN
        sta $1978            // $6AA3  8D 78 19
        jsr $ffe4            // $6AA6  20 E4 FF  GETIN
        sta $199e            // $6AA9  8D 9E 19
        jsr $ffe4            // $6AAC  20 E4 FF  GETIN
        sta $198b            // $6AAF  8D 8B 19
        ldy #$00             // $6AB2  A0 00
        jsr $ffe4            // $6AB4  20 E4 FF  GETIN
        sta $1725,y          // $6AB7  99 25 17
        iny                  // $6ABA  C8
        cpy $1978            // $6ABB  CC 78 19
        bne $6ab4            // $6ABE  D0 F4
        ldy #$00             // $6AC0  A0 00
        jsr $ffe4            // $6AC2  20 E4 FF  GETIN
        sta $1777,y          // $6AC5  99 77 17
        iny                  // $6AC8  C8
        cpy $199e            // $6AC9  CC 9E 19
        bne $6ac2            // $6ACC  D0 F4
        ldy #$00             // $6ACE  A0 00
        jsr $ffe4            // $6AD0  20 E4 FF  GETIN
        sta $174e,y          // $6AD3  99 4E 17
        iny                  // $6AD6  C8
        cpy $198b            // $6AD7  CC 8B 19
        bne $6ad0            // $6ADA  D0 F4
        ldy #$00             // $6ADC  A0 00
        jsr $ffe4            // $6ADE  20 E4 FF  GETIN
        sta $39c0,y          // $6AE1  99 C0 39
        iny                  // $6AE4  C8
        bne $6ade            // $6AE5  D0 F7
        inc $6ae3            // $6AE7  EE E3 6A
        lda $6ae3            // $6AEA  AD E3 6A
        cmp #$3f             // $6AED  C9 3F
        bne $6ade            // $6AEF  D0 ED
        jmp $6a3d            // $6AF1  4C 3D 6A
        lda #$93             // $6AF4  A9 93
        jsr $ffd2            // $6AF6  20 D2 FF  CHROUT
        lda #$00             // $6AF9  A9 00
        sta $d021            // $6AFB  8D 21 D0  background
        sta $d020            // $6AFE  8D 20 D0  border
        sta $07f7            // $6B01  8D F7 07
        jsr $7095            // $6B04  20 95 70
        lda $5ce6            // $6B07  AD E6 5C
        sta $c000            // $6B0A  8D 00 C0
        ldy $6b08            // $6B0D  AC 08 6B
        iny                  // $6B10  C8
        bne $6b16            // $6B11  D0 03
        inc $6b09            // $6B13  EE 09 6B
        sty $6b08            // $6B16  8C 08 6B
        ldy $6b0b            // $6B19  AC 0B 6B
        iny                  // $6B1C  C8
        bne $6b22            // $6B1D  D0 03
        inc $6b0c            // $6B1F  EE 0C 6B
        sty $6b0b            // $6B22  8C 0B 6B
        lda $6b0b            // $6B25  AD 0B 6B
        cmp #$00             // $6B28  C9 00
        bne $6b07            // $6B2A  D0 DB
        lda $6b0c            // $6B2C  AD 0C 6B
        cmp #$cb             // $6B2F  C9 CB
        bne $6b07            // $6B31  D0 D4
        jsr $7186            // $6B33  20 86 71
        ldy #$00             // $6B36  A0 00
        lda $7104,y          // $6B38  B9 04 71
        sta $ca00,y          // $6B3B  99 00 CA
        iny                  // $6B3E  C8
        bne $6b38            // $6B3F  D0 F7
        lda $0330            // $6B41  AD 30 03
        sta $098c            // $6B44  8D 8C 09
        lda $0331            // $6B47  AD 31 03
        sta $098d            // $6B4A  8D 8D 09
        lda #$93             // $6B4D  A9 93
        jsr $ffd2            // $6B4F  20 D2 FF  CHROUT
        lda #$cf             // $6B52  A9 CF
        sta $0337            // $6B54  8D 37 03
        sta $0334            // $6B57  8D 34 03
        sta $0811            // $6B5A  8D 11 08
        lda #$0b             // $6B5D  A9 0B
        sta $d011            // $6B5F  8D 11 D0  VIC ctrl1
        lda #$05             // $6B62  A9 05
        jsr $50fc            // $6B64  20 FC 50
        ldx #$9e             // $6B67  A2 9E
        ldy #$66             // $6B69  A0 66
        jsr $378c            // $6B6B  20 8C 37
        ldx $01              // $6B6E  A6 01
        ldy #$00             // $6B70  A0 00
        sei                  // $6B72  78
        sty $01              // $6B73  84 01
        lda $0400,y          // $6B75  B9 00 04  screen RAM
        sta $d000,y          // $6B78  99 00 D0
        iny                  // $6B7B  C8
        bne $6b75            // $6B7C  D0 F7
        inc $6b77            // $6B7E  EE 77 6B
        inc $6b7a            // $6B81  EE 7A 6B
        lda $6b7a            // $6B84  AD 7A 6B
        cmp #$d4             // $6B87  C9 D4
        bne $6b75            // $6B89  D0 EA
        stx $01              // $6B8B  86 01
        ldy #$00             // $6B8D  A0 00
        lda $d800,y          // $6B8F  B9 00 D8  colour RAM
        pha                  // $6B92  48
        lda #$00             // $6B93  A9 00
        sta $01              // $6B95  85 01
        pla                  // $6B97  68
        sta $d400,y          // $6B98  99 00 D4  SID v1
        stx $01              // $6B9B  86 01
        iny                  // $6B9D  C8
        bne $6b8f            // $6B9E  D0 EF
        inc $6b91            // $6BA0  EE 91 6B
        inc $6b9a            // $6BA3  EE 9A 6B
        lda $6b9a            // $6BA6  AD 9A 6B
        cmp #$d8             // $6BA9  C9 D8
        bne $6b8f            // $6BAB  D0 E2
        cli                  // $6BAD  58
        lda #$00             // $6BAE  A9 00
        tay                  // $6BB0  A8
        sta $0829,y          // $6BB1  99 29 08
        iny                  // $6BB4  C8
        cpy #$10             // $6BB5  C0 10
        bne $6bb1            // $6BB7  D0 F8
        jsr $6f42            // $6BB9  20 42 6F
        jmp $3558            // $6BBC  4C 58 35
        lda $0989            // $6BBF  AD 89 09
        cmp #$80             // $6BC2  C9 80
        bne $6bd5            // $6BC4  D0 0F
        lda $098c            // $6BC6  AD 8C 09
        sta $0330            // $6BC9  8D 30 03
        lda $098d            // $6BCC  AD 8D 09
        sta $0331            // $6BCF  8D 31 03
        jmp $6bdf            // $6BD2  4C DF 6B
        lda #$76             // $6BD5  A9 76
        sta $0330            // $6BD7  8D 30 03
        lda #$0d             // $6BDA  A9 0D
        sta $0331            // $6BDC  8D 31 03
        jsr $4e4f            // $6BDF  20 4F 4E
        jsr $216e            // $6BE2  20 6E 21
        ldx #$a9             // $6BE5  A2 A9
        ldy #$71             // $6BE7  A0 71
        jsr $21ab            // $6BE9  20 AB 21
        lda #$07             // $6BEC  A9 07
        sta $0a3b            // $6BEE  8D 3B 0A
        lda $0334            // $6BF1  AD 34 03
        sta $6c6f            // $6BF4  8D 6F 6C
        ldy #$00             // $6BF7  A0 00
        lda $0400,y          // $6BF9  B9 00 04  screen RAM
        sta $8000,y          // $6BFC  99 00 80
        lda $0500,y          // $6BFF  B9 00 05
        sta $8100,y          // $6C02  99 00 81
        lda $0600,y          // $6C05  B9 00 06
        sta $8200,y          // $6C08  99 00 82
        lda $0700,y          // $6C0B  B9 00 07
        sta $8300,y          // $6C0E  99 00 83
        iny                  // $6C11  C8
        bne $6bf9            // $6C12  D0 E5
        lda #$93             // $6C14  A9 93
        jsr $ffd2            // $6C16  20 D2 FF  CHROUT
        lda #$13             // $6C19  A9 13
        sta $d011            // $6C1B  8D 11 D0  VIC ctrl1
        sei                  // $6C1E  78
        lda $0314            // $6C1F  AD 14 03  IRQ vector
        sta $6ced            // $6C22  8D ED 6C
        lda $0315            // $6C25  AD 15 03
        sta $6cee            // $6C28  8D EE 6C
        lda #$e2             // $6C2B  A9 E2
        sta $0314            // $6C2D  8D 14 03  IRQ vector
        lda #$6c             // $6C30  A9 6C
        sta $0315            // $6C32  8D 15 03
        cli                  // $6C35  58
        lda $0815            // $6C36  AD 15 08
        beq $6c53            // $6C39  F0 18
        lda #$1b             // $6C3B  A9 1B
        sta $d011            // $6C3D  8D 11 D0  VIC ctrl1
        lda #$fb             // $6C40  A9 FB
        sta $36f7            // $6C42  8D F7 36
        lda #$d8             // $6C45  A9 D8
        sta $36fc            // $6C47  8D FC 36
        jsr $36d8            // $6C4A  20 D8 36
        jsr $6c5a            // $6C4D  20 5A 6C
        jmp $6e5f            // $6C50  4C 5F 6E
        jsr $ffe4            // $6C53  20 E4 FF  GETIN
        cmp #$0d             // $6C56  C9 0D
        bne $6caa            // $6C58  D0 50
        jsr $2351            // $6C5A  20 51 23
        lda #$08             // $6C5D  A9 08
        sta $d016            // $6C5F  8D 16 D0  VIC ctrl2
        lda #$1b             // $6C62  A9 1B
        sta $d011            // $6C64  8D 11 D0  VIC ctrl1
        ldy #$00             // $6C67  A0 00
        tya                  // $6C69  98
        sta $d400,y          // $6C6A  99 00 D4  SID v1
        sta $d400,y          // $6C6D  99 00 D4  SID v1
        iny                  // $6C70  C8
        cpy #$19             // $6C71  C0 19
        bne $6c6a            // $6C73  D0 F5
        ldy #$00             // $6C75  A0 00
        lda $8000,y          // $6C77  B9 00 80
        sta $0400,y          // $6C7A  99 00 04  screen RAM
        lda $8100,y          // $6C7D  B9 00 81
        sta $0500,y          // $6C80  99 00 05
        lda $8200,y          // $6C83  B9 00 82
        sta $0600,y          // $6C86  99 00 06
        lda $8300,y          // $6C89  B9 00 83
        sta $0700,y          // $6C8C  99 00 07
        iny                  // $6C8F  C8
        bne $6c77            // $6C90  D0 E5
        lda $0811            // $6C92  AD 11 08
        sta $0334            // $6C95  8D 34 03
        sta $0337            // $6C98  8D 37 03
        ldx #$06             // $6C9B  A2 06
        ldy #$5d             // $6C9D  A0 5D
        jsr $378c            // $6C9F  20 8C 37
        ldx #$39             // $6CA2  A2 39
        ldy #$5e             // $6CA4  A0 5E
        jsr $378c            // $6CA6  20 8C 37
        rts                  // $6CA9  60
        jsr $5122            // $6CAA  20 22 51
        lda #$fb             // $6CAD  A9 FB
        sta $36f7            // $6CAF  8D F7 36
        lda #$d8             // $6CB2  A9 D8
        sta $36fc            // $6CB4  8D FC 36
        jsr $36d8            // $6CB7  20 D8 36
        lda $0a3d            // $6CBA  AD 3D 0A
        beq $6cc2            // $6CBD  F0 03
        jmp $704a            // $6CBF  4C 4A 70
        jmp $6c53            // $6CC2  4C 53 6C
        // data $6CC5-$6CC9 (5 bytes)
        .byte $4C,$3B,$6C,$08,$00
        lda $d012            // $6CCA  AD 12 D0  VIC raster
        cmp #$fa             // $6CCD  C9 FA
        bne $6cca            // $6CCF  D0 F9
        lda $d011            // $6CD1  AD 11 D0  VIC ctrl1
        and #$f8             // $6CD4  29 F8
        clc                  // $6CD6  18
        adc $6ce1            // $6CD7  6D E1 6C
        sta $d011            // $6CDA  8D 11 D0  VIC ctrl1
        jmp $6cec            // $6CDD  4C EC 6C
        // data $6CE0-$6CE1 (2 bytes)
        .byte $00,$08
        lda $6ce0            // $6CE2  AD E0 6C
        cmp #$0f             // $6CE5  C9 0F
        beq $6cef            // $6CE7  F0 06
        inc $6ce0            // $6CE9  EE E0 6C
        jmp $ea31            // $6CEC  4C 31 EA
        lda #$00             // $6CEF  A9 00
        sta $6ce0            // $6CF1  8D E0 6C
        dec $6ce1            // $6CF4  CE E1 6C
        lda $6ce1            // $6CF7  AD E1 6C
        cmp #$ff             // $6CFA  C9 FF
        bne $6cca            // $6CFC  D0 CC
        lda #$07             // $6CFE  A9 07
        sta $6ce1            // $6D00  8D E1 6C
        lda #$00             // $6D03  A9 00
        sta $6d24            // $6D05  8D 24 6D
        lda #$04             // $6D08  A9 04
        sta $6d25            // $6D0A  8D 25 6D
        lda #$28             // $6D0D  A9 28
        sta $6d21            // $6D0F  8D 21 6D
        lda #$04             // $6D12  A9 04
        sta $6d22            // $6D14  8D 22 6D
        lda $d012            // $6D17  AD 12 D0  VIC raster
        cmp #$39             // $6D1A  C9 39
        bne $6d17            // $6D1C  D0 F9
        ldy #$00             // $6D1E  A0 00
        lda $0428,y          // $6D20  B9 28 04
        sta $0400,y          // $6D23  99 00 04  screen RAM
        iny                  // $6D26  C8
        bne $6d20            // $6D27  D0 F7
        inc $6d22            // $6D29  EE 22 6D
        inc $6d25            // $6D2C  EE 25 6D
        lda $6d25            // $6D2F  AD 25 6D
        cmp #$08             // $6D32  C9 08
        bne $6d20            // $6D34  D0 EA
        ldy #$00             // $6D36  A0 00
        lda #$1f             // $6D38  A9 1F
        sta $d011            // $6D3A  8D 11 D0  VIC ctrl1
        lda $8000,y          // $6D3D  B9 00 80
        sta $07c0,y          // $6D40  99 C0 07
        iny                  // $6D43  C8
        cpy #$28             // $6D44  C0 28
        bne $6d3d            // $6D46  D0 F5
        lda $6d3e            // $6D48  AD 3E 6D
        clc                  // $6D4B  18
        adc #$28             // $6D4C  69 28
        sta $6d3e            // $6D4E  8D 3E 6D
        lda #$00             // $6D51  A9 00
        adc $6d3f            // $6D53  6D 3F 6D
        sta $6d3f            // $6D56  8D 3F 6D
        inc $6d7a            // $6D59  EE 7A 6D
        lda $6d7a            // $6D5C  AD 7A 6D
        cmp #$19             // $6D5F  C9 19
        beq $6d66            // $6D61  F0 03
        jmp $6cec            // $6D63  4C EC 6C
        lda $6ced            // $6D66  AD ED 6C
        sta $0314            // $6D69  8D 14 03  IRQ vector
        lda $6cee            // $6D6C  AD EE 6C
        sta $0315            // $6D6F  8D 15 03
        lda #$1b             // $6D72  A9 1B
        sta $d011            // $6D74  8D 11 D0  VIC ctrl1
        jmp $6cec            // $6D77  4C EC 6C
        // data $6D7A-$6D7A (1 bytes)
        .byte $00
        lda #$00             // $6D7B  A9 00
        sta $0816            // $6D7D  8D 16 08
        lda #$0f             // $6D80  A9 0F
        ldx #$08             // $6D82  A2 08
        tay                  // $6D84  A8
        jsr $ffba            // $6D85  20 BA FF  SETLFS
        lda #$00             // $6D88  A9 00
        jsr $ffbd            // $6D8A  20 BD FF  SETNAM
        jsr $ffc0            // $6D8D  20 C0 FF  OPEN
        lda #$08             // $6D90  A9 08
        ldx #$08             // $6D92  A2 08
        tay                  // $6D94  A8
        jsr $ffba            // $6D95  20 BA FF  SETLFS
        lda #$16             // $6D98  A9 16
        ldx #$bf             // $6D9A  A2 BF
        ldy #$08             // $6D9C  A0 08
        jsr $ffbd            // $6D9E  20 BD FF  SETNAM
        jsr $ffc0            // $6DA1  20 C0 FF  OPEN
        ldx #$0f             // $6DA4  A2 0F
        jsr $ffc6            // $6DA6  20 C6 FF  CHKIN
        jsr $ffe4            // $6DA9  20 E4 FF  GETIN
        cmp #$30             // $6DAC  C9 30
        beq $6dc4            // $6DAE  F0 14
        ldy #$00             // $6DB0  A0 00
        jsr $ffe4            // $6DB2  20 E4 FF  GETIN
        iny                  // $6DB5  C8
        bne $6db2            // $6DB6  D0 FA
        lda #$0f             // $6DB8  A9 0F
        jsr $ffc3            // $6DBA  20 C3 FF  CLOSE
        jsr $ffe7            // $6DBD  20 E7 FF
        jsr $6a01            // $6DC0  20 01 6A
        rts                  // $6DC3  60
        lda #$0f             // $6DC4  A9 0F
        jsr $ffc3            // $6DC6  20 C3 FF  CLOSE
        jsr $ffe7            // $6DC9  20 E7 FF
        lda #$08             // $6DCC  A9 08
        ldx #$08             // $6DCE  A2 08
        tay                  // $6DD0  A8
        jsr $ffba            // $6DD1  20 BA FF  SETLFS
        lda #$16             // $6DD4  A9 16
        ldx #$bf             // $6DD6  A2 BF
        ldy #$08             // $6DD8  A0 08
        jsr $ffbd            // $6DDA  20 BD FF  SETNAM
        jsr $ffc0            // $6DDD  20 C0 FF  OPEN
        ldx #$08             // $6DE0  A2 08
        jsr $ffc6            // $6DE2  20 C6 FF  CHKIN
        jsr $ffe4            // $6DE5  20 E4 FF  GETIN
        sta $02              // $6DE8  85 02
        sta $0817            // $6DEA  8D 17 08
        jsr $ffe4            // $6DED  20 E4 FF  GETIN
        sta $07f7            // $6DF0  8D F7 07
        jsr $ffe4            // $6DF3  20 E4 FF  GETIN
        sta $0334            // $6DF6  8D 34 03
        sta $0811            // $6DF9  8D 11 08
        jsr $ffe4            // $6DFC  20 E4 FF  GETIN
        sta $0818            // $6DFF  8D 18 08
        jsr $ffe4            // $6E02  20 E4 FF  GETIN
        sta $0989            // $6E05  8D 89 09
        jsr $ffe4            // $6E08  20 E4 FF  GETIN
        sta $098b            // $6E0B  8D 8B 09
        jsr $ffe4            // $6E0E  20 E4 FF  GETIN
        cmp #$08             // $6E11  C9 08
        beq $6e2d            // $6E13  F0 18
        cmp #$09             // $6E15  C9 09
        beq $6e2d            // $6E17  F0 14
        cmp #$0a             // $6E19  C9 0A
        beq $6e2d            // $6E1B  F0 10
        cmp #$0b             // $6E1D  C9 0B
        beq $6e2d            // $6E1F  F0 0C
        lda #$08             // $6E21  A9 08
        jsr $ffc3            // $6E23  20 C3 FF  CLOSE
        jsr $ffe7            // $6E26  20 E7 FF
        jsr $6a01            // $6E29  20 01 6A
        rts                  // $6E2C  60
        sta $098a            // $6E2D  8D 8A 09
        jsr $ffe4            // $6E30  20 E4 FF  GETIN
        cmp #$ff             // $6E33  C9 FF
        bne $6e21            // $6E35  D0 EA
        jsr $ffe4            // $6E37  20 E4 FF  GETIN
        sta $09a8            // $6E3A  8D A8 09
        jsr $ffe4            // $6E3D  20 E4 FF  GETIN
        sta $09a9            // $6E40  8D A9 09
        jsr $ffe4            // $6E43  20 E4 FF  GETIN
        sta $0815            // $6E46  8D 15 08
        jsr $ffe4            // $6E49  20 E4 FF  GETIN
        sta $09ad            // $6E4C  8D AD 09
        ldy #$00             // $6E4F  A0 00
        jsr $ffe4            // $6E51  20 E4 FF  GETIN
        sta $0829,y          // $6E54  99 29 08
        iny                  // $6E57  C8
        cpy #$10             // $6E58  C0 10
        bne $6e51            // $6E5A  D0 F5
        jmp $6e21            // $6E5C  4C 21 6E
        sei                  // $6E5F  78
        lda #$fe             // $6E60  A9 FE
        sta $dc00            // $6E62  8D 00 DC  CIA1 PA kbd
        lda $dc01            // $6E65  AD 01 DC  CIA1 PB kbd
        cmp #$fd             // $6E68  C9 FD
        bne $6e73            // $6E6A  D0 07
        lda #$00             // $6E6C  A9 00
        sta $d020            // $6E6E  8D 20 D0  border
        cli                  // $6E71  58
        rts                  // $6E72  60
        lda $d011            // $6E73  AD 11 D0  VIC ctrl1
        bmi $6e73            // $6E76  30 FB
        ldy #$00             // $6E78  A0 00
        lda #$0f             // $6E7A  A9 0F
        sta $ff              // $6E7C  85 FF
        lda $d012            // $6E7E  AD 12 D0  VIC raster
        cmp $ff              // $6E81  C5 FF
        bne $6e7e            // $6E83  D0 F9
        lda $6f25,y          // $6E85  B9 25 6F
        sta $d020            // $6E88  8D 20 D0  border
        iny                  // $6E8B  C8
        cpy #$1c             // $6E8C  C0 1C
        bne $6e92            // $6E8E  D0 02
        ldy #$00             // $6E90  A0 00
        inc $ff              // $6E92  E6 FF
        lda $ff              // $6E94  A5 FF
        cmp #$46             // $6E96  C9 46
        bne $6e7e            // $6E98  D0 E4
        ldy #$1b             // $6E9A  A0 1B
        lda #$47             // $6E9C  A9 47
        sta $ff              // $6E9E  85 FF
        lda $d012            // $6EA0  AD 12 D0  VIC raster
        cmp $ff              // $6EA3  C5 FF
        bne $6ea0            // $6EA5  D0 F9
        lda $6f25,y          // $6EA7  B9 25 6F
        sta $d020            // $6EAA  8D 20 D0  border
        dey                  // $6EAD  88
        cpy #$ff             // $6EAE  C0 FF
        bne $6eb4            // $6EB0  D0 02
        ldy #$1b             // $6EB2  A0 1B
        inc $ff              // $6EB4  E6 FF
        lda $ff              // $6EB6  A5 FF
        cmp #$8e             // $6EB8  C9 8E
        bne $6ea0            // $6EBA  D0 E4
        ldy #$00             // $6EBC  A0 00
        lda #$8f             // $6EBE  A9 8F
        sta $ff              // $6EC0  85 FF
        lda $d012            // $6EC2  AD 12 D0  VIC raster
        cmp $ff              // $6EC5  C5 FF
        bne $6ec2            // $6EC7  D0 F9
        lda $6f25,y          // $6EC9  B9 25 6F
        sta $d020            // $6ECC  8D 20 D0  border
        iny                  // $6ECF  C8
        cpy #$1c             // $6ED0  C0 1C
        bne $6ed6            // $6ED2  D0 02
        ldy #$00             // $6ED4  A0 00
        inc $ff              // $6ED6  E6 FF
        lda $ff              // $6ED8  A5 FF
        cmp #$c7             // $6EDA  C9 C7
        bne $6ec2            // $6EDC  D0 E4
        ldy #$1b             // $6EDE  A0 1B
        lda #$c8             // $6EE0  A9 C8
        sta $ff              // $6EE2  85 FF
        lda $d012            // $6EE4  AD 12 D0  VIC raster
        cmp $ff              // $6EE7  C5 FF
        bne $6ee4            // $6EE9  D0 F9
        lda $6f25,y          // $6EEB  B9 25 6F
        sta $d020            // $6EEE  8D 20 D0  border
        dey                  // $6EF1  88
        cpy #$ff             // $6EF2  C0 FF
        bne $6ef8            // $6EF4  D0 02
        ldy #$1b             // $6EF6  A0 1B
        inc $ff              // $6EF8  E6 FF
        lda $ff              // $6EFA  A5 FF
        cmp #$05             // $6EFC  C9 05
        bne $6ee4            // $6EFE  D0 E4
        inc $6f41            // $6F00  EE 41 6F
        lda $6f41            // $6F03  AD 41 6F
        cmp #$03             // $6F06  C9 03
        bne $6f22            // $6F08  D0 18
        lda #$00             // $6F0A  A9 00
        sta $6f41            // $6F0C  8D 41 6F
        ldx $6f40            // $6F0F  AE 40 6F
        ldy #$1a             // $6F12  A0 1A
        lda $6f25,y          // $6F14  B9 25 6F
        sta $6f26,y          // $6F17  99 26 6F
        dey                  // $6F1A  88
        cpy #$ff             // $6F1B  C0 FF
        bne $6f14            // $6F1D  D0 F5
        stx $6f25            // $6F1F  8E 25 6F
        jmp $6e60            // $6F22  4C 60 6E
        // data $6F25-$6F41 (29 bytes)
        .byte $06,$0E,$03,$01,$03,$0E,$06,$05,$0D,$01,$01,$01,$0D,$05,$0B,$0C
        .byte $0F,$01,$0F,$0C,$0B,$09,$02,$0A,$01,$0A,$02,$09,$00
        ldy #$00             // $6F42  A0 00
        lda $6f5d,y          // $6F44  B9 5D 6F
        sta $02c0,y          // $6F47  99 C0 02
        iny                  // $6F4A  C8
        cpy #$40             // $6F4B  C0 40
        bne $6f44            // $6F4D  D0 F5
        ldy #$00             // $6F4F  A0 00
        lda $6f9d,y          // $6F51  B9 9D 6F
        sta $0340,y          // $6F54  99 40 03
        iny                  // $6F57  C8
        cpy #$80             // $6F58  C0 80
        bne $6f51            // $6F5A  D0 F5
        rts                  // $6F5C  60
        // data $6F5D-$701C (192 bytes)
        .byte $E0,$00,$00,$E0,$00,$00,$E0,$00,$00,$E0,$00,$00,$E0,$00,$00,$E0
        .byte $00,$00,$E0,$00,$00,$E0,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00
        .byte $00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC
        .byte $00,$00,$FC,$00,$00,$FC,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $60,$00,$00,$60,$00,$00,$60,$00,$00,$60,$00,$00,$60,$00,$00,$60
        .byte $00,$00,$60,$00,$00,$60,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00
        .byte $00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00,$FC,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        lda #$00             // $701D  A9 00
        sta $0a3d            // $701F  8D 3D 0A
        lda $6cc9            // $7022  AD C9 6C
        beq $703c            // $7025  F0 15
        ldy $6cc8            // $7027  AC C8 6C
        dey                  // $702A  88
        cpy #$07             // $702B  C0 07
        bne $7035            // $702D  D0 06
        lda #$00             // $702F  A9 00
        sta $6cc9            // $7031  8D C9 6C
        rts                  // $7034  60
        sty $6cc8            // $7035  8C C8 6C
        sty $d016            // $7038  8C 16 D0  VIC ctrl2
        rts                  // $703B  60
        ldy $6cc8            // $703C  AC C8 6C
        iny                  // $703F  C8
        cpy #$10             // $7040  C0 10
        bne $7035            // $7042  D0 F1
        lda #$80             // $7044  A9 80
        sta $6cc9            // $7046  8D C9 6C
        rts                  // $7049  60
        lda $0a3b            // $704A  AD 3B 0A
        bne $7052            // $704D  D0 03
        jmp $6c3b            // $704F  4C 3B 6C
        lda $0a3d            // $7052  AD 3D 0A
        beq $704a            // $7055  F0 F3
        cmp #$02             // $7057  C9 02
        bne $7069            // $7059  D0 0E
        lda $0a3b            // $705B  AD 3B 0A
        bne $7063            // $705E  D0 03
        jmp $6c3b            // $7060  4C 3B 6C
        jsr $701d            // $7063  20 1D 70
        jmp $705b            // $7066  4C 5B 70
        ldx #$07             // $7069  A2 07
        jsr $701d            // $706B  20 1D 70
        lda #$00             // $706E  A9 00
        sta $7088            // $7070  8D 88 70
        ldy #$00             // $7073  A0 00
        dey                  // $7075  88
        bne $7075            // $7076  D0 FD
        inc $7088            // $7078  EE 88 70
        lda $7088            // $707B  AD 88 70
        cmp #$0a             // $707E  C9 0A
        bne $7073            // $7080  D0 F1
        dex                  // $7082  CA
        bpl $706b            // $7083  10 E6
        jmp $704a            // $7085  4C 4A 70
        // data $7088-$7094 (13 bytes)
        .byte $00,$4D,$49,$44,$49,$2E,$4D,$4F,$44,$55,$4C,$45,$00
        lda #$01             // $7095  A9 01
        ldx #$08             // $7097  A2 08
        ldy #$00             // $7099  A0 00
        jsr $ffba            // $709B  20 BA FF  SETLFS
        lda #$0b             // $709E  A9 0B
        ldx #$89             // $70A0  A2 89
        ldy #$70             // $70A2  A0 70
        jsr $ffbd            // $70A4  20 BD FF  SETNAM
        lda #$00             // $70A7  A9 00
        ldx #$00             // $70A9  A2 00
        ldy #$b8             // $70AB  A0 B8
        jsr $ffd5            // $70AD  20 D5 FF  LOAD
        lda #$0f             // $70B0  A9 0F
        ldx #$08             // $70B2  A2 08
        tay                  // $70B4  A8
        jsr $ffba            // $70B5  20 BA FF  SETLFS
        lda #$00             // $70B8  A9 00
        jsr $ffbd            // $70BA  20 BD FF  SETNAM
        jsr $ffc0            // $70BD  20 C0 FF  OPEN
        ldx #$0f             // $70C0  A2 0F
        jsr $ffc6            // $70C2  20 C6 FF  CHKIN
        jsr $ffe4            // $70C5  20 E4 FF  GETIN
        pha                  // $70C8  48
        ldy #$00             // $70C9  A0 00
        jsr $ffe4            // $70CB  20 E4 FF  GETIN
        iny                  // $70CE  C8
        bne $70cb            // $70CF  D0 FA
        lda #$0f             // $70D1  A9 0F
        jsr $ffc3            // $70D3  20 C3 FF  CLOSE
        jsr $ffe7            // $70D6  20 E7 FF
        pla                  // $70D9  68
        cmp #$30             // $70DA  C9 30
        bne $70f5            // $70DC  D0 17
        lda #$31             // $70DE  A9 31
        sta $6498            // $70E0  8D 98 64
        sta $6711            // $70E3  8D 11 67
        sta $671c            // $70E6  8D 1C 67
        sta $5d2c            // $70E9  8D 2C 5D
        lda #$b7             // $70EC  A9 B7
        sta $120f            // $70EE  8D 0F 12
        sta $1246            // $70F1  8D 46 12
        rts                  // $70F4  60
        lda #$60             // $70F5  A9 60
        sta $b800            // $70F7  8D 00 B8
        sta $b803            // $70FA  8D 03 B8
        sta $b806            // $70FD  8D 06 B8
        sta $b809            // $7100  8D 09 B8
        rts                  // $7103  60
        // data $7104-$7185 (130 bytes)
        .byte $A9,$00,$A2,$00,$20,$2A,$CA,$A9,$3F,$8D,$02,$DD,$A9,$C6,$8D,$00
        .byte $DD,$A9,$78,$8D,$18,$D0,$A9,$3B,$8D,$11,$D0,$A9,$D8,$8D,$16,$D0
        .byte $20,$4B,$CA,$AD,$10,$87,$8D,$21,$D0,$60,$A0,$00,$99,$00,$D8,$99
        .byte $00,$D9,$99,$00,$DA,$99,$00,$DB,$48,$8A,$99,$00,$5C,$99,$00,$5D
        .byte $99,$00,$5E,$99,$00,$5F,$68,$C8,$D0,$E2,$60,$A0,$00,$B9,$28,$83
        .byte $99,$00,$D8,$B9,$28,$84,$99,$00,$D9,$B9,$28,$85,$99,$00,$DA,$B9
        .byte $28,$86,$99,$00,$DB,$B9,$40,$7F,$99,$00,$5C,$B9,$40,$80,$99,$00
        .byte $5D,$B9,$40,$81,$99,$00,$5E,$B9,$40,$82,$99,$00,$5F,$C8,$D0,$CD
        .byte $60,$5F
        ldx $01              // $7186  A6 01
        sei                  // $7188  78
        lda #$00             // $7189  A9 00
        sta $01              // $718B  85 01
        ldy #$00             // $718D  A0 00
        lda $5937,y          // $718F  B9 37 59
        sta $d900,y          // $7192  99 00 D9
        iny                  // $7195  C8
        bne $718f            // $7196  D0 F7
        inc $7191            // $7198  EE 91 71
        inc $7194            // $719B  EE 94 71
        lda $7194            // $719E  AD 94 71
        cmp #$df             // $71A1  C9 DF
        bne $718f            // $71A3  D0 EA
        stx $01              // $71A5  86 01
        cli                  // $71A7  58
        rts                  // $71A8  60
        // data $71A9-$75EA (1090 bytes)
        .byte $10,$02,$34,$01,$F6,$00,$06,$60,$01,$BE,$01,$24,$01,$80,$01,$D4
        .byte $01,$A8,$02,$32,$56,$50,$86,$03,$0C,$A0,$68,$B5,$68,$B5,$28,$B5
        .byte $28,$A5,$08,$9A,$54,$9D,$03,$14,$FA,$4C,$74,$9D,$0A,$00,$03,$19
        .byte $74,$9D,$03,$00,$76,$19,$48,$9D,$30,$9D,$14,$9F,$76,$32,$48,$DF
        .byte $08,$DF,$76,$00,$08,$A5,$08,$9A,$76,$19,$68,$9D,$30,$9D,$14,$DF
        .byte $76,$32,$48,$9F,$08,$9F,$76,$00,$08,$A5,$08,$9A,$76,$14,$68,$9D
        .byte $30,$9D,$14,$A5,$76,$32,$68,$93,$68,$93,$2C,$93,$76,$00,$10,$90
        .byte $30,$9B,$30,$5C,$76,$32,$68,$9D,$08,$9D,$76,$00,$10,$90,$76,$19
        .byte $0C,$9E,$76,$00,$30,$9F,$30,$91,$76,$32,$50,$92,$68,$92,$28,$92
        .byte $76,$1E,$08,$93,$76,$14,$08,$54,$06,$38,$76,$46,$68,$95,$68,$95
        .byte $68,$95,$28,$95,$76,$00,$01,$0C,$01,$A0,$01,$E4,$01,$C8,$26,$03
        .byte $02,$C8,$56,$0A,$36,$03,$03,$32,$00,$AB,$10,$AD,$03,$00,$14,$A5
        .byte $10,$EF,$14,$A5,$10,$AD,$14,$AD,$16,$03,$44,$EA,$16,$04,$04,$AA
        .byte $14,$AC,$14,$EF,$01,$0F,$14,$B5,$03,$23,$00,$9E,$10,$9F,$03,$00
        .byte $14,$9E,$14,$9D,$14,$9C,$03,$6E,$00,$99,$14,$9A,$03,$00,$14,$9D
        .byte $14,$9A,$16,$03,$44,$A7,$16,$04,$04,$99,$14,$E7,$14,$A5,$16,$03
        .byte $44,$E5,$76,$32,$16,$4A,$04,$A5,$76,$00,$14,$A3,$36,$04,$16,$03
        .byte $44,$A6,$16,$04,$04,$E7,$14,$A5,$14,$A3,$01,$0F,$03,$32,$00,$AB
        .byte $10,$AD,$03,$00,$16,$03,$44,$DD,$16,$04,$04,$9D,$10,$EF,$14,$A5
        .byte $10,$A2,$14,$A2,$03,$14,$00,$AE,$10,$A1,$03,$00,$14,$A2,$36,$03
        .byte $16,$03,$44,$DA,$16,$04,$04,$9A,$14,$9A,$14,$9A,$01,$0F,$01,$87
        .byte $03,$6E,$00,$A7,$14,$9A,$03,$00,$26,$05,$14,$92,$14,$92,$26,$03
        .byte $07,$0E,$00,$D3,$14,$54,$03,$00,$14,$93,$14,$92,$03,$64,$00,$A7
        .byte $14,$9A,$03,$00,$14,$94,$14,$92,$26,$05,$36,$02,$03,$6E,$00,$A7
        .byte $14,$9A,$03,$00,$14,$9A,$14,$9A,$01,$0F,$26,$03,$76,$32,$30,$99
        .byte $76,$00,$01,$A7,$14,$A9,$01,$87,$16,$03,$44,$E5,$16,$04,$04,$A5
        .byte $14,$9A,$14,$99,$14,$A5,$03,$32,$00,$E6,$10,$A7,$03,$00,$14,$AA
        .byte $14,$E7,$16,$03,$44,$E5,$16,$0B,$04,$A5,$03,$50,$00,$9E,$14,$9F
        .byte $03,$00,$16,$03,$44,$DE,$16,$04,$04,$9E,$14,$9D,$14,$9C,$03,$6E
        .byte $00,$A7,$14,$9A,$03,$00,$14,$9D,$14,$9A,$16,$03,$44,$A7,$16,$04
        .byte $04,$99,$14,$E7,$16,$03,$44,$A3,$16,$04,$04,$A4,$50,$A5,$03,$0A
        .byte $4C,$E5,$50,$A5,$03,$00,$76,$64,$4C,$A5,$03,$1E,$56,$16,$6C,$A4
        .byte $03,$00,$86,$02,$48,$A4,$01,$A8,$76,$50,$86,$01,$6C,$A4,$76,$00
        .byte $16,$C4,$04,$A0,$01,$4F,$01,$14,$01,$90,$01,$BC,$01,$98,$12,$2C
        .byte $56,$2D,$0C,$A0,$68,$B5,$68,$B5,$28,$B5,$28,$A2,$08,$A5,$68,$9A
        .byte $30,$9A,$14,$9D,$68,$9D,$30,$9D,$14,$90,$08,$A2,$08,$A5,$68,$9A
        .byte $30,$9A,$14,$9D,$68,$9D,$30,$9D,$14,$90,$08,$A2,$08,$A5,$68,$9A
        .byte $30,$9A,$14,$A0,$68,$91,$68,$91,$2C,$91,$10,$90,$30,$99,$30,$99
        .byte $68,$99,$08,$99,$10,$98,$0C,$99,$30,$9D,$30,$9D,$50,$9D,$68,$9D
        .byte $28,$9D,$08,$9F,$08,$92,$68,$92,$28,$92,$01,$56,$01,$0C,$01,$90
        .byte $01,$BC,$01,$98,$26,$01,$12,$90,$56,$05,$01,$A7,$01,$2F,$01,$86
        .byte $01,$A7,$01,$2F,$36,$0A,$01,$66,$46,$01,$14,$A2,$14,$A2,$14,$A2
        .byte $01,$A2,$46,$01,$14,$99,$01,$52,$14,$A3,$14,$A3,$01,$2F,$01,$0F
        .byte $01,$76,$36,$02,$46,$01,$14,$9C,$14,$9C,$14,$9C,$01,$A2,$46,$01
        .byte $14,$99,$01,$52,$01,$82,$14,$9C,$14,$9C,$01,$0F,$01,$2F,$A6,$5E
        .byte $36,$04,$01,$62,$01,$0F,$A6,$0E,$01,$62,$01,$62,$01,$86,$01,$87
        .byte $01,$2F,$01,$72,$A6,$7E,$01,$62,$01,$62,$A6,$5E,$01,$62,$01,$62
        .byte $A6,$0E,$01,$62,$01,$62,$01,$87,$56,$10,$01,$B8,$1E,$01,$46,$02
        .byte $54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7
        .byte $54,$A7,$54,$A7,$54,$A7,$54,$A7,$1E,$02,$54,$A7,$54,$A7,$54,$A7
        .byte $54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7
        .byte $54,$A7,$1E,$03,$54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7,$54,$A7
        .byte $54,$A7,$54,$A7,$1E,$04,$04,$A0,$01,$4F,$01,$14,$01,$90,$01,$CC
        .byte $01,$98,$12,$C2,$56,$37,$0C,$B0,$68,$B5,$68,$B5,$28,$B5,$4C,$B5
        .byte $36,$02,$08,$B5,$08,$B5,$08,$B5,$08,$B5,$10,$B5,$10,$B2,$10,$B5
        .byte $14,$B2,$14,$B2,$14,$B5,$14,$B5,$10,$B2,$10,$B5,$10,$B2,$01,$0F
        .byte $08,$B5,$08,$B5,$08,$B5,$08,$B5,$36,$02,$30,$A9,$30,$AD,$30,$A1
        .byte $54,$AE,$10,$EF,$14,$AD,$14,$AA,$14,$EB,$14,$AB,$01,$0F,$30,$A9
        .byte $30,$AA,$30,$AB,$54,$ED,$10,$AD,$14,$A1,$14,$AC,$14,$6C,$14,$AD
        .byte $30,$A9,$30,$AD,$30,$A1,$14,$AD,$10,$AB,$0C,$EB,$36,$02,$30,$AD
        .byte $30,$AE,$30,$AF,$30,$AE,$14,$AD,$14,$A9,$14,$69,$14,$AA,$01,$0F
        .byte $30,$B3,$30,$B7,$10,$AB,$30,$AA,$30,$B6,$10,$B2,$01,$A6,$01,$04
        .byte $01,$90,$01,$CC,$01,$A8,$26,$03,$01,$07,$01,$2F,$01,$87,$52,$78
        .byte $56,$14,$36,$07,$01,$B6,$10,$B5,$14,$B5,$10,$F7,$14,$B7,$10,$AA
        .byte $14,$AA,$10,$F7,$14,$B7,$01,$2F,$01,$0F,$10,$B5,$14,$B5,$10,$B4
        .byte $14,$B4,$10,$B3,$14,$B3,$10,$B2,$14,$B2,$A6,$5E,$01,$B2,$01,$B2
        .byte $A6,$0E,$01,$B2,$01,$B2,$A6,$7E,$01,$B2,$A6,$5E,$01,$B2,$A6,$0E
        .byte $01,$B2,$01,$B8,$56,$0B,$68,$AD,$68,$AD,$48,$AD,$04,$A8,$01,$4F
        .byte $00,$BA
