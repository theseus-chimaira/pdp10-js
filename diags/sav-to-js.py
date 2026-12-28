#!/usr/bin/env python3
"""Convert archived PDP-10 five-byte core-format SAV records to JS."""
import argparse
from pathlib import Path

MASK = (1 << 18) - 1


def decode(data):
    if len(data) % 5:
        raise ValueError('Partial SAV word')
    words = iter((a & 127) << 29 | (b & 127) << 22 |
                 (c & 127) << 15 | (d & 127) << 8 |
                 (e & 127) << 1 | e >> 7
                 for a, b, c, d, e in zip(*[iter(data)] * 5))
    for header in words:
        left, address = header >> 18, header & MASK
        if left == 0o254000:
            if next(words, None) is not None:
                raise ValueError('Data after entry record')
            yield None, address
            return
        if not left & (1 << 17):
            raise ValueError('Invalid SAV record header')
        for _ in range((1 << 18) - left):
            address = (address + 1) & MASK
            word = next(words, None)
            if word is None:
                raise ValueError('Truncated SAV record')
            yield address, word
    raise ValueError('Missing entry record')


def convert(source):
    lines = ['// Generated from ' + source.name + ' by sav-to-js.py.']
    for address, word in decode(source.read_bytes()):
        if address is None:
            lines.append(f'CPU.PC = 0o{word:06o};')
        else:
            lines.append(f'CPU.memory[0o{address:06o}] = 0o{word:012o};')
    return '\n'.join(lines) + '\n'


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    args.output.write_text(convert(args.source), encoding='ascii')
