; solid-screen test: assert HIRES and fill 200 lines solid yellow
.setcpu "6502"
SCREEN = $A000
        .segment "CODE"
start:
        sei
        cld
        ldx #$FF
        txs
loop:
        lda #$1C
        sta $BFDF
        lda #<SCREEN
        sta $10
        lda #>SCREEN
        sta $11
        ldx #0
line:
        ldy #0
        lda #3
        sta ($10),y
        iny
        lda #$14
        sta ($10),y
        iny
        lda #$3F
fill:
        sta ($10),y
        iny
        cpy #40
        bne fill
        clc
        lda $10
        adc #40
        sta $10
        bcc nc
        inc $11
nc:
        inx
        cpx #200
        bne line
        jmp loop
