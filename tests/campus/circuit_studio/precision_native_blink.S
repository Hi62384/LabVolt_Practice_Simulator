; ATmega328P test firmware, 16 MHz, no Arduino runtime required.
; Each 4096-count SBIW/BRNE delay lasts approximately 1.024 ms.
; The HEX fixture contains these little-endian AVR instruction words.
; This bounded waveform exercises chronological native GPIO barriers without
; asking the circuit solver to process a tight-loop MHz square wave.
    sbi  0x04, 5       ; DDRB5 = output (Arduino D13)
repeat:
    sbi  0x05, 5       ; PORTB5 = high
    ldi  r24, 0x00
    ldi  r25, 0x10
high_delay:
    sbiw r24, 1
    brne high_delay
    cbi  0x05, 5       ; PORTB5 = low
    ldi  r24, 0x00
    ldi  r25, 0x10
low_delay:
    sbiw r24, 1
    brne low_delay
    rjmp repeat
