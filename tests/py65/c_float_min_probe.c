/* c_float_min_probe.c -- minimal native float task for build-cost checks. */

float scale (float x)
{
    return x * 1.5;
}

int main (void)
{
    float a = 2.0;
    return (int)scale (a);
}
