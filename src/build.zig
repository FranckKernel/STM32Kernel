// build.zig
const std = @import("std");
const builtin = @import("builtin");

fn run_tests(b: *std.Build, gpio_path: []const u8, build_options: *std.Build.Step.Options) void {
    const gpio_test_module = b.createModule(.{
        .root_source_file = b.path(gpio_path),
        .target = b.graph.host,
        .optimize = .Debug,
    });

    const macros_test_module = b.createModule(.{
        .root_source_file = b.path("common/macros.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });

    macros_test_module.addOptions("build_options", build_options);
    gpio_test_module.addImport("macros", macros_test_module);

    const gpio_tests = b.addTest(.{
        .root_module = gpio_test_module,
    });

    const macros_tests = b.addTest(.{
        .root_module = macros_test_module,
    });

    const run_gpio_tests = b.addRunArtifact(gpio_tests);
    const run_macros_tests = b.addRunArtifact(macros_tests);

    const test_step = b.step("test", "Run GPIO unit tests");

    test_step.dependOn(&run_gpio_tests.step);
    test_step.dependOn(&run_macros_tests.step);
}

inline fn checkAligned(addr: anytype, comptime bytes: usize) void {
    // Only Debug (swap the condition to include ReleaseSafe if you want it there)
    if (comptime builtin.mode == .Debug) {
        if (@intFromPtr(addr) % bytes != 0) {
            @panic("misaligned peripheral access");
        }
    }
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{
        .default_target = .{
            .cpu_arch = .thumb,
            .os_tag = .freestanding,
            .abi = .eabihf,
            .cpu_model = .{ .explicit = &std.Target.arm.cpu.cortex_m4 },
            .cpu_features_add = std.Target.arm.featureSet(&.{.vfp4d16sp}),
        },
    });

    const optimize = b.standardOptimizeOption(.{
        .preferred_optimize_mode = .Debug,
    });
    // Build options

    const checkVolatility: bool = false;

    const build_options: *std.Build.Step.Options = b.addOptions();
    build_options.addOption(bool, "checkVolatility", checkVolatility);

    // ======================= Specific modules

    const std_options_module = b.createModule(.{
        .root_source_file = b.path("kernel/std_options.zig"),
        .target = target,
        .optimize = optimize,
    });
    const macros_module = b.createModule(.{
        .root_source_file = b.path("common/macros.zig"),
        .target = target,
        .optimize = optimize,
    });
    const wait_timeout_module = b.createModule(.{
        .root_source_file = b.path("timers/wait_timeout.zig"),
        .target = target,
        .optimize = optimize,
    });
    const common_variables_modules = b.createModule(.{
        .root_source_file = b.path("./common/common_variables.zig"),
        .target = target,
        .optimize = optimize,
    });
    const data_structures_modules = b.createModule(.{
        .root_source_file = b.path("common/data_structures.zig"),
        .target = target,
        .optimize = optimize,
    });

    const support_array_in_packed_struct: bool = false;
    const gpio_path = if (support_array_in_packed_struct) "gpio/gpio.zig" else "gpio/gpio_c.zig";
    const gpio_module = b.createModule(.{
        .root_source_file = b.path(gpio_path),
        .target = target,
        .optimize = optimize,
    });

    const usart_module = b.createModule(.{
        .root_source_file = b.path("communication/usart/usart.zig"),
        .target = target,
        .optimize = optimize,
    });

    const usart_dma_module = b.createModule(.{
        .root_source_file = b.path("communication/usart/usart_dma.zig"),
        .target = target,
        .optimize = optimize,
    });

    const stdio_module = b.createModule(.{
        .root_source_file = b.path("stdio/stdio.zig"),
        .target = target,
        .optimize = optimize,
    });

    const dma_module = b.createModule(.{
        .root_source_file = b.path("dma/dma.zig"),
        .target = target,
        .optimize = optimize,
    });

    // ======================= The The full thing

    const main_module = b.createModule(.{
        .root_source_file = b.path("kernel/usermain.zig"), // Source file
        .target = target,
        .optimize = optimize,
        .omit_frame_pointer = false,
        .strip = false,
    });

    // ============================= Attaching the build options

    macros_module.addOptions("build_options", build_options);

    // =========================== Starting the build

    // might be a cool feature (error tracing)
    // entire_kernel_module.error_tracing = true;

    // Create the kernel library (static archive)
    const kernel_lib = b.addLibrary(.{
        .name = "kernel",
        .root_module = main_module,
        .linkage = .static,
    });

    // Add the modules
    main_module.addImport("gpio", gpio_module);
    main_module.addImport("stdio", stdio_module);
    main_module.addImport("std_options", std_options_module);
    main_module.addImport("macros", macros_module);
    main_module.addImport("usart", usart_module);
    main_module.addImport("usart_dma", usart_dma_module);
    main_module.addImport("dma", dma_module);
    main_module.addImport("wait_timeout", wait_timeout_module);

    std_options_module.addImport("stdio", stdio_module);

    macros_module.addImport("std_options", std_options_module);

    usart_module.addImport("macros", macros_module);
    usart_module.addImport("wait_timeout", wait_timeout_module);
    usart_module.addImport("dma", dma_module);
    usart_module.addImport("gpio", gpio_module);
    usart_module.addImport("data_structures", data_structures_modules);
    usart_module.addImport("common_variables", common_variables_modules);

    stdio_module.addImport("wait_timeout", wait_timeout_module);
    stdio_module.addImport("usart", usart_module);
    stdio_module.addImport("usart_dma", usart_dma_module);
    stdio_module.addImport("common_variables", common_variables_modules);

    data_structures_modules.addImport("common_variables", common_variables_modules);
    data_structures_modules.addImport("usart", usart_module);
    // data_structures_modules.addImport("stdio", stdio_module);

    usart_dma_module.addImport("usart", usart_module);
    usart_dma_module.addImport("gpio", gpio_module);
    // usart_dma_module.addImport("stdio", stdio_module);
    usart_dma_module.addImport("macros", macros_module);
    usart_dma_module.addImport("wait_timeout", wait_timeout_module);
    usart_dma_module.addImport("dma", dma_module);
    usart_dma_module.addImport("gpio", gpio_module);
    usart_dma_module.addImport("data_structures", data_structures_modules);
    usart_dma_module.addImport("common_variables", common_variables_modules);

    gpio_module.addImport("macros", macros_module);

    dma_module.addImport("macros", macros_module);
    if (false) {
        dma_module.addImport("stdio", stdio_module);
    }
    // If I use stdio for testing dma...Circular dependancy

    // kernel_lib.root_module.red_zone = false;
    kernel_lib.root_module.link_libc = false;
    kernel_lib.root_module.link_libcpp = false;
    // kernel_lib.root_module.sanitize_c = .off; //

    // kernel_lib.root_module.unwind_tables = .sync;
    kernel_lib.root_module.unwind_tables = .none;
    // kernel_lib.omit_frame_pointer = false; // on the module (the commented line in your build.zig)
    // kernel_lib.link_eh_frame_hdr = false;
    // kernel_lib.root_module.

    kernel_lib.bundle_compiler_rt = true;

    // Add include directories (For C/Cpp headers only)
    // kernel_lib.root_module.addIncludePath(b.path("../ProtectedMode/LongModePrep/"));

    // Add single C file (Not needed)
    const add_c_file: bool = false;
    if (add_c_file) {
        kernel_lib.root_module.addCSourceFile(.{
            .file = b.path("kernel64/com1.c"),
            .flags = &.{
                "-std=gnu23",
                "-ffreestanding",
                "-mcmodel=kernel",
                "-mno-red-zone",
                "-fno-stack-protector",
            },
        });
    }

    // Optional: Add assembly files

    // ======================= Create a test runner step

    // b.addSystemCommand();

    // ======================= Test steps for the user
    const check = b.step("check", "Compile for the language server");
    check.dependOn(&kernel_lib.step);

    run_tests(b, gpio_path, build_options);

    // Set output directory to match your bash script
    const build_dir_path_str = "../../build64";
    const build_dir = b.path(build_dir_path_str);
    _ = build_dir;
    // kernel_lib.setOutputDir(b.pathFromRoot(build_dir_path_str));

    // Install the library to the build directory
    b.installArtifact(kernel_lib);
}
