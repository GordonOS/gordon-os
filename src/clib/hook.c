/* hook.c -- ASCII in the program, screen codes at the I/O edge.
 *
 * A C64 screen holds screen codes and a C program holds ASCII, so the two
 * meet here and nowhere else: strings, format strings and strcmp all stay
 * ASCII, and _write -- the one symbol cc65's stdio leaves to the platform,
 * imported by common/fwrite.s and none/puts.s -- converts on the way to
 * kPrintChar. The table is the one the C64 keyboard produces and the one
 * tools/build-reu.ps1 seeds .pl files with (docs/c.md).
 */

#include <stdio.h>
#include <gordonos.h>

/* ASCII $20..$7F -> screen code */
static const unsigned char toScreen[96] = {
    0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27,   /*   ! " # $ % & ' */
    0x28, 0x29, 0x2A, 0x2B, 0x2C, 0x2D, 0x2E, 0x2F,   /* ( ) * + , - . / */
    0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37,   /* 0 1 2 3 4 5 6 7 */
    0x38, 0x39, 0x3A, 0x3B, 0x3C, 0x3D, 0x3E, 0x3F,   /* 8 9 : ; < = > ? */
    0xDE, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47,   /* @ A B C D E F G */
    0x48, 0x49, 0x4A, 0x4B, 0x4C, 0x4D, 0x4E, 0x4F,   /* H I J K L M N O */
    0x50, 0x51, 0x52, 0x53, 0x54, 0x55, 0x56, 0x57,   /* P Q R S T U V W */
    0x58, 0x59, 0x5A, 0x1B, 0xA0, 0x1D, 0x1E, 0x60,   /* X Y Z [ \ ] ^ _ */
    0x3F, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07,   /* ` a b c d e f g */
    0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F,   /* h i j k l m n o */
    0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17,   /* p q r s t u v w */
    0x18, 0x19, 0x1A, 0x74, 0x5D, 0x6A, 0x3F, 0x3F    /* x y z { | } ~ DEL */
};

unsigned char __fastcall__ gos_to_screen (unsigned char c)
{
    if (c < 0x20 || c >= 0x80) {
        return 0x3F;                /* '?' -- also what ~ and ` become */
    }
    return toScreen[c - 0x20];
}

int __fastcall__ write (int fd, const void *buf, unsigned count)
{
    const unsigned char *p = (const unsigned char *)buf;
    unsigned n = 0;
    (void)fd;
    while (count--) {
        unsigned char c = *p++;
        if (c == '\n') {
            kNewline ();
        } else {
            kPrintChar (gos_to_screen (c));
        }
        ++n;
    }
    return (int)n;
}
