#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
批量处理 Godot 美术 PNG：
1. 把“假透明背景”（边缘连通的低色差浅灰/棋盘格）转成真正 alpha 透明
2. 自动裁掉多余透明边缘
3. 可选：按最近邻缩小，变成真正像素更少的图片
4. 调色板量化 + PNG optimize/compress，减小体积

适用于：
- AI 生成的伪透明 PNG
- 像素风 UI / 按钮 / 图标 / 边框资源
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from collections import deque
from pathlib import Path
from typing import Iterable

from PIL import Image


@dataclass(frozen=True)
class FileProfile:
    max_chroma: int | None = None
    min_luma: int | None = None
    max_luma: int | None = None
    alpha_cutoff: int | None = None
    crop_padding: int | None = None
    max_dim: int | None = None
    quant_colors: int | None = None
    remove_inner_holes: bool = False


FILE_PROFILES: dict[str, FileProfile] = {
    # Mailbox/导航条的假透明是深浅灰棋盘格，不适合默认的浅灰阈值；
    # 同时 mailbox 不做缩小/量化，避免颜色被伤得太重。
    "icon_mailbox.png": FileProfile(
        max_chroma=10,
        min_luma=60,
        max_luma=170,
        alpha_cutoff=253,
        max_dim=0,
        quant_colors=0,
    ),
    "nav_bar_base.png": FileProfile(
        max_chroma=10,
        min_luma=60,
        max_luma=170,
        alpha_cutoff=253,
    ),
    # 这些资源中间也有应被挖空的假透明区域。
    "nav_button_base.png": FileProfile(
        alpha_cutoff=253,
        remove_inner_holes=True,
    ),
    "postcard_frame.png": FileProfile(
        alpha_cutoff=253,
        remove_inner_holes=True,
    ),
    "window_frame.png": FileProfile(
        alpha_cutoff=253,
        remove_inner_holes=True,
    ),
}


def is_bg_candidate(
    r: int,
    g: int,
    b: int,
    a: int,
    max_chroma: int,
    min_luma: int,
    max_luma: int,
    alpha_cutoff: int | None = None,
) -> bool:
    """
    判断一个像素是否“像背景”：
    - 已经透明，算背景
    - alpha 很低，也当作背景，方便清掉边缘伪透明
    - 或者是低色差、亮度处于一定区间的中性灰/浅灰/棋盘格颜色
    """
    if a == 0:
        return True
    if alpha_cutoff is not None and a <= alpha_cutoff:
        return True

    mx = max(r, g, b)
    mn = min(r, g, b)
    chroma = mx - mn
    luma = (r + g + b) // 3

    return chroma <= max_chroma and min_luma <= luma <= max_luma


def build_border_connected_bg_mask(
    img: Image.Image,
    max_chroma: int,
    min_luma: int,
    max_luma: int,
    alpha_cutoff: int | None = None,
) -> list[list[bool]]:
    """
    只从图像四周开始 flood fill，把与边缘连通的“疑似背景”标出来。
    这样不会误删图片内部真正的浅灰色装饰。
    """
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    visited = [[False] * w for _ in range(h)]
    q = deque()

    def try_push(x: int, y: int) -> None:
        if visited[y][x]:
            return

        r, g, b, a = px[x, y]
        if is_bg_candidate(r, g, b, a, max_chroma, min_luma, max_luma, alpha_cutoff):
            visited[y][x] = True
            q.append((x, y))

    for x in range(w):
        try_push(x, 0)
        try_push(x, h - 1)

    for y in range(h):
        try_push(0, y)
        try_push(w - 1, y)

    dirs4 = [(-1, 0), (1, 0), (0, -1), (0, 1)]

    while q:
        x, y = q.popleft()
        for dx, dy in dirs4:
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx]:
                r, g, b, a = px[nx, ny]
                if is_bg_candidate(r, g, b, a, max_chroma, min_luma, max_luma, alpha_cutoff):
                    visited[ny][nx] = True
                    q.append((nx, ny))

    return visited


def build_full_bg_mask(
    img: Image.Image,
    max_chroma: int,
    min_luma: int,
    max_luma: int,
    alpha_cutoff: int | None = None,
    remove_inner_holes: bool = False,
) -> list[list[bool]]:
    border_mask = build_border_connected_bg_mask(
        img,
        max_chroma=max_chroma,
        min_luma=min_luma,
        max_luma=max_luma,
        alpha_cutoff=alpha_cutoff,
    )
    if not remove_inner_holes:
        return border_mask

    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    visited = [row[:] for row in border_mask]

    for y in range(h):
        for x in range(w):
            if visited[y][x]:
                continue

            r, g, b, a = px[x, y]
            if not is_bg_candidate(r, g, b, a, max_chroma, min_luma, max_luma, alpha_cutoff):
                continue

            region: list[tuple[int, int]] = []
            q = deque([(x, y)])
            visited[y][x] = True
            touches_border = False

            while q:
                cx, cy = q.popleft()
                region.append((cx, cy))
                if cx == 0 or cy == 0 or cx == w - 1 or cy == h - 1:
                    touches_border = True

                for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx]:
                        nr, ng, nb, na = px[nx, ny]
                        if is_bg_candidate(nr, ng, nb, na, max_chroma, min_luma, max_luma, alpha_cutoff):
                            visited[ny][nx] = True
                            q.append((nx, ny))

            if not touches_border:
                for rx, ry in region:
                    border_mask[ry][rx] = True

    return border_mask


def apply_transparency(
    img: Image.Image,
    bg_mask: list[list[bool]],
    soften_edge: bool = False,
) -> Image.Image:
    """
    把背景 mask 区域置为 alpha=0。
    默认不做软边，避免像素风发虚。
    """
    rgba = img.convert("RGBA")
    px = rgba.load()
    w, h = rgba.size

    for y in range(h):
        for x in range(w):
            if bg_mask[y][x]:
                px[x, y] = (0, 0, 0, 0)

    if not soften_edge:
        return rgba

    out = rgba.copy()
    out_px = out.load()
    dirs8 = [
        (-1, -1), (0, -1), (1, -1),
        (-1,  0),          (1,  0),
        (-1,  1), (0,  1), (1,  1),
    ]

    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue

            near_transparent = 0
            for dx, dy in dirs8:
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] == 0:
                    near_transparent += 1

            if near_transparent >= 5:
                out_px[x, y] = (r, g, b, min(a, 220))
            elif near_transparent >= 3:
                out_px[x, y] = (r, g, b, min(a, 245))

    return out


def crop_transparent(img: Image.Image, padding: int = 0) -> Image.Image:
    bbox = img.getbbox()
    if not bbox:
        return img

    l, t, r, b = bbox
    l = max(0, l - padding)
    t = max(0, t - padding)
    r = min(img.width, r + padding)
    b = min(img.height, b + padding)

    return img.crop((l, t, r, b))


def nearest_downscale_if_needed(img: Image.Image, max_dim: int | None) -> Image.Image:
    if not max_dim or max_dim <= 0:
        return img

    w, h = img.size
    longest = max(w, h)

    if longest <= max_dim:
        return img

    scale = max_dim / longest
    new_w = max(1, round(w * scale))
    new_h = max(1, round(h * scale))

    return img.resize((new_w, new_h), Image.NEAREST)


def quantize_keep_alpha(img: Image.Image, colors: int) -> Image.Image:
    """
    调色板量化，减小体积，同时保留 alpha。
    """
    if colors <= 0:
        return img

    rgba = img.convert("RGBA")
    alpha = rgba.getchannel("A")
    rgb = rgba.convert("RGB")

    pal = rgb.quantize(colors=colors, method=Image.MEDIANCUT)
    out = pal.convert("RGBA")
    out.putalpha(alpha)

    return out


def process_one(
    src: Path,
    dst: Path,
    max_chroma: int,
    min_luma: int,
    max_luma: int,
    alpha_cutoff: int | None,
    crop_padding: int,
    max_dim: int | None,
    quant_colors: int,
    soften_edge: bool,
    remove_inner_holes: bool,
    overwrite: bool,
    dry_run: bool,
) -> tuple[tuple[int, int], tuple[int, int], int]:
    img = Image.open(src).convert("RGBA")
    before = img.size

    bg_mask = build_full_bg_mask(
        img,
        max_chroma=max_chroma,
        min_luma=min_luma,
        max_luma=max_luma,
        alpha_cutoff=alpha_cutoff,
        remove_inner_holes=remove_inner_holes,
    )

    img = apply_transparency(img, bg_mask, soften_edge=soften_edge)
    img = crop_transparent(img, padding=crop_padding)
    img = nearest_downscale_if_needed(img, max_dim=max_dim)
    img = quantize_keep_alpha(img, colors=quant_colors)

    after = img.size

    if not dry_run:
        dst.parent.mkdir(parents=True, exist_ok=True)

        if dst.exists() and not overwrite:
            raise FileExistsError(f"{dst} 已存在；请加 --overwrite")

        img.save(dst, format="PNG", optimize=True, compress_level=9)

    out_bytes = dst.stat().st_size if (dst.exists() and not dry_run) else 0
    return before, after, out_bytes


def iter_pngs(folder: Path) -> Iterable[Path]:
    for p in sorted(folder.iterdir()):
        if p.is_file() and p.suffix.lower() == ".png":
            yield p


def merge_profile(args: argparse.Namespace, src: Path) -> FileProfile:
    profile = FILE_PROFILES.get(src.name, FileProfile())
    return FileProfile(
        max_chroma=profile.max_chroma if profile.max_chroma is not None else args.max_chroma,
        min_luma=profile.min_luma if profile.min_luma is not None else args.min_luma,
        max_luma=profile.max_luma if profile.max_luma is not None else args.max_luma,
        alpha_cutoff=profile.alpha_cutoff,
        crop_padding=profile.crop_padding if profile.crop_padding is not None else args.crop_padding,
        max_dim=profile.max_dim if profile.max_dim is not None else (args.max_dim if args.max_dim > 0 else None),
        quant_colors=profile.quant_colors if profile.quant_colors is not None else args.quant_colors,
        remove_inner_holes=profile.remove_inner_holes,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="批量修复 PNG 假透明并压缩。")
    parser.add_argument("--input-dir", required=True, help="原始 PNG 所在目录")
    parser.add_argument("--output-dir", default=None, help="输出目录；不填则默认生成到 input-dir/processed")
    parser.add_argument("--in-place", action="store_true", help="直接覆盖原图（建议先备份）")
    parser.add_argument("--overwrite", action="store_true", help="允许覆盖已存在文件")
    parser.add_argument("--max-chroma", type=int, default=18, help="背景低色差阈值，越小越严格，默认 18")
    parser.add_argument("--min-luma", type=int, default=150, help="可删除背景最小亮度，默认 150")
    parser.add_argument("--max-luma", type=int, default=245, help="可删除背景最大亮度，默认 245")
    parser.add_argument("--crop-padding", type=int, default=1, help="裁剪透明边后保留几像素边距，默认 1")
    parser.add_argument("--max-dim", type=int, default=256, help="最长边压到多少像素；0 表示不缩小，默认 256")
    parser.add_argument("--quant-colors", type=int, default=64, help="量化颜色数，默认 64")
    parser.add_argument("--soften-edge", action="store_true", help="轻微软化边缘；像素风一般不要开")
    parser.add_argument("--dry-run", action="store_true", help="只分析，不保存")
    parser.add_argument("--only", nargs="*", default=None, help="只处理这些文件名，留空则处理目录下全部 PNG")
    args = parser.parse_args()

    input_dir = Path(args.input_dir).expanduser().resolve()
    if not input_dir.exists():
        raise FileNotFoundError(f"输入目录不存在：{input_dir}")

    if args.in_place:
        output_dir = input_dir
    else:
        output_dir = Path(args.output_dir).expanduser().resolve() if args.output_dir else input_dir / "processed"

    pngs = list(iter_pngs(input_dir))
    if args.only:
        only_set = set(args.only)
        pngs = [p for p in pngs if p.name in only_set]
    if not pngs:
        print("没有找到 PNG 文件。")
        return

    print(f"输入目录: {input_dir}")
    print(f"输出目录: {output_dir}")
    print(f"共找到 {len(pngs)} 个 PNG 文件。")
    print("-" * 72)

    total_before_pixels = 0
    total_after_pixels = 0
    total_bytes = 0

    for src in pngs:
        dst = (output_dir / src.name) if not args.in_place else src
        profile = merge_profile(args, src)

        before, after, out_bytes = process_one(
            src=src,
            dst=dst,
            max_chroma=profile.max_chroma,
            min_luma=profile.min_luma,
            max_luma=profile.max_luma,
            alpha_cutoff=profile.alpha_cutoff,
            crop_padding=profile.crop_padding,
            max_dim=profile.max_dim,
            quant_colors=profile.quant_colors,
            soften_edge=args.soften_edge,
            remove_inner_holes=profile.remove_inner_holes,
            overwrite=args.overwrite,
            dry_run=args.dry_run,
        )

        total_before_pixels += before[0] * before[1]
        total_after_pixels += after[0] * after[1]
        total_bytes += out_bytes

        print(
            f"{src.name}\n"
            f"  尺寸: {before[0]}x{before[1]} -> {after[0]}x{after[1]}"
            + (f"\n  输出: {dst} ({out_bytes / 1024:.1f} KB)" if not args.dry_run else "\n  输出: dry-run")
        )

    print("-" * 72)
    print(f"总像素数: {total_before_pixels:,} -> {total_after_pixels:,}")
    if not args.dry_run:
        print(f"输出总大小: {total_bytes / 1024:.1f} KB")
    print("完成。")


if __name__ == "__main__":
    main()
