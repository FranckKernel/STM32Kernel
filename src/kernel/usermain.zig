const std = @import("std");
const builtin = @import("builtin");
const std_options = @import("std_options"); // My own thing
const usart = @import("usart");

const macros = @import("macros");
const gpio = @import("gpio");
const stdio = @import("stdio");
const dma = @import("dma");

const print = stdio.print;
const vprint = stdio.vprintp;
const vprintb = stdio.vprintb;

pub extern fn get_time_s() f32;
pub extern fn get_time_ms() f32;

fn waitSeconds(waitTimeSeconds: f32) void {
    const startTime: f32 = get_time_s();

    while (true) {
        const nowTime: f32 = get_time_s();
        const deltaTime = nowTime - startTime;
        if (deltaTime > waitTimeSeconds) {
            return;
        }
    }
}

pub const panic = std.debug.FullPanic(std_options.kernel_panic_handler);

const input_pin: u32 = 12;
// const input_letter :

extern fn wait_seconds_noop(seconds: f32) void;

export fn zig_main() noreturn {
    // setup

    vprint("\n\n===Welcome to zig ====\n\n", .{});
    const usart1_config: usart.UsartConfig = .{ .baudrate = .baudrate_115200 };
    usart.config_usart(usart.usart1, usart1_config); // This does not work!

    _ = usart.usart2_write("Writting in the foreground!\n");
    _ = usart.usart2_write_background("Writting in the background!\n");
    dma.activateModuleDMA(); // No activation. Just for lsp. (Force no linktime optimisation exclusion)

    stdio.print_example();
    _ = usart.usart2_write_dma("Hello\n");

    stdio.test_io_writter();

    // comptime for (0..8) |i| {
    //     // @compileLog("Index:", i);
    // };
    inline for (0..8) |i| {
        _ = stdio.printb("The letter is .{}\n", .{i}) catch {};
    }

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
