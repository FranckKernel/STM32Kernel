const std = @import("std");
const macros = @import("macros");
const dma = @import("dma");
const ds = @import("data_structures");
const wait_timeout = @import("wait_timeout");

// Undeeded
const gpio = @import("gpio");

const common_variables = @import("common_variables");
// const macros_direct = @import("../../common/macros.zig");

const read32 = macros.read32;
const write32 = macros.write32;

const USART2_BASE: u32 = 0x4000_4400; // The main one connected to my machine
// APB1

const USART1_BASE: u32 = 0x4001_1000;
const USART6_BASE: u32 = 0x4001_1400;
// AHB2

// The peripheral registers have to be accessed by half-words (16 bits) or words (32 bits).

// ================================ USART Data Register (DR)

const UsartData = packed struct(u32) {
    data: u9,
    _reserved: u23 = 0,
};

const usartDataCheck = {
    if (@bitSizeOf(UsartData) != 32)
        @compileError("UsartData must be 32 bits");
    if (@alignOf(UsartData) != @alignOf(u32))
        @compileError("UsartData must be 32 bits alligned");
};

// ================================== USART Baud Rate Register (BRR)
// Usart Divider = DIV_Mantissa +  { DIV_Fraction / [8 × (2 – OVER8)] }
// With 96Mhz, we need Divider = 2500
const UsartBRR = packed struct(u32) {
    div_fraction: u4 = 0,
    div_mantissa: u12 = 0,
    // It's fixed signed representation. mantissa = whole number
    // fraction = bits of minus index. (2^-1, 2^-2, 2^-3, 2^-4)
    _reserved: u16 = 0,
};

comptime {
    if (@bitSizeOf(UsartBRR) != 32)
        @compileError("UsartBRR must be 32 bits");
}

// =================================== USART Status Register (SR)
const UsartStatus = packed struct(u32) {
    parity_error: bool = false, // Set by hardware. Cleared by software by r/w DR after RXNE set. (need to poll rxne, or interrupt rxne)
    framing_error: bool = false, // r only
    noise_detected_flag: bool = false, // r only
    overrun_error: bool = false, // r only
    idle_detected: bool = false, // r only

    rxne: bool = false, // read data register not empty
    transmission_complete: bool = false,
    // A frame is one complete unit of serial transmission. (start, 8 bits of data, 1 bit parity (optional), stop)
    transmit_data_register_empty: bool = false,

    lin_break_detected: bool = false,
    cts_flag: bool = false, // cts = clear to send. Used in Hardware Control Flow

    _reserved: u22 = 0,
};

comptime {
    if (@bitSizeOf(UsartStatus) != 32)
        @compileError("UsartStatus must be 32 bits");
}

// ================================== USART Control Register 1 (CR1)

pub const UsartWordLength = enum(u1) {
    bits8 = 0b0,
    bits9 = 0b1,
};

pub const UsartOversampling = enum(u1) {
    // Commonly called OVER8 (Which is ass backward!)
    @"16" = 0b0,
    @"8" = 0b1,
};

const UsartCR1 = packed struct(u32) {
    send_break: bool = false, // bit 0
    recieved_wakeup: bool = false, // bit 1
    reciever_enable: bool = false, // bit 2
    transmitter_enable: bool = false, // bit 3
    idle_interrupt_enable: bool = false, // bit 4
    rxne_interrupt_enable: bool = false, // bit 5
    // recieve data register not empty interrupt enable. (Get an interrupt every time you receieve data)
    tcie_interrupt_enable: bool = false, // bit 6  Transmission complete interrupt enable
    txe_interrupt_enable: bool = false, // bit 7  Transmitter data register empty interrupt enable
    parity_error_interrupt_enable: bool = false, // bit 8

    parity_selection_odd_not_even: bool = false, // bit 9

    parity_control_enable: bool = false, // To activate or not the parity
    wakeup_method: bool = false,

    word_length: UsartWordLength = UsartWordLength.bits8,

    usart_enable: bool = false,
    _reserved_bit14: u1 = 0,
    oversampling: UsartOversampling = UsartOversampling.@"16", // (RG note) : called over8 refers to. over8 is the oversampling

    _reserved: u16 = 0,
};

comptime {
    if (@bitSizeOf(UsartCR1) != 32)
        @compileError("UsartCR1 must be 32 bits");
}

// ================================== USART Control Register 2 (CR2)

pub const UsartStopBits = enum(u2) {
    @"1" = 0b00,
    @"0.5" = 0b01,
    @"2" = 0b10,
};

const UsartCR2 = packed struct(u32) {
    address: u4 = 0, // bit 0-3
    _reserved1: u1 = 0, // bit 4
    line_break_detection: bool = false, // bit 5 (10 bit break = 0, 11 bit break = 1)
    lbd_interrupt_enable: bool = false, // bit 6
    _reserved2: u1 = 0, // bit 7
    last_bit_clock_pulse: bool = false, // bit 8 (Pretty much irrelevant)

    clock_phase: bool = false, // bit 9 can leave these two default
    clock_polarity: bool = false, // bit 10

    clock_enable: bool = false, // bit 11, Makes it usart, otherwise uart
    stop_bits: UsartStopBits = UsartStopBits.@"1", // bit 12-13
    lin_mode_enable: bool = false, // bit 14

    _reserved: u17,
};

comptime {
    if (@bitSizeOf(UsartCR2) != 32) {
        @compileError("UsartCR2 must be 32 bits");
    }
}

// ================================== USART Control Register 3 (CR3)

const UsartCR3 = packed struct(u32) {
    error_interrupt_enable: bool = false,
    irda_mode_enable: bool = false,
    irda_low_power: bool = false,
    half_duplex_selected: bool = false,
    smart_card_nack_enable: bool = false,
    smart_card_mode_enable: bool = false,
    dma_enable_reciever: bool = false,
    dma_enable_transmitter: bool = false,
    rts_hardware_control_flow_enabled: bool = false,
    cts_hardware_control_flow_enabled: bool = false,
    cts_interrupt_enable: bool = false,
    onebit: bool = false,

    _reserved: u20 = 0,
};

comptime {
    if (@bitSizeOf(UsartCR3) != 32) {
        @compileError("UsartCR3 must be 32 bits");
    }
}

// ===================================== The META Struct
// The meta struct CANNOT be packed struct, else some weird shit happen
// Normal
pub const Usart = extern struct {
    status: UsartStatus,
    data: UsartData,
    brr: UsartBRR,
    cr1: UsartCR1,
    cr2: UsartCR2,
    cr3: UsartCR3,
    gtpr: u32,
};

comptime {
    std.debug.assert(@offsetOf(Usart, "status") == 0x00);
    std.debug.assert(@offsetOf(Usart, "data") == 0x04);
    std.debug.assert(@offsetOf(Usart, "brr") == 0x08);
    std.debug.assert(@offsetOf(Usart, "cr1") == 0x0C);
    std.debug.assert(@offsetOf(Usart, "cr2") == 0x10);
    std.debug.assert(@offsetOf(Usart, "cr3") == 0x14);
    std.debug.assert(@offsetOf(Usart, "gtpr") == 0x18);
}

// ================================= The assignments
pub const usart2: *volatile Usart = @ptrFromInt(USART2_BASE);
pub const usart1: *volatile Usart = @ptrFromInt(USART1_BASE);
pub const usart6: *volatile Usart = @ptrFromInt(USART6_BASE);

// ================================ The public config struct :

pub const UsartBaudrate = enum(u32) {
    baudrate_2400 = 2400,
    baudrate_9600 = 9600,
    baudrate_38400 = 38400,
    baudrate_57600 = 57600,
    baudrate_115200 = 115200,
    baudrate_230400 = 230400,
};

pub const UsartParity = enum(u8) {
    none = 0,
    odd = 1,
    even = 2,
};

pub const UsartMode = enum(u8) {
    both = 0,
    transmitter,
    reciever,
};

pub const UsartHardwareControl = enum(u8) {
    none = 0,
    rts,
    cts,
    both,
};

pub const UsartConfig = struct {
    baudrate: UsartBaudrate = UsartBaudrate.baudrate_38400,
    word_length: UsartWordLength = UsartWordLength.bits8,
    stop_bit: UsartStopBits = UsartStopBits.@"1",
    parity: UsartParity = UsartParity.none,
    mode: UsartMode = UsartMode.both,
    hardware_control: UsartHardwareControl = UsartHardwareControl.none,
    oversampling_not_over8: UsartOversampling = UsartOversampling.@"16",

    clock_info: struct {
        clock_enable: bool = false,
        clock_polarity: bool = false,
        clock_phase: bool = false,
    } = .{},
};

// ================================ The functions

const clock_frequency: u32 = 96 * 1000 * 1000;
const timer_prescaler: u32 = clock_frequency / 1000_000;

pub fn config_usart(usart: *volatile Usart, config: UsartConfig) void {
    //

    // const clock_frequency_f: f64 = @as(f64, clock_frequency) / 2.0; // Ok because comptime known
    const pclk: f64 = @as(f64, clock_frequency) / 2.0; // OK: clock_frequency is comptime-known
    const oversampling: f64 = if (config.oversampling_not_over8 == .@"8") 8.0 else 16.0;
    const baud: f64 = @floatFromInt(@backingInt(config.baudrate));

    const divider: f64 = pclk / baud / oversampling;
    // var divider: f64 = clock_frequency_f / @as(f64, @floatFromInt(@backingInt(config.baudrate)));
    const whole: f64 = @floor(divider);
    const divider_fraction: f64 = divider - whole;

    const div: u16 = @intFromFloat(whole);
    const fraction_divisor: u8 = @intFromFloat(oversampling * divider_fraction);

    const temp_brr: UsartBRR = .{ .div_mantissa = @truncate(div), .div_fraction = @truncate(fraction_divisor) };

    // In fixed signed representation
    usart.brr = temp_brr;

    // Writting to CR
    var cr1_temp: UsartCR1 = usart.cr1;
    var cr2_temp: UsartCR2 = usart.cr2;
    var cr3_temp: UsartCR3 = usart.cr3;

    cr2_temp.stop_bits = config.stop_bit;

    if (config.clock_info.clock_enable) {
        cr2_temp.clock_enable = config.clock_info.clock_enable;
        // These 2 are usually 0
        cr2_temp.clock_phase = config.clock_info.clock_phase;
        cr2_temp.clock_polarity = config.clock_info.clock_polarity;
    }

    cr1_temp.usart_enable = true;
    cr1_temp.word_length = config.word_length;
    cr1_temp.oversampling = config.oversampling_not_over8;

    switch (config.parity) {
        UsartParity.none => {
            cr1_temp.parity_control_enable = false;
        },
        UsartParity.odd => {
            cr1_temp.parity_control_enable = true;
            cr1_temp.parity_selection_odd_not_even = true;
            cr1_temp.parity_error_interrupt_enable = true;
            cr3_temp.error_interrupt_enable = true;
        },
        UsartParity.even => {
            cr1_temp.parity_control_enable = true;
            cr1_temp.parity_selection_odd_not_even = false;
            cr1_temp.parity_error_interrupt_enable = true;
            cr3_temp.error_interrupt_enable = true;
        },
    }

    switch (config.mode) {
        UsartMode.reciever => {
            cr1_temp.reciever_enable = true;
            cr1_temp.rxne_interrupt_enable = true;

            cr3_temp.dma_enable_reciever = true;
        },
        UsartMode.transmitter => {
            cr1_temp.transmitter_enable = true;
            // polling is overkill
            // cr1_temp.txe_interrupt_enable= true;

            // No need for interrupt when transmission complete
            // cr1_temp.tcie_interrupt_enable= true;
            cr3_temp.dma_enable_transmitter = true;
        },
        UsartMode.both => {
            cr1_temp.transmitter_enable = true;
            cr1_temp.reciever_enable = true;
            cr1_temp.rxne_interrupt_enable = true;

            cr3_temp.dma_enable_reciever = true;
            cr3_temp.dma_enable_transmitter = true;
        },
    }
    usart.cr1 = cr1_temp;
    usart.cr2 = cr2_temp;
    usart.cr3 = cr3_temp;
}

const sr: *volatile u32 = @ptrFromInt(0x4000_4400);
const dr: *volatile u32 = @ptrFromInt(0x4000_4404);

pub fn write_u8_raw(value: u8) void {
    while (sr.* & (1 << 7) == 0) {} // wait for TXE
    dr.* = value;
}

const max_system_tick_diff: u32 = 100000;
extern fn get_system_short_tick_e() i32;
// The external c version.

pub fn write_u8(usart: *volatile Usart, value: u8) bool {
    //
    const system_tick = get_system_short_tick_e();
    while (!read32(&usart.status).transmit_data_register_empty) {
        // -
        const new_st: i32 = get_system_short_tick_e();
        if (new_st - system_tick >= max_system_tick_diff) {
            // With this check, if the scheduler is called twice while this runs
            // We leave early, something bad happened
            return true;
        }
    }

    const data_write: UsartData = .{ .data = value };

    usart2.data = data_write;
    return false;
}

pub noinline fn write_u8_nocheck(usart: *volatile Usart, value: u8) bool {
    //
    // while (!read32(&usart.status).transmit_data_register_empty) {
    //     // -
    //     asm volatile ("nop");
    // }

    // const data_write: UsartData = .{ .data = value };

    // macros.write32(&usart.data, data_write);
    macros.forceWrite32(&usart.data, value);
    return false;
}

pub fn write(usart: *volatile Usart, str: []const u8) usize {
    const system_tick = get_system_short_tick_e();
    for (0..str.len) |i| {
        const timed_out: bool = write_u8(usart, str[i]);
        if (timed_out or get_system_short_tick_e() - system_tick >= max_system_tick_diff * 512)
        // This writter is very slow.
        // It is completely possible to stall due to writting.
        // And spend many scheduler cycle writting. (Since this is a polling write)
        // Baud rate = 38kHz.
        // Scheduler = 10 Khz
        // 8 bit + start + stop = 10 bit ber byte.
        // 512 char = 512 * 10 message.
        // Tick count = 5120 * 10000/38400 = 1333.3-
        // With 1000 byte consecutive is even worse.
        // Hence I'm starting to see why one would want to use a DMA setup for printing
        // TODO: DMA usart printing
        {
            return @intCast(i);
        }
    }
    return str.len;
}

pub fn usart2_write(str: []const u8) usize {
    return write(usart2, str);
}

const tx_buffer_size = 256;
// Written by application code; consumed by USART2 ISR.
var tx_head: usize = 0;

// Written by USART2 ISR; consumed by application code.
var tx_tail: usize = 0;
var tx_buffer: [tx_buffer_size]u8 = undefined;

pub fn usart2_write_background(str: []const u8) usize {
    var written: usize = 0;

    while (written < str.len) {
        const next_head = (tx_head + 1) % tx_buffer_size;

        // One slot is reserved to distinguish full from empty.
        if (next_head == tx_tail) break;

        tx_buffer[tx_head] = str[written];
        tx_head = next_head;
        written += 1;
    }

    if (written > 0) {
        var cr1: UsartCR1 = read32(&usart2.cr1);
        cr1.txe_interrupt_enable = true;
        write32(&usart2.cr1, cr1);
    }
    return written;
}

fn usart2_tx_isr() void {
    if (tx_tail == tx_head) {
        var cr1: UsartCR1 = read32(&usart2.cr1);
        cr1.txe_interrupt_enable = false;
        write32(&usart2.cr1, cr1);
        return;
    }

    const byte = tx_buffer[tx_tail];
    tx_tail = (tx_tail + 1) % tx_buffer_size;

    // Write byte to USART2's transmit data register.
    const data_write: UsartData = .{ .data = byte };
    macros.write32(&usart2.data, data_write);
}

// export for C, pub for well pub

var level: gpio.GpioValue = .low;
export fn Usart2Handler() void {
    // pub fn Usart2Handler() void {
    const status: UsartStatus = read32(&usart2.status);
    if (status.overrun_error) {
        return;
    }
    if (status.framing_error) {
        return;
    }
    if (status.parity_error) {
        return;
    }
    if (status.transmit_data_register_empty) {
        return usart2_tx_isr();
    }

    if (status.rxne) {
        const data: UsartData = read32(&usart2.data);
        const c: u8 = @intCast(data.data);
        _ = write_u8(usart2, c);

        level = if (level == .low) .high else .low;
        // gpio.gpioWrite(.a, 5, level);

        // Enter is \r
        if (c == '\r') {
            _ = usart2_write("\nPressed enter\n");
        }
    }
}

// ========================================== DMA Usart
var usart2_dma_busy: bool = false;

// DMA has a 16 bit limit

pub inline fn usart2_dma_is_busy() bool {
    return usart2_dma_busy;
}

// The interrupt version

/// Not actually used
const RingBufferError = error{
    Full,
    Empty,
    TransferInProgress,
};

const print_message_capacity = common_variables.print_message_capacity;

const UsartMessage = struct {
    //
    msg: [print_message_capacity]u8 = @splat(0),
    len: u16 = 0,
};

var usart2_DMA_RingQueue: ds.RingQueue(UsartMessage, 16) = .{};
var splitRingQueue: ds.RingQueue(UsartMessage, 8) = .{};

// Queue structure.
// Have a queue element.
// then you can have subqueues.
// Let's say two sub queues.
// Or, you can flatten it.
// Need a ring queue.

pub fn startUsart2DMATransfer(buffer: [*]const u8, count: u16) void {
    if (count > print_message_capacity) {
        // Bad case.
        return;
    }

    const uartDmaConfig: dma.StreamConfig = .{
        .data_transfer_direction = .memory_to_peripheral,
        .circular_mode_enable = false,
        .peripheral_increment = false,
        .memory_increment = true,
        .peripheral_data_size = .bit8,
        .memory_data_size = .bit8,
        .priority = .medium,
        .channel = .ch4,

        .peripheral_address = &usart2.data,
        .memory_address_0 = @constCast(buffer),
        .memory_address_1 = null,
        .count = count,
    };
    usart2_dma_busy = true;
    dma.configure_and_start(.dma1, .s6, uartDmaConfig);
}

var msgWritting: UsartMessage = .{};

pub fn usart2_write_dma(str: []const u8) usize {
    if (str.len <= print_message_capacity) {
        // Must split it
        return usart2_write_dma_short(str);
    }

    const messages = ds.splitTextLength(str, print_message_capacity, 0) catch {
        return 0;
    };

    var total_length: usize = 0;
    for (messages.slices) |short_string| {
        const partial_length = usart2_write_dma_short(short_string);
        total_length += partial_length;
        if (partial_length == 0) {
            break;
        }
    }

    return total_length;
}

/// This assume already small messages that fits
///
fn usart2_write_dma_short(str: []const u8) usize {
    //
    if (str.len > print_message_capacity) {
        @panic("Wrong usage of this function!");
        // return 0;
    }

    // @memcpy(write_buffer[0..str.len], str[0..str.len]);
    // Only start a transfer if it's not currently transmitting
    if (usart2_dma_is_busy()) {
        // Busy, add to queue.
        // If using a ring buffer
        // usart2_DMA_RingQueue;
        // The ring buffer should memcpy to get itself
        usart2_DMA_RingQueue.enqueueSlice(str, print_message_capacity) catch |e| {
            if (e == error.TooLarge) {
                @panic("Sent a message that's too big. This should never happen!");
            }
            const waitIfCantEnqueue = true;
            if (comptime waitIfCantEnqueue) {
                const max_time: f32 = @as(f32, @floatFromInt(print_message_capacity)) * 16.0 * 1.01 / 115200.0;

                wait_timeout.waitUntilOrTimeoutVoid(max_time, usart2DMANotfull) catch {
                    // Timeout, somewhat bad
                    // Alarm
                    return 0;
                };

                usart2_DMA_RingQueue.enqueueSlice(str, print_message_capacity) catch {
                    // Major fuckup.
                    //
                    @panic("Tried to enqueue when it should be empty. This is a race condition" ++
                        "where Interrupts, scheduled tasks, user main. Calls this function without being completely done");
                };
            } else {
                // Alarm, print not gonna happen

            }

            return 0;
        };
    }

    // It wasn't busy
    @memcpy(msgWritting.msg[0..str.len], str);
    startUsart2DMATransfer(&msgWritting.msg, @intCast(str.len));
    return str.len;
}

pub fn usartDMAHandler() void {
    return DMA1_S6_Handler();
}

export fn DMA1_S6_Handler() void {
    const flags: dma.StreamFlags = dma.getFlags(.dma1, .s6);

    // Acknowledge all flags from this interrupt.
    dma.clearFlags(.dma1, .s6, dma.toClearFlags(flags));

    if (flags.transfer_error_interrupt_flag or
        flags.direct_mode_error_interrupt_flag or
        flags.fifo_error_interrupt_flag)
    {
        // Handle DMA error.
        usart2_dma_busy = false;
        return;
    }

    if (!flags.transfer_complete_interrupt_flag) return;

    if (usart2_DMA_RingQueue.isEmpty()) {
        usart2_dma_busy = false;
        return;
    }

    const msg: UsartMessage = usart2_DMA_RingQueue.dequeue() catch {
        @panic("DMA queue race condition");
    };

    msgWritting = msg;
    startUsart2DMATransfer(&msgWritting.msg, msgWritting.len);
}

pub fn usart2DMAWaitEmpty() void {
    while (!usart2_DMA_RingQueue.isEmpty()) {}
}

pub fn usart2DMAReady() void {
    while (usart2_dma_is_busy()) {}
}

pub fn usart2DMAWaitNotFull() void {
    while (!usart2_DMA_RingQueue.isFull()) {}
}

pub fn usart2DMANotfull() bool {
    return !usart2_DMA_RingQueue.isFull();
}

// Transfer complete, actually do something with this.

// For a write command using dma.
// do some buffer cleaning.
// The head and tail, modify it...

// Don't need to disable it. Once it's complete, the enable flag will be cleared
// disable(.dma1, .s5);

// For a message queue, it would put it here.
// There's a queue.
// if the queue is not empty, the writter enqueue his request.
// If it is empty, it config and enables it.
// Now here, the request has finished.
// If the queue is not empty, dequeue it. Configure it and then enable it.

// The dma transfer complete will tell you when usart recieved the final byte in DR.
// But usart will take some time to write it.
// It can send an interrupt when the last bit of that byte (including parity [optional] and stop bits are written)

// ============
// If using ring buffer, we must

// Check if queue is empty
