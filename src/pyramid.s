; ---------------------------------------------------------------------------
; THE PYRAMID - Oric-1 / Atmos port of the 1983 Fantasy Software game
;
; Ziggy's capsule explores the pyramid: shoot the aliens, catch the energised
; crystal when it turns cyan, drop it through a force field to weaken it, then
; leave through a cleared exit to descend into the next chamber.
;
; Target: Oric-1/Atmos 48K, HIRES 240x200, ca65, loads from .tap
; ---------------------------------------------------------------------------

.setcpu "6502"

SCREEN   = $A000
TEXT_XBIAS = 2            ; mode/ink/paper occupy the first 3 bytes of every line
VIA_ORB  = $0300
VIA_DDRB = $0302
VIA_DDRA = $0303
VIA_ORA  = $030F
VIA_PCR  = $030C            ; PCR: CA2/CB2 drive the AY's BC1/BDIR lines

ROM_READKBDCOL = $F561       ; A = start row, X = AY column mask -> row|$80 or 0
ROM_WRITE_AY   = $F590       ; A = register, X = value (drives VIA ORA + PCR)

; playfield geometry
PLAY_TOP   = 24              ; first screen line of the chamber
PLAY_BOT   = 167             ; last screen line
PLAY_LINES = PLAY_BOT-PLAY_TOP+1
PLAY_XOFF  = 6               ; first byte column of the chamber
PLAY_COLS  = 28              ; bytes (168 pixels)
SPR_PW     = 2               ; sprite width in bytes (12 pixels)
ALIEN_H    = 12              ; alien sprites are 12x12, as in the original
ALIEN_N    = 8               ; the original puts up to 8 aliens in a chamber
MAX_PCOL   = PLAY_COLS-SPR_PW ; 26
MAX_PROW   = PLAY_LINES-10   ; 134
PLAYER_H   = 16              ; the capsule is 18x16, as on the Spectrum
PLAYER_PW  = 3               ; bytes per capsule row
MAX_PPCOL  = PLAY_COLS-PLAYER_PW ; 25
MAX_PROW_P = MAX_PROW-(PLAYER_H-10) ; 128: the taller capsule still fits

C_BLACK  = 0
C_RED    = 1
C_GREEN  = 2
C_YELLOW = 3
C_BLUE   = 4
C_MAGENTA= 5
C_CYAN   = 6
C_WHITE  = 7

; ---------------------------------------------------------------------------
; variables
; ---------------------------------------------------------------------------
.define src     $02
.define dst     $04
.define cnt     $06
.define tmp     $07
.define ytmp    $08
.define xtmp    $09
.define in_x    $0A
.define in_y    $0B
.define in_h    $0C
.define fontofs $0D
.define in_state $0E
.define in_gx   $0F

.define pcol    $10
.define prow    $11
.define power   $12
.define kills   $13
.define carry   $14
.define plive   $15
.define lives   $16
.define band    $17
.define chlo    $18
.define chhi    $19
.define sclo    $1A
.define schi    $1B
.define avlo    $1C
.define avhi    $1D
.define frame   $1E
.define fldL    $1F
.define fldR    $20
.define keys    $21
.define cact    $22
.define cst     $23
.define ccol    $24
.define crow    $25
.define ctime   $26
.define dirty   $27
.define firecd  $28
.define numlo   $29
.define numhi   $2A
.define numlen  $2B
.define scorelo $2C
.define scorehi $2D
.define ticks   $2E
.define delayt  $2F
.define digits  $30      ; 6 bytes
.define txtlo   $36
.define txthi   $37
.define lvl     $38
.define strix   $39
.define apt     $3D      ; attribute write pointer ($3E holds the high byte)
.define tmp2    $3B
.define tmp3    $3C

.define ax      $40
.define ay      $48
.define adx     $50
.define ady     $58
.define aal     $60
.define atim    $68

.define sx      $74
.define sy      $76
.define sact    $78
.define sdir    $79

.define lay     $7B      ; chamber layout 0..3 (walls)
.define clev    $7C      ; pyramid level 1..15
.define cpos    $7D      ; chamber position on that level
.define sfxdur  $7E      ; remaining frames of the current AY note
.define atgt    $7F      ; aliens needed before the next crystal
.define spdm    $3F      ; alien horizontal speed mask (chamber dependent)
.define acolp   $80      ; alien 0..7 ink colour, from the chamber table
.define asprp   $88      ; alien 0..7 artwork index, from the chamber table
.define visited $90      ; 15 bytes, one bit per chamber: the route so far
.define mt_lvl  $A0
.define mt_p    $A1
.define mt_ch   $A2
.define mt_t    $A3
.define mt_y    $A4
.define mt_n    $A5
.define mfirst  $A6      ; 0 until the first chamber has been entered
.define mt_b    $A8      ; top row of the current level's bricks
.define pfacing $A9      ; 0 = capsule faces right, 1 = faces left
.define mskip   $A7      ; harness hook: nonzero skips waiting for P
.define exside  $17      ; 0 = left exit, 1 = right exit (was 'band')

; ---------------------------------------------------------------------------
.segment "CODE"

start:
        sei
        cld
        ldx #$FF
        txs
        lda #$1C                ; HIRES, 50Hz
        sta $BFDF
        lda #$82                ; disk boots (Microdisc/Sedoric) leave their own
        sta $0314               ; code over the ROM: map the Oric ROM back in so
                                ; ROM_READKBDCOL/ROM_WRITE_AY are the real ones
        lda #$FF                ; AY data bus on port A
        sta VIA_DDRA
        lda #$F7                ; keyboard rows out, PB3 (key data) in -- the
        sta VIA_DDRB            ; ROM's own value; we may beat its boot
        lda #0
        sta mskip
        jsr build_sctab
        jsr build_bandtab
        jsr sfx_init
        .ifdef DEMO
        ldx #250                ; let the ROM finish booting before we take over
        jsr delay
        ldx #250
        jsr delay
        ldx #250
        jsr delay
        ldx #250
        jsr delay
        ldx #250
        jsr delay
        ldx #250
        jsr delay
        ldx #250
        jsr delay
        ldx #250
        jsr delay
        .endif
        .ifndef DEMO
        jsr title_screen
        .endif
        jmp new_game

; ---------------------------------------------------------------------------
build_sctab:
        lda #<SCREEN
        sta dst
        lda #>SCREEN
        sta dst+1
        ldx #0
bs_loop:
        lda dst
        sta sctab_lo,x
        lda dst+1
        sta sctab_hi,x
        clc
        lda dst
        adc #40
        sta dst
        bcc bs_next
        inc dst+1
bs_next:
        inx
        cpx #224
        bne bs_loop
        rts

; bandtab[0..143] = ink for each chamber line (six horizontal colour bands)
build_bandtab:
        ldx #0
bb_loop:
        lda #0
        sta tmp
        txa
bb_div:
        cmp #24
        bcc bb_got
        sbc #24
        inc tmp
        jmp bb_div
bb_got:
        ldy tmp
        lda band_inks,y
        sta bandtab,x
        inx
        cpx #PLAY_LINES
        bne bb_loop
        rts

; ---------------------------------------------------------------------------
; static chamber: red border, black playfield
; ---------------------------------------------------------------------------
draw_frame:
        ldx #0
df_loop:
        lda sctab_lo,x
        sta dst
        lda sctab_hi,x
        sta dst+1
        cpx #PLAY_TOP
        bcc df_border
        cpx #PLAY_BOT+1
        bcs df_border
        ldy #0
        lda #$1C                ; per line HIRES switch
        sta (dst),y
        iny
        lda #C_RED
        sta (dst),y            ; left border ink
        iny
        lda #$10+C_BLACK
        sta (dst),y            ; bg black
        iny
df_fill:
        lda #$40
        sta (dst),y
        iny
        cpy #34
        bne df_fill
        lda #C_RED
        sta (dst),y
        iny
        lda #$10+C_RED
        sta (dst),y
        iny
        lda #$40
        sta (dst),y
        iny
        sta (dst),y
        iny
        sta (dst),y
        iny
        sta (dst),y
        jmp df_next
df_border:
        ldy #0
        lda #$1C
        sta (dst),y
        iny
        lda #C_YELLOW
        sta (dst),y
        iny
        lda #$10+C_RED
        sta (dst),y
        lda #$40
df_bfill:
        iny
        cpy #40
        beq df_next
        sta (dst),y
        jmp df_bfill
df_next:
        inx
        cpx #200
        bne df_loop
        rts

; title screen background: yellow on blue
title_bg:
        ldx #0
tb_loop:
        lda sctab_lo,x
        sta dst
        lda sctab_hi,x
        sta dst+1
        ldy #0
        lda #$1C
        sta (dst),y
        iny
        lda #C_YELLOW
        sta (dst),y
        iny
        lda #$10+C_BLUE
        sta (dst),y
        lda #$40
tb_fill:
        iny
        cpy #40
        beq tb_next
        sta (dst),y
        jmp tb_fill
tb_next:
        inx
        cpx #200
        bne tb_loop
        rts

; ---------------------------------------------------------------------------
; text
; ---------------------------------------------------------------------------
draw_char:
        sec
        sbc #32
        sta tmp
        lda #0
        sta src+1
        lda tmp
        asl a
        rol src+1
        asl a
        rol src+1
        asl a
        rol src+1
        sec
        sbc tmp
        sta src
        lda src+1
        sbc #0
        sta src+1
        lda src
        clc
        adc #<font_table
        sta src
        lda src+1
        adc #>font_table
        sta src+1
        ldx #0
dc_row:
        txa
        clc
        adc in_y
        tay
        lda sctab_lo,y
        clc
        adc in_x
        sta tmp2
        lda sctab_hi,y
        adc #0
        sta tmp3
        lda tmp2
        clc
        adc #TEXT_XBIAS
        sta dst
        lda tmp3
        adc #0
        sta dst+1
        ldy #0
        lda (src),y
        sta (dst),y
        inc src
        bne dc_nc
        inc src+1
dc_nc:
        inx
        cpx #7
        bne dc_row
        rts

draw_text:
        ldy #0
dt_loop:
        lda (txtlo),y
        beq dt_done
        sty strix
        jsr draw_char
        ldy strix
        iny
        inc in_x
        jmp dt_loop
dt_done:
        rts

; ---------------------------------------------------------------------------
; numbers
; ---------------------------------------------------------------------------
num_to_digits:
        ldx numlen
        dex
ntd_loop:
        jsr div10
        sta digits,x
        dex
        bpl ntd_loop
        rts

div10:
        lda #0
        ldy #16
dv_loop:
        asl numlo
        rol numhi
        rol a
        cmp #10
        bcc dv_skip
        sbc #10
        inc numlo
dv_skip:
        dey
        bne dv_loop
        rts

draw_number:
        jsr num_to_digits
        ldy #0
dn_loop:
        cpy numlen
        beq dn_done
        tya
        pha
        lda digits,y
        clc
        adc #'0'
        jsr draw_char
        inc in_x
        pla
        tay
        iny
        jmp dn_loop
dn_done:
        rts

; ---------------------------------------------------------------------------
; between-chamber map: the whole pyramid, the route so far in red
; ---------------------------------------------------------------------------
map_screen:
        jsr title_bg

        lda #6
        sta in_x
        lda #4
        sta in_y
        lda #<txt_map
        sta txtlo
        lda #>txt_map
        sta txthi
        jsr draw_text

        lda #2
        sta in_x
        lda #16
        sta in_y
        lda #<txt_enter
        sta txtlo
        lda #>txt_enter
        sta txthi
        jsr draw_text

        lda #2
        sta in_x
        lda #26
        sta in_y
        lda #<txt_chamber
        sta txtlo
        lda #>txt_chamber
        sta txthi
        jsr draw_text
        lda chlo
        sta numlo
        lda #0
        sta numhi
        lda #3
        sta numlen
        jsr draw_number

        lda #2
        sta in_x
        lda #34
        sta in_y
        lda #<txt_level
        sta txtlo
        lda #>txt_level
        sta txthi
        jsr draw_text
        lda clev
        sta numlo
        lda #0
        sta numhi
        lda #2
        sta numlen
        jsr draw_number

        lda #1
        sta mt_lvl
ms_lvl:
        lda mt_lvl
        asl a
        sta mt_t
        lda #41
        sec
        sbc mt_t
        lsr a
        sta in_x               ; centre this row of bricks
        lda mt_lvl
        sec
        sbc #1
        sta mt_t
        asl a
        clc
        adc mt_t               ; 3 rows per level
        asl a                  ; 6 rows per level
        clc
        adc #46
        sta in_y
        sta mt_b               ; every brick column starts at this row
        lda #0
        sta mt_p
ms_col:
        ldx mt_lvl
        lda base_num,x
        clc
        adc mt_p
        sta mt_ch              ; chamber 0..119
        lda #C_CYAN
        sta in_state
        jsr mt_visited
        beq ms_ink
        lda #C_RED             ; the route so far
        sta in_state
        lda mt_ch
        clc
        adc #1
        cmp chlo
        bne ms_ink
        lda #C_WHITE           ; the chamber you are about to enter
        sta in_state
ms_ink:
        lda mt_b
        sta mt_y
        lda #5
        sta mt_n
ms_rows:
        lda mt_y
        sta in_y
        jsr brick_row
        inc mt_y
        dec mt_n
        bne ms_rows
        lda in_x
        clc
        adc #2
        sta in_x
        inc mt_p
        lda mt_p
        cmp mt_lvl
        bcc ms_col
        inc mt_lvl
        lda mt_lvl
        cmp #16
        bcc ms_lvl

        lda #2
        sta in_x
        lda #146
        sta in_y
        lda #<txt_press
        sta txtlo
        lda #>txt_press
        sta txthi
        jsr draw_text

        lda #2
        sta in_x
        lda #160
        sta in_y
        lda #<txt_score
        sta txtlo
        lda #>txt_score
        sta txthi
        jsr draw_text
        lda scorelo
        sta numlo
        lda scorehi
        sta numhi
        lda #5
        sta numlen
        jsr draw_number

        ; P is row 5, column 3 of the key matrix
mw_wait:
        lda mskip
        bne mw_done
        lda #$1C
        sta $BFDF
        lda #0
        ldx #$F7
        jsr ROM_READKBDCOL
        cmp #$84                ; any row-4 key, and the harness's fake P
        beq mw_done
        cmp #$85                ; P itself is row 5
        bne mw_wait
mw_done:
        rts

; A = 1 (Z clear) when the chamber in mt_ch has been visited
mt_visited:
        lda mt_ch
        and #7
        tax
        lda bit_tab,x
        sta mt_t
        lda mt_ch
        lsr a
        lsr a
        lsr a
        tay
        lda visited,y
        and mt_t
        rts

mark_visited:
        lda mt_ch
        and #7
        tax
        lda bit_tab,x
        sta mt_t
        lda mt_ch
        lsr a
        lsr a
        lsr a
        tay
        lda visited,y
        ora mt_t
        sta visited,y
        rts

; one chamber brick: an ink cell followed by six lit pixels
brick_row:
        ldx in_y
        lda sctab_lo,x
        clc
        adc in_x
        sta dst
        lda sctab_hi,x
        adc #0
        sta dst+1
        ldy #0
        lda in_state
        sta (dst),y            ; attribute: this brick's ink
        iny
        lda #$7F
        sta (dst),y            ; six pixels on
        rts

; ---------------------------------------------------------------------------
; HUD: A nn (aliens to go) P nnn (shield) S nnnn (chamber points) L nn (level)
; ---------------------------------------------------------------------------
draw_hud:
        lda #2
        sta in_x
        lda #172
        sta in_y
        lda #<txt_a
        sta txtlo
        lda #>txt_a
        sta txthi
        jsr draw_text

        lda #3
        sta in_x
        lda #172
        sta in_y
        lda kills
        sta numlo
        lda #0
        sta numhi
        lda #2
        sta numlen
        jsr draw_number

        lda #8
        sta in_x
        lda #172
        sta in_y
        lda #<txt_p
        sta txtlo
        lda #>txt_p
        sta txthi
        jsr draw_text

        lda #9
        sta in_x
        lda #172
        sta in_y
        lda power
        sta numlo
        lda #0
        sta numhi
        lda #3
        sta numlen
        jsr draw_number

        lda #14
        sta in_x
        lda #172
        sta in_y
        lda #<txt_s
        sta txtlo
        lda #>txt_s
        sta txthi
        jsr draw_text

        lda #15
        sta in_x
        lda #172
        sta in_y
        lda avlo
        sta numlo
        lda avhi
        sta numhi
        lda #4
        sta numlen
        jsr draw_number

        lda #22
        sta in_x
        lda #172
        sta in_y
        lda #<txt_l
        sta txtlo
        lda #>txt_l
        sta txthi
        jsr draw_text

        lda #23
        sta in_x
        lda #172
        sta in_y
        lda lvl
        sta numlo
        lda #0
        sta numhi
        lda #2
        sta numlen
        jsr draw_number

        ; second line: chamber and lives
        lda #2
        sta in_x
        lda #184
        sta in_y
        lda #<txt_chamber
        sta txtlo
        lda #>txt_chamber
        sta txthi
        jsr draw_text

        lda #10
        sta in_x
        lda #184
        sta in_y
        lda chlo
        sta numlo
        lda chhi
        sta numhi
        lda #3
        sta numlen
        jsr draw_number

        lda #15
        sta in_x
        lda #184
        sta in_y
        lda #<txt_lives
        sta txtlo
        lda #>txt_lives
        sta txthi
        jsr draw_text

        lda #21
        sta in_x
        lda #184
        sta in_y
        lda lives
        sta numlo
        lda #0
        sta numhi
        lda #1
        sta numlen
        jsr draw_number
        rts

; ---------------------------------------------------------------------------
; title
; ---------------------------------------------------------------------------
title_screen:
        jsr title_bg

        lda #8
        sta in_x
        lda #44
        sta in_y
        lda #<txt_title
        sta txtlo
        lda #>txt_title
        sta txthi
        jsr draw_text

        lda #6
        sta in_x
        lda #58
        sta in_y
        lda #<txt_sub
        sta txtlo
        lda #>txt_sub
        sta txthi
        jsr draw_text

        lda #2
        sta in_x
        lda #92
        sta in_y
        lda #<txt_keys
        sta txtlo
        lda #>txt_keys
        sta txthi
        jsr draw_text

        lda #2
        sta in_x
        lda #104
        sta in_y
        lda #<txt_keys2
        sta txtlo
        lda #>txt_keys2
        sta txthi
        jsr draw_text

        lda #2
        sta in_x
        lda #116
        sta in_y
        lda #<txt_keys3
        sta txtlo
        lda #>txt_keys3
        sta txthi
        jsr draw_text

        lda #6
        sta in_x
        lda #140
        sta in_y
        lda #<txt_start
        sta txtlo
        lda #>txt_start
        sta txthi
        jsr draw_text

ts_wait:
        lda #$1C
        sta $BFDF
        jsr read_input
        lda keys
        and #16
        beq ts_wait
        rts

; ---------------------------------------------------------------------------
; game / chamber setup
; ---------------------------------------------------------------------------
new_game:
        lda #3
        sta lives
        lda #0
        sta scorelo
        sta scorehi
        sta mfirst
        ldx #15
ng_clear:
        dex
        sta visited,x
        bne ng_clear
        lda #1
        sta clev
        lda #0
        sta cpos
        jmp chamber_init

chamber_init:
        ldx #$FF                ; every chamber starts with a clean stack:
        txs                     ; exits jump here, so drop the pending frames
        lda clev
        sta lvl

        ; aliens to atomize: the original's own count for this chamber
        ldx clev
        lda base_num,x
        clc
        adc cpos
        tay
        lda ch_a,y
        sta atgt
        sta kills

        lda #100
        sta power
        lda #0
        sta carry
        sta cact
        sta sact
        sta firecd
        sta ticks
        sta dirty
        lda #<9999
        sta avlo
        lda #>9999
        sta avhi

        lda #13
        sta pcol
        lda #110
        sta prow
        lda #1                  ; as on the original's chamber screens
        sta pfacing

        ; chamber number = 1 + level base + position (pyramid of 120)
        ldx clev
        lda base_num,x
        clc
        adc cpos
        clc
        adc #1
        sta chlo
        lda #0
        sta chhi

        ; the two force fields start at the strength the original gives them
        ldx chlo
        dex
        lda fld_tab,x
        pha
        and #$0F
        sta fldR
        pla
        lsr a
        lsr a
        lsr a
        lsr a
        sta fldL

        lda #0                  ; the original's chambers are open: the aliens
        sta lay                 ; themselves are the obstacle, not walls

        lda chlo                ; remember the route for the map screen
        sec
        sbc #1
        sta mt_ch
        jsr mark_visited
        lda mfirst
        beq ci_first
        jsr map_screen
ci_first:
        lda #1
        sta mfirst

        jsr draw_frame
        jsr draw_walls
        jsr spawn_aliens
        jsr draw_gate_l
        jsr draw_gate_r
        jsr draw_hud
        ldx #40
        jsr delay
        jmp frame_loop

; every chamber starts with the original's own formation, colours and art
spawn_aliens:
        lda #3
        sta spdm
        lda chlo
        sec
        sbc #1
        asl a
        asl a
        asl a                   ; 8 slots per chamber
        sta tmp2
        lda chlo
        sec
        sbc #1
        tax
        lda ch_n,x              ; one count per chamber
        sta cnt
        ldx #0
sp_loop:
        stx xtmp
        txa
        clc
        adc tmp2
        tay
        lda ch_x,y
        sta ax,x
        lda ch_y,y
        sta ay,x
        lda ch_c,y
        sta acolp,x
        lda ch_s,y
        sta asprp,x
        lda a_start_dx,x
        sta adx,x
        lda a_start_dy,x
        sta ady,x
        lda #0
        sta atim,x
        lda xtmp
        cmp cnt
        bcs sp_off
        lda #1
        sta aal,x
        jmp sp_next
sp_off:
        lda #0
        sta aal,x
sp_next:
        ldx xtmp
        inx
        cpx #ALIEN_N
        bne sp_loop
        rts

; ---------------------------------------------------------------------------
; main loop
; ---------------------------------------------------------------------------
frame_loop:
        inc frame
        jsr read_input
        jsr erase_all
        jsr draw_walls           ; erasing sprites punches holes in the pillars
        jsr draw_gate_l
        jsr draw_gate_r
        jsr update_player
        jsr update_aliens
        jsr update_shots
        jsr update_crystal
        jsr collisions
        jsr draw_all
        jsr hud_tick
        jsr sfx_tick
        jsr wait_frame
        jmp frame_loop

wait_frame:
        lda #$1C                ; keep the ULA in HIRES
        sta $BFDF
        lda #10
        sta delayt
wf_outer:
        ldy #0
wf_inner:
        dey
        bne wf_inner
        dec delayt
        bne wf_outer
        rts

delay:
        stx delayt
d_outer:
        ldy #0
d_inner:
        dey
        bne d_inner
        dec delayt
        bne d_outer
        rts

; ---------------------------------------------------------------------------
; input: arrows + space through the ROM keyboard scanner
; ---------------------------------------------------------------------------
read_input:
        lda #0
        sta keys
        lda #0
        ldx #$DF                ; left
        jsr ROM_READKBDCOL
        cmp #$84
        bne ri_r
        lda keys
        ora #1
        sta keys
ri_r:
        lda #0
        ldx #$7F                ; right
        jsr ROM_READKBDCOL
        cmp #$84
        bne ri_u
        lda keys
        ora #2
        sta keys
ri_u:
        lda #0
        ldx #$F7                ; up
        jsr ROM_READKBDCOL
        cmp #$84
        bne ri_d
        lda keys
        ora #4
        sta keys
ri_d:
        lda #0
        ldx #$BF                ; down
        jsr ROM_READKBDCOL
        cmp #$84
        bne ri_f
        lda keys
        ora #8
        sta keys
ri_f:
        lda #0
        ldx #$FE                ; space / fire
        jsr ROM_READKBDCOL
        cmp #$84
        bne ri_done
        lda keys
        ora #16
        sta keys
ri_done:
        rts

; ---------------------------------------------------------------------------
; player
; ---------------------------------------------------------------------------
update_player:
        lda keys
        and #1
        beq up_r
        lda pcol
        beq up_r
        sec
        sbc #1
        sta tmp2
        lda prow
        sta tmp3
        jsr move_blocked
        bcs up_r
        lda tmp2
        sta pcol
        lda #1                  ; moved left: face left
        sta pfacing
up_r:
        lda keys
        and #2
        beq up_u
        lda pcol
        cmp #MAX_PPCOL
        bcs up_u
        clc
        adc #1
        sta tmp2
        lda prow
        sta tmp3
        jsr move_blocked
        bcs up_u
        lda tmp2
        sta pcol
        lda #0                  ; moved right: face right
        sta pfacing
up_u:
        lda keys
        and #4
        beq up_d
        lda prow
        cmp #3
        bcc up_d
        lda pcol
        sta tmp2
        lda prow
        sec
        sbc #3
        sta tmp3
        jsr move_blocked
        bcs up_d
        lda tmp3
        sta prow
up_d:
        lda keys
        and #8
        beq up_fire
        lda pcol
        sta tmp2
        lda prow
        clc
        adc #3
        cmp #MAX_PROW_P+1
        bcc up_dok
        lda #MAX_PROW_P
up_dok:
        sta tmp3
        jsr move_blocked
        bcs up_fire
        lda tmp3
        sta prow
up_fire:
        lda keys
        and #16
        beq up_exits
        lda firecd
        bne up_exits
        lda #8
        sta firecd
        jsr fire_shot
        jsr sfx_fire
up_exits:
        lda firecd
        beq up_check
        dec firecd
up_check:
        jmp check_exits

; tmp2 = candidate column, tmp3 = candidate row
; returns carry set when the capsule centre would sit inside a pillar
move_blocked:
        lda tmp3
        clc
        adc #5
        sta ytmp
        lda lay
        beq mb_free
        asl a
        asl a
        asl a
        clc
        adc lay
        sta tmp
        ldx #0
mb_loop:
        stx xtmp
        txa
        asl a
        clc
        adc xtmp
        clc
        adc tmp
        tay
        lda wall_tab,y
        cmp #99
        beq mb_next
        sec
        sbc tmp2
        bcs mb_hi
        eor #$FF
        clc
        adc #1
mb_hi:
        cmp #2
        bcs mb_next
        lda ytmp
        sec
        sbc wall_tab+1,y
        bcc mb_next
        cmp wall_tab+2,y
        bcs mb_next
        sec
        rts
mb_next:
        ldx xtmp
        inx
        cpx #3
        bne mb_loop
mb_free:
        clc
        rts

; a shot leaves the capsule on the side it is facing
fire_shot:
        lda sact
        and #1
        bne fs_second
        lda #1
        sta sact
        ldx #0
        jmp fs_aim
fs_second:
        lda sact
        and #2
        bne fs_done
        lda #2
        sta sact
        ldx #1
fs_aim:
        lda pfacing
        bne fs_left
        lda pcol                ; facing right: out of the right nozzle
        clc
        adc #PLAYER_PW
        sta sx,x
        lda prow
        clc
        adc #5
        sta sy,x
        lda #0
        sta sdir,x
        rts
fs_left:
        lda pcol                ; facing left: out of the left nozzle
        sec
        sbc #1
        sta sx,x
        lda prow
        clc
        adc #5
        sta sy,x
        lda #1
        sta sdir,x
fs_done:
        rts

; ---------------------------------------------------------------------------
; aliens
; ---------------------------------------------------------------------------
update_aliens:
        lda frame
        and #1
        beq ua_go
        rts                     ; aliens move at half the frame rate
ua_go:
        ldx #0
ua_loop:
        stx xtmp
        lda aal,x
        beq ua_respawn
        lda frame
        and spdm
        bne ua_vert
        lda adx,x
        beq ua_vert
        bmi ua_left
        lda ax,x
        cmp #MAX_PCOL
        bcs ua_bounce
        inc ax,x
        jmp ua_vert
ua_left:
        lda ax,x
        beq ua_bounce
        dec ax,x
        jmp ua_vert
ua_bounce:
        lda adx,x
        eor #$FF
        clc
        adc #1
        sta adx,x
ua_vert:
        lda ady,x
        beq ua_done
        bmi ua_vup
        lda ay,x
        cmp #MAX_PROW
        bcs ua_vbounce
        inc ay,x
        jmp ua_done
ua_vup:
        lda ay,x
        beq ua_vbounce
        dec ay,x
        jmp ua_done
ua_vbounce:
        lda ady,x
        eor #$FF
        clc
        adc #1
        sta ady,x
        jmp ua_done
ua_respawn:
        lda atim,x
        beq ua_done
        dec atim,x
        bne ua_done
        lda #1
        sta aal,x
        lda #13
        sta ax,x
        lda #8
        sta ay,x
ua_done:
        ldx xtmp
        inx
        cpx #ALIEN_N
        bne ua_loop
        rts

; ---------------------------------------------------------------------------
; shots
; ---------------------------------------------------------------------------
update_shots:
        lda sact
        and #1
        beq us_second
        lda sdir
        bne us_left1
        inc sx
        jmp us_test1
us_left1:
        lda sx
        beq us_off1
        cmp #PLAY_COLS          ; fired from the very edge: already off screen
        bcs us_off1
        dec sx
        jmp us_test1
us_off1:
        lda sact
        and #$FE
        sta sact
        jmp us_second
us_test1:
        lda sx
        cmp #PLAY_COLS
        bcc us_hit1
        lda sact
        and #$FE
        sta sact
        jmp us_second
us_hit1:
        ldx #0
        jsr shot_alien
us_second:
        lda sact
        and #2
        beq us_done
        lda sdir+1
        bne us_left2
        inc sx+1
        jmp us_test2
us_left2:
        lda sx+1
        beq us_off2
        dec sx+1
        jmp us_test2
us_off2:
        lda sact
        and #$FD
        sta sact
        jmp us_done
us_test2:
        lda sx+1
        cmp #PLAY_COLS
        bcc us_hit2
        lda sact
        and #$FD
        sta sact
        jmp us_done
us_hit2:
        ldx #1
        jsr shot_alien
us_done:
        rts

; X = shot index
shot_alien:
        stx xtmp
        ldy #0
ssl_loop:
        lda aal,y
        beq ssl_next
        lda xtmp
        beq ssl_s0
        lda sx+1
        sta tmp
        lda sy+1
        sta ytmp
        jmp ssl_test
ssl_s0:
        lda sx
        sta tmp
        lda sy
        sta ytmp
ssl_test:
        lda ax,y
        sec
        sbc tmp
        bcs ssl_d1
        eor #$FF
        clc
        adc #1
ssl_d1:
        cmp #3
        bcs ssl_next
        lda ay,y
        sec
        sbc ytmp
        bcs ssl_d2
        eor #$FF
        clc
        adc #1
ssl_d2:
        cmp #9
        bcs ssl_next
        ; hit: remove this alien and the shot
        lda #0
        sta aal,y
        lda #70
        sta atim,y
        jsr sfx_kill
        lda kills
        beq ssl_clearshot
        dec kills
        bne ssl_clearshot
        jsr new_crystal          ; A reached zero: release the crystal
ssl_clearshot:
        lda xtmp
        beq ssl_cs0
        lda sact
        and #$FD
        sta sact
        jmp ssl_done
ssl_cs0:
        lda sact
        and #$FE
        sta sact
        jmp ssl_done
ssl_next:
        iny
        cpy #6
        bne ssl_loop
ssl_done:
        ldx xtmp
        rts

; ---------------------------------------------------------------------------
; crystal
; ---------------------------------------------------------------------------
new_crystal:
        lda carry
        bne ncr_reset
        lda cact
        bne ncr_reset
        jsr spawn_crystal
ncr_reset:
        lda atgt
        sta kills
        rts

spawn_crystal:
        lda #1
        sta cact
        lda #0
        sta cst
        sta ctime
        lda #13
        sta ccol
        lda #0
        sta crow
        rts

update_crystal:
        lda cact
        beq uc_done
        inc ctime
        lda ctime
        cmp #64
        bcc uc_state0
        cmp #128
        bcc uc_state1
        lda #2
        sta cst
        jmp uc_move
uc_state0:
        lda #0
        sta cst
        jmp uc_move
uc_state1:
        lda #1
        sta cst
uc_move:
        lda carry
        bne uc_done
        lda crow
        cmp #110
        bcs uc_done
        lda frame
        and #1
        bne uc_done
        inc crow
uc_done:
        rts

; ---------------------------------------------------------------------------
; collisions
; ---------------------------------------------------------------------------
collisions:
        jsr crystal_alien_hits

        ldx #0
col_loop:
        stx xtmp
        lda aal,x
        beq col_next
        lda pcol
        sec
        sbc ax,x
        bcs cl1
        eor #$FF
        clc
        adc #1
cl1:
        cmp #2
        bcs col_next
        lda prow
        sec
        sbc ay,x
        bcs cl2
        eor #$FF
        clc
        adc #1
cl2:
        cmp #7
        bcs col_next
        jsr player_hit_alien
        jmp col_done
col_next:
        ldx xtmp
        inx
        cpx #ALIEN_N
        bne col_loop

        lda cact
        beq col_done
        lda carry
        bne col_done
        lda pcol
        sec
        sbc ccol
        bcs cc1
        eor #$FF
        clc
        adc #1
cc1:
        cmp #2
        bcs col_done
        lda prow
        sec
        sbc crow
        bcs cc2
        eor #$FF
        clc
        adc #1
cc2:
        cmp #7
        bcs col_done
        lda cst
        cmp #2
        bne cc_burn
        lda #1
        sta carry
        lda #0
        sta cact
        sta ctime
        jsr sfx_pickup
        jmp col_done
cc_burn:
        lda power
        sec
        sbc #6
        bcs cw_ok
        lda #0
cw_ok:
        sta power
        jsr set_dirty
col_done:
        rts

; a white crystal atomizes aliens, a yellow one is destroyed by them
crystal_alien_hits:
        lda cact
        beq cah_done
        lda carry
        bne cah_done
        lda cst
        cmp #2
        beq cah_done            ; cyan waits for the capsule only
        sta tmp                 ; 0 = white, 1 = yellow
        ldx #0
cah_loop:
        stx xtmp
        lda aal,x
        beq cah_next
        lda ax,x
        sec
        sbc ccol
        bcs cah_d1
        eor #$FF
        clc
        adc #1
cah_d1:
        cmp #2
        bcs cah_next
        lda ay,x
        sec
        sbc crow
        bcs cah_d2
        eor #$FF
        clc
        adc #1
cah_d2:
        cmp #7
        bcs cah_next
        lda tmp
        bne cah_destroy
        lda #0
        sta aal,x
        lda #90
        sta atim,x
        jsr sfx_kill
        jmp cah_done
cah_destroy:
        lda #0
        sta cact
        sta ctime
        jsr sfx_drop
        jmp cah_done
cah_next:
        ldx xtmp
        inx
        cpx #ALIEN_N
        bne cah_loop
cah_done:
        rts

; X = alien index; contact atomizes the alien and burns shield energy,
; the deeper the level the more energy the alien costs
player_hit_alien:
        lda #0
        sta aal,x
        lda #90
        sta atim,x
        lda lvl
        clc
        adc #2
        sta tmp
        lda power
        cmp tmp
        bcc ph_dead
        sec
        sbc tmp
        sta power
        jsr set_dirty
        jsr sfx_hit
        lda carry
        beq ph_done
        lda #0                  ; a hit while carrying loses the crystal
        sta carry
        sta cact
        sta ctime
ph_done:
        rts
ph_dead:
        jmp lose_life

; ---------------------------------------------------------------------------
; exits
; ---------------------------------------------------------------------------
check_exits:
        lda prow
        cmp #128
        bcc ce_done
        cmp #136
        bcs ce_done
        lda pcol
        cmp #4
        bcc ce_try_r
        cmp #8
        bcc ce_left
ce_try_r:
        lda pcol
        cmp #22
        bcc ce_done
        cmp #26
        bcs ce_done
        lda #1
        sta exside
        jmp try_exit
ce_left:
        lda #0
        sta exside
        jmp try_exit
ce_done:
        rts

; carrying a crystal over an exit drops it: the field loses one energy
; state, and a magenta field is neutralized (opened) instead
try_exit:
        lda carry
        beq te_walk
        lda #0
        sta carry
        lda exside
        bne te_drop_r
        lda fldL
        cmp #0
        beq te_open_l
        dec fldL
        jmp te_redraw_l
te_open_l:
        lda #$FF
        sta fldL
te_redraw_l:
        jsr draw_gate_l
        jsr sfx_drop
        rts
te_drop_r:
        lda fldR
        cmp #0
        beq te_open_r
        dec fldR
        jmp te_redraw_r
te_open_r:
        lda #$FF
        sta fldR
te_redraw_r:
        jsr draw_gate_r
        jsr sfx_drop
        rts
te_walk:
        lda exside
        bne te_walk_r
        lda fldL
        cmp #$FF
        beq te_exit
        rts
te_walk_r:
        lda fldR
        cmp #$FF
        beq te_exit
        rts
te_exit:
        jmp next_chamber

; ---------------------------------------------------------------------------
; The pyramid is 15 levels of 1, 2, ... 15 chambers (120 in all).  The left
; exit drops straight down a level, the right exit shifts one chamber right.
; ---------------------------------------------------------------------------
next_chamber:
        jsr sfx_exit
        clc
        lda scorelo
        adc avlo
        sta scorelo
        lda scorehi
        adc avhi
        sta scorehi
        lda exside
        beq nc_left
        inc cpos                ; the level below always has one more chamber,
                                ; so even the rightmost chamber can exit right
nc_left:
        inc clev
        lda clev
        cmp #16
        bcs escaped
        jmp chamber_init

; ---------------------------------------------------------------------------
lose_life:
        dec lives
        beq go_gameover
        jmp chamber_init

go_gameover:
        jsr draw_frame
        lda #7
        sta in_x
        lda #70
        sta in_y
        lda #<txt_over
        sta txtlo
        lda #>txt_over
        sta txthi
        jsr draw_text

        lda #1
        sta in_x
        lda #90
        sta in_y
        lda #<txt_score
        sta txtlo
        lda #>txt_score
        sta txthi
        jsr draw_text

        lda #1
        sta in_x
        lda #100
        sta in_y
        lda scorelo
        sta numlo
        lda scorehi
        sta numhi
        lda #6
        sta numlen
        jsr draw_number

        lda #2
        sta in_x
        lda #124
        sta in_y
        lda #<txt_again
        sta txtlo
        lda #>txt_again
        sta txthi
        jsr draw_text
go_wait:
        jsr read_input
        lda keys
        and #16
        beq go_wait
        jmp new_game

escaped:
        jsr draw_frame
        lda #8
        sta in_x
        lda #64
        sta in_y
        lda #<txt_win
        sta txtlo
        lda #>txt_win
        sta txthi
        jsr draw_text

        lda #3
        sta in_x
        lda #84
        sta in_y
        lda #<txt_final
        sta txtlo
        lda #>txt_final
        sta txthi
        jsr draw_text

        lda #4
        sta in_x
        lda #94
        sta in_y
        lda scorelo
        sta numlo
        lda scorehi
        sta numhi
        lda #6
        sta numlen
        jsr draw_number

        lda #2
        sta in_x
        lda #124
        sta in_y
        lda #<txt_again
        sta txtlo
        lda #>txt_again
        sta txthi
        jsr draw_text
esc_wait:
        jsr read_input
        lda keys
        and #16
        beq esc_wait
        jmp new_game

; ---------------------------------------------------------------------------
; rendering
; ---------------------------------------------------------------------------
erase_all:
        lda #<spr_player
        sta src
        lda #>spr_player
        sta src+1
        lda pcol
        clc
        adc #PLAY_XOFF
        sta in_x
        lda prow                 ; the capsule is centred on the old 12x10 box
        sec
        sbc #3
        clc
        adc #PLAY_TOP
        sta in_y
        lda #PLAYER_H
        sta in_h
        jsr erase3

        ldx #0
ea_loop:
        stx xtmp
        lda aal,x
        beq ea_next
        lda ax,x
        clc
        adc #PLAY_XOFF
        sta in_x
        lda ay,x
        clc
        adc #PLAY_TOP
        sta in_y
        lda #ALIEN_H
        sta in_h
        jsr erase2
ea_next:
        ldx xtmp
        inx
        cpx #ALIEN_N
        bne ea_loop

        lda cact
        beq ea_crystal_done
        lda ccol
        clc
        adc #PLAY_XOFF
        sta in_x
        lda crow
        clc
        adc #PLAY_TOP
        sta in_y
        lda #8
        sta in_h
        jsr erase2
ea_crystal_done:
        lda carry
        beq ea_carry_done
        lda pcol
        clc
        adc #PLAY_XOFF+1
        sta in_x
        lda prow
        clc
        adc #PLAY_TOP+1
        sta in_y
        lda #8
        sta in_h
        jsr erase2
ea_carry_done:
        lda sact
        and #1
        beq ea_c2
        jsr erase_shot1
ea_c2:
        lda sact
        and #2
        beq ea_done
        jsr erase_shot2
ea_done:
        rts

draw_all:
        lda pfacing             ; the capsule is drawn facing the way it shoots
        bne da_face_l
        lda #<spr_player_r
        sta src
        lda #>spr_player_r
        sta src+1
        jmp da_face_ok
da_face_l:
        lda #<spr_player
        sta src
        lda #>spr_player
        sta src+1
da_face_ok:
        lda #C_WHITE
        sta in_state
        lda carry
        beq da_pcol
        lda #C_CYAN              ; the capsule turns cyan while carrying
        sta in_state
da_pcol:
        lda pcol
        clc
        adc #PLAY_XOFF
        sta in_x
        lda prow
        sec
        sbc #3
        clc
        adc #PLAY_TOP
        sta in_y
        lda #PLAYER_H
        sta in_h
        jsr draw3

        ldx #0
da_loop:
        stx xtmp
        lda aal,x
        beq da_next
        lda ax,x
        clc
        adc #PLAY_XOFF
        sta in_x
        lda ay,x
        clc
        adc #PLAY_TOP
        sta in_y
        lda #ALIEN_H
        sta in_h
        ldx xtmp
        lda acolp,x
        sta in_state
        jsr set_alien_src
        jsr draw2
da_next:
        ldx xtmp
        inx
        cpx #ALIEN_N
        bne da_loop

        lda cact
        beq da_crystal_done
        lda #<spr_crystal
        sta src
        lda #>spr_crystal
        sta src+1
        lda ccol
        clc
        adc #PLAY_XOFF
        sta in_x
        lda crow
        clc
        adc #PLAY_TOP
        sta in_y
        lda #8
        sta in_h
        lda cst
        bne da_cs1
        lda #C_WHITE
        jmp da_csok
da_cs1:
        cmp #1
        bne da_cs2
        lda #C_YELLOW
        jmp da_csok
da_cs2:
        lda #C_CYAN
da_csok:
        sta in_state
        jsr draw2
da_crystal_done:
        lda carry
        beq da_carry_done
        lda #<spr_crystal
        sta src
        lda #>spr_crystal
        sta src+1
        lda #C_CYAN
        sta in_state
        lda pcol
        clc
        adc #PLAY_XOFF+1
        sta in_x
        lda prow
        clc
        adc #PLAY_TOP+1
        sta in_y
        lda #8
        sta in_h
        jsr draw2
da_carry_done:
        lda sact
        and #1
        beq da_c2
        jsr draw_shot1
da_c2:
        lda sact
        and #2
        beq da_done
        jsr draw_shot2
da_done:
        rts

; pick the alien bitmap for index X, rotating through the sprite set by chamber
set_alien_src:
        lda asprp,x
        tay
        lda alien_lo,y
        sta src
        lda alien_hi,y
        sta src+1
        rts

erase_shot1:
        lda sx
        clc
        adc #PLAY_XOFF
        sta in_x
        lda sy
        clc
        adc #PLAY_TOP
        sta in_y
        lda #2
        sta in_h
        jsr erase1
        rts
erase_shot2:
        lda sx+1
        clc
        adc #PLAY_XOFF
        sta in_x
        lda sy+1
        clc
        adc #PLAY_TOP
        sta in_y
        lda #2
        sta in_h
        jsr erase1
        rts
draw_shot1:
        lda #C_YELLOW
        sta in_state
        lda #<spr_shot
        sta src
        lda #>spr_shot
        sta src+1
        lda sx
        clc
        adc #PLAY_XOFF
        sta in_x
        lda sy
        clc
        adc #PLAY_TOP
        sta in_y
        lda #2
        sta in_h
        jsr draw1
        rts
draw_shot2:
        lda #C_YELLOW
        sta in_state
        lda #<spr_shot
        sta src
        lda #>spr_shot
        sta src+1
        lda sx+1
        clc
        adc #PLAY_XOFF
        sta in_x
        lda sy+1
        clc
        adc #PLAY_TOP
        sta in_y
        lda #2
        sta in_h
        jsr draw1
        rts

draw2:
        lda in_y
        sta ytmp
        lda #0
        sta cnt
d2_row:
        ldx ytmp
        lda sctab_lo,x
        clc
        adc in_x
        sta dst
        lda sctab_hi,x
        adc #0
        sta dst+1
        jsr put_attr
        ldy #0
        lda (src),y
        sta (dst),y
        iny
        lda (src),y
        sta (dst),y
        jsr src_adv2
        inc ytmp
        inc cnt
        lda cnt
        cmp in_h
        bne d2_row
        rts

erase2:
        lda in_y
        sta ytmp
        lda #0
        sta cnt
e2_row:
        ldx ytmp
        lda sctab_lo,x
        clc
        adc in_x
        sta dst
        lda sctab_hi,x
        adc #0
        sta dst+1
        jsr clr_attr
        ldy #0
        lda #$40
        sta (dst),y
        iny
        sta (dst),y
        inc ytmp
        inc cnt
        lda cnt
        cmp in_h
        bne e2_row
        rts

; three bytes per row: the player capsule
draw3:
        lda in_y
        sta ytmp
        lda #0
        sta cnt
d3_row:
        ldx ytmp
        lda sctab_lo,x
        clc
        adc in_x
        sta dst
        lda sctab_hi,x
        adc #0
        sta dst+1
        jsr put_attr
        ldy #0
d3_byte:
        lda (src),y
        sta (dst),y
        iny
        cpy #3
        bne d3_byte
        jsr src_adv3
        inc ytmp
        inc cnt
        lda cnt
        cmp in_h
        bne d3_row
        rts

erase3:
        lda in_y
        sta ytmp
        lda #0
        sta cnt
e3_row:
        ldx ytmp
        lda sctab_lo,x
        clc
        adc in_x
        sta dst
        lda sctab_hi,x
        adc #0
        sta dst+1
        jsr clr_attr
        ldy #0
        lda #$40
e3_byte:
        sta (dst),y
        iny
        cpy #3
        bne e3_byte
        inc ytmp
        inc cnt
        lda cnt
        cmp in_h
        bne e3_row
        rts

draw1:
        lda in_y
        sta ytmp
        lda #0
        sta cnt
d1_row:
        ldx ytmp
        lda sctab_lo,x
        clc
        adc in_x
        sta dst
        lda sctab_hi,x
        adc #0
        sta dst+1
        jsr put_attr
        ldy #0
        lda (src),y
        sta (dst),y
        jsr src_adv1
        inc ytmp
        inc cnt
        lda cnt
        cmp in_h
        bne d1_row
        rts

erase1:
        lda in_y
        sta ytmp
        lda #0
        sta cnt
e1_row:
        ldx ytmp
        lda sctab_lo,x
        clc
        adc in_x
        sta dst
        lda sctab_hi,x
        adc #0
        sta dst+1
        jsr clr_attr
        ldy #0
        lda #$40
        sta (dst),y
        inc ytmp
        inc cnt
        lda cnt
        cmp in_h
        bne e1_row
        rts

put_attr:
        lda dst
        sec
        sbc #1
        sta apt
        lda dst+1
        sbc #0
        sta apt+1
        ldy #0
        lda in_state
        sta (apt),y
        rts

clr_attr:
        lda dst
        sec
        sbc #1
        sta apt
        lda dst+1
        sbc #0
        sta apt+1
        ldy #0
        lda #$40
        sta (apt),y
        rts

src_adv2:
        clc
        lda src
        adc #2
        sta src
        bcc sa2_ret
        inc src+1
sa2_ret:
        rts

src_adv3:
        clc
        lda src
        adc #3
        sta src
        bcc sa3_ret
        inc src+1
sa3_ret:
        rts
src_adv1:
        clc
        lda src
        adc #1
        sta src
        bcc sa1_ret
        inc src+1
sa1_ret:
        rts

; ---------------------------------------------------------------------------
; force fields
; ---------------------------------------------------------------------------
draw_gate_l:
        lda #4+PLAY_XOFF
        sta in_gx
        lda fldL
        sta in_state
        lda #128+PLAY_TOP
        sta in_y
        jmp draw_gate
draw_gate_r:
        lda #22+PLAY_XOFF
        sta in_gx
        lda fldR
        sta in_state
        lda #128+PLAY_TOP
        sta in_y
        jmp draw_gate

; in_state 0..3 = magenta, green, cyan, yellow (3 is strongest); $FF = open
; an open field is blanked with a paper attribute so the ink of the rest of
; the scanline is untouched
draw_gate:
        lda in_state
        cmp #4
        bcs dg_blank
        ldx in_state
        lda gate_inks,x
        sta tmp2
        lda in_state
        clc
        adc #1
        sta tmp3                ; bars = crystals needed (1..4), so magenta shows
        jmp dg_rows
dg_blank:
        lda #$10
        sta tmp2
        lda #0
        sta tmp3
dg_rows:
        ldx #0
dg_clr:
        stx cnt
        txa
        clc
        adc in_y
        tay
        lda sctab_lo,y
        clc
        adc in_gx
        sta dst
        lda sctab_hi,y
        adc #0
        sta dst+1
        ldy #0
        lda #$40
        sta (dst),y
        iny
        sta (dst),y
        iny
        sta (dst),y
        iny
        sta (dst),y
        lda dst
        sec
        sbc #1
        sta apt
        lda dst+1
        sbc #0
        sta apt+1
        ldy #0
        lda tmp2
        sta (apt),y
        ldx cnt
        inx
        cpx #8
        bne dg_clr

        lda tmp3
        beq dg_out
        lda #0
        sta tmp
dg_bars:
        lda tmp
        cmp tmp3
        beq dg_out
        lda tmp
        asl a
        clc
        adc in_y
        tay
        lda sctab_lo,y
        clc
        adc in_gx
        sta dst
        lda sctab_hi,y
        adc #0
        sta dst+1
        ldy #0
        lda #$6D
        sta (dst),y
        iny
        sta (dst),y
        iny
        sta (dst),y
        iny
        sta (dst),y
        inc tmp
        jmp dg_bars
dg_out:
        rts

; ---------------------------------------------------------------------------
; per line ink: band colours, gate colours, crystal colour, player
; ---------------------------------------------------------------------------
refresh_attrs:
        rts                     ; colours are written with each sprite

; ---------------------------------------------------------------------------
; chamber walls: three pillars per layout, redrawn every frame
; ---------------------------------------------------------------------------
draw_walls:
        lda lay
        beq dw_done
        asl a
        asl a
        asl a
        clc
        adc lay
        sta tmp3                ; lay*9
        lda lay
        tay
        lda wall_ink,y
        sta in_state
        ldx #0
dw_pillar:
        stx xtmp
        txa
        asl a
        clc
        adc xtmp
        clc
        adc tmp3
        tay
        lda wall_tab,y
        cmp #99
        beq dw_next
        clc
        adc #PLAY_XOFF
        sta in_gx
        lda wall_tab+1,y
        clc
        adc #PLAY_TOP
        sta ytmp
        lda wall_tab+2,y
        sta cnt
dw_row:
        ldx ytmp
        lda sctab_lo,x
        clc
        adc in_gx
        sta dst
        lda sctab_hi,x
        adc #0
        sta dst+1
        ldy #0
        lda #$6D
        sta (dst),y
        iny
        sta (dst),y
        lda dst
        sec
        sbc #1
        sta apt
        lda dst+1
        sbc #0
        sta apt+1
        ldy #0
        lda in_state
        sta (apt),y
        inc ytmp
        dec cnt
        bne dw_row
dw_next:
        ldx xtmp
        inx
        cpx #3
        bne dw_pillar
dw_done:
        rts

; in_state = colour, A = play row, 8 lines
attr_rows:
        ldx #8
; in_state = colour, A = play row, X = lines
attr_rows_n:
        sta tmp
ar_loop:
        lda tmp
        clc
        adc #PLAY_TOP
        tay
        lda sctab_lo,y
        clc
        adc #4
        sta dst
        lda sctab_hi,y
        adc #0
        sta dst+1
        lda in_state
        ldy #0
        sta (dst),y
        inc tmp
        dex
        bne ar_loop
        rts

; ---------------------------------------------------------------------------
; HUD timer
; ---------------------------------------------------------------------------
hud_tick:
        inc ticks
        lda ticks
        cmp #6
        bne ht_draw
        lda #0
        sta ticks
        lda avlo
        sec
        sbc #20
        sta avlo
        bcs ht_set
        lda avhi
        beq ht_zero
        dec avhi
        jmp ht_set
ht_zero:
        lda #0
        sta avlo
        sta avhi
ht_set:
        jsr set_dirty
ht_draw:
        lda dirty
        beq ht_done
        lda #0
        sta dirty
        jsr draw_hud
ht_done:
        rts

set_dirty:
        lda #1
        sta dirty
        rts

; ---------------------------------------------------------------------------
; AY-3-8912 sound: short blips, one note at a time
; ---------------------------------------------------------------------------
sfx_init:
        lda #7
        ldx #$7E                 ; tone A only, port A an output
        jsr ay_write
        lda #8
        ldx #0
        jsr ay_write
        rts

; A = AY register, X = value.  The AY hangs off the VIA: the byte goes out on
; port A ($030F) and PCR ($030C) drives BDIR/BC1.  The ROM's WriteToAY does the
; handshake and also forces bit 6 of register 7, so AY port A stays an output --
; it drives the keyboard columns, which the ROM key scan below depends on.
ay_write:
        jmp ROM_WRITE_AY

; A = tone low, X = tone high, Y = duration in frames
beep:
        sta tmp2
        stx tmp3
        sty sfxdur
        lda #0
        ldx tmp2
        jsr ay_write
        lda #1
        ldx tmp3
        jsr ay_write
        lda #8
        ldx #12
        jsr ay_write
        rts

sfx_fire:
        lda #$40
        ldx #$01
        ldy #3
        jmp beep
sfx_kill:
        lda #$20
        ldx #$00
        ldy #4
        jmp beep
sfx_pickup:
        lda #$C0
        ldx #$00
        ldy #6
        jmp beep
sfx_drop:
        lda #$60
        ldx #$00
        ldy #8
        jmp beep
sfx_hit:
        lda #$10
        ldx #$00
        ldy #5
        jmp beep
sfx_exit:
        lda #$80
        ldx #$00
        ldy #10
        jmp beep

sfx_tick:
        lda sfxdur
        beq st_done
        dec sfxdur
        bne st_done
        lda #8
        ldx #0
        jsr ay_write
st_done:
        rts

; ---------------------------------------------------------------------------
.segment "RODATA"

band_inks:
        .byte C_WHITE, C_MAGENTA, C_GREEN, C_CYAN, C_YELLOW, C_WHITE

a_col:  .byte C_MAGENTA, C_CYAN, C_GREEN, C_YELLOW, C_WHITE, C_RED

; force field colours, strongest first (in_state 3..0)
gate_inks:
        .byte C_MAGENTA, C_GREEN, C_CYAN, C_YELLOW

a_spr_lo:
        .byte <spr_alien0, <spr_alien1, <spr_alien2
        .byte <spr_alien3, <spr_alien4, <spr_alien5
a_spr_hi:
        .byte >spr_alien0, >spr_alien1, >spr_alien2
        .byte >spr_alien3, >spr_alien4, >spr_alien5

; chamber layout tables (indexed by lay = chamber & 3)
lay_xoff: .byte 0, 4, 8, 2
lay_yoff: .byte 0, 12, 20, 6
lay_spdm: .byte 3, 3, 7, 3
wall_ink: .byte C_RED, C_MAGENTA, C_CYAN, C_GREEN

; pillar = column, row, height (play coordinates); 99 = unused slot
wall_tab:
        .byte 99, 0, 0, 99, 0, 0, 99, 0, 0          ; 0: open chamber
        .byte 3, 44, 28, 23, 44, 28, 99, 0, 0       ; 1: twin pillars
        .byte 7, 30, 40, 18, 30, 40, 99, 0, 0       ; 2: tall gates
        .byte 5, 60, 40, 9, 16, 30, 20, 60, 40      ; 3: staggered

a_start_x:
        .byte 4, 12, 20, 8, 16, 24
a_start_y:
        .byte 20, 44, 68, 92, 116, 60
a_start_dx:
        .byte 1, $FF, 1, $FF, 1, $FF
a_start_dy:
        .byte 1, 1, $FF, 1, $FF, 1

txt_a:  .asciiz "A"
txt_p:  .asciiz "P"
txt_s:  .asciiz "S"
txt_l:  .asciiz "L"
txt_chamber: .asciiz "CHAMBER "
txt_lives:   .asciiz "LIVES "
txt_title:   .asciiz "THE PYRAMID"
txt_sub:     .asciiz "BY FANTASY SOFTWARE"
txt_keys:    .asciiz "ARROWS MOVE   SPACE FIRE"
txt_keys2:   .asciiz "SHOOT ALIENS TO FREE A CRYSTAL"
txt_keys3:   .asciiz "GRAB IT CYAN, DROP IT ON A FIELD"
txt_start:   .asciiz "PRESS SPACE TO START"
txt_over:    .asciiz "GAME OVER"
txt_score:   .asciiz "SCORE"
txt_final:   .asciiz "FINAL SCORE"
txt_win:     .asciiz "YOU ESCAPED THE PYRAMID"
txt_again:   .asciiz "PRESS SPACE TO PLAY AGAIN"
txt_map:     .asciiz "THE PYRAMID"
txt_enter:   .asciiz "YOU ARE ABOUT TO ENTER"
txt_level:   .asciiz "LEVEL "
txt_press:   .asciiz "PRESS 'P' TO PLAY"

bit_tab:     .byte 1, 2, 4, 8, 16, 32, 64, 128

; 1 + base_num[level] + position = chamber number (1..120)
base_num: .byte 0, 0, 1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 66, 78, 91, 105

; Initial force-field states for chambers 1..120, read off the original's own
; chamber screens: high nibble = left exit, low nibble = right exit;
; 0 = magenta (one crystal), 1 = green (two), 2 = cyan (three), 3 = yellow (four)
fld_tab:
        .byte $00   ; level 1
        .byte $11, $11   ; level 2
        .byte $12, $12, $21   ; level 3
        .byte $22, $22, $22, $22   ; level 4
        .byte $32, $32, $32, $32, $32   ; level 5
        .byte $32, $32, $23, $23, $32, $23   ; level 6
        .byte $23, $23, $32, $23, $32, $32, $32   ; level 7
        .byte $32, $12, $32, $12, $12, $32, $12, $23   ; level 8
        .byte $33, $33, $33, $33, $33, $33, $33, $33, $33   ; level 9
        .byte $33, $33, $21, $33, $33, $33, $33, $21, $33, $33   ; level 10
        .byte $33, $33, $33, $33, $33, $11, $33, $33, $33, $33, $33   ; level 11
        .byte $33, $33, $33, $33, $33, $33, $33, $33, $33, $33, $33, $33   ; level 12
        .byte $33, $33, $33, $33, $33, $33, $33, $33, $33, $33, $33, $33, $33   ; level 13
        .byte $33, $33, $33, $33, $11, $11, $33, $33, $11, $11, $33, $33, $33, $33   ; level 14
        .byte $33, $33, $33, $33, $33, $22, $33, $11, $33, $22, $33, $33, $33, $33, $00   ; level 15

.include "chambers.inc"
.include "graphics.inc"

.segment "BSS"
sctab_lo: .res 224
sctab_hi: .res 224
bandtab:  .res 144
