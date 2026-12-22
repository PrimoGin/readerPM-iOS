#include "ts2mp4.h"
#include <stdio.h>
#include <string.h>
int main(int c,char**v){ int r=ts2mp4(v[1], strcmp(v[2],"-")?v[2]:0, v[3],0,0); printf("rc=%d\n",r); return r; }
