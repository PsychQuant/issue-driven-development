// The one header of the module: PCRE2 needs the code unit width before its own header, and Swift cannot give it.
#ifndef IDD_CPCRE2_H
#define IDD_CPCRE2_H
#define PCRE2_CODE_UNIT_WIDTH 8
#include "pcre2.h"
#endif
