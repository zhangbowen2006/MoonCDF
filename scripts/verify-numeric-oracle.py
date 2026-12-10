"""Verify tracked exact Float64 sum/mean vectors using Python stdlib only.

Run without arguments to recompute and compare the fixture without writing it.
Use --write explicitly to regenerate tests/fixtures/numeric-oracle.json.
Inputs and finite expectations are 16-digit, big-endian IEEE 754 bit patterns.
Each mean divides the exact rational sum by the number of finite inputs; it
does not divide an already rounded Float64 sum. This oracle never calls MoonCDF.
"""

import argparse
from collections import Counter
from fractions import Fraction
import hashlib
import itertools
import json
import math
from pathlib import Path
import random
import re
import struct
import sys


ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "tests/fixtures/numeric-oracle.json"
SEED = 16017
CASE_COUNT = 256
SIGN = 1 << 63
MAX_FINITE = 0x7FEFFFFFFFFFFFFF
MIN_NORMAL = 0x0010000000000000
MAX_SUBNORMAL = MIN_NORMAL - 1
DEFAULT_FILL = 0x479E000000000000
HEX_BITS = re.compile(r"[0-9a-f]{16}\Z")


def to_bits(number):
    return struct.unpack(">Q", struct.pack(">d", number))[0]


def from_bits(bits):
    return struct.unpack(">d", struct.pack(">Q", bits))[0]


def rounded_bits(exact):
    """CPython's rational-to-binary64 conversion rounds nearest, ties to even."""
    try:
        number = float(exact)
    except OverflowError:
        return {"overflow": True}
    if not math.isfinite(number):
        raise ValueError("unexpected nonfinite conversion without OverflowError")
    return {"bits": f"{to_bits(number):016x}"}


def generate_fixture():
    cases = []

    def add(identifier, inputs):
        if not inputs:
            raise ValueError(f"{identifier}: empty oracle case")
        if any(not 0 <= bits < 1 << 64 for bits in inputs):
            raise ValueError(f"{identifier}: input is not a UInt64 bit pattern")
        if any((bits >> 52) & 0x7FF == 0x7FF for bits in inputs):
            raise ValueError(f"{identifier}: nonfinite input")
        if any(bits & (SIGN - 1) == DEFAULT_FILL for bits in inputs):
            raise ValueError(f"{identifier}: default CDF fill input")
        # Fraction.from_float reads the exact mathematical value of each binary64.
        exact = sum(
            (Fraction.from_float(from_bits(bits)) for bits in inputs),
            Fraction(0),
        )
        cases.append({
            "id": identifier,
            "inputBits": [f"{bits:016x}" for bits in inputs],
            "divisor": len(inputs),
            "sum": rounded_bits(exact),
            "mean": rounded_bits(exact / len(inputs)),
        })

    crafted = [
        ("positive-zero", [0]),
        ("negative-zero", [SIGN]),
        ("mixed-zero", [0, SIGN, 0, SIGN]),
        ("minimum-subnormal", [1]),
        ("negative-minimum-subnormal", [SIGN | 1]),
        ("subnormal-half-even-zero", [1, 0]),
        ("negative-subnormal-half-even-zero", [SIGN | 1, 0]),
        ("subnormal-two-thirds", [1, 1, 0]),
        ("subnormal-half-even-up", [1, 2]),
        ("negative-subnormal-half-even-up", [SIGN | 1, SIGN | 2]),
        ("subnormal-half-even-down", [2, 3]),
        ("subnormal-cancellation", [1] * 9 + [SIGN | 1] * 4),
        ("normal-subnormal-half-even", [MAX_SUBNORMAL, MIN_NORMAL]),
        ("normal-subnormal-cancellation", [MIN_NORMAL, SIGN | MAX_SUBNORMAL]),
        ("maximum-finite", [MAX_FINITE]),
        ("negative-maximum-finite", [SIGN | MAX_FINITE]),
        ("sum-overflow-finite-mean", [MAX_FINITE, MAX_FINITE]),
        ("negative-sum-overflow-finite-mean", [SIGN | MAX_FINITE] * 2),
        ("intermediate-overflow-cancellation", [MAX_FINITE, MAX_FINITE, SIGN | MAX_FINITE]),
        ("negative-intermediate-overflow-cancellation", [SIGN | MAX_FINITE, SIGN | MAX_FINITE, MAX_FINITE]),
        ("intermediate-overflow-exact-zero", [MAX_FINITE, MAX_FINITE, SIGN | MAX_FINITE, SIGN | MAX_FINITE]),
        ("overflow-quarter-ulp", [MAX_FINITE, to_bits(2.0 ** 969)]),
        ("overflow-half-ulp", [MAX_FINITE, to_bits(2.0 ** 970)]),
        ("negative-overflow-half-ulp", [SIGN | MAX_FINITE, to_bits(-(2.0 ** 970))]),
        ("normal-half-even-down", [to_bits(1.0), to_bits(2.0 ** -53)]),
        ("normal-half-even-up", [to_bits(1.0), to_bits(3.0 * 2.0 ** -53)]),
        ("normal-half-sticky-up", [to_bits(1.0), to_bits(2.0 ** -53), 1]),
        ("mean-single-rounding", [to_bits(1.0), to_bits(2.0 ** -53), 0]),
        ("negative-mean-single-rounding", [to_bits(-1.0), to_bits(-(2.0 ** -53)), 0]),
        ("opposite-extremes", [MAX_FINITE, SIGN | MAX_FINITE]),
        ("opposite-extremes-subnormal-residue", [MAX_FINITE, 1, SIGN | MAX_FINITE]),
        ("wide-exponent-residue", [to_bits(1.0e308), to_bits(1.0e-308), to_bits(-1.0e308)]),
    ]
    for identifier, inputs in crafted:
        add(f"crafted-{identifier}", inputs)

    for label, values in [
        ("cancel-1e16", [1.0e16, 1.0, -1.0e16]),
        ("cancel-tiny", [1.0e308, 1.0e-308, -1.0e308]),
        ("cancel-five-scales", [1.0e308, 1.0e100, 1.0, -1.0e308, -1.0e100]),
    ]:
        for index, permutation in enumerate(itertools.permutations(values)):
            add(f"permutation-{label}-{index:03d}", [to_bits(value) for value in permutation])

    for exponent in [-1022, -500, 0, 500, 1023]:
        scale = to_bits(2.0 ** exponent)
        add(f"crafted-power-{exponent}-subnormal-residue", [scale, 1, scale ^ SIGN])

    rng = random.Random(SEED)

    def finite_bits():
        while True:
            bits = rng.getrandbits(64)
            if (bits >> 52) & 0x7FF != 0x7FF and bits & (SIGN - 1) != DEFAULT_FILL:
                return bits

    index = 0
    while len(cases) < CASE_COUNT:
        mode = index % 4
        if mode == 0:
            inputs = [finite_bits() for _ in range(rng.randrange(1, 20))]
        elif mode == 1:
            inputs = [finite_bits() for _ in range(rng.randrange(1, 10))]
            original = list(inputs)
            inputs.extend(bits ^ SIGN for bits in original)
            inputs.append(finite_bits())
            rng.shuffle(inputs)
        elif mode == 2:
            inputs = [rng.getrandbits(52) | (rng.getrandbits(1) << 63)
                      for _ in range(rng.randrange(2, 20))]
        else:
            # Force many exact sums outside Float64 while their means stay finite.
            sign = rng.getrandbits(1) << 63
            inputs = [sign | (0x7FE << 52) | rng.getrandbits(52)
                      for _ in range(rng.randrange(2, 12))]
        add(f"random-{index:03d}-mode-{mode}", inputs)
        index += 1

    if len(cases) != CASE_COUNT or len({case["id"] for case in cases}) != CASE_COUNT:
        raise ValueError("oracle case count or identifiers are inconsistent")
    return {
        "schemaVersion": 1,
        "seed": SEED,
        "caseCount": CASE_COUNT,
        "oracle": "Python stdlib fractions.Fraction.from_float; exact rational sum and mean",
        "rounding": "IEEE 754 binary64 round to nearest, ties to even; overflow explicitly marked",
        "cases": cases,
    }


def first_difference(actual, expected, path="$"):
    if type(actual) is not type(expected):
        return f"{path}: stored type {type(actual).__name__}, expected {type(expected).__name__}"
    if isinstance(expected, dict):
        if actual.keys() != expected.keys():
            return f"{path}: stored/expected keys differ"
        for key in expected:
            difference = first_difference(actual[key], expected[key], f"{path}.{key}")
            if difference:
                return difference
    elif isinstance(expected, list):
        if len(actual) != len(expected):
            return f"{path}: stored length {len(actual)}, expected {len(expected)}"
        for index, (item, reference) in enumerate(zip(actual, expected)):
            difference = first_difference(item, reference, f"{path}[{index}]")
            if difference:
                return difference
    elif actual != expected:
        return f"{path}: stored {actual!r}, expected {expected!r}"
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="Explicitly regenerate the tracked fixture")
    args = parser.parse_args()
    regenerated = generate_fixture()
    if args.write:
        FIXTURE.parent.mkdir(parents=True, exist_ok=True)
        # Match the repository LF policy on every host; the byte checksum must
        # not depend on Windows newline translation.
        FIXTURE.write_bytes((json.dumps(regenerated, indent=2) + "\n").encode("utf-8"))
    try:
        stored = json.loads(FIXTURE.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        print(f"FAIL: cannot read {FIXTURE}: {error}", file=sys.stderr)
        return 1
    difference = first_difference(stored, regenerated)
    if difference:
        print(f"FAIL: numeric oracle fixture mismatch: {difference}", file=sys.stderr)
        print("The default verification leaves the tracked fixture unchanged.", file=sys.stderr)
        return 1
    # A readable structural check supplements the full deterministic comparison.
    for case in stored["cases"]:
        if case["divisor"] != len(case["inputBits"]) or not all(
            HEX_BITS.fullmatch(bits) for bits in case["inputBits"]
        ):
            raise ValueError(f"invalid input structure in {case['id']}")
    categories = Counter(case["id"].split("-", 1)[0] for case in stored["cases"])
    print(json.dumps({
        "status": "passed",
        "action": "generated-and-verified" if args.write else "verified-without-writing",
        "fixture": FIXTURE.relative_to(ROOT).as_posix(),
        "fixture_sha256": hashlib.sha256(FIXTURE.read_bytes()).hexdigest(),
        "seed": SEED,
        "cases": len(stored["cases"]),
        "categories": dict(sorted(categories.items())),
        "sum_overflows": sum(case["sum"].get("overflow", False) for case in stored["cases"]),
        "mean_overflows": sum(case["mean"].get("overflow", False) for case in stored["cases"]),
        "tracked_expectations_modified": args.write,
        "oracle": stored["oracle"],
    }, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
