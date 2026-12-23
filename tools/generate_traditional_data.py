#!/usr/bin/env python3
"""Generate the embedded Traditional Chinese conversion tables.

The dictionaries come from OpenCC 1.4.2 and are converted into immutable
UTF-16 tries consumed by the input method native bridge. The conversion
semantics mirror the locked OpenCC configs:

  s2t   -> normalization + short_circuit(union(STPhrases, generated), STCharacters)
  s2twp -> normalization + mmseg union lookup + s2t stage + short_circuit(
             TWPhrases, TWVariantsPhrases, TWVariants)
  s2hk  -> normalization + mmseg union lookup + s2t stage + short_circuit(
             HKVariantsPhrases, HKVariants)

Run from the repository root:
  python3 tools/generate_traditional_data.py
"""

from __future__ import annotations

import argparse
from collections import defaultdict
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple


DICTIONARY_FILES = (
    "CJK_Compatibility_Ideographs",
    "STCharacters",
    "STPhrases",
    "TSPhrases",
    "TSCharacters",
    "TWPhrases",
    "TWVariantsPhrases",
    "TWVariants",
    "HKVariantsPhrases",
    "HKVariants",
    "HKPhrases",
)


def read_entries(path: Path) -> List[Tuple[str, str]]:
    entries: List[Tuple[str, str]] = []
    with path.open("r", encoding="utf-8") as stream:
        for line_number, line in enumerate(stream, start=1):
            text = line.rstrip("\r\n")
            if not text or text.startswith("#"):
                continue
            if "\t" not in text:
                raise ValueError(f"{path}:{line_number}: missing tab separator")
            key, raw_values = text.split("\t", 1)
            values = raw_values.split()
            if not key or not values:
                raise ValueError(f"{path}:{line_number}: invalid dictionary entry")
            entries.append((key, values[0]))
    return entries


def read_first_value_dict(path: Path) -> Dict[str, str]:
    result: Dict[str, str] = {}
    for key, value in read_entries(path):
        if key not in result:
            result[key] = value
    return result


def read_tofu_extensions(path: Path) -> Dict[str, str]:
    lines = path.read_text(encoding="utf-8").splitlines()
    result: Dict[str, str] = {}
    prefix = "# @tofu-risk:"
    for index, line in enumerate(lines):
        if not line.startswith(prefix):
            continue
        if index + 1 >= len(lines):
            raise ValueError(f"{path}:{index + 1}: missing tofu-risk mapping")
        mapping = lines[index + 1]
        if not mapping.strip() or mapping.startswith("#") or "\t" not in mapping:
            raise ValueError(f"{path}:{index + 2}: invalid tofu-risk mapping")
        key, raw_values = mapping.split("\t", 1)
        values = raw_values.split()
        if values and values[0] == key:
            values = values[1:]
        if not values:
            raise ValueError(f"{path}:{index + 2}: empty tofu-risk extension")
        result.setdefault(key, values[0])
    return result


def longest_prefix_match(
    table: Dict[str, str], text: str, position: int
) -> Optional[Tuple[str, str]]:
    best_key: Optional[str] = None
    for end in range(position + 1, len(text) + 1):
        candidate = text[position:end]
        if candidate in table:
            best_key = candidate
    if best_key is None:
        return None
    return best_key, table[best_key]


def convert_short_circuit(tables: Sequence[Dict[str, str]], text: str) -> str:
    output: List[str] = []
    position = 0
    while position < len(text):
        matched: Optional[Tuple[str, str]] = None
        for table in tables:
            candidate = longest_prefix_match(table, text, position)
            if candidate is not None:
                matched = candidate
                break
        if matched is None:
            output.append(text[position])
            position += 1
        else:
            output.append(matched[1])
            position += len(matched[0])
    return "".join(output)


def generate_regional_st_phrases(
    dictionary_dir: Path,
) -> Dict[str, str]:
    cjk = read_first_value_dict(
        dictionary_dir / "CJK_Compatibility_Ideographs.txt"
    )
    ts_phrases = read_first_value_dict(dictionary_dir / "TSPhrases.txt")
    ts_characters = read_first_value_dict(
        dictionary_dir / "TSCharacters.txt"
    )
    ts_extensions = read_tofu_extensions(
        dictionary_dir / "TSCharacters.txt"
    )

    def to_simplified(text: str) -> str:
        normalized = convert_short_circuit([cjk], text)
        return convert_short_circuit(
            [ts_phrases, ts_extensions, ts_characters], normalized
        )

    collisions: Dict[str, List[str]] = defaultdict(list)
    for name in ("HKPhrases.txt", "TWPhrases.txt"):
        for key, _value in read_entries(dictionary_dir / name):
            simplified = to_simplified(key)
            if len(simplified) < 3:
                continue
            collisions[simplified].append(key)

    conflicts = {
        key: values
        for key, values in collisions.items()
        if len(set(values)) > 1
    }
    if conflicts:
        details = ", ".join(
            f"{key}:{'/'.join(values)}"
            for key, values in sorted(conflicts.items())
        )
        raise ValueError(
            f"conflicting simplified regional phrase keys: {details}"
        )

    return {key: values[0] for key, values in collisions.items()}


def to_utf16_units(text: str) -> Tuple[int, ...]:
    raw = text.encode("utf-16-le")
    return tuple(
        int.from_bytes(raw[index:index + 2], "little")
        for index in range(0, len(raw), 2)
    )


class TrieBuilder:
    def __init__(self) -> None:
        self.children: List[Dict[int, int]] = [{}]
        self.terminal: List[Optional[Tuple[int, ...]]] = [None]

    def insert(self, key: str, value: str) -> None:
        units = to_utf16_units(key)
        node = 0
        for unit in units:
            child = self.children[node].get(unit)
            if child is None:
                child = len(self.children)
                self.children[node][unit] = child
                self.children.append({})
                self.terminal.append(None)
            node = child
        if self.terminal[node] is None:
            self.terminal[node] = to_utf16_units(value)

    def compile(
        self,
    ) -> Tuple[
        List[Tuple[int, int, int, int]],
        List[Tuple[int, int]],
        List[int],
        List[int],
    ]:
        nodes: List[Tuple[int, int, int, int]] = []
        edges: List[Tuple[int, int]] = []
        value_pool: List[int] = []
        value_index: Dict[Tuple[int, ...], Tuple[int, int]] = {}
        first_char_bits = [0] * 1024

        ordered_children: List[List[Tuple[int, int]]] = []
        for index, child_map in enumerate(self.children):
            items = sorted(child_map.items())
            ordered_children.append(items)
            if index == 0:
                for unit, _child in items:
                    first_char_bits[unit >> 6] |= 1 << (unit & 63)

        for node_index in range(len(self.children)):
            items = ordered_children[node_index]
            edge_begin = len(edges)
            for unit, child in items:
                edges.append((unit, child))

            terminal = self.terminal[node_index]
            if terminal is None:
                value_offset = 0
                value_length = 0
            else:
                value_units = terminal
                cached = value_index.get(value_units)
                if cached is None:
                    value_offset = len(value_pool)
                    value_pool.extend(value_units)
                    cached = (value_offset, len(value_units))
                    value_index[value_units] = cached
                value_offset, value_length = cached

            nodes.append(
                (
                    edge_begin,
                    len(items),
                    value_offset,
                    value_length,
                )
            )

        return nodes, edges, value_pool, first_char_bits


def build_trie(entries: Dict[str, str]) -> TrieBuilder:
    builder = TrieBuilder()
    for key, value in entries.items():
        if not key:
            continue
        builder.insert(key, value)
    return builder


def format_array(
    values: Sequence[int],
    indent: str = "    ",
    per_line: int = 12,
) -> str:
    lines: List[str] = []
    for start in range(0, len(values), per_line):
        chunk = values[start:start + per_line]
        lines.append(indent + ", ".join(f"0x{value:x}" for value in chunk))
    return ",\n".join(lines)


def emit_dictionary(
    output: List[str],
    symbol: str,
    entries: Dict[str, str],
) -> None:
    builder = build_trie(entries)
    nodes, edges, value_pool, first_char_bits = builder.compile()
    flat_edges = [value for edge in edges for value in edge]
    flat_nodes = [value for node in nodes for value in node]

    output.append(f"constexpr std::uint64_t k{symbol}FirstChars[1024] = {{")
    output.append(format_array(first_char_bits, per_line=4))
    output.append("};")
    output.append("")
    output.append(f"constexpr char16_t k{symbol}Values[] = {{")
    output.append(format_array(value_pool, per_line=16))
    output.append("};")
    output.append("")
    output.append(f"constexpr TrieEdge k{symbol}Edges[] = {{")
    for index in range(0, len(flat_edges), 2):
        output.append(
            f"    {{{flat_edges[index]}, {flat_edges[index + 1]}}},"
        )
    output.append("};")
    output.append("")
    output.append(f"constexpr TrieNode k{symbol}Nodes[] = {{")
    for index in range(0, len(flat_nodes), 4):
        output.append(
            "    {"
            f"{flat_nodes[index]}, {flat_nodes[index + 1]}, "
            f"{flat_nodes[index + 2]}, {flat_nodes[index + 3]}"
            "},"
        )
    output.append("};")
    output.append("")
    output.append(
        f"constexpr TrieDictionary k{symbol} = {{"
        f"k{symbol}Nodes, {len(nodes)}, k{symbol}Edges, {len(edges)}, "
        f"k{symbol}Values, k{symbol}FirstChars"
        "};"
    )
    output.append("")


def generate(source_dir: Path, output_path: Path) -> None:
    dictionaries = {
        name: read_first_value_dict(source_dir / f"{name}.txt")
        for name in DICTIONARY_FILES
    }
    generated_regional = generate_regional_st_phrases(source_dir)

    base_phrases = dict(dictionaries["STPhrases"])
    for key, value in generated_regional.items():
        base_phrases.setdefault(key, value)

    output: List[str] = [
        "// Generated by tools/generate_traditional_data.py.",
        "// Source: OpenCC 1.4.2 (Apache-2.0), see third_party/opencc/.",
        "// Do not edit manually; rerun the generator instead.",
        "",
    ]
    emit_dictionary(output, "CjkCompatibility", dictionaries[
        "CJK_Compatibility_Ideographs"
    ])
    emit_dictionary(output, "BasePhrases", base_phrases)
    emit_dictionary(output, "StCharacters", dictionaries["STCharacters"])
    emit_dictionary(output, "TwPhrases", dictionaries["TWPhrases"])
    emit_dictionary(
        output,
        "TwVariantsPhrases",
        dictionaries["TWVariantsPhrases"],
    )
    emit_dictionary(output, "TwVariants", dictionaries["TWVariants"])
    emit_dictionary(
        output,
        "HkVariantsPhrases",
        dictionaries["HKVariantsPhrases"],
    )
    emit_dictionary(output, "HkVariants", dictionaries["HKVariants"])

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text("\n".join(output), encoding="utf-8")


def parse_args() -> argparse.Namespace:
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(
        description="Generate embedded Traditional Chinese lookup tables."
    )
    parser.add_argument(
        "--source",
        type=Path,
        default=root / "third_party" / "opencc" / "data" / "dictionary",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=root / "entry" / "src" / "main" / "cpp"
        / "traditional_data.inc",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    generate(args.source, args.output)
    print(f"wrote {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
