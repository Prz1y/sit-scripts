#!/usr/bin/env python3
"""Render genuine UTF-8 terminal logs into sequential, lossless text pages."""

from __future__ import annotations

import argparse
import math
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


BACKGROUND = "#1e1e1e"
FOREGROUND = "#dddddd"
COLORS = ["#1e1e1e", "#f14c4c", "#23d18b", "#f5f543", "#3b8eea", "#d670d6", "#29b8db", "#dddddd"]
BRIGHT = ["#666666", "#f14c4c", "#23d18b", "#f5f543", "#3b8eea", "#d670d6", "#29b8db", "#ffffff"]
ESCAPE = re.compile(r"\x1b\[([0-?]*)([ -/]*)([@-~])|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b[@-_]")


def indexed_color(value: int) -> str:
    if value < 8:
        return COLORS[value]
    if value < 16:
        return BRIGHT[value - 8]
    if value < 232:
        value -= 16
        levels = [0, 95, 135, 175, 215, 255]
        return "#%02x%02x%02x" % (levels[value // 36], levels[value // 6 % 6], levels[value % 6])
    gray = 8 + (value - 232) * 10
    return "#%02x%02x%02x" % (gray, gray, gray)


def styled_characters(text: str):
    """Keep textual output; ignore terminal positioning, retaining SGR colors."""
    foreground, background = FOREGROUND, BACKGROUND
    offset = 0
    for match in ESCAPE.finditer(text):
        for character in text[offset:match.start()]:
            yield character, foreground, background
        if match.group(3) == "m":
            codes = [int(part or "0") for part in match.group(1).replace(":", ";").split(";")]
            index = 0
            while index < len(codes):
                code = codes[index]
                if code == 0:
                    foreground, background = FOREGROUND, BACKGROUND
                elif code == 39:
                    foreground = FOREGROUND
                elif code == 49:
                    background = BACKGROUND
                elif 30 <= code <= 37:
                    foreground = COLORS[code - 30]
                elif 90 <= code <= 97:
                    foreground = BRIGHT[code - 90]
                elif 40 <= code <= 47:
                    background = COLORS[code - 40]
                elif 100 <= code <= 107:
                    background = BRIGHT[code - 100]
                elif code in (38, 48) and index + 2 < len(codes):
                    color = None
                    if codes[index + 1] == 5:
                        color = indexed_color(max(0, min(255, codes[index + 2])))
                        index += 2
                    elif codes[index + 1] == 2 and index + 4 < len(codes):
                        color = "#%02x%02x%02x" % tuple(max(0, min(255, v)) for v in codes[index + 2:index + 5])
                        index += 4
                    if color:
                        if code == 38:
                            foreground = color
                        else:
                            background = color
                index += 1
        offset = match.end()
    for character in text[offset:]:
        yield character, foreground, background


def prompt_characters(text: str):
    """Color only the literal host portion of an existing uncolored prompt."""
    characters = list(styled_characters(text))
    if "\x1b[" not in text:
        plain = "".join(item[0] for item in characters)
        for match in re.finditer(r"(?<=\[)root@localhost(?= [^\]\n]+\]#)", plain):
            for index in range(match.start(), match.end()):
                glyph, _, background = characters[index]
                characters[index] = (glyph, "#d670d6", background)
    return characters


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="Genuine UTF-8 terminal log")
    parser.add_argument("output", type=Path, help="PNG output directory")
    parser.add_argument("--prefix", default=None, help="Default: input log filename stem")
    parser.add_argument("--width", type=int, default=1920)
    parser.add_argument("--height", type=int, default=1280)
    parser.add_argument("--font-size", type=int, default=26)
    parser.add_argument("--font", type=Path, default=Path("C:/Windows/Fonts/consola.ttf"))
    parser.add_argument("--fallback-font", type=Path, default=Path("C:/Windows/Fonts/msyh.ttc"))
    args = parser.parse_args()
    if args.font_size < 8 or args.width < 200 or args.height < 100:
        parser.error("Font size or page dimensions are too small")
    # Strict decoding prevents silently replacing evidence with replacement glyphs.
    text = args.log.read_text(encoding="utf-8-sig")
    text = text.replace("\r\r\n", "\n").replace("\r\n", "\n").replace("\r", "\n")
    font = ImageFont.truetype(str(args.font), args.font_size)
    fallback = ImageFont.truetype(str(args.fallback_font), args.font_size)
    padding = 8
    line_height = math.ceil(args.font_size * 1.24)
    rows_per_page = (args.height - padding * 2) // line_height
    if rows_per_page < 1:
        parser.error("Page cannot fit one text row")
    # Store glyphs with measured positions, wrapping before any glyph is clipped.
    rows, row, x, column = [], [], 0.0, 0
    for character, foreground, background in prompt_characters(text):
        if character == "\n":
            rows.append(row)
            row, x, column = [], 0.0, 0
            continue
        if character == "\t":
            characters = " " * (8 - column % 8)
        elif ord(character) < 32 or character == "\x7f":
            continue
        else:
            characters = character
        for glyph in characters:
            selected_font = font if ord(glyph) < 0x2E80 else fallback
            width = selected_font.getlength(glyph)
            if row and x + width > args.width - padding * 2:
                rows.append(row)
                row, x, column = [], 0.0, 0
            row.append((x, glyph, foreground, background, selected_font, width))
            x += width
            column += 1
    if row or not rows:
        rows.append(row)
    args.output.mkdir(parents=True, exist_ok=True)
    prefix = args.prefix or args.log.stem
    if Path(prefix).name != prefix:
        parser.error("Prefix must be a filename, without directories")
    page_count = math.ceil(len(rows) / rows_per_page)
    targets = [args.output / f"{prefix}_{number:03d}.png" for number in range(1, page_count + 1)]
    if any(target.exists() for target in targets):
        raise FileExistsError("Output already exists; choose another output directory or prefix")
    for page_index, target in enumerate(targets):
        page_rows = rows[page_index * rows_per_page:(page_index + 1) * rows_per_page]
        height = padding * 2 + len(page_rows) * line_height
        image = Image.new("RGB", (args.width, height), BACKGROUND)
        draw = ImageDraw.Draw(image)
        for row_index, glyphs in enumerate(page_rows):
            y = padding + row_index * line_height
            for xpos, glyph, foreground, background, selected_font, width in glyphs:
                if background != BACKGROUND:
                    draw.rectangle((padding + xpos, y, padding + xpos + width, y + line_height), fill=background)
                draw.text((padding + xpos, y), glyph, font=selected_font, fill=foreground)
        image.save(target)
        print(target)
    print(f"Rendered {len(rows)} display rows into {page_count} PNG pages; source: {args.log}")


if __name__ == "__main__":
    main()
