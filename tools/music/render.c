/* render <events.bin> <out.raw> <ticks>: events are {u32 tick; u8 reg; u8 val; u16 0}; 44100 Hz mono s16, 882 samples per 50 Hz tick */
#include <stdio.h>
#include <stdlib.h>
#include "opl3.h"
struct ev { uint32_t t; uint8_t r, v; uint16_t z; };
int main(int c, char **a) {
  FILE *i = fopen(a[1], "rb"), *o = fopen(a[2], "wb"); long n = atol(a[3]);
  static opl3_chip chip; struct ev e; int have; int16_t s[4];
  if (!i || !o) return 1;
  OPL3_Reset(&chip, 44100);
  have = fread(&e, sizeof e, 1, i) == 1;
  for (long t = 0; t < n; t++) {
    while (have && e.t <= t) { OPL3_WriteRegBuffered(&chip, e.r, e.v); have = fread(&e, sizeof e, 1, i) == 1; }
    for (int k = 0; k < 882; k++) { OPL3_GenerateResampled(&chip, s); fwrite(s, 2, 1, o); }
  }
  fclose(o); return 0;
}
