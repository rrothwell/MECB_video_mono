; ============================================================================
; 8. PUTSTR: Draw null-terminated string at arbitrary (TXT_X, TXT_Y)
;    Entry : U -> null-terminated ASCII string ($00), TXT_X, TXT_Y set
;    Exit  : String drawn; TXT_X updated to end of string; U -> after $00
; ============================================================================
PUTSTR:
        LDA     ,U+                     ; Fetch next character
        BEQ     @ps_done                ; Null terminator reached
        LBSR    PUTCHAR                 ; Draw at (TXT_X, TXT_Y), advances TXT_X += 8
        BRA     PUTSTR
@ps_done:
        RTS

; ============================================================================
; 9. PUTSTR_CLIP: Draw string at (TXT_X, TXT_Y) strictly inside bounding box
;    Clip box: [CLIP_X0..CLIP_X1] x [CLIP_Y0..CLIP_Y1] (inclusive)
;    No line wrap, no scrolling; zero pixels drawn outside clip rectangle.
;    Entry : U -> null-terminated string, TXT_X, TXT_Y, CLIP_X0..CLIP_Y1 set
; ============================================================================
PUTSTR_CLIP:
        ; Clamp clip box to physical screen [0..639] x [0..479]
        LDD     <CLIP_X0
        BPL     @cx0_ok
        CLRD
        STD     <CLIP_X0
@cx0_ok:
        LDD     <CLIP_Y0
        BPL     @cy0_ok
        CLRD
        STD     <CLIP_Y0
@cy0_ok:
        LDD     <CLIP_X1
        CMPD    #640
        BLO     @cx1_ok
        LDD     #639
        STD     <CLIP_X1
@cx1_ok:
        LDD     <CLIP_Y1
        CMPD    #480
        BLO     @cy1_ok
        LDD     #479
        STD     <CLIP_Y1
@cy1_ok:
        ; Early exit if entire string is vertically outside [CLIP_Y0..CLIP_Y1]
        LDD     <TXT_Y
        CMPD    <CLIP_Y1
        BGT     @psc_skip_all           ; TXT_Y > CLIP_Y1 -> completely below box
        ADDD    #7
        CMPD    <CLIP_Y0
        BLT     @psc_skip_all           ; TXT_Y + 7 < CLIP_Y0 -> completely above box

@psc_loop:
        LDA     ,U+                     ; Fetch next character
        BEQ     @psc_done               ; End of string

        ; Check horizontal visibility of this 8-pixel-wide glyph [TXT_X .. TXT_X+7]
        LDD     <TXT_X
        CMPD    <CLIP_X1
        BGT     @psc_next_advance       ; Left edge > CLIP_X1 -> past right edge
        ADDD    #7
        CMPD    <CLIP_X0
        BLT     @psc_next_advance       ; Right edge < CLIP_X0 -> left of box

        ; Glyph overlaps [CLIP_X0..CLIP_X1]: check if completely interior
        LDD     <TXT_X
        CMPD    <CLIP_X0
        BLT     @psc_clipped_char       ; Straddles left clip edge
        ADDD    #7
        CMPD    <CLIP_X1
        BGT     @psc_clipped_char       ; Straddles right clip edge
        LDD     <TXT_Y
        CMPD    <CLIP_Y0
        BLT     @psc_clipped_char       ; Straddles top clip edge
        ADDD    #7
        CMPD    <CLIP_Y1
        BGT     @psc_clipped_char       ; Straddles bottom clip edge

        ; --- Fast Interior Path: Entire 8x8 glyph is inside bounding box! ---
        LBSR    PUTCHAR                 ; Uses byte-aligned fast path if X%8==0
        BRA     @psc_loop

@psc_clipped_char:
        BSR     PUTCHAR_CLIPPED         ; Per-pixel clipped glyph draw

@psc_next_advance:
        LDD     <TXT_X
        ADDD    #8
        STD     <TXT_X
        BRA     @psc_loop

@psc_skip_all:
        ; Advance U past null terminator to maintain consistent exit contract
        LDA     ,U+
        BNE     @psc_skip_all
@psc_done:
        RTS

; Helper: Draw single 8x8 glyph A at (TXT_X, TXT_Y) clipped to CLIP_X0..CLIP_Y1
PUTCHAR_CLIPPED:
        PSHS    D,X,Y,U
        SUBA    #$20
        BLO     @pcc_exit
        CMPA    #96
        BHS     @pcc_exit

        CLRB
        TFR     A,B
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA                            ; D = char_idx * 8
        LDU     #FONT_8X8
        LEAU    D,U                     ; U -> 8-byte glyph bitmap

        LDY     <TXT_Y                  ; Y = current scanline
        LDB     #8                      ; 8 rows
@pcc_row:
        PSHS    B
        LDA     ,U+                     ; Fetch glyph row byte
        ; Check if Y is within [CLIP_Y0 .. CLIP_Y1]
        CMPY    <CLIP_Y0
        BLT     @pcc_next_row
        CMPY    <CLIP_Y1
        BGT     @pcc_next_row

        LDX     <TXT_X                  ; X = current pixel X
        LDB     #8                      ; 8 pixels wide
@pcc_bit:
        ASLA                            ; MSB -> Carry
        BCC     @pcc_skip_px            ; 0 = transparent/white paper
        CMPX    <CLIP_X0
        BLT     @pcc_skip_px
        CMPX    <CLIP_X1
        BGT     @pcc_skip_px
        PSHS    A,B,X
        TFR     X,D
        LBSR    PLOT                    ; Plot interior pixel
        PULS    A,B,X
@pcc_skip_px:
        LEAX    1,X
        DECB
        BNE     @pcc_bit

@pcc_next_row:
        LEAY    1,Y
        PULS    B
        DECB
        BNE     @pcc_row
@pcc_exit:
        PULS    D,X,Y,U,PC