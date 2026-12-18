const macros = @import("macros");
const dma = @import("dma");
const ds = @import("data_structures");
const wait_timeout = @import("wait_timeout");

const common_variables = @import("common_variables");

const gpio = @import("gpio");

const usart = @import("usart");
const usart1 = usart.usart1;
const usart2 = usart.usart2;
const usart6 = usart.usart6;

// const stdio = @import("stdio");
// ========================================== DMA Usart
var usart2_dma_busy: bool = false;

// DMA has a 16 bit limit

pub inline fn usart2_dma_is_busy() bool {
    // return true;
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

pub const UsartMessage = struct {
    //
    msg: [print_message_capacity]u8 = @splat(0),
    len: u16 = 0,
};

pub var usart2_DMA_RingQueue: ds.RingQueue(UsartMessage, 16) = .{};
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

    const use_usart2: bool = true;
    const use_usart6: bool = false;

    if (comptime use_usart6 and use_usart2 == true) {
        @compileError("One or the other\n");
    }

    const uartDmaConfig: dma.StreamConfig = .{
        .data_transfer_direction = .memory_to_peripheral,
        .circular_mode_enable = false,
        .peripheral_increment = false,
        .memory_increment = true,
        .peripheral_data_size = .bit8,
        .memory_data_size = .bit8,
        .priority = .medium,
        .channel = .ch4, // Good one for printing
        // .channel = .ch5, // muted one: usart6

        .peripheral_address = &usart2.data, // Good one for printing
        // .peripheral_address = &usart6.data, // Muted one
        .memory_address_0 = @constCast(buffer),
        .memory_address_1 = null,
        .count = count,
    };
    usart2_dma_busy = true;

    if (use_usart2) {
        dma.configure_and_start(.dma1, .s6, uartDmaConfig);
    } else if (use_usart6) {
        dma.configure_and_start(.dma2, .s6, uartDmaConfig);
    }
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

                // gpio.gpioWrite(.a, 5, .high);
                // while (true) {}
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
                // gpio.gpioWrite(.a, 5, .high);
            }

            return 0;
        };
        // When it successfuly enqueue
        return str.len;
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

        // It seems that fifo error always happen idk

        // gpio.gpioWrite(.a, 5, .high);
        // usart2_dma_busy = false;
        // return;
    }

    if (!flags.transfer_complete_interrupt_flag) return;

    if (usart2_DMA_RingQueue.isEmpty()) {
        usart2_dma_busy = false;
        return;
    }

    const msg: UsartMessage = usart2_DMA_RingQueue.dequeue() catch {
        @panic("DMA queue race condition");
    };
    // _ = stdio.vprintp("Dequeued message: {s}\n", .{msg.msg});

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

export fn DMA2_S6_Handler() void {
    const flags: dma.StreamFlags = dma.getFlags(.dma2, .s6);
    // _ = stdio.vprintp("Finished a transfer\n", .{});

    // Acknowledge all flags from this interrupt.
    dma.clearFlags(.dma2, .s6, dma.toClearFlags(flags));

    if (flags.transfer_error_interrupt_flag or
        flags.direct_mode_error_interrupt_flag or
        flags.fifo_error_interrupt_flag)
    {
        // Handle DMA error.
        // _ = stdio.vprintp("DMA Error \n", .{});
        // _ = stdio.vprintp(
        //     "transfer error: {}, Direct mode error: {}, fifo error: {}\n",
        //     .{ flags.transfer_error_interrupt_flag, flags.direct_mode_error_interrupt_flag, flags.fifo_error_interrupt_flag },
        // );
        // usart2_dma_busy = false;
        // return;

    }

    if (!flags.transfer_complete_interrupt_flag) return;

    if (usart2_DMA_RingQueue.isEmpty()) {
        // _ = stdio.vprintp("Queue is now empty. \n", .{});
        usart2_dma_busy = false;
        return;
    }

    const msg: UsartMessage = usart2_DMA_RingQueue.dequeue() catch {
        @panic("DMA queue race condition");
    };
    // _ = stdio.vprintp("Dequeued message: {s}\n", .{msg.msg});

    msgWritting = msg;
    startUsart2DMATransfer(&msgWritting.msg, msgWritting.len);
}
