#!/usr/bin/env python3
"""
Automated Verification Suite for GoHam! (World of Warcraft: Forever, Interface 16001)
Checks:
  1. TOC Integrity & AddonCompartment global exports
  2. TGA Binary Header Audit (uncompressed RGBA 32-bit, power-of-two) & Media path resolution
  3. Lua 5.1 Lexical & Structural Validator (delimiters, block keywords, local counts, forbidden 5.2+/5.3 tokens)
  4. WoW Forever 1.60.1 Safety Audit (no CLEU, BackdropTemplate check, SafeSetKeyboardPropagate, cross-module ns.* calls)
"""

import os
import re
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON_DIR = os.path.join(ROOT, "GoHam")
TOC_PATH = os.path.join(ADDON_DIR, "GoHam.toc")

errors = []
warnings = []


def err(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


def check_toc():
    if not os.path.isfile(TOC_PATH):
        err("Missing GoHam.toc")
        return []

    with open(TOC_PATH, "r", encoding="utf-8") as f:
        lines = [line.rstrip("\r\n") for line in f]

    has_interface = False
    compartment_funcs = []
    toc_files = []

    for line in lines:
        s = line.strip()
        if not s:
            continue
        if s.startswith("##"):
            if s.startswith("## Interface:"):
                val = s.split(":", 1)[1].strip()
                if "16001" not in val:
                    err(f"TOC Interface is '{val}', expected 16001")
                has_interface = True
            elif s.startswith("## AddonCompartmentFunc"):
                fn = s.split(":", 1)[1].strip()
                if fn:
                    compartment_funcs.append(fn)
            continue
        if s.startswith("#"):
            continue
        norm = s.replace("\\", os.sep)
        full = os.path.join(ADDON_DIR, norm)
        if not os.path.isfile(full):
            err(f"TOC references missing file: {s}")
        else:
            toc_files.append((s, full))

    if not has_interface:
        err("TOC missing ## Interface: 16001")

    disk_lua = set()
    for dirpath, _, filenames in os.walk(ADDON_DIR):
        for fn in filenames:
            if fn.lower().endswith(".lua"):
                rel = os.path.relpath(os.path.join(dirpath, fn), ADDON_DIR).replace(os.sep, "\\")
                disk_lua.add(rel)

    toc_lua_set = {rel.replace("/", "\\") for rel, _ in toc_files if rel.lower().endswith(".lua")}
    for orphan in sorted(disk_lua - toc_lua_set):
        err(f"Orphan Lua file on disk not listed in TOC: {orphan}")

    return toc_files, compartment_funcs


def is_pow2(n):
    return n > 0 and (n & (n - 1)) == 0


def check_tga_and_media(lua_contents):
    media_dir = os.path.join(ADDON_DIR, "Media")
    if not os.path.isdir(media_dir):
        err("Missing GoHam/Media directory")
        return

    tga_files = [fn for fn in os.listdir(media_dir) if fn.lower().endswith(".tga")]
    if not tga_files:
        err("No .tga files found in GoHam/Media")

    for fn in sorted(tga_files):
        p = os.path.join(media_dir, fn)
        with open(p, "rb") as f:
            hdr = f.read(18)
        if len(hdr) < 18:
            err(f"TGA header too short: {fn}")
            continue
        id_len, cmap_type, img_type, _, _, _, _, _, width, height, bpp, desc = struct.unpack("<BBBHHBHHHHBB", hdr)
        if img_type != 2:
            err(f"TGA {fn} image_type={img_type}, expected 2 (uncompressed true-color)")
        if bpp != 32:
            err(f"TGA {fn} bpp={bpp}, expected 32-bit RGBA")
        if not is_pow2(width) or not is_pow2(height):
            err(f"TGA {fn} dimensions {width}x{height} are not powers of two")

    media_bases = {os.path.splitext(fn)[0] for fn in tga_files}
    media_ref_re = re.compile(r'Media\\\\([A-Za-z0-9_]+)')
    for rel, text in lua_contents.items():
        for m in media_ref_re.finditer(text):
            ref = m.group(1)
            if ref not in media_bases:
                err(f"{rel}: references missing Media texture '{ref}.tga'")


def tokenize_lua(text):
    tokens = []
    i = 0
    n = len(text)
    line = 1

    while i < n:
        ch = text[i]
        if ch == "\n":
            line += 1
            i += 1
            continue
        if ch in " \t\r\v\f":
            i += 1
            continue

        # Comments
        if ch == "-" and i + 1 < n and text[i + 1] == "-":
            if i + 2 < n and text[i + 2] == "[":
                # Check long comment --[=*[
                j = i + 3
                eq = 0
                while j < n and text[j] == "=":
                    eq += 1
                    j += 1
                if j < n and text[j] == "[":
                    close_seq = "]" + ("=" * eq) + "]"
                    end_idx = text.find(close_seq, j + 1)
                    if end_idx == -1:
                        err(f"Unterminated long comment at line {line}")
                        return tokens
                    line += text[i:end_idx + len(close_seq)].count("\n")
                    i = end_idx + len(close_seq)
                    continue
            # Single-line comment
            nl = text.find("\n", i + 2)
            if nl == -1:
                break
            i = nl
            continue

        # Long string [[ ... ]] or [=[ ... ]=]
        if ch == "[":
            j = i + 1
            eq = 0
            while j < n and text[j] == "=":
                eq += 1
                j += 1
            if j < n and text[j] == "[":
                close_seq = "]" + ("=" * eq) + "]"
                end_idx = text.find(close_seq, j + 1)
                if end_idx == -1:
                    err(f"Unterminated long string at line {line}")
                    return tokens
                line += text[i:end_idx + len(close_seq)].count("\n")
                tokens.append(("STRING", "[[...]]", line))
                i = end_idx + len(close_seq)
                continue

        # Quoted strings
        if ch in ("'", '"'):
            quote = ch
            j = i + 1
            while j < n:
                c = text[j]
                if c == "\\":
                    j += 2
                    continue
                if c == quote:
                    break
                if c == "\n":
                    err(f"Unterminated string literal at line {line}")
                    break
                j += 1
            if j >= n:
                err(f"Unterminated string literal at line {line}")
                break
            tokens.append(("STRING", text[i:j + 1], line))
            i = j + 1
            continue

        # Numbers
        if ch.isdigit() or (ch == "." and i + 1 < n and text[i + 1].isdigit()):
            j = i
            if text[i:i + 2].lower() == "0x":
                j += 2
                while j < n and (text[j] in "0123456789abcdefABCDEF"):
                    j += 1
            else:
                while j < n and (text[j].isdigit() or text[j] == "."):
                    j += 1
                if j < n and text[j] in "eE":
                    j += 1
                    if j < n and text[j] in "+-":
                        j += 1
                    while j < n and text[j].isdigit():
                        j += 1
            tokens.append(("NUMBER", text[i:j], line))
            i = j
            continue

        # Identifiers / Keywords
        if ch.isalpha() or ch == "_":
            j = i + 1
            while j < n and (text[j].isalnum() or text[j] == "_"):
                j += 1
            word = text[i:j]
            tokens.append(("IDENT", word, line))
            i = j
            continue

        # Multi-char operators
        two = text[i:i + 2]
        three = text[i:i + 3]
        if three == "...":
            tokens.append(("OP", three, line))
            i += 3
            continue
        if two in ("==", "~=", "<=", ">=", "..", "//", "::", "<<", ">>"):
            tokens.append(("OP", two, line))
            i += 2
            continue

        tokens.append(("PUNCT", ch, line))
        i += 1

    return tokens


def validate_lua_tokens(rel, tokens):
    delim_stack = []
    block_stack = []
    pairs = {"(": ")", "[": "]", "{": "}"}
    closing = {")": "(", "]": "[", "}": "{"}

    top_locals = 0
    block_depth = 0
    last_tok = None
    in_for_or_while = False

    idx = 0
    ntok = len(tokens)
    while idx < ntok:
        kind, val, ln = tokens[idx]
        prev_is_dot_or_colon = last_tok and last_tok[0] == "PUNCT" and last_tok[1] in (".", ":")

        if kind in ("PUNCT", "OP"):
            if val == "//":
                err(f"{rel}:{ln}: Lua 5.3 integer division '//' is not valid in Lua 5.1")
            elif val in ("<<", ">>"):
                err(f"{rel}:{ln}: Lua 5.3 bitwise operator '{val}' is not valid in Lua 5.1")
            elif val in ("&", "|") and not (prev_is_dot_or_colon):
                err(f"{rel}:{ln}: Bitwise operator '{val}' is not valid in Lua 5.1")
            elif val in pairs:
                delim_stack.append((val, ln))
            elif val in closing:
                if not delim_stack or delim_stack[-1][0] != closing[val]:
                    err(f"{rel}:{ln}: Unmatched closing '{val}'")
                else:
                    delim_stack.pop()

        if kind == "IDENT" and not prev_is_dot_or_colon:
            if val == "goto":
                err(f"{rel}:{ln}: Lua 5.2+ 'goto' keyword is not valid in Lua 5.1")
            elif val == "local" and block_depth == 0:
                top_locals += 1
            elif val in ("if", "function", "for", "while", "repeat"):
                block_stack.append((val, ln))
                block_depth += 1
                if val in ("for", "while"):
                    in_for_or_while = True
            elif val == "do":
                if in_for_or_while:
                    in_for_or_while = False
                else:
                    block_stack.append(("do", ln))
                    block_depth += 1
            elif val == "then":
                in_for_or_while = False
                if not block_stack or block_stack[-1][0] not in ("if", "elseif"):
                    err(f"{rel}:{ln}: Unexpected 'then'")
            elif val == "elseif":
                if not block_stack or block_stack[-1][0] != "if":
                    err(f"{rel}:{ln}: 'elseif' without matching 'if'")
            elif val == "else":
                if not block_stack or block_stack[-1][0] != "if":
                    err(f"{rel}:{ln}: 'else' without matching 'if'")
            elif val == "until":
                if not block_stack or block_stack[-1][0] != "repeat":
                    err(f"{rel}:{ln}: 'until' without matching 'repeat'")
                else:
                    block_stack.pop()
                    block_depth = max(0, block_depth - 1)
            elif val == "end":
                if not block_stack or block_stack[-1][0] == "repeat":
                    err(f"{rel}:{ln}: Unexpected 'end'")
                else:
                    block_stack.pop()
                    block_depth = max(0, block_depth - 1)

        last_tok = (kind, val, ln)
        idx += 1

    for d, ln in delim_stack:
        err(f"{rel}:{ln}: Unclosed delimiter '{d}'")
    for b, ln in block_stack:
        err(f"{rel}:{ln}: Unclosed block '{b}'")

    if top_locals >= 180:
        err(f"{rel}: Too many top-level locals ({top_locals} >= 180; Lua 5.1 limit is 200)")


def check_wow_safety(lua_contents, compartment_funcs):
    all_text = "\n".join(lua_contents.values())

    for fn in compartment_funcs:
        if not re.search(rf'\bfunction\s+(?:_G\.)?{re.escape(fn)}\b', all_text):
            err(f"AddonCompartmentFunc '{fn}' is not defined globally")

    for rel, text in lua_contents.items():
        # Strip single-line and block comments for API pattern checks
        code_only = re.sub(r'--\[\[.*?\]\]', '', text, flags=re.DOTALL)
        code_only = re.sub(r'--[^\n]*', '', code_only)

        if "COMBAT_LOG_EVENT_UNFILTERED" in code_only:
            err(f"{rel}: Forbidden COMBAT_LOG_EVENT_UNFILTERED usage")

        if "UIDropDownMenu" in code_only:
            err(f"{rel}: Forbidden Blizzard UIDropDownMenu usage (taint risk)")

        if "SetPropagateKeyboardInput" in code_only and rel != "Core\\Compat.lua":
            err(f"{rel}: Direct SetPropagateKeyboardInput call outside Core\\Compat.lua")

        # Check SetBackdrop usage against BackdropTemplate in file
        if ":SetBackdrop(" in text and "BackdropTemplate" not in text and "Widgets.lua" not in rel:
            warn(f"{rel}: Calls :SetBackdrop without 'BackdropTemplate' literal in same file (check parent helper)")

        # Check CreateFrame(..., BackdropTemplate) spelling
        for m in re.finditer(r'CreateFrame\s*\([^)]*\)', text):
            call_str = m.group(0)
            if "Backdrop" in call_str and not re.search(r'["\'][^"\']*\bBackdropTemplate\b[^"\']*["\']', call_str):
                err(f"{rel}: Suspicious Backdrop template spelling in {call_str}")

    # Verify cross-module ns.<Module>:<Method> or ns.<Module>.<Method>
    defined_methods = set()
    for text in lua_contents.values():
        for m in re.finditer(r'function\s+([A-Za-z_][A-Za-z0-9_]*)\s*[:.]\s*([A-Za-z_][A-Za-z0-9_]*)', text):
            defined_methods.add((m.group(1), m.group(2)))
        for m in re.finditer(r'function\s+ns\.([A-Za-z_][A-Za-z0-9_]*)\s*[:.]\s*([A-Za-z_][A-Za-z0-9_]*)', text):
            defined_methods.add((m.group(1), m.group(2)))

    # Map local aliases `local X = ns.Y` or `ns.Y = X`
    ns_aliases = {}
    for text in lua_contents.values():
        for m in re.finditer(r'ns\.([A-Za-z_][A-Za-z0-9_]*)\s*=\s*([A-Za-z_][A-Za-z0-9_]*)', text):
            ns_aliases[m.group(1)] = m.group(2)

    modules_to_check = {
        "Integrations", "Session", "Goals", "Merchant", "QuestAudit", "Consumables", "Prep", "Alts", "QoL",
        "HUD", "ConsumableBar", "Callout", "Hub", "TabSession", "TabPrep",
        "TabGoals", "TabAlts", "TabForge", "Minimap", "UI", "Sound"
    }

    for rel, text in lua_contents.items():
        for m in re.finditer(r'\bns\.([A-Za-z_][A-Za-z0-9_]*)\s*[:.]\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(', text):
            mod, method = m.group(1), m.group(2)
            if mod in modules_to_check:
                alias = ns_aliases.get(mod, mod)
                if (mod, method) not in defined_methods and (alias, method) not in defined_methods:
                    err(f"{rel}: Calls ns.{mod}.{method}() which does not appear to be defined!")


def main():
    res = check_toc()
    if not res:
        print("FAILED early on TOC.")
        sys.exit(1)
    toc_files, compartment_funcs = res

    lua_contents = {}
    for rel, full in toc_files:
        if rel.lower().endswith(".lua"):
            with open(full, "r", encoding="utf-8") as f:
                text = f.read()
            lua_contents[rel] = text
            tokens = tokenize_lua(text)
            validate_lua_tokens(rel, tokens)

    check_tga_and_media(lua_contents)
    check_wow_safety(lua_contents, compartment_funcs)

    print(f"Verified {len(lua_contents)} Lua files and Media assets.")
    if warnings:
        print(f"WARNINGS ({len(warnings)}):")
        for w in warnings:
            print("  [WARN]", w)
    if errors:
        print(f"ERRORS ({len(errors)}):")
        for e in errors:
            print("  [ERR] ", e)
        sys.exit(1)
    else:
        print("PASS: 0 errors, 0 warnings!")


if __name__ == "__main__":
    main()
