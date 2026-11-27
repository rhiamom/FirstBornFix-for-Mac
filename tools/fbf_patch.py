"""FirstBornFix v2 patcher for Sims2XP_Exe 1.2.5 (Mac App Store Super Collection).

    python3 -I tools/fbf_patch.py ORIGINAL_Sims2XP_Exe OUTPUT_FILE

Starts from the untouched Aspyr file (sha256 checked) and:
  1. cTSGeneticsManager ctor @0x10163c0be: jmp over the dead timer re-seed
     (the genetics LCG keeps its time()^clock() seed).                [v1 effect]
  2. Cave in the freed ctor bytes @0x10163c0c0: re-seed the genetics LCG
     from time()^clock(), run the displaced call, jump back.
  3. MakeBabyDNA (vtable slot 12) @0x10163d4d9: its first call -> jmp cave.
     => every baby's DNA starts from a fresh clock seed (the Mac equivalent
        of Sims2RPC's re-seed of the genetics RNG; see NOTES.md).
Every replaced byte range is verified against the expected original bytes.
"""
import hashlib
import struct
import sys

BASE = 0x100000000  # __TEXT vmaddr == file offset + BASE for this binary
EXPECT_SHA = "fbaec1385da6993f80047e5b5a53f9a2d3bb37243f37d23f96d73c724513ca48"

SEED = 0x100A241D0         # LCG seed(uint *state, uint seed); -1 => time()^clock()
GETAPP = 0x101481C10       # call displaced from MakeBabyDNA
HOOK = 0x10163D4D9         # MakeBabyDNA: call GETAPP (5 bytes)
RESUME = HOOK + 5
CTOR_SKIP = 0x10163C0BE    # start of dead code in ctor
CTOR_JOIN = 0x10163C0F6    # smart-pointer release, where ctor continues
CAVE = 0x10163C0C0
CAVE_END = CTOR_JOIN       # exclusive


def rel32(src_next, dst):
    return struct.pack("<i", dst - src_next)


def main(src, dst):
    data = bytearray(open(src, "rb").read())
    sha = hashlib.sha256(data).hexdigest()
    if sha != EXPECT_SHA:
        sys.exit("ERROR: input is not the original Sims2XP_Exe 1.2.5 (sha256 %s)" % sha)

    def off(a):
        return a - BASE

    def expect(addr, hexbytes):
        b = bytes.fromhex(hexbytes)
        got = bytes(data[off(addr):off(addr) + len(b)])
        if got != b:
            sys.exit("ERROR: unexpected bytes at %#x: %s (expected %s)" % (addr, got.hex(), b.hex()))

    def put(addr, b):
        data[off(addr):off(addr) + len(b)] = b

    # Original bytes we replace (from Ghidra/xxd on the 1.2.5 file):
    # ctor 0x10163c0be..0x10163c0f5: lea rdi,[rbp-0x30]; mov esi,-1; call;
    #   lea rdi,[rbp-0x18]; call; test rax,rax; jz; lea; call; mov; mov;
    #   call [rcx+0x28]; mov rdi,r14; mov esi,eax; call seed
    expect(0x10163C0D5, "4885c0741c")            # test rax,rax ; jz +0x1c
    expect(0x10163C0E9, "ff5128")                # call [rcx+0x28] (timer)
    expect(0x10163C0F1, "e8" + rel32(0x10163C0F6, SEED).hex())  # call seed
    expect(HOOK, "e8" + rel32(RESUME, GETAPP).hex())            # call GETAPP
    expect(0x10163D4D5, "48897da8")              # mov [rbp-0x58],rdi (rdi = this)

    # 1. ctor: jmp short to CTOR_JOIN
    put(CTOR_SKIP, bytes([0xEB, CTOR_JOIN - (CTOR_SKIP + 2)]))

    # 2. cave
    cave = bytearray()
    cave += bytes.fromhex("488d7f10")            # lea rdi,[rdi+0x10]
    cave += bytes.fromhex("beffffffff")          # mov esi,0xffffffff
    cave += b"\xe8" + rel32(CAVE + len(cave) + 5, SEED)      # call seed
    cave += b"\xe8" + rel32(CAVE + len(cave) + 5, GETAPP)    # call GETAPP (displaced)
    cave += b"\xe9" + rel32(CAVE + len(cave) + 5, RESUME)    # jmp RESUME
    assert CAVE + len(cave) <= CAVE_END
    cave += b"\xcc" * (CAVE_END - CAVE - len(cave))          # int3 padding
    put(CAVE, bytes(cave))

    # 3. hook MakeBabyDNA
    put(HOOK, b"\xe9" + rel32(RESUME, CAVE))

    open(dst, "wb").write(data)
    print("FirstBornFix v2 written to %s" % dst)
    print("  ctor  %#x: %s" % (CTOR_SKIP, bytes(data[off(CTOR_SKIP):off(CTOR_SKIP) + 2]).hex()))
    print("  cave  %#x: %s" % (CAVE, bytes(cave[:24]).hex()))
    print("  hook  %#x: %s" % (HOOK, bytes(data[off(HOOK):off(HOOK) + 5]).hex()))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
