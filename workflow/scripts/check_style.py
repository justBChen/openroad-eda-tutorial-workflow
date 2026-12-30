#!/usr/bin/env python3
'''校验教程 Markdown 是否严格遵守 plain-talk-explainer 写作规范。'''

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

BANNED_CLICHE_RE = re.compile(
    r"旨在提供一种机制|旨在提供|综上所述|总而言之|核心优势在于|值得注意的是|不难发现|换言之"
)
BANNED_ANALOGY_RE = re.compile(
    r"快递员|餐厅后厨|仓库门牌号|打个比方|打比方|好比|宛如|犹如|仿佛"
)
PLACEHOLDER_RE = re.compile(r"\bTODO\b|\bFIXME\b|\bTBD\b|\[待补充\]")
CODE_FENCE_RE = re.compile(r"```.*?```", re.DOTALL)
INLINE_CODE_RE = re.compile(r"`[^`]*`")
BULLET_LINE_RE = re.compile(r"^\s*(?:[-*+]|\d+\.)\s+")
BOLD_BULLET_RE = re.compile(r"^\s*(?:[-*+]|\d+\.)\s+\*\*[^*]+\*\*[：:]")
BOLD_SPAN_RE = re.compile(r"\*\*[^*\n]+\*\*")


def strip_code(text: str) -> str:
    text = CODE_FENCE_RE.sub("", text)
    return INLINE_CODE_RE.sub("", text)


def is_reference_doc(path: Path) -> bool:
    name = path.name.lower()
    if name in ("readme.md", "handoff.md"):
        return True
    if "99-" in str(path) or "速查" in str(path):
        return True
    return False


def check_file(path: Path) -> list[str]:
    errors: list[str] = []
    raw = path.read_text(encoding="utf-8")
    cleaned = strip_code(raw)

    for label, pattern in (
        ("翻译腔/书面套话", BANNED_CLICHE_RE),
        ("生硬出戏类比词", BANNED_ANALOGY_RE),
        ("未完成占位符", PLACEHOLDER_RE),
    ):
        hits = sorted(set(pattern.findall(cleaned)))
        if hits:
            errors.append(f"{path}: 命中禁用{label} -> {', '.join(hits)}")

    # 仅对教学正文章节做“禁考纲体”结构检查（README / HANDOFF / 速查表放宽列表限制）
    if not is_reference_doc(path):
        lines = [ln for ln in cleaned.splitlines() if ln.strip() and not ln.lstrip().startswith("#") and not ln.lstrip().startswith("|")]
        if lines:
            bullet_lines = [ln for ln in lines if BULLET_LINE_RE.match(ln)]
            bold_bullets = [ln for ln in lines if BOLD_BULLET_RE.match(ln)]
            if len(bold_bullets) >= 4:
                errors.append(
                    f"{path}: 检测到 {len(bold_bullets)} 条 '**术语**：解释' 考纲体列表项，"
                    "请按 plain-talk-explainer 规范改写为流畅的自然段落。"
                )
            if len(lines) >= 8 and (len(bullet_lines) / len(lines)) > 0.45:
                errors.append(
                    f"{path}: 列表行占比过高 ({len(bullet_lines)}/{len(lines)})，"
                    "疑似考纲体排版，请把原理解释合并成连贯的自然段。"
                )
            bold_count = len(BOLD_SPAN_RE.findall(cleaned))
            if bold_count > 12:
                errors.append(
                    f"{path}: 全文加粗过多 ({bold_count} 处)，请克制加粗，只在关键锚点或末尾术语映射处轻度加粗。"
                )

        cjk_chars = len(re.findall(r"[\u4e00-\u9fff]", cleaned))
        if cjk_chars < 200:
            errors.append(f"{path}: 中文正文过短 ({cjk_chars} 字)，疑似未充分展开讲透。")

    return errors


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--file", help="仅校验单个 Markdown 文件")
    parser.add_argument("--dir", default="workspace/output/openroad-eda-tutorial", help="校验整个教程目录")
    args = parser.parse_args()

    targets: list[Path] = []
    if args.file:
        p = Path(args.file)
        if p.exists() and p.suffix.lower() == ".md":
            targets.append(p)
    else:
        base = Path(args.dir)
        if base.exists():
            targets = sorted(base.rglob("*.md"))

    all_errors: list[str] = []
    for t in targets:
        all_errors.extend(check_file(t))

    if all_errors:
        print("STYLE CHECK FAILED:", file=sys.stderr)
        for err in all_errors:
            print(f"  - {err}", file=sys.stderr)
        return 2

    print(f"ALL PASSED ({len(targets)} markdown file(s) checked).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
