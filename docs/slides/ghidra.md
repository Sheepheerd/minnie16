---
title: Minnie16 in Ghidra
sub_title: Teaching a reverse engineering tool to read our CPU
author: Shepard Garrett
---

Where we left off
===

Minnie16 has an assembler, a debugger, a screen, and a web page you can play
Pong on.

<!-- pause -->

All of that starts from source code. You write `pong.asm` and the tools help
you run it.

<!-- pause -->

This time we start from the other end. Say all you have is `pong.bin`:

```text
00000000  00 9e 80 ae 00 9d ff ad  00 9c e0 ac 14 91 e0 81
00000010  e1 81 e6 80 e7 80 01 21  78 e0 be 91 01 a1 ac e0
```

What does it do?

<!-- end_slide -->

What is Ghidra?
===

Ghidra is a reverse engineering tool. You give it a program with no source
code, and it helps you figure out what the program does.

<!-- pause -->

- It was built at the NSA and released as open source in 2019
- It's free, and it's written in Java
- It already understands x86, ARM, MIPS, the 6502 and a few dozen more

<!-- pause -->

People use it to look at malware, old game ROMs, firmware pulled off routers,
and anything else that only exists as a binary.

<!-- end_slide -->

How Ghidra reads a program
===

```text
  bytes  ──▶  instruction  ──▶  p-code          ──▶  C
  d6 f2       SB r2, (r13)      *:1 r13 = r2:1       TTY_OUT = c;
```

<!-- pause -->

The important step is in the middle. Ghidra translates every CPU into the same
small internal language, called **p-code**. The decompiler only reads p-code.

<!-- pause -->

So if we can describe Minnie16 in p-code, we get the disassembler, the
decompiler, cross references and graphs without writing any of them
ourselves.

<!-- end_slide -->

What we had to write
===

A new CPU in Ghidra is a folder with four text files:

| File | What it says |
|------|--------------|
| `minnie16.ldefs` | there's a CPU called minnie16, 16-bit, little endian |
| `minnie16.slaspec` | every instruction, and what it does |
| `minnie16.pspec` | where execution starts, and where the devices are |
| `minnie16.cspec` | how functions pass arguments |

<!-- pause -->

Once Ghidra finds the folder, Minnie16 shows up next to the real CPUs:

![image:width:70%](images/ghidra/language.png)

<!-- end_slide -->

Describing the instructions
===

The `.slaspec` uses a language called SLEIGH. Each instruction is one line
that says how to recognize it, how to print it, and what it does:

```text
:ADD RDdst, RS1, RS2 is op=0x0 & RDdst & RS1 & RS2 { RDdst = RS1 + RS2; }
:SLT RDdst, RS1, RS2 is op=0x6 & RDdst & RS1 & RS2 { RDdst = zext(RS1 < RS2); }
```

<!-- pause -->

Most of the ISA went in like that, almost straight from the table in the
docs. Two spots needed more care:

- `r0` has to read as 0, or the decompiler treats it like a real variable
- `JALR` is a call, a plain jump, or a return depending on its registers, and
  Ghidra needs to know which one to find functions

<!-- end_slide -->

Giving the devices names
===

The `.pspec` marks the I/O page and names each register in it. Now the
decompiler can say what a store actually does:

![image:width:90%](images/ghidra/hello.png)

<!-- pause -->

`SB r2, (r13)` turned into `TTY_OUT = *pcVar1;`. Ghidra worked out what was in
`r13` from the `LIL`/`LIH` pair at the top.

<!-- end_slide -->

A calling convention, finally
===

To turn a function into C, Ghidra needs to know which registers hold the
arguments and which ones a call is allowed to change.


| Register | Used for | Kept across calls |
|----------|----------|:-----------------:|
| `r1`–`r5` | arguments, result in `r1` | no |
| `r6`–`r9` | scratch | no |
| `r10`, `r12`–`r14` | saved | yes |
| `r11` | stack pointer | yes |
| `r15` | return address | no |


<!-- end_slide -->

Did it work?
===

![image:width:90%](images/ghidra/fib.png)

<!-- pause -->

That's `fib`. The binary never says "pointer" or "count", but Ghidra figured
out `param_1` steps through memory and `param_4` counts down.

<!-- end_slide -->

Pong
===

![](images/ghidra/pong.png)

<!-- end_slide -->


Running it
===

The flake builds Ghidra with Minnie16 already installed:

```bash
nix run .#ghidra
```

<!-- pause -->

Then:

1. **File → Import File** and pick a `.bin`
2. Choose **Raw Binary** and the **minnie16** language
3. Let it analyze, and open `reset`

<!-- end_slide -->

Looking back
===


| Thing | Thing does |
|------|---------------|
| Architecture | a 16-bit CPU where every instruction fits in one word |
| Assembler | a Python script that turns text into those words |
| Simulator | an emulator in C, with a step-by-step debugger |
| MMIO | text in and out, a 64×48 screen, and Pong |
| Web | the same emulator in a browser, one link away |
| Ghidra | a real reverse engineering tool that can read it all back |


<!-- end_slide -->

What I'd take away
===

<!-- pause -->

The 16-bit instruction word decided almost everything. Most of the design
was working around how little fits in it.

<!-- pause -->

Keeping the CPU code separate paid off. The emulator core went from the
terminal to the browser without changing, and Ghidra read binaries that came
straight out of our assembler.

<!-- pause -->

Every new tool looked at the CPU from a different side, providing new angles to explore.
<!-- pause -->

- [x] Assembler
- [x] Step by step debugger
- [x] MMIO
- [x] Visual display
- [x] Web frontend
- [x] Ghidra processor module

Thanks!
