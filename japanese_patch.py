"""Unlock Japanese as a proper Steam language for RE4 UHD (Steam, 2014 port, appid 254700).

Steam already lists Japanese for this game, and the worldwide bio4.exe still contains the
Japanese text table (BIO4/text/JAPANESE_WIN32.dct), Japanese fonts and the code that uses them
(internal language id 0). Capcom just never mapped Steam's "japanese" to it, so the game falls
back to another language. This patch:

  1. adds a "japanese" check to the function that reads Steam's game language
     (returns the unused Steam-language slot 2, the one Capcom left out);
  2. maps slot 2 to the game's internal Japanese id in both places that set the language.

Every other language, English included, behaves exactly as stock. Japanese behaves like the
other non-English languages (e.g. the Subtitles option is available).

All new code is position-independent and avoids relocated bytes, because bio4.exe is loaded
at a random address (ASLR).

Usage (game must be closed):
    python japanese_patch.py            apply
    python japanese_patch.py --revert   restore stock behaviour
Then in Steam: Resident Evil 4 > Properties > General > Language > Japanese.

A Steam update or "Verify integrity of game files" restores the stock exe; just re-run this.
An optional path argument patches a different copy of bio4.exe.
"""
import sys, os, shutil, struct

def v2o(va):  # .text virtual address -> file offset
    return va - 0x401000 + 0x400

def rel8(src_next, dst):
    return struct.pack("<b", dst - src_next)

# --- 1. Steam language function ---------------------------------------------------------
TAIL = 0x6AA605          # stock: 85 c0 | b0 08 | 74 02  (test eax,eax / mov al,8 / je ret)
CAVE1 = 0x6AA610         # int3 padding (113 bytes)
IAT_STEAMAPPS = 0x1710DC0
c = bytearray()
c += bytes.fromhex("85c0 7504 b008 5b c3")              # schinese matched -> 8
c += bytes.fromhex("e800000000")                       # call $+5
HERE = CAVE1 + len(c)                                   # = return address pushed by the call
c += bytes.fromhex("5b")                                # pop ebx  (ebx = HERE)
c += bytes.fromhex("ff93") + struct.pack("<i", IAT_STEAMAPPS - HERE)  # call [ebx+d] SteamApps()
c += bytes.fromhex("8b10 8bc8 8b4210 ffd0")             # ->GetCurrentGameLanguage()
lea_at = len(c) + 2
c += bytes.fromhex("8d8b 00000000")                     # lea ecx, [ebx + "japanese"]
c += bytes.fromhex("8a10 3a11 750a 40 41 84d2 75f4")    # strcmp loop
c += bytes.fromhex("b002 5b c3")                        # match    -> 2 (Japanese slot)
c += bytes.fromhex("b007 5b c3")                        # no match -> 7 (stock default)
c[lea_at:lea_at + 4] = struct.pack("<i", CAVE1 + len(c) - HERE)
c += b"japanese\x00"
CAVE1_CODE = bytes(c)
TAIL_CODE = bytes.fromhex("e9") + struct.pack("<i", CAVE1 - (TAIL + 5)) + bytes.fromhex("90")

# --- 2. Steam slot 2 -> internal language byte 0 (Japanese) -----------------------------
#   a) 0x9638AD switch: case 2 writes 0 instead of 2
#   b) 0x975DB0 converter: case 2 returns 0 (jump-table entry -> tiny stub; the loader
#      relocates that table entry, which keeps it correct)
#   c) 0x652200 re-apply: its fallback writes 2; write 0 when the converted value was 0
CAVE2 = 0x975E08         # int3 padding (24 bytes)
CAVE3 = 0x6522A4         # int3 padding (44 bytes)
DEF3 = 0x65226C          # stock "mov byte [ecx+8],2", right after the relocated mov ecx,[...]
c3 = bytearray(bytes.fromhex("c6410802 83f8fe 7504 c6410800"))  # 2, or 0 if eax == 0-2
c3 += bytes.fromhex("eb") + rel8(CAVE3 + len(c3) + 2, 0x652270)
CAVE3_CODE = bytes(c3)
DEF3_CODE = bytes.fromhex("eb") + rel8(DEF3 + 2, CAVE3) + bytes.fromhex("9090")

SITES = [  # (VA, stock hex, patched bytes)
    (TAIL, "85c0b0087402", TAIL_CODE),
    (CAVE1, "cc" * len(CAVE1_CODE), CAVE1_CODE),
    (0x9638C8, "c6410802", bytes.fromhex("c6410800")),
    (0x975DEC, struct.pack("<I", 0x975DE2).hex(), struct.pack("<I", CAVE2)),
    (CAVE2, "cccccc", bytes.fromhex("32c0c3")),             # xor al,al / ret
    (DEF3, "c6410802", DEF3_CODE),
    (CAVE3, "cc" * len(CAVE3_CODE), CAVE3_CODE),
]
# Sites earlier versions of this patch changed; they must be stock.
STOCK_ONLY = [
    (0x9638D4, "c6420802"),
    (0x652266, "8b0d406fc000"),
    (0x7457F3, "6a00"),
    (0x74620A, "3c010f95c2"),
]

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    revert = "--revert" in sys.argv
    exe = args[0] if args else os.path.join(os.path.dirname(os.path.abspath(__file__)), "Bin32", "bio4.exe")
    data = bytearray(open(exe, "rb").read())
    restore_hint = ("Restore Bin32\\bio4.exe.original_backup over bio4.exe (or verify files "
                    "in Steam) and re-run. Nothing changed.")
    for va, stock_hex in STOCK_ONLY:
        o = v2o(va)
        if data[o:o + len(stock_hex) // 2].hex() != stock_hex:
            sys.exit(f"Bytes at {va:#x} are from an older version of this patch. " + restore_hint)
    todo = []
    for va, stock_hex, patched in SITES:
        stock = bytes.fromhex(stock_hex)
        assert len(stock) == len(patched), hex(va)
        o = v2o(va)
        cur = bytes(data[o:o + len(stock)])
        want = stock if revert else patched
        if cur == want:
            continue
        if cur not in (stock, patched):
            sys.exit(f"Unexpected bytes {cur.hex()} at {va:#x}. " + restore_hint)
        todo.append((o, want))
    if not todo:
        print("Already " + ("stock." if revert else "patched."))
        return
    for o, b in todo:
        data[o:o + len(b)] = b
    backup = exe + ".original_backup"
    if not revert and not os.path.exists(backup):
        shutil.copy2(exe, backup)
    open(exe, "wb").write(data)
    print(("Reverted to stock." if revert else "Patched: Steam's Japanese language option now works.")
          + f" ({len(todo)} site(s) changed)")

if __name__ == "__main__":
    main()
