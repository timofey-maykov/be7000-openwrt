#!/usr/bin/env python3
"""Check the U-Boot command lists in bootloader/maxpart against the bad-block ranges.

The two lists are plain U-Boot console commands, so the check is a small simulator
over the parsed lines. A simulated bad block inside a declared STOP RANGE must stop
the procedure before the first read or erase; a bad block outside every declared
range must let the procedure reach its erase.
"""

import argparse
import re
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
KIT = HERE.parent / "bootloader" / "maxpart"

# Bad-block positions the reviewer asked to simulate for the restore list.
RESTORE_STOPS = (0x06140000, 0x06160000, 0x06180000, 0x061A0000)
RESTORE_PROCEEDS = (0x061C0000, 0x061E0000, 0x06200000)
# The forward conversion only reads the old bdata copy and erases the new one.
# Its stop ranges are narrower: 0x06160000 onward is outside this step.
CONVERT_STOPS = (0x06140000, 0x07DC0000, 0x07E20000)
CONVERT_PROCEEDS = (0x06160000, 0x06180000, 0x061A0000, 0x061C0000)


def commands(path):
    """Return the non-comment lines as (index, text)."""
    out = []
    for number, line in enumerate(path.read_text().splitlines(), 1):
        text = line.strip()
        if text and not text.startswith("#"):
            out.append((number, text))
    return out


def declared_ranges(path):
    """Return the STOP RANGE lines as (label, low, high, line number)."""
    out = []
    pattern = re.compile(r"#\s*STOP RANGE (\S+) (0x[0-9a-f]+) (0x[0-9a-f]+)$")
    for number, line in enumerate(path.read_text().splitlines(), 1):
        match = pattern.match(line.strip())
        if match:
            out.append((match.group(1), int(match.group(2), 16), int(match.group(3), 16), number))
    return out


def nand_ranges(path):
    """Return (erase, read, write) ranges taken from the actual NAND commands."""
    erase = []
    read = []
    write = []
    for _, text in commands(path):
        fields = text.split()
        if fields[0] != "nand" or len(fields) < 4:
            continue
        if fields[1] == "erase":
            start, length = int(fields[2], 16), int(fields[3], 16)
            erase.append((start, start + length - 1))
        elif fields[1] == "read" and len(fields) >= 5:
            start, length = int(fields[3], 16), int(fields[4], 16)
            read.append((start, start + length - 1))
        elif fields[1] == "write" and len(fields) >= 5:
            start, length = int(fields[3], 16), int(fields[4], 16)
            write.append((start, start + length - 1))
    return erase, read, write


def simulate(path, bad_blocks):
    """Walk the command list and return the events up to a stop or the erase.

    The console has no loop and no scripting, so a bad block list is read once by
    `nand bad` and compared with the declared stop ranges by the operator. The
    simulation encodes exactly that decision at the point `nand bad` runs. That
    the ranges are written before the first read or erase is checked separately.
    """
    stops = declared_ranges(path)
    events = []
    device = False
    for _, text in commands(path):
        fields = text.split()
        if fields[:2] == ["nand", "device"]:
            device = True
            events.append("device")
        elif fields[:2] == ["nand", "bad"]:
            if not device:
                return events + ["error:bad-before-device"]
            hit = [
                address for address in bad_blocks
                if any(low <= address <= high for _, low, high, _ in stops)
            ]
            events.append("bad")
            if hit:
                events.append("stop")
                return events
        elif fields[:1] == ["nand"] and fields[1] in ("read", "erase", "write"):
            events.append(fields[1])
    return events


def order_ok(path):
    """`nand bad` must follow device selection and precede every read and erase."""
    seen_device = False
    seen_bad = False
    for _, text in commands(path):
        fields = text.split()
        if fields[:2] == ["nand", "device"]:
            seen_device = True
        elif fields[:2] == ["nand", "bad"]:
            if not seen_device:
                return "nand bad before nand device"
            seen_bad = True
        elif fields[:1] == ["nand"] and fields[1] in ("read", "erase", "write"):
            if not seen_bad:
                return f"{text} before nand bad"
    if not seen_bad:
        return "no nand bad"
    return None


def contains(stops, low, high):
    return any(low >= stop_low and high <= stop_high for _, stop_low, stop_high, _ in stops)


def first_read_or_erase(path):
    """Return the line number of the first NAND read, erase or write."""
    for number, text in commands(path):
        fields = text.split()
        if fields[:1] == ["nand"] and fields[1:2] and fields[1] in ("read", "erase", "write"):
            return number
    return None


def range_set(stops):
    """The declared ranges without their line numbers, for an exact comparison."""
    return sorted((label, low, high) for label, low, high, _ in stops)


def check_restore_gate(path, failures):
    """The unfinished environment restore must be stopped before the first command.

    The console has no scripting, so the gate is a comment the operator reads first.
    A gate that sits after the erase would be read too late.
    """
    name = path.name
    lines = path.read_text().splitlines()
    first_command = next(
        (index for index, line in enumerate(lines) if line.strip() and not line.strip().startswith("#")),
        None,
    )
    gate = next((index for index, line in enumerate(lines) if line.strip().startswith("# STOP before the first command")), None)
    if gate is None:
        failures.append(f"{name}: no stop gate for the unfinished environment restore")
    elif first_command is not None and gate > first_command:
        failures.append(f"{name}: stop gate appears after the first command")
    text = path.read_text()
    if "has no validated way" not in text and "no validated way" not in text:
        failures.append(f"{name}: the gate does not name the missing APPSBLENV write path")
    if "only reports the difference" not in text and "cannot\n# repair it" not in text and "cannot set them back" not in text:
        failures.append(f"{name}: the gate does not say a later check cannot repair the environment")
    if "Do not upload the factory MIBIB" not in text:
        failures.append(f"{name}: no warning that the MIBIB upload waits for the bdata copy")


def sequence_problems(path):
    """Require the copy, read-back and compare commands in the right order.

    Only non-comment lines count: a comment that mentions cmp.b must not satisfy
    the check.
    """
    name = path.name
    events = [(number, text.split(), text) for number, text in commands(path)]
    problems = []

    erase_index = next(
        (index for index, (_, fields, _) in enumerate(events) if fields[:2] == ["nand", "erase"]),
        None,
    )
    if erase_index is None:
        return [f"{name}: no nand erase command"]
    erase_start = int(events[erase_index][1][2], 16)

    source_read = None
    for index in range(erase_index):
        _, fields, _ = events[index]
        if fields[:2] == ["nand", "read"] and len(fields) >= 5:
            source_read = (index, int(fields[2], 16), int(fields[3], 16), int(fields[4], 16))
    if source_read is None:
        problems.append(f"{name}: no nand read of the bdata source before the erase")
    else:
        source_index = source_read[0]
        if not any(events[i][1][:1] == ["md.b"] for i in range(source_index + 1, erase_index)):
            problems.append(f"{name}: no md.b on the source copy before the erase")

    write_index = next(
        (index for index, (_, fields, _) in enumerate(events)
         if index > erase_index and fields[:2] == ["nand", "write"] and len(fields) >= 5),
        None,
    )
    if write_index is None:
        problems.append(f"{name}: no nand write after the erase")
        return problems

    _, write_fields, _ = events[write_index]
    write_buffer = int(write_fields[2], 16)
    write_dest = int(write_fields[3], 16)
    if write_dest != erase_start:
        problems.append(f"{name}: nand write target {write_dest:#x} is not the erased range {erase_start:#x}")
    if source_read and write_buffer != source_read[1]:
        problems.append(f"{name}: nand write does not use the buffer the source read filled")

    readback_index = next(
        (index for index, (_, fields, _) in enumerate(events)
         if index > write_index and fields[:2] == ["nand", "read"] and len(fields) >= 5),
        None,
    )
    if readback_index is None:
        problems.append(f"{name}: no nand read of the destination after the write")
        return problems

    _, readback_fields, _ = events[readback_index]
    readback_buffer = int(readback_fields[2], 16)
    if int(readback_fields[3], 16) != erase_start:
        problems.append(f"{name}: read-back does not start at the erased range")
    if source_read:
        source_end = source_read[1] + source_read[3]
        readback_end = readback_buffer + int(readback_fields[4], 16)
        if source_read[1] < readback_end and readback_buffer < source_end:
            problems.append(
                f"{name}: the source read buffer {source_read[1]:#x}-{source_end:#x} and the "
                f"read-back buffer {readback_buffer:#x}-{readback_end:#x} overlap, so cmp.b "
                "compares a buffer with itself"
            )

    compare_index = next(
        (index for index, (_, fields, _) in enumerate(events)
         if index > readback_index and fields[:1] == ["cmp.b"]),
        None,
    )
    if compare_index is None:
        problems.append(f"{name}: no cmp.b command after the read-back")
        return problems

    compare = events[compare_index][1]
    if len(compare) < 4:
        problems.append(f"{name}: cmp.b has no buffer and length arguments")
        return problems
    compared = {int(compare[1], 16), int(compare[2], 16)}
    if compared != {write_buffer, readback_buffer}:
        problems.append(f"{name}: cmp.b does not compare the written buffer with the read-back")
    if int(compare[3], 16) != int(readback_fields[4], 16):
        problems.append(f"{name}: cmp.b length does not match the read-back length")
    return problems


def check_convert_gates(path, failures):
    """The conversion must stop on an unverified source copy and say why the
    tail and bad-block checks sit where they do."""
    name = path.name
    lines = path.read_text().splitlines()
    text = path.read_text()
    erase_line = next(
        (number for number, line in enumerate(lines, 1)
         if line.strip() and not line.strip().startswith("#") and line.split()[:2] == ["nand", "erase"]),
        None,
    )
    if erase_line is None:
        failures.append(f"{name}: no nand erase command")
    if "Stop before `nand erase` if `nand read" not in text:
        failures.append(f"{name}: no stop on a failed source bdata read before the erase")
    if "The source copy is unverified in either case" not in text:
        failures.append(f"{name}: the source-read stop does not say why the erase must not run")
    # A warning the operator only reads after the erase is useless: check the
    # position of both stop sentences against the first erase, not the file.
    for phrase, label in (
        ("Stop before `nand erase` if `nand read", "the source-read stop"),
        ("The source copy is unverified in either case", "the unverified-copy note"),
    ):
        position = next(
            (number for number, line in enumerate(lines, 1) if phrase in line),
            None,
        )
        if position is not None and erase_line is not None and position > erase_line:
            failures.append(f"{name}: {label} appears after the first nand erase")
    if "must already have passed on the computer before" not in text:
        failures.append(f"{name}: the bdata tail check is not placed before the flash step")
    if "the factory Linux system cannot report" not in text:
        failures.append(f"{name}: no reason why the bad-block check runs after the flash step")
    if "undo is not validated either" not in text:
        failures.append(f"{name}: the pre-erase abort is presented as validated")
    if "does not currently ship that recovery image" not in text:
        failures.append(f"{name}: the recovery image prerequisite does not say none ships")


def check(path, failures, stop_cases, proceed_cases):
    name = path.name
    stops = declared_ranges(path)
    erase, read, write = nand_ranges(path)
    problem = order_ok(path)
    if problem:
        failures.append(f"{name}: {problem}")
    failures.extend(sequence_problems(path))
    first = first_read_or_erase(path)
    for label, _, _, number in stops:
        if first is not None and number > first:
            failures.append(f"{name}: stop range {label} is declared after the first read or erase")
            break
    for low, high in erase + read + write:
        if not contains(stops, low, high):
            failures.append(f"{name}: stop ranges do not cover {low:#x}-{high:#x}")
    for address in stop_cases:
        events = simulate(path, [address])
        if "stop" not in events or "erase" in events:
            failures.append(f"{name}: bad block at {address:#x} does not stop before erase: {events}")
    for address in proceed_cases:
        events = simulate(path, [address])
        if "stop" in events or "erase" not in events:
            failures.append(f"{name}: bad block at {address:#x} does not reach the erase: {events}")
    # A clean device must run through every command.
    clean = simulate(path, [])
    if "stop" in clean or "erase" not in clean:
        failures.append(f"{name}: a clean device does not reach the erase: {clean}")
    return stops, erase, read, write


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--print-ranges", action="store_true")
    args = parser.parse_args()
    failures = []

    restore = KIT / "restore-stock.txt"
    check_restore_gate(restore, failures)
    stops, erase, read, write = check(restore, failures, RESTORE_STOPS, RESTORE_PROCEEDS)
    if range_set(stops) != [("source", 0x07DC0000, 0x07E3FFFF), ("target", 0x06140000, 0x061BFFFF)]:
        failures.append(f"restore-stock.txt: unexpected stop ranges {range_set(stops)}")
    if erase != [(0x06140000, 0x061BFFFF)]:
        failures.append(f"restore-stock.txt: unexpected erase ranges {erase}")
    if read != [(0x07DC0000, 0x07DDFFFF), (0x06140000, 0x0615FFFF)]:
        failures.append(f"restore-stock.txt: unexpected read ranges {read}")
    if write != [(0x06140000, 0x0615FFFF)]:
        failures.append(f"restore-stock.txt: unexpected write ranges {write}")

    convert = KIT / "convert-maxpart.txt"
    check_convert_gates(convert, failures)
    convert_stops, erase, read, write = check(convert, failures, CONVERT_STOPS, CONVERT_PROCEEDS)
    if range_set(convert_stops) != [("new-bdata", 0x07DC0000, 0x07E3FFFF), ("old-bdata", 0x06140000, 0x0615FFFF)]:
        failures.append(f"convert-maxpart.txt: unexpected stop ranges {range_set(convert_stops)}")
    if erase != [(0x07DC0000, 0x07E3FFFF)]:
        failures.append(f"convert-maxpart.txt: unexpected erase ranges {erase}")
    if read != [(0x06140000, 0x0615FFFF), (0x07DC0000, 0x07DDFFFF)]:
        failures.append(f"convert-maxpart.txt: unexpected read ranges {read}")
    if write != [(0x07DC0000, 0x07DDFFFF)]:
        failures.append(f"convert-maxpart.txt: unexpected write ranges {write}")

    if args.print_ranges:
        for name, ranges in (("restore-stock.txt", stops), ("convert-maxpart.txt", convert_stops)):
            for label, low, high, _ in ranges:
                print(f"{name}: stop {label} {low:#010x}-{high:#010x}")
    for failure in failures:
        print(failure, file=sys.stderr)
    if failures:
        return 1
    print("bad-block ranges cover the whole erase, read and write ranges")
    return 0


if __name__ == "__main__":
    sys.exit(main())
