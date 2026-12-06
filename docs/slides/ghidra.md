---
title: Minnie16 in Ghidra
sub_title: Teaching a reverse engineering tool to read our CPU
author: Shepard Garrett
---

Where we left off
===

Minnie16 has an assembler, a debugger, devices, a screen and a web page.

<!-- pause -->

Everything so far starts from **source**. You write `pong.asm`, and the tools
help you run it.

<!-- pause -->

Reverse engineering starts from the other end: someone hands you `pong.bin`
and nothing else.

```text
00000000  00 9e 80 ae 00 9d ff ad  00 9c e0 ac 14 91 e0 81
00000010  e1 81 e6 80 e7 80 01 21  78 e0 be 91 01 a1 ac e0
```

<!-- pause -->

**Ghidra** turns bytes like these into listings, functions and C. It just
has to be told what a Minnie16 is.

<!-- end_slide -->

What Ghidra needs
===

A processor module is a folder with no Java in it:

```text
ghidra/Minnie16/
  Module.manifest
  data/languages/
    minnie16.ldefs     the language: name, endianness, size
    minnie16.slaspec   every instruction, and what it does
    minnie16.pspec     the processor: pc, entry point, devices
    minnie16.cspec     the ABI: how functions are called
```

<!-- pause -->

Once Ghidra finds the folder, Minnie16 is in the list:

![image:width:70%](images/ghidra/language.png)

<!-- end_slide -->

SLEIGH: cutting up the word
===

The `.slaspec` is written in **SLEIGH**, Ghidra's language for describing
instruction sets.

First the registers, then where the fields are in a 16-bit word:

```text
define register offset=0x00 size=2 [ r0 r1 r2 ... r15 ];

define token instr(16)
  op     = (12,15)
  rd     = (8,11)
  rs1    = (4,7)
  rs2    = (0,3)
  simm4  = (0,3) signed
  imm8   = (0,7)
  soff8  = (0,7) signed
  soff12 = (0,11) signed
  funct  = (0,3)
;
```

<!-- pause -->

This is the format table from the ISA chapter, written down a second time.

<!-- end_slide -->

SLEIGH: one line per instruction
===

Each **constructor** says how to match an instruction, how to print it, and
what it does:

```text
:ADD RDdst, RS1, RS2 is op=0x0 & RDdst & RS1 & RS2 { RDdst = RS1 + RS2; }
 └─────── display ─┘    └──── match ────────────┘   └── semantics ──┘
```

<!-- pause -->

The semantics compile to **p-code**, Ghidra's own tiny instruction set. Every
analysis, including the decompiler, works on p-code, never on Minnie16.

<!-- pause -->

```text
:SLT  RDdst, RS1, RS2 is op=0x6 & ... { RDdst = zext(RS1 < RS2); }
:LIH  RDdst, imm8     is op=0xA & ... { RDdst = (RDdst & 0x00FF) | (imm8 << 8); }
:SRA  RDdst, RS       is op=0xF & funct=0x3 & ... { RDdst = RDdst s>> RS; }
```

Edge cases like `SLL` by 16 or more come for free: p-code shifts already give 0.

<!-- end_slide -->

The register that isn't
===

`r0` is always zero. If it's a normal register, the decompiler sees a variable
it knows nothing about, and every `MOV`, `JMP` and `ADDI rd, r0, imm` reads an
input nobody set.

<!-- pause -->

So register operands go through a **subtable** that special-cases field 0:

```text
RS1: rs1 is rs1         { export rs1; }
RS1: rs1 is rs1 & rs1=0 { export 0:2; }                  # reads give 0

RDdst: rd is rd         { export rd; }
RDdst: rd is rd & rd=0  { local tmp:2 = 0; export tmp; } # writes vanish
```

<!-- pause -->

SLEIGH picks the **most specific** match, so the `=0` line wins when it
applies. The same rule gives us the assembler's aliases for free:

```text
:ADD  RDdst, RS1, RS2  is op=0x0 & ...                   # ADD r5, r2, r3
:MOV  RDdst, RS1       is op=0x0 & ... & rs2=0           # ADD r2, r3, r0
:NOP                   is op=0x0 & rd=0 & rs1=0 & rs2=0  # ADD r0, r0, r0
```

<!-- end_slide -->

Calls, jumps and returns
===

Ghidra finds functions by following **flow**. Minnie16 has one jump-and-link
instruction doing three jobs, so it gets three constructors:

| Encoding | Meaning | p-code |
|----------|---------|--------|
| `JALR rd, rb` | call through a register | `call [target]` |
| `JALR r0, rb` | jump, link discarded | `goto [target]` |
| `JALR r0, r15` | `RET` | `return [target]` |

<!-- pause -->

`JAL` is always a `call`, and `BEQZ r0` is `JMP`, an unconditional `goto`.

<!-- pause -->

`HALT` leaves the pc where it is, so that's what it says:

```text
:HALT is op=0xF & funct=0x0 { halt(); goto inst_start; }
```

A branch to itself also tells Ghidra that nothing falls through.

<!-- end_slide -->

Devices get names
===

The `.pspec` gives the entry point, and puts names on the I/O page:

```xml
<symbol name="reset"    address="ram:0x0000" entry="true"/>
<symbol name="TTY_OUT"  address="ram:0xFF00" size="1"/>
...
<memory_block name="io" start_address="ram:0xFF00" length="0x100"
              mode="rwv" initialized="false"/>
```

The `v` means **volatile**: the decompiler keeps every access, even ones that
look pointless.

<!-- pause -->

![image:width:90%](images/ghidra/hello.png)

<!-- pause -->

`SB r2, (r13)` became `TTY_OUT = *pcVar1;`. `r13` was loaded with `LIL`/`LIH`,
and Ghidra followed the constant.

<!-- end_slide -->

The part nobody wrote down
===

The decompiler needs to know which registers are **arguments**, which one is
the **result**, and which ones **survive** a call.

<!-- pause -->

Minnie16 never said. So we asked the code we'd already written:

- Every subroutine takes its first argument in `r1`
- `rect` takes five, in `r1`–`r5`, and uses temporaries up to `r9`
- Callers expect `r10`, `r12`, `r13` and `r14` to survive any call
- `score` saves `r15` before it calls anything

<!-- pause -->

| Register | Role | Preserved |
|----------|------|:---------:|
| `r1`–`r5` | arguments, result in `r1` | no |
| `r6`–`r9` | temporaries | no |
| `r10`, `r12`–`r14` | saved | yes |
| `r11` | stack pointer | yes |
| `r15` | return address | no |

<!-- end_slide -->

A stack pointer with no stack
===

The `.cspec` **requires** a stack pointer. Minnie16 has no push, no pop, and
no program that uses a stack.

<!-- pause -->

Choosing one is still a real decision. Ghidra treats anything read through
the stack pointer as a stack variable.

<!-- pause -->

- `r14` is pong's variables. As the stack pointer, every global would turn into
  a stack slot.
- `r11` is the only register no pong subroutine reads as input.

<!-- pause -->

```xml
<stackpointer register="r11" space="ram" growth="negative"/>
<returnaddress> <register name="r15"/> </returnaddress>
<prototype name="__stdcall" extrapop="0" stackshift="0">
```

`JAL` never touches memory, so the stack pointer is the same after a call:
`extrapop` and `stackshift` are 0.

<!-- end_slide -->

Did it work?
===

![image:width:90%](images/ghidra/fib.png)

<!-- pause -->

`fib` takes a pointer in `r1` and a count in `r4`, and that's what came back:
`*param_1 = iVar1`, `param_1 = param_1 + 1` steps a word, and the loop runs on
`param_4`.

Nothing in the binary says "pointer" or "count". The convention plus the
p-code was enough.

<!-- end_slide -->

Pong
===

![](images/ghidra/pong.png)

<!-- end_slide -->

Where the convention breaks
===

Hand-written assembly cheats when the caller knows the callee. The decompiler
doesn't know, so it shows:

<!-- pause -->

- `paddle` returns in `r2`, not `r1`. Ghidra sees a 32-bit result in `r2:r1`
  and shifts it: `iRam8000 = (int)((ulong)uVar2 >> 0x10)`
- `JAL frame` is pong's long jump back to the top of its loop. It looks like a
  call, so `frame` becomes a function that calls itself.
- Word-sized device registers (`KEYS`, `TICKS`) show as `Ramff10` until you
  give them a type.

<!-- pause -->

None of these are bugs in the module. They're places where the program doesn't
follow the convention, and now they're **visible**. All three are written up in
the ISA chapter.

<!-- end_slide -->

Shipping it with Nix
===

The flake builds Ghidra with the module already installed:

```nix
ghidra-minnie16 = pkgs.stdenvNoCC.mkDerivation {
  src = ./ghidra/Minnie16;
  buildPhase = "${pkgs.ghidra}/lib/ghidra/support/sleigh ... minnie16.sla";
  installPhase = "...  version=${pkgs.ghidra.version}  ...";
};
ghidra = pkgs.ghidra.withExtensions (_: [ ghidra-minnie16 ]);
```

<!-- pause -->

Three things that bit us:

1. Ghidra compiles the `.sla` on startup, into its own folder. The nix store
   is read-only, so it's compiled during the build.
2. Ghidra ignores an extension whose `version` isn't its own, so it's filled in
   from the package.
3. `ghidra-bin` has no decompiler for **aarch64 Linux**. The source-built
   `ghidra` does.

<!-- end_slide -->

Try it
===

```bash
nix run .#ghidra
```

<!-- pause -->

1. **File → Import File**, pick a `.bin`
2. Format **Raw Binary**, language **minnie16**
3. Say yes to analysis, then open `reset`

<!-- pause -->

Or with no window at all:

```bash
masm programs/fib.asm fib.bin
ghidra-analyzeHeadless /tmp/proj test -import fib.bin \
  -loader BinaryLoader -processor minnie16:LE:16:default
```

That's how the module was tested: import every example, compare the listing
to the source, read the C.

<!-- end_slide -->

Summary
===

| File | Says |
|------|------|
| `.ldefs` | there is a CPU called minnie16 |
| `.slaspec` | how to read each word, and what it does in p-code |
| `.pspec` | where execution starts, and where the devices are |
| `.cspec` | the calling convention we finally wrote down |
| `flake.nix` | Ghidra, with all of the above already installed |

<!-- pause -->

The ISA chapter got a new section out of it. The binary format didn't change,
and neither did the emulator.

<!-- end_slide -->

The roadmap
===

- [x] Assembler
- [x] Step by step debugger
- [x] MMIO
- [x] Visual display
- [x] Web frontend
- [x] Ghidra processor module

<!-- pause -->

Every item done. A CPU that started as a table of sixteen opcodes now runs in a
terminal, a browser, and a disassembler built by the NSA.
