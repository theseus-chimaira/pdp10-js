#!/usr/bin/env node
"use strict";

// Compile the classic scripts into one lexical scope without duplicating
// the CPU or emulating the browser DOM.
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { parseArgs } = require("node:util");

const blockSize = 1024 * 1024;

function createMachine(options = {}) {
    const mediaDir = path.resolve(options.mediaDir || ".");
    const output = options.output || (() => {});
    const printer = options.printer || (() => {});
    const reportError = options.reportError || (() => {});
    const timers = new Set();
    let closed = false;
    let fatalError = null;

    // Only the terminal panic exception is consumed at host event boundaries.
    function runCallback(fn, ...args) {
        if (closed) return;
        try { return fn(...args); }
        catch (error) { if (error !== fatalError) throw error; }
    }

    function timeout(fn, delay, ...args) {
        if (closed) return;
        const timer = setTimeout(() => {
            timers.delete(timer);
            runCallback(fn, ...args);
        }, delay);
        timers.add(timer);
        return timer;
    }

    function interval(fn, delay) {
        if (closed) return;
        const timer = setInterval(() => runCallback(fn), delay);
        timers.add(timer);
        return timer;
    }

    function stopTimers() {
        closed = true;
        for (const timer of timers) clearTimeout(timer);
        timers.clear();
    }

    const panel = { addressSwitches: 0, dataSwitches: 0, operatingSwitches: 0 };
    const host = {
        console: options.console || console,
        instructionObserver: options.instructionObserver || null,
        setTimeout: timeout,
        setInterval: interval,
        panel,
        updateAddressSwitches: value => { panel.addressSwitches = value; },
        updateDataSwitches: value => { panel.dataSwitches = value; },
        updateOperatingSwitches: (value, mask) => {
            panel.operatingSwitches = (panel.operatingSwitches & ~mask) | (value & mask);
        },
        vt52Put: (unit, ch) => output(String.fromCharCode(ch))
    };
    // Contextified global lookups in the instruction interpreter are much
    // slower than ordinary lexical variables. Compile once per machine in
    // the current realm; only host callbacks and diagnostic exports cross
    // the boundary. The browser scripts themselves remain unchanged.
    const source = ["fpp10.js", "pdp10.js", "io.js", "boot.js"]
        .map(name => fs.readFileSync(path.join(__dirname, name), "utf8"))
        .join("\n");
    const exportsSource = `
        // Optional observation of the original lexical CPU functions.
        // No additional guest accesses, trace buffer or core-source rewrite.
        if (instructionObserver) {
            const originalCycle = executeCycle;
            const originalXCT = XCT;
            const originalEA = getEffectiveAddress;
            const originalRead = getWordByVirtual;
            const originalOperand = readWordForOperand;
            let resolving = false;
            executeCycle = function() {
                instructionObserver.cycleStart(CPU);
                try { originalCycle(); }
                finally { instructionObserver.cycleEnd(CPU); }
            };
            XCT = function(instruction, trapFlag) {
                instructionObserver.instruction(CPU, instruction, trapFlag);
                return originalXCT(instruction, trapFlag);
            };
            getEffectiveAddress = function(instruction) {
                instructionObserver.addressStart(instruction);
                resolving = true;
                try {
                    const address = originalEA(instruction);
                    instructionObserver.addressEnd(address);
                    return address;
                } finally { resolving = false; }
            };
            getWordByVirtual = function(address, accessType) {
                const value = originalRead(address, accessType);
                if (resolving) instructionObserver.indirect(address, value);
                else if (instructionObserver.read) instructionObserver.read(address, value);
                return value;
            };
            readWordForOperand = function(op, ac, address) {
                const value = originalOperand(op, ac, address);
                instructionObserver.operand(value);
                return value;
            };
        }
        return {
            CPU, RP03, tty, pi, apr, pag, mtc, mts, lpt, panel, log,
            main, ttyInput, bootLoad, reboot, resetCPU, XCT, executeCycle, getWordByVirtual,
            panic,
            set panicShutdown(fn) { panicShutdown = fn; },
            mapVirtualToPhysical, readWordByPhysical, writeWordByPhysical,
            extractXHR, getData, diskIO, ioLPT, ioAPR, ioTTY, ioDPC,
            get diskBlockReader() { return diskBlockReader; },
            set diskBlockReader(fn) { diskBlockReader = fn; },
            set diskBlockWriter(fn) { diskBlockWriter = fn; },
            get printerOutput() { return printerOutput; },
            set printerOutput(fn) { printerOutput = fn; }
        };
    `;
    const context = vm.compileFunction(source + exportsSource,
        Object.keys(host), { filename: path.join(__dirname, "node-runtime.js") })
        (...Object.values(host));

    // Read a single SIMH image block. extractXHR() pads a short final block.
    context.diskBlockReader = async (name, block, done) => {
        let file, result;
        try {
            file = await fs.promises.open(writableImages.get(name) || path.join(mediaDir, name), "r");
            const data = Buffer.alloc(blockSize);
            let length = 0;
            while (length < blockSize) {
                const { bytesRead } = await file.read(data, length,
                    blockSize - length, block * blockSize + length);
                if (!bytesRead) break;
                length += bytesRead;
            }
            result = { status: length ? 206 : 416, response: data.subarray(0, length) };
        } catch (error) {
            reportError(error.message);
            result = { status: 500 };
        } finally {
            if (file) {
                try {
                    await file.close();
                } catch (error) {
                    reportError(error.message);
                    result = { status: 500 };
                }
            }
        }
        runCallback(done, result);
    };
    // Opt-in write-through for existing disk images only.
    if (options.writable) {
        context.diskBlockWriter = (name, position, data) => {
            if (closed) return false;
            let fd;
            try {
                if (!/^dpa[0-7]\.dsk$/.test(name)) throw new Error("Not a writable RP03 image");
                if (!writableImages.has(name)) throw new Error("Image is not reserved");
                fd = fs.openSync(writableImages.get(name), "r+");
                if (position + data.length > fs.fstatSync(fd).size)
                    throw new Error("Write outside disk image");
                let written = 0;
                while (written < data.length) {
                    const n = fs.writeSync(fd, data, written, data.length - written, position + written);
                    if (!n) throw new Error("Short disk write");
                    written += n;
                }
                fs.fsyncSync(fd);
                fs.closeSync(fd);
                fd = undefined;
                return true;
            } catch (error) {
                reportError(error.message);
                return false;
            } finally {
                if (fd !== undefined) {
                    try { fs.closeSync(fd); } catch (error) { reportError(error.message); }
                }
            }
        };
    }
    context.printerOutput = printer;

    // Reserve canonical images, including images reached through symlinks.
    const locks = [];
    const writableImages = new Map();
    function releaseLocks() {
        let failure;
        while (locks.length) {
            try { fs.unlinkSync(locks.pop()); }
            catch (error) { if (!failure) failure = error; }
        }
        if (failure) throw failure;
    }
    if (options.writable) {
        try {
            for (let drive = 0; drive < 8; drive++) {
                const name = "dpa" + drive + ".dsk";
                let image;
                try { image = fs.realpathSync(path.join(mediaDir, name)); }
                catch (error) {
                    if (error.code === "ENOENT") continue;
                    throw error;
                }
                const stat = fs.statSync(image);
                if (!stat.isFile() || stat.nlink !== 1)
                    throw new Error("Writable image must be a regular file without hard links: " + image);
                const lock = image + ".pdp10-js-write-lock";
                const fd = fs.openSync(lock, "wx", 0o600);
                locks.push(lock);
                try { fs.writeFileSync(fd, String(process.pid) + "\n"); }
                finally { fs.closeSync(fd); }
                writableImages.set(name, image);
            }
        } catch (error) {
            stopTimers();
            releaseLocks();
            throw error;
        }
    }

    function closeMachine() {
        if (closed) return;
        stopTimers();
        releaseLocks();
    }

    context.panicShutdown = error => {
        fatalError = error;
        try { closeMachine(); }
        finally {
            if (options.onPanic) options.onPanic(error);
            else console.error(error.stack);
        }
    };

    // Preserve type-ahead while the emulated CTY input register is busy.
    let pending = "";
    let inputTimer = false;
    function drainInput() {
        inputTimer = false;
        while (pending.length && context.ttyInput(0, pending.charCodeAt(0))) {
            pending = pending.slice(1);
        }
        if (pending.length && !closed) {
            inputTimer = true;
            timeout(drainInput, 5);
        }
    }

    return {
        context,
        start() { runCallback(context.main); },
        input(text) {
            if (closed) return;
            if (text.charCodeAt(0) === 3) pending = "";
            pending += text;
            if (!inputTimer) runCallback(drainInput);
        },
        close: closeMachine
    };
}

function cli() {
    const { values } = parseArgs({
        options: {
            help: { type: "boolean", short: "h" },
            "media-dir": { type: "string", default: "." },
            printer: { type: "string" },
            writable: { type: "boolean" }
        }
    });
    if (values.help) {
        process.stdout.write(
            "Usage: node node.js [--media-dir DIR] [--printer FILE] [--writable]\n" +
            "RP03 images: dpa0.dsk ... dpa3.dsk; tapes: mta0.tap ... mta2.tap.\n" +
            "Guest disk changes live in memory unless --writable is supplied.\n" +
            "Printer output callback only; guest LPT dispatch is disabled.\n" +
            "Ctrl-] exits; Ctrl-C is sent to the guest on a raw terminal.\n");
        return;
    }

    const printerFd = values.printer === undefined ? null :
        fs.openSync(values.printer, "a");
    const input = process.stdin;
    let machine;
    let stopped = false;
    function stop() {
        if (stopped) return;
        stopped = true;
        if (machine) machine.close();
        if (input.isTTY && input.isRaw) input.setRawMode(false);
        input.pause();
        if (printerFd !== null) fs.closeSync(printerFd);
    }
    process.once("exit", stop);
    process.once("SIGTERM", stop);
    process.once("SIGINT", stop);

    machine = createMachine({
        mediaDir: values["media-dir"],
        writable: values.writable,
        output: text => process.stdout.write(text),
        printer: text => {
            if (printerFd !== null) fs.writeSync(printerFd, text);
            else process.stderr.write(text);
        },
        reportError: message => process.stderr.write("Image I/O: " + message + "\n"),
        onPanic: error => {
            process.stderr.write(error.stack + "\n");
            process.exitCode = 1;
            stop();
        },
        console: { log: (...args) => console.error(...args) }
    });
    if (input.isTTY) input.setRawMode(true);
    input.on("data", data => {
        // Convert LF from redirected input to the guest's RETURN key.
        let text = "";
        for (const byte of data) {
            if (input.isTTY && byte === 29) {
                stop();
                return;
            }
            if (byte < 128) text += String.fromCharCode(byte === 10 && !input.isTTY ? 13 : byte);
        }
        machine.input(text);
    });
    input.resume();
    machine.start();
}

module.exports = { createMachine };
if (require.main === module) {
    try {
        cli();
    } catch (error) {
        console.error(error.message);
        process.exitCode = 1;
    }
}
