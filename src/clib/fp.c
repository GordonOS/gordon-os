/* fp.c -- the C face of fp.lib.
 *
 * fp.lib keeps fac1/fac2 in its own zero-page window ($AC-$B0 and
 * $B3-$B7, inside the $90-$C5 window the task must declare). A gos_float
 * is the five internal bytes of fac1, copied to and from that window.
 */

#include <gordonos.h>

#define FAC1    ((volatile unsigned char *)0xAC)
#define FAC2    ((volatile unsigned char *)0xB3)
#define FAC_SC  ((volatile unsigned char *)0xB8)
#define F2FX_WIN ((volatile unsigned char *)0x90)

unsigned char gos_fp_ayfc (unsigned v);
unsigned char gos_fp_bytef (unsigned char v);

static void load1 (const gos_float *f)
{
    unsigned char i;
    for (i = 0; i < 5; ++i) {
        FAC1[i] = f->b[i];
    }
}

static void load2 (const gos_float *f)
{
    unsigned char i;
    for (i = 0; i < 5; ++i) {
        FAC2[i] = f->b[i];
    }
}

static void save1 (gos_float *f)
{
    unsigned char i;
    for (i = 0; i < 5; ++i) {
        f->b[i] = FAC1[i];
    }
}

static unsigned char fp_bin (gos_float *r, const gos_float *a, const gos_float *b,
                             unsigned char op)
{
    load2 (a);
    load1 (b);
    /* fp.lib's binary handlers were lifted from the EhBASIC evaluator and
     * read the sign-compare byte; FP_FLOAD and the evaluator set it, a raw
     * fac2 copy does not. */
    FAC_SC[0] = FAC2[4] ^ FAC1[4];
    if (kFpCall (op) & 0xFF00U) {
        return 1;
    }
    save1 (r);
    return 0;
}

static unsigned char fp_un (gos_float *r, const gos_float *a, unsigned char op)
{
    load1 (a);
    if (kFpCall (op) & 0xFF00U) {
        return 1;
    }
    save1 (r);
    return 0;
}

unsigned char gos_fp_add (gos_float *r, const gos_float *a, const gos_float *b)
{
    return fp_bin (r, a, b, FP_ADD);
}

unsigned char gos_fp_sub (gos_float *r, const gos_float *a, const gos_float *b)
{
    return fp_bin (r, a, b, FP_SUB);
}

unsigned char gos_fp_mul (gos_float *r, const gos_float *a, const gos_float *b)
{
    return fp_bin (r, a, b, FP_MUL);
}

unsigned char gos_fp_div (gos_float *r, const gos_float *a, const gos_float *b)
{
    return fp_bin (r, a, b, FP_DIV);
}

unsigned char gos_fp_pow (gos_float *r, const gos_float *a, const gos_float *b)
{
    return fp_bin (r, a, b, FP_POW);
}

unsigned char gos_fp_neg (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_NEG);
}

unsigned char gos_fp_abs (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_ABS);
}

unsigned char gos_fp_int (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_INT);
}

unsigned char gos_fp_sgn (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_SGN);
}

unsigned char gos_fp_sqr (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_SQR);
}

unsigned char gos_fp_exp (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_EXP);
}

unsigned char gos_fp_log (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_LOG);
}

unsigned char gos_fp_sin (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_SIN);
}

unsigned char gos_fp_cos (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_COS);
}

unsigned char gos_fp_tan (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_TAN);
}

unsigned char gos_fp_atn (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_ATN);
}

unsigned char gos_fp_rnd (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_RND);
}

unsigned char gos_fp_mul10 (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_MUL10);
}

unsigned char gos_fp_div10 (gos_float *r, const gos_float *a)
{
    return fp_un (r, a, FP_DIV10);
}

unsigned char gos_fp_pi (gos_float *r)
{
    if (kFpCall (FP_PI) & 0xFF00U) {
        return 1;
    }
    save1 (r);
    return 0;
}

signed char gos_fp_cmp (const gos_float *a, const gos_float *b)
{
    unsigned r;
    load2 (b);                      /* fac2 is the LEFT operand: compare (a) vs (b) */
    load1 (a);
    r = kFpCall (FP_CMP);
    if (r & 0xFF00U) {
        return -2;                      /* error: gos_err holds the code */
    }
    return (signed char)(r & 0xFF);
}

unsigned char gos_fp_from_int (gos_float *r, unsigned v)
{
    if (gos_fp_ayfc (v)) {
        return 1;
    }
    save1 (r);
    return 0;
}

unsigned char gos_fp_from_byte (gos_float *r, unsigned char v)
{
    if (gos_fp_bytef (v)) {
        return 1;
    }
    save1 (r);
    return 0;
}

unsigned char gos_fp_to_int (int *out, const gos_float *a)
{
    unsigned char neg = (unsigned char)(a->b[4] & 0x80);
    unsigned v;

    load1 (a);
    if (neg && (kFpCall (FP_ABS) & 0xFF00U)) {
        return 1;
    }
    if (kFpCall (FP_F2FX) & 0xFF00U) {
        return 1;
    }
    v = (unsigned)F2FX_WIN[0] | ((unsigned)F2FX_WIN[1] << 8);
    *out = neg ? (int)(0u - v) : (int)v;
    return 0;
}
