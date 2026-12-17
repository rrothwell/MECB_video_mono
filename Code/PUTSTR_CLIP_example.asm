LDD     #100            ; Box [100..220] x [50..62]
STD     <CLIP_X0
LDD     #220
STD     <CLIP_X1
LDD     #50
STD     <CLIP_Y0
LDD     #62
STD     <CLIP_Y1
LDD     #96             ; Starts 4 px outside left edge -> clips cleanly!
STD     <TXT_X
LDD     #52
STD     <TXT_Y
LDU     #LONG_LABEL
LBSR    PUTSTR_CLIP