const std = @import("std");
const builtin = @import("builtin");
const std_options = @import("std_options"); // My own thing

const wait_timeout = @import("wait_timeout");
const usart = @import("usart");
const usart_dma = @import("usart_dma");
const macros = @import("macros");
const gpio = @import("gpio");
const stdio = @import("stdio");
const dma = @import("dma");

const print = stdio.print;
const vprint = stdio.vprintp;
const vprintb = stdio.vprintb;

const waitSeconds = wait_timeout.waitSeconds;

pub const panic = std.debug.FullPanic(std_options.kernel_panic_handler);

const input_pin: u32 = 12;
// const input_letter :

export fn zig_main() noreturn {
    // setup

    const zigUsartConfig = false;
    if (zigUsartConfig) {
        const usart2_config: usart.UsartConfig = .{ .baudrate = .baudrate_115200 };
        usart.config_usart(usart.usart2, usart2_config);
    }

    const usart1_config: usart.UsartConfig = .{ .baudrate = .baudrate_2400 };
    usart.config_usart(usart.usart1, usart1_config);

    // vprint("\n\n===Welcome to zig ====\n\n", .{});

    // _ = usart.usart2_write("Writting in the foreground!\n");
    // _ = usart.usart2_write_background("Writting in the background!\n");
    // dma.activateModuleDMA(); // No activation. Just for lsp. (Force no linktime optimisation exclusion)
    //
    // stdio.print_example();
    // _ = usart.usart2_write_dma("Hello From DMA!\n");
    //
    // _ = usart.usart2_write_dma("Hello From DMA (2)!\n");

    // stdio.vprintd(
    //     \\=== Zig Writer Test ===
    //     \\Decimal: {d}
    //     \\Hex:     0x{x}
    //     \\Binary:  {b}
    //     \\Padded:  {d:0>8}
    //     \\String:  {s}
    //     \\Char:    {c}
    //     \\Float:   {d:.2}
    //     \\Repeated: {s}
    //     \\=======================
    //     \\
    // , .{ 123456, 0xDEADBEEF, 0b101101, 42, "Hello STM32", 'Z', 3.14159, "UART" });

    // stdio.vprintp("\n\n\n", .{});
    // waitSeconds(1);
    // stdio.dma_writer.print("Quick call: {c}\n", .{'z'}) catch {};
    // stdio.dma_writer.flush() catch {};
    // stdio.test_io_writer();

    // stdio.vprintp("\n\n\n", .{});

    // waitSeconds(1);
    // usart.usart2DMAWaitEmpty();

    // comptime for (0..8) |i| {
    //     // @compileLog("Index:", i);
    // };
    const a = usart_dma.usart2_DMA_RingQueue;
    var x: [8]usize = @splat(0);
    for (0..8) |i| {
        const letter: u8 = 'A' + @as(u8, @intCast(i % 26));
        const msg: [512]u8 = @splat(letter);
        x[i] = usart_dma.usart2_write_dma(&msg); // waitSeconds(0.1);

        stdio.vprintp("\ni = {}, Count = {}, Tail idx: {} Head idx = {}\n", .{ i, a.count, a.head_idx, a.tail_idx });
        for (0..i + 1) |j| {
            stdio.vprintp("     j = {}, message = '{any}'\n", .{ j, a.buffer[i].msg[0..10] });
        }
        stdio.vprintp("\n\n\n", .{});
    }

    // waitSeconds(1);

    for (0..8) |i| {
        stdio.vprintp("i = {}, qty = {}\n", .{ i, x[i] });
    }

    stdio.vprintp("\nCount = {}, Tail idx: {} Head idx = {}\n", .{ a.count, a.head_idx, a.tail_idx });

    if (true) {
        // @panic("Panic works\n");
    }
    // _ = macros.forceWrite32(usart.usart2.data, 0);
    // _ = usart.write_u8(usart.usart2, 0);

    gpio.gpioPortModeSetup(.b, 10, .alternate_function);
    gpio.gpioOutputTypeSetup(.b, 10, .open_drain); // Must be configured as open_drain, with external resistor pulling it up
    gpio.gpioAlternateFunctionSetup(.b, 10, .AF4); // I²C_2 SCL

    gpio.gpioPortModeSetup(.b, 11, .alternate_function);
    gpio.gpioOutputTypeSetup(.b, 11, .open_drain); // Must be configured as open_drain, with external resistor pulling it up
    gpio.gpioAlternateFunctionSetup(.b, 11, .AF4); // I²C_2 SDA

    // var blueLedState: bool = true;
    stdio.dma_writer.flush() catch {};

    stdio.vprintp("Ok, entering while loop\n", .{});
    while (true) {
        // main loop
        // _ = stdio.write("How are you?");

        // gpio.gpioWrite(.a, 5, @fromBackingInt(@intFromBool(blueLedState)));
        // blueLedState = !blueLedState;
        // waitSeconds(1.0 / 2.0);

        const INPUT_LETTER: gpio.GpioPortLetter = .b;
        const INPUT_PIN = 12;

        const button = gpio.gpioRead(INPUT_LETTER, INPUT_PIN).opposite();
        gpio.gpioWrite(.a, 5, button);
    }
}
