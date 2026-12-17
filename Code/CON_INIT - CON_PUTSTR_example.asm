LDA     #8              ; 8-pixel line height (60 lines on 480px screen)
LDB     #1              ; 1 = wrap at column 80 (0 = truncate)
LBSR    CON_INIT
LDU     #WELCOME_MSG    ; Supports CR ($0D), LF ($0A), BS ($08), FF ($0C)
LBSR    CON_PUTSTR