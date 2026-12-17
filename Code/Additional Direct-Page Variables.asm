; ----------------------------------------------------------------------------
; Text Clipping & Console Terminal Direct-Page Variables
; ----------------------------------------------------------------------------
CLIP_X0         RMB     2               ; Clipping box left X   (0..639)
CLIP_Y0         RMB     2               ; Clipping box top Y    (0..479)
CLIP_X1         RMB     2               ; Clipping box right X  (0..639)
CLIP_Y1         RMB     2               ; Clipping box bottom Y (0..479)

CON_COL         RMB     1               ; Console column (0..79)
CON_ROW         RMB     1               ; Console row (0..(480/CON_LINE_H)-1)
CON_LINE_H      RMB     1               ; Fixed line height in pixels (e.g. 8 or 10)
CON_MAX_ROWS    RMB     1               ; Screen rows = 480 / CON_LINE_H (60 or 48)
CON_WRAP        RMB     1               ; 0 = Truncate at col 80, 1 = Wrap to next line
CON_BASE_OFF    RMB     2               ; Hardware scroll linear offset (0..19199)