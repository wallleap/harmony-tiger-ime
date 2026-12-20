"""Convert a Theme Studio Pro material ZIP into Tiger IME rawfile resources."""

import argparse
from pathlib import Path
import re
import struct
from tempfile import TemporaryDirectory
from zipfile import BadZipFile, ZipFile


DEFAULT_OUTPUT = (
    Path(__file__).resolve().parents[1] / "entry/src/main/resources/rawfile/keyboard_skin"
)
KEY_BACKGROUND = re.compile(r"26key_([a-z])_(normal|pressed)_background_image\.png")
PNG_HEADER = b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
MAX_PNG_BYTES = 8 * 1024 * 1024
MAX_SKIN_BYTES = 32 * 1024 * 1024
MAX_IMAGE_DIMENSION = 4096


def import_skin(source: Path, output: Path, background_name: str | None) -> int:
    if output.exists():
        raise ValueError(f"输出路径已存在，请移走旧皮肤或指定新目录：{output}")
    if background_name is not None and not re.fullmatch(r"[A-Za-z0-9_-]+\.png", background_name):
        raise ValueError("--background-name 必须是单个 PNG 文件名")
    if background_name is not None and KEY_BACKGROUND.fullmatch(background_name):
        raise ValueError("--background-name 应指向整块键盘背景图")

    with ZipFile(source) as archive, TemporaryDirectory(dir=output.parent) as work:
        staging = Path(work) / "skin"
        staging.mkdir()
        count = 0
        total_bytes = 0
        for entry in archive.infolist():
            parts = entry.filename.split("/")
            if len(parts) != 2 or parts[0] not in ("base", "dark"):
                continue
            mode, filename = parts
            key = KEY_BACKGROUND.fullmatch(filename)
            if key:
                asset = f"{key[1]}_{key[2]}"
            elif filename == background_name:
                asset = "background"
            else:
                continue

            target = staging / f"{mode}_{asset}.png"
            if target.exists():
                raise ValueError(f"ZIP 中有重复素材：{entry.filename}")
            if entry.file_size > MAX_PNG_BYTES or total_bytes + entry.file_size > MAX_SKIN_BYTES:
                raise ValueError(f"皮肤素材超过大小限制：{entry.filename}")
            data = archive.read(entry)
            if len(data) < 33 or not data.startswith(PNG_HEADER):
                raise ValueError(f"皮肤素材不是 PNG：{entry.filename}")
            width, height = struct.unpack_from(">II", data, 16)
            if not (1 <= width <= MAX_IMAGE_DIMENSION and 1 <= height <= MAX_IMAGE_DIMENSION):
                raise ValueError(f"PNG 宽高须在 1 至 {MAX_IMAGE_DIMENSION} 像素之间：{entry.filename}")
            target.write_bytes(data)
            count += 1
            total_bytes += len(data)

        if count == 0:
            raise ValueError("未找到可导入的素材，请检查 ZIP 根目录是否包含 base 或 dark")
        if background_name and not any(staging.glob("*_background.png")):
            raise ValueError(f"在 base 和 dark 中均找不到指定的键盘背景：{background_name}")
        # Publish the complete set only after checking each selected entry.
        staging.rename(output)
    return count


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip", type=Path, help="小艺 Theme Studio Pro 批量导入素材 ZIP")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT, help="尚未创建的输出目录")
    parser.add_argument("--background-name", help="ZIP 的 base / dark 中整块键盘背景的 PNG 文件名")
    args = parser.parse_args()
    try:
        count = import_skin(args.zip, args.output.absolute(), args.background_name)
    except (BadZipFile, NotImplementedError, OSError, RuntimeError, ValueError) as error:
        parser.exit(1, f"导入失败：{error}\n")
    print(f"已转换 {count} 个素材，输出目录：{args.output}")


if __name__ == "__main__":
    main()
