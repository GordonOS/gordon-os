/* covl_ov0.c -- overlay 0 of the covl demo. */

extern unsigned char covl_bias;
unsigned char covl_bump(unsigned char v);

unsigned char covl_ov0(void)
{
    return covl_bump(covl_bias + 2);
}
