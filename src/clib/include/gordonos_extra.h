/* gordonos_extra.h -- hand-written types, constants and helpers for the
 * generated GordonOS bindings (gordonos.h).
 *
 * The generator owns the kernel entry prototypes; the structures and
 * constants a binding takes or returns live here.
 */

#ifndef GORDONOS_EXTRA_H
#define GORDONOS_EXTRA_H

/* --- REU filesystem --------------------------------------------------- */

#define REU_FS_F_READONLY  0x40
#define REU_FS_F_HIDDEN    0x20
#define REU_FS_F_DIR       0x10

/* Detail codes from the kDir* directory bindings in gos_err. */
#define GOS_DIR_ERR_BAD_PATH   0
#define GOS_DIR_ERR_NOT_FOUND  1
#define GOS_DIR_ERR_EXISTS     2
#define GOS_DIR_ERR_NOT_EMPTY  3
#define GOS_DIR_ERR_IN_USE     4
#define GOS_DIR_ERR_FULL       5
#define GOS_DIR_ERR_NO_FS      6
#define GOS_DIR_ERR_READ_ONLY  7
#define GOS_DIR_ERR_IS_DIR     8
#define GOS_DIR_ERR_NO_SPACE   9
#define GOS_DIR_ERR_CYCLE     10

/* The 5-byte file record kReuOpen writes; kReuReadAt / kReuWriteAt take it. */
typedef struct {
    unsigned size;
    unsigned char base[3];
} gos_file_record;

/* What kReuDirEntry returns. */
typedef struct {
    unsigned size;
    unsigned char flags;
    unsigned char base[3];
    unsigned parent;
} gos_dir_entry;

/* What kReuFindFile returns. */
typedef struct {
    unsigned long offset;          /* 24-bit FS data offset, zero-extended */
    unsigned size;
    unsigned char page;            /* directory page 0..63 */
    unsigned char index;           /* entry in the page 0..7 */
    unsigned char eoffset;         /* entry offset in reuDirBuf (index * 32) */
} gos_file_info;

/* The kernel's directory buffer and filesystem scratch (src/tasks/kernel-data.inc).
 * kReuDirPageDma and kReuCmpName work on this buffer; the caller supplies the
 * page and (for kReuCmpName) the entry offset inside it. */
#define GOS_REU_DIRBUF    ((unsigned char *)0x13D4)
#define GOS_REU_DIRPAGE   ((unsigned char *)0x404F)
#define GOS_REU_FSPTR     ((unsigned char *)0x426A)
#define GOS_REU_FSREMAIN  ((unsigned char *)0x426D)
#define GOS_REU_FSNAME    ((unsigned char *)0x4274)
#define GOS_REU_FS_ENABLED ((unsigned char *)0x4268)

/* The frame counter the NMI publishes (src/tasks/kernel-data.inc). */
#define GOS_FRAME_COUNT   ((volatile unsigned char *)0xCFFF)

/* Detail code of the last failing filesystem / library call (0 when the
 * last one succeeded). For calls whose failure path has no code the value
 * is 0xFF. */
extern unsigned char gos_err;

/* --- graphics and sprites --------------------------------------------- */

#define SPR_SHD_X0        0
#define SPR_SHD_XHI       16
#define SPR_SHD_COLOUR    24
#define SPR_SHD_ENABLE    32
#define SPR_SHD_YEXP      33
#define SPR_SHD_PRIORITY  34
#define SPR_SHD_MC        35
#define SPR_SHD_XEXP      36
#define SPR_SHD_MC0       37
#define SPR_SHD_MC1       38
#define SPR_SHD_SIZE      39

/* --- ipc -------------------------------------------------------------- */

#define IPC_CHANNELS      4
#define IPC_WAIT          0x40
#define IPC_BLOCK         0x80

/* --- joystick ---------------------------------------------------------- */

#define JOY_READ          0
#define JOY_UP            0x01
#define JOY_DOWN          0x02
#define JOY_LEFT          0x04
#define JOY_RIGHT         0x08
#define JOY_FIRE          0x10
#define JOY_ALL           0x1F

/* --- mouse ------------------------------------------------------------- */

#define MOUSE_READ        0
#define MOUSE_ENABLE      1
#define MOUSE_DISABLE     2

typedef struct {
    unsigned char raw_x;
    unsigned char raw_y;
    signed char dx;
    signed char dy;
} gos_mouse;

/* --- sid --------------------------------------------------------------- */

/* The kSidPlay configuration. The shim copies `ptr` to kPtr and the eight
 * bytes after it to kArg..kArg+7; `mode` arrives in A. */
typedef struct {
    const void *ptr;            /* .mus image, or a stream/pair config block */
    unsigned char delay;        /* kArg+0: ticks per jiffy (0 becomes 1) */
    unsigned char repeats;      /* kArg+1: 0 forever, 1 once, n plays */
    signed char transpose_oct;  /* kArg+2: +1 = one octave down */
    signed char transpose_semi; /* kArg+3: semitones */
    unsigned skip;              /* kArg+4/+5: jiffies to play silently first */
    unsigned chip;              /* kArg+6/+7: mirror / single-chip address */
    unsigned char mode;         /* 0 RAM, 1 stream, 2 pair, 3 mirror, 4 single */
} gos_sid_play;

/* --- overlay ----------------------------------------------------------- */

#define OV_ERR_NOFILE     1
#define OV_ERR_BUSY       2
#define OV_ERR_RANGE      3
#define OV_ERR_READ       4

#define OVB_RES           0
#define OVB_DEPTH         1
#define OVB_OK            2
#define OVB_DELTA         3
#define OVB_WANT          4
#define OVB_WIN           5
#define OVB_NAMES         7
#define OVB_HEAD          9
#define OVB_FILE          17
#define OVB_FILE_SIZE     5

/* Overlay task glue: the window and the helpers are generated for a C task
 * whose tools/tasks.json entry has an "overlays" object, by tools/cc-build.py.
 * gos_ov_init returns 0 success, 1 failure. gos_ov_enter returns 0 or an
 * OV_ERR_* code; call gos_ov_leave after entering through the window. */
extern unsigned char gos_ov_window[];
unsigned char gos_ov_init(void);
unsigned char __fastcall__ gos_ov_change(unsigned char overlay);
unsigned char __fastcall__ gos_ov_enter(unsigned char overlay);
void gos_ov_leave(void);

/* --- floating point ---------------------------------------------------- */

#define FP_ADD            0x00
#define FP_SUB            0x01
#define FP_MUL            0x02
#define FP_DIV            0x03
#define FP_POW            0x04
#define FP_NEG            0x05
#define FP_ABS            0x06
#define FP_INT            0x07
#define FP_SGN            0x08
#define FP_SQR            0x09
#define FP_EXP            0x0A
#define FP_LOG            0x0B
#define FP_SIN            0x0C
#define FP_COS            0x0D
#define FP_TAN            0x0E
#define FP_ATN            0x0F
#define FP_RND            0x10
#define FP_CMP            0x11
#define FP_F2FX           0x12
#define FP_AYFC           0x13
#define FP_MUL10          0x14
#define FP_DIV10          0x15
#define FP_FLOAD          0x16
#define FP_FSTORE         0x17
#define FP_PI             0x18
#define FP_BYTEF          0x19

#define FP_ERR_DIV0       0
#define FP_ERR_OVERFLOW   1
#define FP_ERR_RANGE      2
#define FP_ERR_CONV       3

typedef struct { unsigned char b[5]; } gos_float;

unsigned char gos_fp_add (gos_float *r, const gos_float *a, const gos_float *b);
unsigned char gos_fp_sub (gos_float *r, const gos_float *a, const gos_float *b);
unsigned char gos_fp_mul (gos_float *r, const gos_float *a, const gos_float *b);
unsigned char gos_fp_div (gos_float *r, const gos_float *a, const gos_float *b);
unsigned char gos_fp_pow (gos_float *r, const gos_float *a, const gos_float *b);
unsigned char gos_fp_neg (gos_float *r, const gos_float *a);
unsigned char gos_fp_abs (gos_float *r, const gos_float *a);
unsigned char gos_fp_int (gos_float *r, const gos_float *a);
unsigned char gos_fp_sgn (gos_float *r, const gos_float *a);
unsigned char gos_fp_sqr (gos_float *r, const gos_float *a);
unsigned char gos_fp_exp (gos_float *r, const gos_float *a);
unsigned char gos_fp_log (gos_float *r, const gos_float *a);
unsigned char gos_fp_sin (gos_float *r, const gos_float *a);
unsigned char gos_fp_cos (gos_float *r, const gos_float *a);
unsigned char gos_fp_tan (gos_float *r, const gos_float *a);
unsigned char gos_fp_atn (gos_float *r, const gos_float *a);
unsigned char gos_fp_rnd (gos_float *r, const gos_float *a);
unsigned char gos_fp_mul10 (gos_float *r, const gos_float *a);
unsigned char gos_fp_div10 (gos_float *r, const gos_float *a);
unsigned char gos_fp_pi (gos_float *r);
signed char gos_fp_cmp (const gos_float *a, const gos_float *b);
unsigned char gos_fp_from_int (gos_float *r, unsigned v);
unsigned char gos_fp_to_int (int *out, const gos_float *a);  /* truncates toward zero */
char *gos_fp_to_str (char *buf, const gos_float *a, unsigned char prec);
unsigned char gos_fp_from_byte (gos_float *r, unsigned char v);

#endif /* GORDONOS_EXTRA_H */
