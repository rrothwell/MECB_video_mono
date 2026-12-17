LDD     #123            ; X = 123 (non-byte-aligned)
STD     <TXT_X
LDD     #45             ; Y = 45
STD     <TXT_Y
LDU     #MY_STR
LBSR    PUTSTR