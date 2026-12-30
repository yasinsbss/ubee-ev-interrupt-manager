# RV32IMC; UART here is uBee native UART at 0x40004000, NOT HW2 AXI UART.
# 16 physical IRQs, 18 logical sources. GPIO IN exposes pending identity.
.text
_start:
    li sp, 0x2000fff0
    la t0, trap_entry
    csrw mtvec, t0
    li t0, 0x40002000
    li t1, 0x0703ffff
    sw t1, 20(t0)             # GPIO directions: ack[17:0], actions[26:24]
    li t0, 0x40001000
    la t1, priorities
    li t2, 1
init_priorities:
    lw t3, 0(t1)
    slli t4, t2, 2
    add t4, t0, t4
    sw t3, 0(t4)
    addi t1, t1, 4
    addi t2, t2, 1
    li t3, 17
    blt t2, t3, init_priorities
    li t1, -1
    sw t1, 260(t0)            # all active-high level gateways
    sw zero, 768(t0)          # threshold=0
    li t1, 0x0001fffe
    sw t1, 384(t0)            # enable sources 1..16 (bit0 reserved)
    li t0, 0x40004000
    li t1, 10417              # 100 MHz / 9600; 8N1 native UART
    sw t1, 12(t0)
    li t1, 1
    sw t1, 8(t0)              # TX enabled, UART interrupts disabled
    li t0, 2048
    csrw mie, t0              # external interrupt enable
    la t0, mailbox
    li t1, 1
    sw t1, 0(t0)              # READY
    csrsi mstatus, 8
main_loop:
    la t0, mailbox
    li t1, 0x40002000
    lw t2, 0(t1)
    bltz t2, frontend_overflow
    lw t1, 12(t0)             # head published by ISR
    lw t2, 16(t0)             # UART consumer tail
    beq t1, t2, main_loop
    li t3, 0x40004000
    lw t4, 4(t3)
    andi t4, t4, 8            # TX full: poll in main, with interrupts enabled
    bnez t4, main_loop
    andi t4, t2, 511
    slli t4, t4, 3
    la t5, event_log
    add t4, t4, t5
    lw t4, 0(t4)
    addi t4, t4, 64           # IDs 1..18 -> ASCII A..R
    sw t4, 0(t3)
    addi t2, t2, 1
    sw t2, 16(t0)
    j main_loop
frontend_overflow:
    li t2, 2
    sw t2, 4(t0)
    li t2, 0x01000000
    sw t2, 8(t1)
    j main_loop

# Non-nested leaf ISR, conventional register bank. Saves every register it uses.
.align 2
trap_entry:
    addi sp, sp, -48
    sw t0, 0(sp)
    sw t1, 4(sp)
    sw t2, 8(sp)
    sw t3, 12(sp)
    sw t4, 16(sp)
    sw t5, 20(sp)
    sw t6, 24(sp)
    sw a0, 28(sp)
    sw a1, 32(sp)
    sw a2, 36(sp)
    csrr a2, mcycle
    csrr t0, mcause
    li t1, 0x8000000b
    bne t0, t1, unexpected_trap
    li t0, 0x40001000
    lw a0, 772(t0)            # PLIC CLAIM
    beqz a0, isr_return
    mv a1, a0                 # logical ID; PLIC16 demultiplexed below
    li t1, 16
    bne a0, t1, got_source
    li t1, 0x40002000
    lw t2, 0(t1)
    li t3, 0x00008000
    and t4, t2, t3
    bnez t4, got_source       # ID16
    li a1, 17
    slli t3, t3, 1
    and t4, t2, t3
    bnez t4, got_source       # ID17
    li a1, 18
    slli t3, t3, 1
    and t4, t2, t3
    bnez t4, got_source       # ID18
    j complete_only          # defensive stale shared IRQ
got_source:
    # Safety actions precede logging and UART; sticky until system reset.
    li t1, 0x40002000
    li t2, 9
    bge a1, t2, check_window
    li t3, 0x01000000
    sw t3, 8(t1)              # torque inhibit / controlled-stop request
    li t2, 2
    beq a1, t2, isolate
    li t2, 5
    bne a1, t2, check_window
isolate:
    li t3, 0x02000000
    sw t3, 8(t1)
check_window:
    li t2, 11
    bne a1, t2, record_event
    li t3, 0x04000000
    sw t3, 8(t1)
record_event:
    la t2, mailbox
    lw t3, 12(t2)
    lw t4, 16(t2)
    sub t4, t3, t4
    li t5, 512
    bgeu t4, t5, log_overflow
    la t4, event_log
    andi t5, t3, 511
    slli t5, t5, 3
    add t4, t4, t5
    sw a1, 0(t4)
    csrr t5, mcycle
    sw t5, 4(t4)
    addi t3, t3, 1
    sw t3, 12(t2)
    j acknowledge_source
log_overflow:
    li t3, 1
    sw t3, 4(t2)
    li t3, 0x01000000
    sw t3, 8(t1)              # explicit fail-safe on log exhaustion
acknowledge_source:
    addi t3, a1, -1
    li t4, 1
    sll t4, t4, t3
    sw t4, 8(t1)              # rising ack edge for exactly one event
    sw t4, 12(t1)             # clear only ack bit; preserve action bits
    # Native MMIO handshakes plus explicit delay let the two PLIC sync FFs
    # observe the cleared level before COMPLETE can re-pend that source.
    nop
    nop
    nop
    nop
complete_only:
    li t0, 0x40001000
    sw a0, 776(t0)            # COMPLETE physical source, NOT logical ID17/18
    la t0, mailbox
    lw t1, 8(t0)
    addi t1, t1, 1
    sw t1, 8(t0)
    csrr t1, mcycle
    sub t1, t1, a2
    lw t2, 24(t0)
    bgeu t2, t1, isr_return
    sw t1, 24(t0)
isr_return:
    lw t0, 0(sp)
    lw t1, 4(sp)
    lw t2, 8(sp)
    lw t3, 12(sp)
    lw t4, 16(sp)
    lw t5, 20(sp)
    lw t6, 24(sp)
    lw a0, 28(sp)
    lw a1, 32(sp)
    lw a2, 36(sp)
    addi sp, sp, 48
    mret
unexpected_trap:
    la t0, mailbox
    csrr t1, mcause
    ori t1, t1, 256
    sw t1, 4(t0)
    li t0, 0x40002000
    li t1, 0x01000000
    sw t1, 8(t0)
trap_halt:
    j trap_halt
.data
.align 2
mailbox:
    .word 0,0,0,0,0,0,0,0
priorities:
    .word 7,7,7,6,6,6,5,5,4,4,3,3,2,2,1,1
.align 2
event_log:
    .space 4096
